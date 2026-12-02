-- Quest dialog automation (accept, turn in, rewards) and fast looting.
-- Holding Shift while talking to an NPC disables the quest automation.

local FG = Pathwright

local QuestLog = FG.QuestLog

local function Skip() return IsShiftKeyDown() end

--- Whether taking quest `questID` starts an escort or an event at once, the game asking the rest
--- of the party to join: the game's own list of them (StatsData.lua, for any guide), or the
--- guide's step saying so (a guide the app made).
local function StartsAtOnce(questID)
    local list = FG.StatsData and FG.StatsData.shared
    if questID and list and list:find("|" .. questID .. "|", 1, true) then return true end
    return FG.Guide ~= nil and FG.Guide:IsEscort(questID)
end

-- Told at most this often that an escort waits for a member (seconds).
local WAIT_NOTICE = 30
local noticed = {}

--- Whether an escort or an event may be accepted by itself (the setting `autoAcceptEscort`): by
--- a player alone at once; in a party, once every member running the addon who is here can take
--- it too (Party:EscortWaits: a member still handing in the quest it needs would be left
--- behind). Nobody leads: each member waits for the others, and all accept it when the last one
--- is offered it. Never in a raid.
local function MayStart(questID)
    if not FG:Get("autoAcceptEscort") then return false end
    if not (IsInGroup and IsInGroup()) then return true end
    if IsInRaid and IsInRaid() then return false end
    local party = FG.Party
    if not party then return true end
    local waits = party.EscortWaits and party:EscortWaits(questID) or {}
    if #waits == 0 then return true end
    local now = GetTime()
    if now - (noticed[questID] or -WAIT_NOTICE) >= WAIT_NOTICE then
        noticed[questID] = now
        FG:Print(
            FG.T("Escort not accepted yet: waiting for %s to be offered the quest. Accept it yourself to start now."),
            table.concat(waits, ", ")
        )
    end
    return false
end

--- Whether a quest would be accepted automatically, the escorts' own rule aside: with "only the
--- guide's quests", one the guide still takes.
local function Takes(questID)
    if not FG:Get("autoAccept") then return false end
    if FG:Get("routeQuestsOnly") then return FG.Guide ~= nil and FG.Guide:WantsQuest(questID) end
    return true
end

--- Whether a quest may be accepted automatically. An escort or an event starts at once: only
--- for who may start it (MayStart). Handing a quest in is never held back.
local function Wanted(questID)
    if not Takes(questID) then return false end
    return not StartsAtOnce(questID) or MayStart(questID)
end

-- The escorts and events a quest giver offered us: the other members wait for that before they
-- accept one (Party:EscortWaits).
local offered = {}

--- A quest giver offers quest `questID`: said to the party when it is an escort or an event.
local function Offered(questID)
    if type(questID) ~= "number" or questID <= 0 or offered[questID] or not StartsAtOnce(questID) then return end
    offered[questID] = true
    if FG.Party and FG.Party.EscortTell then FG.Party:EscortTell(questID, "r") end
end

-- What Party.lua, loaded after this file, asks of it about escorts.
local Escort = {}
FG.Escort = Escort

--- Where we stand on an escort a member asks about: "r" (we can take it: offered, or in the
--- log), "d" (not to be waited for: done, or not one we would take by ourselves), "w" (we would
--- take it and no quest giver offered it yet: the quest it needs is still to hand in).
function Escort.State(questID)
    if offered[questID] or QuestLog.IsOnQuest(questID) then return "r" end
    if QuestLog.IsQuestFlaggedCompleted(questID) then return "d" end
    if not FG:Get("autoAcceptEscort") or not Takes(questID) then return "d" end
    return "w"
end

local function Gossip()
    for _, q in ipairs(C_GossipInfo.GetAvailableQuests()) do
        Offered(q.questID)
    end
    if Skip() then return end
    if FG:Get("autoTurnIn") then
        for _, q in ipairs(C_GossipInfo.GetActiveQuests()) do
            if q.isComplete then
                C_GossipInfo.SelectActiveQuest(q.questID)
                return
            end
        end
    end
    for _, q in ipairs(C_GossipInfo.GetAvailableQuests()) do
        if Wanted(q.questID) and not q.repeatable then
            C_GossipInfo.SelectAvailableQuest(q.questID)
            return
        end
    end
end

local function Greeting()
    for i = 1, GetNumAvailableQuests() do
        Offered((select(5, GetAvailableQuestInfo(i))))
    end
    if Skip() then return end
    if FG:Get("autoTurnIn") then
        for i = 1, GetNumActiveQuests() do
            local _, isComplete = GetActiveTitle(i)
            if isComplete then
                SelectActiveQuest(i)
                return
            end
        end
    end
    for i = 1, GetNumAvailableQuests() do
        local _, _, isRepeatable, _, questID = GetAvailableQuestInfo(i)
        -- Without the quest's ID (older clients), it is opened: its dialog tells whether to take it.
        local known = questID and questID > 0
        local open = (known and Wanted(questID)) or (not known and FG:Get("autoAccept"))
        if open and not isRepeatable then
            SelectAvailableQuest(i)
            return
        end
    end
end

local function Detail()
    Offered(GetQuestID())
    if Skip() then return end
    -- Quests taken on sight came with Cataclysm: Classic and TBC have neither the case nor the function.
    if QuestGetAutoAccept and QuestGetAutoAccept() then
        AcknowledgeAutoAcceptQuest()
    elseif Wanted(GetQuestID()) then
        AcceptQuest()
    end
end

-- The quest giver's window last opened: judged again when a member says it can take an escort
-- we held back, while that window is still shown.
local view
FG:On("GOSSIP_SHOW", function()
    view = "gossip"
    Gossip()
end)
FG:On("QUEST_GREETING", function()
    view = "greeting"
    Greeting()
end)
FG:On("QUEST_DETAIL", function()
    view = "detail"
    Detail()
end)

local function Shown(name)
    local frame = _G[name]
    return frame ~= nil and frame.IsShown ~= nil and frame:IsShown() and true or false
end

--- A member answered about escort `questID`, or had the time to: our open window is judged
--- again, and the escort accepted when nobody is waited for any more.
function Escort.Changed(questID)
    if not (IsInGroup and IsInGroup()) then return end
    if view == "detail" then
        local panel = QuestFrameDetailPanel == nil or Shown("QuestFrameDetailPanel")
        if Shown("QuestFrame") and panel and GetQuestID() == questID then Detail() end
    elseif view == "gossip" then
        if Shown("GossipFrame") then Gossip() end
    elseif view == "greeting" then
        if Shown("QuestFrame") and Shown("QuestFrameGreetingPanel") then Greeting() end
    end
end

-- A party member started an escort or an event: the game asks whether to join it. Answered yes
-- by itself, as the quest would have been accepted (the settings `autoAccept` and
-- `autoAcceptEscort`; with "only the guide's quests", a quest the guide still takes, known here
-- by its title alone). The member whose quest giver's window was closed when the others accepted
-- it is not left behind. Never in a raid.
local function HidePrompt()
    if StaticPopup_Hide then StaticPopup_Hide("QUEST_ACCEPT") end
end

FG:On("QUEST_ACCEPT_CONFIRM", function(_, title)
    if not FG:Get("autoAccept") or not FG:Get("autoAcceptEscort") or not ConfirmAcceptQuest then return end
    if not (IsInGroup and IsInGroup()) or (IsInRaid and IsInRaid()) then return end
    if FG:Get("routeQuestsOnly") then
        local guide = FG.Guide
        if not (guide and guide.WantsTitle and guide:WantsTitle(FG.Readable(title))) then return end
    end
    ConfirmAcceptQuest()
    -- The game's own window for the question, shown before or after us.
    HidePrompt()
    if C_Timer then C_Timer.After(0, HidePrompt) end
end)

-- An item that starts a quest the guide takes (a note, a head, a flask dropped by a mob): used as
-- soon as it is in the bags, which opens its quest, accepted above like any other. Not in combat
-- (the game refuses), nor at a merchant, the bank, the mail, a trade or the auction house, where
-- using an item sells it or puts it there. Tried again every few seconds at most: a full quest
-- log, or a quest the game does not offer yet, must not use the item on every bag change.
local ITEM_RETRY = 10
local itemTried = {}
local BUSY = { "MerchantFrame", "BankFrame", "MailFrame", "TradeFrame", "AuctionFrame", "AuctionHouseFrame", "QuestFrame" }

local function StartItemQuest()
    if not FG:Get("autoAccept") or FG.Guide == nil or Skip() then return end
    if not (C_Container and C_Container.UseContainerItem and C_Container.GetContainerItemID) then return end
    if InCombatLockdown() or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) then return end
    for _, name in ipairs(BUSY) do
        local window = _G[name]
        if window and window.IsShown and window:IsShown() then return end
    end
    local items = FG.Guide:ItemQuests()
    if next(items) == nil then return end
    local now = GetTime()
    for bag = 0, 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local id = C_Container.GetContainerItemID(bag, slot)
            if id and items[id] and now - (itemTried[id] or -ITEM_RETRY) >= ITEM_RETRY then
                itemTried[id] = now
                C_Container.UseContainerItem(bag, slot)
                return
            end
        end
    end
end

FG:On("BAG_UPDATE_DELAYED", StartItemQuest)
FG:On("PLAYER_REGEN_ENABLED", StartItemQuest)
FG:On("LOOT_CLOSED", StartItemQuest)

FG:On("QUEST_PROGRESS", function()
    if FG:Get("autoTurnIn") and not Skip() and IsQuestCompletable() then CompleteQuest() end
end)

--- Reward choice with the best vendor price, or nil when item data is not loaded yet.
local function BestReward(choices)
    local best, bestPrice = nil, -1
    for i = 1, choices do
        local link = GetQuestItemLink("choice", i)
        local price = link and select(11, FG.ItemInfo(link))
        if not price then return nil end
        if price > bestPrice then
            best, bestPrice = i, price
        end
    end
    return best
end

FG:On("QUEST_COMPLETE", function()
    if not FG:Get("autoTurnIn") or Skip() then return end
    local choices = GetNumQuestChoices()
    if choices <= 1 then
        GetQuestReward(choices)
    elseif FG:Get("autoReward") then
        -- The guide's choice first, else the best equipment upgrade, else the best vendor price.
        local choice = (FG.Gear and (FG.Gear:PlannedChoice(choices) or FG.Gear:BestChoice(choices)))
            or BestReward(choices)
        if choice then GetQuestReward(choice) end
    end
end)

-- Fast loot: take every slot as soon as the loot is ready, when auto loot applies.
local lastLoot = 0
FG:On("LOOT_READY", function(autoLoot)
    if not FG:Get("fastLoot") then return end
    local auto = autoLoot or (GetCVarBool("autoLootDefault") ~= IsModifiedClick("AUTOLOOTTOGGLE"))
    if not auto or GetTime() - lastLoot < 0.3 then return end
    lastLoot = GetTime()
    -- The collector reads the loot window first: once taken, the slots are gone.
    if FG.Collector then FG:Try("LOOT_READY collector", FG.Collector.ReadLoot, FG.Collector) end
    if FG.Stats then FG:Try("LOOT_READY stats", FG.Stats.ReadLoot, FG.Stats) end
    for slot = GetNumLootItems(), 1, -1 do
        LootSlot(slot)
    end
end)

-- Class trainer: learn every available spell we can afford, one at a time (the list
-- refreshes after each purchase). With `trainUseful`, only the spells the guide counts for
-- leveling (the route's list), when the route has one.
local training = false

--- Names of the spells worth learning (nil: all of them).
local function Useful()
    if not FG:Get("trainUseful") then return nil end
    local route = FG.Guide and FG.Guide:Route()
    if not route or not route.spells or #route.spells == 0 then return nil end
    local names = {}
    for _, id in ipairs(route.spells) do
        local name = FG.SpellName(id)
        if name then names[name] = true end
    end
    return names
end

local function BuyNext()
    if not training then return end
    local useful = Useful()
    for i = 1, GetNumTrainerServices() do
        local name, serviceType = GetTrainerServiceInfo(i)
        if serviceType == "available" and GetTrainerServiceCost(i) <= GetMoney() and (not useful or useful[name]) then
            BuyTrainerService(i)
            C_Timer.After(0.4, BuyNext)
            return
        end
    end
    training = false
end

FG:On("TRAINER_SHOW", function()
    if FG:Get("autoTrain") and not Skip() and not IsTradeskillTrainer() then
        training = true
        C_Timer.After(0.2, BuyNext)
    end
end)

FG:On("TRAINER_CLOSED", function() training = false end)

-- Flight master: when the current step is a flight, take it to the step's destination (hold
-- Shift to choose by hand).
FG:On("TAXIMAP_OPENED", function()
    if not FG:Get("autoFly") or IsShiftKeyDown() or not FG.Guide then return end
    local route = FG.Guide:Route()
    local step = route and route.steps[FG.Guide:CurrentStep()]
    if not step or step.k ~= "fly" then return end
    local slot, reachable = FG.Taxi.Slot(step)
    if slot and reachable then TakeTaxiNode(slot) end
end)
