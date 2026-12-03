-- The full guide: one card in the app's colors. Header (zone, step, level against the plan, time
-- against the plan), the character's XP against the guide's, the current tasks (the one the
-- compass points at in light), the talent to learn, the next steps or the quests to pick up; the
-- tools (previous, next, start over, settings, minimal mode) show when the mouse is over it.
-- When asked, room for the toolstrip's buttons too (Toolstrip.lua, "In the guide window"): in a
-- row under the header, and beside the task each belongs to.
-- Draws what Guide:Refresh describes (see Guide.lua).

local FG = Pathwright
local T = FG.T
local Card = {}
FG.Card = Card

local L = {
    now = T("NOW"),
    next = T("NEXT"),
    steps = T("Steps"),
    pickup = T("To pick up • %d"),
    stepOf = T("Step %d / %d"),
    level = T("Lvl %d"),
    planned = T("planned %d"),
    farm = T("Mobs on the way"),
    talent = T("Talent: %s"),
    learn = T("Learn"),
    ahead = T("Ahead of the level %d checkpoint"),
    skip = T("Skip %d steps"),
    more = T("+ %d steps…"),
    less = T("less"),
    levelMark = T("level %d planned here"),
    showQuests = T("Show the quests"),
    hideQuests = T("Hide the quests"),
    yards = T("%d yd"),
    minimal = T("Minimal mode"),
    noPickup = T("No quest to pick up now"),
}

local WIDTH, PAD = 300, 10
-- Next steps shown, and when unfolded.
local NEXT_LINES, NEXT_MORE = 4, 10
-- Left of the task's text (icon and its gap).
local TEXT_LEFT = 37
-- The toolstrip's buttons beside a task: their size, and from one to the next. In the row under
-- the header: the gap between two, the smallest they get, and the room left under them.
local ROW_TOOL, ROW_TOOL_STEP = 20, 22
-- How many times larger the "Accept quests automatically" check box and its label are drawn than
-- their base size (16 pixel box, 9 point text). Change this one number to resize them. The card is
-- only WIDTH wide, so the row is scaled down just as far as it takes to fit between the card's
-- margins; it is never clipped.
local AUTO_ACCEPT_SCALE, AUTO_ACCEPT_BOX = 10, 16
local TOP_TOOL_GAP, TOP_TOOL_MIN, TOP_TOOL_UNDER = 4, 12, 6

local Skin = FG.Skin
local frame, state
local expanded = false

local function SetColor(texture, name, alpha)
    local c = Skin.colors[name]
    texture:SetColorTexture(c[1], c[2], c[3], alpha or 1)
end

local function TextColor(fs, name)
    local c = Skin.colors[name]
    fs:SetTextColor(c[1], c[2], c[3])
end

--- " • 84 m" style chips, colored, after a task's line.
local function Chips(v, distance)
    local out = {}
    for _, chip in ipairs(v.chips or {}) do
        table.insert(out, Skin.Hex(chip.color) .. chip.text .. "|r")
    end
    if distance then table.insert(out, Skin.Hex("accent") .. string.format(L.yards, distance) .. "|r") end
    return table.concat(out, "  ")
end

local function Tooltip(owner, text)
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    GameTooltip:SetText(text, 1, 1, 1, 1, true)
    GameTooltip:Show()
end

local function Tool(parent, texture, tooltip, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(18, 18)
    local bg = Skin:Fill(b, "BACKGROUND", "text", 0.06)
    bg:SetAllPoints()
    b:SetNormalTexture(texture)
    b:SetHighlightTexture(texture, "ADD")
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function(self) Tooltip(self, tooltip) end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return FG:DragHandle(b)
end

--- A text button: `color` text on a light background.
local function TextButton(parent, size, color)
    local b = CreateFrame("Button", nil, parent)
    b.bg = Skin:Fill(b, "BACKGROUND", "text", 0.06)
    b.bg:SetAllPoints()
    b.label = Skin:Text(b, size, color)
    b.label:SetPoint("CENTER")
    b.SetLabel = function(self, text)
        self.label:SetText(text)
        self:SetSize((tonumber(self.label:GetStringWidth()) or 40) + 14, size + 8)
    end
    return FG:DragHandle(b)
end

-- Rows ------------------------------------------------------------------------------

-- Anchor secure hit areas to the guide itself. Its ordinary rows can still be moved,
-- hidden and reused during combat. The secure driver hides a hit area before it can
-- be left over another step; the next out-of-combat render places it again.
local hearthButtons = {}
function Card.PlaceHearthButton(pool, host, slot, index, relativePoint, x, y, size)
    if InCombatLockdown() then return end
    local button = pool[slot]
    if not button then
        button = CreateFrame("Button", nil, host, "SecureActionButtonTemplate,SecureHandlerStateTemplate")
        button:RegisterForClicks("LeftButtonDown", "LeftButtonUp", "RightButtonUp")
        button:SetAttribute("type1", "item")
        button:SetAttribute("item1", "item:6948")
        button:SetAttribute("_onstate-combat", 'if newstate == "hide" then self:Hide() end')
        RegisterStateDriver(button, "combat", "[combat] hide; ready")
        button:SetFrameLevel((tonumber(host:GetFrameLevel()) or 1) + 10)
        button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        button:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink("item:6948")
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave", function() GameTooltip:Hide() end)
        button:SetScript("PostClick", function(self, mouseButton)
            if mouseButton == "RightButton" then FG.Guide:ToggleSkip(self.index) end
        end)
        pool[slot] = button
    end
    button.index = index
    button:ClearAllPoints()
    button:SetPoint("TOPLEFT", host, relativePoint, x, y)
    button:SetSize(size, size)
    button:Show()
end

function Card.HideHearthButtons(pool, first)
    if InCombatLockdown() then return end
    for i = first, #pool do
        pool[i]:Hide()
    end
end

local function TaskRow(i)
    local row = frame.rows[i]
    if row then return row end
    row = CreateFrame("Button", nil, frame)
    FG:DragHandle(row)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", function(self, button)
        if not self.index then return end
        if button == "RightButton" then
            FG.Guide:ToggleSkip(self.index)
        else
            FG.Guide:PointToStep(self.index)
        end
    end)
    row:SetScript("OnEnter", function(self) FG.Guide:StepTooltip(self, self.index) end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.light = Skin:Fill(row, "BACKGROUND", "blue", Skin.light and 0.22 or 0.16)
    row.light:SetAllPoints()
    row.edge = Skin:Fill(row, "BORDER", "accent", 1)
    row.edge:SetPoint("TOPLEFT")
    row.edge:SetPoint("BOTTOMLEFT")
    row.edge:SetWidth(2)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    FG.Skin:Track(row.icon)
    row.icon:SetSize(20, 20)
    row.icon:SetPoint("TOPLEFT", 10, -4)
    row.check = row:CreateTexture(nil, "OVERLAY")
    FG.Skin:Track(row.check)
    row.check:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    row.check:SetSize(14, 14)
    row.check:SetPoint("CENTER", row.icon, "CENTER", 3, -3)
    row.count = Skin:Text(row, 11, "text2")
    row.count:SetPoint("TOPRIGHT", -PAD, -6)
    row.count:SetJustifyH("RIGHT")
    row.name = Skin:Text(row, 12, "text")
    row.name:SetPoint("TOPLEFT", TEXT_LEFT, -5)
    row.name:SetPoint("RIGHT", row.count, "LEFT", -6, 0)
    -- The quest's stats (Stats.lua): lighter and smaller, under the count.
    row.stats = Skin:Text(row, 9, "dim")
    row.stats:SetPoint("TOPRIGHT", -PAD, -21)
    row.stats:SetJustifyH("RIGHT")
    row.sub = Skin:Text(row, 10, "muted")
    row.sub:SetPoint("TOPLEFT", TEXT_LEFT, -21)
    row.sub:SetPoint("RIGHT", row.stats, "LEFT", -6, 0)
    -- The party's progress on the same objective: one line, left, at the bottom (PartyLine).
    row.party = Skin:Text(row, 9, "muted")
    row.party:SetPoint("BOTTOMLEFT", TEXT_LEFT, 3)
    row.party:SetJustifyH("LEFT")
    row.party:SetWordWrap(false)
    row.track = Skin:Fill(row, "ARTWORK", "text", 0.08)
    row.track:SetHeight(3)
    row.track:SetPoint("BOTTOMLEFT", TEXT_LEFT, 5)
    row.track:SetPoint("BOTTOMRIGHT", -PAD, 5)
    row.fill = Skin:Fill(row, "OVERLAY", "orange", 1)
    row.fill:SetPoint("TOPLEFT", row.track)
    row.fill:SetPoint("BOTTOMLEFT", row.track)
    -- Mobs on the way: segments between the label and the count.
    row.segs = {}
    frame.rows[i] = row
    return row
end

--- Segments of a "mobs on the way" row (a plain bar above 20).
local function Segments(row, have, need)
    local n = math.min(need, 20)
    local left, right = 110, WIDTH - PAD - 40
    local gap = 2
    local w = (right - left - gap * (n - 1)) / n
    local lit = have and math.floor(have / need * n + 0.5) or 0
    for i = 1, math.max(n, #row.segs) do
        local seg = row.segs[i]
        if i <= n then
            if not seg then
                seg = row:CreateTexture(nil, "ARTWORK")
                FG.Skin:Track(seg)
                seg:SetHeight(4)
                row.segs[i] = seg
            end
            seg:ClearAllPoints()
            seg:SetPoint("LEFT", left + (i - 1) * (w + gap), 0)
            seg:SetWidth(w)
            SetColor(seg, "purple", i <= lit and 1 or 0.22)
            seg:Show()
        elseif seg then
            seg:Hide()
        end
    end
end

local function HideSegments(row)
    for _, seg in ipairs(row.segs) do
        seg:Hide()
    end
end

--- Room for the party line, left of nothing (the row's text width).
local PARTY_WIDTH = WIDTH - TEXT_LEFT - PAD
-- The party line's sizes, the largest that fits on one line; then names cut short.
local PARTY_SIZES = { 9, 8, 7 }
local PARTY_NAME_CUTS = { 8, 5, 3 }

--- "Name (3/8), Name (8/8)": each member, done ones in green.
local function PartyText(members, cut)
    local parts = {}
    for i, m in ipairs(members) do
        local name = m.name
        if cut and #name > cut then name = name:sub(1, cut) .. "." end
        local count = m.need and string.format("%d/%d", m.have or 0, m.need) or tostring(m.have or 0)
        local color = m.done and Skin.Hex("green") or ""
        parts[i] = color .. name .. " (" .. count .. ")" .. (m.done and "|r" or "")
    end
    return table.concat(parts, ", ")
end

--- Draw the party line on one line: the largest size it fits in, then shorter names.
local function PartyLine(row, members)
    row.party:SetWidth(PARTY_WIDTH)
    for _, cut in ipairs({ false, unpack(PARTY_NAME_CUTS) }) do
        local text = PartyText(members, cut or nil)
        for _, size in ipairs(PARTY_SIZES) do
            Skin:Resize(row.party, size)
            row.party:SetText(text)
            local w = tonumber(row.party:GetStringWidth()) or 0
            if w <= PARTY_WIDTH then return end
        end
    end
end

--- Draw a task row; returns its height. `tools` of the toolstrip's buttons stand on its `side`
--- ("left": after its icon, "right": at its edge): its texts leave them the room.
local function DrawTask(row, v, view, side, tools)
    local room = (tools or 0) * ROW_TOOL_STEP
    local left = TEXT_LEFT + (side == "left" and room or 0)
    local right = PAD + (side == "right" and room or 0)
    row.index = v.index
    row:SetAlpha(v.done and 0.45 or 1)
    if v.kind == "farm" then
        row.light:Hide()
        row.edge:Hide()
        row.icon:Hide()
        row.check:Hide()
        row.sub:Hide()
        row.stats:Hide()
        row.party:Hide()
        row.track:Hide()
        row.fill:Hide()
        Skin:Resize(row.name, 10)
        TextColor(row.name, "purple")
        row.name:SetText(L.farm)
        row.name:ClearAllPoints()
        row.name:SetPoint("LEFT", PAD + 2, 0)
        TextColor(row.count, "purple")
        row.count:ClearAllPoints()
        row.count:SetPoint("RIGHT", -PAD, 0)
        row.count:SetText(v.count)
        Segments(row, v.have, v.need)
        return 18
    end
    HideSegments(row)
    row.light:SetShown(v.target == true)
    row.edge:SetShown(v.target == true)
    row.icon:Show()
    row.icon:SetTexture(v.icon)
    row.icon:SetDesaturated(v.done)
    row.check:SetShown(v.done == true)
    Skin:Resize(row.name, 12)
    TextColor(row.name, "text")
    row.name:ClearAllPoints()
    row.name:SetPoint("TOPLEFT", left, -5)
    row.name:SetPoint("RIGHT", row.count, "LEFT", -6, 0)
    row.name:SetText((v.name or "") .. (v.mark or ""))
    TextColor(row.count, v.done and "green" or "text2")
    row.count:ClearAllPoints()
    row.count:SetPoint("TOPRIGHT", -right, -6)
    row.stats:ClearAllPoints()
    row.stats:SetPoint("TOPRIGHT", -right, -21)
    row.sub:ClearAllPoints()
    row.sub:SetPoint("TOPLEFT", left, -21)
    row.sub:SetPoint("RIGHT", row.stats, "LEFT", -6, 0)
    row.count:SetText(v.have and v.need and string.format("%d/%d", v.have, v.need) or "")
    local chips = Chips(v, v.target and view.distance and math.floor(view.distance + 0.5) or nil)
    local sub = v.sub or ""
    if chips ~= "" then sub = sub ~= "" and (sub .. "  " .. chips) or chips end
    row.sub:SetText(sub)
    row.sub:SetShown(sub ~= "" and not v.done)
    row.stats:SetText(v.stats or "")
    row.stats:SetShown(v.stats ~= nil)
    local bar = (v.have and v.need and v.need > 0 and not v.done) and true or false
    local party = v.party and not v.done
    row.party:SetShown(party and true or false)
    if party then PartyLine(row, v.party) end
    -- The bar over the party line when there is one.
    row.track:ClearAllPoints()
    row.track:SetPoint("BOTTOMLEFT", TEXT_LEFT, party and 16 or 5)
    row.track:SetPoint("BOTTOMRIGHT", -PAD, party and 16 or 5)
    row.track:SetShown(bar)
    row.fill:SetShown(bar)
    if bar then
        local share = math.max(0, math.min(1, v.have / v.need))
        row.fill:SetWidth(math.max(1, (WIDTH - TEXT_LEFT - PAD) * share))
        SetColor(row.fill, share >= 1 and "green" or "orange")
    end
    if v.done and v.stats then return 32 end
    if v.done or (sub == "" and not bar and not v.stats and not party) then return 28 end
    return (bar and 42 or 36) + (party and 11 or 0)
end

local function NextRow(i)
    local row = frame.nextRows[i]
    if row then return row end
    row = CreateFrame("Button", nil, frame)
    FG:DragHandle(row)
    row:SetHeight(15)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", function(self, button)
        if not self.index then return end
        if button == "RightButton" then
            FG.Guide:ToggleSkip(self.index)
        else
            FG.Guide:PointToStep(self.index)
        end
    end)
    row:SetScript("OnEnter", function(self)
        if self.index then FG.Guide:StepTooltip(self, self.index) end
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.dot = row:CreateTexture(nil, "ARTWORK")
    FG.Skin:Track(row.dot)
    row.dot:SetSize(5, 5)
    row.dot:SetPoint("LEFT", PAD + 2, 0)
    row.text = Skin:Text(row, 10, "text2")
    row.text:SetPoint("LEFT", PAD + 13, 0)
    row.text:SetPoint("RIGHT", -PAD, 0)
    row.line = Skin:Fill(row, "ARTWORK", "gold", 0.4)
    row.line:SetHeight(1)
    row.line:SetPoint("LEFT", row.text, "RIGHT", 6, 0)
    row.line:SetPoint("RIGHT", -PAD, 0)
    frame.nextRows[i] = row
    return row
end

local function DrawNext(row, v, isPickup)
    row:Show()
    if v.marker then
        row.index = nil
        row.dot:Hide()
        Skin:Resize(row.text, 9)
        TextColor(row.text, "gold")
        row.text:ClearAllPoints()
        row.text:SetPoint("LEFT", PAD + 2, 0)
        row.text:SetText(string.format(L.levelMark, v.marker))
        row.text:SetWidth(tonumber(row.text:GetStringWidth()) or 80)
        row.line:Show()
        row:SetAlpha(1)
        row:SetHeight(13)
        return 13
    end
    row.index = v.index
    row.line:Hide()
    row.dot:Show()
    local color = Skin.Ink(v.color)
    local r, g, b = tonumber(color:sub(1, 2), 16), tonumber(color:sub(3, 4), 16), tonumber(color:sub(5, 6), 16)
    row.dot:SetColorTexture(r / 255, g / 255, b / 255, 1)
    Skin:Resize(row.text, 10)
    TextColor(row.text, "text2")
    row.text:ClearAllPoints()
    row.text:SetWidth(0)
    row.text:SetPoint("LEFT", PAD + 13, 0)
    row.text:SetPoint("RIGHT", -PAD, 0)
    local text = v.text
    if v.who then text = text .. "  " .. Skin.Hex("dim") .. v.who .. "|r" end
    -- Done already (the player went back): greyed, checked.
    row:SetAlpha(v.done and 0.45 or 1)
    if v.done then text = "|TInterface\\RaidFrame\\ReadyCheck-Ready:10|t " .. text end
    if isPickup and v.distance then
        text = text
            .. "  "
            .. Skin.Hex(v.distance < 100 and "text" or "muted")
            .. string.format(L.yards, v.distance)
            .. "|r"
    end
    row.text:SetText(text)
    row:SetHeight(15)
    return 15
end

-- The card --------------------------------------------------------------------------

local function Header()
    frame.zone = Skin:Text(frame, 12, "text")
    frame.zone:SetPoint("TOPLEFT", PAD, -10)
    frame.zone:SetPoint("RIGHT", frame, "RIGHT", -110, 0)
    frame.stepLine = Skin:Text(frame, 10, "muted")
    frame.stepLine:SetPoint("TOPLEFT", PAD, -25)
    frame.level = Skin:Text(frame, 15, "text")
    frame.level:SetPoint("TOPRIGHT", -PAD, -8)
    frame.level:SetJustifyH("RIGHT")
    frame.planned = Skin:Text(frame, 10, "text2")
    frame.planned:SetPoint("TOPRIGHT", -PAD, -26)
    frame.planned:SetJustifyH("RIGHT")

    -- Tools, when the mouse is over the card (in place of the level).
    local tools = CreateFrame("Frame", nil, frame)
    tools:SetSize(130, 20)
    tools:SetPoint("TOPRIGHT", -PAD + 2, -10)
    local GL = FG.Guide.L
    local mode = TextButton(tools, 9, "text2")
    mode:SetLabel(L.minimal)
    mode:SetPoint("RIGHT")
    mode:SetScript("OnClick", function() FG.Guide:ToggleMode() end)
    local x = -(tonumber(mode:GetWidth()) or 70) - 4
    for _, t in ipairs({
        { "Interface\\Buttons\\UI-OptionsButton", GL.settings, function() FG:OpenSettings() end },
        { "Interface\\Buttons\\UI-RefreshButton", GL.resync, function() FG.Guide:AskReset() end },
        {
            "Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up",
            GL.nextStep,
            function() FG.Guide:NextGroup() end,
        },
        {
            "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up",
            GL.prevStep,
            function() FG.Guide:PrevGroup() end,
        },
    }) do
        local b = Tool(tools, t[1], t[2], t[3])
        b:SetPoint("RIGHT", x, 0)
        x = x - 20
    end
    tools:Hide()
    frame.tools = tools

    -- XP of the character (purple), the guide's before the current tasks (gold mark) and what
    -- they give (hollow gold box).
    frame.xp = Skin:Fill(frame, "ARTWORK", "xpTrack", 1)
    frame.xp:SetHeight(4)
    frame.xpFill = Skin:Fill(frame, "ARTWORK", "xp", 1)
    frame.xpFill:SetPoint("TOPLEFT", frame.xp)
    frame.xpFill:SetPoint("BOTTOMLEFT", frame.xp)
    -- Over the track for sure: two textures of one layer are drawn in no set order, and the fill
    -- changes color (ahead, behind).
    if frame.xpFill.SetDrawLayer then frame.xpFill:SetDrawLayer("ARTWORK", 1) end
    frame.xpMark = Skin:Fill(frame, "OVERLAY", "gold", 1)
    frame.xpMark:SetSize(2, 8)
    frame.xpBar = { track = frame.xp, fill = frame.xpFill, mark = frame.xpMark, box = FG.XpPlan:Box(frame) }
end

local function Sections()
    frame.nowLabel = Skin:Text(frame, 9, "muted")
    frame.nowLabel:SetText(L.now)
    local option = FG.settingOptions.autoAccept
    local auto = FG:DragHandle(CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate"))
    auto:SetSize(AUTO_ACCEPT_BOX, AUTO_ACCEPT_BOX)
    auto.label = Skin:Text(auto, 9, "text2")
    auto.label:SetPoint("LEFT", auto, "RIGHT", 2, 0)
    auto.label:SetText(T(option.label))
    FG.Options.Tooltip(auto, T(option.label), T(option.help))
    auto:SetChecked(FG:Get("autoAccept"))
    auto:SetScript("OnClick", function(self) FG:Save("autoAccept", self:GetChecked() and true or false) end)
    FG:OnSetting("autoAccept", function(enabled) auto:SetChecked(enabled) end)
    frame.autoAccept = auto
    frame.nextLabel = Skin:Text(frame, 9, "muted")
    frame.nextLabel:SetText(L.next)
    frame.tabs = {}
    for _, key in ipairs({ "pickup", "next" }) do
        local b = TextButton(frame, 10, "muted")
        b:SetScript("OnClick", function() FG:Save("nextTab", key) end)
        frame.tabs[key] = b
    end
    frame.more = FG:DragHandle(CreateFrame("Button", nil, frame))
    frame.more:SetHeight(14)
    frame.more.label = Skin:Text(frame.more, 10, "accent")
    frame.more.label:SetPoint("LEFT")
    frame.more:SetScript("OnClick", function()
        expanded = not expanded
        FG.Guide:Refresh()
    end)
    frame.empty = Skin:Text(frame, 10, "muted")

    -- Ahead of a checkpoint: skip to it.
    local ahead = FG:DragHandle(CreateFrame("Button", nil, frame, "BackdropTemplate"))
    ahead:SetHeight(24)
    ahead:SetBackdrop({ bgFile = Skin.WHITE, edgeFile = Skin.WHITE, edgeSize = 1 })
    ahead:SetBackdropColor(1, 0.82, 0, 0.08)
    ahead:SetBackdropBorderColor(1, 0.82, 0, 0.3)
    ahead.text = Skin:Text(ahead, 10, "gold")
    ahead.text:SetPoint("LEFT", 8, 0)
    ahead.go = Skin:Text(ahead, 10, "gold")
    ahead.go:SetPoint("RIGHT", -8, 0)
    ahead:SetScript("OnClick", function() FG.Guide:SkipAhead() end)
    ahead:SetScript("OnEnter", function(self) Tooltip(self, FG.Guide.L.aheadTip) end)
    ahead:SetScript("OnLeave", function() GameTooltip:Hide() end)
    frame.ahead = ahead

    -- In a dungeon: its steps left, and leaving it aside.
    local dungeon = FG:DragHandle(CreateFrame("Button", nil, frame, "BackdropTemplate"))
    dungeon:SetHeight(24)
    dungeon:SetBackdrop({ bgFile = Skin.WHITE, edgeFile = Skin.WHITE, edgeSize = 1 })
    dungeon:SetBackdropColor(1, 0.25, 0.25, 0.08)
    dungeon:SetBackdropBorderColor(1, 0.25, 0.25, 0.3)
    dungeon.text = Skin:Text(dungeon, 10, "text")
    dungeon.text:SetPoint("LEFT", 8, 0)
    dungeon.go = Skin:Text(dungeon, 10, "gold")
    dungeon.go:SetPoint("RIGHT", -8, 0)
    dungeon:SetScript("OnClick", function() FG.Guide:SkipDungeon() end)
    dungeon:SetScript("OnEnter", function(self) Tooltip(self, FG.Guide.L.dungeonTip) end)
    dungeon:SetScript("OnLeave", function() GameTooltip:Hide() end)
    frame.dungeon = dungeon

    -- The talent to learn, in one click.
    local talent = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    talent:SetHeight(32)
    talent:SetBackdrop({ bgFile = Skin.WHITE, edgeFile = Skin.WHITE, edgeSize = 1 })
    local blue, accent = Skin.colors.blue, Skin.colors.accent
    FG.Skin:Track(talent)
    talent:SetBackdropColor(blue[1], blue[2], blue[3], 0.14)
    talent:SetBackdropBorderColor(accent[1], accent[2], accent[3], 0.3)
    talent.icon = talent:CreateTexture(nil, "ARTWORK")
    FG.Skin:Track(talent.icon)
    talent.icon:SetSize(22, 22)
    talent.icon:SetPoint("LEFT", 6, 0)
    talent.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    talent.button = FG:DragHandle(CreateFrame("Button", nil, talent))
    talent.button.bg = talent.button:CreateTexture(nil, "BACKGROUND")
    FG.Skin:Track(talent.button.bg)
    talent.button.bg:SetAllPoints()
    Skin:AccentLine(talent.button.bg)
    talent.button.label = Skin:Text(talent.button, 10, "text")
    talent.button.label:SetPoint("CENTER")
    talent.button.label:SetText(L.learn)
    talent.button:SetSize((tonumber(talent.button.label:GetStringWidth()) or 50) + 16, 18)
    talent.button:SetPoint("RIGHT", -6, 0)
    talent.button:SetScript("OnClick", function()
        if FG.Talents then FG.Talents:LearnNext() end
    end)
    talent.text = Skin:Text(talent, 10, "text")
    talent.text:SetPoint("LEFT", talent.icon, "RIGHT", 8, 0)
    talent.text:SetPoint("RIGHT", talent.button, "LEFT", -6, 0)
    frame.talent = talent

    frame.footLine = Skin:Fill(frame, "ARTWORK", "line", 1)
    frame.footLine:SetHeight(1)
    frame.coords = Skin:Text(frame, 9, "dim")
    -- Shows or hides the quest panel.
    frame.quests = TextButton(frame, 9, "text2")
    frame.quests:SetScript("OnClick", function()
        if FG.Tracker then FG.Tracker:Toggle() end
    end)
    frame.message = Skin:Text(frame, 11, "text2")
    frame.message:SetWordWrap(true)
    frame.message:SetPoint("TOPLEFT", PAD, -46)
    frame.message:SetPoint("RIGHT", -PAD, 0)
end

function Card:Create(guideState)
    state = guideState
    frame = CreateFrame("Frame", "PathwrightTodo", FG.UIRoot, "BackdropTemplate")
    frame:SetWidth(WIDTH)
    frame:SetClampedToScreen(true)
    frame:SetPoint(unpack(state.point or { "TOPRIGHT", UIParent, "TOPRIGHT", -30, -190 }))
    FG:Draggable(frame, function(self) state.point = FG.PinTopLeft(self) or state.point end)
    frame.rows, frame.nextRows = {}, {}
    Header()
    Sections()
    Skin:Style(frame, "window", { frame.zone, frame.stepLine, frame.level, frame.planned })
    -- The tools show while the mouse is over the card.
    frame:SetScript("OnUpdate", function(self, elapsed)
        self.wait = (self.wait or 0) - elapsed
        if self.wait > 0 then return end
        self.wait = 0.1
        local over = self:IsMouseOver() and true or false
        if over == self.over then return end
        self.over = over
        self.tools:SetShown(over)
        self.level:SetShown(not over)
        self.planned:SetShown(not over and self.hasPlan == true)
    end)
    frame:SetScale(FG:Get("scale"))
    FG:OnSetting("scale", function(v) frame:SetScale(v) end)
    FG:Zoomable(frame)
    frame:Hide()
end

function Card:Frame() return frame end

function Card:Hide()
    if frame and FG.CanLayout(frame) then frame:Hide() end
end

local function HideAll(list, from)
    for i = from, #list do
        list[i]:Hide()
    end
end

--- The size of `count` buttons in a row across the card: the toolstrip's, smaller when they
--- would not all fit.
local function TopToolSize(count)
    local wanted = FG.Toolstrip.Layout().size
    local fit = math.floor((WIDTH - 2 * PAD - (count - 1) * TOP_TOOL_GAP) / count)
    return math.max(TOP_TOOL_MIN, math.min(wanted, fit))
end

function Card:Render(view)
    if not frame then return end
    -- Where the toolstrip's buttons go in this drawing (Toolstrip.lua places them): none yet.
    Card.places = nil
    local resize = FG.CanLayout(frame)
    if view.hidden then
        if resize then frame:Hide() end
        return
    end
    if resize then frame:Show() end
    if FG.Compass then FG.Compass:Free() end

    local sections = not view.message
    frame.hasPlan = sections and type(view.planned) == "number" and type(view.level) == "number"
    for _, f in ipairs({
        frame.stepLine,
        frame.level,
        frame.planned,
        frame.xp,
        frame.xpFill,
        frame.xpMark,
        frame.nowLabel,
        frame.autoAccept,
        frame.nextLabel,
        frame.footLine,
        frame.coords,
        frame.more,
    }) do
        f:SetShown(sections)
    end
    frame.message:SetShown(not sections)
    if not sections then
        Card.HideHearthButtons(hearthButtons, 1)
        frame.zone:SetText("Pathwright")
        frame.message:SetText(view.message)
        for _, list in ipairs({ frame.rows, frame.nextRows }) do
            HideAll(list, 1)
        end
        for _, f in ipairs({
            frame.ahead,
            frame.dungeon,
            frame.talent,
            frame.tabs.next,
            frame.tabs.pickup,
            frame.empty,
            frame.quests,
        }) do
            f:Hide()
        end
        if resize then frame:SetHeight(56 + (tonumber(frame.message:GetStringHeight()) or 24)) end
        return
    end

    -- Header.
    frame.zone:SetText(view.zone or "")
    frame.stepLine:SetText(string.format(L.stepOf, view.step, view.total))
    local levelColor = "text"
    if frame.hasPlan then
        -- How far ahead of the guide's plan, or behind, when its steps say the XP they give.
        local track = FG.XpPlan and FG.XpPlan:Text()
        levelColor = view.level >= view.planned and "green" or (view.level + 1 >= view.planned and "gold" or "red")
        frame.planned:SetText(
            string.format(L.planned, view.planned)
                .. (track and (" • " .. track) or "")
                .. (view.timing ~= "" and (" • " .. view.timing) or "")
        )
    else
        frame.planned:SetText("")
    end
    -- A level the card cannot read is left blank rather than formatted (that raised an error).
    if type(view.level) == "number" then
        frame.level:SetText(Skin.Hex(levelColor) .. string.format(L.level, view.level) .. "|r")
    else
        frame.level:SetText("")
    end
    frame.level:SetShown(not frame.over)
    frame.planned:SetShown(not frame.over and frame.hasPlan)

    local y = -42
    -- XP against the guide's.
    frame.xp:ClearAllPoints()
    frame.xp:SetPoint("TOPLEFT", PAD, y)
    frame.xp:SetPoint("TOPRIGHT", -PAD, y)
    if FG.XpPlan then FG.XpPlan:Draw(frame.xpBar, WIDTH - 2 * PAD) end
    y = y - 12

    -- The toolstrip's buttons, when it shows some here: a row of them under the header, and
    -- beside their tasks below. Positions from the card's top left corner.
    local dock = FG.Toolstrip and FG.Toolstrip.DockPlan and FG.Toolstrip:DockPlan(view.actions) or nil
    local places = { rows = {} }
    if dock and dock.top then
        local size = TopToolSize(dock.count)
        places.top = { x = PAD, y = y, size = size, step = size + TOP_TOOL_GAP }
        y = y - size - TOP_TOOL_UNDER
    end

    frame.ahead:SetShown(view.ahead ~= nil)
    if view.ahead then
        frame.ahead:ClearAllPoints()
        frame.ahead:SetPoint("TOPLEFT", PAD - 2, y)
        frame.ahead:SetPoint("TOPRIGHT", -PAD + 2, y)
        frame.ahead.text:SetText(string.format(L.ahead, view.ahead.lvl))
        frame.ahead.go:SetText(string.format(L.skip, view.ahead.steps))
        y = y - 30
    end

    frame.dungeon:SetShown(view.dungeon ~= nil)
    if view.dungeon then
        frame.dungeon:ClearAllPoints()
        frame.dungeon:SetPoint("TOPLEFT", PAD - 2, y)
        frame.dungeon:SetPoint("TOPRIGHT", -PAD + 2, y)
        frame.dungeon.text:SetText(string.format(FG.Guide.L.dungeonLeft, view.dungeon.name, view.dungeon.steps))
        frame.dungeon.go:SetText(FG.Guide.L.skipDungeon)
        y = y - 30
    end

    frame.nowLabel:ClearAllPoints()
    frame.nowLabel:SetPoint("TOPLEFT", PAD, y)
    local labelWidth = math.ceil(frame.autoAccept.label:GetStringWidth()) + 2
    local autoScale = math.min(AUTO_ACCEPT_SCALE, (WIDTH - 2 * PAD) / (AUTO_ACCEPT_BOX + labelWidth))
    frame.autoAcceptScale = autoScale
    frame.autoAccept:SetScale(autoScale)
    frame.autoAccept:ClearAllPoints()
    -- Offsets of a scaled frame are in its own units.
    frame.autoAccept:SetPoint("TOPRIGHT", -PAD / autoScale - labelWidth, (y + 3) / autoScale)
    frame.autoAccept:SetHitRectInsets(0, -labelWidth, 0, 0)
    y = y - 14 - math.max(0, math.ceil(AUTO_ACCEPT_BOX * autoScale) - 16)
    local hearthCount = 0
    for i, v in ipairs(view.tasks) do
        local row = TaskRow(i)
        local tools = dock and dock.side and v.kind ~= "farm" and not v.done and dock.of[v.step] or 0
        local h = DrawTask(row, v, view, dock and dock.side, tools)
        if tools > 0 and dock.side == "left" then
            places.rows[v.step] = { x = TEXT_LEFT, y = y - 4, size = ROW_TOOL, step = ROW_TOOL_STEP }
        elseif tools > 0 then
            places.rows[v.step] = { x = WIDTH - PAD - ROW_TOOL, y = y - 4, size = ROW_TOOL, step = -ROW_TOOL_STEP }
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, y)
        row:SetPoint("TOPRIGHT", 0, y)
        row:SetHeight(h)
        row:Show()
        if v.kind == "hearth" and not v.done then
            hearthCount = hearthCount + 1
            Card.PlaceHearthButton(hearthButtons, frame, hearthCount, v.index, "TOPLEFT", 10, y - 4, 20)
        end
        y = y - h
    end
    Card.HideHearthButtons(hearthButtons, hearthCount + 1)
    HideAll(frame.rows, #view.tasks + 1)

    local t = view.talent
    frame.talent:SetShown(t ~= nil)
    if t then
        frame.talent:ClearAllPoints()
        frame.talent:SetPoint("TOPLEFT", PAD - 2, y - 4)
        frame.talent:SetPoint("TOPRIGHT", -PAD + 2, y - 4)
        frame.talent.icon:SetTexture(t.icon)
        frame.talent.text:SetText(
            string.format(L.talent, t.name) .. "  " .. Skin.Hex("muted") .. (t.rank + 1) .. "/" .. t.maxRank .. "|r"
        )
        y = y - 40
    else
        y = y - 4
    end

    -- Next steps or quests to pick up.
    frame.nextLabel:ClearAllPoints()
    frame.nextLabel:SetPoint("TOPLEFT", PAD, y - 3)
    local tab = view.nextTab
    frame.tabs.next:SetLabel(L.steps)
    frame.tabs.pickup:SetLabel(string.format(L.pickup, #view.pickups))
    frame.tabs.pickup:ClearAllPoints()
    frame.tabs.pickup:SetPoint("TOPRIGHT", -PAD, y)
    frame.tabs.next:ClearAllPoints()
    frame.tabs.next:SetPoint("RIGHT", frame.tabs.pickup, "LEFT", -2, 0)
    for key, b in pairs(frame.tabs) do
        b:Show()
        b.bg:SetShown(key == tab)
        b.bg:SetColorTexture(Skin.colors.line[1], Skin.colors.line[2], Skin.colors.line[3], 1)
        TextColor(b.label, key == tab and "text" or "muted")
    end
    y = y - 20
    local list = tab == "pickup" and view.pickups or view.next
    local limit = expanded and NEXT_MORE or NEXT_LINES
    local shown, n = 0, 0
    for _, v in ipairs(list) do
        if shown >= limit then break end
        n = n + 1
        local row = NextRow(n)
        local h = DrawNext(row, v, tab == "pickup")
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, y)
        row:SetPoint("TOPRIGHT", 0, y)
        y = y - h
        if not v.marker then shown = shown + 1 end
    end
    HideAll(frame.nextRows, n + 1)
    frame.empty:SetShown(#list == 0)
    if #list == 0 then
        frame.empty:ClearAllPoints()
        frame.empty:SetPoint("TOPLEFT", PAD + 2, y)
        frame.empty:SetText(tab == "pickup" and L.noPickup or "")
        y = y - 15
    end
    local steps = 0
    for _, v in ipairs(list) do
        if not v.marker then steps = steps + 1 end
    end
    local hidden = steps - shown
    frame.more:SetShown(hidden > 0 or expanded)
    if hidden > 0 or expanded then
        frame.more:ClearAllPoints()
        frame.more:SetPoint("TOPLEFT", PAD + 2, y - 2)
        frame.more:SetPoint("TOPRIGHT", -PAD, y - 2)
        frame.more.label:SetText(hidden > 0 and string.format(L.more, hidden) or L.less)
        y = y - 18
    end

    -- Footer: where the target is (and which of its places), the quest panel's button.
    y = y - 4
    frame.footLine:ClearAllPoints()
    frame.footLine:SetPoint("TOPLEFT", 1, y)
    frame.footLine:SetPoint("TOPRIGHT", -1, y)
    frame.coords:ClearAllPoints()
    frame.coords:SetPoint("TOPLEFT", PAD, y - 5)
    frame.coords:SetText((view.coords or "") .. (view.spot and ("  •  " .. view.spot) or ""))
    frame.quests:SetShown(FG:Get("trackerShown") and true or false)
    frame.quests:SetLabel(FG:Get("questPanel") and L.hideQuests or L.showQuests)
    frame.quests:ClearAllPoints()
    frame.quests:SetPoint("TOPRIGHT", -PAD + 4, y - 3)
    y = y - 22

    if resize then
        frame:SetHeight(-y + 2)
        -- A position saved anchored by the bottom: from now on the card grows downwards.
        state.point = FG.PinTopIfNeeded(frame) or state.point
    end
    if dock then Card.places = places end
end
