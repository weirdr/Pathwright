-- The addon's settings, in a window of its own, in the theme's colors (`/pw`, the guide's cog with
-- Shift, a key binding). Tabs across the top, each a page of cards in two columns; a row per
-- setting: a check box, a switch for two or three choices, a list for more, a slider for a number.
-- The row under the mouse is explained at the bottom, its whole help text. A change is saved and
-- applied at once (Options.Write); one applied only after a /reload is said in the window, with a
-- button to reload. Search dims the rows that do not match and counts the others on each tab.
--
-- The guide's cog opens the quick menu: the few settings changed while playing, and the way to
-- the whole window and to the guides.
--
-- Everything is drawn with Skin's controls and colors: a change of theme repaints it at once.

local FG = Pathwright
local T = FG.T
local Skin = FG.Skin
local Options = FG.Options
local Window = {}
FG.SettingsWindow = Window

local WIDTH, HEIGHT = 900, 620
local PAD, GAP = 16, 12
local COL_W = (WIDTH - 2 * PAD - GAP) / 2
local ROW_H = 26
local TOP, HELP_H = 74, 86
local MENU_ROWS, MENU_W = 10, 180
local QUICK_W = 264

local frame, quick, menu
local pages, current = {}, 1
local query = ""

-- Rows that are not settings of the schema --------------------------------------------------

local DEBUG = {
    key = "debug",
    kind = "bool",
    default = false,
    label = "Debug messages",
    help = "The addon's own messages in the chat, to find what goes wrong.",
    get = function() return type(PathwrightDB) == "table" and PathwrightDB.debug == true end,
    set = function(on)
        if type(PathwrightDB) == "table" then PathwrightDB.debug = on or nil end
    end,
}
local EXPORT = {
    text = "Export my character",
    help = "Your character as a text to paste in the Pathwright web app.",
    run = function() FG.Profile:Export() end,
}
local SAVE = {
    text = "Save the profile now",
    help = "Saves your character for the Pathwright app now: the interface reloads.",
    run = function() FG.Profile:Save() end,
}
local EVENTS = {
    label = "Recorded events",
    text = "Show in the chat",
    help = "How many quest events this character recorded, and how many the app does not have yet.",
    run = function() FG.Collector:PrintStatus() end,
}
local CLEAR = {
    label = "Clear the recorded events",
    text = "Clear",
    help = "Deletes the quest events this character recorded for the app.",
    run = function() StaticPopup_Show("PATHWRIGHT_CLEAR_EVENTS") end,
}

--- The keys of a section of the schema, in its order (`section` nil: the group's untitled one).
local function Section(group, section)
    local keys = {}
    for _, g in ipairs(FG.SettingsSchema or {}) do
        if g.title == group then
            for _, s in ipairs(g.sections) do
                if s.title == section then
                    for _, option in ipairs(s.options) do
                        keys[#keys + 1] = option.key
                    end
                end
            end
        end
    end
    return keys
end

--- The pages: a title and two columns of cards, each a title and its rows (a setting's key, a
--- table above, "@themes" and "@colors" for the theme's own controls).
local function Layout()
    return {
        {
            title = "Guide",
            {
                {
                    title = "Display",
                    rows = { "guideShown", "guideMode", "questStats", "guideToolsSide", "guideToolsTop" },
                },
            },
            { { title = "Advice", rows = Section("Advice") } },
        },
        {
            title = "Appearance",
            { { title = "Addon colors", rows = { "@themes", "@colors" } } },
            {
                {
                    title = "Windows",
                    rows = { Options.FONT, "scale", "lockFrames", "poulpixFade", Options.LANGUAGE },
                },
            },
        },
        {
            title = "Quest tracker",
            {
                {
                    title = "Quest tracker",
                    rows = { "trackerShown", "replaceTracker", "trackerQuests", "trackerAll", "professionsShown" },
                },
            },
            { { title = "Nameplates", rows = { "questNameplates", "questNameplatesTapped" } } },
        },
        {
            title = "Navigation",
            {
                { title = "Compass", rows = Section("Navigation") },
                { title = "World map", rows = Section("Display", "World map") },
            },
            { { title = "Places on the compass", rows = Section("Navigation", "Places on the compass") } },
        },
        {
            title = "Toolstrip",
            {
                {
                    title = "Toolstrip",
                    rows = {
                        "toolstrip",
                        "toolstripUnlocked",
                        "toolstripLayout",
                        "toolstripSide",
                        "questItemButton",
                        "toolstripTrash",
                        "toolstripKeys",
                        "toolstripProgress",
                    },
                },
            },
            {
                { title = "Sizes", rows = { "toolstripIcon", "toolstripNameLength", "toolstripFont" } },
                { title = "Targeting", rows = { "targetMark", "targetPing", "targetSkipTapped" } },
                { title = "Food and water", rows = { "consumables", "consumablesFood", "consumablesDrink", "consumablesBoth" } },
            },
        },
        {
            title = "Automation",
            {
                { title = "Quests", rows = Section("Automation", "Quests") },
                { title = "Merchants", rows = Section("Automation", "Merchants") },
            },
            {
                {
                    title = "Trainers, talents, flights and loot",
                    rows = Section("Automation", "Trainers, talents, flights and loot"),
                },
            },
        },
        {
            title = "Party and Sync",
            { { title = "Party and Sync", rows = Section("Display", "Party and Sync") } },
            { { title = "Scores", rows = { "statsShare" } } },
        },
        {
            title = "Advanced",
            { { title = "Character", rows = { EXPORT, SAVE } } },
            { { title = "Recorded events", rows = { EVENTS, DEBUG, CLEAR } } },
        },
    }
end

-- What the cog's quick menu shows.
local QUICK = {
    "guideMode",
    "compassShown",
    "arrowShown",
    "trackerShown",
    "toolstrip",
    "lockFrames",
    "autoAccept",
    "autoTurnIn",
}

-- Helpers -----------------------------------------------------------------------------------

local function Color(name)
    local c = Skin.colors[name]
    return c[1], c[2], c[3]
end

--- Whether a setting can be changed: the one it needs is on, and so on up.
local function Met(option)
    local seen = 0
    while option and option.requires and seen < 8 do
        if not Options.RequirementMet(option) then return false end
        option = FG.settingOptions[option.requires]
        seen = seen + 1
    end
    return true
end

--- `f` under the mouse explains `row` (in the window's help bar, or the quick menu's tooltip).
local function Hover(f, row)
    f:HookScript("OnEnter", function() row.host:Help(row) end)
    f:HookScript("OnLeave", function() row.host:Unhelp(row) end)
end

--- A row's title and its help, the note about /reload last.
local function HelpOf(row)
    local source = row.option or row.spec
    local title = source.label and T(source.label) or source.text and T(source.text) or ""
    local help = source.help and T(source.help) or ""
    if source.reload then
        help = (help ~= "" and help .. " " or "") .. Skin.Hex("orange") .. T("Applied after /reload.") .. "|r"
    end
    return title, help
end

-- The list of a setting with many choices ---------------------------------------------------

local function FillMenu()
    local row = menu.row
    local choices = Options.Choices(row.option)
    menu.offset = math.max(0, math.min(menu.offset, #choices - MENU_ROWS))
    local value = row.get()
    local shown = math.min(MENU_ROWS, #choices)
    for i, b in ipairs(menu.items) do
        local choice = choices[menu.offset + i]
        b.choice = choice
        b:SetShown(choice ~= nil)
        if choice then
            b:SetText(choice.label)
            if choice.value == value then b:LockHighlight() else b:UnlockHighlight() end
        end
    end
    menu:SetSize(MENU_W + 2, shown * 21 + 1)
end

local function CreateMenu()
    menu = CreateFrame("Frame", "PathwrightSettingsMenu", FG.UIRoot, "BackdropTemplate")
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:SetClampedToScreen(true)
    menu.items, menu.offset = {}, 0
    for i = 1, MENU_ROWS do
        local b
        b = Skin:Button(menu, "", MENU_W, function()
            local row, choice = menu.row, b.choice
            menu:Hide()
            if row and choice then row.set(choice.value) end
        end)
        b:SetSize(MENU_W, 20)
        b:SetPoint("TOPLEFT", 1, -1 - (i - 1) * 21)
        menu.items[i] = b
    end
    menu:EnableMouseWheel(true)
    menu:SetScript("OnMouseWheel", function(_, delta)
        menu.offset = menu.offset - delta
        FillMenu()
    end)
    Skin:Style(menu, "panel")
    menu:Hide()
end

--- Open the list of `row`'s choices under its button, or close it.
local function ToggleMenu(button, row)
    if not menu then CreateMenu() end
    if menu:IsShown() and menu.row == row then return menu:Hide() end
    menu.row, menu.offset = row, 0
    menu:SetScale(FG:Get("scale") or 1)
    menu:ClearAllPoints()
    menu:SetPoint("TOPRIGHT", button, "BOTTOMRIGHT", 1, -2)
    FillMenu()
    menu:Show()
end

-- Rows --------------------------------------------------------------------------------------

--- The theme's swatches: each theme's ground, its accent on top, its name in its own ink.
local function ThemesRow(row, width)
    local option = FG.settingOptions.uiTheme
    row.option, row.height = option, 2 * 40
    row.swatches = {}
    local w = (width - 3 * 6) / 4
    for i, choice in ipairs(option.options) do
        local b = CreateFrame("Button", nil, row)
        b:SetSize(w, 34)
        b:SetPoint("TOPLEFT", ((i - 1) % 4) * (w + 6), -math.floor((i - 1) / 4) * 40)
        b.edge = b:CreateTexture(nil, "BACKGROUND")
        b.edge:SetAllPoints()
        b.bg = b:CreateTexture(nil, "BORDER")
        b.top = b:CreateTexture(nil, "ARTWORK")
        b.top:SetHeight(3)
        b.name = b:CreateFontString(nil, "OVERLAY")
        b.name:SetFontObject(Skin.FontObject(10))
        b.name:SetPoint("CENTER", 0, -1)
        b.name:SetText(T(choice.label))
        b.value = choice.value
        b:SetScript("OnClick", function() row.set(choice.value) end)
        Hover(b, row)
        row.swatches[i] = b
    end
    function row.Update(value)
        for _, b in ipairs(row.swatches) do
            local p = Skin.Palette(b.value)
            local chosen = b.value == value
            local inset = chosen and 2 or 1
            local edge = chosen and Skin.colors.text or p.edge
            b.edge:SetColorTexture(edge[1], edge[2], edge[3], 1)
            b.bg:ClearAllPoints()
            b.bg:SetPoint("TOPLEFT", inset, -inset)
            b.bg:SetPoint("BOTTOMRIGHT", -inset, inset)
            b.bg:SetColorTexture(p.bg[1], p.bg[2], p.bg[3], 1)
            b.top:ClearAllPoints()
            b.top:SetPoint("TOPLEFT", inset, -inset)
            b.top:SetPoint("TOPRIGHT", -inset, -inset)
            b.top:SetColorTexture(p.blue[1], p.blue[2], p.blue[3], 1)
            b.name:SetTextColor(p.text[1], p.text[2], p.text[3])
        end
    end
end

--- The three colors of the player's own theme: a swatch (the game's color picker) and "#rrggbb"
--- to type. Used with the theme "Custom" only: dimmed with another.
local function ColorsRow(row, width)
    row.height = #Options.COLOR_ROWS * ROW_H
    row.spec = { label = "Custom", help = FG.settingOptions.uiTheme.help }
    row.colors = {}
    for i, def in ipairs(Options.COLOR_ROWS) do
        local line = { key = def.key }
        local y = -(i - 1) * ROW_H - 3
        line.swatch = CreateFrame("Button", nil, row)
        line.swatch:SetSize(20, 20)
        line.swatch:SetPoint("TOPLEFT", 0, y)
        line.swatch.edge = Skin:Fill(line.swatch, "BACKGROUND", "muted", 1)
        line.swatch.edge:SetAllPoints()
        line.swatch.color = line.swatch:CreateTexture(nil, "ARTWORK")
        line.swatch.color:SetPoint("TOPLEFT", 1, -1)
        line.swatch.color:SetPoint("BOTTOMRIGHT", -1, 1)
        line.swatch:SetScript("OnClick", function() Options.PickColor(def.key) end)
        line.label = Skin:Text(row, 11, "text")
        line.label:SetPoint("LEFT", line.swatch, "RIGHT", 8, 0)
        line.def = def
        line.label:SetWidth(width - 28 - 92)
        line.box = Skin:Input(row, 84)
        line.box:SetPoint("TOPRIGHT", 0, y)
        line.box:SetAutoFocus(false)
        line.box:SetMaxLetters(7)
        line.box:SetScript("OnEnterPressed", function(self)
            Options:SetCustomColor(def.key, self:GetText())
            self:ClearFocus()
            row.host:Changed()
        end)
        line.box:SetScript("OnEscapePressed", function(self)
            self:ClearFocus()
            row.host:Changed()
        end)
        Hover(line.swatch, row)
        row.colors[i] = line
    end
    function row.Update()
        local custom = FG:Get("uiTheme") == "custom"
        row:SetAlpha(custom and 1 or 0.4)
        for _, line in ipairs(row.colors) do
            local hex = Skin.ParseHex(FG:Get(line.key)) or FG.defaults[line.key]
            line.swatch.color:SetColorTexture(
                tonumber(hex:sub(1, 2), 16) / 255,
                tonumber(hex:sub(3, 4), 16) / 255,
                tonumber(hex:sub(5, 6), 16) / 255,
                1
            )
            line.label:SetText(line.def.label .. "  " .. Skin.Hex("muted") .. line.def.help .. "|r")
            line.swatch:SetEnabled(custom)
            line.box:SetEnabled(custom)
            if line.box:HasFocus() ~= true then line.box:SetText("#" .. hex:upper()) end
        end
    end
end

--- A button's row: its label when it has one, the button on the right (alone: on the left).
local function ButtonRow(row, spec)
    row.spec = spec
    row.button = Skin:Button(row, T(spec.text), 0, function() spec.run() end)
    Hover(row.button, row)
    if spec.label then
        row.label:SetText(T(spec.label))
        row.button:SetPoint("RIGHT", 0, 0)
    else
        row.label:SetText("")
        row.button:SetPoint("LEFT", row.indent, 0)
    end
    function row.Update() end
end

--- A setting's control at the right of its row; returns its width.
local function Control(row, option)
    if option.kind == "bool" then
        local check = Skin:Check(row)
        check:SetPoint("RIGHT", 0, 0)
        check:SetScript("OnClick", function(self) row.set(self:GetChecked() and true or false) end)
        row:SetScript("OnClick", function()
            if row.enabled then row.set(not row.get()) end
        end)
        Hover(check, row)
        row.control = check
        function row.Update(value, enabled)
            check:SetChecked(value == true)
            check:SetEnabled(enabled)
        end
        return 16
    end
    if option.kind == "number" then
        local shown = Skin:Text(row, 11, "text2")
        shown:SetPoint("RIGHT", 0, 0)
        shown:SetWidth(38)
        shown:SetJustifyH("RIGHT")
        local slider = CreateFrame("Slider", nil, row)
        slider:SetSize(120, 16)
        slider:SetPoint("RIGHT", shown, "LEFT", -6, 0)
        slider:SetOrientation("HORIZONTAL")
        local track = Skin:Fill(slider, "BACKGROUND", "edge", 1)
        track:SetPoint("LEFT")
        track:SetPoint("RIGHT")
        track:SetHeight(4)
        slider:SetThumbTexture(Skin.WHITE)
        local thumb = slider:GetThumbTexture()
        if thumb and thumb.SetSize then
            thumb:SetSize(8, 16)
            Skin:Track(thumb)
            thumb:SetVertexColor(Color("accent"))
        end
        slider:SetMinMaxValues(option.min, option.max)
        slider:SetValueStep(option.step)
        if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
        -- Shown while dragged, saved when the mouse lets go: the window's own size is one of them.
        slider:SetScript("OnValueChanged", function(_, v)
            if type(v) == "number" then shown:SetText(Options.Shown(option, v)) end
        end)
        slider:SetScript("OnMouseUp", function(self)
            local v = tonumber(self:GetValue())
            if v and row.enabled then row.set(v) end
        end)
        slider:EnableMouseWheel(true)
        slider:SetScript("OnMouseWheel", function(_, delta)
            if not row.enabled then return end
            local v = row.get() + (delta > 0 and option.step or -option.step)
            row.set(math.max(option.min, math.min(option.max, v)))
        end)
        Hover(slider, row)
        row.control = slider
        function row.Update(value, enabled)
            slider:SetValue(value)
            shown:SetText(Options.Shown(option, value))
            if enabled then slider:Enable() else slider:Disable() end
        end
        return 120 + 6 + 38
    end
    local static = option ~= Options.FONT and option ~= Options.LANGUAGE
    if static and #option.options <= 3 then
        -- Two or three choices: a switch, the one chosen lit.
        local seg = CreateFrame("Frame", nil, row)
        local x = 0
        row.choices = {}
        for i, choice in ipairs(Options.Choices(option)) do
            local b = Skin:Button(seg, choice.label, 0, function() row.set(choice.value) end)
            local w = math.max(44, (tonumber(b.label:GetStringWidth()) or 30) + 18)
            b:SetSize(w, 20)
            b:SetPoint("LEFT", x, 0)
            b.value = choice.value
            Hover(b, row)
            x = x + w - 1
            row.choices[i] = b
        end
        seg:SetSize(x + 1, 20)
        seg:SetPoint("RIGHT", 0, 0)
        row.control = seg
        function row.Update(value, enabled)
            for _, b in ipairs(row.choices) do
                if b.value == value then b:LockHighlight() else b:UnlockHighlight() end
                b:SetEnabled(enabled)
            end
        end
        return x + 1
    end
    local list
    list = Skin:Button(row, "", MENU_W, function() ToggleMenu(list, row) end)
    list:SetSize(MENU_W, 20)
    list:SetPoint("RIGHT", 0, 0)
    Hover(list, row)
    row.control = list
    function row.Update(value, enabled)
        local label = tostring(value)
        for _, choice in ipairs(Options.Choices(option)) do
            if choice.value == value then label = choice.label end
        end
        list:SetText(label)
        list:SetEnabled(enabled)
    end
    return MENU_W
end

--- A row of `parent`, `width` wide: `spec` a setting's key, a setting, a button, or one of the
--- theme's own controls. Nil for a setting of another edition of the game.
local function Row(parent, spec, width, indent, host)
    local option = type(spec) == "string" and FG.settingOptions[spec] or type(spec) == "table" and spec.kind and spec
    if option and option.only and option.only ~= FG.Edition then return nil end
    local row = CreateFrame("Button", nil, parent)
    row.host, row.indent, row.height, row.enabled = host, indent or 0, ROW_H, true
    -- Set from the start: read as plain fields below.
    row.option, row.spec, row.swatches, row.colors, row.button = false, false, false, false, false
    row.label = Skin:Text(row, 11, "text")
    row.label:SetPoint("LEFT", row.indent, 0)
    row.label:SetWordWrap(true)
    row.get = function() return nil end
    row.set = function() end
    if spec == "@themes" then
        ThemesRow(row, width)
    elseif spec == "@colors" then
        ColorsRow(row, width)
    elseif option then
        row.option = option
        local used = Control(row, option)
        row.label:SetWidth(width - row.indent - used - 10)
    elseif type(spec) == "table" and spec.run then
        ButtonRow(row, spec)
        row.label:SetWidth(width - row.indent - 130)
    else
        row:Hide()
        return nil
    end
    if row.option then
        local o = row.option
        row.get = o.get or function() return Options.Value(o) end
        row.set = function(v)
            if o.set then o.set(v) else Options.Write(o, v) end
            host:Changed()
        end
    end
    row:SetSize(width, row.height)
    Hover(row, row)
    --- Bring the row to its setting: its value, whether it can be changed, the search.
    function row:Refresh()
        local o = self.option
        local enabled = not o or Met(o)
        self.enabled = enabled
        if o and o.kind and self.label and not self.swatches then
            self.label:SetText(T(o.label) .. (o.reload and ("  " .. Skin.Hex("orange") .. "/reload|r") or ""))
        end
        self.Update(self.get(), enabled)
        local alpha = enabled and 1 or 0.45
        if host.Matches and not host:Matches(self) then alpha = 0.2 end
        if not self.colors then self:SetAlpha(alpha) end
    end
    return row
end

--- A card of `page` at x, y: its title and its rows; returns its height.
local function Card(page, spec, x, y, host)
    local card = CreateFrame("Frame", nil, page.frame)
    card:SetPoint("TOPLEFT", x, -y)
    card.bg = Skin:Fill(card, "BACKGROUND", "line", 0.45)
    card.bg:SetAllPoints()
    card.title = Skin:Text(card, 10, "accent")
    card.title:SetPoint("TOPLEFT", 12, -9)
    card.title:SetText(T(spec.title):upper())
    local height = 28
    local inCard = {}
    local function Add(rowSpec, indent)
        local row = Row(card, rowSpec, COL_W - 24, indent, host)
        if not row then return nil end
        row:SetPoint("TOPLEFT", 12, -height)
        height = height + row.height
        page.rows[#page.rows + 1] = row
        return row
    end
    for _, rowSpec in ipairs(spec.rows) do
        local option = type(rowSpec) == "string" and FG.settingOptions[rowSpec] or nil
        local above = option and option.requires and inCard[option.requires]
        local row = Add(rowSpec, above and above.indent + 14 or 0)
        if row and option then
            inCard[option.key] = row
            -- The buttons that belong with it (Options:AddButton).
            for _, button in ipairs(Options.buttons[option.key] or {}) do
                Add(button, row.indent + 14)
            end
        end
    end
    card:SetSize(COL_W, height + 8)
    return height + 8
end

-- The window --------------------------------------------------------------------------------

--- Whether `row` matches what is searched (anything does while nothing is).
function Window:Matches(row)
    if query == "" then return true end
    local title, help = HelpOf(row)
    return (title .. " " .. help):lower():find(query, 1, true) ~= nil
end

function Window:Help(row)
    if not frame then return end
    local title, help = HelpOf(row)
    frame.helpTitle:SetText(title)
    frame.helpText:SetText(help)
end

function Window:Unhelp() end

--- What the help bar says: for the tests.
function Window:HelpTexts() return frame, frame.helpTitle:GetText(), frame.helpText:GetText() end

function Window:Changed() self:Refresh() end

--- Show page `index`, its tab lit.
function Window:Select(index)
    if not frame then return end
    current = math.max(1, math.min(#pages, index))
    if menu then menu:Hide() end
    self:Refresh()
end

--- Bring the window to the settings of the moment and to what is searched.
function Window:Refresh()
    if not frame then return end
    for i, page in ipairs(pages) do
        page.frame:SetShown(i == current)
        local matches = 0
        for _, row in ipairs(page.rows) do
            if query ~= "" and self:Matches(row) then matches = matches + 1 end
        end
        page.matches = matches
        page.tab:SetText(T(page.title) .. (query ~= "" and " (" .. matches .. ")" or ""))
        if i == current then page.tab:LockHighlight() else page.tab:UnlockHighlight() end
        page.tab:SetAlpha((query == "" or matches > 0) and 1 or 0.45)
    end
    for _, row in ipairs(pages[current].rows) do
        row:Refresh()
    end
    frame:SetScale(FG:Get("scale") or 1)
    frame.reloadNote:SetShown(self.reload == true)
    frame.reloadButton:SetShown(self.reload == true)
end

--- What is typed in the search box: the first page with a match is shown.
function Window:Search(text)
    query = (text or ""):lower():match("^%s*(.-)%s*$")
    self:Refresh()
    if query ~= "" and pages[current].matches == 0 then
        for i, page in ipairs(pages) do
            if page.matches > 0 then return self:Select(i) end
        end
    end
end

--- A setting applied only after a /reload was changed: said in the window, with the button.
function Window:NeedReload()
    self.reload = true
    self:Refresh()
end

--- The settings of the page shown, back to their defaults.
function Window:Defaults()
    for _, row in ipairs(pages[current].rows) do
        local o = row.option
        if o and o.kind and row.get() ~= o.default then
            if o.set then o.set(o.default) else Options.Write(o, o.default) end
        end
    end
    self:Refresh()
end

local function Create()
    frame = CreateFrame("Frame", "PathwrightSettings", FG.UIRoot, "BackdropTemplate")
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    FG:Draggable(frame)
    frame.title = Skin:Text(frame, 15, "text")
    frame.title:SetPoint("TOPLEFT", 14, -12)
    frame.title:SetText(T("Pathwright settings"))
    frame.reloadNote = Skin:Text(frame, 11, "orange")
    frame.reloadNote:SetPoint("LEFT", frame.title, "RIGHT", 14, 0)
    frame.reloadNote:SetText(T("Some changes are applied after /reload."))
    frame.close = Skin:CloseButton(frame)
    frame.guides = Skin:Button(frame, T("Guides"), 80, function()
        if FG.GuideBrowser then FG.GuideBrowser:Toggle() end
    end)
    frame.guides:SetPoint("TOPRIGHT", -34, -8)
    -- Paste a guide made in the Pathwright web app (Import.lua).
    frame.import = Skin:Button(frame, T("Import a guide…"), 120, function()
        if FG.Import then FG.Import:Open() end
    end)
    frame.import:SetPoint("RIGHT", frame.guides, "LEFT", -6, 0)
    frame.search = Skin:Input(frame, 140)
    frame.search:SetPoint("RIGHT", frame.import, "LEFT", -10, 0)
    frame.search:SetAutoFocus(false)
    frame.search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    frame.search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    frame.search:SetScript("OnTextChanged", function(self, userInput)
        if userInput then Window:Search(self:GetText()) end
    end)
    frame.searchLabel = Skin:Text(frame, 10, "text2")
    frame.searchLabel:SetPoint("RIGHT", frame.search, "LEFT", -8, 0)
    frame.searchLabel:SetText(T("Search"))

    -- The tabs, then each page's cards in two columns.
    local x = PAD
    for i, spec in ipairs(Layout()) do
        local page = { title = spec.title, rows = {}, matches = 0 }
        page.tab = Skin:Button(frame, T(spec.title), 0, function() Window:Select(i) end)
        page.tab:SetPoint("TOPLEFT", x, -40)
        x = x + (tonumber(page.tab:GetWidth()) or 90) + 4
        page.frame = CreateFrame("Frame", nil, frame)
        page.frame:SetPoint("TOPLEFT", 0, -TOP)
        page.frame:SetPoint("BOTTOMRIGHT", 0, HELP_H)
        for column = 1, 2 do
            local y = 0
            for _, card in ipairs(spec[column] or {}) do
                y = y + Card(page, card, PAD + (column - 1) * (COL_W + GAP), y, Window) + GAP
            end
        end
        pages[i] = page
    end

    -- The help of the row under the mouse, the page's defaults, the reload.
    frame.helpRule = Skin:Fill(frame, "ARTWORK", "edge", 1)
    frame.helpRule:SetHeight(1)
    frame.helpRule:SetPoint("BOTTOMLEFT", 1, HELP_H)
    frame.helpRule:SetPoint("BOTTOMRIGHT", -1, HELP_H)
    frame.helpTitle = Skin:Text(frame, 12, "text")
    frame.helpTitle:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", PAD, HELP_H - 10)
    frame.helpText = Skin:Text(frame, 11, "text2")
    frame.helpText:SetPoint("TOPLEFT", frame.helpTitle, "BOTTOMLEFT", 0, -4)
    frame.helpText:SetWidth(WIDTH - 2 * PAD - 390)
    frame.helpText:SetWordWrap(true)
    frame.helpText:SetText(T("Point at a setting to read what it does. Changes are saved and applied at once."))
    frame.defaults = Skin:Button(frame, T("Defaults for this page"), 180, function() Window:Defaults() end)
    frame.defaults:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", -PAD, HELP_H - 10)
    frame.reloadButton = Skin:Button(frame, T("Reload the interface"), 180, function() ReloadUI() end)
    frame.reloadButton:SetPoint("TOPRIGHT", frame.defaults, "BOTTOMRIGHT", 0, -8)
    -- Delete the guides imported from the web app (asks first; Import.lua).
    frame.clearImported = Skin:Button(frame, T("Delete the imported guides"), 180, function()
        if FG.Import then FG.Import:AskClear() end
    end)
    frame.clearImported:SetPoint("RIGHT", frame.reloadButton, "LEFT", -8, 0)

    Skin:Style(frame, "window", { frame.title, frame.reloadNote, frame.helpTitle, frame.helpText })
    frame:SetScript("OnHide", function()
        if menu then menu:Hide() end
    end)
    if UISpecialFrames then table.insert(UISpecialFrames, "PathwrightSettings") end
    frame:Hide()
end

--- Open the window (on the page it was on).
function Window:Open()
    if not frame then Create() end
    if quick then quick:Hide() end
    frame:SetScale(FG:Get("scale") or 1)
    frame:Show()
    self:Refresh()
end

function Window:Toggle()
    if frame and frame:IsShown() then return frame:Hide() end
    self:Open()
end

function Window:IsShown() return frame ~= nil and frame:IsShown() == true end

--- The window's rows by setting (those of every page), and its pages: for the tests.
function Window:Rows()
    if not frame then Create() end
    local rows = {}
    for _, page in ipairs(pages) do
        for _, row in ipairs(page.rows) do
            local key = row.option and row.option.key
            if key and not rows[key] then rows[key] = row end
        end
    end
    return rows, pages
end

-- The cog's quick menu ----------------------------------------------------------------------

local Quick = {}

function Quick:Help(row)
    local title, help = HelpOf(row)
    GameTooltip:SetOwner(quick, "ANCHOR_LEFT")
    GameTooltip:SetText(title, 1, 1, 1, 1, true)
    if help ~= "" then GameTooltip:AddLine(help, 0.8, 0.8, 0.8, true) end
    GameTooltip:Show()
end

function Quick:Unhelp() GameTooltip:Hide() end

function Quick:Changed() Window:RefreshQuick() end

local function CreateQuick()
    quick = CreateFrame("Frame", "PathwrightQuickSettings", FG.UIRoot, "BackdropTemplate")
    quick:SetFrameStrata("DIALOG")
    quick:SetToplevel(true)
    quick:SetClampedToScreen(true)
    quick:EnableMouse(true)
    quick.title = Skin:Text(quick, 10, "accent")
    quick.title:SetPoint("TOPLEFT", 12, -10)
    quick.title:SetText(T("Quick settings"):upper())
    quick.close = Skin:CloseButton(quick)
    quick.close:SetPoint("TOPRIGHT", -6, -6)
    quick.rows = {}
    local y = 30
    for _, key in ipairs(QUICK) do
        local row = Row(quick, key, QUICK_W - 24, 0, Quick)
        if row then
            row:SetPoint("TOPLEFT", 12, -y)
            y = y + row.height
            quick.rows[#quick.rows + 1] = row
        end
    end
    quick.all = Skin:Button(quick, T("All settings"), 130, function() Window:Open() end)
    quick.all:SetPoint("TOPLEFT", 12, -y - 8)
    quick.guides = Skin:Button(quick, T("Guides"), 96, function()
        quick:Hide()
        if FG.GuideBrowser then FG.GuideBrowser:Toggle() end
    end)
    quick.guides:SetPoint("TOPRIGHT", -12, -y - 8)
    quick:SetSize(QUICK_W, y + 8 + 22 + 12)
    Skin:Style(quick, "panel", { quick.title })
    if UISpecialFrames then table.insert(UISpecialFrames, "PathwrightQuickSettings") end
    quick:Hide()
end

function Window:RefreshQuick()
    if not quick then return end
    for _, row in ipairs(quick.rows) do
        row:Refresh()
    end
end

--- Open the quick menu under `anchor` (the guide's cog), or close it.
function Window:Quick(anchor)
    if not quick then CreateQuick() end
    if quick:IsShown() then return quick:Hide() end
    quick:SetScale(FG:Get("scale") or 1)
    quick:ClearAllPoints()
    if anchor then
        quick:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -6)
    else
        quick:SetPoint("CENTER")
    end
    quick:Show()
    self:RefreshQuick()
end

function Window:QuickShown() return quick ~= nil and quick:IsShown() == true end

--- The quick menu's rows by setting: for the tests.
function Window:QuickRows()
    if not quick then CreateQuick() end
    local rows = {}
    for _, row in ipairs(quick.rows) do
        rows[row.option.key] = row
    end
    return rows, quick
end

--- The guide's cog: the quick menu, the whole window with Shift.
function Window:Cog(button)
    if IsShiftKeyDown and IsShiftKeyDown() then return self:Toggle() end
    self:Quick(button)
end

-- `/pw`, the key binding and the button of the game's options open the window.
function FG:OpenSettings() Window:Open() end

-- A setting changed elsewhere (the guide's buttons, a key binding, the color picker) shows here.
FG:OnSetting("*", function()
    if Window:IsShown() then Window:Refresh() end
    if Window:QuickShown() then Window:RefreshQuick() end
end)
