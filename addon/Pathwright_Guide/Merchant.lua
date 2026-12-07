-- At a merchant: sell grey items, repair, and buy the food, water and ammo of the character's
-- level, within a budget.
--
-- Food and water go by tier: the level an item asks for, by the game's steps (1, 5, 15, 25, 35,
-- 45...). Only the best tier the character can use is ever bought: never an item above its
-- level, never one of a tier below, even when the merchant sells nothing better. Every food (or
-- water) of that tier in the bags counts toward the amount to keep, whatever the item: with 23
-- of one water and 40 to keep, 17 of another of the same tier are bought, not 40.

local FG = Pathwright
local T = FG.T

-- Vendor supplies by required level: { level, itemID }, one list per family.
local FOOD = {
    { { 1, 4540 }, { 5, 4541 }, { 15, 4542 }, { 25, 4544 }, { 35, 4601 }, { 45, 8950 } }, -- bread
    { { 1, 117 }, { 5, 2287 }, { 15, 3770 }, { 25, 3771 }, { 35, 4599 }, { 45, 8952 } }, -- meat
    { { 1, 2070 }, { 5, 414 }, { 15, 422 }, { 25, 1707 }, { 35, 3927 }, { 45, 8932 } }, -- cheese
    { { 1, 4536 }, { 5, 4537 }, { 15, 4538 }, { 25, 4539 }, { 35, 4602 }, { 45, 8953 } }, -- fruit
    { { 1, 787 }, { 5, 4592 }, { 15, 4593 }, { 25, 4594 }, { 35, 21552 }, { 45, 8957 } }, -- fish
    { { 1, 4604 }, { 5, 4605 }, { 15, 4606 }, { 25, 4607 }, { 35, 4608 }, { 45, 8948 } }, -- mushrooms
}
local WATER = { { { 1, 159 }, { 5, 1179 }, { 15, 1205 }, { 25, 1708 }, { 35, 1645 }, { 45, 8766 } } }
local ARROWS = { { { 1, 2512 }, { 10, 2515 }, { 25, 3030 }, { 40, 11285 } } }
local BULLETS = { { { 1, 2516 }, { 10, 2519 }, { 25, 3033 }, { 40, 11284 } } }
local NO_MANA = { WARRIOR = true, ROGUE = true }

--- Share of the character's money the automatic purchases may spend.
local BUDGET = 0.3

local function Money(copper) return GetCoinTextureString and GetCoinTextureString(copper) or tostring(copper) end

local function SellJunk()
    if not C_Container then return end
    local total = 0
    for bag = 0, 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.quality == 0 and not info.hasNoValue then
                local price = select(11, FG.ItemInfo(info.itemID)) or 0
                total = total + price * (info.stackCount or 1)
                C_Container.UseContainerItem(bag, slot)
            end
        end
    end
    if total > 0 then FG:Print(T("grey items sold: %s"), Money(total)) end
end

local function Repair()
    if not CanMerchantRepair or not CanMerchantRepair() then return end
    local cost, can = GetRepairAllCost()
    if can and cost > 0 and cost <= GetMoney() then
        RepairAllItems()
        FG:Print(T("repaired: %s"), Money(cost))
    end
end

--- Price, units per purchase and stock left (-1: unlimited) of the merchant's item at `index`:
--- the modern API (WoW Forever) has its table, Classic and TBC the old function.
local function MerchantItem(index)
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local info = C_MerchantFrame.GetItemInfo(index)
        if not info then return nil end
        return info.price, info.stackCount, info.numAvailable
    end
    local _, _, price, quantity, available = GetMerchantItemInfo(index)
    return price, quantity, available
end

-- Food and water --------------------------------------------------------------------------------

-- The levels at which a new tier of food and water starts.
local TIERS = { 1, 5, 15, 25, 35, 45, 55, 65, 75, 85 }
-- The last tier every game has at a merchant's: above it, a tier is the character's only once a
-- merchant is seen selling it (a game that stops at 60 has none).
local COMMON_TIER = 45
-- Spells every plain food and every plain water cast, whatever the item: their names, in the
-- game's language, tell an item we have no list of (another game's, a new one) from the rest.
local FOOD_SPELL, DRINK_SPELL = 433, 430
-- What restores health and mana at once (a mage's table) is food and water: "both".
local BOTH_SPELL = 167152

--- The tier of an item asking for level `need`.
local function Tier(need)
    local tier = TIERS[1]
    for _, start in ipairs(TIERS) do
        if start <= (need or 1) then tier = start end
    end
    return tier
end

-- The items listed above: item -> { kind = "food" | "water", level }.
local KNOWN = {}
for kind, families in pairs({ food = FOOD, water = WATER }) do
    for _, family in ipairs(families) do
        for _, entry in ipairs(family) do
            KNOWN[entry[2]] = { kind = kind, level = entry[1] }
        end
    end
end
-- What the game told of the other items: item -> { kind, level }, false for what is neither.
local told = {}

local function SpellName(id)
    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(id)
        return info and info.name or nil
    end
    return GetSpellInfo and (GetSpellInfo(id)) or nil
end

local function ItemSpell(item)
    local spell = (C_Item and C_Item.GetItemSpell) or GetItemSpell
    if not spell then return nil end
    local ok, name = pcall(spell, item)
    return ok and name or nil
end

--- Whether item `id` is food or water, and the level it asks for: "food" | "water" | "both", level. Nil
--- for anything else; nil, nil, true when the game has not loaded the item yet (asked again).
local function Classify(id)
    local known = KNOWN[id]
    if known then return known.kind, known.level end
    local seen = told[id]
    if seen ~= nil then
        if seen then return seen.kind, seen.level end
        return nil
    end
    -- Only a consumable can be either (class 0), which the game says without loading the item.
    local classID = select(6, FG.ItemInfoInstant(id))
    if classID ~= nil and classID ~= 0 then
        told[id] = false
        return nil
    end
    local name, _, _, _, need = FG.ItemInfo(id)
    if not name then return nil, nil, true end
    local food, drink, both = SpellName(FOOD_SPELL), SpellName(DRINK_SPELL), SpellName(BOTH_SPELL)
    if not food and not drink then return nil end
    local spell = ItemSpell(id)
    local kind = spell and ((spell == food and "food") or (spell == drink and "water") or (spell == both and "both")) or nil
    told[id] = kind and { kind = kind, level = need or 1 } or false
    if kind then return kind, need or 1 end
    return nil
end
-- The food and water window (Consumables.lua) sorts the bags with it too.
FG.FoodKind = Classify

--- How many of `kind` the bags hold that the character can use, of tier `best` or above: every
--- item counts, whichever it is (another merchant's, a mage's, one that was cooked).
local function Carried(kind, best, level)
    local total = 0
    for id, known in pairs(KNOWN) do
        if known.kind == kind and known.level <= level and Tier(known.level) >= best then
            total = total + (FG.ItemCount(id) or 0)
        end
    end
    if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo) then return total end
    for bag = 0, 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local id = info and info.itemID
            if id and not KNOWN[id] then
                local is, need = Classify(id)
                if (is == kind or is == "both") and need <= level and Tier(need) >= best then
                    total = total + (info.stackCount or 1)
                end
            end
        end
    end
    return total
end

--- The merchant's food and water the character can use: { food = { offer... }, water = {...} },
--- an offer being { index, id, level, unit (price of one), each (sold by so many), left (-1:
--- no limit) }. Second value: true when the game has not loaded one of its items yet.
local function Offers()
    local level = UnitLevel("player")
    local offers, waiting = { food = {}, water = {} }, false
    for i = 1, GetMerchantNumItems() do
        local id = GetMerchantItemID and GetMerchantItemID(i)
        if id then
            local kind, need, wait = Classify(id)
            waiting = waiting or wait == true
            if offers[kind] and need <= level then
                local price, quantity, available = MerchantItem(i)
                local each = math.max(1, quantity or 1)
                table.insert(offers[kind], {
                    index = i,
                    id = id,
                    level = need,
                    unit = (price or 0) / each,
                    each = each,
                    left = available or -1,
                })
            end
        end
    end
    return offers, waiting
end

--- The best tier of `kind` the character can use: its level's, or a higher one this merchant
--- sells (above the tiers every game has).
local function BestTier(list, level)
    local best = Tier(math.min(level, COMMON_TIER))
    for _, offer in ipairs(list) do
        best = math.max(best, Tier(offer.level))
    end
    return best
end

--- Buy food or water (`kind`) up to `want` in the bags, counting what is there of the best tier,
--- from this merchant's item of that tier (none: nothing is bought), within `budget`. Returns
--- the money spent.
local function StockTier(kind, list, want, budget)
    if not want or want <= 0 then return 0 end
    local level = UnitLevel("player")
    local best = BestTier(list, level)
    -- Of the best tier: the item asking for the highest level, then the one already carried (it
    -- stacks), then the cheapest.
    local pick, carried
    for _, offer in ipairs(list) do
        if Tier(offer.level) == best then
            local have = FG.ItemCount(offer.id) or 0
            local better = not pick
                or offer.level > pick.level
                or (offer.level == pick.level and (have > carried or (have == carried and offer.unit < pick.unit)))
            if better then
                pick, carried = offer, have
            end
        end
    end
    if not pick then return 0 end
    local missing = want - Carried(kind, best, level)
    missing = math.min(missing, math.floor(budget / math.max(1, pick.unit)))
    if pick.left >= 0 then missing = math.min(missing, pick.left * pick.each) end
    -- Sold by several at once: whole lots only, never above the amount to keep.
    missing = math.floor(missing / pick.each) * pick.each
    if missing <= 0 then return 0 end
    local stack = 1
    if GetMerchantItemMaxStack then
        stack = GetMerchantItemMaxStack(pick.index)
    elseif C_MerchantFrame and C_MerchantFrame.GetMerchantItemMaxStack then
        stack = C_MerchantFrame.GetMerchantItemMaxStack(pick.index)
    end
    stack = math.max(pick.each, math.floor(math.max(1, stack or 1) / pick.each) * pick.each)
    local bought = 0
    while missing > 0 do
        local n = math.min(missing, stack)
        BuyMerchantItem(pick.index, n)
        missing = missing - n
        bought = bought + n
    end
    FG:Print(T("bought: %d × %s"), bought, FG.ItemInfo(pick.id) or ("item " .. pick.id))
    return bought * pick.unit
end

-- Ammunition -------------------------------------------------------------------------------------

--- Best item of these families the character can use, among those the merchant sells:
--- merchant index, item ID, stack size, price per unit.
local function BestOffer(families)
    local level = UnitLevel("player")
    local sold = {}
    for i = 1, GetMerchantNumItems() do
        local id = GetMerchantItemID and GetMerchantItemID(i)
        if id then sold[id] = i end
    end
    local best
    for _, family in ipairs(families) do
        for _, entry in ipairs(family) do
            local need, id = entry[1], entry[2]
            if need <= level and sold[id] and (not best or need > best.level) then
                local price, quantity = MerchantItem(sold[id])
                best = {
                    index = sold[id],
                    id = id,
                    level = need,
                    unit = (price or 0) / math.max(1, quantity or 1),
                    ids = family,
                }
            end
        end
    end
    return best
end

--- Buy up to `want` units of the best ammunition of these families (those of its family already
--- in the bags count), within what is left of the budget. Returns the money spent.
local function Stock(families, want, budget)
    local offer = BestOffer(families)
    if not offer or want <= 0 then return 0 end
    local have = 0
    for _, entry in ipairs(offer.ids) do
        if entry[1] >= offer.level - 10 then have = have + (FG.ItemCount(entry[2]) or 0) end
    end
    local missing = math.min(want - have, math.floor(budget / math.max(1, offer.unit)))
    local stack = 1
    if GetMerchantItemMaxStack then
        stack = GetMerchantItemMaxStack(offer.index)
    elseif C_MerchantFrame and C_MerchantFrame.GetMerchantItemMaxStack then
        stack = C_MerchantFrame.GetMerchantItemMaxStack(offer.index)
    end
    stack = math.max(1, stack or 1)
    local bought = 0
    while missing > 0 do
        local n = math.min(missing, stack)
        BuyMerchantItem(offer.index, n)
        missing = missing - n
        bought = bought + n
    end
    if bought > 0 then
        local name = FG.ItemInfo(offer.id) or ("item " .. offer.id)
        FG:Print(T("bought: %d × %s"), bought, name)
    end
    return bought * offer.unit
end

-- The merchant's window is open; how many times its items were waited for.
local open, RETRIES = false, 6

local function Supplies(tries)
    if not open then return end
    -- An item the game has not loaded cannot be told from the rest: a moment later, once (buying
    -- twice in a row would count the bags before the first purchase is in them).
    local offers, waiting = Offers()
    if waiting and (tries or 0) < RETRIES and C_Timer and C_Timer.After then
        return C_Timer.After(0.3, function() Supplies((tries or 0) + 1) end)
    end
    local budget = GetMoney() * BUDGET
    local _, class = UnitClass("player")
    budget = budget - StockTier("food", offers.food, FG:Get("suppliesFood"), budget)
    if not NO_MANA[class] then budget = budget - StockTier("water", offers.water, FG:Get("suppliesWater"), budget) end
    if class == "HUNTER" then
        local ranged = GetInventoryItemID("player", 18)
        local subclass = ranged and select(7, FG.ItemInfoInstant(ranged))
        -- Guns (3) shoot bullets; bows (2) and crossbows (18) arrows.
        Stock(subclass == 3 and BULLETS or ARROWS, FG:Get("suppliesAmmo"), budget)
    end
end

--- The items the guide still has to buy for its quests, when this merchant sells them (as many
--- as it has of a limited supply), whatever vendor the guide planned: a vendor out of stock is
--- made up for at the next one met.
local function QuestItems()
    local wanted = FG.Guide and FG.Guide:Purchases() or {}
    if not next(wanted) then return end
    for i = 1, GetMerchantNumItems() do
        local id = GetMerchantItemID and GetMerchantItemID(i)
        local want = id and wanted[id]
        if want then
            local price, quantity, available = MerchantItem(i)
            local missing = want - (FG.ItemCount(id) or 0)
            local each = math.max(1, quantity or 1)
            local buys = math.ceil(missing / each)
            if available and available >= 0 then buys = math.min(buys, available) end
            buys = math.min(buys, math.floor(GetMoney() / math.max(1, price or 0)))
            for _ = 1, buys do
                BuyMerchantItem(i)
            end
            if buys > 0 then
                FG:Print(T("bought for a quest: %d × %s"), buys * each, FG.ItemInfo(id) or ("item " .. id))
            elseif missing > 0 and available == 0 then
                FG:Print(T("out of stock here: %s"), FG.ItemInfo(id) or ("item " .. id))
            end
        end
    end
end

FG:On("MERCHANT_SHOW", function()
    open = true
    if IsShiftKeyDown() then return end
    QuestItems()
    if FG:Get("autoSellJunk") then SellJunk() end
    if FG:Get("autoRepair") then Repair() end
    if FG:Get("autoSupplies") then Supplies() end
end)

FG:On("MERCHANT_CLOSED", function() open = false end)
