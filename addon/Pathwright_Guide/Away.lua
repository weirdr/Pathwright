-- Tabbed out: the group's Pathwright users see "AFK" on a member who has left the game's window
-- (Alt+Tab), on the party frames, over their head (friendly nameplates), in Pathwright's party
-- lines, and as a portrait above the guide.
--
-- The game tells an addon nothing of its window losing focus, so it is told apart by what follows:
--   - windowed or borderless, the game slows to its background frame rate (maxFPSBk): a frame
--     rate that stays at that cap for a few seconds is the game in the background, and the member
--     says so ("A");
--   - in exclusive fullscreen nothing of the addon runs at all: a member who said "here" ("H",
--     every HEARTBEAT seconds while the game has focus) and goes silent for SILENT seconds is out.
-- A loading screen is said first ("L"): no word then is not taken for being out. A member who
-- stops sharing says so ("O"), and is no longer shown. Members offline are not shown either.
--
-- Settings: `awayShare` (tell the group, on by default) and `awayShow` (show the group's).

local FG = Pathwright
local T = FG.T
local Skin = FG.Skin
local Readable = FG.Readable

local PREFIX = "PWAWAY1"
local HEARTBEAT = 10 -- seconds between "here" while the game has focus
local SILENT = 25 -- seconds without a word after which a member who said "here" is out
local SAMPLES = 5 -- seconds of frame rate at the background cap before saying so
local CHECK = 2 -- seconds between looks at the members' silence
local PORTRAIT = 36
local AWAY_ICON = "Interface\\FriendsFrame\\StatusIcon-Away"

local Away = { members = {} }
FG.Away = Away

if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(PREFIX) end

-- Names --------------------------------------------------------------------------------------

--- A player's name without its realm and spaces, and its first word (as Party.lua: on WoW Forever
--- a character's own game names it by its first word, the others by its whole name).
local function Names(name)
    local short = tostring(name or ""):gsub("%-.*", "")
    return (short:gsub("%s", "")), short:match("^(%S+)") or ""
end
Away.Names = Names

local function Same(a, b)
    local bareA, firstA = Names(a)
    local bareB, firstB = Names(b)
    if bareA == "" or bareB == "" then return false end
    return bareA == bareB or firstA == bareB or bareA == firstB
end

local function Own(name) return Same(name, Readable(UnitName("player"))) end

-- The group's units.
local function GroupUnits()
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
    return out
end

--- The group unit of a member, by name (nil when not in the group).
function Away.UnitOf(name)
    for _, unit in ipairs(GroupUnits()) do
        if UnitExists(unit) and Same(Readable(UnitName(unit)), name) then return unit end
    end
end

-- The group's members ------------------------------------------------------------------------

--- Whether `name` (a member's name or a unit) is out of the game, as its addon told.
function Away.Is(who)
    if not FG:Get("awayShow") or not who then return false end
    local name = who
    if UnitExists(who) then name = Readable(UnitName(who)) end
    for member, m in pairs(Away.members) do
        if m.away and Same(member, name) then
            local unit = Away.UnitOf(member)
            if not unit then return false end
            if UnitIsConnected and Readable(UnitIsConnected(unit)) == false then return false end
            return true
        end
    end
    return false
end

--- The members out of the game: { { name, unit } }, by name.
function Away.List()
    local out = {}
    if not FG:Get("awayShow") then return out end
    for name in pairs(Away.members) do
        local unit = Away.UnitOf(name)
        if unit and Away.Is(name) then out[#out + 1] = { name = name, unit = unit } end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- What a member's silence means now: out when it said "here" before and nothing since SILENT
-- seconds (not during a loading screen it told of). Returns whether anything changed.
function Away:Check(now)
    now = now or GetTime()
    local changed = false
    for name, m in pairs(self.members) do
        local was = m.away
        if m.said == "A" then
            m.away = true
        elseif m.said == "H" then
            m.away = now - m.heard > SILENT
        else
            m.away = false
        end
        -- Gone from the group: forgotten.
        if not self.UnitOf(name) then
            self.members[name] = nil
            m.away = false
        end
        if m.away ~= was then changed = true end
    end
    if changed then self:Show() end
    return changed
end

--- A message from a member.
function Away:Heard(name, message, now)
    if not name or Own(name) then return end
    now = now or GetTime()
    if message == "O" then
        self.members[name] = nil
    elseif message == "H" or message == "A" or message == "L" then
        self.members[name] = self.members[name] or {}
        local m = self.members[name]
        m.said, m.heard = message, now
    else
        return
    end
    self:Check(now)
    self:Show()
end

FG:On("CHAT_MSG_ADDON", function(prefix, message, _, sender)
    if prefix ~= PREFIX then return end
    Away:Heard(Ambiguate and Ambiguate(sender, "short") or sender, message)
end)

-- The character's own window -----------------------------------------------------------------

local function CVar(name)
    local get = C_CVar and C_CVar.GetCVar or GetCVar
    if not get then return nil end
    local ok, value = pcall(get, name)
    return ok and value or nil
end

--- The background frame rate cap, nil when there is none (or it cannot be told from the other).
function Away.BackgroundCap()
    if CVar("useMaxFPSBk") == "0" then return nil end
    local cap = tonumber(CVar("maxFPSBk"))
    if not cap or cap <= 0 then return nil end
    local front = CVar("useMaxFPS") ~= "0" and tonumber(CVar("maxFPS")) or nil
    if front and front > 0 and front <= cap then return nil end
    return cap
end

--- Whether these frame rates (one a second) are the game held at its background cap.
function Away.Backgrounded(samples, cap)
    if not cap or #samples < SAMPLES then return false end
    for i = #samples - SAMPLES + 1, #samples do
        if math.abs(samples[i] - cap) > 1.5 then return false end
    end
    return true
end

local function Channel()
    if not (IsInGroup and IsInGroup()) then return nil end
    return IsInRaid and IsInRaid() and "RAID" or "PARTY"
end

local said, saidAt = nil, 0
--- Tell the group `message` ("H", "A", "L", "O").
function Away:Say(message, now)
    local channel = Channel()
    if not channel or not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
    C_ChatInfo.SendAddonMessage(PREFIX, message, channel)
    said, saidAt = message, now or GetTime()
end

--- Where the character stands, each second: "A" at the background cap, else "H" (again every
--- HEARTBEAT seconds).
function Away:Tick(samples, now)
    now = now or GetTime()
    if not FG:Get("awayShare") then
        if said and said ~= "O" then self:Say("O", now) end
        return
    end
    local out = Away.Backgrounded(samples, Away.BackgroundCap())
    if out then
        if said ~= "A" then self:Say("A", now) end
    elseif said ~= "H" or now - saidAt >= HEARTBEAT then
        self:Say("H", now)
    end
end

do
    local watcher = CreateFrame("Frame")
    local frames, since, samples = 0, nil, {}
    watcher:SetScript("OnUpdate", function()
        local now = GetTime()
        since = since or now
        frames = frames + 1
        local elapsed = now - since
        if elapsed < 1 then return end
        -- A long gap: the game did not run (exclusive fullscreen out of focus, a freeze). Back now.
        if elapsed > 3 then
            samples = {}
        else
            samples[#samples + 1] = frames / elapsed
            if #samples > SAMPLES then table.remove(samples, 1) end
        end
        frames, since = 0, now
        FG:Try("away tick", Away.Tick, Away, samples, now)
    end)
end

FG:On("PLAYER_LEAVING_WORLD", function()
    if FG:Get("awayShare") then Away:Say("L") end
end)
FG:On("GROUP_ROSTER_UPDATE", function()
    -- Someone joined: they hear us at once, not at the next heartbeat.
    said = nil
    Away:Check()
end)

-- Shown --------------------------------------------------------------------------------------

-- An "AFK" mark over a frame: a dark veil, the away icon and the text. Made once a frame.
local marks = {}
local function Mark(parent, anchor)
    local m = marks[parent]
    if m then return m end
    m = CreateFrame("Frame", nil, parent)
    m:SetFrameLevel((parent:GetFrameLevel() or 1) + 5)
    m.veil = Skin:Track(m:CreateTexture(nil, "OVERLAY"))
    m.veil:SetAllPoints()
    m.veil:SetColorTexture(0, 0, 0, 0.55)
    m.icon = Skin:Track(m:CreateTexture(nil, "OVERLAY"))
    m.icon:SetSize(12, 12)
    m.icon:SetPoint("TOP", m, "TOP", 0, -1)
    m.icon:SetTexture(AWAY_ICON)
    m.text = m:CreateFontString(nil, "OVERLAY")
    Skin:Track(m.text)
    m.text:SetFontObject(Skin.FontObject(11, "OUTLINE", true))
    m.text:SetTextColor(1, 0.82, 0.2)
    m.text:SetPoint("CENTER", m, "CENTER", 0, -3)
    m.text:SetText(T("AFK"))
    m:SetAllPoints(anchor or parent)
    m:Hide()
    marks[parent] = m
    return m
end
Away.Mark = Mark

local function UnitOfFrame(f)
    local unit = rawget(f, "unit") or rawget(f, "displayedUnit")
    if not unit and f.GetAttribute then
        local ok, value = pcall(f.GetAttribute, f, "unit")
        unit = ok and value or nil
    end
    return type(unit) == "string" and unit or nil
end

--- The game's party and raid frames: { frame, portrait or nil }.
function Away.UnitFrames()
    local out = {}
    local function Add(f)
        if type(f) == "table" and f.IsVisible then out[#out + 1] = f end
    end
    for i = 1, 4 do
        Add(_G["PartyMemberFrame" .. i])
        Add(PartyFrame and PartyFrame["MemberFrame" .. i])
    end
    for i = 1, 5 do
        Add(_G["CompactPartyFrameMember" .. i])
    end
    for i = 1, 40 do
        Add(_G["CompactRaidFrame" .. i])
    end
    for g = 1, 8 do
        for i = 1, 5 do
            Add(_G["CompactRaidGroup" .. g .. "Member" .. i])
        end
    end
    return out
end

local function MarkUnitFrames()
    for _, f in ipairs(Away.UnitFrames()) do
        local unit = UnitOfFrame(f)
        local away = unit and f:IsVisible() and Away.Is(unit) or false
        if away or marks[f] then
            local portrait = rawget(f, "portrait") or rawget(f, "Portrait")
            Mark(f, portrait):SetShown(away)
        end
    end
end

-- Over their head: the friendly nameplates.
local function MarkPlate(unit)
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return end
    local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
    if not ok or not plate then return end
    local away = UnitIsPlayer(unit) and Away.Is(unit) or false
    if not away and not marks[plate] then return end
    local m = marks[plate]
    if not m then
        m = Mark(plate)
        m:ClearAllPoints()
        m:SetSize(PORTRAIT, 22)
        m:SetPoint("BOTTOM", plate, "TOP", 0, 2)
    end
    m:SetShown(away)
end

local function MarkPlates()
    for i = 1, 40 do
        local unit = "nameplate" .. i
        if UnitExists(unit) then MarkPlate(unit) end
    end
end
FG:On("NAME_PLATE_UNIT_ADDED", function(unit) MarkPlate(unit) end)

-- Above the guide: a portrait of each member out, "AFK" over it.
local bar
local portraits = {}
local function Portrait(i)
    if portraits[i] then return portraits[i] end
    local p = CreateFrame("Frame", nil, bar)
    p:SetSize(PORTRAIT, PORTRAIT)
    p.face = p:CreateTexture(nil, "ARTWORK")
    p.face:SetAllPoints()
    local m = Mark(p)
    m:Show()
    p:EnableMouse(true)
    p:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(string.format(T("%s is out of the game (Alt+Tab)"), self.name or "?"))
        GameTooltip:Show()
    end)
    p:SetScript("OnLeave", function() GameTooltip:Hide() end)
    portraits[i] = p
    return p
end

-- The guide window the bar stands above (nil when the guide is hidden).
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
        bar = CreateFrame("Frame", "PathwrightAway", FG.UIRoot)
        bar:SetSize(PORTRAIT, PORTRAIT)
    end
    for i, member in ipairs(list) do
        local p = Portrait(i)
        p.name = member.name
        if SetPortraitTexture then SetPortraitTexture(p.face, member.unit) end
        p:ClearAllPoints()
        p:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -(i - 1) * (PORTRAIT + 4), 0)
        p:Show()
    end
    for i = #list + 1, #portraits do
        portraits[i]:Hide()
    end
    bar:SetSize(math.max(1, #list) * (PORTRAIT + 4), PORTRAIT)
    bar:ClearAllPoints()
    local host = Host()
    -- At the guide's corner the toolstrip is not on.
    local right = FG:Get("toolstripSide") ~= "right"
    if host then
        local scale = (FG:Get("scale") or 1)
        if right then
            bar:SetPoint("BOTTOMRIGHT", host, "TOPRIGHT", 0, 6 * scale)
        else
            bar:SetPoint("BOTTOMLEFT", host, "TOPLEFT", 0, 6 * scale)
        end
    else
        bar:SetPoint("TOP", UIParent, "TOP", 0, -120)
    end
    bar:SetShown(#list > 0 and FG:Get("uiShown") and true or false)
end

--- Show who is out everywhere it is shown.
function Away:Show()
    local list = Away.List()
    FG:Try("away bar", ShowBar, list)
    FG:Try("away unit frames", MarkUnitFrames)
    FG:Try("away nameplates", MarkPlates)
    -- The party lines: their names with "AFK".
    local key = {}
    for _, member in ipairs(list) do
        key[#key + 1] = member.name
    end
    key = table.concat(key, ",")
    if key ~= self.shown then
        self.shown = key
        if FG.Tracker and FG.Tracker.Refresh then FG:Try("away tracker", FG.Tracker.Refresh, FG.Tracker) end
        if FG.Guide and FG.Guide.Refresh then FG:Try("away guide", FG.Guide.Refresh, FG.Guide) end
    end
end

if C_Timer and C_Timer.NewTicker then
    C_Timer.NewTicker(CHECK, function() FG:Try("away check", Away.Check, Away) end)
end
FG:On("PLAYER_LOGIN", function()
    for _, key in ipairs({ "awayShow", "uiShown", "guideShown", "guideMode", "toolstripSide" }) do
        FG:OnSetting(key, function() Away:Show() end)
    end
    FG:OnSetting("awayShare", function() Away:Tick({}) end)
end)
FG:On("GROUP_ROSTER_UPDATE", function() Away:Show() end)
FG:On("UNIT_CONNECTION", function() Away:Show() end)
