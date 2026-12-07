-- The food and water window (setting `consumables`, off by default): up to three buttons, each
-- turned on by a setting of its own: the best food (`consumablesFood`), the best drink
-- (`consumablesDrink`), and one that eats and drinks with the same click (`consumablesBoth`: a
-- macro using both, as the game lets one sit and do both). "Best" is the highest tier the
-- character may use: the highest level needed (not above the character's), then the highest item
-- level; between equals, the smaller stack first (it frees a bag slot sooner). The drink's button
-- is only there for a character with mana; without mana, the button for both only eats.
--
-- What is food and what is drink, the merchant's restocking tells (FG.FoodKind, Merchant.lua): its
-- lists, else the spell the item casts, "Food" or "Drink" in the game's language (a mage's table,
-- "Refreshment", is both).
--
-- The buttons are secure (an item is used only by such a button), so the window is made, moved,
-- shown and its buttons given their item out of combat only; a change during a fight waits for
-- its end. The counts and cooldowns move on at any time.

local FG = Pathwright
local T = FG.T
local Skin = FG.Skin

local Consumables = {}
FG.Consumables = Consumables

local SIZE = 32
local GAP = 4
local GRIP = 8
local DEFAULT_POINT = { "BOTTOM", "UIParent", "BOTTOM", 260, 120 }
local EMPTY = {
    food = "Interface\\Icons\\INV_Misc_Food_15",
    drink = "Interface\\Icons\\INV_Drink_07",
    both = "Interface\\Icons\\INV_Misc_Food_15",
}
-- The buttons, in the window's order: kind, the name the key bindings click, its setting.
local KINDS = {
    { kind = "food", name = "PWFood", setting = "consumablesFood" },
    { kind = "drink", name = "PWDrink", setting = "consumablesDrink" },
    { kind = "both", name = "PWBoth", setting = "consumablesBoth" },
}

local frame
local buttons = {}
-- The buttons by kind ("food", "drink", "both"), once made.
Consumables.buttons = buttons
-- The food and the drink each button uses (tables of their own: nothing kept in the frame's
-- fields).
local foodOf, drinkOf = {}, {}

--- The food and the drink button `b` uses (see Scan), each nil when it uses none.
function Consumables.ItemsOf(b) return foodOf[b], drinkOf[b] end

--- The window, once made.
function Consumables.Frame() return frame end

local function Readable(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

-- One bag slot: item id, link. Both forms of the game's call (a table on the newer clients).
local function Slot(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local info = C_Container.GetContainerItemInfo(bag, slot)
        if type(info) == "table" then return info.itemID, info.hyperlink end
        return nil
    end
    if GetContainerItemInfo then
        local _, _, _, _, _, _, link, _, _, id = GetContainerItemInfo(bag, slot)
        return id, link
    end
end

local function SlotCount(bag)
    local count = (C_Container and C_Container.GetContainerNumSlots or GetContainerNumSlots or function() return 0 end)(
        bag
    )
    return tonumber(Readable(count)) or 0
end

-- An item's icon before the game knows the rest of it.
local function Icon(id)
    local ok, _, _, _, _, icon = pcall(FG.ItemInfoInstant, id)
    return ok and icon or nil
end

--- The food and drinks in the bags: a list of { id, kind ("food", "drink" or "both"), level
--- (needed), itemLevel, count, texture }, each item once. Also returns whether the game did not
--- know an item yet (it is asked for, GET_ITEM_INFO_RECEIVED then refreshes).
function Consumables.Scan()
    local out, seen, unknown = {}, {}, false
    if not FG.FoodKind then return out, unknown end
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, SlotCount(bag) do
            local id = Slot(bag, slot)
            id = tonumber(Readable(id))
            if id and not seen[id] then
                seen[id] = true
                local kind, need, waiting = FG.FoodKind(id)
                unknown = unknown or waiting == true
                if kind then
                    local name, _, _, itemLevel, _, _, _, _, _, texture = FG.ItemInfo(id)
                    out[#out + 1] = {
                        id = id,
                        name = name,
                        kind = kind == "water" and "drink" or kind,
                        level = tonumber(need) or 1,
                        itemLevel = tonumber(itemLevel) or 0,
                        count = tonumber(FG.ItemCount(id)) or 0,
                        texture = texture or Icon(id),
                    }
                end
            end
        end
    end
    return out, unknown
end

--- The best of `items` (see Scan) for a character of level `level`: { food = item, drink = item },
--- either nil when there is none it may use.
function Consumables.Pick(items, level)
    local best = {}
    local function Better(a, b)
        if not b then return true end
        if a.level ~= b.level then return a.level > b.level end
        if a.itemLevel ~= b.itemLevel then return a.itemLevel > b.itemLevel end
        if a.count ~= b.count then return a.count < b.count end
        return a.id < b.id
    end
    for _, item in ipairs(items) do
        if item.count > 0 and item.level <= level then
            for _, kind in ipairs(item.kind == "both" and { "food", "drink" } or { item.kind }) do
                if Better(item, best[kind]) then best[kind] = item end
            end
        end
    end
    return best
end

--- Whether the character has mana (a drink is of use to it).
function Consumables.UsesMana()
    if not UnitPowerMax then return true end
    local max = tonumber(Readable(UnitPowerMax("player", 0)))
    return max == nil or max > 0
end

local function Tooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local food, drink = foodOf[self], drinkOf[self]
    if self.kind == "both" then
        GameTooltip:SetText(T("Eat and drink"))
        GameTooltip:AddLine(food and food.name or T("No food in your bags"), 1, 1, 1)
        if Consumables.UsesMana() then
            GameTooltip:AddLine(drink and drink.name or T("No drink in your bags"), 1, 1, 1)
        end
    elseif food or drink then
        GameTooltip:SetHyperlink("item:" .. (food or drink).id)
    else
        GameTooltip:SetText(self.kind == "food" and T("No food in your bags") or T("No drink in your bags"))
    end
    GameTooltip:Show()
end

local function Button(kind, name)
    local b = CreateFrame("Button", name, frame, "SecureActionButtonTemplate")
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetSize(SIZE, SIZE)
    b.kind = kind
    b.icon = Skin:Track(b:CreateTexture(nil, "ARTWORK"))
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.cooldown = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cooldown:SetAllPoints(b.icon)
    -- Its count (the food's, on the button for both), and the drink's above it on that button.
    b.count = Skin:Text(b, 11, "text")
    b.count:SetJustifyH("RIGHT")
    b.count:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 2)
    b.drinks = Skin:Text(b, 11, "text")
    b.drinks:SetJustifyH("RIGHT")
    b.drinks:SetPoint("TOPRIGHT", b, "TOPRIGHT", -1, -2)
    b:SetScript("OnEnter", Tooltip)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    buttons[kind] = b
    return b
end

local function Create()
    if frame or not CreateFrame then return frame end
    frame = CreateFrame("Frame", "PathwrightConsumables", FG.UIRoot, "BackdropTemplate")
    frame:SetClampedToScreen(true)
    -- Moved by its edge (the buttons are secure: no drag on them).
    FG:Draggable(frame, function(self)
        local state = FG.Guide and FG.Guide:State()
        if state then state.consumablesPoint = FG.PinTopLeft(self) or state.consumablesPoint end
    end)
    FG:Try("food and water skin", Skin.Style, Skin, frame, "panel")
    for _, k in ipairs(KINDS) do
        Button(k.kind, k.name)
    end
    frame:Hide()
    return frame
end

-- Give a button its food and drink (out of combat): both used by one click when it has both, the
-- one it has else; dimmed when it has neither.
local function Arm(b, food, drink)
    foodOf[b], drinkOf[b] = food, drink
    local one = food or drink
    if food and drink then
        b:SetAttribute("type", "macro")
        b:SetAttribute("macrotext", "/use item:" .. food.id .. "\n/use item:" .. drink.id)
        b:SetAttribute("item", nil)
    elseif one then
        b:SetAttribute("type", "item")
        b:SetAttribute("item", "item:" .. one.id)
        b:SetAttribute("macrotext", nil)
    else
        b:SetAttribute("type", nil)
        b:SetAttribute("item", nil)
        b:SetAttribute("macrotext", nil)
    end
    b.icon:SetTexture(one and one.texture or EMPTY[b.kind])
    b.icon:SetDesaturated(one == nil)
    b:SetAlpha(one and 1 or 0.45)
end

--- The counts on the icons (at any time).
function Consumables:Counts()
    local function Count(item)
        local count = item and tonumber(FG.ItemCount(item.id)) or 0
        return item and count > 1 and tostring(count) or ""
    end
    for _, b in pairs(buttons) do
        local food, drink = foodOf[b], drinkOf[b]
        if food and drink then
            b.count:SetText(Count(food))
            b.drinks:SetText(Count(drink))
        else
            b.count:SetText(Count(food or drink))
            b.drinks:SetText("")
        end
    end
end

--- The cooldown spinners (at any time).
function Consumables:Cooldowns()
    local read = C_Container and C_Container.GetItemCooldown or GetItemCooldown
    if not read or not frame or not frame:IsShown() then return end
    for _, b in pairs(buttons) do
        local item = foodOf[b] or drinkOf[b]
        if item and b:IsShown() then
            local start, duration = read(item.id)
            if start then b.cooldown:SetCooldown(start, duration or 0) end
        end
    end
end

--- Show the window with the buttons asked for, or hide it (setting off, no button asked for, the
--- addon's windows hidden). In a fight, done when it ends.
function Consumables:Refresh()
    if InCombatLockdown() then
        self.pending = true
        if frame then self:Counts() end
        return
    end
    self.pending = nil
    local mana = Consumables.UsesMana()
    local shown = {}
    for _, k in ipairs(KINDS) do
        if FG:Get(k.setting) and (k.kind ~= "drink" or mana) then shown[#shown + 1] = k.kind end
    end
    if not (FG:Get("consumables") and FG:Get("uiShown")) or #shown == 0 then
        if frame then frame:Hide() end
        return
    end
    if not Create() then return end
    local items = Consumables.Scan()
    -- At a level up the game may still give the old level: the event's is taken then.
    local level = math.max(tonumber(Readable(UnitLevel("player"))) or 1, self.level or 0)
    local best = Consumables.Pick(items, level)
    Arm(buttons.food, best.food, nil)
    Arm(buttons.drink, nil, best.drink)
    Arm(buttons.both, best.food, mana and best.drink or nil)
    for _, b in pairs(buttons) do
        b:Hide()
        b:ClearAllPoints()
    end
    for i, kind in ipairs(shown) do
        local b = buttons[kind]
        b:SetPoint("TOPLEFT", frame, "TOPLEFT", GRIP + (i - 1) * (SIZE + GAP), -GAP)
        b:Show()
    end
    frame:SetSize(GRIP + #shown * (SIZE + GAP), SIZE + 2 * GAP)
    local state = FG.Guide and FG.Guide:State()
    local point = state and state.consumablesPoint or DEFAULT_POINT
    frame:ClearAllPoints()
    frame:SetPoint(point[1], _G[point[2]] or UIParent, point[3], point[4], point[5])
    frame:Show()
    self:Counts()
    self:Cooldowns()
    for _, b in pairs(buttons) do
        if GameTooltip:IsOwned(b) then Tooltip(b) end
    end
end

local function Refresh() Consumables:Refresh() end

for _, event in ipairs({
    "PLAYER_ENTERING_WORLD",
    "BAG_UPDATE_DELAYED",
    "GET_ITEM_INFO_RECEIVED",
    "UNIT_MAXPOWER",
}) do
    FG:On(event, function(unit)
        if event == "UNIT_MAXPOWER" and unit ~= "player" then return end
        if event == "GET_ITEM_INFO_RECEIVED" and not (frame and frame:IsShown()) then return end
        Refresh()
    end)
end
FG:On("PLAYER_LEVEL_UP", function(level)
    Consumables.level = tonumber(level)
    Refresh()
end)
FG:On("PLAYER_REGEN_ENABLED", function()
    if Consumables.pending then Refresh() end
end)
FG:On("BAG_UPDATE_COOLDOWN", function() Consumables:Cooldowns() end)
FG:On("PLAYER_LOGIN", function()
    for _, key in ipairs({ "consumables", "consumablesFood", "consumablesDrink", "consumablesBoth", "uiShown" }) do
        FG:OnSetting(key, Refresh)
    end
end)
