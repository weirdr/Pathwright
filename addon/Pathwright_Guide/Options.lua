-- The guide part's pages in the game's options (under the addon's: Pathwright_Profile/Options.lua).
-- On the main page, the guides in use: the one this character follows, another to follow, start
-- over, delete, import. Then a page per group of the settings' schema (SettingsSchema.lua), its
-- sections as headers, each setting one of the game's controls (check box, slider, drop-down)
-- reading and writing FG:Get / FG:Save, and the addon's language. A change is saved and applied at
-- once; after one applied only after a /reload, the game's dialog offers to reload.

local FG = Pathwright
local T = FG.T
local Options = FG.Options

-- The guides on the main page ---------------------------------------------------------------

local ROW = 38
local LIST_TOP, PAGER_HEIGHT = 94, 24

StaticPopupDialogs["PATHWRIGHT_DELETE_GUIDE"] = {
    text = T("Delete the guide %s?"),
    button1 = YES,
    button2 = NO,
    OnAccept = function(_, name)
        if name and FG.Import:Delete(name) then FG:Print(T("guide %s deleted"), name) end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

--- "Race Class" of a guide (the game's names, the class in its color), its numbers when unknown.
local function RaceClass(r)
    local race = C_CreatureInfo and C_CreatureInfo.GetRaceInfo and r.race and C_CreatureInfo.GetRaceInfo(r.race)
    local class = C_CreatureInfo and C_CreatureInfo.GetClassInfo and r.class and C_CreatureInfo.GetClassInfo(r.class)
    local raceName = race and race.raceName
    local className, classFile = class and class.className, class and class.classFile
    -- Without C_CreatureInfo: the character's own names when they are its race and class.
    local myRaceName, _, myRace = UnitRace("player")
    local myClassName, myClassFile, myClass = UnitClass("player")
    if not raceName and r.race == FG.Readable(myRace) then raceName = myRaceName end
    if not className and r.class == FG.Readable(myClass) then
        className, classFile = myClassName, myClassFile
    end
    raceName = raceName or (r.race and "#" .. tostring(r.race)) or "?"
    className = className or (r.class and "#" .. tostring(r.class)) or "?"
    local color = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
    if color and color.r then
        className = string.format("|cff%02x%02x%02x%s|r", color.r * 255, color.g * 255, color.b * 255, className)
    end
    return raceName .. " " .. className
end

--- The line under a guide's name: who it is for, its levels, when it was computed, where from.
local function GuideDetails(guide)
    local r = guide.route
    local parts = { RaceClass(r) }
    if r.fromLevel and r.toLevel then parts[#parts + 1] = string.format(T("levels %d-%d"), r.fromLevel, r.toLevel) end
    if guide.created and guide.created > 0 and date then
        parts[#parts + 1] = string.format(T("computed on %s"), date("%Y-%m-%d", guide.created))
    end
    if guide.version then parts[#parts + 1] = "v" .. tostring(guide.version) end
    parts[#parts + 1] = guide.source == "import" and T("imported")
        or guide.source == "builtin" and T("built into the addon")
        or T("from the app (managed by the app)")
    return table.concat(parts, "  •  ")
end

Options.GuideDetails = GuideDetails
Options.RaceClass = RaceClass

-- "default": the leveling guides. "zones": the full zone guides, every quest of one zone each.
-- "dungeons": the dungeon guides, every quest of one dungeon each.
local sections = { "imported", "default", "zones", "dungeons", "restedxp" }
local sectionNames = {
    imported = T("Imported"),
    default = T("Default"),
    zones = T("Full Zone Guides"),
    dungeons = T("Dungeon Guides"),
    restedxp = "RestedXP",
}
-- The tabs' widths: the zone guides' name is the long one.
local sectionWidths = { imported = 100, default = 100, zones = 150, dungeons = 140, restedxp = 100 }

local function Section(g)
    if g.source ~= "builtin" then return "imported" end
    if g.route.dungeon == true then return "dungeons" end
    if g.route.zone == true then return "zones" end
    return (g.route.origin or ""):match("^RXPGuides%s*/") and "restedxp" or "default"
end

function Options.GuideTitle(g)
    if Section(g) == "restedxp" then return g.name:match("^.- / (.+)$") or g.name end
    return g.name
end

function Options.GuideSectionName(g) return sectionNames[Section(g)] end

local function LevelBounds(text)
    text = text:gsub("%s+", ""):gsub("–", "-")
    if text == "" then return end
    local level = tonumber(text)
    if level then return level, level end
    local low, high = text:match("^(%d*)%-(%d*)$")
    if not low then return math.huge, -math.huge end
    return tonumber(low) or 1, tonumber(high) or math.huge
end

--- The color of a guide's levels against the character's, as the game colors quests.
function Options.GuideLevelColor(from, to)
    local level = tonumber(FG.Readable(UnitLevel("player"))) or 1
    from = tonumber(from)
    if not from then return "muted" end
    to = tonumber(to) or from
    if level > to + 3 then return "muted" end
    if level > to then return "green" end
    if level >= from - 2 then return "gold" end
    if level >= from - 4 then return "orange" end
    return "red"
end

--- Whether a guide is one to do now: made for the character and its levels yellow or orange for
--- it. The guides open in tabs are, whatever their levels.
local function Relevant(g, open)
    if open[g.name] then return true end
    if not g.fits then return false end
    local color = Options.GuideLevelColor(g.route.fromLevel, g.route.toLevel)
    return color == "gold" or color == "orange"
end

--- Both guide pickers use these controls. Each section keeps its own filters while switching tabs.
--- `themed`: in the addon's colors (its own windows) and not the game's (the game's options).
function Options.GuideFilters(parent, name, changed, themed)
    local Skin = FG.Skin
    local bar = CreateFrame("Frame", name, parent)
    bar:SetHeight(58)
    local filters, tabs = {}, {}
    local section = "imported"
    local selected = false

    local function caption(text)
        if themed then
            local fs = Skin:Text(bar, 10, "text2")
            fs:SetText(text)
            return fs
        end
        local fs = bar:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        FG.Skin:Track(fs)
        fs:SetText(text)
        return fs
    end
    local function field(label, key, anchor, width)
        local title = caption(label)
        if anchor then
            title:SetPoint("LEFT", anchor, "RIGHT", 14, 0)
        else
            title:SetPoint("TOPLEFT", 0, -35)
        end
        local box = themed and Skin:Input(bar, width) or CreateFrame("EditBox", nil, bar, "InputBoxTemplate")
        box:SetSize(width, 20)
        box:SetPoint("LEFT", title, "RIGHT", 8, 0)
        box:SetAutoFocus(false)
        box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        box:SetScript("OnTextChanged", function(self, userInput)
            if not userInput then return end
            filters[section][key] = self:GetText()
            changed()
        end)
        return box
    end
    bar.search = field(T("Search"), "search", nil, 132)
    bar.level = field(T("Level or range"), "level", bar.search, 52)
    Options.Tooltip(bar.level, T("Level or range"), T("Enter a level or a range, such as 38 or 30-40."))
    if themed then
        bar.mine = Skin:Check(bar)
        bar.mine:SetPoint("LEFT", bar.level, "RIGHT", 14, 0)
    else
        bar.mine = CreateFrame("CheckButton", nil, bar, "UICheckButtonTemplate")
        bar.mine:SetSize(22, 22)
        bar.mine:SetPoint("LEFT", bar.level, "RIGHT", 10, 0)
    end
    local mineLabel = caption(T("Only relevant guides"))
    mineLabel:SetPoint("LEFT", bar.mine, "RIGHT", themed and 6 or 2, 0)
    bar.mine:SetScript("OnClick", function(self)
        filters[section].mine = self:GetChecked()
        changed()
    end)

    local function selectSection(key)
        section = key
        local f = filters[key]
        bar.search:SetText(f.search)
        bar.level:SetText(f.level)
        bar.mine:SetChecked(f.mine)
    end
    for i, key in ipairs(sections) do
        filters[key] = { search = "", level = "", mine = false }
        local function pick()
            if selected and section == key then return end
            selected = true
            selectSection(key)
            changed()
        end
        local b = themed and Skin:Button(bar, sectionNames[key], sectionWidths[key], pick)
            or Options.Button(bar, sectionNames[key], sectionWidths[key], pick)
        if i == 1 then
            b:SetPoint("TOPLEFT")
        else
            b:SetPoint("LEFT", tabs[sections[i - 1]], "RIGHT", 4, 0)
        end
        tabs[key] = b
    end
    function bar:Results()
        local list = FG.Import:List()
        local counts = { imported = 0, default = 0, zones = 0, dungeons = 0, restedxp = 0 }
        local initial, current = nil, FG.Guide:RouteName()
        for _, g in ipairs(list) do
            local key = Section(g)
            counts[key] = counts[key] + 1
            if g.name == current then initial = key end
        end
        if not selected and #list > 0 then
            selected = true
            selectSection(
                initial
                    or (
                        counts.imported > 0 and "imported"
                        or counts.default > 0 and "default"
                        or counts.zones > 0 and "zones"
                        or counts.dungeons > 0 and "dungeons"
                        or "restedxp"
                    )
            )
        end
        for key, b in pairs(tabs) do
            b:SetText(sectionNames[key] .. " (" .. counts[key] .. ")")
            if key == section then
                b:LockHighlight()
            else
                b:UnlockHighlight()
            end
        end
        local f = filters[section]
        local query = f.search:lower():match("^%s*(.-)%s*$")
        local low, high = LevelBounds(f.level)
        local open = {}
        for _, tab in ipairs(FG.Guide:Tabs()) do
            open[tab] = true
        end
        local out = {}
        for _, g in ipairs(list) do
            if Section(g) == section and (not f.mine or Relevant(g, open)) and g.name:lower():find(query, 1, true) then
                local first, last = tonumber(g.route.fromLevel), tonumber(g.route.toLevel)
                if not low or (first and (last or first) >= low and first <= high and low <= high) then
                    out[#out + 1] = g
                end
            end
        end
        table.sort(out, function(a, b)
            local af, bf = tonumber(a.route.fromLevel) or math.huge, tonumber(b.route.fromLevel) or math.huge
            if af ~= bf then return af < bf end
            local at, bt = tonumber(a.route.toLevel) or af, tonumber(b.route.toLevel) or bf
            if at ~= bt then return at < bt end
            return a.name < b.name
        end)
        return out
    end
    return bar
end

--- A guide's row: its name and details; Follow, Start over (the guide followed), Delete (imported).
local function GuideRow(parent)
    local row = CreateFrame("Frame", nil, parent)
    row:SetHeight(ROW)
    row.lit = row:CreateTexture(nil, "BACKGROUND")
    FG.Skin:Track(row.lit)
    row.lit:SetAllPoints()
    row.lit:SetColorTexture(1, 0.82, 0, 0.08)
    row.delete = Options.Button(row, T("Delete"), 80, function()
        local name = row.guide and row.guide.name
        if name then StaticPopup_Show("PATHWRIGHT_DELETE_GUIDE", name, nil, name) end
    end)
    row.delete:SetPoint("RIGHT", -6, 0)
    row.follow = Options.Button(row, T("Follow"), 90, function()
        if row.guide then FG.Guide:Choose(row.guide.name) end
    end)
    row.follow:SetPoint("RIGHT", row.delete, "LEFT", -4, 0)
    row.restart = Options.Button(
        row,
        T("Start over"),
        90,
        function() FG.Guide:AskReset() end,
        T("Start over: undo the steps and quests marked done by hand, then go to the first step not done yet")
    )
    row.restart:SetPoint("RIGHT", row.follow, "LEFT", -4, 0)
    -- A group guide with several players of our race and class: which one we are (each click
    -- the next).
    row.who = Options.Button(row, "", 140, function()
        local choices, me = FG.Group:Choices()
        if not choices then return end
        local next = choices[1]
        for i, k in ipairs(choices) do
            if k == me then next = choices[i % #choices + 1] end
        end
        FG.Group:Choose(next)
    end, T("Several players of this group guide are of your race and class: which one you are"))
    row.who:SetPoint("RIGHT", row.restart, "LEFT", -4, 0)
    row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    FG.Skin:Track(row.name)
    row.name:SetPoint("TOPLEFT", 8, -4)
    row.name:SetPoint("RIGHT", row.who, "LEFT", -8, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.details = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    FG.Skin:Track(row.details)
    row.details:SetPoint("TOPLEFT", 8, -21)
    row.details:SetPoint("RIGHT", row.who, "LEFT", -8, 0)
    row.details:SetJustifyH("LEFT")
    row.details:SetWordWrap(false)
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
        if not self.guide then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(self.guide.name)
        GameTooltip:AddLine(GuideDetails(self.guide), 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return row
end

local guideRows = {}

Options:AddBlock(function(parent)
    local block = CreateFrame("Frame", nil, parent)
    local heading = Options.Heading(block, T("Guides"))
    heading:SetPoint("TOPLEFT", 0, 0)
    local clear = Options.Button(
        block,
        T("Delete the imported guides"),
        0,
        function() FG.Import:AskClear() end,
        T("Those of the Pathwright desktop app stay.")
    )
    clear:SetPoint("TOPRIGHT", -6, 2)
    local import = Options.Button(
        block,
        T("Import a guide…"),
        0,
        function() FG.Import:Open() end,
        T("Paste a guide copied from the Pathwright web app.")
    )
    import:SetPoint("RIGHT", clear, "LEFT", -4, 0)
    local page, previousFollowed = 1, nil
    local filters = Options.GuideFilters(block, "PathwrightSettingsGuideFilters", function()
        page = 1
        Options:Refresh()
    end)
    filters:SetPoint("TOPLEFT", 0, -32)
    filters:SetPoint("TOPRIGHT", 0, -32)
    local empty = block:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    FG.Skin:Track(empty)
    empty:SetPoint("TOPLEFT", filters, "BOTTOMLEFT", 0, -8)
    empty:SetPoint("RIGHT", block, "RIGHT", -6, 0)
    empty:SetJustifyH("LEFT")
    empty:SetText(T("No matching guides"))
    local prev = Options.Button(block, T("Previous"), 80, function()
        page = page - 1
        Options:Refresh()
    end)
    local nextPage = Options.Button(block, T("Next"), 80, function()
        page = page + 1
        Options:Refresh()
    end)
    local pages = block:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    FG.Skin:Track(pages)
    prev:SetPoint("BOTTOMLEFT", 0, 0)
    pages:SetPoint("LEFT", prev, "RIGHT", 10, 0)
    nextPage:SetPoint("LEFT", pages, "RIGHT", 10, 0)

    --- Bring the rows to the guides in use and the one followed.
    function block:Refresh(availableHeight)
        local list = filters:Results()
        local room = availableHeight and availableHeight - LIST_TOP or 7 * (ROW + 2) + PAGER_HEIGHT
        local pageSize = math.min(8, math.floor(room / (ROW + 2)))
        if #list > pageSize then pageSize = math.min(8, math.floor((room - PAGER_HEIGHT) / (ROW + 2))) end
        pageSize = math.max(1, pageSize)
        local followed = FG.Guide:RouteName()
        if followed ~= previousFollowed then
            previousFollowed = followed
            for i, g in ipairs(list) do
                if g.name == followed then
                    page = math.ceil(i / pageSize)
                    break
                end
            end
        end
        local lastPage = math.max(1, math.ceil(#list / pageSize))
        page = math.max(1, math.min(page, lastPage))
        local start = (page - 1) * pageSize
        local visible = math.min(pageSize, #list - start)
        local y = LIST_TOP
        for i = 1, visible do
            local guide = list[start + i]
            local row = guideRows[i] or GuideRow(self)
            guideRows[i] = row
            row.guide = guide
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -y)
            row:SetPoint("TOPRIGHT", 0, -y)
            local isFollowed = guide.name == followed
            row.name:SetText(
                Options.GuideTitle(guide) .. (guide.fits and "" or "  |cff808080" .. T("(another character)") .. "|r")
            )
            row.details:SetText(GuideDetails(guide))
            row.lit:SetShown(isFollowed)
            row.follow:SetText(isFollowed and T("Followed") or T("Follow"))
            row.follow:SetEnabled(not isFollowed)
            row.restart:SetShown(isFollowed)
            local choices, me = FG.Group:Choices()
            row.who:SetShown(isFollowed and choices ~= nil)
            row.who:SetText(me and string.format(T("Player: %s"), FG.Group:PlayerName(me)) or T("Choose your player"))
            row.delete:SetShown(guide.source == "import")
            local edge = row
            for _, button in ipairs({ row.delete, row.follow, row.restart, row.who }) do
                if button:IsShown() then
                    button:ClearAllPoints()
                    button:SetPoint("RIGHT", edge, edge == row and "RIGHT" or "LEFT", -4, 0)
                    edge = button
                end
            end
            row.name:SetPoint("RIGHT", edge, "LEFT", -8, 0)
            row.details:SetPoint("RIGHT", edge, "LEFT", -8, 0)
            row:Show()
            y = y + ROW + 2
        end
        for i = visible + 1, #guideRows do
            guideRows[i].guide = false
            guideRows[i]:Hide()
        end
        empty:SetShown(#list == 0)
        if #list == 0 then y = y + 30 end
        pages:SetText(page .. " / " .. lastPage)
        pages:SetShown(lastPage > 1)
        prev:SetShown(lastPage > 1)
        prev:SetEnabled(page > 1)
        nextPage:SetShown(lastPage > 1)
        nextPage:SetEnabled(page < lastPage)
        if lastPage > 1 then y = y + PAGER_HEIGHT end
        clear:SetEnabled(FG.Import:ImportedCount() > 0)
        self:SetHeight(y)
    end
    return block
end)

--- The guide rows of the main page (`.guide`, `.follow`, `.restart`, `.delete`), for the tests.
function Options:GuideRows() return guideRows end

-- The settings' pages -----------------------------------------------------------------------

local PREFIX = "Pathwright_" -- the settings' variables in the game's options
local VAR_TYPES = { bool = "Boolean", number = "Number", select = "String" }

-- Language names in their own language.
local LANGUAGE_NAMES = {
    enUS = "English",
    frFR = "Français",
    deDE = "Deutsch",
    esES = "Español (España)",
    esMX = "Español (México)",
    ptBR = "Português (Brasil)",
    ruRU = "Русский",
    koKR = "한국어",
    zhCN = "简体中文",
    zhTW = "繁體中文",
}

-- The addon's language, beside the schema's settings (its own values: "" for the game's).
local LANGUAGE = {
    key = "locale",
    kind = "select",
    default = "",
    label = "Addon language",
    help = "The addon's texts. The guides keep the language they were made in.",
    reload = true,
}

-- The addon's font, beside the schema's settings too: its choices are the fonts the player's
-- addons share (Skin.Fonts), known in game only. Shown after the addon's colors.
local FONT = {
    key = "uiFont",
    kind = "select",
    default = "",
    label = "Addon font",
    help = "The font of the addon's windows: any font your addons share (LibSharedMedia), or the game's own. With a UI suite's look, the default is the suite's font.",
    after = "uiTheme",
}

local settings = {} -- key -> the game's setting
local writing -- the key a control is writing (no notice back to it)
local reloadAsked

--- Whether the setting `option` depends on is on (or it depends on none).
local function RequirementMet(option)
    if not option.requires then return true end
    local v = FG:Get(option.requires)
    return v ~= false and v ~= "off"
end

--- The choices of a select: { value, label } (the language: the game's, then every language;
--- the font: the default, then every font shared, and the one chosen when it is gone).
local function Choices(option)
    if option == FONT then
        local out = { { value = "", label = T("Default") } }
        local chosen, listed = FG:Get("uiFont"), false
        for _, name in ipairs(FG.Skin.Fonts()) do
            out[#out + 1] = { value = name, label = name }
            listed = listed or name == chosen
        end
        if chosen ~= "" and not listed then
            out[#out + 1] = { value = chosen, label = string.format(T("%s (not installed)"), chosen) }
        end
        return out
    end
    if option ~= LANGUAGE then
        local out = {}
        for _, choice in ipairs(option.options) do
            out[#out + 1] = { value = choice.value, label = T(choice.label) }
        end
        return out
    end
    local game = GetLocale and GetLocale() or "enUS"
    local out = { { value = "", label = string.format(T("Game's language (%s)"), LANGUAGE_NAMES[game] or game) } }
    for _, lang in ipairs(FG.LANGUAGES) do
        out[#out + 1] = { value = lang, label = LANGUAGE_NAMES[lang] }
    end
    return out
end

local function Value(option)
    if option == LANGUAGE then return FG.ChosenLang() or "" end
    return FG:Get(option.key)
end

--- A number as its slider shows it.
local function Shown(option, v)
    if option.percent then return string.format("%d%%", math.floor(v * 100 + 0.5)) end
    if option.step < 1 then return string.format("%.1f", v) end
    return string.format("%d", v)
end

StaticPopupDialogs["PATHWRIGHT_RELOAD"] = {
    text = T("Some changes are applied after /reload."),
    button1 = T("Reload the interface"),
    button2 = T("Later"),
    OnAccept = function() ReloadUI() end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

--- After a change applied only after a /reload: the game's dialog offers to reload, once for the
--- changes made together (the page's Defaults button changes several).
local function AskReload()
    if reloadAsked then return end
    reloadAsked = true
    C_Timer.After(0, function()
        reloadAsked = false
        StaticPopup_Show("PATHWRIGHT_RELOAD")
    end)
end

-- The player's own theme --------------------------------------------------------------------
-- A small window in the addon's look: the ground, the accent and the texts of the theme "Custom",
-- each picked with the game's color picker or typed as "rrggbb", a strip showing the result. With
-- the theme "Custom" chosen, every window takes the colors as they are picked (Skin:Apply).
local COLOR_ROWS = {
    { key = "customBg", label = T("Background"), help = T("Windows and the guide's card") },
    { key = "customAccent", label = T("Accent"), help = T("The top line, the tab chosen, the step under way") },
    { key = "customText", label = T("Text"), help = T("Names and figures; the quieter texts follow it") },
}
local colorsFrame

--- The strip: the theme the three colors make (Skin.CustomPalette), ground, accent line and texts.
local function PreviewColors()
    local f = colorsFrame
    local p = FG.Skin.CustomPalette(FG:Get("customBg"), FG:Get("customAccent"), FG:Get("customText"))
    f.preview.bg:SetColorTexture(p.bg[1], p.bg[2], p.bg[3], 1)
    f.preview.edge:SetColorTexture(p.edge[1], p.edge[2], p.edge[3], 1)
    f.preview.top:SetColorTexture(p.blue[1], p.blue[2], p.blue[3], 1)
    f.preview.title:SetTextColor(p.text[1], p.text[2], p.text[3])
    f.preview.sub:SetTextColor(p.text2[1], p.text2[2], p.text2[3])
    f.preview.link:SetTextColor(p.accent[1], p.accent[2], p.accent[3])
    for _, row in ipairs(f.rows) do
        local hex = FG.Skin.ParseHex(FG:Get(row.key)) or FG.defaults[row.key]
        row.swatch.color:SetColorTexture(
            tonumber(hex:sub(1, 2), 16) / 255,
            tonumber(hex:sub(3, 4), 16) / 255,
            tonumber(hex:sub(5, 6), 16) / 255,
            1
        )
        if not row.box:HasFocus() then row.box:SetText("#" .. hex:upper()) end
    end
end

--- One of the three colors chosen: saved when it is a color (its default: nothing saved).
function Options:SetCustomColor(key, text)
    local hex, ours = FG.Skin.ParseHex(text), false
    for _, row in ipairs(COLOR_ROWS) do
        ours = ours or row.key == key
    end
    if not hex or not ours then return false end
    FG:Save(key, hex ~= FG.defaults[key] and hex or nil)
    if colorsFrame then PreviewColors() end
    return true
end

--- The game's color picker on one of the three colors (its two forms: the newer clients' set-up
--- call, the older ones' fields).
local function PickColor(key)
    local hex = FG.Skin.ParseHex(FG:Get(key)) or FG.defaults[key]
    local r, g, b = tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
    local picker = ColorPickerFrame
    if not picker then return end
    local function Take(red, green, blue)
        Options:SetCustomColor(key, string.format("%02x%02x%02x", red * 255 + 0.5, green * 255 + 0.5, blue * 255 + 0.5))
    end
    local function Changed()
        local red, green, blue = picker:GetColorRGB()
        Take(red, green, blue)
    end
    local function Cancelled() Take(r, g, b) end
    if picker.SetupColorPickerAndShow then
        picker:SetupColorPickerAndShow({ r = r, g = g, b = b, hasOpacity = false, swatchFunc = Changed, cancelFunc = Cancelled })
    else
        picker.hasOpacity, picker.func, picker.cancelFunc = false, Changed, Cancelled
        picker:SetColorRGB(r, g, b)
        picker:Hide()
        picker:Show()
    end
end

local function CreateColors()
    local Skin = FG.Skin
    local f = CreateFrame("Frame", "PathwrightColors", FG.UIRoot, "BackdropTemplate")
    colorsFrame = f
    f:SetSize(380, 292)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    FG:Draggable(f)
    f.title = Skin:Text(f, 15, "text")
    f.title:SetPoint("TOPLEFT", 14, -12)
    f.title:SetText(T("Your colors"))
    f.close = Skin:CloseButton(f)
    f.rows = {}
    for i, def in ipairs(COLOR_ROWS) do
        local row = { key = def.key }
        local y = -44 - (i - 1) * 46
        row.swatch = CreateFrame("Button", nil, f)
        row.swatch:SetSize(30, 30)
        row.swatch:SetPoint("TOPLEFT", 14, y)
        row.swatch.edge = Skin:Fill(row.swatch, "BACKGROUND", "muted", 1)
        row.swatch.edge:SetAllPoints()
        row.swatch.color = row.swatch:CreateTexture(nil, "ARTWORK")
        FG.Skin:Track(row.swatch.color)
        row.swatch.color:SetPoint("TOPLEFT", 1, -1)
        row.swatch.color:SetPoint("BOTTOMRIGHT", -1, 1)
        row.swatch:SetScript("OnClick", function() PickColor(def.key) end)
        row.label = Skin:Text(f, 12, "text")
        row.label:SetPoint("TOPLEFT", row.swatch, "TOPRIGHT", 10, -1)
        row.label:SetText(def.label)
        row.help = Skin:Text(f, 10, "muted")
        row.help:SetPoint("TOPLEFT", row.label, "BOTTOMLEFT", 0, -3)
        row.help:SetWidth(210)
        row.help:SetJustifyH("LEFT")
        row.help:SetText(def.help)
        row.box = Skin:Input(f, 84)
        row.box:SetPoint("TOPRIGHT", -14, y - 5)
        row.box:SetAutoFocus(false)
        row.box:SetMaxLetters(7)
        local function Typed()
            if not Options:SetCustomColor(def.key, row.box:GetText()) then PreviewColors() end
            row.box:ClearFocus()
        end
        row.box:SetScript("OnEnterPressed", Typed)
        row.box:SetScript("OnEscapePressed", function()
            row.box:ClearFocus()
            PreviewColors()
        end)
        row.box:HookScript("OnEditFocusLost", function() Options:SetCustomColor(def.key, row.box:GetText()) end)
        f.rows[i] = row
    end
    -- What the three make.
    local preview = CreateFrame("Frame", nil, f)
    preview:SetPoint("TOPLEFT", 14, -186)
    preview:SetPoint("TOPRIGHT", -14, -186)
    preview:SetHeight(52)
    preview.edge = preview:CreateTexture(nil, "BACKGROUND")
    FG.Skin:Track(preview.edge)
    preview.edge:SetAllPoints()
    preview.bg = preview:CreateTexture(nil, "BORDER")
    FG.Skin:Track(preview.bg)
    preview.bg:SetPoint("TOPLEFT", 1, -1)
    preview.bg:SetPoint("BOTTOMRIGHT", -1, 1)
    preview.top = preview:CreateTexture(nil, "ARTWORK")
    FG.Skin:Track(preview.top)
    preview.top:SetPoint("TOPLEFT", 1, -1)
    preview.top:SetPoint("TOPRIGHT", -1, -1)
    preview.top:SetHeight(3)
    preview.title = Skin:Text(preview, 13, "text")
    preview.title:SetPoint("TOPLEFT", 10, -10)
    preview.title:SetText(T("Arathi Highlands"))
    preview.sub = Skin:Text(preview, 11, "text2")
    preview.sub:SetPoint("TOPLEFT", preview.title, "BOTTOMLEFT", 0, -4)
    preview.sub:SetText(T("Step 137 / 207"))
    preview.link = Skin:Text(preview, 11, "accent")
    preview.link:SetPoint("BOTTOMRIGHT", -10, 10)
    preview.link:SetText(T("+ 8 steps..."))
    f.preview = preview
    f.note = Skin:Text(f, 10, "muted")
    f.note:SetPoint("BOTTOMLEFT", 14, 44)
    f.note:SetPoint("BOTTOMRIGHT", -14, 44)
    f.note:SetJustifyH("LEFT")
    f.note:SetText(T("With the Custom theme chosen, every window takes these colors as you pick them."))
    f.reset = Skin:Button(f, T("Reset"), 90, function()
        for _, def in ipairs(COLOR_ROWS) do
            FG:Save(def.key, nil)
        end
        PreviewColors()
    end)
    f.reset:SetPoint("BOTTOMLEFT", 14, 14)
    -- The colors show only with the theme "Custom": one click chooses it.
    f.apply = Skin:Button(f, T("Use these colors"), 150, function()
        if FG:Get("uiTheme") ~= "custom" then FG:Save("uiTheme", "custom") end
    end)
    f.apply:SetPoint("BOTTOMRIGHT", -14, 14)
    Skin:Style(f, "window", { f.title })
    f:SetScale(FG:Get("scale") or 1)
    if UISpecialFrames then table.insert(UISpecialFrames, "PathwrightColors") end
    f:Hide()
end

--- Open the window of the player's own colors, or close it (`open`: open it).
function Options:ToggleColors(open)
    if not colorsFrame then CreateColors() end
    if colorsFrame:IsShown() and not open then return colorsFrame:Hide() end
    colorsFrame:Show()
    PreviewColors()
end

function Options:ColorsShown() return colorsFrame ~= nil and colorsFrame:IsShown() and true or false end

Options.AskReload = AskReload

--- Save a setting chosen in the options (its default: nothing saved).
local function Write(option, v)
    if option.kind == "number" then
        v = option.min + math.floor((v - option.min) / option.step + 0.5) * option.step
        v = math.floor(v * 1e6 + 0.5) / 1e6
    end
    if v == option.default then v = nil end
    writing = option.key
    FG:Save(option.key, v)
    writing = nil
    -- The player's own theme: its colors are chosen in their window.
    if option.key == "uiTheme" and v == "custom" then Options:ToggleColors(true) end
    if option.reload then AskReload() end
end

local function Tooltip(option)
    local text = option.help and T(option.help) or nil
    if option.reload then
        text = (text and text .. "\n\n" or "") .. "|cffff8040" .. T("Applied after /reload.") .. "|r"
    end
    return text
end

--- One setting's control on page `category`; `controls`: the page's, by key (those it depends on).
local function Control(category, option, controls)
    local setting = Settings.RegisterProxySetting(
        category,
        PREFIX .. option.key,
        Settings.VarType[VAR_TYPES[option.kind]],
        T(option.label),
        option.default,
        function() return Value(option) end,
        function(v) Write(option, v) end
    )
    settings[option.key] = setting
    local control
    if option.kind == "bool" then
        control = Settings.CreateCheckbox(category, setting, Tooltip(option))
    elseif option.kind == "number" then
        local slider = Settings.CreateSliderOptions(option.min, option.max, option.step)
        slider:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(v) return Shown(option, v) end)
        control = Settings.CreateSlider(category, setting, slider, Tooltip(option))
    else
        local function Entries()
            local container = Settings.CreateControlTextContainer()
            for _, choice in ipairs(Choices(option)) do
                container:Add(choice.value, choice.label)
            end
            return container:GetData()
        end
        control = Settings.CreateDropdown(category, setting, Entries, Tooltip(option))
    end
    -- Greyed while the setting it needs is off (under it when on the same page).
    if option.requires then
        local function Met() return RequirementMet(option) end
        if controls[option.requires] then
            control:SetParentInitializer(controls[option.requires], Met)
        else
            control:AddModifyPredicate(Met)
        end
    end
    controls[option.key] = control
end

--- A group's page: its sections (the options of this edition only), each with a header when titled.
local function GroupPage(parent, group)
    local category = Settings.RegisterVerticalLayoutSubcategory(parent, T(group.title))
    local layout = SettingsPanel:GetLayout(category)
    local controls = {}
    for _, section in ipairs(group.sections) do
        local options = {}
        for _, option in ipairs(section.options) do
            if not option.only or option.only == FG.Edition then options[#options + 1] = option end
        end
        if #options > 0 then
            if section.title then
                layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(T(section.title)))
            end
            for _, option in ipairs(options) do
                Control(category, option, controls)
                -- The buttons that belong with it (Options:AddButton).
                for _, button in ipairs(Options.buttons[option.key] or {}) do
                    layout:AddInitializer(Options.ButtonInitializer(button))
                end
            end
        end
    end
end

-- The groups' pages; on the first one the font after the setting it belongs with, and the
-- language at the end.
Options:AddPage(function(parent)
    for i, group in ipairs(FG.SettingsSchema or {}) do
        if i == 1 then
            local sections = {}
            for _, section in ipairs(group.sections) do
                local options = {}
                for _, option in ipairs(section.options) do
                    options[#options + 1] = option
                    if option.key == FONT.after then options[#options + 1] = FONT end
                end
                sections[#sections + 1] = { title = section.title, options = options }
            end
            sections[#sections + 1] = { title = "Language", options = { LANGUAGE } }
            group = { title = group.title, sections = sections }
        end
        GroupPage(parent, group)
    end
end)

-- A setting changed elsewhere (the guide's buttons, a key binding) shows in the options.
FG:OnSetting("*", function(key)
    if key == writing or not settings[key] or not (Settings and Settings.NotifyUpdate) then return end
    Settings.NotifyUpdate(PREFIX .. key)
end)
