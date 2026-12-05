-- The dynamic guide: a guide made of whatever is in the quest log, planned from where the
-- character stands and planned again as quests are taken, finished, handed in or abandoned.
--
-- A written guide knows its quests ahead; this one knows only the log. For each quest of the log
-- it asks the quest data (Quests.lua) where the objectives still to do are done and who takes the
-- quest back, has the planner (Planner.lua) order them by the time the journeys between them take
-- (Journey.lua: on foot, by the flight paths known, boats, zeppelins and the hearthstone), and
-- gives the result to the guide as an ordinary list of steps: the card, the arrow, the map and
-- the tracker show it as they show any guide.
--
-- It is the guide named Dynamic.NAME, listed with the others (Guides window) and followed like
-- them. Its steps are only kept current while it is the guide followed.
--
-- One quest can also have a guide of its own (Dynamic:Quest, the "Guide this quest" button of the
-- quest log): the same planning for that quest alone, in a guide that lasts as long as the quest
-- is in the log and is never kept.
--
-- What it leaves out: an objective the data has no place for (the quest's hand-in then waits
-- until the log says the quest is complete), and a quest the data does not know. Objectives
-- inside a dungeon and quests well above the character's level are planned last.

local FG = Pathwright
local T = FG.T
local QuestLog = FG.QuestLog

local Dynamic = {}
FG.Dynamic = Dynamic

Dynamic.NAME = T("Quest Log (dynamic)")

local ABOVE = 4 -- levels above the character from which a quest is left for the end
local NEAR = 1200 -- yards: under it a walk is counted as a walk, without asking for a journey
local WALK = 1.25 -- a walk against its straight line (Journey.lua's own guess)
local UNKNOWN = 3600 -- seconds counted for a journey nothing is known of
local CELL = 25 -- map units: places of the same cell of a map share their journeys' times
local WAIT = 0.5 -- seconds after the log changes before planning again
local MAX_MOBS = 4

local route = { steps = {}, levelsIgnored = true, live = true, locale = "enUS", format = 2, created = 0, time = 0 }
-- A guide planned here: { name, route, quest (its only quest; nil: the whole log), signature (what
-- the last plan was made from), current (the id of the task the last plan started with), back (a
-- quest's own guide: the guide followed before it) }.
local whole = { name = Dynamic.NAME, route = route }
local single -- the quest's own guide, while there is one
local waiting = false

--- The guide's table (its steps change as it is planned again).
function Dynamic.Route() return route end

--- The guides planned here, for the list of guides (Import.lua): name -> route.
function Dynamic.Routes()
    local out = { [Dynamic.NAME] = route }
    if single then out[single.name] = single.route end
    return out
end

-- The guide planned here that is followed: the whole log's, a quest's own, or nil.
local function Active()
    local name = FG.Guide ~= nil and FG.Guide:RouteName()
    if name == Dynamic.NAME then return whole end
    if single and name == single.name then return single end
end

--- Whether a guide planned here is the one followed.
function Dynamic.Followed() return Active() ~= nil end

local function Faction()
    local group = UnitFactionGroup and FG.Readable(UnitFactionGroup("player"))
    return group == "Horde" and "H" or group == "Alliance" and "A" or nil
end

-- Places in the world -----------------------------------------------------------------------

-- A place of the data with its world position, nil when the map is not of this client.
local function World(place)
    if place.c then return place end
    local continent, north, west = FG.Compass.World(place.m, place.x / 100, place.y / 100)
    if not continent then return nil end
    place.c, place.n, place.w = continent, north, west
    place.key = place.m .. ":" .. math.floor(place.x / CELL) .. ":" .. math.floor(place.y / CELL)
    return place
end

-- Where the character stands: { c, n, w, key = "start" }.
local function Here()
    local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local pos = map and C_Map.GetPlayerMapPosition(map, "player")
    if not pos then return nil end
    local x, y = pos:GetXY()
    local continent, north, west = FG.Compass.World(map, x, y)
    if not continent then return nil end
    return { c = continent, n = north, w = west, key = "start" }
end

--- The cost function the planner asks: seconds from a place to another for `who` (Journey.Who).
--- A short walk is its straight line; anything else is the journey's time, asked once for each
--- pair of areas (`key`) and kept in `known`.
function Dynamic.Costs(who, known)
    return function(a, b)
        local yards = a.c == b.c and math.sqrt((a.n - b.n) ^ 2 + (a.w - b.w) ^ 2) or nil
        if yards and yards < NEAR then return yards * WALK / who.speed end
        local key = a.key .. ">" .. b.key
        local seconds = known[key]
        if seconds == nil then
            local plan = FG.Journey
                and FG.Journey.Plan(
                    { continent = a.c, north = a.n, west = a.w },
                    { continent = b.c, north = b.n, west = b.w },
                    who
                )
            seconds = plan and plan.seconds or (yards and yards * WALK / who.speed) or UNKNOWN
            if a.key ~= "start" then known[key] = seconds end
        end
        return seconds
    end
end

-- The quest log -------------------------------------------------------------------------------

-- The quests of the log: { { id, title, level, complete, objectives } }.
local function Log()
    local out, seen = {}, {}
    for i = 1, QuestLog.GetNumQuestLogEntries() or 0 do
        local info = QuestLog.GetInfo(i)
        local q = info and not info.isHeader and info.questID
        if q and not seen[q] and not (QuestLog.IsFailed and QuestLog.IsFailed(q)) then
            seen[q] = true
            out[#out + 1] = {
                id = q,
                title = info.title or QuestLog.GetTitleForQuestID(q) or ("#" .. q),
                level = info.level,
                complete = QuestLog.IsComplete(q) == true,
                objectives = QuestLog.GetQuestObjectives(q) or {},
            }
        end
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end

-- What a plan depends on: the quests of the log and which of their objectives are finished.
local function Signature(log)
    local parts = { tostring(UnitLevel and FG.Readable(UnitLevel("player")) or 0) }
    for _, quest in ipairs(log) do
        local s = quest.id .. (quest.complete and "c" or "")
        for i, o in ipairs(quest.objectives) do
            if o.finished then s = s .. "." .. i end
        end
        parts[#parts + 1] = s
    end
    return table.concat(parts, " ")
end

-- The objective's words without its count ("Singed Scale: 2/5" -> "Singed Scale").
local function Words(text)
    text = (text or ""):gsub("%s*:?%s*%d+%s*/%s*%d+%s*$", ""):gsub("^%d+%s*/%s*%d+%s*", "")
    return text
end

local ICON = { kill = "kill", talk = "talk", object = "use", place = "text" }

-- The step of an objective done at `place`, the objective's other places as its spots.
local function ObjectiveStep(quest, index, objective, data, place, places)
    local step = {
        k = "objective",
        q = quest.id,
        o = index,
        t = Words(objective.text) ~= "" and Words(objective.text) or quest.title,
        m = place.m,
        x = place.x,
        y = place.y,
        ic = ICON[data.type],
    }
    if data.type == "item" then
        step.e, step.id, step.c = "item", data.item, data.amount
        step.ic = place.vendor and "buy" or place.kind == "object" and "pickup" or "get"
    elseif place.kind then
        step.e, step.id = place.kind, place.id
    end
    -- The creatures it is done on, for the target buttons and the kills counted.
    local mobs, ids, seen = {}, {}, {}
    for _, other in ipairs(places) do
        if
            other.kind == "npc"
            and not other.vendor
            and data.type ~= "talk"
            and not seen[other.id]
            and #mobs < MAX_MOBS
        then
            seen[other.id] = true
            mobs[#mobs + 1], ids[#ids + 1] = other.name, other.id
        end
    end
    if #mobs > 0 then
        step.mobs, step.mi = mobs, ids
    end
    -- Its other places on the same map, to move on to when this one is empty.
    local spots = {}
    for _, other in ipairs(places) do
        if other ~= place and other.m == place.m and not other.dungeon and #spots < 3 then
            spots[#spots + 1] = { m = other.m, x = other.x, y = other.y }
        end
    end
    if #spots > 0 then step.spots = spots end
    if place.name and data.type == "item" then
        step.nt = { { l = 1, t = string.format(place.vendor and T("Sold by %s.") or T("From %s."), place.name) } }
    end
    return step
end

local function TurnInStep(quest, place)
    return {
        k = "turnin",
        q = quest.id,
        t = place.name and string.format(T("Turn in %s to %s"), quest.title, place.name)
            or string.format(T("Turn in %s"), quest.title),
        n = place.name,
        e = place.kind,
        id = place.id,
        m = place.m,
        x = place.x,
        y = place.y,
    }
end

--- The tasks of a quest log for the planner, each with the step it becomes (`task.step(place)`):
--- `log` as Log() gives it, `faction` "H" or "A", `level` the character's.
function Dynamic.Tasks(log, faction, level)
    local tasks = {}
    local Q = FG.Quests
    local function Places(list)
        local out = {}
        for _, place in ipairs(list) do
            if World(place) then out[#out + 1] = place end
        end
        return out
    end
    for _, quest in ipairs(log) do
        local data = Q.Get(quest.id)
        if data then
            local above = level and data.level and data.level - level >= ABOVE
            local mine, open, last = {}, false, above
            if not quest.complete then
                local byIndex = {}
                for _, o in ipairs(data.objectives) do
                    byIndex[o.idx] = o
                end
                for i, objective in ipairs(quest.objectives) do
                    if not objective.finished then
                        local o = byIndex[i]
                        local places = o and Places(Q.ObjectivePlaces(quest.id, i, faction)) or {}
                        if #places > 0 then
                            local id = quest.id .. "." .. i
                            mine[#mine + 1] = id
                            last = last or places[1].dungeon ~= nil
                            tasks[#tasks + 1] = {
                                id = id,
                                places = places,
                                later = above or places[1].dungeon ~= nil,
                                step = function(place) return ObjectiveStep(quest, i, objective, o, place, places) end,
                            }
                        else
                            open = true -- nothing leads to it: the hand-in waits for the log
                        end
                    end
                end
            end
            local ends = Places(Q.TurnInPlaces(quest.id, faction))
            if #ends > 0 and not open then
                tasks[#tasks + 1] = {
                    id = quest.id .. ".in",
                    places = ends,
                    after = mine,
                    -- After objectives kept for the end, it is for the end too.
                    later = last or ends[1].dungeon ~= nil,
                    step = function(place) return TurnInStep(quest, place) end,
                }
            end
        end
    end
    return tasks
end

--- The steps of an order of the planner: its tasks' steps, a dungeon's entered once before the
--- steps done inside it.
function Dynamic.Steps(order)
    local steps, inside = {}, nil
    for _, stop in ipairs(order) do
        local place = stop.place
        local step = stop.task.step(place)
        if place.dungeon then
            if inside ~= place.dungeon then
                steps[#steps + 1] = {
                    k = "dungeon",
                    t = string.format(T("Enter %s"), place.dungeon),
                    n = place.dungeon,
                    m = place.m,
                    x = place.x,
                    y = place.y,
                    ds = true,
                }
            end
            step.di = true
        end
        inside = place.dungeon
        steps[#steps + 1] = step
    end
    return steps
end

-- Planning ----------------------------------------------------------------------------------

local known = {} -- the journeys' times between areas, for the session

-- Plan one of the guides again and hand its steps to the guide when it is the one followed.
local function PlanFor(guide, force)
    if not (FG.Quests and FG.Quests.Ready() and FG.Planner) then return nil end
    local log = Log()
    if guide.quest then
        for i = #log, 1, -1 do
            if log[i].id ~= guide.quest then table.remove(log, i) end
        end
    end
    local sig = Signature(log)
    if not force and sig == guide.signature then return nil end
    local here = Here()
    if not here then return nil end -- no position (a loading screen, inside a dungeon): at the next change
    local who = FG.Journey and FG.TravelData and FG.Journey.Who() or { speed = 7 }
    local level = UnitLevel and tonumber(FG.Readable(UnitLevel("player")))
    local tasks = Dynamic.Tasks(log, Faction(), level)
    local order = FG.Planner.Plan(tasks, here, Dynamic.Costs(who, known), guide.current)
    guide.signature = sig
    guide.current = order[1] and order[1].task.id or nil
    guide.route.steps = Dynamic.Steps(order)
    guide.route.time = (guide.route.time or 0) + 1 -- its steps moved: the guide starts it again
    guide.route.created = time and time() or 0
    if Active() == guide then FG.Guide:Choose(guide.name) end
    return #guide.route.steps
end

-- The quest's own guide is over (its quest handed in or abandoned, or another quest given one):
-- gone from the list, the guide followed before it followed again when it was the one followed.
local function Discard()
    local old = single
    if not old then return end
    local followed = Active() == old
    single = nil
    local state = FG.Guide:State()
    if state and state.saved then state.saved[old.name] = nil end
    FG.Import:Apply()
    if followed then
        FG.Guide:Choose(old.back and FG.Routes[old.back] and old.back or nil)
    else
        FG.Guide:Refresh()
    end
end

--- Plan the guide followed again from where the character stands (the whole log's when none of
--- the guides planned here is followed). `force`: even when nothing of the log changed. Returns
--- the number of steps, nil when nothing was planned.
function Dynamic:Plan(force) return PlanFor(Active() or whole, force) end

local function Soon()
    if waiting or not (Dynamic.Followed() or single) then return end
    waiting = true
    local function Run()
        waiting = false
        -- A quest's own guide ends with its quest.
        if single and not QuestLog.IsOnQuest(single.quest) then FG:Try("dynamic guide", Discard) end
        if Dynamic.Followed() then FG:Try("dynamic guide", Dynamic.Plan, Dynamic) end
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(WAIT, Run)
    else
        Run()
    end
end

--- What follows a change of the quest log, at once (the tests; the game waits a moment).
function Dynamic:Changed()
    if single and not QuestLog.IsOnQuest(single.quest) then Discard() end
    if Dynamic.Followed() then return self:Plan() end
end

--- Follow the dynamic guide, planned now.
function Dynamic:Follow()
    FG.Guide:Choose(Dynamic.NAME)
    return PlanFor(whole, true)
end

local function Say(text, ...) print("|cff33ccffPathwright|r: " .. string.format(text, ...)) end

--- "/pw dynamic": follow the dynamic guide, or plan it again when it is the one followed.
function Dynamic:Say()
    local n = self:Follow()
    if n then
        Say(T("quest log planned: %d steps"), n)
    else
        Say(T("the quest log cannot be planned here"))
    end
end

--- The name of the quest's own guide, nil when there is none.
function Dynamic.QuestGuide() return single and single.name, single and single.quest end

--- Open a guide for one quest of the log by itself, and follow it: its objectives still to do,
--- then its hand-in. It replaces the one opened before, lasts until the quest leaves the log, and
--- is not kept over a reload. Returns its number of steps; nil (with a word in the chat) when the
--- quest is not in the log or the data has nothing to lead to.
function Dynamic:Quest(quest)
    if not (FG.Quests and FG.Quests.Ready() and FG.Planner and FG.Guide:State()) then return nil end
    if not (quest and QuestLog.IsOnQuest(quest)) then
        Say(T("this quest is not in your quest log"))
        return nil
    end
    local title = QuestLog.GetTitleForQuestID(quest) or ("#" .. quest)
    for _, entry in ipairs(Log()) do
        if entry.id == quest then title = entry.title end
    end
    local back = FG.Guide:RouteName()
    if single then
        -- From one quest's guide to another's: back to the guide followed before the first.
        if back == single.name then back = single.back end
        Discard()
    end
    local guide = {
        name = string.format(T("Quest: %s"), title),
        quest = quest,
        back = back,
        route = { steps = {}, levelsIgnored = true, live = true, single = true, locale = "enUS", format = 2 },
    }
    guide.route.created, guide.route.time = 0, 0
    if not PlanFor(guide, true) or #guide.route.steps == 0 then
        Say(T("nothing is known of where %s is done"), title)
        return nil
    end
    single = guide
    FG.Import:Apply()
    FG.Guide:Choose(guide.name)
    return #guide.route.steps
end

for _, event in ipairs({ "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN", "QUEST_LOG_UPDATE", "PLAYER_LEVEL_UP" }) do
    FG:On(event, Soon)
end
-- Listed from the login on; planned once the world is there when it is the guide followed.
FG:On("PLAYER_ENTERING_WORLD", function()
    whole.signature = nil
    Soon()
end)

-- The quest log's button ------------------------------------------------------------------------

-- The quest whose details the quest log shows.
local function Selected()
    local index = GetQuestLogSelection and tonumber(FG.Readable(GetQuestLogSelection()))
    if not index or index < 1 then return nil end
    local info = QuestLog.GetInfo(index)
    return info and not info.isHeader and info.questID or nil
end

local button

--- The "Guide this quest" button over the details of the quest log (the game's own window): made
--- once the window is there. Returns it.
function Dynamic.Button()
    local details = QuestLogDetailScrollFrame
    if button or not (details and CreateFrame) then return button end
    button = CreateFrame("Button", "PathwrightQuestGuideButton", details, "UIPanelButtonTemplate")
    button:SetSize(118, 20)
    button:SetText(T("Guide this quest"))
    button:SetPoint("TOPRIGHT", details, "TOPRIGHT", -4, -4)
    if button.SetFrameLevel and details.GetFrameLevel then button:SetFrameLevel(details:GetFrameLevel() + 10) end
    button:SetScript("OnClick", function()
        local quest = Selected()
        if quest then FG:Try("quest guide", Dynamic.Quest, Dynamic, quest) end
    end)
    button:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(T("Guide this quest"))
        GameTooltip:AddLine(
            T(
                "Pathwright opens a guide for this quest alone: what is left to do, then where to hand it in. It closes itself when the quest is done."
            ),
            1,
            1,
            1,
            true
        )
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    return button
end

FG:On("PLAYER_LOGIN", function() FG:Try("quest guide button", Dynamic.Button) end)
