-- Pick a guide from the same sections and filters as the settings page, then open it in a tab.

local FG = Pathwright
local T = FG.T
local Skin = FG.Skin
local Browser = { offset = 0 }
FG.GuideBrowser = Browser

local L = {
    title = T("Guides"),
    open = T("Open"),
    switch = T("Follow it"),
    closeTab = T("Close the tab"),
    startOver = T("Start over"),
    following = T("You follow this guide"),
    inTab = T("Open in a tab"),
    forOther = T("Made for another race or class"),
    steps = T("%d steps, %d quests"),
    forYou = T("(%d for this character)"),
    progress = T("Step %d of %d"),
    percent = T("%d%% complete"),
    questsDone = T("Quests %d of %d"),
    tipQuests = T("(Quests Complete %d/%d)"),
    planned = T("planned %d"),
    lLevels = T("Levels"),
    lFor = T("For"),
    lLength = T("Length"),
    lProgress = T("Progress"),
    lNext = T("Next guide"),
    lSource = T("Source"),
    notStarted = T("Not started"),
    none = T("No matching guides"),
    pick = T("Pick a guide in the list"),
    shown = T("%d-%d of %d"),
}

local WIDTH, HEIGHT = 730, 492
local LIST_W = 385
local ROW_H, ROWS = 26, 13
local DETAIL_ROWS = 6
local frame

local function Color(name)
    local c = Skin.colors[name]
    return c[1], c[2], c[3]
end

local function Paint(texture, color, alpha)
    local r, g, b = Color(color)
    texture:SetColorTexture(r, g, b, alpha or 1)
end

local LevelColor = FG.Options.GuideLevelColor

--- The quests a route hands in (each counted once; those it only takes or works on when it hands
--- none in) that are for this character: how many it has done, how many there are. Those the
--- guide passes without their being done (Guide:QuestsPassed) are not counted, so a guide with no
--- step left to do is complete. A zone guide's quest the character is still too low for is
--- counted all the same: the zone is done at any level, and the quest comes back with the level.
--- Last: how many the guide has in all, whoever plays it.
local function Quests(r, name)
    local seen, all, total, done = {}, {}, 0, 0
    local flagged = FG.QuestLog.IsQuestFlaggedCompleted
    local turnins = false
    for _, s in ipairs(r.steps or {}) do
        if s.q then
            all[s.q] = true
            if s.k == "turnin" then
                seen[s.q], turnins = true, true
            end
        end
    end
    if not turnins then seen = all end
    local passed = FG.Guide:QuestsPassed(r, name, true)
    local guide = 0
    for q in pairs(seen) do
        guide = guide + 1
        if flagged and FG.Readable(flagged(q)) == true then
            done, total = done + 1, total + 1
        elseif not passed[q] then
            total = total + 1
        end
    end
    return done, total, next(seen) ~= nil, guide
end

--- How far the character is in a guide, opened or not: the percentage of its quests done (of its
--- steps passed for a guide without quests), the quests done, the quests there are for the
--- character, and the quests the guide has in all. A guide whose quests are all passed for the
--- character has nothing left: complete.
local function Completion(g)
    local done, total, quests, guide = Quests(g.route, g.name)
    if total > 0 then return math.floor(done / total * 100), done, total, guide end
    if quests then return 100, 0, 0, guide end
    local step, steps = FG.Guide:Progress(g.name)
    if step and steps > 0 then return math.floor((math.min(step, steps) - 1) / steps * 100), 0, 0, 0 end
    return 0, 0, 0, 0
end

Browser.Completion = Completion

--- A row's ground: the color of the guide's difficulty, stronger under the mouse or picked.
local function Tint(r, alpha)
    local c = Skin.colors[r.color or "muted"]
    r.tint:SetColorTexture(c[1], c[2], c[3], alpha)
end

local function Row(i)
    local r = CreateFrame("Button", nil, frame.list)
    r:SetSize(LIST_W - 12, ROW_H - 2)
    r:SetPoint("TOPLEFT", 6, -6 - (i - 1) * ROW_H)
    -- An edge in the accent's color (the guide picked), the window's ground, the difficulty over it.
    r.edge = r:CreateTexture(nil, "BACKGROUND")
    FG.Skin:Track(r.edge)
    r.edge:SetAllPoints()
    Paint(r.edge, "accent", 1)
    r.bg = r:CreateTexture(nil, "BORDER")
    FG.Skin:Track(r.bg)
    r.bg:SetPoint("TOPLEFT", 1, -1)
    r.bg:SetPoint("BOTTOMRIGHT", -1, 1)
    Paint(r.bg, "bg", 1)
    r.tint = r:CreateTexture(nil, "ARTWORK")
    FG.Skin:Track(r.tint)
    r.tint:SetPoint("TOPLEFT", 1, -1)
    r.tint:SetPoint("BOTTOMRIGHT", -1, 1)
    -- A bar on the left: the guide followed (accent), one open in a tab (muted).
    r.mark = r:CreateTexture(nil, "OVERLAY")
    FG.Skin:Track(r.mark)
    r.mark:SetPoint("TOPLEFT", 1, -1)
    r.mark:SetPoint("BOTTOMLEFT", 1, 1)
    r.mark:SetWidth(3)
    r.percent = Skin:Text(r, 11, "text2")
    r.percent:SetPoint("RIGHT", -8, 0)
    r.percent:SetWidth(40)
    r.percent:SetJustifyH("RIGHT")
    r.name = Skin:Text(r, 11, "text")
    r.name:SetPoint("LEFT", 10, 0)
    r.name:SetPoint("RIGHT", r.percent, "LEFT", -6, 0)
    r.name:SetWordWrap(false)
    r:SetScript("OnClick", function(self)
        Browser.picked = self.guide and self.guide.name
        Browser:Fill()
    end)
    r:SetScript("OnDoubleClick", function(self)
        if self.guide then Browser:Open(self.guide.name) end
    end)
    r:SetScript("OnEnter", function(self)
        local g = self.guide
        if not g then return end
        if g.name ~= Browser.picked then Tint(self, 0.34) end
        local percent, done, total = Completion(g)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(g.name, 1, 1, 1, 1, true)
        GameTooltip:AddLine(string.format(L.percent, percent), 0.8, 0.8, 0.8)
        GameTooltip:AddLine(string.format(L.tipQuests, done, total), 0.8, 0.8, 0.8)
        if self.status and self.status ~= "" then GameTooltip:AddLine(self.status, 0.49, 0.553, 1) end
        if not g.fits then GameTooltip:AddLine(L.forOther, 1, 0.565, 0.251) end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function(self)
        if self.guide and self.guide.name ~= Browser.picked then Tint(self, 0.2) end
        GameTooltip:Hide()
    end)
    return r
end

local function Create()
    frame = CreateFrame("Frame", "PathwrightGuideBrowser", FG.UIRoot, "BackdropTemplate")
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    FG:Draggable(frame)
    frame.title = Skin:Text(frame, 15, "text")
    frame.title:SetPoint("TOPLEFT", 14, -12)
    frame.title:SetText(L.title)
    frame.close = Skin:CloseButton(frame)
    -- Paste a guide made in the Pathwright web app (Import.lua).
    frame.import = Skin:Button(frame, T("Import a guide…"), 120, function()
        if FG.Import then FG.Import:Open() end
    end)
    frame.import:SetPoint("TOPRIGHT", -34, -8)
    -- Delete the guides imported from the web app (asks first; Import.lua).
    frame.clearImported = Skin:Button(frame, T("Delete the imported guides"), 170, function()
        if FG.Import then FG.Import:AskClear() end
    end)
    frame.clearImported:SetPoint("RIGHT", frame.import, "LEFT", -6, 0)

    frame.filters = FG.Options.GuideFilters(frame, "PathwrightBrowserGuideFilters", function()
        Browser.offset, Browser.picked = 0, nil
        Browser:Fill()
    end, true)
    frame.filters:SetPoint("TOPLEFT", 14, -38)
    frame.filters:SetPoint("TOPRIGHT", -14, -38)

    -- The list.
    frame.list = CreateFrame("Frame", nil, frame)
    frame.list:SetPoint("TOPLEFT", 12, -100)
    frame.list:SetSize(LIST_W, ROWS * ROW_H + 12)
    frame.list.bg = frame.list:CreateTexture(nil, "BACKGROUND")
    FG.Skin:Track(frame.list.bg)
    frame.list.bg:SetAllPoints()
    Paint(frame.list.bg, "line", 0.35)
    frame.list:EnableMouseWheel(true)
    frame.list:SetScript("OnMouseWheel", function(_, delta)
        Browser.offset = math.max(0, math.min(Browser.maxOffset or 0, Browser.offset - delta))
        Browser:Fill()
    end)
    frame.rows = {}
    for i = 1, ROWS do
        frame.rows[i] = Row(i)
    end
    frame.empty = Skin:Text(frame.list, 11, "muted")
    frame.empty:SetPoint("CENTER")
    frame.empty:SetText(L.none)
    frame.shown = Skin:Text(frame, 9, "muted")
    frame.shown:SetPoint("TOP", frame.list, "BOTTOM", 0, -8)
    frame.prevPage = Skin:Button(frame, T("Previous"), 76, function()
        Browser.offset = math.max(0, Browser.offset - ROWS)
        Browser:Fill()
    end)
    frame.prevPage:SetPoint("TOPLEFT", frame.list, "BOTTOMLEFT", 0, -4)
    frame.nextPage = Skin:Button(frame, T("Next"), 76, function()
        Browser.offset = math.min(Browser.maxOffset, Browser.offset + ROWS)
        Browser:Fill()
    end)
    frame.nextPage:SetPoint("TOPRIGHT", frame.list, "BOTTOMRIGHT", 0, -4)

    -- The guide picked.
    -- Its name, what the character does with it, then a label over each value, one under the
    -- other: a value that wraps pushes the next ones down.
    local x = LIST_W + 28
    local width = WIDTH - x - 16
    frame.dName = Skin:Text(frame, 15, "text")
    frame.dName:SetPoint("TOPLEFT", x, -100)
    frame.dName:SetWidth(width)
    frame.dName:SetJustifyH("LEFT")
    frame.dName:SetWordWrap(true)
    frame.dStatus = Skin:Text(frame, 10, "accent")
    frame.dStatus:SetPoint("TOPLEFT", frame.dName, "BOTTOMLEFT", 0, -4)
    frame.dStatus:SetWidth(width)
    frame.dStatus:SetJustifyH("LEFT")
    frame.dRule = Skin:Fill(frame, "ARTWORK", "line", 1)
    frame.dRule:SetHeight(1)
    frame.dRule:SetPoint("TOPLEFT", frame.dStatus, "BOTTOMLEFT", 0, -10)
    frame.dRule:SetWidth(width)
    local rows, above = {}, frame.dRule
    for i = 1, DETAIL_ROWS do
        local label = Skin:Text(frame, 9, "muted")
        label:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, i == 1 and -10 or -12)
        label:SetWidth(width)
        label:SetJustifyH("LEFT")
        local value = Skin:Text(frame, 12, "text2")
        value:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -3)
        value:SetWidth(width)
        value:SetJustifyH("LEFT")
        value:SetWordWrap(true)
        rows[i] = { label = label, value = value }
        above = value
    end
    frame.dRows = rows
    -- Under the progress: the gauge of the guide's card, how the character keeps up with its plan.
    frame.planTrack = Skin:Fill(frame, "ARTWORK", "xpTrack", 1)
    frame.planTrack:SetHeight(4)
    frame.planTrack:SetWidth(width)
    frame.planFill = Skin:Fill(frame, "OVERLAY", "green", 1)
    frame.planBar = { track = frame.planTrack, fill = frame.planFill }
    frame.planWidth = width
    frame.openButton = Skin:Button(frame, L.open, 110, function()
        if Browser.picked then Browser:Open(Browser.picked) end
    end)
    -- In the bottom right corner of the details; Start over is in the bottom left one.
    frame.openButton:SetPoint("BOTTOMRIGHT", -16, 16)
    frame.closeTab = Skin:Button(frame, L.closeTab, 110, function()
        if Browser.picked then
            FG.Guide:CloseTab(Browser.picked)
            Browser:Fill()
        end
    end)
    -- Open the guide from its start (asks about the quests well below the character's level).
    frame.startOver = Skin:Button(frame, L.startOver, 110, function()
        if Browser.picked then Browser:StartOver(Browser.picked) end
    end)
    frame.startOver:SetPoint("BOTTOMLEFT", x, 16)
    frame.closeTab:SetPoint("BOTTOMLEFT", frame.startOver, "TOPLEFT", 0, 8)

    Skin:Style(frame, "window", { frame.title, frame.empty, frame.shown, frame.dName, frame.dStatus })
    frame:SetScale(FG:Get("scale") or 1)
    if UISpecialFrames then table.insert(UISpecialFrames, "PathwrightGuideBrowser") end
    frame:Hide()
end

--- Draw the window from the guides of the moment.
function Browser:Fill()
    if not frame or not frame:IsShown() then return end
    local guides = frame.filters:Results()
    self.maxOffset = math.max(0, #guides - ROWS)
    self.offset = math.min(self.offset, self.maxOffset)
    local open = {}
    for _, name in ipairs(FG.Guide:Tabs()) do
        open[name] = true
    end
    local current = FG.Guide:RouteName()
    local picked
    for i, r in ipairs(frame.rows) do
        local g = guides[self.offset + i]
        r.guide = g
        if g then
            local route = g.route
            r.color = LevelColor(route.fromLevel, route.toLevel)
            r.name:SetText(FG.Options.GuideTitle(g))
            r.name:SetTextColor(Color(g.fits and "text" or "muted"))
            r.percent:SetText(Completion(g) .. "%")
            r.status = g.name == current and L.following or open[g.name] and L.inTab or ""
            r.mark:SetShown(r.status ~= "")
            Paint(r.mark, g.name == current and "accent" or "muted", 1)
            if g.name == self.picked then
                r.edge:Show()
                Tint(r, 0.42)
                picked = g
            else
                r.edge:Hide()
                Tint(r, 0.2)
            end
            r:Show()
        else
            r:Hide()
        end
    end
    frame.empty:SetShown(#guides == 0)
    frame.prevPage:SetShown(#guides > ROWS)
    frame.nextPage:SetShown(#guides > ROWS)
    frame.prevPage:SetEnabled(self.offset > 0)
    frame.nextPage:SetEnabled(self.offset < self.maxOffset)
    frame.shown:SetText(
        #guides > ROWS and string.format(L.shown, self.offset + 1, math.min(#guides, self.offset + ROWS), #guides) or ""
    )
    -- The guide picked may be scrolled away: still shown.
    if not picked and self.picked then
        for _, g in ipairs(guides) do
            if g.name == self.picked then picked = g end
        end
    end
    self.picked = picked and picked.name
    self:Details(picked, open, current)
end

--- Who a guide is for: the character, or the race and class it was made for.
local function ForWhom(g)
    local who = FG.Options.RaceClass and FG.Options.RaceClass(g.route) or ""
    if g.fits then return who end
    return who .. "\n" .. Skin.Hex("orange") .. L.forOther .. "|r"
end

function Browser:Details(g, open, current)
    local rows = frame.dRows
    for _, row in ipairs(rows) do
        row.label:SetText("")
        row.value:SetText("")
    end
    frame.dStatus:SetText("")
    frame.planTrack:Hide()
    frame.planFill:Hide()
    if not g then
        frame.dName:SetText(L.pick)
        frame.dName:SetTextColor(Color("muted"))
        frame.dRule:Hide()
        frame.openButton:Hide()
        frame.closeTab:Hide()
        frame.startOver:Hide()
        return
    end
    local r = g.route
    frame.dName:SetText(g.name)
    frame.dName:SetTextColor(Color("text"))
    frame.dStatus:SetText(g.name == current and L.following or open[g.name] and L.inTab or "")
    frame.dRule:Show()
    local step, total = FG.Guide:Progress(g.name)
    local percent, done, quests, inGuide = Completion(g)
    -- The guide's own size, and beside it how many of its quests count for this character when
    -- some do not (their lead-in quest never done, or another class's).
    local length = string.format(L.steps, #(r.steps or {}), inGuide)
    if quests ~= inGuide then length = length .. " " .. string.format(L.forYou, quests) end
    local color = Skin.Hex(LevelColor(r.fromLevel, r.toLevel))
    -- Against the guide's plan, where the character is in it: the level planned, how far from it.
    local delta, plannedLevel
    if FG.XpPlan and FG.XpPlan.DeltaFor then
        delta, plannedLevel = FG.XpPlan:DeltaFor(g.name, r)
    end
    local plan = delta and (string.format(L.planned, plannedLevel) .. "  •  " .. FG.XpPlan:Words(delta)) or nil
    local list = {
        { L.lLevels, color .. string.format("%d-%d", r.fromLevel or 0, r.toLevel or 0) .. "|r" },
        { L.lFor, ForWhom(g) },
        { L.lLength, length },
        {
            L.lProgress,
            string.format(L.percent, percent)
                .. "  •  "
                .. string.format(L.questsDone, done, quests)
                .. "\n"
                .. (step and string.format(L.progress, math.min(step, total), total) or L.notStarted)
                .. (plan and ("\n" .. plan) or ""),
        },
        r.next and { L.lNext, r.next } or false,
        { L.lSource, FG.Options.GuideSectionName(g) },
    }
    local n = 0
    for _, item in ipairs(list) do
        if item then
            n = n + 1
            rows[n].label:SetText(item[1]:upper())
            rows[n].value:SetText(item[2])
            if delta and item[1] == L.lProgress then
                -- In the gap under the progress lines, above the next label.
                frame.planTrack:ClearAllPoints()
                frame.planTrack:SetPoint("TOPLEFT", rows[n].value, "BOTTOMLEFT", 0, -4)
                frame.planTrack:Show()
                frame.planFill:Show()
                FG.XpPlan:DrawGauge(frame.planBar, frame.planWidth, delta)
            end
        end
    end
    frame.openButton:SetText(open[g.name] and L.switch or L.open)
    frame.openButton:SetShown(g.name ~= current)
    frame.closeTab:SetShown(open[g.name] and true or false)
    frame.startOver:Show()
end

--- Open the guide `name` from its start, in place of where the character was in it: asked first,
--- the window staying open behind the question.
function Browser:StartOver(name) FG.Guide:AskStartOver(name) end

--- Close the window (the guide was started over).
function Browser:Close()
    if frame then frame:Hide() end
end

--- Open the guide `name` in a tab and follow it.
function Browser:Open(name)
    FG.Guide:Choose(name)
    if frame then frame:Hide() end
end

--- Open the window or close it, retaining the section and its filters.
function Browser:Toggle()
    if not frame then Create() end
    if frame:IsShown() then return frame:Hide() end
    self.picked = FG.Guide:RouteName()
    self.offset = 0
    frame:Show()
    self:Fill()
end

function Browser:IsShown() return frame and frame:IsShown() or false end

-- The window follows the guides: refreshed when they change while it is open.
FG:On("PLAYER_LEVEL_UP", function() Browser:Fill() end)
