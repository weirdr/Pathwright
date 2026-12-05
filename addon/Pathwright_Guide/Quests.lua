-- Every quest of the game, for the dynamic guide: what its objectives are, where each is done
-- and who takes it back (QuestData.lua, written by addon/tools/quest_export.py from the game
-- database). A built guide's steps carry this for the quests of their script only; the dynamic
-- guide plans whatever is in the quest log, so it asks here.
--
-- QuestData.lua holds one short string a quest, NPC, object and dungeon, read only when asked
-- for and kept once read:
--
--   q  quest   "level,min,side,classes|starts|ends|objectives"
--   n  NPC     "name|friend|spots"
--   o  object  "name||spots"
--   d  dungeon "name|uiMap,x,y|H:uiMap,x,y|A:uiMap,x,y"
--
--   side        H, A or B (both)
--   starts,ends "n<id>" NPC, "o<id>" object, "i<id>" item, comma separated
--   objectives  ";" separated "idx:type:target:amount:sources"; type k kill, c kill credit (target
--               "id+id"), i item, o object, t talk, x place ("uiMap/x/y"), u not placed;
--               sources "+" separated: "n<id>*<percent>", "o<id>", "v<id>" (vendor)
--   friend      H, A, B or nothing
--   spots       ";" separated "uiMap,x,y,count", biggest group first, or "D<area>" (in a dungeon)
--
-- A place, as everywhere in the addon: { m = uiMap, x = , y = } with x and y from 0 to 100. The
-- places this module gives also say what stands there: kind ("npc", "object"), id, name, count
-- (spawn points of the group), percent (an item's drop chance), vendor, and dungeon (its name)
-- when the place is the entrance of the dungeon the thing is inside of.

local FG = Pathwright

local Quests = {}
FG.Quests = Quests

local FORMAT = 1
local KINDS = { n = "npc", o = "object", i = "item", v = "npc" }
local TYPES = { k = "kill", c = "kill", i = "item", o = "object", t = "talk", x = "place", u = "unknown" }

local cache = { q = {}, n = {}, o = {}, d = {} }

local function Data()
    local data = FG.QuestData
    if data and data.format == FORMAT then return data end
end

--- Whether the quest data is there and of the format this module reads.
function Quests.Ready() return Data() ~= nil end

local function Split(text, sep)
    local out = {}
    if not text or text == "" then return out end
    local from = 1
    while true do
        local at = text:find(sep, from, true)
        if not at then
            out[#out + 1] = text:sub(from)
            return out
        end
        out[#out + 1] = text:sub(from, at - 1)
        from = at + 1
    end
end

local function Raw(key, id)
    local data = Data()
    return data and data[key] and data[key][id]
end

--- A dungeon's entrance for a faction ("H", "A" or nil): { name, m, x, y }, or nil.
function Quests.Dungeon(area, faction)
    local d = cache.d[area]
    if d == nil then
        local raw = Raw("d", area)
        d = false
        if raw then
            local parts = Split(raw, "|")
            d = { name = parts[1], by = {} }
            local function Where(text)
                local m, x, y = (text or ""):match("^(%d+),([%d.]+),([%d.]+)$")
                if m then return { m = tonumber(m), x = tonumber(x), y = tonumber(y) } end
            end
            d.all = Where(parts[2])
            for i = 3, #parts do
                local side, text = parts[i]:match("^(%a):(.*)$")
                if side then d.by[side] = Where(text) end
            end
        end
        cache.d[area] = d
    end
    if not d then return nil end
    local at = (faction and d.by[faction]) or d.all
    if not at then return nil end
    return { name = d.name, m = at.m, x = at.x, y = at.y }
end

--- An NPC or object: { kind, id, name, friend, spots = { { m, x, y, count } }, dungeon = area }.
--- Its spots are empty when it is inside a dungeon. nil when the data has no place for it.
function Quests.Entity(kind, id)
    local key = kind == "npc" and "n" or kind == "object" and "o"
    if not key or not id then return nil end
    local e = cache[key][id]
    if e == nil then
        local raw = Raw(key, id)
        e = false
        if raw then
            local name, friend, spots = raw:match("^(.-)|(.-)|(.*)$")
            e = { kind = kind, id = id, name = name, friend = friend ~= "" and friend or nil, spots = {} }
            local area = spots:match("^D(%d+)$")
            if area then
                e.dungeon = tonumber(area)
            else
                for _, spot in ipairs(Split(spots, ";")) do
                    local m, x, y, count = spot:match("^(%d+),([%d.]+),([%d.]+),(%d+)$")
                    if m then
                        e.spots[#e.spots + 1] =
                            { m = tonumber(m), x = tonumber(x), y = tonumber(y), count = tonumber(count) }
                    end
                end
            end
        end
        cache[key][id] = e
    end
    return e or nil
end

local function Refs(text)
    local out = {}
    for _, ref in ipairs(Split(text, ",")) do
        local k, id = ref:match("^(%a)(%d+)$")
        if k and KINDS[k] then out[#out + 1] = { kind = KINDS[k], id = tonumber(id) } end
    end
    return out
end

local function Objective(text)
    local idx, typ, target, amount, sources = text:match("^(%d+):(%a):([^:]*):(%d*):(.*)$")
    if not idx then return nil end
    local o = { idx = tonumber(idx), type = TYPES[typ] or "unknown", amount = tonumber(amount) or 1 }
    if typ == "k" or typ == "t" or typ == "o" then
        o.targets = { { kind = typ == "o" and "object" or "npc", id = tonumber(target) } }
    elseif typ == "c" then
        o.targets = {}
        for _, id in ipairs(Split(target, "+")) do
            o.targets[#o.targets + 1] = { kind = "npc", id = tonumber(id) }
        end
    elseif typ == "i" then
        o.item = tonumber(target)
        o.targets = {}
        for _, source in ipairs(Split(sources, "+")) do
            local k, id, percent = source:match("^(%a)(%d+)%*?(%d*)$")
            if k and KINDS[k] then
                o.targets[#o.targets + 1] = {
                    kind = KINDS[k],
                    id = tonumber(id),
                    percent = tonumber(percent),
                    vendor = k == "v" or nil,
                }
            end
        end
    elseif typ == "x" then
        local m, x, y = target:match("^(%d+)/([%d.]+)/([%d.]+)$")
        if m then o.place = { m = tonumber(m), x = tonumber(x), y = tonumber(y) } end
    end
    return o
end

--- A quest: { id, level, min, side, classes, starts, ends, objectives }, or nil when the data
--- does not have it. starts and ends are lists of { kind, id }; an objective is
--- { idx, type, amount, item, targets = { { kind, id, percent, vendor } }, place }.
function Quests.Get(id)
    local q = cache.q[id]
    if q == nil then
        local raw = Raw("q", id)
        q = false
        if raw then
            local head, starts, ends, objectives = raw:match("^(.-)|(.-)|(.-)|(.*)$")
            local level, min, side, classes = (head or ""):match("^(%-?%d+),(%-?%d+),(%a),(%d+)$")
            if level then
                q = {
                    id = id,
                    level = tonumber(level),
                    min = tonumber(min),
                    side = side,
                    classes = tonumber(classes),
                    starts = Refs(starts),
                    ends = Refs(ends),
                    objectives = {},
                }
                for _, text in ipairs(Split(objectives, ";")) do
                    local o = Objective(text)
                    if o then q.objectives[#q.objectives + 1] = o end
                end
            end
        end
        cache.q[id] = q
    end
    return q or nil
end

--- Whether a character of `faction` ("H", "A") can deal with the NPC: not one of the other side.
local function Friendly(entity, faction)
    return not faction or not entity.friend or entity.friend == "B" or entity.friend == faction
end

-- The places of one NPC or object, into `out`: its spots, or the entrance of its dungeon.
local function Add(out, target, faction, friendlyOnly)
    local e = Quests.Entity(target.kind, target.id)
    if not e then return end
    if friendlyOnly and not Friendly(e, faction) then return end
    local function Place(at, count, dungeon)
        out[#out + 1] = {
            m = at.m,
            x = at.x,
            y = at.y,
            count = count,
            kind = e.kind,
            id = e.id,
            name = e.name,
            percent = target.percent,
            vendor = target.vendor,
            dungeon = dungeon,
        }
    end
    if e.dungeon then
        local d = Quests.Dungeon(e.dungeon, faction)
        if d then Place(d, 1, d.name) end
        return
    end
    for _, spot in ipairs(e.spots) do
        Place(spot, spot.count)
    end
end

--- Where a quest's objective can be done, the best first as the data ranks them: a list of
--- places (see the top of the file), empty when the data has none. `idx` is the objective's
--- place in the quest log. A vendor is only given when the character's faction can buy from it.
function Quests.ObjectivePlaces(id, idx, faction)
    local out = {}
    local q = Quests.Get(id)
    if not q then return out end
    for _, o in ipairs(q.objectives) do
        if o.idx == idx then
            if o.place then out[#out + 1] = { m = o.place.m, x = o.place.x, y = o.place.y, count = 1 } end
            for _, target in ipairs(o.targets or {}) do
                Add(out, target, faction, target.vendor or o.type == "talk")
            end
        end
    end
    return out
end

--- Where a quest is handed in by a character of `faction`: a list of places, empty when the data
--- has none (or only an item, a quest that ends on its own).
function Quests.TurnInPlaces(id, faction)
    local out = {}
    local q = Quests.Get(id)
    if not q then return out end
    for _, target in ipairs(q.ends) do
        if target.kind ~= "item" then Add(out, target, faction, true) end
    end
    return out
end

--- Where a quest is taken by a character of `faction`.
function Quests.StartPlaces(id, faction)
    local out = {}
    local q = Quests.Get(id)
    if not q then return out end
    for _, target in ipairs(q.starts) do
        if target.kind ~= "item" then Add(out, target, faction, true) end
    end
    return out
end

--- Forget what was read (tests, and a data file loaded again).
function Quests.Forget() cache = { q = {}, n = {}, o = {}, d = {} } end
