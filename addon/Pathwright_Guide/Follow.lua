-- Follow a chosen player (key bindings, Bindings.xml): one key chooses the player targeted, another
-- follows that player, whatever is targeted then. `/pw follow Name` chooses by name, `/pw follow`
-- alone the target (or says who is chosen). The choice is kept for the character (the guide's
-- saved state).
--
-- The game lets FollowUnit run from a key press only: the key bindings call it, nothing else.

local FG = Pathwright
local T = FG.T

local Follow = {}
FG.Follow = Follow

local function Readable(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

local function State() return FG.Guide and FG.Guide:State() end

--- The player chosen to follow (name, with its realm when another), nil when none.
function Follow.Chosen()
    local state = State()
    return state and state.followName or nil
end

-- A unit's name with its realm when it is not the character's.
local function NameOf(unit)
    local name = GetUnitName and Readable(GetUnitName(unit, true))
    if not name then name = Readable(UnitName(unit)) end
    return name
end

-- The units a chosen player may be, nearest kept first: the party or raid, then what is pointed at.
local function Units()
    local out = {}
    if IsInRaid and IsInRaid() then
        for i = 1, 40 do
            out[#out + 1] = "raid" .. i
        end
    else
        for i = 1, 4 do
            out[#out + 1] = "party" .. i
        end
    end
    for _, unit in ipairs({ "target", "focus", "mouseover" }) do
        out[#out + 1] = unit
    end
    for i = 1, 40 do
        out[#out + 1] = "nameplate" .. i
    end
    return out
end

--- The unit the chosen player is now (a party member, the target...), else its name: the game
--- follows a name too when that player is near.
function Follow.Unit(name)
    name = name or Follow.Chosen()
    if not name then return nil end
    local short = name:match("^([^-]+)") or name
    for _, unit in ipairs(Units()) do
        if UnitExists(unit) and UnitIsPlayer(unit) then
            local seen = NameOf(unit)
            if seen == name or seen == short then return unit end
        end
    end
    return name
end

--- Choose `name` to follow, or the targeted player without one. Says what was chosen.
function Follow:Choose(name)
    name = name and name:match("^%s*(.-)%s*$") or ""
    if name == "" then
        if not (UnitExists("target") and UnitIsPlayer("target")) or UnitIsUnit("target", "player") then
            local chosen = Follow.Chosen()
            if chosen then
                FG:Print(T("Chosen to follow: %s. Target another player to change."), chosen)
            else
                FG:Print("%s", T("Target a player to choose whom to follow."))
            end
            return nil
        end
        name = NameOf("target")
        if not name then return nil end
    end
    local state = State()
    if not state then return nil end
    state.followName = name
    FG:Print(T('You will follow %s with the key "Follow the chosen player".'), name)
    return name
end

--- Follow the chosen player (a key press only).
function Follow:Go()
    local name = Follow.Chosen()
    if not name then
        FG:Print("%s", T('No player chosen to follow: target one and press "Choose the player to follow".'))
        return nil
    end
    local unit = Follow.Unit(name)
    FollowUnit(unit)
    return unit
end

-- Following, shown -----------------------------------------------------------------------------
-- The game says when the character starts following someone (AUTOFOLLOW_BEGIN, with the name)
-- and when it stops (AUTOFOLLOW_END): whoever it is, the chosen player or another. Shown:
--   - here: that player's portrait above the guide ("Following"), and "Following" on their party
--     frame and over their head (friendly nameplates);
--   - to the group's Pathwright users: the follower tells the group ("F" and the name followed,
--     "S" when it stops), and the player followed sees the follower's portrait ("Follows you") and
--     "Follows you" on the follower's party frame and nameplate.
-- Settings: `followShare` (tell the group, on by default) and `followShow` (show it).

local Skin = FG.Skin
local PREFIX = "PWFOLLOW1"
local PORTRAIT = 36

if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(PREFIX) end

Follow.following = nil -- the name the character follows now, nil when none
Follow.heard = {} -- what each member follows, by name, as their addon told

local function Same(a, b)
    if not a or not b then return false end
    local bareA, firstA = FG.Away.Names(a)
    local bareB, firstB = FG.Away.Names(b)
    if bareA == "" or bareB == "" then return false end
    return bareA == bareB or firstA == bareB or bareA == firstB
end
Follow.Same = Same

local function Own(name) return Same(name, Readable(UnitName("player"))) end

local function Channel()
    if not (IsInGroup and IsInGroup()) then return nil end
    return IsInRaid and IsInRaid() and "RAID" or "PARTY"
end

--- Tell the group what the character follows now ("F" and the name, else "S").
function Follow:Say()
    local channel = Channel()
    if not channel or not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
    if not FG:Get("followShare") then return end
    local message = self.following and ("F" .. self.following) or "S"
    C_ChatInfo.SendAddonMessage(PREFIX, message, channel)
end

--- The character starts following `name` (nil: stops).
function Follow:Began(name)
    self.following = name and Readable(name) or nil
    self:Say()
    self:Show()
end

--- A member's message: "F<name>" follows that player, "S" stopped.
function Follow:Heard(sender, message)
    if not sender or Own(sender) then return end
    if message == "S" then
        self.heard[sender] = nil
    elseif message:sub(1, 1) == "F" and #message > 1 then
        self.heard[sender] = message:sub(2)
    else
        return
    end
    self:Show()
end

FG:On("AUTOFOLLOW_BEGIN", function(name) FG:Try("follow begin", Follow.Began, Follow, name) end)
FG:On("AUTOFOLLOW_END", function() FG:Try("follow end", Follow.Began, Follow, nil) end)
FG:On("CHAT_MSG_ADDON", function(prefix, message, _, sender)
    if prefix ~= PREFIX then return end
    FG:Try("follow heard", Follow.Heard, Follow, Ambiguate and Ambiguate(sender, "short") or sender, message)
end)
FG:On("GROUP_ROSTER_UPDATE", function()
    -- Someone joined: they hear it at once. Members gone are forgotten.
    for name in pairs(Follow.heard) do
        if not FG.Away.UnitOf(name) then Follow.heard[name] = nil end
    end
    if Follow.following then Follow:Say() end
    Follow:Show()
end)

--- What is shown, by name: { { name, unit or nil, label } }. The player followed ("Following"),
--- then the members following the character ("Follows you").
function Follow.Shown()
    local out = {}
    if not FG:Get("followShow") then return out end
    if Follow.following then
        local unit = Follow.Unit(Follow.following)
        out[#out + 1] = {
            name = Follow.following,
            unit = unit ~= Follow.following and unit or nil,
            label = T("Following"),
            tip = string.format(T("You are following %s"), Follow.following),
        }
    end
    local followers = {}
    for name, target in pairs(Follow.heard) do
        local unit = FG.Away.UnitOf(name)
        if unit and Own(target) then followers[#followers + 1] = { name = name, unit = unit } end
    end
    table.sort(followers, function(a, b) return a.name < b.name end)
    for _, f in ipairs(followers) do
        f.label = T("Follows you")
        f.tip = string.format(T("%s is following you"), f.name)
        out[#out + 1] = f
    end
    return out
end

--- The label shown on `unit` ("Following", "Follows you"), nil for none.
function Follow.LabelOf(unit)
    if not unit or not UnitExists(unit) then return nil end
    local name = Readable(UnitName(unit))
    for _, s in ipairs(Follow.Shown()) do
        if Same(s.name, name) then return s.label end
    end
end

-- A badge at the top of a frame: the label in green. Made once a frame.
local badges = {}
local function Badge(parent)
    local b = badges[parent]
    if b then return b end
    b = CreateFrame("Frame", nil, parent)
    b:SetFrameLevel((parent:GetFrameLevel() or 1) + 6)
    b:SetSize(80, 14)
    b.text = b:CreateFontString(nil, "OVERLAY")
    Skin:Track(b.text)
    b.text:SetFontObject(Skin.FontObject(10, "OUTLINE", true))
    b.text:SetTextColor(0.4, 1, 0.4)
    b.text:SetPoint("CENTER")
    b:Hide()
    badges[parent] = b
    return b
end
Follow.Badge = Badge

local function UnitOfFrame(f)
    local unit = rawget(f, "unit") or rawget(f, "displayedUnit")
    if not unit and f.GetAttribute then
        local ok, value = pcall(f.GetAttribute, f, "unit")
        unit = ok and value or nil
    end
    return type(unit) == "string" and unit or nil
end

local function BadgeFrames()
    for _, f in ipairs(FG.Away.UnitFrames()) do
        local unit = UnitOfFrame(f)
        local label = unit and f:IsVisible() and Follow.LabelOf(unit) or nil
        if label or badges[f] then
            local b = Badge(f)
            b:ClearAllPoints()
            b:SetPoint("BOTTOM", f, "TOP", 0, -2)
            b.text:SetText(label or "")
            b:SetShown(label ~= nil)
        end
    end
end

local function BadgePlate(unit)
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return end
    local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
    if not ok or not plate then return end
    local label = UnitIsPlayer(unit) and Follow.LabelOf(unit) or nil
    if not label and not badges[plate] then return end
    local b = Badge(plate)
    b:ClearAllPoints()
    -- Above the "AFK" mark when both are shown.
    b:SetPoint("BOTTOM", plate, "TOP", 0, 26)
    b.text:SetText(label or "")
    b:SetShown(label ~= nil)
end

local function BadgePlates()
    for i = 1, 40 do
        local unit = "nameplate" .. i
        if UnitExists(unit) then BadgePlate(unit) end
    end
end
FG:On("NAME_PLATE_UNIT_ADDED", function(unit) FG:Try("follow nameplate", BadgePlate, unit) end)

-- Above the guide, at the corner the "AFK" portraits are not: a portrait of each, labelled.
local bar
local portraits = {}
local function Portrait(i)
    if portraits[i] then return portraits[i] end
    local p = CreateFrame("Frame", nil, bar)
    p:SetSize(PORTRAIT, PORTRAIT)
    p.face = p:CreateTexture(nil, "ARTWORK")
    p.face:SetAllPoints()
    p.badge = Badge(p)
    p.badge:SetPoint("TOP", p, "BOTTOM", 0, 12)
    p.badge:SetSize(PORTRAIT + 20, 12)
    p.badge:Show()
    p:EnableMouse(true)
    p:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(self.tip or "")
        GameTooltip:Show()
    end)
    p:SetScript("OnLeave", function() GameTooltip:Hide() end)
    portraits[i] = p
    return p
end
Follow.Portraits = portraits

local function Host()
    if not FG:Get("guideShown") then return nil end
    local minimal = FG:Get("guideMode") == "minimal"
    local module = minimal and FG.Mini or FG.Card
    local host = module and module.Frame and module:Frame()
    if host and host:IsShown() then return host end
end

local function ShowBar(list)
    if not bar then
        if #list == 0 then return end
        bar = CreateFrame("Frame", "PathwrightFollowing", FG.UIRoot)
        bar:SetSize(PORTRAIT, PORTRAIT)
    end
    -- The "AFK" portraits stand at the corner away from the toolstrip: these at the other.
    local left = FG:Get("toolstripSide") ~= "right"
    for i, s in ipairs(list) do
        local p = Portrait(i)
        p.tip = s.tip
        p.badge.text:SetText(s.label)
        if s.unit and SetPortraitTexture then
            SetPortraitTexture(p.face, s.unit)
        else
            p.face:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
        end
        p:ClearAllPoints()
        local x = (i - 1) * (PORTRAIT + 24)
        if left then
            p:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", x, 0)
        else
            p:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -x, 0)
        end
        p:Show()
    end
    for i = #list + 1, #portraits do
        portraits[i]:Hide()
    end
    bar:SetSize(math.max(1, #list) * (PORTRAIT + 24), PORTRAIT)
    bar:ClearAllPoints()
    local host = Host()
    if host then
        local scale = (FG:Get("scale") or 1)
        if left then
            bar:SetPoint("BOTTOMLEFT", host, "TOPLEFT", 0, 6 * scale)
        else
            bar:SetPoint("BOTTOMRIGHT", host, "TOPRIGHT", 0, 6 * scale)
        end
    else
        bar:SetPoint("TOP", UIParent, "TOP", 0, -170)
    end
    bar:SetShown(#list > 0 and FG:Get("uiShown") and true or false)
end
Follow.Bar = function() return bar end

--- Show who is followed, and who follows, everywhere it is shown.
function Follow:Show()
    local list = Follow.Shown()
    FG:Try("follow bar", ShowBar, list)
    FG:Try("follow unit frames", BadgeFrames)
    FG:Try("follow nameplates", BadgePlates)
end

FG:On("PLAYER_LOGIN", function()
    for _, key in ipairs({ "followShow", "uiShown", "guideShown", "guideMode", "toolstripSide" }) do
        FG:OnSetting(key, function() Follow:Show() end)
    end
    FG:OnSetting("followShare", function()
        local channel = Channel()
        if FG:Get("followShare") then
            Follow:Say()
        elseif channel and C_ChatInfo and C_ChatInfo.SendAddonMessage then
            C_ChatInfo.SendAddonMessage(PREFIX, "S", channel)
        end
    end)
end)
FG:On("UNIT_CONNECTION", function() Follow:Show() end)
