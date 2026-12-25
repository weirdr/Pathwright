-- Smoke test of the addon outside the game: minimal WoW API stubs, load files in TOC
-- order, fire login and quest events, check the guide advances.
-- Run from the repository root: luajit addon/tests/smoke.lua
-- `luajit addon/tests/smoke.lua profile`: Pathwright_Profile alone (the guide is another addon's).
local profileOnly = arg and arg[1] == "profile"

local onQuest, completed = {}, {}
local playerLevel = 1
local waypoint
local frames = {}

-- Generic UI object: any unknown method is a no-op returning another stub.
local function stub()
    local o = { events = {} }
    function o:RegisterEvent(e) self.events[e] = true end
    function o:SetScript(name, fn) self[name] = fn end
    function o:SetText(t) self.text = t end
    function o:GetText() return self.text end
    -- The game refuses a missing font.
    function o:SetFontObject(font) assert(font ~= nil, "SetFontObject without a font") end
    -- Strict as the newer clients' API: a boolean, not nil.
    function o:SetShown(shown)
        assert(type(shown) == "boolean", "SetShown(" .. tostring(shown) .. ")")
        self._shown = shown
    end
    function o:GetPoint() return "TOP", nil, "TOP", 0, 0 end
    function o:GetID() return 1 end
    function o:SetFrameLevel(level) self._level = level end
    function o:GetFrameLevel() return rawget(self, "_level") or 1 end
    function o:GetStringWidth() return #(rawget(self, "text") or "") * 5 end
    setmetatable(o, {
        __index = function()
            return function() return stub() end
        end,
    })
    return o
end

-- Frames know their name, parent and whether they are shown (a hidden parent hides its children);
-- in fields of their own, the addon sets its own fields on its frames (`strip.name`...).
CreateFrame = function(kind, name, parent, template)
    local f = stub()
    f._name, f._parent, f._shown, f._button = name, parent, true, kind == "Button"
    if kind == "CheckButton" then
        function f:SetChecked(value) self._checked = value end
        function f:GetChecked() return self._checked == true end
    end
    function f:SetBackdrop()
        assert(template and template:find("BackdropTemplate", 1, true), (name or kind) .. " needs BackdropTemplate")
    end
    function f:SetShown(value)
        assert(type(value) == "boolean", "SetShown(" .. tostring(value) .. ")")
        self._shown = value
    end
    function f:Show() self._shown = true end
    function f:Hide() self._shown = false end
    function f:SetAlpha(a) self._alpha = a end
    function f:GetAlpha() return self._alpha or 1 end
    function f:IsShown() return self._shown end
    function f:SetEnabled(enabled) self._enabled = enabled end
    function f:IsEnabled() return self._enabled ~= false end
    function f:GetName() return self._name end
    function f:SetAttribute(key, value)
        self._attributes = rawget(self, "_attributes") or {}
        self._attributes[key] = value
    end
    function f:GetAttribute(key) return (rawget(self, "_attributes") or {})[key] end
    function f:SetParent(p) self._parent = p end
    function f:GetParent() return self._parent end
    function f:HasScript(name) return name ~= "OnClick" or self._button == true end
    function f:GetScript(name) return rawget(self, name) end
    function f:IsVisible()
        local p = self._parent
        return self._shown and (not p or not p.IsVisible or p:IsVisible())
    end
    table.insert(frames, f)
    return f
end
CreateVector2D = function(x, y)
    return {
        GetXY = function() return x, y end,
    }
end
-- A UI suite is loaded: the addon keeps its own look (it takes none from a suite any more).
EllesmereUI = { RegisterSkin = function() error("the addon registers no skin with a UI suite") end }
-- The game's options (Blizzard_Settings), recorded: categories and their controls (initializers),
-- the proxy settings by variable, the category opened. Checks what the game checks (value types).
local options = { categories = {}, settings = {}, notified = {}, opened = nil }
MinimalSliderWithSteppersMixin = { Label = { Left = 1, Right = 2 } }
do
    local function Initializer(data)
        local init = { data = data, predicates = {} }
        function init:SetParentInitializer(parent, predicate)
            assert(parent and parent ~= self, "a parent initializer")
            self.parent = parent
            if predicate then table.insert(self.predicates, predicate) end
        end
        function init:AddModifyPredicate(predicate) table.insert(self.predicates, predicate) end
        function init:AddSearchTags() end
        function init:GetSetting() return self.data.setting end
        --- Whether the game lets it be changed now (its predicates).
        function init:Enabled()
            for _, predicate in ipairs(self.predicates) do
                if not predicate() then return false end
            end
            return true
        end
        return init
    end
    local function Category(name, parent, frame)
        local category = { name = name, parent = parent, frame = frame, initializers = {}, subcategories = {} }
        category.id = #options.categories + 1
        function category:GetID() return self.id end
        if parent then
            assert(not parent.registered, "subcategory " .. name .. " added after its category's registration")
            table.insert(parent.subcategories, category)
        end
        table.insert(options.categories, category)
        return category, category
    end
    local function Add(category, init)
        table.insert(category.initializers, init)
        return init
    end
    SettingsPanel = {
        GetLayout = function(_, category)
            return { AddInitializer = function(_, init) Add(category, init) end }
        end,
    }
    Settings = {
        VarType = { Boolean = "boolean", Number = "number", String = "string" },
        RegisterCanvasLayoutCategory = function(frame, name) return Category(name, nil, frame) end,
        RegisterVerticalLayoutCategory = function(name) return Category(name) end,
        RegisterCanvasLayoutSubcategory = function(parent, frame, name) return Category(name, parent, frame) end,
        RegisterVerticalLayoutSubcategory = function(parent, name) return Category(name, parent) end,
        RegisterAddOnCategory = function(category)
            assert(not category.parent, "a top category")
            category.registered = true
        end,
        RegisterProxySetting = function(category, variable, varType, name, default, get, set)
            assert(type(variable) == "string" and type(name) == "string", "variable and name")
            assert(type(default) == varType, variable .. ": default of type " .. type(default) .. ", not " .. varType)
            local setting =
                { variable = variable, varType = varType, name = name, default = default, category = category }
            function setting:GetValue() return get() end
            function setting:SetValue(value)
                assert(type(value) == varType, variable .. ": SetValue of type " .. type(value))
                if get() ~= value then set(value) end
            end
            function setting:SetValueToDefault() self:SetValue(default) end
            assert(not options.settings[variable], "registered twice: " .. variable)
            options.settings[variable] = setting
            return setting
        end,
        CreateCheckbox = function(category, setting, tooltip)
            assert(setting.varType == "boolean", "a check box for a boolean")
            return Add(
                category,
                Initializer({ kind = "checkbox", setting = setting, name = setting.name, tooltip = tooltip })
            )
        end,
        CreateSlider = function(category, setting, sliderOptions, tooltip)
            assert(setting.varType == "number" and sliderOptions, "a slider for a number")
            return Add(
                category,
                Initializer({
                    kind = "slider",
                    setting = setting,
                    name = setting.name,
                    options = sliderOptions,
                    tooltip = tooltip,
                })
            )
        end,
        CreateDropdown = function(category, setting, entries, tooltip)
            assert(type(entries) == "function", "the drop-down's entries")
            return Add(
                category,
                Initializer({
                    kind = "dropdown",
                    setting = setting,
                    name = setting.name,
                    options = entries,
                    tooltip = tooltip,
                })
            )
        end,
        CreateSliderOptions = function(min, max, step)
            local slider = { minValue = min, maxValue = max, steps = (max - min) / step, formatters = {} }
            function slider:SetLabelFormatter(labelType, fn)
                assert(labelType, "a label type")
                self.formatters[labelType] = fn
            end
            return slider
        end,
        CreateControlTextContainer = function()
            local container = { data = {} }
            function container:Add(value, label, tooltip)
                table.insert(self.data, { value = value, label = label, text = label, tooltip = tooltip })
            end
            function container:GetData() return self.data end
            return container
        end,
        NotifyUpdate = function(variable) options.notified[variable] = (options.notified[variable] or 0) + 1 end,
        OpenToCategory = function(id) options.opened = id end,
    }
    CreateSettingsListSectionHeaderInitializer = function(name, tooltip)
        return Initializer({ kind = "header", name = name, tooltip = tooltip })
    end
    CreateSettingsButtonInitializer = function(name, buttonText, onClick, tooltip, addSearchTags)
        assert(addSearchTags ~= nil, "addSearchTags is required")
        return Initializer({
            kind = "button",
            name = name,
            buttonText = buttonText,
            buttonClick = onClick,
            tooltip = tooltip,
        })
    end
end
--- The addon's category (Pathwright) in the game's options, and its page `name`.
function options.Category()
    for _, category in ipairs(options.categories) do
        if category.name == "Pathwright" and not category.parent then return category end
    end
end
function options.Page(name)
    for _, category in ipairs(options.Category().subcategories) do
        if category.name == name then return category end
    end
end
--- Every control of the addon's pages (initializers).
function options.Controls()
    local out = {}
    for _, category in ipairs(options.Category().subcategories) do
        for _, init in ipairs(category.initializers) do
            out[#out + 1] = init
        end
    end
    return out
end
local calls = {}
local function record(name)
    return function(...) calls[name] = { ... } end
end
AcceptQuest = record("AcceptQuest")
CompleteQuest = record("CompleteQuest")
GetQuestReward = record("GetQuestReward")
LootSlot = function(i) calls.loot = (calls.loot or 0) + 1 end
QuestGetAutoAccept = function() return false end
IsShiftKeyDown = function() return false end
IsQuestCompletable = function() return true end
GetNumQuestChoices = function() return 1 end
GetNumLootItems = function() return 3 end
GetCVarBool = function() return true end
IsModifiedClick = function() return false end
GetNumTrainerServices = function() return 0 end
IsTradeskillTrainer = function() return false end
GetMoney = function() return 0 end
IsInInstance = function() return false end
IsInGroup = function() return false end
IsInRaid = function() return false end
GetNumGroupMembers = function() return IsInGroup() and 2 or 0 end
UnitInParty = function() return false end
ObjectiveTrackerFrame = {
    hidden = false,
    Hide = function(self) self.hidden = true end,
    IsProtected = function() return false end,
    HookScript = function() end,
    Update = function() end,
}
GetQuestLogSpecialItemInfo = function() return nil end
GetDifficultyColor = function() return { r = 1, g = 0.8, b = 0 } end
C_PlayerInfo = {
    GetContentDifficultyQuestForPlayer = function() return 1 end,
}
GameTooltip = {
    SetOwner = function(self, owner) self.owner = owner end,
    SetHyperlink = function() end,
    Show = function() end,
    Hide = function(self) self.owner = nil end,
    SetText = function(self, text) self.lines = { text } end,
    AddLine = function(self, text) table.insert(self.lines, text) end,
    AddDoubleLine = function(self, left, right) table.insert(self.lines, left .. " | " .. right) end,
    IsOwned = function(self, frame) return self.owner == frame end,
}
-- Items: their class (12: quest items, the default) and how many are in the bags and the bank.
local itemClasses, bags, bank = {}, {}, {}
C_Item = {
    GetItemInfoInstant = function(id) return id, nil, nil, nil, 134400, itemClasses[id] or 12, 0 end,
    GetItemCount = function(id, includeBank) return (bags[id] or 0) + (includeBank and (bank[id] or 0) or 0) end,
}
UIParent = {}
print = print
strsplit = function(sep, s, n)
    local out, start = {}, 1
    while true do
        if n and #out == n - 1 then
            table.insert(out, s:sub(start))
            break
        end
        local i = s:find(sep, start, true)
        if not i then
            table.insert(out, s:sub(start))
            break
        end
        table.insert(out, s:sub(start, i - 1))
        start = i + 1
    end
    return unpack(out)
end
strmatch = string.match
ChatFontNormal = {}
strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
wipe = function(t)
    for k in pairs(t) do
        t[k] = nil
    end
    return t
end
time = os.time
date = os.date
GetTime = function() return os.clock() + 1000 end
GetLocale = function() return "frFR" end
UnitName = function() return "Brouz" end
GetNormalizedRealmName = function() return "Realm" end
UnitRace = function() return "Gnome", "Gnome", 7 end
UnitClass = function() return "Mage", "MAGE", 8 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return playerLevel end
UnitXP = function() return 0 end
UnitXPMax = function() return 400 end
GetXPExhaustion = function() return 600 end
IsResting = function() return true end
local bindLocation = "Coldridge Valley"
GetBindLocation = function() return bindLocation end
GetInventoryItemID = function(_, slot) return slot == 5 and 6125 or nil end
local reloaded = false
ReloadUI = function() reloaded = true end
UnitGUID = function(u)
    if u == "npc" then return "Creature-0-1-2-3-658-0000" end
    return "Player-1-2"
end
StaticPopupDialogs = {}
StaticPopup_Show = record("StaticPopup_Show")
YES, NO = "Yes", "No"
UnitOnTaxi = function() return false end
UnitIsPlayer = function() return false end
UnitExists = function() return false end
InCombatLockdown = function() return false end
RegisterStateDriver = function(frame, state, condition) frame[state .. "Driver"] = condition end
local macros = {}
GetMacroIndexByName = function(name)
    for i, m in pairs(macros) do
        if m.name == name then return i end
    end
    return 0
end
GetNumMacros = function() return 0, #macros end
CreateMacro = function(name, icon, body)
    table.insert(macros, { name = name, body = body })
    return #macros
end
EditMacro = function(i, name, icon, body) macros[i].body = body end
PickupMacro = function() end
issecretvalue = function() return false end
local timers = {}
C_Timer = { NewTicker = function() end, After = function(_, fn) table.insert(timers, fn) end }
--- Run the C_Timer.After callbacks waiting.
local function runTimers()
    local due = timers
    timers = {}
    for _, fn in ipairs(due) do
        fn()
    end
end
C_Map = {
    GetBestMapForUnit = function() return 1426 end,
    GetMapInfo = function(m) return { mapID = m, mapType = m == 1415 and 2 or 3, parentMapID = 1415 } end,
    GetPlayerMapPosition = function()
        return {
            GetXY = function() return 0.2993, 0.712 end,
        }
    end,
    CanSetUserWaypointOnMap = function() return true end,
    SetUserWaypoint = function(p) waypoint = p end,
    ClearUserWaypoint = function() waypoint = nil end,
    GetWorldPosFromMapPos = function(m, v)
        local x, y = v:GetXY()
        return 0, CreateVector2D(x * 1000, y * 1000)
    end,
}
UiMapPoint = {
    CreateFromCoordinates = function(m, x, y) return { m = m, x = x, y = y } end,
}
C_SuperTrack = {
    SetSuperTrackedUserWaypoint = function() end,
    SetSuperTrackedQuestID = function(q) C_SuperTrack.quest = q end,
}
C_QuestLog = {
    GetAllCompletedQuestIDs = function() return {} end,
    GetNumQuestLogEntries = function() return 0 end,
    GetInfo = function() return nil end,
    GetLogIndexForQuestID = function() return nil end,
    IsOnQuest = function(q) return onQuest[q] or false end,
    IsQuestFlaggedCompleted = function(q) return completed[q] or false end,
    IsComplete = function() return false end,
    GetQuestObjectives = function() return { { text = "Tough Wolf Meat: 0/8", finished = false } } end,
    GetTitleForQuestID = function() return nil end,
}
C_GossipInfo = {
    GetAvailableQuests = function() return { { questID = 233, questLevel = 2 } } end,
    GetActiveQuests = function() return {} end,
    SelectAvailableQuest = record("SelectAvailableQuest"),
    SelectActiveQuest = record("SelectActiveQuest"),
}
GetQuestID = function() return 179 end
SlashCmdList = {}

-- Each addon gets its own private table; the guide uses the profile's, the global `Pathwright`.
local function load(addon)
    local private = {}
    for line in io.lines("addon/" .. addon .. "/" .. addon .. ".toc") do
        -- Routes.lua and Services.lua ship empty: the guides of the tests instead, as an older app
        -- version wrote them. Config.lua ships empty too: as an older app wrote it, ignored.
        if line == "Config.lua" then
            assert(loadfile("addon/" .. addon .. "/Config.lua"))(addon, private)
            Pathwright.Config = { autoAccept = false, guideMode = "minimal", locale = "deDE", scale = 1.5 }
        elseif line == "Routes.lua" or line == "Services.lua" then
            assert(loadfile("addon/" .. addon .. "/" .. line))(addon, private)
            assert(loadfile("addon/tests/fixtures/" .. line))(addon, private)
        elseif line:match("%.lua$") then
            local chunk = assert(loadfile("addon/" .. addon .. "/" .. line:gsub("\\", "/")))
            chunk(addon, private)
        end
    end
end
-- Pathwright_Data (written by the desktop app) loads first. Alone with the profile part: what the
-- server has (its PathwrightSent) still drops the collector's rows.
if profileOnly then
    -- As the apps write it: the table last, one character a line (read as text, not run).
    PathwrightData = 'Pathwright.Routes = { x = { steps = {}, note = "PathwrightSent" } }\n'
        .. 'PathwrightSent = {\n  ["Brouz-Realm"] = 1,\n  ["Other-Realm"] = 9,\n}\n'
    PathwrightDataTime = 1700000000
end
load("Pathwright_Profile")
if not profileOnly then load("Pathwright_Guide") end
local FG = Pathwright

local Press, Key, Click, Option
do
    -- The key bindings (Bindings.xml): their Lua, run as the game runs them on a key press.
    local bindings = {}
    options.bindings = bindings
    if not profileOnly then
        local xml = assert(io.open("addon/Pathwright_Guide/Bindings.xml")):read("*a")
        for name, body in xml:gmatch('<Binding name="([^"]+)"[^>]*>(.-)</Binding>') do
            bindings[name] = body
        end
    end
    function Key(name) assert(loadstring(assert(bindings[name], "no binding " .. name)))() end

    --- A click on the button labelled `label` (English, shown translated) in the addon's options: on
    --- its main page or a row of its other pages.
    --- Shown with its parents (frames of the test's CreateFrame only).
    local function Visible(f)
        while type(f) == "table" do
            if rawget(f, "_shown") == false then return false end
            f = rawget(f, "_parent")
        end
        return true
    end
    function Click(label)
        local text = FG.T(label)
        for _, f in ipairs(frames) do
            if f._button and f:GetText() == text and Visible(f) and f:IsEnabled() then
                return f:GetScript("OnClick")(f, "LeftButton")
            end
        end
        for _, init in ipairs(options.Controls()) do
            if init.data.kind == "button" and init.data.name == text then return init.data.buttonClick() end
        end
        -- A button of the settings window, on whichever page it is.
        if FG.SettingsWindow then
            local _, pages = FG.SettingsWindow:Rows()
            for _, page in ipairs(pages) do
                for _, row in ipairs(page.rows) do
                    local spec = row.spec
                    if spec and spec.run and (FG.T(spec.label or "") == text or FG.T(spec.text) == text) then
                        return row.button:GetScript("OnClick")(row.button, "LeftButton")
                    end
                end
            end
        end
        error("no button " .. label)
    end

    --- The setting `variable` of the addon's options, as its control changes it: a row of the
    --- settings window with the guide part, a setting of the game's options without it.
    function Option(variable)
        if not FG.SettingsWindow then return assert(options.settings[variable], "no setting " .. variable) end
        local row = assert(FG.SettingsWindow:Rows()[variable:gsub("^Pathwright_", "")], "no setting " .. variable)
        return {
            row = row,
            GetValue = function() return row.get() end,
            SetValue = function(_, v) row.set(v) end,
            SetValueToDefault = function() row.set(row.option.default) end,
        }
    end
    local function Toggle(variable)
        local setting = Option(variable)
        setting:SetValue(not setting:GetValue())
    end

    -- What the chat commands did before: a key binding while playing, a button or a check box of the
    -- addon's options otherwise.
    local PRESS = {
        prev = function() Key("PATHWRIGHT_PREV") end,
        next = function() Key("PATHWRIGHT_NEXT") end,
        skip = function() Key("PATHWRIGHT_SKIP") end,
        undo = function() Key("PATHWRIGHT_UNDO") end,
        spot = function() Key("PATHWRIGHT_SPOT") end,
        mode = function() Key("PATHWRIGHT_MODE") end,
        guide = function() Key("PATHWRIGHT_GUIDE") end,
        hide = function() Key("PATHWRIGHT_UI") end,
        time = function() Key("PATHWRIGHT_TIME") end,
        status = function() Click("Recorded events") end,
        reset = function() Click("Clear the recorded events") end,
        export = function() Click("Export my character") end,
        profile = function() Click("Save the profile now") end,
        import = function() Click("Import a guide…") end,
        clear = function() Click("Delete the imported guides") end,
        compassReset = function() Click("Compass back to the top") end,
        restart = function() Click("Start over") end,
        debug = function() Toggle("Pathwright_debug") end,
        lock = function() Toggle("Pathwright_lockFrames") end,
        compass = function() Toggle("Pathwright_compassShown") end,
    }
    function Press(id) assert(PRESS[id], "nothing for " .. id)() end
end

local function fire(event, ...)
    for _, f in ipairs(frames) do
        if f.OnEvent and f.events[event] then f.OnEvent(f, event, ...) end
    end
end

GetAddOnMetadata = function(name, field) return name == "Pathwright_Profile" and field == "Version" and "0.13.0" or nil end
fire("ADDON_LOADED", "Pathwright_Profile")
-- The app learns the game loaded the addon, and which version.
assert(PathwrightDB.seen and PathwrightDB.seen.version == "0.13.0" and PathwrightDB.seen.time, "seen")
if not profileOnly then fire("ADDON_LOADED", "Pathwright_Guide") end
-- The old Forever cache could include every point on a continent.
PathwrightDB.profiles = { ["Brouz-Realm"] = { flights = { [6] = true } } }
fire("PLAYER_LOGIN")
assert(not FG.Profile:KnowsFlight(6), "unverified Forever cache needs a new map visit")
local char = PathwrightDB.characters["Brouz-Realm"]

-- Another addon shows the guide: this one only records, and does nothing else.
if profileOnly then
    assert(FG.Guide == nil and FG.Routes == nil and FG.Get == nil, "no guide without Pathwright_Guide")
    onQuest[179] = true
    fire("QUEST_DETAIL", 0)
    fire("QUEST_ACCEPTED", 179)
    assert(#char.events >= 2, "collector recorded events")
    assert(FG.DataSent["Brouz-Realm"] == 1 and PathwrightData == nil, "Pathwright_Data's sent seqs read, text let go")
    assert(FG.DataGuide == nil and FG.Routes == nil, "no guide kept without the guide part")
    -- The rows go on after the last the server has.
    assert(tonumber(char.events[1]:match("^(%d+)")) == 2, "numbered after the sent seq: " .. char.events[1])
    assert(char.guide == nil and waypoint == nil, "no guide state, no waypoint")
    assert(next(calls) == nil, "nothing done in game: " .. tostring(next(calls)))
    assert(FG.Options and FG.Options.category, "the options built at login")
    -- The addon's page in the game's options, with the profile part's own: the character on the
    -- main page, the Advanced page. `/pw` (a sub-command too) opens it and does nothing else.
    local category = options.Category()
    assert(category and category.registered and category.frame, "the addon's main page in the game's options")
    assert(#category.subcategories == 1 and options.Page("Avancé"), "only the Advanced page without the guide part")
    SlashCmdList.PATHWRIGHT("export")
    assert(options.opened == category:GetID(), "/pw opens the addon's page")
    assert(not (FG.TextWindow:Parts() and FG.TextWindow:Parts():IsShown()), "/pw export opens the options only")
    for _, f in ipairs(frames) do
        assert(not (f._button and f:GetText() == FG.T("Import a guide…")), "no guide button without the guide part")
    end
    -- Debug messages: a check box.
    Press("debug")
    assert(PathwrightDB.debug == true and Option("Pathwright_debug"):GetValue() == true, "debug on")
    Press("debug")
    assert(not PathwrightDB.debug, "debug off")
    -- Clearing the recorded events asks first (the game's dialog).
    local recorded = #char.events
    calls.StaticPopup_Show = nil
    Press("reset")
    assert(#char.events == recorded and calls.StaticPopup_Show[1] == "PATHWRIGHT_CLEAR_EVENTS", "asked first")
    StaticPopupDialogs.PATHWRIGHT_CLEAR_EVENTS.OnAccept()
    assert(#char.events == 0, "recorded events cleared")
    calls.StaticPopup_Show = nil
    fire("QUEST_ACCEPTED", 179)
    FG.Profile:Snapshot()
    local profile = PathwrightDB.profiles["Brouz-Realm"]
    assert(profile and profile.level == 1 and profile.class == "MAGE", "profile saved")
    -- The export needs nothing of the guide part.
    Press("export")
    local _, edit = FG.TextWindow:Parts()
    local json = LibStub("LibDeflate"):DecompressDeflate(LibStub("LibDeflate"):DecodeForPrint(edit:GetText():sub(6)))
    assert(json and json:find('"character":"Brouz-Realm"', 1, true), "export without the guide")
    assert(not json:find('"collector"', 1, true) and not json:find('"events"', 1, true), "no collector rows")
    assert(next(PathwrightDB.errors or {}) == nil, "no error: " .. tostring(next(PathwrightDB.errors or {})))
    print("profile only ok: " .. #char.events .. " events")
    os.exit(0)
end
assert(char.guide.route == "gnome-mage", "assigned route followed: " .. tostring(char.guide.route))

--- Choose a route for the character, as in the settings window's guides page, and follow it.
local function useRoute(name) FG.Guide:Choose(name) end
assert(char.guide.step == 1)
assert(waypoint and waypoint.m == 1426, "waypoint set")

onQuest[179] = true
fire("QUEST_DETAIL", 0)
fire("QUEST_ACCEPTED", 179)
assert(char.guide.step == 2, "advanced after accept, step " .. char.guide.step)

completed[179] = true
onQuest[179] = nil
fire("QUEST_TURNED_IN", 179, 80, 0)
assert(char.guide.step == 4, "objective and turn-in skipped, step " .. char.guide.step)

-- Back one page: steps 3 to 6 (Sten Stoutarm, Balir Frosthammer) are one group, step 2 another.
Press("prev")
assert(char.guide.step == 2, "the page before, step " .. char.guide.step)
Press("next")
assert(char.guide.step == 3, "the page after it, step " .. char.guide.step)
Press("status")
assert(#char.events >= 2, "collector recorded events")
print("smoke test ok: step " .. char.guide.step .. ", " .. #char.events .. " events")

-- On a page with steps left, the current step is its first one not done; the page stays.
FG.Guide:Advance()
assert(char.guide.step == 4 and FG.Guide:CurrentSteps()[1] == 3, "same page, its step not done yet")
-- Going back to a page done already stays there (refresh and quest events), the resync goes forward.
Press("prev")
FG.Guide:Advance()
assert(char.guide.step == 2, "stays after manual navigation")
fire("QUEST_LOG_UPDATE")
runTimers()
assert(char.guide.step == 2, "quest events do not move a manual position")
FG.Guide:Resync()
assert(char.guide.step == 4, "resync goes to the first step not done")
print("navigation ok")

-- Automation
fire("GOSSIP_SHOW")
assert(calls.SelectAvailableQuest and calls.SelectAvailableQuest[1] == 233, "gossip quest selected")
local detailID = GetQuestID
GetQuestID = function() return 233 end
fire("QUEST_DETAIL", 0)
assert(calls.AcceptQuest, "quest accepted")
GetQuestID = detailID
fire("QUEST_PROGRESS")
assert(calls.CompleteQuest, "quest completed")
fire("QUEST_COMPLETE")
assert(calls.GetQuestReward and calls.GetQuestReward[1] == 1, "single reward taken")
fire("LOOT_READY", false)
assert(calls.loot == 3, "all loot slots taken")
-- The guide's mode: switched in game and kept, the minimal strip shown instead of the card.
Press("mode")
assert(FG:Get("guideMode") == "minimal" and PathwrightDB.settings.guideMode == "minimal", "minimal mode kept")
assert(FG.Guide:Box() == FG.Mini:Frame(), "the minimal strip is the guide")
Press("mode")
assert(FG:Get("guideMode") == "full" and FG.Guide:Box() == FG.Card:Frame(), "back to the full card")

-- The settings of an older app's Config.lua are ignored: the defaults until chosen in game.
assert(FG.Config.autoAccept == false and FG:Get("autoAccept") == true, "Config.lua ignored")
assert(FG:Get("scale") == 1 and FG.Lang() == "frFR", "Config.lua's size and language ignored")
FG:Save("autoAccept", false)
calls.AcceptQuest = nil
fire("QUEST_DETAIL", 0)
assert(not calls.AcceptQuest, "auto accept turned off in game")
print("automation ok")

-- Quest tracker: lists the log, hides Blizzard's tracker.
C_QuestLog.GetNumQuestLogEntries = function() return 1 end
C_QuestLog.GetInfo = function(i) return { questID = 233, title = "Coldridge Valley Mail Delivery", level = 2 } end
onQuest[233] = true
assert(ObjectiveTrackerFrame.hidden, "Blizzard tracker hidden")
FG.Tracker:Refresh()
local next = FG.Guide:NextStepByQuest()
assert(next[233], "quest 233 found in the route")
print("tracker ok")

-- Professions: practice steps are done once the skill reaches their target.
local cooking = 20
GetProfessions = function() return nil, nil, nil, nil, 5, nil end
GetProfessionInfo = function(i) return "Cuisine", 0, cooking, 75, 0, 0, 185 end
FG.Routes["prof-test"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 1,
    toLevel = 60,
    time = 1,
    professions = {
        { key = "cooking", name = "Cooking", line = 185, target = 300, curve = { 0, 5, 10, 15, 20, 25, 30 } },
    },
    steps = {
        {
            k = "profession",
            t = "Learn Apprentice Cooking with Gremlock",
            e = "npc",
            id = 1699,
            n = "Gremlock",
            sk = 75,
            lvl = 5,
        },
        { k = "practice", t = "Raise Cooking to 25 (~7 min)", e = "skill", id = 185, n = "Cooking", sk = 25, lvl = 5 },
        { k = "grind", t = "Grind", lvl = 60 },
    },
}
-- No guide chosen and several made for a gnome mage: none followed; `/pw route` only opens the
-- addon's options.
FG.Assignments["Brouz-Realm"] = nil
useRoute(nil)
assert(char.guide.route == nil, "no chosen route, got " .. tostring(char.guide.route))
SlashCmdList.PATHWRIGHT("route gnome-mage")
assert(char.guide.route == nil, "/pw route does not switch, got " .. tostring(char.guide.route))
assert(FG.SettingsWindow:IsShown(), "/pw route opens the settings window")
FG.SettingsWindow:Toggle()
assert(not FG.SettingsWindow:IsShown(), "and it closes")
-- Without a guide, the guide's keys do nothing.
Press("next")
Press("skip")
assert(char.guide.route == nil and char.guide.step, "nothing happens")
useRoute("prof-test")
assert(char.guide.step == 2, "rank already learned, step " .. char.guide.step)
cooking = 25
fire("SKILL_LINES_CHANGED")
assert(char.guide.step == 3, "practice done, step " .. char.guide.step)
playerLevel = 5
FG.Tracker:Refresh()
print("professions ok")

-- Skipping: outdated steps, exclusive alternatives, by hand.
playerLevel = 21
FG.Routes["skip-test"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 1,
    toLevel = 60,
    time = 1,
    steps = {
        { k = "accept", t = "Accept Old Quest", q = 5001, lvl = 1 },
        { k = "accept", t = "Accept Alt Quest", q = 5002, alt = { 5003 }, lvl = 21 },
        { k = "accept", t = "Accept Current Quest", q = 5004, lvl = 21 },
        { k = "turnin", t = "Turn in Current Quest", q = 5004, lvl = 21 },
        { k = "grind", t = "Grind", lvl = 60 },
    },
}
completed[5003] = true
useRoute("skip-test")
assert(char.guide.step == 3, "outdated and alternative steps skipped, step " .. char.guide.step)
Press("skip")
assert(char.guide.step == 5, "current quest skipped by hand, step " .. char.guide.step)
Press("undo")
assert(char.guide.step == 3, "undo brings the quest back, step " .. char.guide.step)
Press("undo")
assert(char.guide.step == 3, "nothing left to undo, step " .. char.guide.step)
print("skip ok")

-- An objective guide below the level its quests ask: the current step says so until it is reached.
do
    FG.Routes["objective-test"] = {
        race = 7,
        class = 8,
        faction = "Alliance",
        fromLevel = 21,
        toLevel = 21,
        time = 1,
        recommendedLevel = 25,
        steps = {
            { k = "accept", t = "Accept High Quest", q = 5101, lvl = 21 },
            { k = "turnin", t = "Turn in High Quest", q = 5101, lvl = 21 },
        },
    }
    local shown
    local card, mini = FG.Card.Render, FG.Mini.Render
    FG.Card.Render = function(_, view) shown = view end
    FG.Mini.Render = FG.Card.Render
    local function warned()
        shown = nil
        FG.Guide:Refresh()
        for _, c in ipairs(shown and shown.tasks[1] and shown.tasks[1].chips or {}) do
            if c.text == string.format(FG.T("Level %d recommended, you are %d"), 25, 21) then return true end
        end
        return false
    end
    useRoute("objective-test")
    assert(warned(), "the level recommended on the current step")
    playerLevel = 25
    assert(not warned(), "nothing once the level is reached")
    -- Made when the character was lower: its steps are not left behind (a leveling guide's are).
    for _, flagged in ipairs({ true, false }) do
        FG.Routes["objective-test"].levelsIgnored = flagged or nil
        FG.Routes["objective-test"].toLevel = flagged and 30 or 21 -- older guides: no flag, from = to
        useRoute("skip-test")
        useRoute("objective-test")
        assert(char.guide.step == 1, "objective guide's steps kept 4 levels up, step " .. char.guide.step)
    end
    playerLevel = 21
    FG.Card.Render, FG.Mini.Render = card, mini
    useRoute("skip-test")
end
print("recommended level ok")

-- A step to use an item says so with a gold "!" chip naming it, and a "!" in the Next list; the
-- item is the one the step names (`ui`) or its quest's own (QuestItems.lua), whatever the step's
-- icon. Other objectives have none.
do
    local function objective(q, ic, n, extra)
        local step = {
            k = "objective",
            t = n,
            q = q,
            o = 1,
            ic = ic,
            n = n,
            e = "item",
            id = 1,
            c = 1,
            m = 1,
            x = 50,
            y = 50,
            lvl = 21,
        }
        for k, v in pairs(extra or {}) do
            step[k] = v
        end
        return step
    end
    FG.Routes["use-test"] = {
        race = 7,
        class = 8,
        faction = "Alliance",
        fromLevel = 21,
        toLevel = 22,
        steps = {
            objective(3123, "get", "Wildkin Muisek"),
            objective(1197, "get", "Dropped Pick", { ui = 5000 }),
            objective(1198, "use", "Etched Stone", { e = "object" }),
            objective(1196, "kill", "Wolf", { e = "npc" }),
            objective(1196, "kill", "Wolf", { e = "npc" }),
            { k = "turnin", t = "Turn in", q = 1196, n = "Giver", e = "npc", id = 2, m = 1, x = 5, y = 5, lvl = 21 },
            objective(3123, "get", "Wildkin Muisek", { x = 5, y = 5 }),
        },
    }
    local names = { [9618] = "Wildkin Muisek Vessel", [5000] = "Prospector's Pick" }
    local realItems, realGet, realInfo = FG.QuestItems, C_Item.GetItemInfo, GetItemInfo
    FG.QuestItems = { [3123] = 9618, [1198] = nil }
    C_Item.GetItemInfo = function(id) return names[id] end
    local shown
    local card, mini = FG.Card.Render, FG.Mini.Render
    FG.Card.Render = function(_, view) shown = view end
    FG.Mini.Render = FG.Card.Render
    local function chips(index)
        shown = nil
        FG.Guide:Refresh()
        for _, task in ipairs(shown and shown.tasks or {}) do
            if task.step == FG.Routes["use-test"].steps[index] then
                local list = {}
                for _, c in ipairs(task.chips or {}) do
                    list[#list + 1] = c.text
                end
                return list
            end
        end
        error("no task shown for step " .. index)
    end
    local function has(list, text)
        for _, c in ipairs(list) do
            if c == text then return true end
        end
        return false
    end
    local function bang(list)
        for _, c in ipairs(list) do
            if c:sub(1, 1) == "!" then return true end
        end
        return false
    end
    useRoute("use-test")
    char.guide.step = 1
    assert(has(chips(1), "! Use Wildkin Muisek Vessel"), "the quest item's name on an ic = get step")
    -- The next steps, as the Next list shows them (the vessel step is away from the wolves).
    char.guide.step = 4
    chips(4)
    local nextMarked = 0
    for _, v in ipairs(shown.next or {}) do
        if v.step and v.text and v.text:find("|cffffd100!|r", 1, true) then
            nextMarked = nextMarked + 1
            assert(v.step.q == 3123, "the Next list marks only item-use steps")
        end
    end
    assert(nextMarked >= 1, "the Next list carries the ! on an item-use step")
    -- An item not cached yet: a generic text, never "Use nil".
    names[9618] = nil
    assert(has(chips(1), "! " .. FG.T("Use the quest item")), "an uncached item reads as the quest item")
    names[9618] = "Wildkin Muisek Vessel"
    char.guide.step = 2
    assert(has(chips(2), "! Use Prospector's Pick"), "a ui item is named")
    char.guide.step = 4
    assert(not bang(chips(4)), "no ! chip on a kill step")
    char.guide.step = 3
    assert(not bang(chips(3)), "no ! chip on an object click whose quest has no item")
    -- The shipped QuestItems.lua mapping, not the stub above: only the item's name stays stubbed.
    FG.QuestItems = realItems
    assert(realItems and realItems[3123] == 9618, "QuestItems.lua links Testing the Vessel to the vessel")
    -- The reported step: The Hinterlands' non-background Testing the Vessel objective names the vessel
    -- and carries the tip on how to use it.
    local def
    local register = FG.Builtin.Register
    FG.Builtin.Register = function(d) def = d end
    assert(loadfile("addon/Pathwright_Guide/Builtin/TheHinterlands.lua"))()
    FG.Builtin.Register = register
    local real
    for _, st in ipairs(def.steps) do
        if st.k == "objective" and st.q == 3123 and not st.bg then real = st end
    end
    assert(real, "the Hinterlands guide has the Testing the Vessel objective")
    assert(FG.Toolstrip.UseItemId(real) == 9618, "the vessel is the item of Testing the Vessel")
    local noted = false
    for _, n in ipairs(real.nt or {}) do
        if n.t:find("Wildkin Muisek Vessel", 1, true) then noted = true end
    end
    assert(noted, "the finishing step carries the tip about the vessel")
    local steps = FG.Routes["use-test"].steps
    steps[#steps + 1] = real
    char.guide.step = #steps
    assert(has(chips(#steps), "! Use Wildkin Muisek Vessel"), "the real Hinterlands step shows the item chip")
    table.remove(steps)
    C_Item.GetItemInfo, GetItemInfo, FG.QuestItems = realGet, realInfo, realItems
    FG.Card.Render, FG.Mini.Render = card, mini
    useRoute("skip-test")
end
print("use step ok")

-- An accept step whose quest asks a level the character lacks says so while it is the current step.
do
    FG.Routes["minlevel-test"] = {
        race = 7,
        class = 8,
        faction = "Alliance",
        fromLevel = 1,
        toLevel = 5,
        time = 1,
        steps = {
            { k = "accept", t = "Accept Level Three Quest", q = 5201, min = 3, lvl = 3 },
            { k = "turnin", t = "Turn in Level Three Quest", q = 5201, lvl = 3 },
        },
    }
    local shown
    local card, mini = FG.Card.Render, FG.Mini.Render
    FG.Card.Render = function(_, view) shown = view end
    FG.Mini.Render = FG.Card.Render
    local function warned()
        shown = nil
        FG.Guide:Refresh()
        for _, c in ipairs(shown and shown.tasks[1] and shown.tasks[1].chips or {}) do
            if
                c.text
                == string.format(
                    FG.T("Level %d needed to take this quest, you are %d: do the next steps and come back"),
                    3,
                    2
                )
            then
                return true
            end
        end
        return false
    end
    playerLevel = 2
    useRoute("minlevel-test")
    assert(warned(), "the level a quest needs, said on its accept step")
    playerLevel = 3
    assert(not warned(), "nothing once the level is reached")
    playerLevel = 21
    FG.Card.Render, FG.Mini.Render = card, mini
    useRoute("skip-test")
end
-- The Tauren starter takes Break Sharptusk! (level 3) only after the second camp visit has handed
-- in The Hunt Continues (750): a real run is still level 2 at the first visit. The builder once counted
-- the plainstrider meat and feathers as separate kills and planned it there.
do
    local def
    local register = FG.Builtin.Register
    FG.Builtin.Register = function(d) def = d end
    assert(loadfile("addon/Pathwright_Guide/Builtin/TaurenStarter113.lua"))()
    FG.Builtin.Register = register
    local hunt, sharptusk
    for i, st in ipairs(def.steps) do
        if st.k == "turnin" and st.q == 750 then hunt = hunt or i end
        if st.k == "accept" and st.q == 3376 then sharptusk = i end
    end
    assert(hunt and sharptusk and sharptusk > hunt, "Break Sharptusk! is taken after The Hunt Continues is handed in")
    assert(
        def.steps[sharptusk].lvl >= def.steps[sharptusk].min,
        "Break Sharptusk! is planned at a level that can take it"
    )
end
-- Gathering Leather (768) is for Skinners: its accept carries the Skinning line, so the accept, the
-- Light Leather buy step and the hand-in are passed without Skinning and kept with it (#180).
do
    local def
    local register = FG.Builtin.Register
    FG.Builtin.Register = function(d) def = d end
    assert(loadfile("addon/Pathwright_Guide/Builtin/TaurenStarter113.lua"))()
    FG.Builtin.Register = register
    local accept
    for _, st in ipairs(def.steps) do
        if st.k == "accept" and st.q == 768 then accept = st end
    end
    assert(accept, "the Tauren starter accepts Gathering Leather")
    assert(accept.line == 393 and accept.sk == 1, "Gathering Leather asks for Skinning")
    local buy, turnin
    for i, st in ipairs(def.steps) do
        if st.q == 768 and st.k == "objective" and st.by then buy = i end
        if st.q == 768 and st.k == "turnin" then turnin = i end
    end
    assert(buy and turnin, "the buy step and the hand-in belong to quest 768")
    FG.Routes["builtin-skinning-test"] = {
        builtin = true,
        race = 7,
        class = 8,
        faction = "Horde",
        fromLevel = 1,
        toLevel = 60,
        time = 1,
        steps = def.steps,
    }
    useRoute("builtin-skinning-test")
    local steps = FG.Guide:Route().steps
    local accept768
    for i, st in ipairs(steps) do
        if st.k == "accept" and st.q == 768 then accept768 = i end
    end
    local saved, savedLevel = FG.ProfessionSkill, playerLevel
    -- At the level the steps are planned for: further on they would be passed as outdated.
    playerLevel = 11
    FG.ProfessionSkill = function() return nil end
    for _, i in ipairs({ buy, accept768, turnin }) do
        local done, passed = FG.Guide:IsDone(steps[i], i)
        assert(done and passed, "without Skinning step " .. i .. " of Gathering Leather is passed")
    end
    assert(FG.Guide:Purchases()[2318] == nil, "no Light Leather to buy without Skinning")
    FG.ProfessionSkill = function() return 1 end
    assert(not FG.Guide:IsDone(steps[accept768], accept768), "a Skinner still takes Gathering Leather")
    assert(not FG.Guide:IsDone(steps[buy], buy), "a Skinner still buys the Light Leather")
    assert(FG.Guide:Purchases()[2318] == 12, "the Light Leather is on a Skinner's list")
    FG.ProfessionSkill, playerLevel = saved, savedLevel
    FG.Routes["builtin-skinning-test"] = nil
end
-- The Ursolan furbolg quests (Report to Rageroar 86752, Encroaching Corruption 86799) want Neutral
-- with Timbermaw Hold: below it their accept, hand-in and follow-up steps are passed; at Neutral
-- they are kept (#302).
do
    local def
    local register = FG.Builtin.Register
    FG.Builtin.Register = function(d) def = d end
    assert(loadfile("addon/Pathwright_Guide/Builtin/AzsharaFelwoodWinterspring5253.lua"))()
    FG.Builtin.Register = register
    local accept, turnin, next, noted, korsa
    for i, st in ipairs(def.steps) do
        if st.k == "accept" and st.q == 86752 then accept = i end
        if st.k == "turnin" and st.q == 86752 then turnin = i end
        if st.k == "accept" and st.q == 86791 then next = i end
        if st.k == "accept" and st.q == 86777 then korsa = i end
        if st.k == "note" and st.t:find("Timbermaw standing is too low", 1, true) then noted = true end
    end
    assert(accept and turnin and next, "the guide takes and hands in Report to Rageroar")
    assert(not noted, "no note asks the player to skip by hand")
    assert(def.steps[accept].rf == 576 and def.steps[accept].rs == 4, "Report to Rageroar asks for Neutral")
    FG.Routes["builtin-rep-test"] = {
        builtin = true,
        race = 2,
        class = 4,
        faction = "Horde",
        fromLevel = 52,
        toLevel = 53,
        time = 1,
        steps = def.steps,
    }
    useRoute("builtin-rep-test")
    local steps = FG.Guide:Route().steps
    local savedLevel, standing = playerLevel, 3
    local saved = C_Reputation
    C_Reputation = { GetFactionDataByID = function(id) return id == 576 and { reaction = standing } or nil end }
    playerLevel = 52
    assert(korsa and def.steps[korsa].rf == 576, "Master Feardred asks for the standing too")
    local passedSet = FG.Guide:QuestsPassed(FG.Routes["builtin-rep-test"], "builtin-rep-test")
    for _, q in ipairs({ 86752, 86791, 86799, 86777 }) do
        assert(passedSet[q], "QuestsPassed counts " .. q .. " at Unfriendly")
    end
    for _, i in ipairs({ accept, turnin, next, korsa }) do
        local done, passed = FG.Guide:IsDone(steps[i], i)
        assert(done and passed, "unfriendly with the Timbermaw, step " .. i .. " is passed")
    end
    standing = 4
    passedSet = FG.Guide:QuestsPassed(FG.Routes["builtin-rep-test"], "builtin-rep-test")
    for _, q in ipairs({ 86752, 86791, 86799, 86777 }) do
        assert(not passedSet[q], "QuestsPassed keeps " .. q .. " at Neutral")
    end
    assert(not FG.Guide:IsDone(steps[accept], accept), "a Neutral character still takes Report to Rageroar")
    assert(not FG.Guide:IsDone(steps[next], next), "and still takes the quest after it")
    -- The newer API knows nothing of the faction: the older one is asked.
    C_Reputation = { GetFactionDataByID = function() return nil end }
    local realInfo = GetFactionInfoByID
    GetFactionInfoByID = function() return "Timbermaw Hold", "", 3 end
    assert(FG.Guide:IsDone(steps[accept], accept), "the older API tells an Unfriendly standing")
    GetFactionInfoByID = realInfo
    C_Reputation = nil
    assert(not FG.Guide:IsDone(steps[accept], accept), "an unknown standing is not judged")
    C_Reputation, playerLevel = saved, savedLevel
    FG.Routes["builtin-rep-test"] = nil
end
-- In the Azshara full zone guide both of Korsa's quests ask for the standing, so a character below
-- Neutral is not stopped by Thinning Their Forces.
do
    local def
    local register = FG.Builtin.Register
    FG.Builtin.Register = function(d) def = d end
    assert(loadfile("addon/Pathwright_Guide/Builtin/Azshara.lua"))()
    FG.Builtin.Register = register
    local seen = {}
    for _, st in ipairs(def.steps) do
        if st.k == "accept" and (st.q == 86777 or st.q == 86792) then
            assert(st.rf == 576 and st.rs == 4, "Korsa's quest " .. st.q .. " asks for Neutral")
            seen[st.q] = true
        end
    end
    assert(seen[86777] and seen[86792], "the full zone guide takes both of Korsa's quests")
end
-- The breadcrumbs of Felwood & Winterspring (54-56), A Strange One (6605) and Trouble in
-- Winterspring! (6603), are passed once the quests they lead to (Well of Corruption, Threat of the
-- Winterfall) were handed in by the guide before it (#170).
do
    local def
    local register = FG.Builtin.Register
    FG.Builtin.Register = function(d) def = d end
    assert(loadfile("addon/Pathwright_Guide/Builtin/FelwoodWinterspring5456.lua"))()
    FG.Builtin.Register = register
    local want = { [6605] = 4505, [6603] = 5082 }
    local seen = 0
    for _, st in ipairs(def.steps) do
        if st.k == "accept" and want[st.q] then
            seen = seen + 1
            assert(
                st.alt and st.alt[1] == want[st.q],
                "breadcrumb " .. st.q .. " is passed once " .. want[st.q] .. " is done"
            )
        end
    end
    assert(seen == 2, "both breadcrumbs are in the guide")
    -- The Enchanted Seeds and the Sacred Stag Bundle are their quests' objectives at the Mount Hyjal
    -- guide's places, and each gives exactly one item button (no `useitem` beside the quest's item).
    local realIndex, realFind, realItems = GetQuestLogIndexByID, C_QuestLog.GetLogIndexForQuestID, FG.QuestItems
    local realCount, realInfo, realSpell = FG.ItemCount, FG.ItemInfo, GetItemSpell
    GetQuestLogIndexByID = nil
    C_QuestLog.GetLogIndexForQuestID = function() return 4 end
    FG.QuestItems = { [93747] = 269944, [95611] = 269998 }
    FG.ItemCount = function() return 1 end
    FG.ItemInfo = function(id) return "Item " .. tostring(id), nil, nil, nil, nil, nil, nil, nil, nil, 134 end
    GetItemSpell = function() return "Use" end
    for q, place in pairs({ [93747] = { 66.2, 78.8 }, [95611] = { 66.6, 84.2 } }) do
        local found
        for _, st in ipairs(def.steps) do
            if st.k == "objective" and st.q == q then found = st end
        end
        assert(found, "quest " .. q .. " has an objective step")
        assert(
            math.abs(found.x - place[1]) < 0.5 and math.abs(found.y - place[2]) < 0.5,
            "quest " .. q .. " objective place"
        )
        local items = 0
        for _, a in ipairs(FG.Toolstrip.Actions({ found })) do
            if a.kind == "item" then items = items + 1 end
        end
        assert(items == 1, "exactly one item button for quest " .. q)
    end
    GetQuestLogIndexByID, C_QuestLog.GetLogIndexForQuestID, FG.QuestItems = realIndex, realFind, realItems
    FG.ItemCount, FG.ItemInfo, GetItemSpell = realCount, realInfo, realSpell
end
-- Unfrozen Deliveries (93406) slows the player until it is handed in, so Felwood & Winterspring
-- (54-56) turns it in before the Raging Owlbeasts (#190); its Missing Mail still comes first.
do
    local def
    local register = FG.Builtin.Register
    FG.Builtin.Register = function(d) def = d end
    assert(loadfile("addon/Pathwright_Guide/Builtin/FelwoodWinterspring5456.lua"))()
    FG.Builtin.Register = register
    local turnin, owl, mail
    for i, st in ipairs(def.steps) do
        if st.k == "turnin" and st.q == 93406 then turnin = i end
        if st.k == "objective" and st.q == 4521 and st.o == 1 and not owl then owl = i end
        if st.k == "objective" and st.q == 93406 then mail = i end
    end
    assert(turnin and owl and mail, "the steps are in the guide")
    assert(mail < turnin and turnin < owl, "Unfrozen Deliveries is handed in before the owlbeasts")
    assert(#def.steps == 179, "the guide keeps its steps")
end
-- The summit's flight path and Sebelia's mail (93197) are taken after Ketharas' Aid from Moonglade
-- (92612), once the foothills' quests and the Felblood Scar are done, not on an early ride (#275).
for _, file in ipairs({ "MountHyjal", "MountHyjal15859" }) do
    local def
    local register = FG.Builtin.Register
    FG.Builtin.Register = function(d) def = d end
    assert(loadfile("addon/Pathwright_Guide/Builtin/" .. file .. ".lua"))()
    FG.Builtin.Register = register
    local fpath, accept, turnin, outpost, ketharas
    for i, st in ipairs(def.steps) do
        if st.k == "flight_master" and st.id == 41861 then fpath = i end
        if st.k == "accept" and st.q == 93197 then accept = i end
        if st.k == "turnin" and st.q == 93197 then turnin = i end
        if st.k == "turnin" and st.q == 91754 then outpost = i end
        if st.k == "accept" and st.q == 92612 then ketharas = i end
    end
    assert(fpath and accept and turnin and outpost and ketharas, file .. ": the steps are in the guide")
    assert(outpost < ketharas and ketharas < fpath, file .. ": the summit comes after the outpost and Ketharas")
    assert(accept == fpath + 1, file .. ": the mail is taken right at the summit's flight path")
    assert(accept < turnin, file .. ": the mail is handed in later")
end
-- Stolen Power (95006) has its own objective step to speak with Orokai, between its accept and its
-- turn-in, in both guides that run it (#212).
for _, file in ipairs({ "FelwoodWinterspring5456", "MountHyjal15859" }) do
    local def
    local register = FG.Builtin.Register
    FG.Builtin.Register = function(d) def = d end
    assert(loadfile("addon/Pathwright_Guide/Builtin/" .. file .. ".lua"))()
    FG.Builtin.Register = register
    local accept, obj, turnin
    for i, st in ipairs(def.steps) do
        if st.q == 95006 then
            if st.k == "accept" then accept = i end
            if st.k == "objective" then
                obj = i
                assert(st.m == 1450 and math.abs(st.x - 40.7) < 0.5 and math.abs(st.y - 43.6) < 0.5, "Orokai's place")
            end
            if st.k == "turnin" then turnin = i end
        end
    end
    assert(accept and obj and turnin, file .. " has the Stolen Power steps")
    assert(accept < obj and obj < turnin, file .. ": the Orokai step sits between accept and turn-in")
end
-- Crate Expectations (92009) is not in the Felwood & Winterspring guide any more: its timer and
-- debuff upset the steps in between (#218).
do
    local def
    local register = FG.Builtin.Register
    FG.Builtin.Register = function(d) def = d end
    assert(loadfile("addon/Pathwright_Guide/Builtin/FelwoodWinterspring5456.lua"))()
    FG.Builtin.Register = register
    for _, st in ipairs(def.steps) do
        assert(st.q ~= 92009, "the guide has no Crate Expectations step")
    end
    local slow
    for _, st in ipairs(def.steps) do
        if st.k == "turnin" and st.q == 93269 then
            for _, n in ipairs(st.nt or {}) do
                if n.t:find("Highfeather Maverick", 1, true) and n.t:find("slow fall", 1, true) then slow = true end
            end
        end
    end
    assert(slow, "the Sebelia turn-in names Highfeather Maverick's slow fall (#205)")
end
-- Krang Stonehoof (3063) stands at 48.3, 63.6 in Bloodhoof Village (#64), not at 49.12, 61.58, the
-- average of the data's spawns: every step with him must say so, whatever builds the file.
do
    local def
    local register = FG.Builtin.Register
    FG.Builtin.Register = function(d) def = d end
    assert(loadfile("addon/Pathwright_Guide/Builtin/TaurenStarter113.lua"))()
    FG.Builtin.Register = register
    local found = 0
    for _, st in ipairs(def.steps) do
        if st.e == "npc" and st.id == 3063 then
            found = found + 1
            assert(st.m == 1412, "Krang Stonehoof is in Mulgore")
            assert(
                math.abs(st.x - 48.3) <= 0.5 and math.abs(st.y - 63.6) <= 0.5,
                "Krang Stonehoof stands at 48.3, 63.6, not " .. st.x .. ", " .. st.y
            )
        end
    end
    assert(found >= 5, "the steps with Krang Stonehoof were found: " .. found)
end
-- Morin Cloudstalker (2988) stands at 50.4, 62.8 (#73): the turn-in of The Ravaged Caravan and
-- the accepts that follow it at the same NPC all point there.
do
    local def
    local register = FG.Builtin.Register
    FG.Builtin.Register = function(d) def = d end
    assert(loadfile("addon/Pathwright_Guide/Builtin/TaurenStarter113.lua"))()
    FG.Builtin.Register = register
    local found = 0
    for _, st in ipairs(def.steps) do
        if st.e == "npc" and st.id == 2988 then
            if (st.k == "turnin" and st.q == 751) or (st.k == "accept" and (st.q == 764 or st.q == 765)) then
                found = found + 1
            end
            assert(
                st.m == 1412 and st.x == 50.4 and st.y == 62.8,
                "Morin Cloudstalker step of quest " .. tostring(st.q) .. " at 50.4, 62.8"
            )
        end
    end
    assert(found == 3, "the steps of quests 751, 764 and 765 were found: " .. found)
end
print("quest minimum level ok")

-- Quest notes and icons (`nt`, `ic`): the step's icon says how it is done, a mark after its name
-- takes the color of its most important note, and the tooltip lists the notes.
do
    FG.Routes["notes-test"] = {
        race = 7,
        class = 8,
        faction = "Alliance",
        fromLevel = 21,
        toLevel = 21,
        time = 1,
        steps = {
            {
                k = "accept",
                t = "Accept Secret Quest",
                q = 5102,
                lvl = 21,
                ic = "event",
                nt = { { l = 3, t = "Read me" }, { l = 1, t = "Good to know" } },
            },
            { k = "turnin", t = "Turn in Secret Quest", q = 5102, lvl = 21 },
        },
    }
    local shown
    local card, mini = FG.Card.Render, FG.Mini.Render
    FG.Card.Render = function(_, view) shown = view end
    FG.Mini.Render = FG.Card.Render
    useRoute("notes-test")
    FG.Guide:Refresh()
    local task = shown.tasks[1]
    assert(task.icon == "Interface\\Icons\\INV_Misc_PocketWatch_01", "the event icon: " .. tostring(task.icon))
    assert(task.mark:find("UI%-Dialog%-Icon%-AlertNew") and task.mark:find(":255:40:40|t", 1, true), "a red mark")
    assert(not task.name:find("|T", 1, true), "the name alone for the compass")
    local lines = {}
    local addLine = GameTooltip.AddLine
    GameTooltip.AddLine = function(_, text) table.insert(lines, text) end
    FG.Guide:StepTooltip({}, 1)
    GameTooltip.AddLine = addLine
    assert(lines[2]:find("Read me", 1, true) and lines[3]:find("Good to know", 1, true), "the notes in the tooltip")
    -- Sharable: only quests in the log get the line.
    local function tip()
        local out = {}
        GameTooltip.AddLine = function(_, text) table.insert(out, text) end
        FG.Guide:StepTooltip({}, 1)
        GameTooltip.AddLine = addLine
        return table.concat(out, "\n")
    end
    local realIndex, realPush = C_QuestLog.GetLogIndexForQuestID, C_QuestLog.IsPushableQuest
    C_QuestLog.GetLogIndexForQuestID = function() return nil end
    C_QuestLog.IsPushableQuest = function() return false end
    assert(not tip():find("shared with your party", 1, true), "no line for a quest not in the log")
    C_QuestLog.GetLogIndexForQuestID = function() return 3 end
    assert(tip():find("can't be shared with your party", 1, true), "the not sharable line")
    C_QuestLog.IsPushableQuest = function() return true end
    assert(tip():find("can be shared with your party", 1, true), "the sharable line")
    C_QuestLog.IsPushableQuest = nil
    assert(pcall(tip), "no error without the API")
    C_QuestLog.GetLogIndexForQuestID, C_QuestLog.IsPushableQuest = realIndex, realPush
    FG.Card.Render, FG.Mini.Render = card, mini
    useRoute("skip-test")
end
print("quest notes ok")

-- Progress belongs to its guide: a quest marked done by hand in one is still to do in another,
-- and coming back finds the marks again. A new version keeps the quests, not the step marks.
Press("skip")
FG.Routes["other-test"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 21,
    toLevel = 60,
    time = 1,
    steps = {
        { k = "accept", t = "Accept Current Quest", q = 5004, lvl = 21 },
        { k = "turnin", t = "Turn in Current Quest", q = 5004, lvl = 21 },
    },
}
useRoute("other-test")
assert(char.guide.step == 1 and not char.guide.skippedQuests[5004], "marked in another guide only")
useRoute("skip-test")
assert(char.guide.step == 5 and char.guide.skippedQuests[5004], "back to the first guide")
char.guide.marks[1] = "skip"
FG.Routes["skip-test"].time = 2
useRoute("other-test")
useRoute("skip-test")
assert(not char.guide.marks[1] and char.guide.skippedQuests[5004], "new version")
print("progress per guide ok")

-- A book for the library (GitHub #29): looting it is the accept, the librarian offers the
-- quest only then, taken and turned in together.
FG.Routes["held-test"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 1,
    toLevel = 60,
    time = 1,
    steps = {
        {
            k = "accept",
            t = "Loot The Dalaran Digest, Vol. 23",
            q = 78127,
            hd = true,
            e = "item",
            id = 209844,
            lvl = 21,
        },
        { k = "turnin", t = "Accept The Dalaran Digest and turn it in", q = 78127, e = "npc", id = 211033, lvl = 21 },
        { k = "grind", t = "Grind", lvl = 60 },
    },
}
useRoute("held-test")
assert(char.guide.step == 1, "the book is not in the bags yet")
bags[209844] = 1
fire("BAG_UPDATE_DELAYED")
assert(char.guide.step == 2, "the book looted: on to the librarian, step " .. char.guide.step)
assert(FG.Guide:WantsQuest(78127), "taken at the librarian")
onQuest[78127] = true
assert(not FG.Guide:WantsQuest(78127), "taken")
onQuest[78127], bags[209844], completed[78127] = nil, nil, true
fire("QUEST_TURNED_IN", 78127, 155, 0)
assert(char.guide.step == 3, "turned in, step " .. char.guide.step)
completed[78127] = nil
print("held item ok")

-- A quest of the log the guide does not take is abandoned first: the step is done once it has
-- left the log.
FG.Routes["abandon-test"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 21,
    toLevel = 60,
    time = 1,
    steps = {
        { k = "abandon", t = "Abandon Unused Quest (not in this guide)", q = 7001, lvl = 21 },
        { k = "accept", t = "Accept Current Quest", q = 5004, lvl = 21 },
    },
}
onQuest[7001] = true
local untitled = C_QuestLog.GetTitleForQuestID
C_QuestLog.GetTitleForQuestID = function(q) return q == 7001 and "Quête inutile" or nil end
useRoute("abandon-test")
assert(char.guide.step == 1, "waits while the quest is in the log, step " .. char.guide.step)
-- The game's name of the quest, then the label and why, once each.
local abandonRow = FG.Guide:Box().rows[1]
local abandonLine = abandonRow.name:GetText() .. " / " .. abandonRow.sub:GetText()
assert(
    abandonLine:find("Abandon", 1, true)
        and abandonLine:find("Quête inutile", 1, true)
        and abandonLine:find("(not in this guide)", 1, true)
        and not abandonLine:find("Unused Quest", 1, true),
    "abandon line: " .. abandonLine
)
C_QuestLog.GetTitleForQuestID = untitled
onQuest[7001] = nil
fire("QUEST_REMOVED", 7001)
assert(char.guide.step == 2, "quest abandoned, step " .. char.guide.step)
print("abandon ok")

-- Checkpoints: reached in level before the planned step, the steps up to it are skipped but the
-- kept ones (a chain going on after it).
playerLevel = 22
FG.Routes["checkpoint-test"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 1,
    toLevel = 60,
    time = 1,
    checkpoints = { { lvl = 22, step = 5 } },
    steps = {
        { k = "accept", t = "Accept Filler", q = 6001, lvl = 20 },
        { k = "accept", t = "Accept Chain", q = 6002, kp = true, lvl = 20 },
        { k = "turnin", t = "Turn in Filler", q = 6001, lvl = 21 },
        { k = "turnin", t = "Turn in Chain", q = 6002, kp = true, lvl = 21 },
        { k = "accept", t = "Accept New Hub Quest", q = 6003, lvl = 22 },
        { k = "accept", t = "Accept Chain Follow-up", q = 6004, lvl = 22 },
    },
}
useRoute("checkpoint-test")
assert(char.guide.step == 1, "checkpoint route starts at 1, step " .. char.guide.step)
FG.Guide:SkipAhead()
assert(char.guide.marks[1] == "skip" and char.guide.marks[3] == "skip", "filler skipped")
assert(not char.guide.marks[2] and not char.guide.marks[4], "chain kept")
assert(char.guide.step == 2, "on the kept chain, step " .. char.guide.step)
playerLevel = 21
onQuest[6002] = true
FG.Guide:Advance()
FG.Guide:SkipAhead()
assert(not char.guide.marks[4], "no skip below the checkpoint level")
onQuest[6002] = nil
print("checkpoints ok")

-- A quest whose accept was left behind: its turn-in is not asked.
playerLevel = 21
FG.Routes["turnin-test"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 1,
    toLevel = 60,
    time = 1,
    steps = {
        { k = "accept", t = "Accept Keeper of the Flame", q = 6001, lvl = 10 },
        { k = "turnin", t = "Turn in Keeper of the Flame", q = 6001, lvl = 20 },
        { k = "accept", t = "Accept Current Quest", q = 6002, lvl = 21 },
    },
}
useRoute("turnin-test")
assert(char.guide.step == 3, "turn-in of a never accepted quest skipped, step " .. char.guide.step)
print("accept-skipped ok")

-- Background objectives do not block the guide; the tracker keeps them as in progress.
playerLevel = 5
onQuest[7001] = true
FG.Routes["bg-test"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 1,
    toLevel = 60,
    time = 1,
    steps = {
        { k = "accept", t = "Accept Gold Dust Exchange", q = 7001, lvl = 5 },
        { k = "objective", t = "Gold Dust x10", q = 7001, o = 1, n = "Gold Dust", bg = true, lvl = 5 },
        { k = "accept", t = "Accept Next Quest", q = 7002, lvl = 5 },
        { k = "turnin", t = "Turn in Gold Dust Exchange", q = 7001, lvl = 6 },
    },
}
useRoute("bg-test")
assert(char.guide.step == 3, "background objective passed, step " .. char.guide.step)
assert(FG.Guide:NextStepByQuest()[7001].bg, "background quest in progress for the tracker")
print("background ok")

-- In progress: a background objective left behind stays listed, and comes before the turn-in of
-- its quest while not done.
do
    local listed
    local set = FG.Toolstrip.SetSteps
    FG.Toolstrip.SetSteps = function(self, steps)
        listed = steps
        return set(self, steps)
    end
    onQuest[7001], onQuest[7002] = true, true
    FG.Guide:Resync()
    assert(char.guide.step == 4, "on the turn-in, step " .. char.guide.step)
    assert(listed[1] and listed[1].k == "objective" and listed[1].q == 7001, "objective before its turn-in")
    assert(listed[2] and listed[2].k == "turnin", "then the turn-in")
    FG.Toolstrip.SetSteps = set
    onQuest[7001], onQuest[7002] = nil, nil
end
print("in progress ok")

-- Riverglades introduces kills and drops as background tasks before making them current.
do
    local function objective(q, o, name, bg, x)
        return { k = "objective", t = name, n = name, q = q, o = o, bg = bg, m = 1429, x = x, y = 45 }
    end
    local steps = {
        objective(94535, 1, "Stolen Ore", true, 30),
        objective(94532, 2, "Redridge Trapper", true, 30),
        objective(94532, 3, "Redridge Brute", true, 30),
        objective(94532, 3, "Redridge Brute", true, 30),
        objective(94536, 1, "Stolen Ore", true, 30),
        objective(94535, 1, "Stolen Ore", nil, 19),
        objective(94532, 2, "Redridge Trapper", nil, 19),
    }
    FG.Routes["repeated-objectives-test"] = { steps = steps, fromLevel = 1, toLevel = 60 }
    onQuest[94535], onQuest[94532], onQuest[94536] = true, true, true
    useRoute("repeated-objectives-test")
    local tasks = FG.Guide.view.tasks
    assert(#tasks == 4 and tasks[1].index == 6 and tasks[2].index == 7, "current objectives appear once, first")
    assert(tasks[3].index == 3 and tasks[4].index == 5, "distinct background objectives stay in order")
    FG.Guide:PointToStep(1)
    assert(FG.Guide.view.targetIndex == 6, "pointing to the older copy selects the visible current step")
    onQuest[94535], onQuest[94532], onQuest[94536] = nil, nil, nil
    FG.Routes["repeated-objectives-test"] = nil
end
print("repeated objectives ok")

-- Toolstrip: a sword per mob of the current step, a speech bubble for its NPC, the trash can.
playerLevel = 5
FG.Routes["macro-test"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 1,
    toLevel = 60,
    time = 1,
    steps = {
        {
            k = "objective",
            t = "Kill Kobold Vermin x8",
            q = 7101,
            o = 1,
            e = "npc",
            id = 6,
            n = "Kobold Vermin",
            mobs = { "Kobold Vermin" },
            lvl = 5,
        },
        { k = "turnin", t = "Turn in Kobold Camp", q = 7101, e = "npc", id = 197, n = "Marshal McBride", lvl = 5 },
    },
}
onQuest[7101] = true
useRoute("macro-test")
do
    local strip = FG.Toolstrip
    local function named(name)
        for i = #frames, 1, -1 do
            if frames[i]:GetName() == name then return frames[i] end
        end
    end
    local function Kinds()
        local out = {}
        for _, a in ipairs(strip.actions) do
            table.insert(out, a.kind .. ":" .. a.name)
        end
        return table.concat(out, ", ")
    end
    assert(Kinds() == "kill:Kobold Vermin", "a sword for the step's mob: " .. Kinds())
    local kill = strip.actions[1].macro
    assert(kill:find("/targetexact Kobold Vermin", 1, true) and kill:find("/cleartarget [dead]", 1, true), kill)
    -- The skull once the target is found: /tm on WoW Forever (its macros' /run SetRaidTarget is
    -- blocked), cleared first so that a second press does not take it off.
    assert(
        FG.Edition == "forever"
            and kill:find("/cleartarget [dead]\n/stopmacro [@target,noexists]\n/tm 0\n/tm 8", 1, true)
            and not kill:find("/run", 1, true),
        "the skull with /tm on Forever: " .. kill
    )
    assert(not kill:find("/ping", 1, true), "no ping without the client's ping system")
    local first = named("PWStrip1")
    assert(first and first.action == strip.actions[1] and first:IsShown(), "the first bound button armed")
    assert(named("PathwrightToolstrip"):IsShown() and named("PathwrightTrash"):IsShown(), "strip and trash can shown")
    -- The trash can first, then a separator, then the step's buttons.
    local trashAt, firstAt = {}, {}
    named("PathwrightTrash").SetPoint = function(_, ...) trashAt = { ... } end
    named("PWStrip1").SetPoint = function(_, ...) firstAt = { ... } end
    strip:Refresh()
    assert(trashAt[4] and firstAt[4] and trashAt[4] < firstAt[4], "the trash can left of the step's buttons")
    assert(firstAt[4] - trashAt[4] > named("PathwrightTrash").columnWidth + 4, "a separator between them")
    strip:SetSteps({ { mobs = { "Highland Strider", "Highland Thrasher" } } })
    assert(first.caption:GetText() == "Strider" and named("PWStrip2").caption:GetText() == "Thrasher")
    assert(
        first.action.name == "Highland Strider" and first.action.macro:find("/targetexact Highland Strider", 1, true)
    )
    strip:SetSteps({ { mobs = { "Highland Raptor", "Young Raptor" } } })
    assert(first.caption:GetText() == "Highland" and named("PWStrip2").caption:GetText() == "Young")
    assert(_G["BINDING_NAME_CLICK PWStrip1:LeftButton"], "the button's binding named")
    Press("next")
    assert(Kinds() == "talk:Marshal McBride", "a speech bubble for the turn-in's NPC: " .. Kinds())
    -- Cleared first: an NPC out of reach is not found, and the last one must not stay targeted.
    assert(strip.actions[1].macro == "/cleartarget\n/targetexact Marshal McBride", strip.actions[1].macro)
    -- The world ping (WoW Forever): Attack on a mob to kill, On My Way on an NPC to talk to, by
    -- the number of its ping type (the words only match on English clients).
    SLASH_PING1 = "/ping"
    assert(strip.KillMacro("Kobold Vermin"):find("/tm 8\n/ping [@target] 0", 1, true), "Attack ping")
    assert(
        strip.TalkMacro("Marshal McBride")
            == "/cleartarget\n/targetexact Marshal McBride\n/stopmacro [@target,noexists]\n/ping [@target] 3",
        "On My Way ping, no skull on an NPC: " .. strip.TalkMacro("Marshal McBride")
    )
    Enum = Enum or {}
    Enum.PingSubjectType = { Attack = 7 }
    assert(strip.KillMacro("Kobold Vermin"):find("/ping [@target] 7", 1, true), "the client's own number")
    Enum.PingSubjectType = nil
    FG:Save("targetPing", false)
    assert(not strip.KillMacro("Kobold Vermin"):find("/ping", 1, true), "no ping when not asked")
    assert(
        strip.TalkMacro("Marshal McBride") == "/cleartarget\n/targetexact Marshal McBride",
        "nothing after the talk target"
    )
    -- The "ask for a report" steps as the built guides have them (#106, #110): each is the NPC's own
    -- step, so the strip targets the NPC by name. A script that lost its "npc" would build an item step.
    do
        local function builtSteps(file)
            local def
            local register = FG.Builtin.Register
            FG.Builtin.Register = function(d) def = d end
            assert(loadfile("addon/Pathwright_Guide/Builtin/" .. file))()
            FG.Builtin.Register = register
            return def.steps
        end
        local function reportStep(steps, q, o)
            for _, st in ipairs(steps) do
                if st.q == q and st.o == o and st.k == "objective" then return st end
            end
        end
        local undead = builtSteps("UndeadStarter113.lua")
        -- The Vile Fin steps sit on the western shore, after the pumpkins, not at the north-east colony.
        do
            local scales, skins, pumpkin
            for i, st in ipairs(undead) do
                if st.k == "objective" and st.q == 368 then scales = i end
                if st.k == "objective" and st.q == 97558 and st.o == 3 then skins = i end
                if st.k == "objective" and st.q == 365 then pumpkin = pumpkin or i end
            end
            assert(
                scales and skins and pumpkin and scales > pumpkin and skins > pumpkin,
                "Vile Fin steps follow the pumpkins"
            )
            assert(undead[scales].x < 45 and undead[skins].x < 45, "the built Vile Fin steps lie on the western shore")
        end
        local ashenvale = builtSteps("TheBarrensStonetalonMountainsAshenvale2428.lua")
        local cases = {
            { reportStep(undead, 99141, 3), "Gordo", 10666 },
            { reportStep(undead, 99141, 1), "Deathguard Dillinger", 1496 },
            { reportStep(ashenvale, 6543, 3), "Warsong Outrider", 12864 },
        }
        for _, case in ipairs(cases) do
            local step, name, id = case[1], case[2], case[3]
            assert(
                step and step.e == "npc" and step.n == name and step.id == id,
                name .. "'s report step is an NPC step"
            )
            local actions = strip.Actions({ step })
            assert(
                #actions == 1 and actions[1].kind == "talk" and actions[1].macro:find("/targetexact " .. name, 1, true),
                "the built report step of " .. name .. " gives a macro that targets them"
            )
        end
    end
    FG:Save("targetPing", nil)
    SLASH_PING1 = nil
    FG.Edition = "classic"
    local classic = strip.KillMacro("Kobold Vermin")
    assert(classic:find("SetRaidTarget", 1, true) and not classic:find("/tm", 1, true), "skull on Classic: /run")
    FG:Save("targetMark", false)
    assert(not strip.KillMacro("Kobold Vermin"):find("SetRaidTarget", 1, true), "no skull when not asked")
    FG:Save("targetMark", nil)
    FG.Edition = "forever"
    -- In combat the secure buttons keep their actions; the change waits for the fight's end.
    Press("prev")
    InCombatLockdown = function() return true end
    Press("next")
    assert(strip.pending and named("PWStrip1").action.kind == "kill", "nothing changed in combat")
    InCombatLockdown = function() return false end
    fire("PLAYER_REGEN_ENABLED")
    assert(not strip.pending and named("PWStrip1").action.kind == "talk", "changed when combat ended")
    -- Its layout, from the settings: a row or a list, from the left or from the right, the
    -- icons' size and the names' length.
    do
        local guideSteps = strip.steps
        local mobs = { { mobs = { "Highland Strider", "Highland Thrasher" } } }
        local one, two, bar = named("PWStrip1"), named("PWStrip2"), named("PathwrightToolstrip")
        local at = {}
        local function watch(frame, key)
            frame.SetPoint = function(_, ...) at[key] = { ... } end
        end
        watch(one, "one")
        watch(two, "two")
        watch(one.icon, "icon")
        watch(one.caption, "caption")
        watch(bar, "bar")
        local function set(key, value)
            FG:Save(key, value)
            strip:SetSteps(mobs)
        end
        set("toolstripLayout", "list")
        assert(one.caption:GetText() == "Highland Strider", "a list shows the whole name")
        assert(at.one[1] == "TOPLEFT" and at.two[5] < at.one[5], "a list: one button under the other")
        assert(
            at.icon[1] == "LEFT" and at.caption[1] == "LEFT" and at.caption[3] == "RIGHT",
            "left: the name right of the icon"
        )
        assert(at.bar[1] == "BOTTOMLEFT", "held by the guide's left corner")
        set("toolstripSide", "right")
        assert(at.one[1] == "TOPRIGHT" and at.icon[1] == "RIGHT", "right: the icons at the right edge")
        assert(at.caption[1] == "RIGHT" and at.caption[3] == "LEFT", "the name runs left and ends at the icon")
        assert(at.bar[1] == "BOTTOMRIGHT", "held by the guide's right corner")
        set("toolstripNameLength", 8)
        assert(one.caption:GetText() == "Highland...", "names cut to the length asked: " .. one.caption:GetText())
        set("toolstripNameLength", 0)
        assert(one.caption:GetText() == "", "no names at 0")
        set("toolstripNameLength", nil)
        set("toolstripLayout", nil)
        assert(at.one[1] == "RIGHT" and at.one[4] < 0 and at.two[4] < at.one[4], "a row from the right edge")
        assert(one.caption:GetText() == "Strider", "a row keeps the short names")
        set("toolstripSide", nil)
        assert(at.one[1] == "LEFT" and at.one[4] > 0, "and from the left, as before")
        local size
        one.icon.SetSize = function(_, w) size = w end
        set("toolstripIcon", 30)
        assert(size == 30 and strip.Layout().size == 30, "the icons' size")
        set("toolstripIcon", 500)
        assert(strip.Layout().size == 48, "within what the setting allows")
        set("toolstripIcon", nil)
        -- The letters' size: the line under the icons grows with it.
        local height
        one.SetSize = function(_, _, h) height = h end
        set("toolstripFont", 14)
        assert(strip.Layout().font == 14 and height == 24 + 16, "larger letters, a taller line: " .. tostring(height))
        set("toolstripFont", 99)
        assert(strip.Layout().font == 20, "within what the setting allows")
        set("toolstripFont", nil)
        assert(strip.Layout().font == 10 and height == 24 + 12, "and back: " .. tostring(height))
        one.SetSize = nil
        -- A text a UI suite wrote its font on keeps that size whatever font object comes later
        -- (the game pins it): the size is then written on the text itself.
        do
            local pinned = { size = 10 }
            function pinned:SetFontObject() end
            function pinned:GetFont() return "Fonts\\Suite.ttf", self.size, "OUTLINE" end
            function pinned:SetFont(path, size, flags)
                self.path, self.size, self.flags = path, size, flags
            end
            FG.Skin:Resize(pinned, 14)
            assert(pinned.size == 14 and pinned.flags == "OUTLINE", "a pinned text takes the size, keeps its face")
            pinned.path = nil
            FG.Skin:Resize(pinned, 14)
            assert(pinned.path == nil, "nothing written when the size is already right")
        end
        assert(
            strip.Limited("Élan des bois", 4) == "Élan..." and strip.Limited("Wolf", 4) == "Wolf",
            "cut between characters"
        )
        one.SetPoint, two.SetPoint, one.icon.SetPoint, one.caption.SetPoint, bar.SetPoint = nil, nil, nil, nil, nil
        one.icon.SetSize = nil
        strip:SetSteps(guideSteps)
    end
    -- The key a button is bound to over its icon, and its objective's count after its name.
    do
        local guideSteps = strip.steps
        local one, two = named("PWStrip1"), named("PWStrip2")
        -- A text of the stubs knows SetShown alone.
        local function shown(text) return rawget(text, "_shown") == true end
        assert(strip.KeyText("SHIFT-F") == "s-F" and strip.KeyText("F5") == "F5", "a modifier as one letter")
        assert(strip.KeyText("ALT-CTRL-BUTTON4") == "a-c-M4" and strip.KeyText("NUMPAD7") == "N7", "long names short")
        assert(strip.KeyText("CTRL--") == "c--" and strip.KeyText("MOUSEWHEELUP") == "WU", "a dash is a key too")
        assert(strip.KeyText(nil) == "", "no key, no text")
        local bound = { ["CLICK PWStrip1:LeftButton"] = "SHIFT-1" }
        local binding = GetBindingKey
        GetBindingKey = function(command) return bound[command] end
        local have = 3
        local objectives, isOn = C_QuestLog.GetQuestObjectives, C_QuestLog.IsOnQuest
        C_QuestLog.IsOnQuest = function(q) return q == 7301 or isOn(q) end
        C_QuestLog.GetQuestObjectives = function(q)
            if q ~= 7301 then return objectives(q) end
            return { { text = "Raptor Head: " .. have .. "/10", numFulfilled = have, numRequired = 10 } }
        end
        local steps = {
            {
                k = "objective",
                q = 7301,
                o = 1,
                n = "Raptor Head",
                mobs = { "Highland Strider", "Highland Thrasher" },
            },
            { k = "turnin", q = 7302, e = "npc", n = "Marshal McBride" },
        }
        strip:SetSteps(steps)
        assert(one.key:GetText() == "s-1" and shown(one.key), "the key over the icon: " .. tostring(one.key:GetText()))
        assert(not shown(two.key), "none over a button without a key")
        bound["CLICK PWStrip2:LeftButton"] = "BUTTON4"
        fire("UPDATE_BINDINGS")
        assert(two.key:GetText() == "M4" and shown(two.key), "bound anew, shown at once")
        FG:Save("toolstripKeys", false)
        strip:SetSteps(steps)
        assert(not shown(one.key) and not shown(two.key), "no keys when turned off")
        FG:Save("toolstripKeys", nil)
        strip:SetSteps(steps)
        assert(shown(one.key), "and back")
        -- Every mob of the step has the step's count; the NPC of a turn-in has none.
        assert(one.caption:GetText() == "Strider" and one.count:GetText() == "(3/10)", "the count after the name")
        assert(two.count:GetText() == "(3/10)" and not shown(named("PWStrip3").count), "a turn-in has no count")
        have = 4
        fire("QUEST_LOG_UPDATE")
        assert(one.count:GetText() == "(4/10)" and two.count:GetText() == "(4/10)", "it follows the quest log")
        -- In a fight the text moves on; a wider one is laid out when the fight ends.
        InCombatLockdown = function() return true end
        have = 5
        fire("QUEST_LOG_UPDATE")
        assert(one.count:GetText() == "(5/10)" and not strip.pending, "counted during a fight")
        have = 10
        fire("QUEST_LOG_UPDATE")
        assert(one.count:GetText() == "(10/10)" and strip.pending, "a wider count waits for the fight's end")
        local width
        one.SetSize = function(_, w) width = w end
        InCombatLockdown = function() return false end
        fire("PLAYER_REGEN_ENABLED")
        assert(not strip.pending and width, "then the strip is laid out again")
        one.SetSize = nil
        have = 3
        FG:Save("toolstripLayout", "list")
        strip:SetSteps(steps)
        assert(one.caption:GetText() == "Highland Strider" and one.count:GetText() == "(3/10)", "in a list too")
        FG:Save("toolstripNameLength", 0)
        strip:SetSteps(steps)
        assert(one.caption:GetText() == "" and one.count:GetText() == "3/10", "bare without a name")
        FG:Save("toolstripNameLength", nil)
        FG:Save("toolstripLayout", nil)
        FG:Save("toolstripProgress", false)
        strip:SetSteps(steps)
        assert(not shown(one.count) and strip.Count(strip.actions[1]) == nil, "no counts when turned off")
        FG:Save("toolstripProgress", nil)
        C_QuestLog.GetQuestObjectives, C_QuestLog.IsOnQuest = objectives, isOn
        GetBindingKey = binding
        strip:SetSteps(guideSteps)
    end
    -- Turned off: the strip goes.
    FG:Save("toolstrip", false)
    assert(not named("PathwrightToolstrip"):IsShown(), "the strip hidden when turned off")
    FG:Save("toolstrip", nil)
    assert(named("PathwrightToolstrip"):IsShown(), "and back")
end
print("toolstrip ok")

-- The addon's font: one of those the player's addons share, chosen in the options, taken at once
-- by every font object.
do
    local Skin = FG.Skin
    local locale = GetLocale
    GetLocale = function() return "enUS" end
    assert(#Skin.Fonts() == 4 and Skin.FontFile() == nil, "without the library: the game's four, none chosen")
    assert(Skin.FontFile("Morpheus") == "Fonts\\MORPHEUS.TTF", "one of the game's by its name")
    GetLocale = function() return "koKR" end
    assert(#Skin.Fonts() == 0 and Skin.FontFile("Morpheus") == nil, "none of them where they cannot write the language")
    GetLocale = locale
    -- The library the addons share their fonts through.
    local shared =
        { Expressway = "Interface\\AddOns\\Shared\\Expressway.ttf", ["Friz Quadrata TT"] = "Fonts\\FRIZQT__.TTF" }
    local media = LibStub:NewLibrary("LibSharedMedia-3.0", 1)
    function media:List(kind)
        local names = {}
        for name in pairs(kind == "font" and shared or {}) do
            names[#names + 1] = name
        end
        table.sort(names)
        return names
    end
    function media:Fetch(kind, name) return kind == "font" and shared[name] or nil end
    assert(table.concat(Skin.Fonts(), ",") == "Expressway,Friz Quadrata TT", "the fonts shared, in order")
    -- Its choice in the options: the default, then each font.
    local function Entries() return FG.Options.Choices(FG.Options.FONT) end
    assert(FG.SettingsWindow:Rows().uiFont, "the font's list in the settings window")
    local entries = Entries()
    assert(#entries == 3 and entries[1].value == "" and entries[2].value == "Expressway", "the default first")
    -- Font objects as the game makes them.
    local createFont, gameFont = CreateFont, GameFontNormal
    CreateFont = function(name)
        local font = { name = name }
        function font:SetFont(path, size, flags)
            if path == "missing.ttf" then return false end
            self.path, self.size, self.flags = path, size, flags
            return true
        end
        function font:GetFont() return self.path, self.size, self.flags end
        function font:SetShadowColor() end
        function font:SetShadowOffset() end
        function font:SetTextColor() end
        return font
    end
    GameFontNormal = { GetFont = function() return "Fonts\\GAME.TTF", 12, "" end }
    local font = Skin.FontObject(37)
    assert(font.path == "Fonts\\GAME.TTF" and font.size == 37, "the game's font until one is chosen")
    Option("Pathwright_uiFont"):SetValue("Expressway")
    assert(FG:Get("uiFont") == "Expressway" and Skin.FontFile() == shared.Expressway, "chosen in the options")
    assert(font.path == shared.Expressway and font.size == 37, "the font objects take it at once, same size")
    assert(Skin.FontObject(38).path == shared.Expressway, "and those made later")
    -- A font whose file cannot be read, or whose addon is gone: the game's own.
    shared.Broken = "missing.ttf"
    FG:Save("uiFont", "Broken")
    assert(font.path == "Fonts\\GAME.TTF", "a file that cannot be read: the game's font")
    FG:Save("uiFont", "Expressway")
    shared.Expressway = nil
    Skin:ApplyFont()
    assert(font.path == "Fonts\\GAME.TTF" and Skin.FontFile() == nil, "a font that is gone: the game's font")
    entries = Entries()
    assert(
        entries[#entries].value == "Expressway" and entries[#entries].label:find("Expressway", 1, true),
        "still listed, as gone"
    )
    FG:Save("uiFont", nil)
    assert(FG:Get("uiFont") == "" and font.path == "Fonts\\GAME.TTF", "back to the default")
    CreateFont, GameFontNormal = createFont, gameFont
    shared["Friz Quadrata TT"] = nil
end
print("font ok")

-- The sword's press, out of combat: one mob in sight, alive and not tagged by someone else, then
-- the checker clears a wrong target at once, else puts the skull and the ping on it.
do
    local strip = FG.Toolstrip
    local function named(name)
        for i = #frames, 1, -1 do
            if frames[i]:GetName() == name then return frames[i] end
        end
    end
    Press("prev")
    assert(strip.actions[1] and strip.actions[1].kind == "kill", "back on the kill step")
    local sword, checker = named("PWStrip1"), named("PWStripCheck")
    assert(sword.PreClick and checker and checker.PreClick, "the press and the checker")
    local saved = {
        plates = C_NamePlate,
        name = UnitName,
        dead = UnitIsDead,
        tapped = UnitIsTapDenied,
        attack = UnitCanAttack,
        exists = UnitExists,
        unit = UnitIsUnit,
    }
    local mobs = {}
    local function Plate(unit, x, y)
        local plate = CreateFrame("Frame", nil, UIParent)
        plate.namePlateUnitToken = unit
        plate.GetCenter = function() return x, y end
        plate.GetEffectiveScale = function() return 1 end
        plate.IsForbidden = function() return false end
        plate.IsAnchoringRestricted = function() return false end
        return plate
    end
    local list = {}
    C_NamePlate = { GetNamePlates = function() return list end, GetNamePlateForUnit = function() end }
    UIParent.GetCenter = function() return 500, 400 end
    UIParent.GetEffectiveScale = function() return 1 end
    UnitName = function(u) return mobs[u] and mobs[u].name or "Brouz" end
    UnitIsDead = function(u) return mobs[u] and mobs[u].dead or false end
    UnitIsTapDenied = function(u) return mobs[u] and mobs[u].tapped or false end
    UnitCanAttack = function(_, u) return mobs[u] ~= nil and not mobs[u].friend end
    UnitExists = function(u) return mobs[u] ~= nil end
    UnitIsUnit = function(a, b) return a == b end
    mobs.nameplate1 = { name = "Kobold Vermin", tapped = true }
    mobs.nameplate2 = { name = "Kobold Vermin" }
    mobs.nameplate3 = { name = "Kobold Vermin" }
    mobs.nameplate4 = { name = "Kobold Vermin", dead = true }
    mobs.nameplate5 = { name = "Kobold Worker" }
    list = {
        Plate("nameplate1", 500, 400), -- tagged, right in the middle
        Plate("nameplate2", 900, 100), -- far from the middle
        Plate("nameplate3", 560, 420), -- the closest one to aim at
        Plate("nameplate4", 501, 401), -- dead
        Plate("nameplate5", 500, 400), -- another name
    }
    -- A press: by name (the game picks the nearest, in sight or not), then the checker, then the
    -- skull, stopped when the checker cleared the target. (The tagged one aside for now.)
    local tappedPlate = table.remove(list, 1)
    sword.PreClick(sword)
    local byName = strip.CheckedMacro(strip.actions[1])
    assert(sword.aimed == byName, "by name: " .. tostring(sword.aimed))
    assert(byName:find("^/cleartarget\n/targetexact Kobold Vermin\n/cleartarget %[dead%]\n/click PWStripCheck"), byName)
    assert(
        byName:find("/click PWStripCheck\n/stopmacro [@target,noexists]\n/tm 0\n/tm 8", 1, true),
        "then the checker, then the skull (stopped when the checker cleared the target): " .. byName
    )
    assert(strip.expect.name == "Kobold Vermin" and strip.expect.kind == "kill", "the checker told what to expect")
    -- The ping in the sword's own macro, after the checker: the game does not ping from a macro
    -- run by /click.
    SLASH_PING1 = "/ping"
    local pinged = strip.CheckedMacro(strip.actions[1])
    SLASH_PING1 = nil
    local click, ping = pinged:find("/click PWStripCheck", 1, true), pinged:find("/ping [@target]", 1, true)
    assert(click and ping and click < ping, "the ping after the checker, in the sword's macro: " .. pinged)
    -- The game's pick is fit: kept, the skull and the ping on it.
    mobs.target = { name = "Kobold Vermin" }
    checker.PreClick(checker)
    assert(checker.macro == "", "the right mob: nothing for the checker to do: " .. tostring(checker.macro))
    assert(strip.expect == nil, "one check per press")
    -- Its macro runs on the edge of the click it gets: a /click is a down on WoW Forever when
    -- "cast on key down" is on.
    checker.PreClick(checker, "LeftButton", true)
    assert(checker:GetAttribute("useOnKeyDown") == true, "a down click: acts on the down")
    checker.PreClick(checker, "LeftButton", false)
    assert(checker:GetAttribute("useOnKeyDown") == false, "an up click: acts on the up")
    -- Not fit (another name, tagged, dead, friendly): cleared, so the sword's macro stops before
    -- the skull and the ping (WoW Forever targets no nameplate unit from a macro: none instead).
    for _, wrong in ipairs({
        { name = "Kobold Worker" },
        { name = "Kobold Vermin", tapped = true },
        { name = "Kobold Vermin", dead = true },
        { name = "Kobold Vermin", friend = true },
    }) do
        sword.PreClick(sword)
        mobs.target = wrong
        checker.PreClick(checker)
        assert(checker.macro == "/cleartarget", "a wrong target cleared: " .. tostring(checker.macro))
    end
    -- A unit function the game refuses (an error) is no fact; a press that fails on the way is by
    -- name with the checker all the same, never the plain macro of combat.
    CheckInteractDistance = function() error("protected") end
    assert(strip.Pick("Kobold Vermin", true), "a refused range check: no error")
    CheckInteractDistance = nil
    local plates = C_NamePlate.GetNamePlates
    C_NamePlate.GetNamePlates = function() error("refused") end
    sword.aimed = nil
    sword.PreClick(sword)
    assert(
        sword.aimed == byName and strip.expect and strip.expect.skipTapped,
        "by name and checked: " .. tostring(sword.aimed)
    )
    C_NamePlate.GetNamePlates = plates
    mobs.target = nil
    -- A target already fit: kept, the skull and the ping on it (no target taken by name).
    mobs.target = { name = "Kobold Vermin" }
    sword.PreClick(sword)
    assert(sword.aimed == strip.KeepMacro() and not sword.aimed:find("targetexact"), "kept: " .. sword.aimed)
    assert(sword.aimed:find("^/stopmacro %[@target,noexists%]\n/tm 0\n/tm 8"), sword.aimed)
    mobs.target = { name = "Kobold Vermin", tapped = true }
    sword.PreClick(sword)
    assert(sword.aimed == byName, "a tagged target is not kept")
    mobs.target = nil
    -- A tagged one in sight as near as the nearest fit one (the same range, or none measured): the
    -- game could take either, so by name without the skull and the ping.
    table.insert(list, 1, tappedPlate)
    local how, sure = strip.Plan("Kobold Vermin", true)
    assert(how == "name" and not sure, "as near: by name, not sure")
    sword.PreClick(sword)
    assert(sword.aimed == strip.NameMacro("Kobold Vermin", false), "no skull nor ping: " .. sword.aimed)
    assert(not sword.aimed:find("/tm", 1, true) and not sword.aimed:find("/click", 1, true), sword.aimed)
    -- Among those in sight: the current target first (not when the checker looks for another).
    UnitIsUnit = function(a, b) return (a == "nameplate2" and b == "target") or a == b end
    assert(strip.Pick("Kobold Vermin", true) == "nameplate2", "the current target first")
    assert(strip.Pick("Kobold Vermin", true, true) == "nameplate3", "another than the target")
    UnitIsUnit = function(a, b) return a == b end
    -- The nearest to the player before the closest to the middle of the screen: within the
    -- interaction distances (10, then 28 yards), then the player's own harmful spells' ranges.
    local near = {}
    CheckInteractDistance = function(u, index) return near[u] ~= nil and near[u] <= ({ [3] = 10, [4] = 28 })[index] end
    local book =
        { { name = "Fireball", range = 35 }, { name = "Frost Nova", range = 0 }, { name = "Shoot", range = 30 } }
    GetNumSpellTabs = function() return 1 end
    GetSpellTabInfo = function() return "General", nil, 0, #book end
    GetSpellBookItemName = function(i) return book[i].name end
    IsHarmfulSpell = function() return true end
    GetSpellInfo = function(n)
        for _, sp in ipairs(book) do
            if sp.name == n then return n, nil, nil, nil, 0, sp.range end
        end
    end
    IsSpellInRange = function(spell, u)
        local r = (GetSpellInfo(spell) and select(6, GetSpellInfo(spell))) or 0
        return near[u] ~= nil and near[u] <= r and 1 or 0
    end
    fire("SPELLS_CHANGED")
    near.nameplate2 = 8
    assert(strip.Range("nameplate2") == 10 and strip.Range("nameplate3") == math.huge, "ranges measured")
    how, sure = strip.Plan("Kobold Vermin", true)
    assert(how == "name" and sure, "a fit one nearer than the tagged one: by name, sure")
    sword.PreClick(sword)
    assert(sword.aimed == byName, "then by name, the skull and the ping: " .. sword.aimed)
    near.nameplate1 = 9
    how, sure = strip.Plan("Kobold Vermin", true)
    assert(how == "name" and not sure, "a tagged one at the same range: not sure")
    -- The nearest tagged: by name and one Tab to the next enemy, the skull and the ping when it is
    -- for sure a fit one; not when another enemy is as near.
    near.nameplate1, near.nameplate2 = 8, 20
    how, sure = strip.Plan("Kobold Vermin", true)
    assert(how == "tab" and sure, "tab to the fit one")
    sword.PreClick(sword)
    local tab = strip.TabMacro("Kobold Vermin", true)
    assert(sword.aimed == tab, "tab: " .. sword.aimed)
    assert(tab:find("^/cleartarget\n/targetexact Kobold Vermin\n/targetenemy\n/cleartarget %[dead%]\n/stopmacro"), tab)
    near.nameplate5 = 20
    how, sure = strip.Plan("Kobold Vermin", true)
    assert(how == "tab" and not sure, "another enemy as near: not sure")
    sword.PreClick(sword)
    assert(sword.aimed == strip.TabMacro("Kobold Vermin", false) and not sword.aimed:find("/tm"), sword.aimed)
    near.nameplate1, near.nameplate2, near.nameplate5 = nil, 8, nil
    assert(
        strip.Pick("Kobold Vermin", true) == "nameplate2",
        "the mob next to the player, off the middle of the screen"
    )
    near.nameplate2, near.nameplate3 = 33, 29
    assert(
        strip.Range("nameplate2") == 35 and strip.Range("nameplate3") == 30,
        "spell ranges: " .. strip.Range("nameplate3")
    )
    assert(strip.Pick("Kobold Vermin", true) == "nameplate3", "within the shorter spell's range")
    near.nameplate2, near.nameplate3 = 20, 20
    assert(strip.Pick("Kobold Vermin", true) == "nameplate3", "the same range: the closest to the middle")
    CheckInteractDistance, IsSpellInRange, GetNumSpellTabs, GetSpellTabInfo = nil, nil, nil, nil
    GetSpellBookItemName, IsHarmfulSpell, GetSpellInfo = nil, nil, nil
    fire("SPELLS_CHANGED")
    -- A restricted nameplate (an instance): the game refuses to measure it; never asked.
    local restricted = Plate("nameplate9", 500, 400)
    restricted.IsForbidden = function() return true end
    restricted.GetCenter = function() error("Can't measure restricted regions") end
    mobs.nameplate9 = { name = "Kobold Vermin" }
    table.insert(list, restricted)
    assert(strip.Pick("Kobold Vermin", true), "a restricted plate skipped, no error")
    table.remove(list)
    mobs.nameplate9 = nil
    -- Every one in sight tagged: never dimmed, the press still does something (Tab), no skull nor
    -- ping; a wrong pick the checker sees is cleared.
    mobs.nameplate2.tapped, mobs.nameplate3.tapped = true, true
    strip:Aim()
    assert(sword:GetAlpha() == 1 and sword.state ~= "tapped", "all tagged: still enabled")
    sword.PreClick(sword)
    assert(sword.aimed == strip.TabMacro("Kobold Vermin", false), "all tagged: tab, no skull nor ping: " .. sword.aimed)
    mobs.target = { name = "Kobold Vermin", tapped = true }
    checker.PreClick(checker)
    assert(checker.macro == "/cleartarget", "a wrong target cleared at once: " .. tostring(checker.macro))
    sword.PreClick(sword)
    mobs.target = nil
    checker.PreClick(checker)
    assert(checker.macro == "", "no target and none fit: nothing to do")
    -- None in sight: by name all the same.
    list = {}
    strip:Aim()
    assert(sword.state == "name", "none in sight")
    sword.PreClick(sword)
    assert(sword.aimed == byName, "none in sight: by name")
    -- Turned off: a tagged mob kept.
    FG:Save("targetSkipTapped", false)
    sword.PreClick(sword)
    mobs.target = { name = "Kobold Vermin", tapped = true }
    checker.PreClick(checker)
    assert(checker.macro == "", "a tagged mob kept when not asked")
    mobs.target = nil
    FG:Save("targetSkipTapped", nil)
    -- An NPC to talk to, out of reach: the target is cleared before looking for it (the last
    -- step's NPC never stays targeted), and the checker clears any other NPC that got targeted.
    local talk = strip.CheckedMacro({ kind = "talk", name = "Marshal McBride" })
    assert(talk:find("^/cleartarget\n/targetexact Marshal McBride\n/click PWStripCheck"), talk)
    strip.expect = { name = "Marshal McBride", kind = "talk" }
    mobs.target = { name = "Deputy Willem", friend = true }
    checker.PreClick(checker)
    assert(checker.macro == "/cleartarget", "the last step's NPC cleared: " .. tostring(checker.macro))
    mobs.target = nil
    -- In combat nothing changes; at its start the buttons go back to their macros by name.
    local before = sword.aimed
    InCombatLockdown = function() return true end
    sword.PreClick(sword)
    assert(sword.aimed == before, "no change in combat")
    InCombatLockdown = function() return false end
    fire("PLAYER_REGEN_DISABLED")
    assert(sword.aimed == strip.actions[1].macro and checker.macro == "", "by name in combat, the checker emptied")
    -- Its step done during a fight: the button is locked, so it shows done (dimmed, a check),
    -- then leaves once the fight is over (as PLAYER_REGEN_ENABLED does).
    local steps = strip.steps
    InCombatLockdown = function() return true end
    strip:SetSteps({})
    assert(strip.IsStale(sword) and sword:GetAlpha() < 0.5, "done in combat: dimmed")
    assert(sword:IsShown() and rawget(sword, "action"), "still there while the fight lasts")
    InCombatLockdown = function() return false end
    strip:SetSteps(strip.steps)
    assert(not sword:IsShown() and not rawget(sword, "action") and not strip.IsStale(sword), "gone after the fight")
    -- Nothing left to show: the strip hides, and its buttons are emptied (keys still click them).
    FG:Save("toolstripTrash", false)
    strip:SetSteps(steps)
    strip:SetSteps({})
    assert(not rawget(sword, "action") and not sword:IsShown(), "hidden strip: buttons emptied")
    FG:Save("toolstripTrash", nil)
    strip:SetSteps(steps)
    assert(sword:IsShown() and not strip.IsStale(sword) and sword:GetAlpha() == 1, "back, not marked")
    C_NamePlate, UnitName, UnitIsDead, UnitIsTapDenied = saved.plates, saved.name, saved.dead, saved.tapped
    UnitCanAttack, UnitExists, UnitIsUnit = saved.attack, saved.exists, saved.unit
    Press("next")
end
print("aiming ok")

-- Talent plan: the next talent follows the class plan (mage: Improved Frostbolt x5, then
-- Elemental Precision).
local frostbolt = 2
GetNumTalentTabs = function() return 3 end
GetNumTalents = function(tab) return tab == 3 and 2 or 0 end
GetTalentInfo = function(tab, i)
    if i == 1 then return "Improved Frostbolt", nil, 1, 2, frostbolt, 5 end
    return "Elemental Precision", nil, 1, 3, 0, 3
end
assert(FG.Talents:Next().name == "Improved Frostbolt", "next talent: Improved Frostbolt")
frostbolt = 5
assert(FG.Talents:Next().name == "Elemental Precision", "next talent after 5/5: Elemental Precision")
print("talents ok")

-- Leveling time against the plan.
playerLevel = 3
FG.Routes["timing-test"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 1,
    toLevel = 60,
    time = 1000,
    levels = { [2] = 100, [3] = 300 },
    steps = {
        { k = "accept", t = "Accept", q = 7201, lvl = 3 },
    },
}
useRoute("timing-test")
FG.Guide:State().levelTimes = { [3] = 240 }
assert(FG.Timing:Short():find("1 min", 1, true), "timing ahead of plan: " .. FG.Timing:Short())
print("timing ok")

-- Flight master: the current fly step's destination is taken.
local taken
Enum = Enum or {}
Enum.FlightPathState = { Current = 0, Reachable = 1, Unreachable = 2 }
GetTaxiMapID = function() return 1415 end
C_TaxiMap = {
    GetAllTaxiNodes = function()
        return { { nodeID = 2, slotIndex = 7, state = 1 }, { nodeID = 6, slotIndex = 3, state = 1 } }
    end,
}
NumTaxiNodes = function() return 7 end
TaxiNodeGetType = function(slot) return (slot == 3 or slot == 7) and "REACHABLE" or "NONE" end
TakeTaxiNode = function(slot) taken = slot end
FG.Routes["fly-test"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 1,
    toLevel = 60,
    time = 1,
    steps = {
        { k = "fly", t = "Fly to Ironforge", e = "taxi", id = 6, n = "Ironforge", lvl = 3 },
    },
}
FG.Routes["missed-flight-test"] = {
    steps = {
        { k = "fly", t = "Fly to Ironforge", e = "taxi", id = 6, n = "Ironforge" },
        { k = "accept", t = "Accept the next quest", q = 98701 },
    },
}
useRoute("missed-flight-test")
assert(FG.Guide:CurrentStep() == 2 and not FG.Taxi.Wanted(), "continue to the next quest over land")
useRoute("fly-test")
assert(FG.Guide:CurrentStep() == 2 and not FG.Taxi.Wanted(), "unconfirmed flight skipped")
fire("TAXIMAP_OPENED")
FG.Guide:Resync()
assert(FG.Guide:CurrentStep() == 1, "confirmed flight available on resync")
for _, f in ipairs(frames) do
    if f.events.TAXIMAP_OPENED and f.OnEvent then f:OnEvent("TAXIMAP_OPENED") end
end
assert(taken == 3, "flight to the step's node taken")
print("auto fly ok")

-- The flight map's arrow (Taxi.lua): over the destination of the guide's fly step, found by
-- its flight point, or by its name where the client lists none; none where it cannot be flown to.
do
    local Taxi = FG.Taxi
    local step = FG.Guide:Route().steps[1]
    assert(Taxi.Wanted() == step, "the flight the guide asks for")
    local slot, reachable = Taxi.Slot(step)
    assert(slot == 3 and reachable, "the destination's button, by its flight point")
    TaxiButton3 = CreateFrame("Button", "TaxiButton3")
    Taxi.open = true
    assert(Taxi:Show() == TaxiButton3 and Taxi.arrow:IsShown(), "the arrow over the destination")
    -- It bobs along a sine: after one whole bob it is back where it began, nothing to jump from.
    local bob = Taxi.arrow:GetScript("OnUpdate")
    bob(Taxi.arrow, 0.225)
    assert(Taxi.arrow.clock == 0.225, "the bob follows the time")
    bob(Taxi.arrow, 0.9)
    assert(math.abs(Taxi.arrow.clock - 0.225) < 1e-9, "one bob on, it is where it was")
    FG:Save("taxiArrow", false)
    assert(Taxi:Show() == nil and not Taxi.arrow:IsShown(), "no arrow with its setting off")
    FG:Save("taxiArrow", nil)
    -- A client that lists no flight points: by name, without the zone.
    local realNodes = C_TaxiMap.GetAllTaxiNodes
    local realCount, realType = NumTaxiNodes, TaxiNodeGetType
    C_TaxiMap.GetAllTaxiNodes = function() return {} end
    NumTaxiNodes = function() return 4 end
    TaxiNodeName = function(i) return i == 3 and "Ironforge, Dun Morogh" or "Elsewhere, Far Away" end
    TaxiNodeGetType = function() return "REACHABLE" end
    assert(Taxi.Slot(step) == 3, "by its name")
    -- Not learned yet: no arrow, said once in the chat.
    TaxiNodeGetType = function() return "DISTANT" end
    local said = {}
    local realPrint = FG.Print
    FG.Print = function(_, fmt, ...) said[#said + 1] = string.format(fmt, ...) end
    assert(Taxi:Show() == nil and Taxi:Show() == nil and not Taxi.arrow:IsShown(), "no arrow where one cannot fly")
    assert(#said == 1 and said[1]:find("Ironforge", 1, true), "said once: " .. tostring(said[1]))
    -- The map closed (the flight taken): nothing shown, nothing said.
    Taxi.open, Taxi.told = false, nil
    assert(Taxi:Show() == nil and #said == 1, "nothing once the map has closed")
    FG.Print = realPrint
    C_TaxiMap.GetAllTaxiNodes = realNodes
    NumTaxiNodes, TaxiNodeName, TaxiNodeGetType, TaxiButton3 = realCount, nil, realType, nil
    print("flight map arrow ok")
end

-- Two flights in a row: taking off on the first does not do the second; it waits for its own
-- take-off.
do
    local up, savedTaxi = false, UnitOnTaxi
    UnitOnTaxi = function() return up end
    FG.Routes["fly-two"] = {
        race = 7,
        class = 8,
        faction = "Alliance",
        fromLevel = 1,
        toLevel = 60,
        time = 1,
        steps = {
            { k = "fly", t = "Fly to Ironforge", e = "taxi", id = 6, n = "Ironforge", lvl = 3 },
            { k = "fly", t = "Fly to Stormwind", e = "taxi", id = 2, n = "Stormwind", lvl = 3 },
        },
    }
    useRoute("fly-two")
    FG.Guide:Advance()
    assert(char.guide.step == 1, "no flight yet: step " .. char.guide.step)
    up = true
    FG.Guide:Advance()
    FG.Guide:Advance()
    assert(char.guide.step == 2, "first flight taken, the second waits: step " .. char.guide.step)
    up = false
    FG.Guide:Advance()
    assert(char.guide.step == 2, "landed: the second still waits, step " .. char.guide.step)
    up = true
    FG.Guide:Advance()
    assert(char.guide.step == 3, "second flight taken: step " .. char.guide.step)
    UnitOnTaxi = savedTaxi
    useRoute("fly-test")
    print("two flights ok")
end

-- A kill-and-loot note (`hv`): done once the item is in the bags, not before.
do
    FG.Routes["loot-note-test"] = {
        race = 7,
        class = 8,
        faction = "Horde",
        fromLevel = 1,
        toLevel = 60,
        time = 1,
        steps = { { k = "note", t = "Kill Samuel Fipps and loot his remains", hv = 16333, lvl = 4 } },
    }
    useRoute("loot-note-test")
    local step = FG.Guide:Route().steps[1]
    assert(not FG.Guide:IsDone(step, 1), "loot note: not done without the item")
    bags[16333] = 1
    assert(FG.Guide:IsDone(step, 1), "loot note: done once the item is in the bags")
    bags[16333] = nil
    -- With the quest the item is used for (`hq`), the note stays done once the item is used up.
    FG.Routes["loot-note-test"].steps[1].hq = 6395
    FG.Routes["loot-note-test"].steps[2] = { k = "note", t = "Bury the remains", lvl = 4 }
    assert(not FG.Guide:IsDone(step, 1), "loot note: not done without the item or the quest")
    local objectives, isComplete = C_QuestLog.GetQuestObjectives, C_QuestLog.IsComplete
    local fulfilled = false
    C_QuestLog.GetQuestObjectives = function(q)
        if q ~= 6395 then return objectives(q) end
        local n = fulfilled and 1 or 0
        return { { text = "Samuel's Remains: " .. n .. "/1", numFulfilled = n, numRequired = 1, finished = fulfilled } }
    end
    C_QuestLog.IsComplete = function(q)
        if q == 6395 then return fulfilled end
        return isComplete(q)
    end
    -- On the quest at 0/1 without the item (taken before the kill): not done.
    onQuest[6395] = true
    assert(not FG.Guide:IsDone(step, 1), "loot note: not done on the quest at 0/1")
    -- The item looted: the guide moves on by itself.
    useRoute("loot-note-test")
    assert(FG.Guide:CurrentStep() == 1, "loot note: stops at the note")
    bags[16333] = 1
    FG.Guide:Advance()
    assert(FG.Guide:CurrentStep() == 2, "loot note: moves on once looted: " .. FG.Guide:CurrentStep())
    bags[16333] = nil
    -- The item used up, the objective fulfilled: done.
    fulfilled = true
    assert(FG.Guide:IsDone(step, 1), "loot note: done once the objective is fulfilled")
    fulfilled = false
    C_QuestLog.GetQuestObjectives, C_QuestLog.IsComplete = objectives, isComplete
    onQuest[6395] = nil
    completed[6395] = true
    assert(FG.Guide:IsDone(step, 1), "loot note: done once the quest is turned in")
    completed[6395] = nil
    -- A report objective whose log text does not hold the NPC's name: done by its index.
    do
        local step2 = { k = "objective", q = 99141, o = 1, n = "Deathguard Dillinger", e = "npc", id = 1496 }
        FG.Routes["loot-note-test"].steps[3] = step2
        C_QuestLog.GetQuestObjectives = function(q)
            if q ~= 99141 then return objectives(q) end
            return {
                { text = "Report from the guard", numFulfilled = 1, numRequired = 1, finished = true },
                { text = "Report from the second", numFulfilled = 0, numRequired = 1, finished = false },
            }
        end
        onQuest[99141] = true
        assert(FG.Guide:IsDone(step2, 3), "report objective: done by its index when the names differ")
        step2.o = 2
        assert(not FG.Guide:IsDone(step2, 3), "report objective: still pending when its own is unfinished")
        onQuest[99141] = nil
        C_QuestLog.GetQuestObjectives = objectives
    end
end

-- The kill-and-loot notes of the built-in guides, as the builder wrote them: done once the item is
-- in the bags, and still done once the quest it is for is turned in.
do
    local notes = {
        { "Desolace3436", "Flayed Demon Skin", 20310, 1480 },
        { "TheBarrensStonetalonMountainsAshenvale2428", "Etched Phial", 5867, 1195 },
        { "DesolaceShendralas4343", "Tattered Journal", 260347, 93644 },
        { "WesternEasternPlaguelands5658", "Dalson Cabinet Key", 12739, 5060 },
        -- The Flame in a Bottle (12814), not the Scourge Banner (12807) the accept itself hands out.
        { "WesternEasternPlaguelands5658", "Flame in a Bottle", 12814, 5096 },
        { "WesternPlaguelands", "Flame in a Bottle", 12814, 5096 },
    }
    local register = FG.Builtin.Register
    for _, n in ipairs(notes) do
        local def
        FG.Builtin.Register = function(d) def = d end
        assert(loadfile("addon/Pathwright_Guide/Builtin/" .. n[1] .. ".lua"))()
        FG.Builtin.Register = register
        local found
        for _, st in ipairs(def.steps) do
            if st.k == "note" and st.t:find(n[2], 1, true) then found = st end
        end
        assert(found and found.hv == n[3] and found.hq == n[4], n[1] .. ": the note carries hv and hq")
        FG.Routes["builtin-loot-test"] = {
            race = 7,
            class = 8,
            faction = "Horde",
            fromLevel = 1,
            toLevel = 60,
            time = 1,
            steps = { found },
        }
        useRoute("builtin-loot-test")
        assert(not FG.Guide:IsDone(found, 1), n[1] .. ": not done without the item")
        bags[n[3]] = 1
        assert(FG.Guide:IsDone(found, 1), n[1] .. ": done with the item in the bags")
        bags[n[3]] = nil
        completed[n[4]] = true
        assert(FG.Guide:IsDone(found, 1), n[1] .. ": still done once the quest is turned in")
        completed[n[4]] = nil
    end
end

-- Duskwood (42-42): Ongeku (1373, carried from the leveling chain) has its own objective step in the
-- Swamp, before the Shadow Panthers. It passes by itself for a player without the quest, and the
-- hand-in to Uthek stops no one: a player without the quest passes it, and its tip does not claim
-- the shard is in the bags.
do
    local def
    local register = FG.Builtin.Register
    FG.Builtin.Register = function(d) def = d end
    assert(loadfile("addon/Pathwright_Guide/Builtin/Duskwood4242.lua"))()
    FG.Builtin.Register = register
    local kill, panther, turnin
    for i, st in ipairs(def.steps) do
        if st.k == "objective" and st.q == 1373 then kill = i end
        if st.k == "objective" and st.q == 1383 and st.o == 1 then panther = i end
        if st.k == "turnin" and st.q == 1373 then turnin = i end
    end
    assert(kill and panther and kill < panther, "Duskwood: the Ongeku step comes before the Shadow Panthers")
    assert(
        turnin and not def.steps[turnin].nt[1].t:find("already in your bags", 1, true),
        "Duskwood: honest hand-in tip"
    )
    FG.Routes["builtin-duskwood-test"] = {
        race = 7,
        class = 8,
        faction = "Horde",
        fromLevel = 1,
        toLevel = 60,
        time = 1,
        builtin = true,
        steps = def.steps,
    }
    useRoute("builtin-duskwood-test")
    assert(FG.Guide:IsDone(def.steps[kill], kill), "Duskwood: no Ongeku step without the quest")
    assert(FG.Guide:IsDone(def.steps[turnin], turnin), "Duskwood: no hand-in without the quest")
    onQuest[1373] = true
    assert(not FG.Guide:IsDone(def.steps[kill], kill), "Duskwood: Ongeku step shown with the quest in the log")
    onQuest[1373] = nil
end

-- Hearth steps: passed when the hearthstone is on a long cooldown, kept when it is ready or
-- nearly so.
do
    local cd, saved = { 0, 0 }, C_Container
    C_Container = { GetItemCooldown = function() return cd[1], cd[2], 1 end }
    FG.Routes["hearth-test"] = {
        race = 7,
        class = 8,
        faction = "Alliance",
        fromLevel = 1,
        toLevel = 60,
        time = 1,
        steps = {
            { k = "hearth", t = "Use your hearthstone", lvl = 3 },
            { k = "note", t = "Cooldown check item,6948,>0,1. Hearth to Everlook", lvl = 3 },
        },
    }
    local function probe(start, duration)
        cd = { start, duration }
        useRoute("hearth-test")
        local steps = FG.Guide:Route().steps
        return (FG.Guide:IsDone(steps[1], 1)) and true or false, (FG.Guide:IsDone(steps[2], 2)) and true or false
    end
    local a, b = probe(0, 0)
    assert(not a and not b, "hearthstone ready: steps stay")
    local function hearthButton(host)
        for _, f in ipairs(frames) do
            if f:GetParent() == host and f:IsShown() and f:GetAttribute("item1") == "item:6948" then return f end
        end
    end
    local mode = FG:Get("guideMode")
    for _, look in ipairs({ "full", "minimal" }) do
        FG:Save("guideMode", look)
        FG.Guide:Go(1)
        local host = FG.Guide:UI():Frame()
        local button = assert(hearthButton(host), look .. ": active hearth icon is clickable")
        assert(button.index == 1 and button:GetAttribute("type1") == "item", "left click uses the Hearthstone")
        assert(
            button:GetAttribute("type2") == nil and button.combatDriver == "[combat] hide; ready",
            "only left click uses it"
        )
        FG.Guide:Go(2)
        assert(not hearthButton(host), "no Hearthstone action on a reused row")
    end
    FG:Save("guideMode", mode)
    a, b = probe(GetTime() - 120, 3600)
    assert(a and b, "long cooldown: steps passed")
    a, b = probe(GetTime() - 3500, 3600)
    assert(not a and not b, "nearly ready: steps stay")
    -- Long cooldown, Astral Recall known and ready: the step stays.
    local savedSpell, savedKnown = C_Spell, IsPlayerSpell
    C_Spell = { GetSpellCooldown = function() return { startTime = 0, duration = 0 } end }
    IsPlayerSpell = function(id) return id == 556 end
    a, b = probe(GetTime() - 120, 3600)
    assert(not a and not b, "astral recall ready: steps stay")
    C_Spell, IsPlayerSpell = savedSpell, savedKnown
    -- Cooldown just started with the player at the step: played, not passed.
    FG.Routes["hearth-test"].steps[1].m, FG.Routes["hearth-test"].steps[1].x, FG.Routes["hearth-test"].steps[1].y =
        1426, 30.1, 71.3
    cd = { GetTime() - 5, 3600 }
    useRoute("hearth-test")
    local done, passed = FG.Guide:IsDone(FG.Guide:Route().steps[1], 1)
    assert(done and not passed, "hearth just used and arrived: done and played")
    FG.Routes["hearth-test"].steps[1].m, FG.Routes["hearth-test"].steps[1].x, FG.Routes["hearth-test"].steps[1].y =
        nil, nil, nil
    -- Cooldown just started, player not at the step: neither done nor passed; past the window: passed.
    a, b = probe(GetTime() - 5, 3600)
    assert(not a and not b, "hearth just used, not arrived: neither done nor passed")
    local steps1 = FG.Guide:Route().steps
    local d1, p1 = FG.Guide:IsDone(steps1[1], 1)
    assert(not d1 and not p1, "hearth just used, not arrived: not done, not passed")
    a, b = probe(GetTime() - 120, 3600)
    assert(a and b, "cooldown past the just-used window: passed")
    -- Astral Recall on a client with only the global GetSpellCooldown, on its global cooldown: ready.
    local savedSpell2, savedKnown2, savedGlobal = C_Spell, IsPlayerSpell, GetSpellCooldown
    C_Spell = nil
    IsPlayerSpell = function(id) return id == 556 end
    GetSpellCooldown = function() return GetTime() - 1, 1.5 end
    a, b = probe(GetTime() - 120, 3600)
    assert(not a and not b, "global GetSpellCooldown, recall on global cooldown: steps stay")
    C_Spell, IsPlayerSpell, GetSpellCooldown = savedSpell2, savedKnown2, savedGlobal
    C_Container = {}
    a, b = probe(0, 0)
    assert(not a and not b, "no hearthstone info: no error, steps stay")
    C_Container = saved
    useRoute("fly-test")
    print("hearth cooldown ok")
end

-- Teleport: done once the character is there (around the city's class trainer).
FG.Routes["teleport-test"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 1,
    toLevel = 60,
    time = 1,
    steps = {
        { k = "teleport", t = "Teleport to Ironforge", m = 1426, x = 80, y = 20, lvl = 20 },
        { k = "teleport", t = "Teleport to Ironforge", m = 1426, x = 30.1, y = 71.3, lvl = 20 },
        { k = "grind", t = "Grind", lvl = 60 },
    },
}
useRoute("teleport-test")
fire("QUEST_LOG_UPDATE")
runTimers()
assert(char.guide.step == 1, "far from it: not there yet, step " .. char.guide.step)
char.guide.step = 2
fire("QUEST_LOG_UPDATE")
runTimers()
assert(char.guide.step == 3, "arrived, step " .. char.guide.step)
print("teleport ok")

-- Built-in guides (Builtin\*.lua): the character's variant of each, with its steps only; a "goto"
-- step done once there, a "note" once marked.
do
    local routes, info = FG.Routes, FG.Import.info
    FG.Builtin.Register({
        name = "builtin-test",
        origin = "test",
        fromLevel = 1,
        toLevel = 60,
        locale = "enUS",
        version = 1,
        format = 2,
        created = 1,
        variants = { { race = 1, class = 1, faction = "Alliance" }, { race = 7, class = 8, faction = "Alliance" } },
        steps = {
            { k = "goto", t = "Here", m = 1426, x = 30.1, y = 71.3, lvl = 20 },
            { k = "note", t = "Humans only", only = { 1 }, lvl = 20 },
            { k = "note", t = "Read this", only = { 2 }, lvl = 20 },
            { k = "goto", t = "Far away", m = 1426, x = 80, y = 20, r = 15, lvl = 20 },
            { k = "grind", t = "Grind", lvl = 60 },
        },
    })
    FG.Import:Apply()
    -- The guides the tests before put in FG.Routes themselves.
    for name, r in pairs(routes) do
        FG.Routes[name] = FG.Routes[name] or r
    end
    local r = FG.Routes["builtin-test"]
    assert(r and r.builtin and r.race == 7 and r.class == 8 and #r.steps == 4, "the gnome mage's variant")
    assert(r.steps[2].t == "Read this" and r.steps[2].only == nil, "its own steps only")
    assert(FG.Import.info["builtin-test"].source == "builtin", "a built-in guide")
    local listed
    for _, g in ipairs(FG.Import:List()) do
        if g.name == "builtin-test" then listed = g end
    end
    assert(listed and listed.fits and listed.source == "builtin", "listed for the character")
    -- Tabs: the guide followed is one; following another opens a tab beside it.
    local before = FG.Guide:RouteName()
    char.guide.tabs = nil -- the guides of the tests before
    FG.Guide:Refresh()
    assert(FG.Guide:Tabs()[1] == before, "the guide followed has a tab")
    useRoute("builtin-test")
    local tabs = FG.Guide:Tabs()
    assert(#tabs == 2 and tabs[1] == before and tabs[2] == "builtin-test", "a second tab")
    -- The guide browser: the guides by source, one picked and opened.
    FG.GuideBrowser:Toggle()
    assert(FG.GuideBrowser:IsShown(), "the browser opens")
    FG.GuideBrowser.picked = "builtin-test"
    FG.GuideBrowser:Fill()
    assert(FG.GuideBrowser.picked == "builtin-test", "the current guide's section opens first")
    FG.GuideBrowser:Toggle()
    assert(not FG.GuideBrowser:IsShown(), "and closes")
    fire("QUEST_LOG_UPDATE")
    runTimers()
    assert(char.guide.step == 2, "there; the note waits, step " .. char.guide.step)
    FG.Guide:ToggleSkip(2)
    fire("QUEST_LOG_UPDATE")
    runTimers()
    assert(char.guide.step == 3, "the note marked; far from the next place, step " .. char.guide.step)
    -- Back to the first tab and again: each guide where it was left.
    FG.Guide:Choose(before)
    FG.Guide:Choose("builtin-test")
    assert(char.guide.step == 3, "progress kept per tab, step " .. char.guide.step)
    -- Closing the tab followed follows the one beside it.
    FG.Guide:CloseTab("builtin-test")
    assert(FG.Guide:RouteName() == before and #FG.Guide:Tabs() == 1, "tab closed")
    -- A finished guide naming the one after it: that one opens in a tab, once.
    FG.Builtin.Register({
        name = "builtin-first",
        next = "builtin-test",
        variants = { { race = 7, class = 8, faction = "Alliance" } },
        steps = { { k = "note", t = "Read this", lvl = 1 } },
    })
    FG.Import:Apply()
    for name, r in pairs(routes) do
        FG.Routes[name] = FG.Routes[name] or r
    end
    assert(FG.Routes["builtin-first"].next == "builtin-test", "next passed on")
    FG.Guide:Choose("builtin-first")
    FG.Guide:ToggleSkip(1)
    fire("QUEST_LOG_UPDATE")
    runTimers()
    assert(FG.Guide:RouteName() == "builtin-test", "the next guide opened: " .. tostring(FG.Guide:RouteName()))
    FG.Guide:Choose("builtin-first")
    assert(FG.Guide:RouteName() == "builtin-first", "back to the finished guide, it stays")
    FG.Guide:CloseTab("builtin-first")
    table.remove(FG.Builtin.defs)
    -- A guide made for other characters: offered with the variant closest to this one.
    FG.Builtin.Register({
        name = "builtin-other",
        variants = { { race = 2, class = 1, faction = "Horde" }, { race = 1, class = 8, faction = "Alliance" } },
        steps = { { k = "note", t = "Hi", lvl = 1 } },
    })
    FG.Import:Apply()
    local other = FG.Routes["builtin-other"]
    assert(other and other.race == 1 and other.class == 8 and not FG.Import.Fits(other), "closest variant offered")
    -- A guide whose steps plan no level (RestedXP's dungeon quests): it opens, the card shows no
    -- planned level and later levels are marked against the character's.
    FG.Builtin.Register({
        name = "builtin-nolevel",
        variants = { { race = 7, class = 8, faction = "Alliance" } },
        steps = {
            { k = "note", t = "No level" },
            { k = "note", t = "No level either" },
            { k = "note", t = "Far ahead", lvl = 59 },
        },
    })
    FG.Import:Apply()
    for name, r in pairs(routes) do
        FG.Routes[name] = FG.Routes[name] or r
    end
    FG.Guide:Choose("builtin-nolevel")
    assert(FG.Guide:RouteName() == "builtin-nolevel", "the guide without levels opens")
    local planned = FG.Card:Frame().planned:GetText() or ""
    assert(not planned:find("planned"), "no planned level on the card: " .. planned)
    local markers = 0
    for _, v in ipairs(FG.Guide.view.next) do
        if v.marker == 59 then markers = markers + 1 end
    end
    assert(markers == 1, "a later level marked: " .. markers)
    FG.Guide:CloseTab("builtin-nolevel")
    table.remove(FG.Builtin.defs)
    -- A guide both factions play: the next guide of the variant's faction.
    FG.Builtin.Register({
        name = "builtin-both",
        next = { Horde = "builtin-horde", Alliance = "builtin-alliance" },
        variants = { { race = 7, class = 8, faction = "Alliance" }, { race = 2, class = 1, faction = "Horde" } },
        steps = { { k = "note", t = "Hi", lvl = 1 } },
    })
    local def = FG.Builtin.defs[#FG.Builtin.defs]
    assert(FG.Builtin.Expand(def, 1).next == "builtin-alliance", "Alliance next")
    assert(FG.Builtin.Expand(def, 2).next == "builtin-horde", "Horde next")
    table.remove(FG.Builtin.defs)
    table.remove(FG.Builtin.defs)
    table.remove(FG.Builtin.defs)
    FG.Routes, FG.Import.info = routes, info
    -- The walks: one for every variant (`wp`), another for some (`wv`), none for some.
    local walks = {
        variants = {
            { race = 2, class = 1, faction = "Horde" },
            { race = 2, class = 3, faction = "Horde" },
            { race = 8, class = 5, faction = "Horde" },
        },
        steps = {
            { k = "goto", t = "Shared", m = 1411, x = 40, y = 60, lvl = 1, wp = { 1, 2, 3, 4 } },
            {
                k = "goto",
                t = "Per variant",
                m = 1411,
                x = 45,
                y = 65,
                lvl = 1,
                wp = { 5, 6 },
                wv = { { { 2 }, { 7, 8, 9, 10 } }, { { 3 }, {} } },
            },
            {
                k = "goto",
                t = "Some",
                m = 1411,
                x = 50,
                y = 70,
                lvl = 1,
                only = { 1, 3 },
                wv = { { { 3 }, { 11, 12 } } },
            },
            { k = "note", t = "None", lvl = 1 },
        },
    }
    local function wp(index, n)
        local s = FG.Builtin.Expand(walks, index).steps[n]
        assert(s.wv == nil and s.only == nil, "no wv nor only in the route")
        return s.wp and table.concat(s.wp, ",") or "none"
    end
    assert(wp(1, 1) == "1,2,3,4" and wp(2, 1) == "1,2,3,4" and wp(3, 1) == "1,2,3,4", "a walk for all")
    assert(wp(1, 2) == "5,6" and wp(2, 2) == "7,8,9,10" and wp(3, 2) == "none", "a walk per variant")
    assert(
        wp(1, 3) == "none" and wp(2, 3) == "none" and #FG.Builtin.Expand(walks, 2).steps == 3,
        "variant 2: no step 3"
    )
    assert(wp(3, 3) == "11,12" and wp(3, 4) == "none", "the variant's own walk, none")
    assert(walks.steps[2].wp[1] == 5 and walks.steps[2].wv, "the def unchanged")
    print("builtin ok")
end

-- The guides shipped (Builtin\*.lua): each one registers, and each of its variants is a route
-- whose steps are of a kind the guide knows, with a place, and hand in only quests taken before.
-- None sends the player into a dungeon (GitHub #166): no step of a quest done inside one.
do
    local before = #FG.Builtin.defs
    local list = io.popen("ls addon/Pathwright_Guide/Builtin")
    for name in list:lines() do
        if name:match("%.lua$") then assert(loadfile("addon/Pathwright_Guide/Builtin/" .. name))() end
    end
    list:close()
    local kinds = {
        accept = true,
        turnin = true,
        objective = true,
        train = true,
        sell = true,
        bind = true,
        grind = true,
        note = true,
        ["goto"] = true,
        flight_master = true,
        fly = true,
        hearth = true,
        dungeon = true,
    }
    -- Quests done inside dungeons that the guides used to offer as optional steps: Zul'Farrak,
    -- Razorfen Downs, Uldaman, Blackrock Depths, Gnomeregan, Alcaz Prison and Stratholme.
    local inDungeon = {}
    for _, q in ipairs({ 2865, 3042, 3523, 2278, 3981, 2951, 95309, 95454, 96369, 96335, 96332, 96334 }) do
        inDungeon[q] = true
    end
    inDungeon[95483], inDungeon[5251], inDungeon[5262] = true, true, true
    -- Walks (guide_build.py): every guide has some.
    local wantWalks = true
    local count, walked = 0, 0
    for i = before + 1, #FG.Builtin.defs do
        local def = FG.Builtin.defs[i]
        local walks = 0
        for v = 1, #def.variants do
            local r = FG.Builtin.Expand(def, v)
            assert(r.race and r.class and r.faction and #r.steps > 0, def.name .. ": variant " .. v)
            local taken = {}
            for _, q in ipairs(def.carry or {}) do
                taken[q] = true
            end
            for n, s in ipairs(r.steps) do
                local where = def.name .. " variant " .. v .. " step " .. n
                assert(kinds[s.k], where .. ": kind " .. tostring(s.k))
                -- A dungeon guide is where they belong; only it goes into a dungeon.
                -- A class quest guide follows its chains into dungeons too.
                local goesIn = def.dungeon or def.classQuests
                assert(
                    goesIn or not (s.q and inDungeon[s.q]),
                    where .. ": quest " .. tostring(s.q) .. " is done in a dungeon"
                )
                assert(goesIn or (s.k ~= "dungeon" and not s.di), where .. ": a dungeon outside a dungeon guide")
                if s.di then
                    local e = n
                    while r.steps[e].di do
                        e = e - 1
                    end
                    assert(r.steps[e].k == "dungeon", where .. ": inside no dungeon")
                end
                assert(s.t and s.lvl, where .. ": text and level")
                assert(s.k == "grind" or s.k == "note" or (s.m and s.x and s.y), where .. ": place")
                assert(s.wv == nil, where .. ": wv resolved")
                if s.wp then
                    assert(#s.wp >= 2 and #s.wp % 2 == 0 and not s.bg, where .. ": walk")
                    walks = walks + 1
                end
                if s.k == "accept" then taken[s.q] = true end
                -- An item to buy at the auction house may come before its quest is taken.
                if s.k == "turnin" or (s.k == "objective" and not s.by) then
                    assert(taken[s.q], where .. ": quest not taken")
                end
            end
            count = count + 1
        end
        -- A dungeon guide may go from city to city to the entrance, with nothing to walk between.
        assert(walks > 0 or not wantWalks or def.dungeon, def.name .. ": no walk")
        if walks > 0 then walked = walked + 1 end
    end
    for _ = before + 1, #FG.Builtin.defs do
        table.remove(FG.Builtin.defs)
    end
    print("shipped guides ok: " .. count .. " routes, " .. walked .. " guides with walks")
end

-- Quest stats (Stats.lua): a quest's time runs from the fight of its first kill to its last
-- count, only in its area, each kill's time going to its own quest; how each unit of an item
-- was got; the score worked out from a record's facts; sealed records shared with friends.
do
    local S = FG.Stats
    local realWhere, realFacts = S.where, S.ItemFacts
    local realData = FG.StatsData
    FG.StatsData = { escort = "|950|", quests = { [901] = "500;1;5", [902] = "0;1;" } }
    S.dataCache = {}
    local clockNow, wallNow, at = 1000, 1800000000, { 0, 100, 100 }
    S.clock, S.now = function() return clockNow end, function() return wallNow end
    S.where = function() return at[1], at[2], at[3] end
    S.ItemFacts = function(name) return name == "Bear Ass" and 4002 or nil, false end
    local realLevel = playerLevel
    playerLevel = 10
    local quests = S:Quests()
    for id in pairs(quests) do
        quests[id] = nil
    end
    local spare = S:Spare()
    for id in pairs(spare) do
        spare[id] = nil
    end
    local function Log(kills, claws, more)
        local log = {
            [900] = {
                level = 10,
                { have = kills, need = 3, type = "monster", text = "Kobold slain: " .. kills .. "/3" },
            },
            [901] = { level = 10, { have = claws, need = 2, type = "item", text = "Wolf Claw: " .. claws .. "/2" } },
        }
        for id, entry in pairs(more or {}) do
            log[id] = entry
        end
        return log
    end
    S:Apply(Log(0, 0), true)
    S:Tick()
    assert(_G.next(quests) == nil, "nothing under way yet")
    -- The clock starts with the fight of the first kill.
    S:Fight(true, 77)
    clockNow = clockNow + 8
    S:Kill(77, "kobold-1")
    S:Fight(false)
    S:Apply(Log(1, 0))
    local rec = quests[900]
    assert(rec and rec.v == 2 and rec.s == wallNow and rec.t == 8, "the first kill's fight is its time")
    assert(rec.mobs and rec.mobs[77], "the mob its objective counts is remembered")
    clockNow = clockNow + 5
    S:Tick()
    assert(rec.t == 8 and S.pend[900] == 5, "in its area: waiting for its next count")
    S:Apply(Log(2, 0))
    assert(rec.t == 13 and S.pend[900] == nil, "the count takes the time since the last one")
    at = { 0, 2000, 2000 } -- a hearth to town
    clockNow = clockNow + 5
    S:Tick()
    assert(S.pend[900] == nil, "away from its area: not counted")
    clockNow = clockNow + 3600 -- logged out
    at = { 0, 120, 90 }
    S:Tick()
    assert(S.pend[900] == 10, "a long gap counts 10 s at most")
    -- An item quest starts at the first kill of a mob that drops its item, not at its first drop;
    -- the time waiting goes to the quest of that kill, not to the kobolds'.
    S:Fight(true, 5)
    clockNow = clockNow + 6
    S:Kill(5, "wolf-1")
    S:Fight(false)
    local wolf = quests[901]
    assert(wolf and wolf.s == wallNow and wolf.t == 6 and wolf.ki == 1, "started by the kill of a mob that drops it")
    assert(S.pend[900] == nil, "the time before a kill is its quest's alone")
    -- Loot: the units dropped, the mobs killed (a kill and its corpse are one), what no quest
    -- wants kept as looted.
    S:Loot({
        { npc = 5, guid = "wolf-1", items = { ["wolf claw"] = 1 }, ids = { ["wolf claw"] = 4001 } },
        { npc = 5, guid = "wolf-2", items = {} },
        { npc = 7, guid = "bear-1", items = { ["bear ass"] = 2 }, ids = { ["bear ass"] = 4002 } },
    })
    assert(wolf.ki == 2 and wolf.dr == 1 and wolf.got["wolf claw"] == 1, "kills and drops of its mobs")
    assert(S.Rate(wolf, "wolf claw") == 0.5, "drop rate of the corpses of its mobs")
    assert(spare[4002] == 2 and not spare[4001], "what no quest wants yet is kept as looted")
    S:Apply(Log(2, 1))
    -- A death: on the quest of the mob fought.
    S:Fight(true, 77)
    assert(S:Died() == 900 and rec.de == 1 and not wolf.de, "a death counts on the quest of the mob fought")
    S:Fight(false)
    -- Objectives complete: the clock stops, the score shows; nothing is sent before the hand-in.
    local sent = {}
    local realChat, realFriends = C_ChatInfo, C_FriendList
    C_ChatInfo = {
        SendAddonMessage = function(prefix, text, channel, target)
            table.insert(sent, { prefix = prefix, text = text, channel = channel, target = target })
        end,
    }
    C_FriendList = {
        GetNumFriends = function() return 2 end,
        GetFriendInfoByIndex = function(i)
            return i == 1 and { name = "Ally", connected = true } or { name = "Old", connected = true }
        end,
    }
    S.Forget(true)
    local function drain()
        for _ = 1, 100 do
            runTimers()
        end
    end
    clockNow = clockNow + 5
    S:Tick()
    S:Apply(Log(3, 1))
    assert(rec.e == wallNow and rec.t == 18 and rec.k == 3 and rec.lv == 10 and rec.pl == 10, "complete: its facts")
    assert(#sent == 0 and not rec.d, "not final before it is handed in")
    local line = S:StepLine({ k = "objective", q = 900 })
    assert(line and line:find("0:18", 1, true) and line:find(" pts", 1, true), tostring(line))
    local claw = S:StepLine({ k = "objective", q = 901, e = "item", n = "Wolf Claw" })
    assert(claw and claw:find("50%", 1, true), tostring(claw))
    -- Handed in: only its facts stay, sealed, and go to the friends who have the addon. A friend
    -- who never answered is not whispered to: one hello a session is all they get.
    S:TurnedIn(900)
    drain()
    assert(#sent == 0, "nothing whispered to friends not known to have the addon: " .. #sent)
    S:HelloAll()
    drain()
    assert(#sent == 2 and sent[1].text:sub(1, 2) == "H|" and sent[2].text:sub(1, 2) == "H|", "one hello each")
    clockNow, wallNow = clockNow + 1000, wallNow + 1000
    S:HelloAll()
    drain()
    assert(#sent == 2, "and no second hello to those who never answered: " .. #sent)
    wallNow = wallNow - 1000
    for _, name in ipairs(S.Friends().whispers) do
        PathwrightDB.stats.peers[name] = PathwrightDB.stats.peers[name] or { q = {} }
        assert(S.Known(name), "known once they have answered")
    end
    for i = #sent, 1, -1 do
        sent[i] = nil
    end
    S:Finished(900, rec)
    drain()
    assert(rec.d == wallNow and rec.seal and not rec.area and not rec.mobs, "handed in: final, only its facts kept")
    local q = sent[1]
    assert(q and q.prefix == "PWStats" and q.channel == "WHISPER" and q.target:find("^Ally%-"), "to online friends")
    local f, seal, wire = S.Parse(q.text:sub(3))
    assert(f and f.q == 900 and f.k == 3 and f.t == 18 and f.de == 1, q.text)
    assert(
        seal == rec.seal and seal == S.Seal(wire, "Brouz") and S.Plausible(f, wallNow),
        "sealed with the character's name"
    )
    local total, count, records, mark = S:Total()
    -- 40 + 3, speed 150 at most (par 60 s in 18 s), one death: 178.
    assert(total == 178 and count == 1 and records == 1 and mark == tonumber(seal, 16), "my total: " .. total)

    -- The score, from a record's facts.
    local function pts(facts, rate, drops)
        facts.lv, facts.pl = facts.lv or 10, facts.pl or 10
        return S.Points(facts, rate, drops)
    end
    assert(pts({ k = 8, t = 160 }) == 108, "40 + 8 + 60 at par")
    assert(pts({ k = 8, t = 80 }) == 168, "twice as fast")
    assert(pts({ k = 8, t = 160, de = 1 }) == 93, "a death costs 15")
    assert(pts({ k = 8, t = 160, lv = 13 }) == 135, "an orange quest: x 1.25")
    assert(pts({ k = 8, t = 160, lv = 15 }) == 162, "a red quest: x 1.5")
    assert(pts({ k = 8, t = 160, lv = 7 }) == 81, "a green quest: x 0.75")
    assert(pts({ k = 8, t = 160, lv = 4 }) == 54, "a gray quest: x 0.5")
    assert(pts({ it = 10, on = 10, ki = 20, dr = 10, t = 400 }, 0.5) == 110, "items farmed at par, average luck")
    assert(pts({ it = 10, on = 10, ki = 20, dr = 10, t = 400 }, 0.25) == 150, "half the kills expected: + 40")
    assert(pts({ it = 10, on = 10, ki = 100, dr = 10, t = 2000 }, 0.25) == 70, "bad luck: - 40 at most")
    assert(pts({ it = 10, on = 10, ki = 20, dr = 10, t = 400 }) == 110, "no rate known: no luck")
    assert(pts({ it = 10, ob = 10 }) == 25, "all bought, of an item that drops: half the base")
    assert(pts({ it = 10, ou = 10 }) == 50, "an item nothing drops: the base")
    assert(pts({ it = 10, ou = 10 }, nil, true) == 25, "seen to drop since: bought")
    assert(pts({ it = 10, ea = 10 }) == 50, "looted before the quest: the base, no speed")
    assert(pts({ it = 10, on = 1, ob = 9, ki = 2, dr = 1, t = 10 }) == 43, "9 of 10 bought: a tenth of the speed")
    assert(pts({ x = 1 }) == 100 and pts({ x = 1, de = 1, f = 1 }) == 70, "an escort: flat, less deaths and failures")
    assert(pts({ x = 1, lv = 15 }) == 150, "an escort takes the color too")
    assert(S.Color(15, 10) == 1 and S.Color(13, 10) == 2 and S.Color(8, 10) == 3, "red, orange, yellow")
    assert(S.Color(7, 10) == 4 and S.Color(4, 10) == 5 and S.Color(0, 10) == 3, "green, gray, unknown")
    assert(S.Color(48, 60) == 5 and S.Color(52, 60) == 4, "gray and green at 60")

    -- Bought or farmed: 3 Bear Ass asked, 2 looted before the quest, 1 got otherwise.
    local bear = { level = 10, { have = 3, need = 3, type = "item", text = "Bear Ass: 3/3" } }
    S:Apply(Log(3, 1, { [902] = bear }))
    local b = quests[902]
    assert(b and b.e and b.it == 3 and b.on == 0 and b.ea == 2 and b.ob == 1, "looted earlier, and bought")
    assert(spare[4002] == nil, "the units looted earlier are used")
    assert(S:Score(b, 902) == 36, "(40 + 3) x (1 - 0.5 / 3): " .. S:Score(b, 902))

    -- Abandoned and taken again: the same record goes on.
    local function Rats(n) return { level = 10, { have = n, need = 2, type = "monster", text = "Rat: " .. n .. "/2" } } end
    S:Apply(Log(3, 1, { [903] = Rats(0) }))
    S:Fight(true, 80)
    clockNow = clockNow + 4
    S:Fight(false)
    S:Apply(Log(3, 1, { [903] = Rats(1) }))
    assert(quests[903].t == 4, "its first kill")
    S:Apply(Log(3, 1)) -- abandoned
    assert(quests[903] and quests[903].t == 4 and not quests[903].e, "abandoned: its record is kept")
    S:Apply(Log(3, 1, { [903] = Rats(0) }))
    clockNow = clockNow + 7
    S:Tick()
    S:Apply(Log(3, 1, { [903] = Rats(1) }))
    assert(quests[903].t == 11, "taken again: its time adds up")

    -- An escort: taken, a death, a failure, complete, handed in: flat.
    local function Escort(state)
        return Log(
            3,
            1,
            { [903] = Rats(1), [950] = { level = 10, complete = state == "done", failed = state == "failed" } }
        )
    end
    S:Apply(Escort())
    local escort = quests[950]
    assert(escort and escort.x == 1 and escort.s == wallNow, "an escort in the log")
    S:Fight(true, 4242)
    assert(S:Died() == 950 and escort.de == 1, "a death during an escort is its own")
    S:Apply(Escort("failed"))
    S:Apply(Escort("failed"))
    assert(escort.f == 1, "a failed attempt, counted once")
    S:Apply(Escort("done"))
    assert(escort.e == wallNow, "complete")
    sent = {}
    completed[950] = true
    S:Apply(Log(3, 1, { [903] = Rats(1) })) -- gone from the log, flagged complete: handed in
    drain()
    completed[950] = nil
    assert(escort.d and S:Score(escort, 950, true) == 70, "100 - 15 - 15")
    assert(sent[1] and sent[1].text:find("^F|950,"), "the escort's record is sent")

    -- Friends' records: from friends only, sealed with their name, the first one kept.
    local friend, old = sent[1].target, sent[1].target:gsub("^Ally", "Old")
    local theirs = S.Wire(900, { d = wallNow - 10, t = 60, lv = 10, pl = 10, k = 3 })
    local theirSeal = S.Seal(theirs, "Ally")
    sent = {}
    S:Receive("H|2|9999|1|" .. tonumber(theirSeal, 16) .. "|1|0|0", friend)
    drain()
    local askedFor
    for _, m in ipairs(sent) do
        if m.text == "S|0" and m.target == friend then askedFor = true end
    end
    assert(askedFor, "their records are asked for")
    S:Receive("F|" .. theirs .. "," .. theirSeal, friend)
    S:Receive("H|2|9999|1|1|1|0|0", "Stranger-Realm")
    S:Receive("H|1|500|1", old)
    S:Receive("Q|900|12|60|130|49000", old)
    local board = S:Standings()
    local byName = {}
    for _, e in ipairs(board) do
        byName[e.name] = e
    end
    assert(#board == 3 and not byName.Stranger, "the leaderboard: friends only")
    assert(byName.Ally.total == 103 and byName.Ally.count == 1, "a friend's total is worked out from their records")
    assert(byName.Old.total == 500, "a friend with the older addon: as they say")
    local tip = S:TooltipLines({ q = 900 })
    assert(
        tip and table.concat(tip, "\n"):find("Ally", 1, true) and table.concat(tip, "\n"):find("103", 1, true),
        "friends in the tooltip"
    )
    -- A record edited (its seal no longer its own), an impossible one, a second one for the quest.
    local peer = PathwrightDB.stats.peers[friend]
    S:Receive("F|" .. theirs:gsub(",60,", ",6,", 1) .. "," .. theirSeal, friend)
    assert(peer.refused == 1 and not peer.flag, "a record that does not match its seal is refused")
    local fast = S.Wire(905, { d = wallNow - 5, t = 2, lv = 10, pl = 10, k = 30 })
    S:Receive("F|" .. fast .. "," .. S.Seal(fast, "Ally"), friend)
    assert(peer.refused == 2 and not peer.q[905], "30 kills in 2 s cannot be")
    local again = S.Wire(900, { d = wallNow - 10, t = 20, lv = 10, pl = 10, k = 3 })
    S:Receive("F|" .. again .. "," .. S.Seal(again, "Ally"), friend)
    assert(
        peer.flag and peer.q[900] == theirs .. "," .. theirSeal,
        "the first record of a quest stays, the player is marked"
    )
    peer.flag = nil
    -- A request: a page of our records, oldest first, then its end.
    sent = {}
    S:Receive("S|0", friend)
    drain()
    assert(
        sent[1].text:find("^F|9%d%d,") and sent[1].text:find(";", 1, true),
        "records sent by the page: " .. sent[1].text
    )
    assert(sent[#sent].text == "E|0|" .. wallNow, "then the end of the page: " .. sent[#sent].text)
    sent = {}
    S:Receive("R|0", old)
    drain()
    assert(sent[1] and sent[1].text:find("^Q|9%d%d|"), "the older addon is still answered")
    -- An item nothing is known to drop: the kills of a mob count from its first one, once it
    -- has dropped the item.
    local function Hides(n)
        return { level = 10, { have = n, need = 2, type = "item", text = "Odd Hide: " .. n .. "/2" } }
    end
    S:Apply(Log(3, 1, { [903] = Rats(1), [904] = Hides(0) }))
    S:Fight(true, 60)
    clockNow = clockNow + 9
    S:Kill(60, "odd-1")
    S:Fight(false)
    local odd = quests[904]
    assert(odd and not odd.s and odd.pre[60].n == 1 and odd.pre[60].t == 9, "a mob that may drop it is remembered")
    clockNow = clockNow + 5
    S:Tick()
    S:Kill(60, "odd-2")
    S:Loot({ { npc = 60, guid = "odd-2", items = { ["odd hide"] = 1 }, ids = { ["odd hide"] = 4004 } } })
    assert(
        odd.s == wallNow and odd.t == 14 and odd.ki == 2 and odd.dr == 1 and not odd.pre,
        "its clock from the first kill"
    )
    assert(odd.src[60], "the mob is one of its own from now on")
    -- The guild: a hello on its channel is taken from any member, ours coming back is not.
    local realInGuild, realMembers, realRoster = IsInGuild, GetNumGuildMembers, GetGuildRosterInfo
    IsInGuild, GetNumGuildMembers = function() return true end, function() return 1 end
    GetGuildRosterInfo = function() return "Gil" end
    S.Forget(true)
    local gil = friend:gsub("^Ally", "Gil")
    S:Receive("H|2|77|0|0|0|77|3", gil, nil, "GUILD")
    S:Receive("H|2|5|0|0|0|5|1", friend:gsub("^Ally", "Brouz"), nil, "GUILD")
    assert(PathwrightDB.stats.peers[gil].lt == 77 and #S:Standings() == 4, "a guild member is on the board")
    S:Receive("H|2|999|0|0|0|999|9", gil, nil, "GUILD")
    assert(select(1, S:PeerTotal(PathwrightDB.stats.peers[gil])) == 77, "what they scored before: as first said")
    sent = {}
    S:Hello()
    drain()
    local toGuild
    for _, m in ipairs(sent) do
        toGuild = toGuild or m.channel == "GUILD"
    end
    assert(toGuild, "our hello goes to the guild")
    -- Fingerprints above the signed limit must reach peers as the original decimal digits.
    do
        local total, record = S.Total, peer.q[900]
        S.Total = function() return 2033, 25, 7, 2436634204, 1403, 18 end
        peer.q[900] = theirs .. ",ffffffff"
        sent = {}
        S:Hello(friend)
        S:HelloAll()
        drain()
        S.Total, peer.q[900] = total, record
        local hello, comparison
        for _, m in ipairs(sent) do
            if m.target == friend and m.text:find("^H|2|2033|25|2436634204|7|1403|18|") then hello = true end
            if m.target == old and m.text == "P|" .. friend .. "|1|4294967295" then comparison = true end
        end
        assert(hello and comparison, "unsigned fingerprints in both stats messages")
    end
    -- Two friends of a player compare what they hold of them.
    S:Receive("P|" .. friend .. "|1|12345", old)
    assert(peer.flag, "as many records, not the same: the player is marked")
    peer.flag = nil
    IsInGuild, GetNumGuildMembers, GetGuildRosterInfo = realInGuild, realMembers, realRoster
    -- A player's name in a seal: the same on both sides, whatever form the game gives it. On WoW
    -- Forever a character's own game names it by its first word ("Kel" for "Kel Wick"), and a
    -- sender's name loses its space on the way.
    local function sealed(quest, name)
        local wire = S.Wire(quest, { d = wallNow - 20, t = 60, lv = 10, pl = 10, k = 3 })
        return "F|" .. wire .. "," .. S.Seal(wire, name)
    end
    -- A seal at or above 2^31 (half of them): the game's string.format raises on such a value.
    do
        local format = string.format
        string.format = function(pattern, ...)
            for i = 1, select("#", ...) do
                local v = select(i, ...)
                if pattern:find("%%[%d.]*[xd]") and type(v) == "number" and (v < -2147483648 or v > 2147483647) then
                    error("integer overflow attempting to store " .. format("%.0f", v))
                end
            end
            return format(pattern, ...)
        end
        local ok, err = pcall(function()
            local quest, wire, seal
            for q = 1100, 1200 do
                wire = S.Wire(q, { d = wallNow - 20, t = 60, lv = 10, pl = 10, k = 3 })
                seal = S.Seal(wire, "Ally")
                if tonumber(seal, 16) >= 2147483648 then
                    quest = q
                    break
                end
            end
            assert(quest, "a seal with the top bit set")
            assert(#seal == 8 and seal:match("^%x+$"), "eight hex digits")
            S:Receive("F|" .. wire .. "," .. seal, friend)
            assert(peer.q[quest], "the record with a high seal is accepted")
            peer.q[quest], S.shared = nil, nil -- not a quest of the board's tally below
        end)
        string.format = format
        assert(ok, tostring(err))
        -- Pinned from the old string.format("%08x", Hash(...)) seal, computed with 32-bit FNV-1a.
        assert(S.Seal("w1", "y") == "2e4eebe9", "seal below 2^31 unchanged")
        assert(S.Seal("w199", "y") == "000607ff", "seal keeps its zero padding")
        assert(S.Seal("x", "y") == "a79e930f", "seal at or above 2^31 unchanged")
        assert(S.Seal("a", "b") == "daeebe19", "high half stays first")
    end
    local refusedBefore = peer.refused
    S:Receive(sealed(911, "Ally"), friend, nil, nil, "Ally Wick")
    S:Receive(sealed(912, "AllyWick"), friend, nil, nil, "Ally Wick")
    S:Receive(sealed(913, "Ally Wick"), friend, nil, nil, "Ally Wick-Realm")
    assert(
        peer.q[911] and peer.q[912] and peer.q[913] and peer.refused == refusedBefore,
        "sealed with any form of their name"
    )
    S:Receive(sealed(914, "Wick"), friend, nil, nil, "Ally Wick")
    assert(not peer.q[914] and peer.refused == refusedBefore + 1, "but not with another name")
    assert(table.concat(S.SealNames("Kel Wick-Realm"), "|") == "KelWick|Kel|Kel Wick", "the names a seal may bear")
    -- Our own hello back from the guild's channel, under our whole name: not a friend.
    local echo = friend:gsub("^Ally", "BrouzTwo")
    S:Receive("H|2|5|1|1|1|0|0", echo, nil, "GUILD", "Brouz Two")
    assert(not PathwrightDB.stats.peers[echo] and PathwrightDB.stats.own[echo], "our own message is no friend's")
    -- At login: friends an older version refused records of are asked for them again.
    peer.cursor = 99
    S:Verify()
    assert(peer.refused == nil and peer.cursor == 0, "refused records are asked for again")
    peer.q[911], peer.q[912], peer.q[913], S.shared = nil, nil, nil, nil
    -- A record of mine edited by hand: left out.
    rec.k = 99
    S:Verify()
    assert(rec.bad and select(3, S:Total()) == 1, "an edited record no longer matches its seal")
    -- The board: each player with what their average quest is made of, their latest quests in
    -- the detail a click opens, more or fewer rows as the window is dragged taller.
    local mine, ally
    for _, e in ipairs(S:Standings()) do
        if e.me then mine = e end
        if e.full == friend then ally = e end
    end
    assert(
        mine.total == 70 and mine.records == 1 and mine.parts.base == 100 and mine.parts.lost == 30,
        "my escort's parts"
    )
    assert(
        ally.total == 103 and ally.parts.base == 43 and ally.parts.speed == 60 and ally.colors[3] == 1,
        "a friend's parts"
    )
    local history = S:History(ally)
    assert(#history == 1 and history[1].q == 900 and history[1].pts == 103 and history[1].t == 60, "a friend's quests")
    assert(history[1].drop == nil and S.DropText(nil) == nil, "a quest without a drop objective: no drop chance")
    -- The smoke test runs on a French client, so the board shows the translated wording.
    assert(
        S.DropText(0.1234) == "12.3% butin"
            and S.DropText(1) == "100.0% butin"
            and S.DropText(2.34) == "2.3 par kill"
            and S.DropText(40) == "40.0 par kill"
            and S.DropText(false) == "butin inconnu",
        "drop chance text"
    )
    -- A quest whose items drop: no known rate gives false ("drop unknown"), the rate once the
    -- shared records hold luckKills kills gives the same number, the combined drops over kills,
    -- on my row and on a friend's row of the quest (each row's own record counted in it).
    do
        local function Held(quest, ki, dr)
            local wire = S.Wire(quest, { d = wallNow - 20, t = 60, lv = 10, pl = 10, k = ki, ki = ki, dr = dr })
            peer.q[quest], S.shared = wire .. "," .. S.Seal(wire, "Ally Wick"), nil
        end
        local function DropOf(quest)
            for _, row in ipairs(S:History(ally)) do
                if row.q == quest then return row.drop end
            end
            return "missing"
        end
        Held(951, 3, 0)
        assert(DropOf(951) == false, "items drop and no rate is known: drop is false, not nil")
        Held(952, 20, 10)
        assert(DropOf(952) == 0.5, "a known rate shows on the row")
        -- A record of mine of the same quest: neither record alone gives the combined rate.
        S:Quests()[952] = { v = 2, d = wallNow - 20, t = 60, lv = 10, pl = 10, k = 10, ki = 10, dr = 9 }
        S.shared = nil
        local function MineOf(quest)
            for _, row in ipairs(S:History(mine)) do
                if row.q == quest then return row.drop end
            end
            return "missing"
        end
        local combined = S:Shared()[952]
        assert(combined.k == 30 and combined.d == 19 and combined.k >= S.RULES.luckKills, "the shared total")
        assert(DropOf(952) == 19 / 30 and MineOf(952) == 19 / 30, "both rows show the combined rate")
        S:Quests()[952] = nil
        peer.q[951], peer.q[952], S.shared = nil, nil, nil
    end
    assert(S:History(mine)[1].escort and S:History(mine)[1].pts == 70, "my quests: the escort")
    S:ToggleBoard()
    local board = S.board
    assert(board:IsShown() and board.pane.content:IsShown() and S.selected == "me", "the board opens on you")
    board.rows[1]:GetScript("OnClick")(board.rows[1])
    assert(S.selected == board.rows[1].full and S.selected ~= "me", "a click on a player shows their detail")
    board.rows[1]:GetScript("OnClick")(board.rows[1])
    assert(S.selected == board.rows[1].full and board.pane.content:IsShown(), "the detail stays open")
    -- The search box: quests are listed by part of their name, whatever the case or the characters.
    local search = board.pane.search
    search:SetText("zzz(%")
    search:GetScript("OnTextChanged")(search)
    assert(
        board.pane.empty._shown == true and not board.pane.rows[1]:IsShown() and S.questSearch == "zzz(%",
        "no quest matches: the empty message"
    )
    -- Part of a name in another case keeps that quest and hides the other, from a scrolled list.
    local titleOf = C_QuestLog.GetTitleForQuestID
    C_QuestLog.GetTitleForQuestID = function(q)
        return q == 911 and "Alpha Wolves" or q == 912 and "Beta Boars" or titleOf(q)
    end
    S:Receive(sealed(911, "Ally"), friend, nil, nil, "Ally Wick")
    S:Receive(sealed(912, "AllyWick"), friend, nil, nil, "Ally Wick")
    local selected = S.selected
    S.selected, S.questOffset = ally.full, 1
    search:SetText("BETA bo")
    search:GetScript("OnTextChanged")(search)
    local function Shown()
        local names = {}
        for _, r in ipairs(board.pane.rows) do
            if r:IsShown() then names[#names + 1] = r.name.text end
        end
        return table.concat(names, "|")
    end
    assert(S.questOffset == 0, "typing puts the list back at its top")
    assert(
        board.pane.rows[1]:IsShown() and board.pane.rows[1].name.text:find("Beta Boars", 1, true),
        "the match is shown"
    )
    assert(
        not board.pane.rows[2]:IsShown() and board.pane.empty._shown == false,
        "the other quest and the message are hidden"
    )
    local filtered = Shown()
    S:FillBoard()
    assert(Shown() == filtered and S.questOffset == 0, "the once-a-second refresh keeps the filtered rows")
    peer.q[911], peer.q[912], S.shared = nil, nil, nil
    C_QuestLog.GetTitleForQuestID, S.selected = titleOf, selected
    search:SetText("")
    search:GetScript("OnTextChanged")(search)
    assert(board.pane.empty._shown == false and board.pane.rows[1]:IsShown(), "a cleared search lists the quests again")
    -- The drop chance of a drop quest: from the rate known for its quest (here the game data's,
    -- 0.5 for quest 901, as item units per kill) when there are kills, "drop unknown" when no rate is known (quest 902),
    -- and no text when there are no kills. The luck column is what it was.
    do
        local function Friend(quest, facts)
            local wire = S.Wire(quest, facts)
            peer.q[quest] = wire .. "," .. S.Seal(wire, "Ally")
        end
        -- Quest 921: 3 kills for 2 units at the rate 0.5 (1.5 units expected), so a bit of luck.
        Friend(921, { d = wallNow - 20, t = 60, lv = 10, pl = 10, k = 3, ki = 3, dr = 2 })
        Friend(922, { d = wallNow - 21, t = 60, lv = 10, pl = 10, k = 3, ki = 4, dr = 2 })
        Friend(923, { d = wallNow - 22, t = 60, lv = 10, pl = 10, k = 3 })
        -- Quest 921 is the game data's quest 901 (rate 0.5), quest 922 its quest 902 (unknown).
        FG.StatsData.quests[921], FG.StatsData.quests[922] = "500;1;5", "0;1;"
        S.dataCache, S.shared = {}, nil
        local byQuest = {}
        for _, h in ipairs(S:History(ally)) do
            byQuest[h.q] = h
        end
        assert(byQuest[921].drop == 0.5, "kills and a known rate: the rate itself, not a percent")
        assert(byQuest[922].drop == false and byQuest[922].luck == nil, "kills without a known rate: unknown")
        assert(byQuest[923].drop == nil, "no kills: no drop chance")
        local points = S:Score({ d = 1, t = 60, lv = 10, pl = 10, k = 3, ki = 3, dr = 2 }, 921, false, {})
        -- By hand: luck = 80 * (1 - 3 kills * 0.5 / 2 units) = 20 (between -40 and 60); an even
        -- level gives the multiplier 1.
        assert(byQuest[921].luck == 20, "luck: 80 * (1 - 3 * 0.5 / 2) = 20")
        -- Points: base (40 + 3 objectives) = 43, speed 60 * (20 * 6 par) / 60 s = 120, luck 20.
        assert(byQuest[921].pts == 183, "points: 43 + 120 + 20 = 183")
        assert(points == byQuest[921].pts, "points unchanged")
        assert(byQuest[923].luck == nil, "no kills: no luck")
        local titles = C_QuestLog.GetTitleForQuestID
        C_QuestLog.GetTitleForQuestID = function(q)
            return q == 921 and "Known Rate" or q == 922 and "Unknown Rate" or q == 923 and "No Kills" or titles(q)
        end
        S.selected = ally.full
        local function Row(name)
            search:SetText(name)
            search:GetScript("OnTextChanged")(search)
            return board.pane.rows[1]:IsShown() and board.pane.rows[1].name.text or ""
        end
        local known, unknown = Row("Known Rate"), Row("Unknown Rate")
        local kn, kd = known:find("Known Rate", 1, true), known:find("50.0% butin", 1, true)
        assert(kn and kd and kn < kd, "the row shows the drop chance after the quest's name")
        local un, ud = unknown:find("Unknown Rate", 1, true), unknown:find("butin inconnu", 1, true)
        assert(un and ud and un < ud, "the row shows drop unknown after the quest's name")
        local none = Row("No Kills")
        assert(board.pane.rows[1]:IsShown() and none:find("No Kills", 1, true), "the row without kills is shown")
        assert(not none:find("butin", 1, true), "no drop text without kills")
        C_QuestLog.GetTitleForQuestID = titles
        for _, q in ipairs({ 921, 922, 923 }) do
            peer.q[q], FG.StatsData.quests[q] = nil, nil
        end
        S.dataCache, S.shared, S.selected = {}, nil, selected
        search:SetText("")
        search:GetScript("OnTextChanged")(search)
    end
    PathwrightDB.stats.boardRows, PathwrightDB.stats.boardList, PathwrightDB.stats.boardPane = 5, 600, 100
    S:FillBoard()
    assert(not (board.rows[6] and board.rows[6]:IsShown()), "fewer rows when the window is made shorter")
    assert(board.barWidth == 600 - 308 - 32 and board.pane.bar.width == 70, "a wider list, the narrowest detail")
    board.tabs.guild:GetScript("OnClick")(board.tabs.guild)
    assert(
        S.scope == "guild" and board.rows[2]:IsShown() and not board.rows[3]:IsShown(),
        "the guild's tab: its members"
    )
    assert(S.selected == "me", "a tab opens on you too")
    S.scope = nil
    S:ToggleBoard()
    C_ChatInfo, C_FriendList = realChat, realFriends
    S.Forget(true)
    PathwrightDB.stats = nil
    for id in pairs(quests) do
        quests[id] = nil
    end
    for id in pairs(spare) do
        spare[id] = nil
    end
    FG.StatsData, S.dataCache = realData, {}
    playerLevel = realLevel
    S.clock, S.now, S.where, S.ItemFacts = GetTime, time, realWhere, realFacts
    print("quest stats ok")
end

-- A character's key (Core.lua): its own on WoW Forever, where the characters of an account share
-- the name the game gives them; what they shared before goes to the one it was last used by.
do
    local key, realm = FG.CharacterKeyOf("Weirdman", "", "Player-6923-0001C1EB")
    assert(key == "Weirdman-#6923-0001C1EB" and realm == "#6923-0001C1EB", "a character's own key: " .. key)
    assert(
        FG.CharacterKeyOf("Weirdman", nil, "Player-6923-03BF5F88") ~= key,
        "another character of the name: another key"
    )
    assert(FG.CharacterKeyOf("Brouz", "Realm", "Player-1-2") == "Brouz-Realm", "a realm with a name: as before")
    assert(select(2, FG.CharacterKeyOf("Weirdman", "", nil)) == "", "not known yet without a realm or a GUID")
    local db = {
        characters = {
            ["Weirdman-#6923"] = { class = "SHAMAN", race = "Troll", guide = { route = "Feralas (45-46)" } },
            ["Weirdman-"] = { class = "WARLOCK", race = "Orc", guide = { route = "Riverglades (44-45)" } },
        },
        profiles = { ["Weirdman-#6923"] = { level = 46 } },
        sent = { ["Weirdman-#6923"] = 7 },
    }
    local druid, shaman, warlock = "Weirdman-#6923-AAAA", "Weirdman-#6923-BBBB", "Weirdman-#6923-CCCC"
    assert(
        FG.AdoptCharacter(db, druid, "Weirdman", "#6923-AAAA", "DRUID", "Tauren", 6) == nil,
        "the druid takes nobody's"
    )
    assert(db.characters[druid] == nil and db.characters["Weirdman-#6923"], "what was the shaman's stays for it")
    assert(
        FG.AdoptCharacter(db, shaman, "Weirdman", "#6923-BBBB", "SHAMAN", "Troll", 8) == "Weirdman-#6923",
        "the shaman's"
    )
    assert(
        db.characters[shaman].guide.route == "Feralas (45-46)" and not db.characters["Weirdman-#6923"],
        "moved to it"
    )
    assert(
        db.profiles[shaman].level == 46 and db.sent[shaman] == 7 and not db.sent["Weirdman-#6923"],
        "with its profile"
    )
    assert(
        FG.AdoptCharacter(db, warlock, "Weirdman", "#6923-CCCC", "WARLOCK", "Orc", 2) == "Weirdman-",
        "the warlock's"
    )
    assert(db.characters[warlock].guide.route == "Riverglades (44-45)", "each its own guide")
    assert(
        FG.AdoptCharacter(db, "Brouz-Realm", "Brouz", "Realm", "MAGE", "Gnome", 7) == nil,
        "nothing to do with a realm's name"
    )
    print("character keys ok")
end

-- Feedback (Feedback.lua): a report of what was typed and of the game then; left for the updater
-- in the saved variables; cut to fit one Discord message when pasted by hand.
do
    local F = FG.Feedback
    local report = F:Report("The wolves are not at the marker")
    assert(report.report == "pathwright-feedback" and report.what_went_wrong:find("wolves"), "the words typed")
    assert(report.char.level == playerLevel and report.char.faction == "Alliance", "the character, without its name")
    assert(not FG.JSON(report):find("Brouz", 1, true), "no character name in a report")
    assert(report.client.locale == "frFR" and report.addon.release == "dev", "the game and the addon")
    assert(type(report.quests) == "table" and report.place.map, "the quest log and the place")
    local guide = report.guide
    assert(
        guide and guide.name == FG.Guide:RouteName() and guide.step == FG.Guide:CurrentStep(),
        "the guide and its step"
    )
    assert(guide.of == #FG.Guide:Route().steps and guide.now and guide.now.i == guide.step, "the step itself")
    local text = F:Text("The wolves are not at the marker")
    assert(
        text:find("^Please open a GitHub issue from this report%.\n```json\n{") and text:find("\n```$"),
        text:sub(1, 80)
    )
    assert(#text <= 1900, "one Discord message: " .. #text)
    -- Too long to paste: the parts that say least go first, the words typed last.
    local big =
        { report = "pathwright-feedback", v = 1, what_went_wrong = string.rep("é", 250), quests = {}, errors = {} }
    for i = 1, 40 do
        big.quests[i] = { 90000 + i, 0, { { 3, 8 }, { 0, 12 }, { 1, 1 } } }
        big.errors[#big.errors + 1] = string.rep("x", 100)
    end
    big.guide = { name = "A guide", step = 3, of = 9, now = { i = 3, t = string.rep("t", 120) }, next = { { i = 4 } } }
    local cut = F.Fit(big)
    assert(#cut <= 1900 and big.cut and big.quests[1][3] == nil and not big.guide.next, "cut to fit: " .. #cut)
    assert(#F.Fit(big, 700) <= 700 and big.more_quests == 28 and #big.quests == 12, "then the quests beyond twelve")
    assert(cut:find("what_went_wrong", 1, true) and not cut:find("errors", 1, true), "the words stay, the errors go")
    assert(F.Cut("aéb", 2) == "a" and F.Cut("aéb", 3) == "aé", "never cut inside a character")
    assert(F.Base64("Man") == "TWFu" and F.Base64("Ma") == "TWE=" and F.Base64("M") == "TQ==", "base64")
    -- Left for the updater: a line it reads from the saved variables once the game has written them.
    PathwrightDB.feedback = nil
    local sent = F:Submit("  The wolves are not at the marker  ")
    assert(sent and sent:find("wolves", 1, true) and F.id, "OK makes the report")
    local line = PathwrightDB.feedback[1]
    local head = "PWFB1:" .. F.id .. ":"
    assert(#PathwrightDB.feedback == 1 and line:sub(1, #head) == head, "waiting for the updater: " .. line:sub(1, 40))
    assert(line:sub(#head + 1):find("^[%w%+/=]+$"), "the report in base64, nothing to escape")
    assert(F:Submit("  ") == nil and #PathwrightDB.feedback == 1, "nothing typed: no report")
    for _ = 1, 7 do
        F:Submit("again and again")
    end
    assert(#PathwrightDB.feedback == 5, "five reports wait at most")
    -- The updater's answer, read at login: the report it sent leaves the list.
    local first = PathwrightDB.feedback[1]:match("^PWFB1:([%w%-]+):")
    assert(not F.HasUpdater(), "no updater seen")
    FG.updater = { at = time(), sent = { [first] = "https://github.com/weirdr/Pathwright/issues/99" } }
    assert(F.HasUpdater(), "the updater ran here lately")
    F:Acknowledge()
    assert(#PathwrightDB.feedback == 4 and not PathwrightDB.feedback[1]:find(first, 1, true), "sent: off the list")
    -- The window: opened from its button under the guide, it stays open after OK.
    F:Toggle()
    assert(F.frame:IsShown() and not F.frame.reload:IsShown(), "the window, before OK")
    F:Submit("The wolves are not at the marker")
    assert(F.frame:IsShown() and F.frame.reload:IsShown() and F.text, "after OK: still open, a reload sends it")
    FG.updater = nil
    F:Submit("The wolves are not at the marker")
    assert(F.frame.reload:IsShown(), "no updater seen yet: the reload is offered all the same")
    F:Toggle()
    FG.updater, PathwrightDB.feedback = nil, nil
    print("feedback ok")
end

-- The party's progress for the guide's step lines (Party.lua): Pathwright members and Questie
-- players alike, at most 4, done ones flagged; Questie's whole-log message read.
do
    local P = FG.Party
    local saved = P.progress
    P.progress = {}
    P:Store("Zed", 900, { "3", "x" })
    P:Store("Amy", 900, { "8" })
    for _, n in ipairs({ "Bo", "Cy", "Di" }) do
        P:Store(n, 900, { "1" })
    end
    local m = P:Members(900, 1, 8)
    assert(#m == 4 and m[1].name == "Amy" and m[1].done and m[1].have == 8, "4 at most, by name, done flagged")
    assert(P:Members(900, 2, 5)[1].name == "Zed" and P:Members(900, 2, 5)[1].done, "a finished one")
    P:Forget("Zed", 900)
    assert(#P:Members(900, 2, 5) == 0, "forgotten once gone")
    -- A Questie player's whole log: { count, quest, n, (id, type, fulfilled, required) x n ... }.
    P.progress = {}
    local realParty = UnitInParty
    UnitInParty = function(name) return name == "Questy-Realm" end
    local QS = FG.QuestieShare
    local data =
        QS.Serialize({ ver = "1.0.0", msgVer = 5, msgId = 12, [1] = { 1, 900, 2, 0, 109, 3, 10, 0, 105, 2, 2 } })
    QS:Store(data, "Questy-Realm")
    local q = P.progress.Questy or P.progress["Questy-Realm"]
    assert(q and q[900] and q[900][1] == "3" and q[900][2] == "x", "Questie's counts kept")
    QS:Store(QS.Serialize({ ver = "1.0.0", msgVer = 5, msgId = 2, id = 900 }), "Questy-Realm")
    q = P.progress.Questy or P.progress["Questy-Realm"]
    assert(q[900] == nil, "Questie's quest gone")
    QS:Store(data, "Stranger-Realm")
    assert(not P.progress.Stranger and not P.progress["Stranger-Realm"], "only from the group")
    -- What we send the party: our log, read as WoW Forever has it (C_QuestLog, no GetQuestLogTitle).
    local realTitle = GetQuestLogTitle
    GetQuestLogTitle = nil
    local encoded = P.Encode()
    GetQuestLogTitle = realTitle
    assert(
        type(encoded) == "table" and encoded[1] and encoded[1]:match("^%d+:"),
        "our log encoded without GetQuestLogTitle: " .. tostring(encoded[1])
    )
    -- Asking: "?" to the party (and a request to Questie players); a "?" heard sends our log.
    local sentParty = {}
    local realChat, realGroup, realRaid, realMembers = C_ChatInfo, IsInGroup, IsInRaid, GetNumGroupMembers
    GetNumGroupMembers = function() return 2 end
    C_ChatInfo = {
        SendAddonMessage = function(prefix, text, channel) table.insert(sentParty, { prefix, text, channel }) end,
    }
    IsInGroup, IsInRaid = function() return true end, function() return false end
    P:Ask()
    local asked = false
    for _, m in ipairs(sentParty) do
        if m[1] == "PWSYNC1" and m[2] == "?" and m[3] == "PARTY" then asked = true end
    end
    assert(asked, "the party asked for its progress")
    assert(#sentParty >= 2 and sentParty[2][1] == "questie", "Questie players asked too")
    sentParty = {}
    P:Ask()
    assert(#sentParty == 0, "not asked again at once")
    C_ChatInfo, IsInGroup, IsInRaid, GetNumGroupMembers = realChat, realGroup, realRaid, realMembers
    UnitInParty = realParty
    -- A complete quest whose objective still reads 0/1 (The Eastern Pylon, #264/#269).
    do
        local realObjectives, realComplete, realNum, realInfo, realUser =
            C_QuestLog.GetQuestObjectives,
            C_QuestLog.IsComplete,
            C_QuestLog.GetNumQuestLogEntries,
            C_QuestLog.GetInfo,
            UnitInParty
        local realGroup, realRaid, realUsers = IsInGroup, IsInRaid, P.users
        local finished, complete, inLog = false, true, { [4287] = true, [4288] = true }
        C_QuestLog.GetQuestObjectives = function(q)
            if q == 4287 then
                return {
                    {
                        text = "Eastern Crystal Pylon: 0/1",
                        type = "object",
                        finished = finished,
                        numFulfilled = 0,
                        numRequired = 1,
                    },
                }
            end
            if q == 4288 then
                return {
                    { text = "Wolves: 0/1", type = "monster", finished = false, numFulfilled = 0, numRequired = 1 },
                }
            end
            return realObjectives(q)
        end
        C_QuestLog.IsComplete = function(q) return q == 4287 and complete or false end
        C_QuestLog.GetNumQuestLogEntries = function() return 2 end
        C_QuestLog.GetInfo = function(i) return { questID = 4286 + i } end
        UnitInParty = function(name) return name:match("^Thrall") ~= nil end
        IsInGroup, IsInRaid = function() return true end, function() return false end
        P.users = { Thrall = true }
        onQuest[4287], onQuest[4288] = true, true
        FG.Routes["pylon-test"] = {
            race = 7,
            class = 8,
            faction = "Horde",
            fromLevel = 1,
            toLevel = 60,
            time = 1,
            steps = {
                { k = "objective", q = 4287, o = 1, n = "Eastern Crystal Pylon", lvl = 50 },
                { k = "grind", t = "Grind", lvl = 60 },
            },
        }
        useRoute("pylon-test")
        local step = FG.Routes["pylon-test"].steps[1]
        local step2 = { k = "objective", q = 4288, o = 1, n = "Wolves", lvl = 50 }
        local function full()
            local entry = { 2 }
            for _, q in ipairs({ 4287, 4288 }) do
                local objs = QS.Objectives(q)
                table.insert(entry, q)
                table.insert(entry, #objs)
                for _, o in ipairs(objs) do
                    for _, v in ipairs({ 0, o.typ:byte(), o.ful, o.req }) do
                        table.insert(entry, v)
                    end
                end
            end
            return QS.Serialize({ ver = "1.0.0", msgVer = 5, msgId = 12, [1] = entry })
        end
        for _, flag in ipairs({ false, true }) do
            finished = flag
            P.progress = {}
            assert(FG.Guide:IsDone(step, 1), "complete quest 0/1 (finished=" .. tostring(flag) .. "): the step is done")
            local o = QS.Objectives(4287)[1]
            assert(o.fin == true and o.ful == 1 and o.req == 1, "Questie objective reads done")
            QS:Store(full(), "Thrall")
            assert(P:Members(4287, 1, 1)[1].done == true, "the full list reads done on the other side")
            -- Order: the PWSYNC1 message first, the Questie full list last.
            P.progress = {}
            P:Store("Thrall", 4287, { "x" })
            QS:Store(full(), "Thrall")
            assert(P:Members(4287, 1, 1)[1].done == true, "still done after the Questie list")
            FG:Save("partyWait", true)
            assert(#P:Behind(4287, 1, 1) == 0, "nobody behind")
            FG:Save("partyWait", nil)
        end
        -- Not complete: as before.
        assert(not FG.Guide:IsDone(step2, 1), "an incomplete quest is not done")
        local o = QS.Objectives(4288)[1]
        assert(o.fin == false and o.ful == 0 and o.req == 1, "an incomplete objective reads 0/1")
        P.progress = {}
        QS:Store(full(), "Thrall")
        assert(P:Members(4288, 1, 1)[1].done == false, "stored as not done")
        P.progress = {}
        C_QuestLog.GetQuestObjectives, C_QuestLog.IsComplete, C_QuestLog.GetNumQuestLogEntries, C_QuestLog.GetInfo =
            realObjectives, realComplete, realNum, realInfo
        UnitInParty, IsInGroup, IsInRaid, P.users = realUser, realGroup, realRaid, realUsers
        onQuest[4287], onQuest[4288] = nil, nil
        FG.Routes["pylon-test"] = nil
    end
    -- An "R" leaves the old progress shown until its first chunk comes.
    P.progress = {}
    local realAmb = Ambiguate
    Ambiguate = function(n) return (n:gsub("%-.*", "")) end
    P:Store("Amy", 900, { "3" })
    fire("CHAT_MSG_ADDON", "PWSYNC1", "R", "PARTY", "Amy-Realm")
    assert(#P:Members(900, 1, 8) == 1, "progress kept while a refresh is under way")
    fire("CHAT_MSG_ADDON", "PWSYNC1", "900:5", "PARTY", "Amy-Realm")
    assert(P:Members(900, 1, 8)[1].have == 5, "the chunk replaces it")
    -- Tokens only go up: the first R's timer does not wipe a second R's progress.
    P.progress = {}
    runTimers()
    local refreshes = 0
    local realRefresh = FG.Guide.Refresh
    FG.Guide.Refresh = function() refreshes = refreshes + 1 end
    fire("CHAT_MSG_ADDON", "PWSYNC1", "R", "PARTY", "Amy-Realm")
    local first = P.pending.Amy
    local timer1 = timers[#timers] -- the R's own timer is the last one it queued
    fire("CHAT_MSG_ADDON", "PWSYNC1", "900:5", "PARTY", "Amy-Realm")
    assert(P.pending.Amy == nil and P.progress.Amy[900], "the chunk clears the pending token")
    fire("CHAT_MSG_ADDON", "PWSYNC1", "R", "PARTY", "Amy-Realm")
    assert(P.pending.Amy and P.pending.Amy ~= first, "a new token for the second R")
    local timer2 = timers[#timers]
    assert(timer1 ~= timer2, "one timer per R")
    timer1() -- the first R's timer: its token is no longer current
    assert(P.progress.Amy and P.progress.Amy[900], "the first timer leaves the second R's progress")
    assert(P.pending.Amy, "the second R is still pending")
    refreshes = 0
    timer2() -- the second R's own timer
    assert(P.pending.Amy == nil and P.progress.Amy[900] == nil, "the last timer clears the progress")
    assert(refreshes >= 1, "the timer redraws the guide")
    FG.Guide.Refresh = realRefresh
    -- Asked once per missing quest, until the roster changes; only once a request went out.
    local sentAsk = {}
    local c2, g2, r2, t2 = C_ChatInfo, IsInGroup, IsInRaid, GetTime
    -- The fake clock starts well past the real stub, hence past the askedAt an earlier test left
    -- in Party (the first ask here must go out). The clock restored afterwards carries on from
    -- the fake one, so it never jumps behind the last askedAt and a later ask can pass the throttle.
    local now = t2() + 100
    GetTime = function() return now end
    local function asks()
        local n = 0
        for _, t in ipairs(sentAsk) do
            if t == "?" then n = n + 1 end
        end
        return n
    end
    C_ChatInfo = { SendAddonMessage = function(_, text) table.insert(sentAsk, text) end }
    IsInGroup, IsInRaid = function() return false end, function() return false end
    P.askedFor = {}
    P:AskFor(778)
    assert(not P.askedFor[778] and asks() == 0, "nothing sent outside a group: not marked as asked")
    IsInGroup = function() return true end
    P:AskFor(777)
    P:AskFor(777)
    assert(asks() == 1 and P.askedFor[777], "exactly one ask for a missing quest")
    P:AskFor(778) -- within the throttle: a request is pending, so it counts as asked
    assert(asks() == 1 and P.askedFor[778], "a request inside the throttle marks the quest")
    fire("GROUP_ROSTER_UPDATE")
    assert(P.askedFor[777] == nil, "the flag goes with a roster change")
    -- The guide asks from events: the quest log, a roster change, the guide shown; never a redraw.
    do
        local realObjectives = C_QuestLog.GetQuestObjectives
        C_QuestLog.GetQuestObjectives = function(q)
            if q == 7102 then
                return {
                    {
                        text = "First thing: 0/4",
                        type = "monster",
                        finished = false,
                        numFulfilled = 0,
                        numRequired = 4,
                    },
                    {
                        text = "Second thing: 0/6",
                        type = "monster",
                        finished = false,
                        numFulfilled = 0,
                        numRequired = 6,
                    },
                }
            end
            return realObjectives(q)
        end
        onQuest[7102] = true
        -- No name, two objectives, o = 2: the party line is on objective 2.
        FG.Routes["ask-test"] = {
            race = 7,
            class = 8,
            faction = "Alliance",
            fromLevel = 1,
            toLevel = 60,
            time = 1,
            steps = { { k = "objective", t = "Kill things", q = 7102, o = 2, lvl = 5 } },
        }
        useRoute("ask-test")
        local realInParty = UnitInParty
        UnitInParty = function() return true end
        local saved2 = P.progress
        P.progress = {}
        P.askedFor = {}
        sentAsk = {}
        now = now + 100
        P:Store("Amy", 7102, { "3" }) -- Amy has objective 1 only: objective 2 is missing
        fire("QUEST_LOG_UPDATE")
        fire("QUEST_LOG_UPDATE")
        assert(asks() == 1, "two quest log updates, one ask: " .. asks())
        FG.Guide:Refresh()
        FG.Guide:Refresh()
        assert(asks() == 1, "a redraw sends nothing")
        fire("GROUP_ROSTER_UPDATE")
        now = now + 11
        fire("QUEST_LOG_UPDATE")
        assert(asks() == 2, "asked again after a roster change: " .. asks())
        -- Amy now has objective 2: the no-name step takes its index from `o`, nothing is missing.
        P:Store("Amy", 7102, { "1", "2" })
        fire("GROUP_ROSTER_UPDATE")
        now = now + 11
        fire("QUEST_LOG_UPDATE")
        assert(asks() == 2, "the no-name step finds objective 2 by its index: " .. asks())
        -- Shown again, however (options, key binding): one ask for a missing line.
        P.progress = {}
        FG:Save("guideShown", false)
        now = now + 11
        FG:Save("guideShown", true)
        assert(asks() == 3, "the guide shown asks once: " .. asks())
        P.progress = saved2
        UnitInParty = realInParty
        C_QuestLog.GetQuestObjectives = realObjectives
        onQuest[7102] = nil
    end
    P.askedFor = {}
    local offset = now - t2()
    GetTime = function() return t2() + offset end
    -- A redraw sends nothing.
    local before = #sentAsk
    FG.Guide:Refresh()
    assert(#sentAsk == before, "a redraw sends no addon message")
    C_ChatInfo, IsInGroup, IsInRaid = c2, g2, r2
    Ambiguate = realAmb
    P.progress = saved
    print("party lines ok")
end

-- The party line of the guide viewer (TaskView's v.party): a member's count by objective index,
-- Questie's data through the same index, the step's own index when its name matches nothing, and
-- no line when done, in a raid or with the sync off. Then the "R" timeout.
do
    local P = FG.Party
    local saved = P.progress
    local objectives, isOn, titleOf = C_QuestLog.GetQuestObjectives, C_QuestLog.IsOnQuest, C_QuestLog.GetTitleForQuestID
    local realParty, realGroup, realRaid, realAmb = UnitInParty, IsInGroup, IsInRaid, Ambiguate
    local realChat = C_ChatInfo
    local log = {
        [8801] = { { text = "Wolf Pelt: 2/8", numFulfilled = 2, numRequired = 8, finished = false } },
        [8802] = { { text = "Something Else: 1/4", numFulfilled = 1, numRequired = 4, finished = false } },
        [8803] = { { text = "Wolf Pelt: 8/8", numFulfilled = 8, numRequired = 8, finished = true } },
    }
    C_QuestLog.GetQuestObjectives = function(q) return log[q] or objectives(q) end
    C_QuestLog.IsOnQuest = function(q) return log[q] ~= nil or isOn(q) end
    C_QuestLog.GetTitleForQuestID = function(q) return log[q] and ("Party Quest " .. q) or titleOf(q) end
    UnitInParty = function(name) return name == "Amy" or name == "Questy-Realm" end
    IsInGroup, IsInRaid = function() return true end, function() return false end
    Ambiguate = function(n) return (n:gsub("%-.*", "")) end
    -- Nothing is sent when the guide asks for the party's data.
    C_ChatInfo = { SendAddonMessage = function() end }
    FG.Routes["partyline-test"] = {
        race = 7,
        class = 8,
        faction = "Alliance",
        fromLevel = 1,
        toLevel = 60,
        time = 1,
        steps = {
            { k = "objective", t = "Wolf Pelt x8", q = 8801, o = 1, n = "Wolf Pelt", lvl = 1 },
            { k = "objective", t = "Gather", q = 8802, o = 1, n = "No Such Text", lvl = 1 },
            { k = "objective", t = "Wolf Pelt x8", q = 8803, o = 1, n = "Wolf Pelt", lvl = 1 },
            { k = "grind", t = "Grind", lvl = 60 },
        },
    }
    useRoute("partyline-test")
    P.progress = {}
    local function task(q)
        FG.Guide:Go(q - 8800)
        FG.Guide:Refresh()
        for _, v in ipairs(FG.Guide.view.tasks) do
            if v.step and v.step.q == q then return v end
        end
    end
    -- A member's data: "Name (have/need)".
    P:Store("Amy", 8801, { "5" })
    local v = task(8801)
    assert(v and v.party and #v.party == 1, "the party line of the shown objective")
    assert(v.party[1].name == "Amy" and v.party[1].have == 5 and v.party[1].need == 8, "Amy (5/8)")
    -- Questie's data: an update, then a whole log, stored for a member through the same index.
    P.progress = {}
    local QS = FG.QuestieShare
    QS:Store(
        QS.Serialize({ ver = "1.0.0", msgVer = 5, msgId = 1, quest = { id = 8801, objectives = { { ful = 6 } } } }),
        "Questy-Realm"
    )
    v = task(8801)
    assert(v and v.party and v.party[1].name == "Questy" and v.party[1].have == 6, "a Questie update shown")
    P.progress = {}
    QS:Store(
        QS.Serialize({ ver = "1.0.0", msgVer = 5, msgId = 12, [1] = { 1, 8801, 1, 109, 3, 4, 8 } }),
        "Questy-Realm"
    )
    v = task(8801)
    assert(v and v.party and v.party[1].name == "Questy" and v.party[1].have == 4, "a Questie full list shown")
    -- A name matching no objective text: the step's own index (step.o) finds it.
    P.progress = {}
    P:Store("Amy", 8802, { "3" })
    v = task(8802)
    assert(v and v.party and v.party[1].have == 3 and v.party[1].need == 4, "the step.o fallback: Amy (3/4)")
    -- Done: the row is done, and the card draws no party line for a done row (v.party and not v.done).
    P.progress = {}
    P:Store("Amy", 8803, { "4" })
    v = task(8803)
    assert(v and v.done, "a done objective is a done row")
    assert(not (v.party and not v.done), "a done row draws no party line")
    -- In a raid, or with the sync off: no line.
    P:Store("Amy", 8801, { "5" })
    assert(task(8801).party, "the line is there to begin with")
    IsInRaid = function() return true end
    assert(task(8801).party == nil, "no party line in a raid")
    IsInRaid = function() return false end
    FG:Save("partySync", false)
    assert(task(8801).party == nil, "no party line with partySync off")
    FG:Save("partySync", nil)
    assert(task(8801).party, "and back")
    -- The Warsong Reports (6543) in the built Ashenvale guides (#112): on a translated client the
    -- objectives' texts hold no English NPC name, so each report step follows its own number. The
    -- quest's objectives are 1 = the Scout's update, 2 = the Runner's, 3 = the Outrider's.
    do
        local function built(file, o)
            local def
            local register = FG.Builtin.Register
            FG.Builtin.Register = function(d) def = d end
            assert(loadfile("addon/Pathwright_Guide/Builtin/" .. file))()
            FG.Builtin.Register = register
            for _, st in ipairs(def.steps) do
                if st.q == 6543 and st.k == "objective" and st.o and st.id == o then return st end
            end
        end
        local runner, scout =
            built("Ashenvale2122.lua", 12863), built("TheBarrensStonetalonMountainsAshenvale2428.lua", 12862)
        assert(runner and scout, "the built Runner and Scout steps are there")
        local translated = {}
        for i, text in ipairs({ "Actualizacion 1: 0/1", "Actualizacion 2: 0/1", "Actualizacion 3: 0/1" }) do
            translated[i] = { text = text, numFulfilled = 0, numRequired = 1, finished = false }
        end
        log[6543] = translated
        FG.Routes["warsong-test"] = {
            race = 7,
            class = 8,
            faction = "Horde",
            fromLevel = 1,
            toLevel = 60,
            time = 1,
            steps = { runner, scout, { k = "grind", t = "Grind", lvl = 60 } },
        }
        useRoute("warsong-test")
        local function followed(step)
            P.progress = {}
            -- Amy's counts tell which objective the row follows: 1, 2 and 3 for objectives 1, 2 and 3.
            P:Store("Amy", 6543, { "1", "2", "3" })
            FG.Guide:Go(step == runner and 1 or 2)
            FG.Guide:Refresh()
            for _, v in ipairs(FG.Guide.view.tasks) do
                if v.step == step then return v.party and v.party[1] and v.party[1].have end
            end
        end
        assert(followed(runner) == 2, "the Runner's step follows objective 2 on a translated client")
        assert(followed(scout) == 1, "the Scout's step follows objective 1 on a translated client")
        log[6543] = nil
    end
    -- The "R" timeout: no chunk follows, progress is cleared once the timer fires.
    P.progress = {}
    runTimers()
    P:Store("Amy", 8801, { "5" })
    fire("CHAT_MSG_ADDON", "PWSYNC1", "R", "PARTY", "Amy-Realm")
    assert(P.progress.Amy and P.progress.Amy[8801], "kept until the timer fires")
    runTimers()
    assert(P.progress.Amy and P.progress.Amy[8801] == nil, "cleared once the timer fired with no chunk")
    assert(#P:Members(8801, 1, 8) == 0, "no members left on the objective")
    -- A chunk arriving first keeps the timer from clearing it.
    fire("CHAT_MSG_ADDON", "PWSYNC1", "R", "PARTY", "Amy-Realm")
    fire("CHAT_MSG_ADDON", "PWSYNC1", "8801:7", "PARTY", "Amy-Realm")
    runTimers()
    assert(P.progress.Amy[8801] and P.progress.Amy[8801][1] == "7", "a chunk before the timer keeps its data")
    C_QuestLog.GetQuestObjectives, C_QuestLog.IsOnQuest, C_QuestLog.GetTitleForQuestID = objectives, isOn, titleOf
    UnitInParty, IsInGroup, IsInRaid, Ambiguate, C_ChatInfo = realParty, realGroup, realRaid, realAmb, realChat
    P.progress = saved
    useRoute("skip-test")
    print("party line view ok")
end

-- Death skip: done once back at the spirit healer the step stands at.
FG.Routes["deathskip-test"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 1,
    toLevel = 60,
    time = 1,
    steps = {
        { k = "deathskip", t = "Die and respawn at the spirit healer", m = 1426, x = 80, y = 20, lvl = 5 },
        { k = "deathskip", t = "Die and respawn at the spirit healer", m = 1426, x = 30.1, y = 71.3, lvl = 5 },
        { k = "grind", t = "Grind", lvl = 60 },
    },
}
useRoute("deathskip-test")
fire("QUEST_LOG_UPDATE")
runTimers()
assert(char.guide.step == 1, "far from the spirit healer: not there yet, step " .. char.guide.step)
char.guide.step = 2
fire("QUEST_LOG_UPDATE")
runTimers()
assert(char.guide.step == 3, "back at the spirit healer, step " .. char.guide.step)
print("death skip ok")

-- Group sync: a member's progress shows next to the objective.
Ambiguate = function(name) return (name:gsub("%-.*", "")) end
for _, f in ipairs(frames) do
    if f.events.CHAT_MSG_ADDON and f.OnEvent then
        f:OnEvent("CHAT_MSG_ADDON", "PWSYNC1", "R", "PARTY", "Pata-Realm")
        f:OnEvent("CHAT_MSG_ADDON", "PWSYNC1", "7101:3;33:x", "PARTY", "Pata-Realm")
    end
end
assert(FG.Party:Suffix(7101, 1, 8):find("Pata 3", 1, true), "party progress shown: " .. FG.Party:Suffix(7101, 1, 8))
print("party ok")

do
    -- Group guide: the same guide for two players, Pata (the warrior it is planned for) and us.
    local sentMessages = {}
    C_ChatInfo = { SendAddonMessage = function(prefix, message) table.insert(sentMessages, message) end }
    IsInGroup = function() return true end
    UnitInParty = function(name) return name == "Pata" end
    local function fromPata(message)
        for _, f in ipairs(frames) do
            if f.events.CHAT_MSG_ADDON and f.OnEvent then
                f:OnEvent("CHAT_MSG_ADDON", "PWGRP1", message, "PARTY", "Pata-Realm")
            end
        end
    end
    FG.Routes["group-test"] = {
        race = 7,
        class = 1,
        faction = "Alliance",
        fromLevel = 12,
        toLevel = 14,
        time = 7,
        spells = { 100 },
        classSpells = { [8] = { 200 } },
        players = { { n = "Pata-Realm", race = 1, class = 1 }, { n = "Brouz-Realm", race = 7, class = 8 } },
        syncMax = 1,
        steps = {
            {
                k = "accept",
                t = "Accept A",
                q = 901,
                m = 1426,
                x = 10,
                y = 10,
                lvl = 12,
                px = 0,
                gp = { 12, 0, 12, 100 },
            },
            {
                k = "accept",
                t = "Accept B",
                q = 902,
                m = 1426,
                x = 50,
                y = 50,
                lvl = 12,
                px = 0,
                mb = 1,
                gp = { 12, 0, 12, 100 },
            },
            {
                k = "train",
                t = "Train",
                m = 1426,
                x = 30.1,
                y = 71.3,
                n = "Thran Khorman",
                sp = { 100 },
                lvl = 12,
                gp = { 12, 0, 12, 100 },
            },
            { k = "grind", t = "Pata catches up", lvl = 13, mb = 1, gp = { 13, 50, 13, 100 } },
            { k = "accept", t = "Accept C", q = 903, m = 1426, x = 90, y = 90, lvl = 13, gp = { 13, 50, 13, 100 } },
        },
    }
    completed[902] = true -- we did quest B already: it is Pata's only
    playerLevel = 12
    UnitXP = function() return 100 end
    useRoute("group-test")
    local adapted = FG.Guide:Route()
    assert(adapted.steps[1].lvl == 12 and adapted.steps[1].px == 100, "our own planned XP")
    assert(#adapted.spells == 1 and adapted.spells[1] == 200, "our class's spells")
    assert(#adapted.checkpoints == 0, "no skipping ahead alone")
    assert(
        adapted.steps[3].n == "Marryk Nurribit" and adapted.steps[3].sp == nil,
        "our own class trainer: " .. tostring(adapted.steps[3].n)
    )
    fromPata("S:7:5:1:12:0:8800")
    onQuest[901] = true
    FG.Guide:Advance()
    assert(char.guide.step == 1, "taken, but Pata has not: we wait for Pata, step " .. char.guide.step)
    -- The party is told the first step we have not done ourselves, not the one we wait on: two
    -- players done never wait on each other.
    FG.Group:Tick(FG.Guide:OwnStep())
    assert(sentMessages[#sentMessages]:find("^S:7:5:2:12:100:"), "our own step told: " .. sentMessages[#sentMessages])
    fromPata("S:7:5:2:12:0:8800")
    assert(char.guide.step == 2, "Pata's quest: we wait for Pata, step " .. char.guide.step)
    fromPata("S:7:5:3:12:0:8800")
    assert(char.guide.step == 3, "Pata past it: on, step " .. char.guide.step)
    char.guide.marks[3] = true
    FG.Guide:Advance()
    assert(char.guide.step == 3, "trained, Pata not yet, step " .. char.guide.step)
    fromPata("S:7:5:4:12:0:8800")
    assert(char.guide.step == 4, "Pata catching up: we wait, step " .. char.guide.step)
    fromPata("S:7:5:4:13:60:9400")
    assert(char.guide.step == 5, "Pata caught up, step " .. char.guide.step)
    FG.Guide:SkipCurrent()
    assert(char.guide.step == 5, "marked done by us only: still on it, step " .. char.guide.step)
    local told = false
    for _, m in ipairs(sentMessages) do
        if m:find("^Q:7:5:1:.*903") then told = true end
    end
    assert(told, "our marks told to the party")
    fromPata("Q:7:5:1:903")
    assert(char.guide.step == 6, "marked done by everyone: passed, step " .. char.guide.step)
    -- Pata gone: our marks are enough.
    UnitInParty = function() return false end
    assert(FG.Group:SkipShared(adapted.steps[5], 5), "alone, our marks are enough")
    sentMessages, IsInGroup, UnitInParty, playerLevel = {}, function() return false end, nil, 1
    UnitXP = function() return 0 end
    onQuest[901], completed[902] = nil, nil
    print("group guide ok")
end

do
    -- A group guide made for characters the app had no profile of: we are the player of our
    -- race and class, with our own professions; with two of them, the one chosen in the options.
    local skinning = { key = "skinning", name = "Skinning", line = 393, target = 150, start = 10, curve = {} }
    local function group(players)
        local rewards = #players == 2 and { 0, 100 } or { 0, 100, 103 }
        return {
            race = 1,
            class = 1,
            faction = "Alliance",
            fromLevel = 1,
            toLevel = 3,
            time = 8,
            professions = {},
            players = players,
            syncMax = 1,
            steps = {
                { k = "accept", t = "Accept A", q = 901, m = 1429, x = 50, y = 50, lvl = 1, gp = { 1, 0, 1, 0, 1, 0 } },
                { k = "turnin", t = "Turn in A", q = 901, lvl = 1, rx = 100, rxp = rewards },
            },
        }
    end
    FG.Routes["group-new"] = group({
        { n = "Player 1", race = 1, class = 1, professions = {} },
        { n = "Player 2", race = 7, class = 8, professions = { skinning } },
    })
    assert(FG.Import.Fits(FG.Routes["group-new"]), "a guide of a group we are in fits us")
    useRoute("group-new")
    assert(FG.Group:Active() and not FG.Group:Choices(), "found by race and class")
    assert(FG.Guide:Route().professions[1].key == "skinning", "our own professions")
    assert(FG.Guide:Route().steps[2].rx == 100, "our own quest reward")
    FG.Routes["group-twins"] = group({
        { n = "Player 1", race = 1, class = 1, professions = {} },
        { n = "Player 2", race = 7, class = 8, professions = {} },
        { n = "Player 3", race = 7, class = 8, professions = { skinning } },
    })
    useRoute("group-twins")
    local choices, me = FG.Group:Choices()
    assert(choices and #choices == 2 and me == nil and not FG.Group:Active(), "two of us: to choose")
    FG.Group:Choose(2)
    assert(FG.Group:Active() and select(2, FG.Group:Choices()) == 2, "the one chosen")
    assert(FG.Guide:Route().professions[1].key == "skinning", "the chosen player's professions")
    assert(FG.Guide:Route().steps[2].rx == 103, "the chosen player's buffed quest reward")
    FG.Group:Choose(1)
    assert(FG.Guide:Route().steps[2].rx == 100, "changing player changes its reward")
    FG.Group:Choose(2)
    useRoute("group-new")
    useRoute("group-twins")
    assert(select(2, FG.Group:Choices()) == 2, "the choice is kept for the guide")
    FG.Routes["group-new"], FG.Routes["group-twins"] = nil, nil
    useRoute(nil)
    print("group guide for new characters ok")
end

-- Merchant: grey items are sold.
local sold = 0
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and 2 or 0 end,
    GetContainerItemInfo = function(_, slot)
        return { itemID = 100 + slot, quality = slot == 1 and 0 or 2, stackCount = 1 }
    end,
    UseContainerItem = function() sold = sold + 1 end,
}
C_Item = C_Item or {}
C_Item.GetItemInfo = function() return "Item", nil, nil, nil, nil, nil, nil, nil, nil, nil, 5 end
CanMerchantRepair = function() return false end
for _, f in ipairs(frames) do
    if f.events.MERCHANT_SHOW and f.OnEvent then f:OnEvent("MERCHANT_SHOW") end
end
assert(sold == 1, "one grey item sold, got " .. sold)
print("merchant ok")

-- The toolstrip's trash can: grey items without TSM, the cheapest stack first; a plain click (or a key)
-- destroys nothing, Shift-click destroys that stack, right-click keeps it for good.
do
    local bag = {
        { itemID = 201, quality = 0, stackCount = 2 }, -- 2 x 5 copper
        { itemID = 202, quality = 0, stackCount = 1 }, -- 1 x 5 copper: the cheapest
        { itemID = 203, quality = 1, stackCount = 1 }, -- white: never offered
        { itemID = 204, quality = 0, stackCount = 3 }, -- 3 x 5 copper
    }
    local realContainer, cursor, deleted = C_Container, nil, {}
    C_Container = {
        GetContainerNumSlots = function(b) return b == 0 and #bag or 0 end,
        GetContainerItemInfo = function(b, slot) return b == 0 and bag[slot] or nil end,
        PickupContainerItem = function(_, slot) cursor = bag[slot] end,
    }
    CursorHasItem = function() return cursor ~= nil end
    DeleteCursorItem = function()
        for slot, item in pairs(bag) do
            if item == cursor then bag[slot] = false end
        end
        table.insert(deleted, cursor.itemID)
        cursor = nil
    end
    local function Ids()
        local out = {}
        for _, j in ipairs(FG.Toolstrip.Junk()) do
            table.insert(out, j.id)
        end
        return table.concat(out, ",")
    end
    assert(Ids() == "202,201,204", "grey items only, cheapest first: " .. Ids())
    local trash
    for i = #frames, 1, -1 do
        if frames[i]:GetName() == "PathwrightTrash" then trash = trash or frames[i] end
    end
    assert(trash and trash.OnClick, "the trash can")
    local savedCurrency = C_CurrencyInfo
    C_CurrencyInfo = { GetCoinTextureString = function(value) return "coins(" .. value .. ")" end }
    trash.OnEnter(trash)
    C_CurrencyInfo = savedCurrency
    assert(GameTooltip.lines[2]:find("coins(5)", 1, true), "first stack uses the native coin formatter")
    assert(GameTooltip.lines[#GameTooltip.lines]:find("coins(15)", 1, true), "other stacks show their total value")
    assert(GameTooltip.lines[1] == "Maj+clic pour détruire :", "its tooltip: " .. tostring(GameTooltip.lines[1]))
    trash.OnClick(trash, "LeftButton")
    assert(#deleted == 0, "a plain click destroys nothing")
    IsShiftKeyDown = function() return true end
    trash.OnClick(trash, "LeftButton")
    IsShiftKeyDown = function() return false end
    assert(deleted[1] == 202 and #deleted == 1 and Ids() == "201,204", "Shift-click destroyed the cheapest")
    trash.OnClick(trash, "RightButton")
    assert(Ids() == "204" and #deleted == 1, "right-click kept the next one: " .. Ids())
    assert(FG.Guide:State().keptJunk[201], "kept for this character")
    -- Each unit vendors for 5 copper. Use the exact item variant and compare full stacks.
    local oldTSM, oldKeep = TSM_API, FG.Guide.ItemsToKeep
    local quote = 10
    TSM_API = {
        ToItemString = function(link) return link == "white variant" and "i:203:42" or nil end,
        GetCustomPriceValue = function(source, item)
            assert(source == "DBMarket")
            if item == "i:203:42" then return quote end
            if item == "i:208" then error("TSM still loading") end
            return 10
        end,
    }
    FG.Guide.ItemsToKeep = function() return { { id = 206 } } end
    bag = {
        { itemID = 203, quality = 1, hyperlink = "white variant", stackCount = 2 },
        { itemID = 204, quality = 0, stackCount = 6 },
        { itemID = 205, quality = 1 }, -- quest class
        { itemID = 206, quality = 1 }, -- reserved by guide
        { itemID = 207, quality = 1 }, -- bag marks this as a quest item
        { itemID = 208, quality = 1 }, -- API error
        { itemID = 209, quality = 2 },
    }
    for _, id in ipairs({ 203, 206, 207, 208, 209 }) do
        itemClasses[id] = 7
    end
    C_Container.GetContainerItemQuestInfo = function(_, slot) return { isQuestItem = slot == 5 } end
    assert(Ids() == "203,204", "white at twice vendor qualifies")
    local j = FG.Toolstrip.Junk()[1]
    assert(j.market == 20 and j.vendor == 10 and j.value == 20, "whole stack prices")
    quote = 2
    assert(FG.Toolstrip.Junk()[1].value == 10, "rank by vendor when it pays more")
    trash.OnEnter(trash)
    quote = 11
    IsShiftKeyDown = function() return true end
    trash.OnClick(trash, "LeftButton")
    assert(#deleted == 1 and Ids() == "204", "rising price removes white without deleting a different stack")
    quote = nil
    assert(Ids() == "204", "missing quote excludes white")
    quote = 0
    assert(Ids() == "204", "zero quote excludes white")
    quote = 10
    trash.OnEnter(trash)
    trash.OnClick(trash, "RightButton")
    assert(Ids() == "204", "kept white excluded")
    FG.Guide:State().keptJunk[203] = nil
    trash.OnEnter(trash)
    trash.OnClick(trash, "LeftButton")
    assert(#deleted == 2 and deleted[2] == 203, "shift-click destroys eligible white stack")
    IsShiftKeyDown = function() return false end
    TSM_API, FG.Guide.ItemsToKeep = oldTSM, oldKeep
    for _, id in ipairs({ 203, 206, 207, 208, 209 }) do
        itemClasses[id] = nil
    end
    FG.Guide:State().keptJunk = nil
    C_Container, CursorHasItem, DeleteCursorItem = realContainer, nil, nil
end
print("trash can ok")

-- Quest mobs' nameplates: a sword or a money bag with the count, read from the game's own unit
-- tooltip, then a green check once done; dimmed when tagged by someone else.
do
    local saved = {
        tooltip = C_TooltipInfo,
        plate = C_NamePlate,
        objectives = C_QuestLog.GetQuestObjectives,
        onQuest = C_QuestLog.IsOnQuest,
        name = UnitName,
        tapped = UnitIsTapDenied,
    }
    Enum = Enum or {}
    Enum.TooltipDataLineType = { QuestObjective = 8, QuestTitle = 17, QuestPlayer = 18 }
    local plates, lines, names, tapped = {}, {}, {}, {}
    C_NamePlate = {
        GetNamePlateForUnit = function(unit) return plates[unit] end,
        GetNamePlates = function()
            local list = {}
            for unit, plate in pairs(plates) do
                plate.namePlateUnitToken = unit
                table.insert(list, plate)
            end
            return list
        end,
    }
    local realExists = UnitExists
    UnitExists = function(unit) return plates[unit] ~= nil or realExists(unit) end
    C_TooltipInfo = { GetUnit = function(unit) return { lines = lines[unit] or {} } end }
    UnitName = function(unit) return names[unit] or "Brouz" end
    UnitIsTapDenied = function(unit) return tapped[unit] or false end
    local objectives = {
        [5001] = {
            {
                text = "Kobold Vermin slain: 3/10",
                type = "monster",
                finished = false,
                numFulfilled = 3,
                numRequired = 10,
            },
            { text = "Candle: 1/8", type = "item", finished = false, numFulfilled = 1, numRequired = 8 },
        },
    }
    C_QuestLog.GetQuestObjectives = function(q) return objectives[q] end
    C_QuestLog.IsOnQuest = function(q) return objectives[q] ~= nil end
    local function Title(q) return { type = 17, id = q } end
    local function Objective(text, done, have, need)
        return { type = 8, leftText = text, completed = done, numFulfilled = have, numRequired = need }
    end
    local np = FG.Nameplates
    plates.nameplate1 = CreateFrame("Frame", nil, UIParent)
    names.nameplate1 = "Kobold Vermin"
    lines.nameplate1 = { Title(5001), Objective("Kobold Vermin slain: 3/10", false, 3, 10) }
    np:Update("nameplate1")
    local mark = np.marks.nameplate1
    assert(mark and mark:IsShown() and mark.progress.kind == "kill", "a sword on a mob to kill")
    -- A plate the game will not let us measure still takes the mark; a forbidden one does not.
    plates.nameplate1.IsAnchoringRestricted = function() return true end
    np:Update("nameplate1")
    assert(np.marks.nameplate1, "marked though measuring it is restricted")
    plates.nameplate1.IsForbidden = function() return true end
    np:Update("nameplate1")
    assert(not np.marks.nameplate1, "no mark on a forbidden plate")
    plates.nameplate1.IsForbidden, plates.nameplate1.IsAnchoringRestricted = nil, nil
    np:Update("nameplate1")
    mark = np.marks.nameplate1
    assert(np.Count(mark.progress) == "3/10" and mark.count.text == "3/10", "its count")
    -- In a group the tooltip lists each member's progress under their name: our count is ours, a
    -- party member listed first (at 7/10) changes nothing.
    lines.nameplate1 = {
        Title(5001),
        { type = 18, leftText = "Amy" },
        Objective("Kobold Vermin slain: 7/10", false, 7, 10),
        { type = 18, leftText = "Brouz" },
        Objective("Kobold Vermin slain: 3/10", false, 3, 10),
    }
    np:Update("nameplate1")
    assert(np.Count(np.marks.nameplate1.progress) == "3/10", "our own count, not a party member's")
    lines.nameplate1 =
        { Title(5001), { type = 18, leftText = "Amy" }, Objective("Kobold Vermin slain: 7/10", false, 7, 10) }
    np:Update("nameplate1")
    local only = np.marks.nameplate1
    assert(
        not only or only.progress.owner or np.Count(only.progress) ~= "7/10",
        "only a party member's row: their count never shown as ours"
    )
    lines.nameplate1 = { Title(5001), Objective("Kobold Vermin slain: 3/10", false, 3, 10) }
    np:Update("nameplate1")
    mark = np.marks.nameplate1
    -- A mob that drops a quest item: the money bag.
    plates.nameplate2 = CreateFrame("Frame", nil, UIParent)
    names.nameplate2 = "Kobold Tunneler"
    lines.nameplate2 = { Title(5001), Objective("Candle: 1/8", false, 1, 8) }
    np:Update("nameplate2")
    assert(np.marks.nameplate2.progress.kind == "loot", "a money bag on a mob that drops a quest item")
    local group, members, inParty = IsInGroup, GetNumSubgroupMembers, UnitInParty
    IsInGroup = function() return true end
    GetNumSubgroupMembers = function() return 1 end
    names.party1 = "Pata"
    UnitInParty = function(name) return name == "Pata" end
    local friend = { type = 18, leftText = "Pata" }
    local friendLoot = Objective("Candle: 6/8", false, 6, 8)
    lines.nameplate2 = { Title(5001), friend, friendLoot }
    np:Update("nameplate2")
    local lootMark = np.marks.nameplate2
    assert(lootMark.count.text == "1/8" and lootMark.owner.text == "", "own drop count wins over a party line")
    objectives[5001][2].finished = true
    np:Refresh()
    runTimers()
    assert(lootMark.count.text == "6/8" and lootMark.owner.text == "Pata" and lootMark.progress.kind == "loot")
    lines.nameplate2 = {}
    FG.Party:Store("Pata", 5001, { "x", "5" })
    np:Update("nameplate2")
    assert(lootMark.count.text == "5/8" and lootMark.owner.text == "Pata", "synced count for a known drop")
    FG.Party:Forget("Pata", 5001)
    np:Update("nameplate2")
    assert(lootMark.progress.done and lootMark.owner.text == "", "finished check clears the name")
    lines.nameplate2 = { Title(5002), friend, Objective("Tunneler slain: 4/10", false, 4, 10) }
    np:Update("nameplate2")
    assert(lootMark.count.text == "4/10" and lootMark.owner.text == "Pata", "party-only quest with an identified owner")
    lines.nameplate2 = {
        Title(5002),
        friend,
        Objective("Tunneler slain: 4/10", false, 4, 10),
        Title(5001),
        Objective("Candle: 1/8", false, 1, 8),
    }
    objectives[5001][2].finished = false
    np:Refresh()
    runTimers()
    assert(lootMark.count.text == "1/8" and lootMark.owner.text == "", "later personal objective takes priority")
    lines.nameplate2 = { Title(5001), Objective("Candle: 1/8", false, 1, 8) }
    IsInGroup, GetNumSubgroupMembers, UnitInParty = group, members, inParty
    -- Tagged by another player: dimmed.
    tapped.nameplate2 = true
    np:Update("nameplate2")
    assert(np.marks.nameplate2.tapped and np.marks.nameplate2:GetAlpha() < 1, "dimmed when tagged by someone else")
    FG:Save("questNameplatesTapped", false)
    np:Update("nameplate2")
    assert(np.marks.nameplate2:GetAlpha() == 1, "not dimmed when not asked")
    FG:Save("questNameplatesTapped", nil)
    -- Every objective done: the check, no count.
    objectives[5001][1].finished, objectives[5001][1].numFulfilled = true, 10
    lines.nameplate1 = { Title(5001), Objective("Kobold Vermin slain: 10/10", true, 10, 10) }
    np:Update("nameplate1")
    assert(np.marks.nameplate1.progress.done and np.marks.nameplate1.count.text == "", "the check once done")
    -- The game stops listing a finished objective: the check stays (the mob was seen with it).
    objectives[5001][1].text = "Kobold Vermin slain: 10/10"
    lines.nameplate1 = {}
    fire("QUEST_LOG_UPDATE")
    runTimers()
    assert(np.marks.nameplate1 and np.marks.nameplate1.progress.done, "still the check once the game stops listing it")
    -- Not on our quests: nothing; secret values (instances on WoW Forever): nothing either.
    plates.nameplate3 = CreateFrame("Frame", nil, UIParent)
    names.nameplate3 = "Stray Wolf"
    np:Update("nameplate3")
    assert(not np.marks.nameplate3, "no mark on a mob of no quest")
    local secret = issecretvalue
    issecretvalue = function() return true end
    np:Update("nameplate2")
    assert(not np.marks.nameplate2, "nothing from secret values")
    issecretvalue = secret
    -- Turned off: the marks go.
    FG:Save("questNameplates", false)
    np:Update("nameplate1")
    assert(not np.marks.nameplate1, "no mark when turned off")
    FG:Save("questNameplates", nil)
    C_TooltipInfo, C_NamePlate, UnitName, UnitIsTapDenied = saved.tooltip, saved.plate, saved.name, saved.tapped
    UnitExists = realExists
    C_QuestLog.GetQuestObjectives, C_QuestLog.IsOnQuest = saved.objectives, saved.onQuest
end
print("nameplates ok")

-- Our progress for the group's Questie players, in Questie's own messages (prefix "questie").
do
    local share = FG.QuestieShare
    local p = {
        ver = "1.0.0",
        msgVer = 5,
        msgId = 1,
        quest = { id = 783, objectives = { { id = 6, typ = "m", ful = 3, req = 10 } } },
    }
    local wire = share.Serialize(p)
    assert(not wire:find("\0", 1, true), "no zero byte on the wire")
    local back = share.Deserialize(wire)
    assert(back.msgId == 1 and back.quest.objectives[1].ful == 3 and back.quest.objectives[1].typ == "m", "read back")
    assert(share.Deserialize("not a packet") == nil, "garbage refused")

    local saved = {
        group = IsInGroup,
        raid = IsInRaid,
        members = GetNumGroupMembers,
        chat = C_ChatInfo,
        addons = C_AddOns,
        count = C_QuestLog.GetNumQuestLogEntries,
        info = C_QuestLog.GetInfo,
        objectives = C_QuestLog.GetQuestObjectives,
        party = UnitInParty,
    }
    local sent = {}
    C_ChatInfo = {
        SendAddonMessage = function(prefix, message, channel, target)
            table.insert(
                sent,
                { prefix = prefix, packet = share.Deserialize(message), channel = channel, target = target }
            )
        end,
    }
    local questieHere = false
    C_AddOns = { IsAddOnLoaded = function(name) return name == "Questie" and questieHere end }
    IsInGroup, IsInRaid, GetNumGroupMembers =
        function() return true end, function() return false end, function() return 3 end
    UnitInParty = function(name) return name == "Friend" end
    local log = { 7101 }
    local progress = { [7101] = 2 }
    C_QuestLog.GetNumQuestLogEntries = function() return #log end
    C_QuestLog.GetInfo = function(i) return { questID = log[i], title = "Q", level = 5 } end
    C_QuestLog.GetQuestObjectives = function(q)
        return {
            {
                text = "Kobold Vermin slain",
                type = "monster",
                finished = false,
                numFulfilled = progress[q],
                numRequired = 8,
            },
        }
    end
    share.sent = {}
    share:Update(true)
    assert(#sent == 0, "the log taken as it is, nothing sent")
    progress[7101] = 3
    share:Update()
    local update = sent[1]
    assert(update and update.prefix == "questie" and update.channel == "PARTY", "a progress change sent to the party")
    assert(
        update.packet.msgId == 1 and update.packet.msgVer == 5 and update.packet.ver == "1.0.0",
        "as Questie's message 1"
    )
    local o = update.packet.quest.objectives[1]
    assert(update.packet.quest.id == 7101 and o.ful == 3 and o.req == 8 and o.typ == "m", "its objective")
    assert(o.id == 6, "the mob's ID from the guide: " .. tostring(o.id))
    share:Update()
    assert(#sent == 1, "nothing again while nothing changed")
    -- A friend's Questie asks for our quests: the whole log, whispered back (message 12).
    local request = share.Serialize({ ver = "12.12.0", msgVer = 5, msgId = 11 })
    share:Receive(request, "PARTY", "Friend")
    local reply = sent[2]
    assert(reply and reply.channel == "WHISPER" and reply.target == "Friend" and reply.packet.msgId == 12, "answered")
    local block = reply.packet[1]
    assert(block[1] == 1 and block[2] == 7101 and block[3] == 1 and block[4] == 6, "the quest and its objective")
    assert(block[5] == ("m"):byte() and block[6] == 3 and block[7] == 8, "its type and counts")
    share:Receive(request, "PARTY", "Stranger")
    assert(#sent == 2, "not answered outside the group")
    -- The quest gone from the log: message 2.
    log = {}
    share:Update()
    assert(sent[3] and sent[3].packet.msgId == 2 and sent[3].packet.id == 7101, "a quest gone: message 2")
    -- Questie runs here too: it shares already, we send nothing.
    questieHere = true
    log, progress[7101] = { 7101 }, 4
    share:Update()
    share:Receive(request, "PARTY", "Friend")
    assert(#sent == 3, "nothing sent while Questie runs here")
    questieHere = false
    FG:Save("questieShare", false)
    progress[7101] = 5
    share:Update()
    assert(#sent == 3, "nothing sent when turned off")
    FG:Save("questieShare", nil)
    share.sent = {}
    IsInGroup, IsInRaid, GetNumGroupMembers, C_ChatInfo, C_AddOns =
        saved.group, saved.raid, saved.members, saved.chat, saved.addons
    C_QuestLog.GetNumQuestLogEntries, C_QuestLog.GetInfo, C_QuestLog.GetQuestObjectives =
        saved.count, saved.info, saved.objectives
    UnitInParty = saved.party
end
print("questie sharing ok")

-- Merchant, WoW Forever: the item a quest wants is read with C_MerchantFrame (the old
-- GetMerchantItemInfo is gone) and bought.
do
    local realPurchases, realMoney = FG.Guide.Purchases, GetMoney
    local bought = 0
    FG.Guide.Purchases = function() return { [5000] = 2 } end
    GetMoney = function() return 1000 end
    GetMerchantNumItems = function() return 1 end
    GetMerchantItemID = function() return 5000 end
    C_MerchantFrame = {
        GetItemInfo = function() return { price = 10, stackCount = 1, numAvailable = -1 } end,
    }
    BuyMerchantItem = function() bought = bought + 1 end
    fire("MERCHANT_SHOW")
    assert(bought == 2, "two bought for the quest, got " .. bought)
    FG.Guide.Purchases, GetMoney = realPurchases, realMoney
    GetMerchantNumItems, GetMerchantItemID, C_MerchantFrame, BuyMerchantItem = nil, nil, nil, nil
end
print("merchant quest items ok")

-- Merchant supplies on a client without the global GetItemCount (only C_Item.GetItemCount).
do
    local realGet, realMoney, realOpt = GetItemCount, GetMoney, FG.Get
    local bought, carried = 0, 5
    GetItemCount = nil
    local realCI = C_Item.GetItemCount
    C_Item.GetItemCount = function(id) return id == 4540 and carried or 0 end
    GetMoney = function() return 100000 end
    FG.Get = function(self, k)
        if k == "autoSupplies" then return true end
        if k == "suppliesFood" then return 8 end
        if k == "autoSellJunk" or k == "autoRepair" then return false end
        return realOpt(self, k)
    end
    GetMerchantNumItems = function() return 1 end
    GetMerchantItemID = function() return 4540 end
    GetMerchantItemMaxStack = function() return 20 end
    C_MerchantFrame = { GetItemInfo = function() return { price = 10, stackCount = 1, numAvailable = -1 } end }
    BuyMerchantItem = function(_, n) bought = bought + (n or 1) end
    local before = {}
    for msg, n in pairs(PathwrightDB.errors or {}) do
        before[msg] = n
    end
    fire("MERCHANT_SHOW")
    for msg, n in pairs(PathwrightDB.errors or {}) do
        assert(before[msg] == n, "merchant handler raised: " .. msg)
    end
    assert(bought == 3, "supplies bought with only C_Item.GetItemCount, got " .. bought)
    GetItemCount, GetMoney, FG.Get, C_Item.GetItemCount = realGet, realMoney, realOpt, realCI
    GetMerchantNumItems, GetMerchantItemID, GetMerchantItemMaxStack, C_MerchantFrame, BuyMerchantItem =
        nil, nil, nil, nil, nil
end
print("merchant supplies without GetItemCount ok")

-- Merchant supplies, food and water: only the best tier the character can use is bought, never
-- an item above its level nor one of a tier below; every item of that tier in the bags counts
-- toward the amount to keep, whichever it is.
do
    local saved = {
        level = playerLevel,
        class = UnitClass,
        money = GetMoney,
        get = FG.Get,
        count = FG.ItemCount,
        info = FG.ItemInfo,
        instant = FG.ItemInfoInstant,
        spell = GetItemSpell,
        spellInfo = GetSpellInfo,
        cSpell = C_Spell,
        container = C_Container,
        cItemSpell = C_Item and C_Item.GetItemSpell,
    }
    if C_Item then C_Item.GetItemSpell = nil end
    C_Spell = nil
    GetSpellInfo = function(id)
        return id == 433 and "Food" or id == 430 and "Drink" or id == 167152 and "Refreshment" or nil
    end
    -- Items the addon has no list of: another water and another food of level 45, a food of
    -- level 55, a potion, and one the game has not loaded yet.
    local items = {
        [99001] = { "Starfall Dew", 45, "Drink" },
        [99002] = { "Roasted Quail", 45, "Food" },
        [99003] = { "Sunfruit", 55, "Food" },
        [99004] = { "Minor Potion", 5, "Healing Potion" },
        [99005] = { "Late Loaf", 45, "Food" },
        [99007] = { "Conjured Feast", 45, "Refreshment" },
    }
    local loaded = { [99001] = true, [99002] = true, [99003] = true, [99004] = true, [99007] = true }
    FG.ItemInfoInstant = function(id) return id, nil, nil, nil, 134400, items[id] and 0 or 12, 0 end
    FG.ItemInfo = function(id)
        local it = items[id]
        if it and loaded[id] then return it[1], nil, 1, 1, it[2] end
        if not it then return "item " .. tostring(id) end
        return nil
    end
    GetItemSpell = function(id) return items[id] and items[id][3] or nil end
    local bags, class, want = {}, "MAGE", { suppliesFood = 40, suppliesWater = 40 }
    FG.ItemCount = function(id) return bags[id] or 0 end
    C_Container = {
        GetContainerNumSlots = function(bag) return bag == 0 and 40 or 0 end,
        GetContainerItemInfo = function(_, slot)
            local n = 0
            for id, count in pairs(bags) do
                n = n + 1
                if n == slot then return { itemID = id, stackCount = count } end
            end
            return nil
        end,
    }
    UnitClass = function() return "Class", class end
    GetMoney = function() return 10000000 end
    FG.Get = function(self, k)
        if k == "autoSupplies" then return true end
        if want[k] ~= nil then return want[k] end
        if k == "autoSellJunk" or k == "autoRepair" then return false end
        return saved.get(self, k)
    end
    local sold, bought
    GetMerchantNumItems = function() return #sold end
    GetMerchantItemID = function(i) return sold[i].id end
    GetMerchantItemMaxStack = function() return 20 end
    C_MerchantFrame = {
        GetItemInfo = function(i)
            return { price = sold[i].price or 100, stackCount = sold[i].each or 1, numAvailable = sold[i].left or -1 }
        end,
    }
    BuyMerchantItem = function(i, n) bought[sold[i].id] = (bought[sold[i].id] or 0) + (n or 1) end
    local function visit(level, stock, carried)
        playerLevel, sold, bags, bought = level, stock, carried or {}, {}
        fire("MERCHANT_SHOW")
        runTimers()
        fire("MERCHANT_CLOSED")
        return bought
    end
    local function none(t)
        for _ in pairs(t) do
            return false
        end
        return true
    end

    -- 23 of one water of level 45, 40 to keep: 17 of the merchant's other water of that tier.
    local got = visit(50, { { id = 8766 } }, { [99001] = 23 })
    assert(got[8766] == 17, "17 more water, not 40: " .. tostring(got[8766]))
    -- The same the other way round: the merchant's water is one we have no list of.
    got = visit(50, { { id = 99001 } }, { [8766] = 23 })
    assert(got[99001] == 17, "an unlisted water is bought to the same amount: " .. tostring(got[99001]))
    -- Food of the tier, whatever it is: bread, meat and one we have no list of all count.
    got = visit(50, { { id = 99002 } }, { [8950] = 30, [8952] = 5 })
    assert(got[99002] == 5 and got[8766] == nil, "35 of the tier carried: 5 more, " .. tostring(got[99002]))
    got = visit(50, { { id = 8950 } }, { [99002] = 40 })
    assert(none(got), "the amount is there already: nothing")
    -- A merchant with nothing of the best tier: nothing, however little is carried.
    got = visit(50, { { id = 4601 }, { id = 1645 }, { id = 159 } }, {})
    assert(none(got), "food and water of a lower tier are never bought")
    -- Never an item above the character's level: at 44 the level 35 water, and the level 45
    -- water in the bags, which cannot be drunk, does not count.
    got = visit(44, { { id = 8766 }, { id = 1645 } }, { [8766] = 10 })
    assert(got[1645] == 40 and got[8766] == nil, "the water of its level: " .. tostring(got[1645]))
    -- Food of a lower tier in the bags does not count toward the amount of the best one.
    got = visit(50, { { id = 8950 } }, { [4601] = 60 })
    assert(got[8950] == 40, "lower food carried is not the tier's: " .. tostring(got[8950]))
    -- What is neither food nor water is never bought, at any level.
    got = visit(10, { { id = 99004 }, { id = 4541 } }, {})
    assert(got[99004] == nil and got[4541] == 40, "a potion is not food")
    -- A merchant selling a tier above those every game has: that one, and the food of level 45
    -- carried is then of a tier below.
    got = visit(58, { { id = 99003 }, { id = 8950 } }, { [8950] = 30 })
    assert(got[99003] == 40 and got[8950] == nil, "the higher tier this merchant sells: " .. tostring(got[99003]))
    -- Without it, level 45 is the best there is: 10 more.
    got = visit(58, { { id = 8950 } }, { [8950] = 30 })
    assert(got[8950] == 10, "the last common tier above level 45: " .. tostring(got[8950]))
    -- Sold five at a time: whole lots, never above the amount to keep.
    got = visit(50, { { id = 8950, each = 5, price = 500 } }, { [8952] = 33 })
    assert(got[8950] == 5, "7 missing, sold by five: one lot, " .. tostring(got[8950]))
    -- A merchant with few left sells only those.
    got = visit(50, { { id = 8950, left = 6 } }, {})
    assert(got[8950] == 6, "a limited stock: " .. tostring(got[8950]))
    -- Two items of the tier here: the one already carried, which stacks.
    got = visit(50, { { id = 8950 }, { id = 8952 } }, { [8952] = 12 })
    assert(got[8952] == 28 and got[8950] == nil, "the one carried: " .. tostring(got[8952]))
    -- What restores health and mana at once counts as food and as water, and is not bought.
    got = visit(50, { { id = 8950 }, { id = 8766 }, { id = 99007 } }, { [99007] = 25 })
    assert(
        got[8950] == 15 and got[8766] == 15 and got[99007] == nil,
        "a mage's table counts for both: " .. tostring(got[8950])
    )
    -- A warrior buys no water.
    class = "WARRIOR"
    got = visit(50, { { id = 8766 }, { id = 8950 } }, {})
    assert(got[8766] == nil and got[8950] == 40, "no water without mana")
    class = "MAGE"
    -- Nothing to keep: nothing bought.
    want.suppliesFood = 0
    got = visit(50, { { id = 8950 } }, {})
    assert(none(got), "no food asked for")
    want.suppliesFood = 40
    -- An item the game has not loaded yet is waited for, then everything is bought once.
    sold, bags, bought, playerLevel = { { id = 99005 }, { id = 8766 } }, {}, {}, 50
    fire("MERCHANT_SHOW")
    assert(none(bought), "nothing before the item is known")
    loaded[99005] = true
    runTimers()
    assert(bought[99005] == 40 and bought[8766] == 40, "bought once it is: " .. tostring(bought[99005]))
    runTimers()
    assert(bought[99005] == 40 and bought[8766] == 40, "and only once")
    fire("MERCHANT_CLOSED")
    -- The window closed before the item loads: nothing is bought behind the player's back.
    loaded[99005] = nil
    items[99006] = { "Later Loaf", 45, "Food" }
    sold, bought = { { id = 99006 } }, {}
    fire("MERCHANT_SHOW")
    fire("MERCHANT_CLOSED")
    loaded[99006] = true
    runTimers()
    assert(none(bought), "not after the window is closed")

    playerLevel, UnitClass, GetMoney, FG.Get, FG.ItemCount, FG.ItemInfo =
        saved.level, saved.class, saved.money, saved.get, saved.count, saved.info
    FG.ItemInfoInstant, GetItemSpell, GetSpellInfo, C_Spell, C_Container =
        saved.instant, saved.spell, saved.spellInfo, saved.cSpell, saved.container
    if C_Item then C_Item.GetItemSpell = saved.cItemSpell end
    GetMerchantNumItems, GetMerchantItemID, GetMerchantItemMaxStack, C_MerchantFrame, BuyMerchantItem =
        nil, nil, nil, nil, nil
end
print("merchant food and water tiers ok")

-- Skins: a skin registered through the public API styles every frame made so far.
local skinned = {}
PathwrightAPI.RegisterSkin("Test", function(frame, kind) skinned[kind] = (skinned[kind] or 0) + 1 end)
assert(skinned.window == 4, "windows skinned: the card, the minimal strip, the guide browser, the settings")
assert((skinned.panel or 0) >= 1, "panels skinned")
assert(#PathwrightAPI.GetFrames() >= 2)
print("skins ok")

-- Compass: straight ahead, to the left, behind (angles counter-clockwise, as the game's facing).
local close = function(a, b) return math.abs(a - b) < 1e-9 end
assert(close(FG.Compass.Angle(10, 0, 0), 0), "north, facing north: ahead")
assert(close(FG.Compass.Angle(0, 10, 0), math.pi / 2), "west, facing north: to the left")
assert(close(FG.Compass.Angle(0, -10, math.pi / 2), math.pi), "east, facing west: behind")
assert(close(FG.Compass.Angle(0, 10, math.pi / 2), 0), "west, facing west: ahead")
assert(close(FG.Compass.Left(FG.Compass.Angle(0, -10, 0)), -90), "east, facing north: 90° to the right")
print("compass angles ok")

-- A step whose mobs live in several places: the arrow moves on from a place where the character
-- waited out of combat (nothing there), and on "Next spot"; around again once all are visited.
do
    local now, fighting = 100, false
    local realTime, realCombat = GetTime, UnitAffectingCombat
    GetTime = function() return now end
    UnitAffectingCombat = function() return fighting end
    FG.Routes["spots"] = {
        race = 7,
        class = 8,
        faction = "Alliance",
        fromLevel = 1,
        toLevel = 2,
        steps = {
            {
                k = "objective",
                t = "Kill Lost Stalker",
                q = 900,
                o = 1,
                m = 1426,
                x = 29.93,
                y = 71.2,
                lvl = 1,
                spots = { { m = 1426, x = 50, y = 50 }, { m = 1426, x = 10, y = 10 } },
            },
        },
    }
    onQuest[900] = true
    local before, beforeStep = char.guide.route, char.guide.step
    useRoute("spots")
    FG.Guide:Refresh()
    assert(waypoint.x == 0.2993, "its own place first")
    now, fighting = 130, true
    FG.Guide:Refresh()
    now, fighting = 145, false
    FG.Guide:Refresh()
    assert(waypoint.x == 0.2993, "fighting there: something to find, stays")
    now = 170
    FG.Guide:Refresh()
    assert(waypoint.x == 0.5 and waypoint.y == 0.5, "waited there out of combat: the closest other place")
    Press("spot")
    assert(waypoint.x == 0.1, "next spot: the next one")
    Press("spot")
    assert(waypoint.x == 0.2993, "all visited: around again from the closest")
    local places, at = FG.Guide:SpotPlaces()
    assert(#places == 3 and at == 1, "the places for the map pins")
    onQuest[900] = nil
    useRoute(before)
    FG.Guide:Go(beforeStep)
    GetTime, UnitAffectingCombat = realTime, realCombat
    print("spots ok")
end

-- An NPC who patrols (Gordo on Tirisfal's road, GitHub #20): its spots are along its path and
-- the arrow points first at the one closest to the character, not at the step's own place.
do
    local realCombat = UnitAffectingCombat
    UnitAffectingCombat = function() return false end
    FG.Routes["patrol"] = {
        race = 7,
        class = 8,
        faction = "Alliance",
        fromLevel = 1,
        toLevel = 2,
        steps = {
            {
                k = "accept",
                t = "Accept Gordo's Task from Gordo (patrols: look along the path)",
                q = 901,
                m = 1426,
                x = 80,
                y = 80,
                lvl = 1,
                pt = true,
                spots = { { m = 1426, x = 50, y = 50 }, { m = 1426, x = 30, y = 70 } },
            },
        },
    }
    local before, beforeStep = char.guide.route, char.guide.step
    useRoute("patrol")
    FG.Guide:Refresh()
    assert(waypoint.x == 0.3 and waypoint.y == 0.7, "the place of its path closest to the character")
    local places, at = FG.Guide:SpotPlaces()
    assert(#places == 3 and at == 3, "its own place and its path's")
    useRoute(before)
    FG.Guide:Go(beforeStep)
    UnitAffectingCombat = realCombat
    print("patrol ok")
end

-- Profile: what the app plans a guide from, saved at login, logout and with "Save the profile now".
local profile = PathwrightDB.profiles["Brouz-Realm"]
assert(profile and profile.level == 1 and profile.race == 7 and profile.class == "MAGE", "profile saved")
assert(profile.rested == 600 and profile.xp_max == 400 and profile.resting, "XP and rested XP")
assert(profile.gear[1] == 6125, "gear worn")
assert(profile.bind.name == "Coldridge Valley" and not profile.bind.position, "hearthstone, place unknown")
bindLocation = "Kharanos"
fire("CHAT_MSG_SYSTEM", "Kharanos is now your home.")
assert(profile.bind.name == "Kharanos" and profile.bind.position.map == 1426, "hearthstone bound here")
C_TaxiMap.GetAllTaxiNodes = function()
    return {
        { nodeID = 6, slotIndex = 1, state = 0 },
        { nodeID = 7, slotIndex = 2, state = 1 },
        { nodeID = 8, slotIndex = 3, state = 1 },
    }
end
TaxiNodeGetType = function(slot) return slot == 1 and "CURRENT" or slot == 2 and "REACHABLE" or "DISTANT" end
fire("TAXIMAP_OPENED")
assert(profile.flights[6] and profile.flights[7] and not profile.flights[8], "flight paths known")
C_QuestLog.GetQuestObjectives = function()
    return { { text = "Tough Wolf Meat: 3/8", numFulfilled = 3, numRequired = 8, finished = false } }
end
C_QuestLog.GetAllCompletedQuestIDs = function() return { 179, 233 } end
Press("profile")
assert(reloaded, "the interface reloads to write the profile")
assert(#profile.completed == 2, "quests done")
assert(profile.log[1].id == 233 and profile.log[1].objectives[1].done == 3, "log with its objectives")
print("profile ok")

-- Window size: Ctrl + mouse wheel over a window, or the setting; saved, nothing: the default.
FG:Save("scale", 1.3)
assert(FG:Get("scale") == 1.3 and PathwrightDB.settings.scale == 1.3, "scale saved")
local wheel = FG.Card:Frame()
fire("MODIFIER_STATE_CHANGED", "LCTRL", 1)
wheel.OnMouseWheel(wheel, 1)
assert(FG:Get("scale") == 1.35, "zoomed in: " .. FG:Get("scale"))
FG:Save("scale", nil)
assert(FG:Get("scale") == 1 and PathwrightDB.settings.scale == nil, "back to the default size")
print("scale ok")

-- Ctrl during combat does not touch the wheel of the windows (the game blocks it on protected
-- ones); the end of the fight gives them the state of Ctrl.
do
    local calls, inCombat, saved = 0, InCombatLockdown, IsControlKeyDown
    wheel.EnableMouseWheel = function() calls = calls + 1 end
    InCombatLockdown = function() return true end
    fire("MODIFIER_STATE_CHANGED", "LCTRL", 0)
    assert(calls == 0, "no wheel change during combat")
    InCombatLockdown = function() return false end
    IsControlKeyDown = function() return false end
    fire("PLAYER_REGEN_ENABLED")
    assert(calls > 0, "wheel restored after combat")
    InCombatLockdown, IsControlKeyDown = inCombat, saved
    wheel.EnableMouseWheel = nil
end

-- A part of the profile the game fails to give keeps its previous value, the error is kept.
local inventory = GetInventoryItemID
GetInventoryItemID = function() error("gone") end
FG.Profile:Snapshot()
assert(profile.gear[1] == 6125 and profile.errors.gear, "gear kept")
assert(#profile.log == 1, "the other parts are saved")
GetInventoryItemID = inventory
FG.Profile:Snapshot()
assert(not profile.errors, "no error left")
print("profile parts ok")

-- Reputations: every faction of the panel, those under a collapsed header too (opened for the
-- reading, closed again), headers without points of their own left out.
local factionRows = {
    { name = "Alliance", header = true, id = 469 },
    { name = "Darnassus", id = 69, value = 4200, parent = "Alliance" },
    { name = "Other", header = true, collapsed = true, id = 169 },
    { name = "Booty Bay", id = 21, value = 2900, parent = "Other" },
}
local function visibleFactions()
    local out, hidden = {}, {}
    for _, f in ipairs(factionRows) do
        if f.header and f.collapsed then hidden[f.name] = true end
        if not (f.parent and hidden[f.parent]) then table.insert(out, f) end
    end
    return out
end
local function setCollapsed(i, collapsed) visibleFactions()[i].collapsed = collapsed end
C_Reputation = {
    GetNumFactions = function() return #visibleFactions() end,
    GetFactionDataByIndex = function(i)
        local f = visibleFactions()[i]
        return f
            and {
                factionID = f.id,
                name = f.name,
                currentStanding = f.value or 0,
                isHeader = f.header or false,
                isCollapsed = f.collapsed or false,
                isHeaderWithRep = false,
            }
    end,
    ExpandFactionHeader = function(i) setCollapsed(i, false) end,
    CollapseFactionHeader = function(i) setCollapsed(i, true) end,
}
FG.Profile:Snapshot()
local function points(list)
    local out = {}
    for _, r in ipairs(list or {}) do
        out[r.id] = r.value
    end
    return out
end
local seen = points(profile.reputation)
assert(seen[69] == 4200 and seen[21] == 2900 and not seen[469] and not seen[169], "reputations, collapsed ones too")
assert(factionRows[3].collapsed, "the collapsed header closed again")
-- The minute's snapshot: the panel is not opened again (the game would tell every addon) until
-- the game says a reputation changed.
do
    local expanded, expand = 0, C_Reputation.ExpandFactionHeader
    C_Reputation.ExpandFactionHeader = function(i)
        expanded = expanded + 1
        expand(i)
    end
    factionRows[2].value = 4250
    FG.Profile:Snapshot(false)
    assert(expanded == 0 and points(profile.reputation)[69] == 4200, "not read again without a change")
    fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Darnassus increased by 50.")
    FG.Profile:Snapshot(false)
    assert(expanded == 1 and points(profile.reputation)[69] == 4250, "read again after a gain")
    C_Reputation.ExpandFactionHeader = expand
end
C_Reputation = nil
-- Classic Era and TBC: the older globals.
GetNumFactions = function() return #visibleFactions() end
GetFactionInfo = function(i)
    local f = visibleFactions()[i]
    return f.name, "", 4, 0, 0, f.value or 0, false, false, f.header, f.collapsed, false, false, f.parent ~= nil, f.id
end
ExpandFactionHeader = function(i) setCollapsed(i, false) end
CollapseFactionHeader = function(i) setCollapsed(i, true) end
factionRows[2].value = 4300
FG.Profile:Snapshot()
seen = points(profile.reputation)
assert(seen[69] == 4300 and seen[21] == 2900 and factionRows[3].collapsed, "reputations on Classic")
GetNumFactions, GetFactionInfo, ExpandFactionHeader, CollapseFactionHeader = nil, nil, nil, nil
print("reputations ok")

-- Quests to pick up: the next accepts not done that can be taken now (quests needed done,
-- level reached), the hand-picked one pointed at until done.
playerLevel = 21
FG.Routes["pickup-test"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 1,
    toLevel = 60,
    time = 1,
    steps = {
        { k = "accept", t = "Accept First", q = 6001, m = 1426, x = 30, y = 71, lvl = 21 },
        { k = "accept", t = "Accept Follow-up", q = 6002, pre = { 6001 }, m = 1426, x = 30, y = 72, lvl = 21 },
        { k = "accept", t = "Accept Later", q = 6003, min = 30, m = 1426, x = 31, y = 71, lvl = 21 },
        { k = "accept", t = "Accept Either", q = 6004, pa = { 6005, 6001 }, m = 1426, x = 31, y = 72, lvl = 21 },
        { k = "accept", t = "Accept Close", q = 6006, m = 1426, x = 32, y = 71, lvl = 21 },
        { k = "grind", t = "Grind", lvl = 60 },
    },
}
FG:Set("pickupLines", 10)
useRoute("pickup-test")
local function pickups() return table.concat(FG.Guide:Pickups(FG:Get("pickupLines")), ",") end
assert(pickups() == "1,5", "only quests that can be taken now: " .. pickups())
completed[6001] = true
assert(pickups() == "2,4,5", "their prerequisites done: " .. pickups())
FG:Set("pickupLines", 1)
assert(pickups() == "2", "as many as configured: " .. pickups())
FG.Guide:PointToStep(5)
assert(waypoint and waypoint.x == 0.32, "hand-picked step pointed at")
FG.Guide:Advance()
assert(waypoint.x == 0.32, "still pointed at after a refresh")
waypoint = nil -- moved or cleared by something else
FG.Guide:PointToStep(5)
assert(waypoint and waypoint.x == 0.32, "the step pointed at again sets the game's waypoint again")
onQuest[6006] = true
FG.Guide:Advance()
assert(waypoint.x ~= 0.32, "back to the route once taken")
print("pickups ok")

-- An accept whose prerequisite was skipped (here, or planned by an earlier built-in guide and
-- never done) is passed, and its follow-ups with it; a prerequisite no guide plans is not judged.
do
    local routes = FG.Routes
    FG.Builtin.Register({
        name = "prelost-first",
        next = "prelost-test",
        variants = { { race = 7, class = 8, faction = "Alliance" } },
        steps = { { k = "accept", t = "Accept Earlier", q = 6101, lvl = 21 } },
    })
    FG.Builtin.Register({
        name = "prelost-test",
        variants = { { race = 7, class = 8, faction = "Alliance" } },
        steps = {
            { k = "accept", t = "Accept Start", q = 6110, lvl = 21 },
            { k = "accept", t = "Accept Chain", q = 6111, pa = { 6110 }, lvl = 21 },
            { k = "accept", t = "Accept Chain 2", q = 6112, pre = { 6111 }, lvl = 21 },
            { k = "accept", t = "Accept After Earlier", q = 6113, pa = { 6101 }, lvl = 21 },
            { k = "accept", t = "Accept Twin", q = 6115, pa = { 6110, 6198 }, lvl = 21 },
            { k = "accept", t = "Accept Unplanned", q = 6114, pa = { 6199 }, lvl = 21 },
            { k = "grind", t = "Grind", lvl = 60 },
        },
    })
    FG.Import:Apply()
    for name, r in pairs(routes) do
        FG.Routes[name] = FG.Routes[name] or r
    end
    useRoute("prelost-test")
    assert(char.guide.step == 1, "nothing skipped yet, step " .. char.guide.step)
    FG.Guide:ToggleSkip(1)
    fire("QUEST_LOG_UPDATE")
    runTimers()
    assert(
        char.guide.step == 6,
        "the chain, the twin and the earlier guide's follow-up passed, step " .. char.guide.step
    )
    completed[6101] = true
    FG.Guide:Resync()
    assert(char.guide.step == 4, "its prerequisite done: taken again, step " .. char.guide.step)
    completed[6101] = nil
    -- The unplanned alternative of the twin done or in the log: the quest is offered, so the step
    -- is back; cleared again, it is passed again.
    completed[6198] = true
    FG.Guide:Resync()
    assert(char.guide.step == 5, "an unplanned alternative done: Accept Twin, step " .. char.guide.step)
    completed[6198] = nil
    onQuest[6198] = true
    FG.Guide:Resync()
    assert(char.guide.step == 5, "an unplanned alternative in the log: Accept Twin, step " .. char.guide.step)
    onQuest[6198] = nil
    FG.Guide:Resync()
    assert(char.guide.step == 6, "cleared again: passed, step " .. char.guide.step)
    FG.Guide:ToggleSkip(1)
    FG.Guide:Resync()
    assert(char.guide.step == 1, "unskipped: the chain is back, step " .. char.guide.step)
    FG.Guide:CloseTab("prelost-test")
    table.remove(FG.Builtin.defs)
    table.remove(FG.Builtin.defs)
    FG.Routes = routes
    print("prerequisites lost ok")
end

-- Grind steps count the XP of the quests complete in the log the route turns in before the
-- level they aim at, not of those it turns in later.
playerLevel = 3
FG.Routes["pending-test"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 1,
    toLevel = 60,
    time = 1,
    steps = {
        { k = "grind", t = "Be level 3 and 300 xp", lvl = 3, xp = 300 },
        { k = "turnin", t = "Turn in Soon", q = 7001, rx = 400, lvl = 3 },
        { k = "turnin", t = "Turn in Reaching 4", q = 7003, rx = 900, lvl = 4 },
        { k = "turnin", t = "Turn in Later", q = 7002, rx = 500, lvl = 5 },
        { k = "grind", t = "Grind", lvl = 60 },
    },
}
local complete = {}
onQuest[7001], onQuest[7002], onQuest[7003] = true, true, true
local log = { 7002, 7003, 7001 }
C_QuestLog.GetNumQuestLogEntries = function() return #log end
C_QuestLog.GetInfo = function(i) return { questID = log[i], title = "Q" .. log[i], level = 3 } end
local isComplete = C_QuestLog.IsComplete
C_QuestLog.IsComplete = function(q) return complete[q] or false end
useRoute("pending-test")
assert(char.guide.step == 1, "not enough XP yet, step " .. char.guide.step)
complete[7002] = true
FG.Guide:Advance()
assert(char.guide.step == 1, "a quest turned in after the level does not count")
complete[7003] = true
FG.Guide:Advance()
assert(char.guide.step == 2, "the turn-in reaching the level counts, step " .. char.guide.step)
FG.Guide:Go(1)
complete[7003] = nil
complete[7001] = true
FG.Guide:Resync()
assert(char.guide.step == 2, "a quest turned in before the level counts, step " .. char.guide.step)
C_QuestLog.IsComplete = isComplete
print("pending xp ok")

-- Just accepted, the game has no objectives yet and may say the quest complete: the kill step
-- is not skipped for it (Polestar #74, Kolkar Leaders went straight to the hand-in).
FG.Routes["loading-test"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 1,
    toLevel = 60,
    time = 1,
    steps = {
        { k = "accept", t = "Accept Kolkar Leaders", q = 9301, id = 1, m = 1426, x = 29.93, y = 71.2, lvl = 3 },
        { k = "objective", t = "Kill Barak", q = 9301, o = 1, n = "Barak Kodobane", lvl = 3 },
        { k = "turnin", t = "Turn in Kolkar Leaders", q = 9301, rx = 500, id = 2, m = 1426, x = 50, y = 50, lvl = 3 },
        { k = "grind", t = "Grind", lvl = 60 },
    },
}
local loading, loadingDone = nil, false
local objectivesBefore, numEntries, getInfo =
    C_QuestLog.GetQuestObjectives, C_QuestLog.GetNumQuestLogEntries, C_QuestLog.GetInfo
C_QuestLog.GetQuestObjectives = function(q)
    if q == 9301 then return loading end
    return objectivesBefore(q)
end
C_QuestLog.IsComplete = function(q) return q == 9301 and (loading == nil or loadingDone) end
C_QuestLog.GetNumQuestLogEntries = function() return 1 end
C_QuestLog.GetInfo = function() return { questID = 9301, title = "Kolkar Leaders", level = 3 } end
useRoute("loading-test")
assert(char.guide.step == 1, "accept first, step " .. char.guide.step)
onQuest[9301] = true
-- QUEST_ACCEPTED would add a collector row the checks further down do not expect.
fire("QUEST_LOG_UPDATE")
runTimers()
assert(char.guide.step == 2, "no objectives yet: not done, step " .. char.guide.step)
loading = { { text = "", finished = false } }
fire("QUEST_LOG_UPDATE")
runTimers()
assert(char.guide.step == 2, "blank objectives: not done, step " .. char.guide.step)
loading = { { text = "Barak Kodobane slain: 0/1", finished = false } }
fire("QUEST_LOG_UPDATE")
runTimers()
assert(char.guide.step == 2, "objective not finished, step " .. char.guide.step)
loading, loadingDone = { { text = "Barak Kodobane slain: 1/1", finished = true } }, true
fire("QUEST_LOG_UPDATE")
runTimers()
assert(char.guide.step == 3, "objective finished, step " .. char.guide.step)
-- The same while grinding: its XP is not counted before the objectives are there.
FG.Routes["loading-test"].steps[1] = { k = "grind", t = "Be level 3 and 300 xp", lvl = 3, xp = 300 }
loading, loadingDone = nil, false
useRoute("loading-test")
FG.Guide:Go(1)
FG.Guide:Resync()
assert(char.guide.step == 1, "loading quest XP not counted, step " .. char.guide.step)
loading, loadingDone = { { text = "Barak Kodobane slain: 1/1", finished = true } }, true
FG.Guide:Resync()
assert(char.guide.step > 1, "complete quest XP counted, step " .. char.guide.step)
C_QuestLog.GetQuestObjectives, C_QuestLog.GetNumQuestLogEntries, C_QuestLog.GetInfo =
    objectivesBefore, numEntries, getInfo
C_QuestLog.IsComplete = isComplete
onQuest[9301] = nil
print("objectives loading ok")

-- XP plan: where the guide expects the character before the step shown and after its tasks.
FG.Routes["xp-test"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 1,
    toLevel = 60,
    time = 1,
    steps = {
        { k = "accept", t = "Accept A", q = 8001, lvl = 3, px = 150 },
        { k = "accept", t = "Accept B", q = 8002, lvl = 3, px = 250 },
        { k = "grind", t = "Grind", lvl = 60, px = 0 },
    },
}
playerLevel = 3
useRoute("xp-test")
onQuest[8001] = true
FG.Guide:Advance()
assert(char.guide.step == 2, "step " .. char.guide.step)
local level, xp = FG.XpPlan:Planned()
assert(level == 3 and xp == 150, "planned before step 2: " .. tostring(level) .. " " .. tostring(xp))
local unitXP, unitXPMax = UnitXP, UnitXPMax
UnitXP, UnitXPMax = function() return 100 end, function() return 1000 end
local share, from, to = FG.XpPlan:Shares()
assert(
    share == 0.1 and from == 0.15 and to == 0.25,
    "shares: " .. share .. " " .. tostring(from) .. " " .. tostring(to)
)
-- On the bar: a gauge of keeping up with the plan, full and green when on track or ahead, shorter
-- and from yellow to orange to red the further behind (empty three levels behind). A guide that
-- does not say the XP of its steps: the character's XP, as before.
do
    local function texture()
        local t = { points = {} }
        function t:SetShown(shown) self.shown = shown end
        function t:ClearAllPoints() self.points = {} end
        function t:SetPoint(_, _, _, x) table.insert(self.points, x) end
        function t:SetWidth(w) self.width = w end
        function t:SetHeight() end
        function t:SetColorTexture(r, g, b) self.color = { r, g, b } end
        return t
    end
    local bar = { track = {}, fill = texture(), mark = texture() }
    bar.box = { top = texture(), bottom = texture(), left = texture(), right = texture() }
    local colors = FG.Skin.colors
    local green, gold, red, purple = colors.green, colors.gold, colors.red, colors.xp
    local function near(a, b) return math.abs(a - b) < 0.001 end
    -- Planned at level 3 with 150 of its 1400 XP; the character at level 3 with 100 of 1000: the same.
    local delta = FG.XpPlan:Delta()
    assert(math.abs(delta) < 0.05, "as planned: " .. delta)
    assert(FG.XpPlan:Text() == FG.T("on track"), "on track: " .. tostring(FG.XpPlan:Text()))
    FG.XpPlan:Draw(bar, 200)
    assert(bar.fill.points[1] == 0 and bar.fill.width == 200, "on track: the whole bar")
    assert(near(bar.fill.color[1], green[1]) and near(bar.fill.color[2], green[2]), "green")
    assert(not bar.mark.shown and not bar.box.top.shown, "no mark, no box")
    -- A level and a half ahead: still the whole bar, green; the words say how far.
    playerLevel = 4
    UnitXP = function() return 600 end
    delta = FG.XpPlan:Delta()
    assert(math.abs(delta - 1.493) < 0.01, "ahead: " .. delta)
    assert(FG.XpPlan:Text() == string.format(FG.T("%.1f levels ahead"), 1.5), FG.XpPlan:Text())
    FG.XpPlan:Draw(bar, 200)
    assert(bar.fill.width == 200 and near(bar.fill.color[1], green[1]), "ahead: the whole bar, green")
    -- Two levels behind: a third of the bar, from its left end, between red and yellow.
    playerLevel = 1
    UnitXP = function() return 100 end
    assert(FG.XpPlan:Text() == string.format(FG.T("%.1f levels behind"), 2.0), FG.XpPlan:Text())
    FG.XpPlan:Draw(bar, 200)
    assert(bar.fill.points[1] == 0 and math.abs(bar.fill.width - 200 / 3) < 1.5, "a third: " .. bar.fill.width)
    local share, color = FG.XpPlan:Gauge(-1)
    assert(near(share, 2 / 3) and near(color[1], gold[1]) and near(color[2], gold[2]), "one level behind: yellow")
    share, color = FG.XpPlan:Gauge(-5)
    assert(share == 0 and near(color[1], red[1]) and near(color[3], red[3]), "far behind: empty, red")
    share = FG.XpPlan:Gauge(-0.05)
    assert(share == 1, "within the on-track band: full")
    -- A quest the guide passed without our handing it in is not asked of us: its XP leaves the plan.
    playerLevel = 3
    local route = FG.Routes["xp-test"]
    route.steps[1].k = "turnin"
    local isDone = FG.Guide.IsDone
    FG.Guide.IsDone = function(_, step, index)
        if index == 1 then return true, true end
        return isDone(FG.Guide, step, index)
    end
    local realTime = GetTime
    GetTime = (function(real)
        local t = (real and real() or 0) + 100
        return function()
            t = t + 10
            return t
        end
    end)(GetTime)
    delta = FG.XpPlan:Delta()
    assert(math.abs(delta - 2.1) < 0.01, "planned at the guide's start without that quest: " .. delta)
    FG.Guide.IsDone = isDone
    route.steps[1].k = "accept"
    GetTime = realTime
    -- No XP in the guide's steps: the character's own XP, the mark and box as the guide says.
    local realDelta = FG.XpPlan.Delta
    FG.XpPlan.Delta = function() return nil end
    FG.XpPlan:Draw(bar, 200)
    assert(bar.fill.width == 20 and bar.fill.points[1] == 0, "the character's XP: " .. tostring(bar.fill.width))
    assert(bar.fill.color[1] == purple[1], "in the XP color")
    assert(bar.box.top.shown and bar.box.left.shown and not bar.mark.shown, "a box, no mark")
    assert(bar.box.top.points[1] == 29 and bar.box.top.points[2] == 51, "the box from 15% to 25% of the bar")
    local realAfter = FG.XpPlan.PlannedAfter
    FG.XpPlan.PlannedAfter = function() return nil end
    FG.XpPlan:Draw(bar, 200)
    assert(bar.mark.shown and not bar.box.top.shown, "no end planned: the mark alone")
    FG.XpPlan.PlannedAfter = realAfter
    FG.XpPlan.Delta = realDelta
    -- A built-in guide's step leaves the character at a level of its own (`pl`), not `lvl`.
    route.steps[1].pl = 4
    local level, xp = FG.XpPlan:Planned()
    assert(level == 4 and xp == 150, "the level the step leaves at: " .. tostring(level))
    route.steps[1].pl = nil
end
playerLevel = 1
share, from = FG.XpPlan:Shares()
assert(from == 1, "two levels behind: the planned mark at the bar's end")
UnitXP, UnitXPMax, playerLevel = unitXP, unitXPMax, 3
print("xp plan ok")

-- A sell step is done once a merchant's window opens while it is shown.
FG.Routes["sell-test"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 1,
    toLevel = 60,
    time = 1,
    steps = {
        {
            k = "sell",
            t = "Sell your loot to Tharynn Bouden",
            e = "npc",
            id = 66,
            m = 1429,
            x = 41.9,
            y = 67.1,
            lvl = 3,
        },
        { k = "accept", t = "Accept C", q = 8003, lvl = 3 },
    },
}
useRoute("sell-test")
assert(char.guide.step == 1, "on the sell step")
fire("MERCHANT_SHOW")
FG.Guide:Advance()
assert(char.guide.step == 2, "sold: step " .. char.guide.step)
print("sell step ok")

-- A step of a kind made by a newer app is shown by its text and done right away.
FG.Routes["other-test"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 1,
    toLevel = 60,
    time = 1,
    steps = {
        { k = "accept", t = "Accept C", q = 8003, lvl = 3 },
        { k = "someday", t = "Do something new", lvl = 3 },
        { k = "accept", t = "Accept D", q = 8004, lvl = 3 },
    },
}
useRoute("other-test")
FG.Guide:Advance()
assert(char.guide.step == 1, "on the accept step")
onQuest[8003] = true
FG.Guide:Advance()
assert(char.guide.step == 3, "the unknown step passed: step " .. char.guide.step)
onQuest[8003] = nil
print("unknown step kind ok")

-- Wide groups the app once marked (`gj`) are not followed: only the same spot or NPC groups.
FG.Routes["groups-test"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 1,
    toLevel = 60,
    time = 1,
    steps = {
        { k = "accept", t = "Accept D", q = 8004, lvl = 3, m = 1429, x = 10, y = 10 },
        { k = "accept", t = "Accept E", q = 8005, lvl = 3, m = 1429, x = 40, y = 40, gj = true },
        { k = "accept", t = "Accept F", q = 8006, lvl = 3, m = 1429, x = 10, y = 11, gj = true },
    },
}
useRoute("groups-test")
local group = FG.Guide:CurrentSteps()
assert(#group == 1 and group[1] == 1, "the far step is not grouped: " .. table.concat(group, ","))
print("marked groups ignored ok")

-- Objectives done in the same place are one page (GitHub #41, Deathknell): the bats' wings, the
-- heals, the skeletons and the paws, their mobs next to each other; the checkpoint between them
-- does not cut the page and comes last; the town's visits before them are a page of their own
-- (the wings are not on the spot), a far camp is the next page.
do
    local level = playerLevel
    playerLevel = 2
    local spotsOf = function(...)
        local out = {}
        for i = 1, select("#", ...), 2 do
            table.insert(out, { m = 1420, x = select(i, ...), y = select(i + 1, ...) })
        end
        return out
    end
    FG.Routes["area-test"] = {
        race = 5,
        class = 2,
        faction = "Horde",
        fromLevel = 1,
        toLevel = 10,
        time = 1,
        steps = {
            {
                k = "accept",
                t = "Accept The Damned from Novice Elreth",
                q = 8101,
                m = 1420,
                x = 30.86,
                y = 66.05,
                e = "npc",
                id = 1661,
                lvl = 2,
            },
            {
                k = "objective",
                t = "Duskbat Wing x6",
                q = 8101,
                o = 1,
                m = 1420,
                x = 33.31,
                y = 67.39,
                spots = spotsOf(35.75, 71.09, 29.74, 70.72, 29.12, 63.8),
                e = "item",
                id = 3264,
                n = "Duskbat Wing",
                c = 6,
                lvl = 2,
            },
            {
                k = "sell",
                t = "Sell your loot to Harold Raims",
                m = 1420,
                x = 32.4,
                y = 66.43,
                e = "npc",
                id = 2117,
                lvl = 2,
            },
            {
                k = "grind",
                t = "Before level 3: be level 2 and 87% to go on (grind here if behind)",
                m = 1420,
                x = 32.4,
                y = 66.43,
                kp = true,
                lvl = 2,
                xp = 348,
            },
            {
                k = "objective",
                t = "Heal Injured Deathguard with Holy Light",
                q = 8102,
                o = 1,
                m = 1420,
                x = 31.99,
                y = 63.95,
                lvl = 3,
            },
            {
                k = "objective",
                t = "Kill Rattlecage Skeleton x12",
                q = 8103,
                o = 1,
                m = 1420,
                x = 33,
                y = 61.63,
                lvl = 3,
            },
            {
                k = "objective",
                t = "Scavenger Paw x6",
                q = 8104,
                o = 1,
                m = 1420,
                x = 34.87,
                y = 61.16,
                spots = spotsOf(36.79, 56.29, 33.61, 67.71, 29.95, 63.15),
                lvl = 3,
            },
            { k = "turnin", t = "Turn in Rattling the Rattlecages", q = 8103, m = 1420, x = 30.89, y = 66.2, lvl = 3 },
            {
                k = "objective",
                t = "Kill Young Night Web Spider x10",
                q = 8105,
                o = 1,
                m = 1420,
                x = 24.82,
                y = 59.63,
                lvl = 4,
            },
        },
    }
    useRoute("area-test")
    local town = FG.Guide:CurrentSteps()
    assert(#town == 1, "the town's visit alone: " .. table.concat(town, ","))
    onQuest[8101] = true
    FG.Guide:Advance()
    local group = FG.Guide:CurrentSteps()
    assert(
        #group == 7 and group[1] == 2 and group[7] == 8,
        "the objectives of the place are one page: " .. table.concat(group, ",")
    )
    local order = {}
    for _, v in ipairs(FG.Guide.view.tasks) do
        table.insert(order, v.index)
    end
    assert(order[#order] == 4, "the checkpoint last: " .. table.concat(order, ","))
    completed[8101] = true
    onQuest[8101] = nil
    FG.Guide:Advance()
    assert(char.guide.step == 3, "on to the vendor: step " .. char.guide.step)
    fire("MERCHANT_SHOW")
    FG.Guide:Advance()
    assert(char.guide.step == 5, "the heals before the checkpoint: step " .. char.guide.step)
    for q = 8102, 8104 do
        completed[q] = true
    end
    FG.Guide:Advance()
    assert(char.guide.step == 4, "the page stays on the checkpoint not reached: step " .. char.guide.step)
    playerLevel = 3
    FG.Guide:Advance()
    assert(char.guide.step == 9, "the far camp is the next page: step " .. char.guide.step)
    for q = 8101, 8104 do
        completed[q] = nil
    end
    playerLevel = level
end
print("objectives of a place grouped ok")

-- A guide loaded on a character that went on without it (or a new version of the guide, which
-- drops the marks of the visits): the merchant, trainer and inn visits before the last quest handed
-- in are done, the ones after it are not (GitHub #44).
FG.Routes["visits-test"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 1,
    toLevel = 60,
    time = 1,
    steps = {
        { k = "sell", t = "Sell", e = "npc", id = 66, m = 1429, x = 41.9, y = 67.1, lvl = 3 },
        { k = "accept", t = "Accept A", q = 8201, lvl = 3 },
        { k = "train", t = "Train", e = "npc", id = 67, m = 1429, x = 40, y = 60, lvl = 3 },
        { k = "turnin", t = "Turn in A", q = 8201, lvl = 3 },
        { k = "bind", t = "Bind", e = "npc", id = 68, m = 1429, x = 40, y = 61, lvl = 4 },
        { k = "accept", t = "Accept B", q = 8202, lvl = 4 },
    },
}
completed[8201] = true
useRoute("visits-test")
assert(char.guide.step == 5, "visits before the last turn-in are done, step " .. char.guide.step)
assert(char.guide.marks[1] and char.guide.marks[3] and not char.guide.marks[5], "only the visits behind")
completed[8201] = nil

-- A bind step done already: the hearthstone is bound to the inn of the innkeeper.
FG.Routes["bind-test"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 1,
    toLevel = 60,
    time = 1,
    steps = {
        { k = "bind", t = "Bind", e = "npc", id = 5688, m = 1420, x = 61.72, y = 52.05, lvl = 1 },
        { k = "accept", t = "Accept B", q = 8221, lvl = 1 },
    },
}
bindLocation = "Kharanos"
useRoute("bind-test")
assert(char.guide.step == 1, "bound to another inn: the bind step stays, step " .. char.guide.step)
bindLocation = "Gallows' End Tavern"
useRoute("bind-test")
assert(char.guide.step == 2, "bound to the inn already: the bind step is passed, step " .. char.guide.step)
-- Another language: the profile saw the bind next to the innkeeper.
bindLocation = "Taverne de la Fin des gibets"
profile.bind = { name = bindLocation, areas = {}, position = { map = 1420, x = 61.7, y = 52 } }
useRoute("bind-test")
assert(char.guide.step == 2, "bound here in another language, step " .. char.guide.step)
profile.bind = { name = bindLocation, areas = {} }
useRoute("bind-test")
assert(char.guide.step == 1, "an unknown inn in another language stays, step " .. char.guide.step)
-- Another language, nothing seen at the binding, the inn from the guide's own `ia`.
FG.Routes["bind-ia-test"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 1,
    toLevel = 60,
    time = 1,
    steps = {
        {
            k = "bind",
            t = "Bind",
            e = "npc",
            id = 6928,
            m = 1429,
            x = 40,
            y = 61,
            inn = "Lions Rest",
            ia = { 4411 },
            lvl = 1,
        },
        { k = "accept", t = "Accept B", q = 8222, lvl = 1 },
    },
}
bindLocation = "Auberge du Lion"
profile.bind = { name = bindLocation, areas = { 4411 } }
useRoute("bind-ia-test")
assert(char.guide.step == 2, "bound to the step's inn by area id alone, step " .. char.guide.step)
profile.bind = { name = bindLocation, areas = { 9999 } }
useRoute("bind-ia-test")
assert(char.guide.step == 1, "another inn's area id keeps the step, step " .. char.guide.step)
-- English name written by the guide for an innkeeper the addon has no table entry for.
bindLocation = "Lions Rest"
profile.bind = nil
useRoute("bind-ia-test")
assert(char.guide.step == 2, "the step's own inn name passes it, step " .. char.guide.step)
-- A binding seen near the innkeeper, on another map than the step's: compared in world yards.
bindLocation = "Auberge du Lion"
profile.bind = { name = bindLocation, areas = {}, position = { map = 1429, x = 40.2, y = 61.1 } }
useRoute("bind-ia-test")
assert(char.guide.step == 2, "a binding next to the innkeeper passes, step " .. char.guide.step)
profile.bind = { name = bindLocation, areas = {}, position = { map = 1429, x = 55, y = 61 } }
useRoute("bind-ia-test")
assert(char.guide.step == 1, "a binding at another inn keeps the step, step " .. char.guide.step)
profile.bind = nil
bindLocation = "Kharanos"
-- The bind step as the guide builder wrote it (the built-in Undead Starter guide, Innkeeper Renee):
-- the player's report was a hearthstone bound in Brill's tavern, the step left to play.
do
    local renee, base
    local before = #FG.Builtin.defs
    assert(loadfile("addon/Pathwright_Guide/Builtin/UndeadStarter113.lua"))()
    for i = before + 1, #FG.Builtin.defs do
        local def = FG.Builtin.defs[i]
        do
            for v = 1, #def.variants do
                local r = FG.Builtin.Expand(def, v)
                for _, st in ipairs(r.steps) do
                    if st.k == "bind" and st.id == 5688 and not renee then
                        renee, base = st, r
                    end
                end
            end
        end
    end
    for _ = before + 1, #FG.Builtin.defs do
        table.remove(FG.Builtin.defs)
    end
    assert(renee, "the Undead Starter guide has the bind step of Innkeeper Renee")
    assert(renee.inn == "Gallows' End Tavern", "the step names the inn GetBindLocation says: " .. tostring(renee.inn))
    local step = {}
    for k, v in pairs(renee) do
        step[k] = v
    end
    FG.Routes["bind-builtin-test"] = {
        race = base.race,
        class = base.class,
        faction = base.faction,
        fromLevel = 1,
        toLevel = 60,
        time = 1,
        steps = { step, { k = "accept", t = "Accept B", q = 8223, lvl = 1 } },
    }
    profile.bind = nil
    bindLocation = "Gallows' End Tavern"
    useRoute("bind-builtin-test")
    assert(char.guide.step == 2, "bound in Brill's tavern: the built-in bind step is passed, step " .. char.guide.step)
    bindLocation = "Kharanos"
    useRoute("bind-builtin-test")
    assert(char.guide.step == 1, "bound to another inn: the built-in bind step stays, step " .. char.guide.step)
    -- Another language: the tavern's area ids, found by the profile for its name there.
    bindLocation = "Taverne de la Fin des gibets"
    profile.bind = { name = bindLocation, areas = { renee.ia[1] } }
    useRoute("bind-builtin-test")
    assert(char.guide.step == 2, "the tavern by its area id in another language, step " .. char.guide.step)
    profile.bind = { name = bindLocation, areas = { 166 } }
    useRoute("bind-builtin-test")
    assert(char.guide.step == 1, "another place's area id keeps the step, step " .. char.guide.step)
    profile.bind = nil
    bindLocation = "Kharanos"
end
print("bind step ok")

-- A quest handed in far ahead of the guide (found on the way, done out of order) does not pass
-- the visits before it: only those followed by a quest step done, up to the first one not done.
FG.Routes["visits-ahead-test"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 1,
    toLevel = 60,
    time = 1,
    steps = {
        { k = "accept", t = "Accept A", q = 8211, lvl = 3 },
        { k = "sell", t = "Sell", e = "npc", id = 66, m = 1429, x = 41.9, y = 67.1, lvl = 3 },
        { k = "accept", t = "Accept B", q = 8212, lvl = 3 },
        { k = "train", t = "Train", e = "npc", id = 67, m = 1429, x = 40, y = 60, lvl = 3 },
        { k = "accept", t = "Accept C", q = 8213, lvl = 3 },
        { k = "turnin", t = "Turn in C", q = 8213, lvl = 3 },
    },
}
onQuest[8211] = true
completed[8213] = true
useRoute("visits-ahead-test")
assert(char.guide.step == 2, "the merchant after the quest taken waits, step " .. char.guide.step)
assert(not char.guide.marks[2] and not char.guide.marks[4], "visits before a quest not taken stay")
onQuest[8211], completed[8213] = nil, nil
print("visits passed ok")

-- A dungeon run followed by its quests is done on entering the dungeon, then each quest step as
-- the quest progresses; without them (guides made before), once back out of the dungeon.
local inside = false
IsInInstance = function() return inside end
local function dungeonRoute(name, withQuests)
    local steps = { { k = "dungeon", t = "Dungeon: The Deadmines with a group", lvl = 21 } }
    if withQuests then steps[2] = { k = "objective", t = "Red Silk Bandanas", q = 8001, di = true, lvl = 21 } end
    steps[#steps + 1] = { k = "grind", t = "Grind", lvl = 60 }
    FG.Routes[name] =
        { race = 7, class = 8, faction = "Alliance", fromLevel = 1, toLevel = 60, time = 1, steps = steps }
end
onQuest[8001] = true
dungeonRoute("dungeon-test", true)
useRoute("dungeon-test")
assert(char.guide.step == 1, "the run first, step " .. char.guide.step)
inside = true
fire("ZONE_CHANGED_NEW_AREA")
assert(char.guide.step == 2, "run done on entering, step " .. char.guide.step)
inside = false
dungeonRoute("dungeon-old", false)
useRoute("dungeon-old")
inside = true
fire("ZONE_CHANGED_NEW_AREA")
assert(char.guide.step == 1, "an old run is not done inside")
inside = false
fire("ZONE_CHANGED_NEW_AREA")
assert(char.guide.step == 2, "an old run is done back out, step " .. char.guide.step)
onQuest[8001] = nil
print("dungeon ok")

-- A dungeon's steps are one group, however far apart: shown together until each is done (out of
-- the instance again too), or left aside at once with their quests, and taken back by undoing.
FG.Routes["dungeon-group"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 1,
    toLevel = 60,
    time = 1,
    steps = {
        {
            k = "dungeon",
            t = "Dungeon: The Deadmines with a group",
            n = "The Deadmines",
            m = 1436,
            x = 42,
            y = 72,
            lvl = 18,
        },
        { k = "accept", t = "Accept The Defias Brotherhood", q = 8101, di = true, m = 1436, x = 10, y = 10, lvl = 18 },
        { k = "objective", t = "Edwin VanCleef", q = 8102, di = true, m = 1436, x = 90, y = 90, lvl = 18 },
        { k = "turnin", t = "Turn in The Defias Brotherhood", q = 8101, di = true, m = 1436, x = 50, y = 20, lvl = 19 },
        { k = "grind", t = "Grind", lvl = 60 },
    },
}
useRoute("dungeon-group")
do
    local view = FG.Guide.view
    assert(#view.tasks == 4, "the dungeon's steps shown together, " .. #view.tasks)
    assert(view.dungeon and view.dungeon.name == "The Deadmines" and view.dungeon.steps == 4, "the dungeon bar")
end
inside = true
fire("ZONE_CHANGED_NEW_AREA")
onQuest[8101] = true
FG.Guide:Advance()
assert(char.guide.step == 3, "on the dungeon's next step, step " .. char.guide.step)
assert(FG.Guide.view.dungeon.steps == 2, "two steps left, " .. FG.Guide.view.dungeon.steps)
inside = false
fire("ZONE_CHANGED_NEW_AREA")
assert(char.guide.step == 3, "still in the dungeon out of the instance, step " .. char.guide.step)
FG.Guide:SkipDungeon()
assert(char.guide.skippedQuests[8101] and char.guide.skippedQuests[8102], "its quests left aside")
assert(char.guide.step == 5, "past the dungeon, step " .. char.guide.step)
assert(FG.Guide.view.dungeon == nil, "no dungeon bar after it")
FG.Guide:UndoLastMark()
assert(not char.guide.skippedQuests[8101] and not char.guide.skippedQuests[8102], "taken back")
assert(char.guide.step == 3, "back in the dungeon, step " .. char.guide.step)
onQuest[8101] = nil
-- Nothing left to do inside (its quests are done): the entrance is passed without going in.
completed[8101], completed[8102] = true, true
useRoute("dungeon-group")
assert(char.guide.step == 5, "a dungeon with nothing left is not entered, step " .. char.guide.step)
completed[8101], completed[8102] = nil, nil
-- A guide's visit whose steps inside are all another class's: passed too.
FG.Routes["dungeon-empty"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 1,
    toLevel = 60,
    time = 1,
    steps = {
        {
            k = "dungeon",
            t = "Enter The Deadmines",
            n = "The Deadmines",
            ds = true,
            m = 1436,
            x = 42,
            y = 72,
            lvl = 18,
        },
        { k = "grind", t = "Grind", lvl = 60 },
    },
}
useRoute("dungeon-empty")
assert(char.guide.step == 2, "a visit with no step inside is passed, step " .. char.guide.step)
print("dungeon group ok")

-- Only the guide's quests: those it still takes, not those it abandons, marked done by hand or
-- out of it. Never an escort, nor one shared by the group.
FG:Save("autoAccept", nil)
FG.Routes["accept-test"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 1,
    toLevel = 60,
    time = 1,
    steps = {
        { k = "abandon", t = "Abandon Unwanted (not in this guide)", q = 9001, lvl = 21 },
        { k = "accept", t = "Accept Wanted", q = 9002, lvl = 21 },
        { k = "accept", t = "Accept Skipped", q = 9003, lvl = 21 },
        { k = "accept", t = "Accept Escort", q = 9004, es = true, lvl = 21 },
        { k = "grind", t = "Grind", lvl = 60 },
    },
}
useRoute("accept-test")
local questID = GetQuestID
local function taken(q)
    calls.AcceptQuest = nil
    GetQuestID = function() return q end
    fire("QUEST_DETAIL", 0)
    return calls.AcceptQuest ~= nil
end
assert(not taken(9001), "a quest the guide abandons is not taken")
assert(taken(9002), "a quest of the guide is taken")
FG.Guide:ToggleSkip(3) -- right click on its step
assert(not taken(9003), "a quest marked done by hand is not taken")
assert(not taken(9999), "a quest out of the guide is not taken")
-- An escort or an event starts as soon as it is taken (the guide's step says so, or the game's
-- list of them, for any guide): taken by itself by a player alone; in a party, by every member
-- once each one running the addon can take it. Nobody leads.
do
    local data, inGroup, inRaid, leader, members, unitName =
        FG.StatsData, IsInGroup, IsInRaid, UnitIsGroupLeader, GetNumSubgroupMembers, UnitName
    local users = FG.Party.users
    FG.StatsData = { escort = "|9005|", shared = "|9005|9006|", quests = {} }
    assert(FG:Get("autoAcceptEscort") == true, "on unless the player turns it off")
    assert(taken(9004), "alone: an escort of the guide is taken")
    FG:Save("routeQuestsOnly", false)
    assert(taken(9005) and taken(9006), "alone: the game's escorts and events too, in any guide")
    assert(taken(9999), "a quest out of the guide is taken with every quest")
    -- The setting off: never by itself, alone or not.
    FG:Save("autoAcceptEscort", false)
    assert(not taken(9004) and not taken(9005) and not taken(9006), "off: an escort is never taken by itself")
    assert(taken(9999), "the other quests still are")
    FG:Save("autoAcceptEscort", nil)
    -- In a party of two, neither leading: each waits until the other can take it, then both do.
    local names = { party1 = "Thrag" }
    IsInGroup = function() return true end
    GetNumSubgroupMembers = function() return 1 end
    UnitIsGroupLeader = function() return false end
    UnitName = function(unit) return names[unit] or unitName(unit) end
    FG.Party.users = { Thrag = true, thrag = true }
    FG.Party:Heard("Thrag", "!")
    assert(taken(9999), "a quest that is no escort is taken by everyone")
    local frame, clock, time, sent, chat = QuestFrame, 5000, GetTime, {}, C_ChatInfo
    QuestFrame = { IsShown = function() return true end }
    GetTime = function() return clock end
    C_ChatInfo = { SendAddonMessage = function(_, message) sent[#sent + 1] = message end }
    local function said(message)
        for _, m in ipairs(sent) do
            if m == message then return true end
        end
        return false
    end
    assert(not taken(9005), "the member has not said it can take it: not accepted")
    assert(said("E?9005"), "the members are asked")
    -- Still handing in what it needs: waited for.
    FG.Party:Heard("Thrag", "E9005w")
    assert(calls.AcceptQuest == nil and not taken(9005), "a member not offered the quest yet is waited for")
    -- The quest giver offers it to the member: it says so, and our open window accepts it.
    calls.AcceptQuest = nil
    FG.Party:Heard("Thrag", "E9005r")
    assert(calls.AcceptQuest ~= nil, "accepted as soon as the member can take it, by one who does not lead")
    assert(taken(9005), "and from then on")
    -- The last one offered the quest accepts it at once: the others have said they can.
    FG.Party:Heard("Thrag", "E9004r")
    assert(taken(9004), "the last one ready accepts it")
    -- Nothing is accepted behind a closed window.
    FG.Party:Heard("Thrag", "E9006w")
    assert(not taken(9006))
    QuestFrame = { IsShown = function() return false end }
    calls.AcceptQuest = nil
    FG.Party:Heard("Thrag", "E9006r")
    assert(calls.AcceptQuest == nil, "the window is closed: nothing is accepted")
    QuestFrame = { IsShown = function() return true end }
    assert(taken(9006), "taken when the window is opened again")
    -- A member who does not answer (an older version of the addon) holds nobody for long.
    FG.StatsData.shared = "|9005|9006|9007|9008|9009|9014|"
    runTimers()
    assert(not taken(9007), "no answer yet: waited for")
    clock = clock + 2
    assert(not taken(9007), "still within the time to answer")
    clock = clock + 2
    calls.AcceptQuest = nil
    runTimers()
    assert(calls.AcceptQuest ~= nil, "no answer in time: accepted by the timer")
    -- A member who is not to be waited for (the quest done, or one it would not take by itself).
    FG.Party:Heard("Thrag", "E9014d")
    assert(taken(9014), "a member who has done it holds nobody")
    -- A member offline or out of sight would not join it: not waited for.
    local connected, visible = UnitIsConnected, UnitIsVisible
    FG.Party:Heard("Thrag", "E9008w")
    assert(not taken(9008))
    UnitIsVisible = function(unit) return unit ~= "party1" end
    assert(taken(9008), "a member out of sight holds nobody")
    UnitIsVisible = visible
    UnitIsConnected = function(unit) return unit ~= "party1" end
    assert(taken(9008), "nor one offline")
    UnitIsConnected = connected
    -- A member without the addon cannot say: only those running it are waited for.
    FG.Party.users = {}
    assert(not FG.Party:Everyone())
    assert(taken(9009), "a member without the addon holds nobody")
    FG.Party.users = { Thrag = true, thrag = true }
    FG.Party:Heard("Thrag", "!")
    -- Asked about an escort: where we stand.
    -- (FG.QuestLog reads the game's functions when asked: ours are set over them, then taken off.)
    local has, done = {}, {}
    FG.QuestLog.IsOnQuest = function(q) return has[q] or false end
    FG.QuestLog.IsQuestFlaggedCompleted = function(q) return done[q] or false end
    FG.StatsData.shared = "|9005|9006|9010|9011|9012|9013|"
    sent = {}
    FG.Party:Heard("Thrag", "E?9010")
    assert(said("E9010w"), "not offered yet: to wait for")
    sent = {}
    assert(not taken(9010), "offered to us, the member not ready: held")
    assert(said("E9010r"), "and said to the party")
    sent = {}
    FG.Party:Heard("Thrag", "E?9010")
    assert(said("E9010r"), "answered so from then on")
    has[9011], done[9012] = true, true
    sent = {}
    FG.Party:Heard("Thrag", "E?9011")
    FG.Party:Heard("Thrag", "E?9012")
    assert(said("E9011r") and said("E9012d"), "in the log: ready; done: not to wait for")
    -- One we would not take by ourselves: not to wait for.
    FG:Save("autoAccept", false)
    sent = {}
    FG.Party:Heard("Thrag", "E?9013")
    assert(said("E9013d"), "accepting by hand: nobody waits for us")
    FG:Save("autoAccept", nil)
    -- Offered in a quest giver's list of quests, it is said too, and not opened while waiting.
    local gossipWas = C_GossipInfo
    C_GossipInfo = {
        GetActiveQuests = function() return {} end,
        GetAvailableQuests = function() return { { questID = 9013 } } end,
        SelectActiveQuest = function() end,
        SelectAvailableQuest = function() error("not opened while a member is waited for") end,
    }
    sent = {}
    fire("GOSSIP_SHOW")
    assert(said("E9013r"), "seen in the list: said")
    -- The member says it is ready while the list is open: the quest is opened from it.
    local opened
    C_GossipInfo.SelectAvailableQuest = function(q) opened = q end
    GossipFrame = { IsShown = function() return true end }
    FG.Party:Heard("Thrag", "E9013r")
    assert(opened == 9013, "opened from the list once the member is ready")
    GossipFrame = nil
    C_GossipInfo = gossipWas
    FG.QuestLog.IsOnQuest, FG.QuestLog.IsQuestFlaggedCompleted = nil, nil
    QuestFrame, GetTime, C_ChatInfo = frame, time, chat
    FG.StatsData.shared = "|9005|9006|"
    assert(taken(9005) and taken(9006), "both ready: taken")
    -- Never in a raid.
    IsInRaid = function() return true end
    assert(not taken(9005), "never in a raid")
    IsInRaid = inRaid
    -- Handing in is not held back: a complete escort is handed in whoever is waited for.
    local gossip = C_GossipInfo
    local handed
    C_GossipInfo = {
        GetActiveQuests = function() return { { questID = 9005, isComplete = true } } end,
        GetAvailableQuests = function() return {} end,
        SelectActiveQuest = function(q) handed = q end,
        SelectAvailableQuest = function() end,
    }
    fire("GOSSIP_SHOW")
    assert(handed == 9005, "an escort done is handed in by anyone")
    C_GossipInfo = gossip
    FG.StatsData, IsInGroup, IsInRaid, UnitIsGroupLeader, GetNumSubgroupMembers, UnitName =
        data, inGroup, inRaid, leader, members, unitName
    FG.Party.users = users
    FG:Save("routeQuestsOnly", nil)
end
-- Classic and TBC have no quests taken on sight (no QuestGetAutoAccept).
local autoAccept = QuestGetAutoAccept
QuestGetAutoAccept = nil
assert(taken(9002), "a quest of the guide is taken on Classic")
assert(not taken(9999), "a quest out of the guide is not taken on Classic")
QuestGetAutoAccept = autoAccept
-- Quest greeting: a quest of the guide is opened; one without ID (older clients) is opened too,
-- its dialog decides.
local greeting = {}
GetNumAvailableQuests = function() return #greeting end
GetNumActiveQuests = function() return 0 end
GetAvailableQuestInfo = function(i) return false, 0, false, false, greeting[i] end
SelectAvailableQuest = record("SelectAvailableQuest")
local function opened(ids)
    greeting, calls.SelectAvailableQuest = ids, nil
    fire("QUEST_GREETING")
    return calls.SelectAvailableQuest and calls.SelectAvailableQuest[1]
end
assert(opened({ 9999, 9002 }) == 2, "the guide's quest opened")
assert(opened({ 9999 }) == nil, "a quest out of the guide is not opened")
assert(opened({ 0 }) == 1, "a quest without ID is opened")
calls.ConfirmAcceptQuest = nil
FG:Save("routeQuestsOnly", false)
fire("QUEST_ACCEPT_CONFIRM", "Friend", "Shared Escort")
assert(not calls.ConfirmAcceptQuest, "out of a party, nothing is confirmed")
FG:Save("routeQuestsOnly", nil)
-- A party member started an escort: the game's question whether to join it is answered yes.
do
    local inGroup, inRaid, confirm, hide, titleOf =
        IsInGroup, IsInRaid, ConfirmAcceptQuest, StaticPopup_Hide, C_QuestLog.GetTitleForQuestID
    local hidden
    ConfirmAcceptQuest = record("ConfirmAcceptQuest")
    StaticPopup_Hide = function(which) hidden = which end
    IsInGroup = function() return true end
    local function joined(title)
        calls.ConfirmAcceptQuest, hidden = nil, nil
        fire("QUEST_ACCEPT_CONFIRM", "Thrag", title)
        return calls.ConfirmAcceptQuest ~= nil
    end
    -- With every quest: any quest a member started.
    FG:Save("routeQuestsOnly", false)
    assert(joined("Shared Escort"), "joined with every quest")
    assert(hidden == "QUEST_ACCEPT", "the game's own window is put away")
    FG:Save("routeQuestsOnly", nil)
    -- With the guide's quests only: one the guide still takes, known by its title.
    C_QuestLog.GetTitleForQuestID = function(q)
        return q == 9004 and "The Long Walk" or q == 9003 and "Skipped One" or nil
    end
    assert(joined("The Long Walk"), "the guide's escort is joined")
    assert(not joined("Shared Escort"), "a quest out of the guide is not")
    assert(not joined("Skipped One"), "nor one marked done by hand")
    -- The game has no title for it yet: the step's own text tells.
    C_QuestLog.GetTitleForQuestID = function() return nil end
    assert(joined("Escort"), "known by the step's text")
    assert(not joined("Something Else"))
    C_QuestLog.GetTitleForQuestID = function(q) return q == 9004 and "The Long Walk" or nil end
    -- The settings: accepting by hand, or the escorts' setting off.
    FG:Save("autoAcceptEscort", false)
    assert(not joined("The Long Walk"), "the escorts' setting off: asked")
    FG:Save("autoAcceptEscort", nil)
    FG:Save("autoAccept", false)
    assert(not joined("The Long Walk"), "accepting by hand: asked")
    FG:Save("autoAccept", nil)
    -- Never in a raid.
    IsInRaid = function() return true end
    assert(not joined("The Long Walk"), "never in a raid")
    IsInGroup, IsInRaid, ConfirmAcceptQuest, StaticPopup_Hide, C_QuestLog.GetTitleForQuestID =
        inGroup, inRaid, confirm, hide, titleOf
end
GetQuestID = questID
print("guide quests only ok")

-- A full zone guide takes quests whose lead-in is taken in another zone, by no guide: such a
-- quest is passed, with its steps, for a character who never did the lead-in, and taken by one
-- who did. (A leveling guide does not judge a prerequisite no guide plans.) No step is passed for
-- the character's level.
do
    local function zoneRoute(zone)
        return {
            race = 7,
            class = 8,
            faction = "Alliance",
            fromLevel = 46,
            toLevel = 55,
            time = 1,
            builtin = true,
            zone = zone,
            levelsIgnored = zone,
            steps = {
                { k = "accept", t = "Accept Brought In", q = 9301, pa = { 9399 }, lvl = 46 },
                { k = "turnin", t = "Turn in Brought In", q = 9301, lvl = 46 },
                { k = "accept", t = "Accept Of The Zone", q = 9302, lvl = 46 },
                { k = "turnin", t = "Turn in Of The Zone", q = 9302, lvl = 46 },
            },
        }
    end
    local was = playerLevel
    playerLevel = 60
    FG.Routes["zone-test"] = zoneRoute(true)
    FG.Routes["leveling-test"] = zoneRoute(nil)
    useRoute("zone-test")
    assert(char.guide.step == 3, "the quest whose lead-in was never done is passed: step " .. char.guide.step)
    assert(FG.XpPlan:Delta() == nil, "a zone guide plans no level")
    completed[9399] = true
    FG.Guide:Resync()
    assert(char.guide.step == 1, "with the lead-in done it is taken: step " .. char.guide.step)
    completed[9399] = nil
    -- The Guides window counts alike.
    local _, _, total, inGuide = FG.GuideBrowser.Completion({ name = "zone-test", route = FG.Routes["zone-test"] })
    assert(total == 1 and inGuide == 2, "one of its two quests is for this character: " .. total .. "/" .. inGuide)
    completed[9399] = true
    _, _, total = FG.GuideBrowser.Completion({ name = "zone-test", route = FG.Routes["zone-test"] })
    assert(total == 2, "both with the lead-in done: " .. total)
    completed[9399] = nil
    -- A quest the character is too low for is passed, with what follows it, and comes back.
    FG.Routes["zone-test"].steps[3].min = 50
    playerLevel = 48
    completed[9399] = true
    completed[9301] = true
    useRoute("zone-test")
    FG.Guide:Resync()
    assert(char.guide.step > 3, "too low for the quest: passed, step " .. char.guide.step)
    _, _, total = FG.GuideBrowser.Completion({ name = "zone-test", route = FG.Routes["zone-test"] })
    assert(total == 2, "and counted all the same, whatever the level: " .. total)
    playerLevel = 50
    FG.Guide:Resync()
    assert(char.guide.step == 3, "at its level it is taken: step " .. char.guide.step)
    completed[9399], completed[9301] = nil, nil
    FG.Routes["zone-test"].steps[3].min = nil
    -- A leveling guide leaves such a prerequisite alone (and, at level 60, has nothing here to pass
    -- for the lead-in: its steps are judged by their level alone).
    playerLevel = 46
    useRoute("leveling-test")
    assert(char.guide.step == 1, "a leveling guide does not judge it: step " .. char.guide.step)
    playerLevel = was
    FG.Guide:CloseTab("zone-test")
    FG.Guide:CloseTab("leveling-test")
    FG.Routes["zone-test"], FG.Routes["leveling-test"] = nil, nil
    useRoute("accept-test")
end
print("zone guide prerequisites ok")

-- Mobs on the way: the XP of the kills of the character (or its pet) counted for the current
-- step. The XP is read on the XP bar, a gain counts when a kill is seen within a second of it.
do
    local savedGetTime, savedXP, savedXPMax, savedLevel = GetTime, UnitXP, UnitXPMax, playerLevel
    local savedGUID = UnitGUID
    UnitGUID = function(u) return u == "pet" and "Pet-0-1-2-3-416-0000000001" or savedGUID(u) end
    -- The game's kill XP messages (the client's own strings).
    COMBATLOG_XPGAIN_FIRSTPERSON = "%s dies, you gain %d experience."
    COMBATLOG_XPGAIN_EXHAUSTION1 = "%s dies, you gain %d experience. (%s exp %s bonus)"
    local clock, barXP, barMax = 5000, 0, 400
    GetTime = function() return clock end
    UnitXP = function() return barXP end
    UnitXPMax = function() return barMax end
    playerLevel = 1
    local function gain(n)
        barXP = barXP + n
        if barXP >= barMax then
            barXP, playerLevel = barXP - barMax, playerLevel + 1
        end
        fire("PLAYER_XP_UPDATE", "player")
    end
    --- The time for the gains to be settled (a kill's signals may come after its XP).
    local function settle()
        clock = clock + 1.5
        runTimers()
        clock = clock + 1.5
        runTimers()
    end
    local function kill(source, dest) fire("PARTY_KILL", source, dest) end
    FG.Routes["farm-test"] = {
        race = 7,
        class = 8,
        faction = "Alliance",
        fromLevel = 1,
        toLevel = 60,
        time = 1,
        steps = { { k = "grind", t = "Grind", lvl = 60, fk = 3, fx = 1300 } },
    }
    useRoute("farm-test")
    fire("PLAYER_ENTERING_WORLD")
    char.guide.farm = nil
    -- A kill then its XP; the XP then the kill and the game's message of the same kill (one gain).
    kill("Player-1-2", "Creature-0-1-2-3-299-0000")
    gain(50)
    settle()
    assert(char.guide.farm and char.guide.farm.step == 1 and char.guide.farm.xp == 50, "a kill's XP counted")
    gain(40)
    kill("Pet-0-1-2-3-416-0000000001", "Creature-0-1-2-3-299-0001")
    fire("CHAT_MSG_COMBAT_XP_GAIN", "Mangy Wolf dies, you gain 40 experience.")
    settle()
    assert(char.guide.farm.xp == 90, "the pet's kill counted once: " .. char.guide.farm.xp)
    -- XP without a kill (a quest turned in, an area discovered): not counted. Nor someone else's
    -- kill, nor a player killed.
    clock = clock + 5
    gain(200)
    kill("Player-9-9", "Creature-0-1-2-3-299-0002")
    settle()
    kill("Player-1-2", "Player-3-4")
    gain(10)
    settle()
    assert(char.guide.farm.xp == 90, "quest XP not counted: " .. char.guide.farm.xp)
    -- A quest turned in right after a kill, its XP read in the same gain: the kill's part only.
    kill("Player-1-2", "Creature-0-1-2-3-299-0003")
    fire("QUEST_TURNED_IN", 1234, 35, 0)
    gain(35 + 35) -- one reading for both
    settle()
    assert(char.guide.farm.xp == 125, "turn-in XP taken off a kill's gain: " .. char.guide.farm.xp)
    -- A kill told by the game's message only (shared in a group, the GUID secret), across a level up.
    assert(barXP == 370, barXP)
    fire("CHAT_MSG_COMBAT_XP_GAIN", "Mangy Wolf dies, you gain 150 experience. (75 exp Rested bonus)")
    gain(150)
    settle()
    assert(playerLevel == 2 and char.guide.farm.xp == 275, "kill XP across a level up: " .. char.guide.farm.xp)
    local rows = FG.Guide:Box().rows
    local farmLine, stepLine = rows[1].count:GetText(), rows[2].name:GetText()
    assert(farmLine == "275/1,300 XP", "a line of its own with the XP: " .. farmLine)
    assert(not stepLine:find("275", 1, true) and stepLine:find("Grind", 1, true), "the step's line apart: " .. stepLine)
    -- Guides made before the XP was exported: the kills are counted.
    FG.Routes["farm-test"].steps[1].fx = nil
    FG.Guide:Refresh()
    farmLine = FG.Guide:Box().rows[1].count:GetText()
    assert(farmLine == "3/3", "guides without the XP count the kills: " .. farmLine)
    -- The mobs of an objective of the guide (killed for it, or dropping its item) are not mobs on
    -- the way while that objective is not finished; then they are.
    FG.Routes["farm-quest-test"] = {
        race = 7,
        class = 8,
        faction = "Alliance",
        fromLevel = 1,
        toLevel = 60,
        time = 1,
        steps = {
            {
                k = "objective",
                t = "Kill Night Web Spider x8",
                n = "Night Web Spider",
                q = 9401,
                o = 1,
                e = "npc",
                id = 1505,
                mi = { 1505 },
                fk = 3,
                fx = 300,
                m = 1431,
                x = 24.8,
                y = 59.7,
                lvl = 1,
            },
            {
                k = "objective",
                t = "Spider Silk x4",
                n = "Spider Silk",
                q = 9402,
                o = 1,
                e = "item",
                id = 9999,
                mi = { 1504 },
                m = 1431,
                x = 24.9,
                y = 59.8,
                lvl = 1,
            },
            { k = "grind", t = "Grind", lvl = 60 },
        },
    }
    playerLevel = 2
    onQuest[9401], onQuest[9402] = true, true
    useRoute("farm-quest-test")
    FG.Guide:Resync()
    char.guide.farm = nil
    kill("Player-1-2", "Creature-0-1-2-3-1505-0000") -- the objective's mob
    gain(30)
    settle()
    kill("Player-1-2", "Creature-0-1-2-3-1504-0001") -- drops the item of an objective
    gain(30)
    settle()
    assert(char.guide.farm == nil, "the mobs of objectives in progress not counted on the way")
    kill("Player-1-2", "Creature-0-1-2-3-299-0002")
    gain(25)
    settle()
    assert(char.guide.farm and char.guide.farm.xp == 25, "another mob counted")
    -- The spiders' objective finished (killing more is farming), then the silk's quest out of the log.
    local objectives = C_QuestLog.GetQuestObjectives
    C_QuestLog.GetQuestObjectives = function(q)
        if q == 9401 then return { { text = "Night Web Spider slain: 8/8", finished = true } } end
        return objectives(q)
    end
    kill("Player-1-2", "Creature-0-1-2-3-1505-0003")
    gain(30)
    settle()
    assert(char.guide.farm.xp == 55, "objective done: its mobs count: " .. char.guide.farm.xp)
    kill("Player-1-2", "Creature-0-1-2-3-1504-0004")
    gain(30)
    settle()
    assert(char.guide.farm.xp == 55, "the silk's objective still in progress")
    onQuest[9402] = nil
    kill("Player-1-2", "Creature-0-1-2-3-1504-0005")
    gain(30)
    settle()
    assert(char.guide.farm.xp == 85, "quest out of the log: its mobs count: " .. char.guide.farm.xp)
    C_QuestLog.GetQuestObjectives = objectives
    onQuest[9401], onQuest[9402] = nil, nil
    GetTime, UnitXP, UnitXPMax, playerLevel, UnitGUID = savedGetTime, savedXP, savedXPMax, savedLevel, savedGUID
end
print("farm on the way ok")

-- Start over: asks when steps or quests were marked by hand, then undoes them.
useRoute("skip-test")
char.guide.skippedQuests[5004] = true
char.guide.marks[1] = "skip"
calls.StaticPopup_Show = nil
Press("restart")
assert(calls.StaticPopup_Show and calls.StaticPopup_Show[1] == "PATHWRIGHT_RESET", "asked first")
FG.Guide:Reset()
for q in pairs(char.guide.skippedQuests) do
    error("quest still marked by hand: " .. q)
end
for _, mark in pairs(char.guide.marks) do
    assert(mark ~= "skip", "no step marked by hand left")
end
calls.StaticPopup_Show = nil
FG.Guide:AskReset()
assert(not calls.StaticPopup_Show, "nothing to undo: no question")
-- Start over from the Guides window: a guide with quests well below the character's level asks
-- whether to complete or skip them; completing them turns the level rule off for that guide.
do
    local before, level = FG.Guide:RouteName(), playerLevel
    FG.Routes["low-test"] = {
        fromLevel = 1,
        toLevel = 6,
        time = 1,
        steps = {
            { k = "accept", q = 9201, lvl = 2, m = 1411, x = 0.4, y = 0.4 },
            { k = "turnin", q = 9201, lvl = 2, m = 1411, x = 0.4, y = 0.4 },
            { k = "accept", q = 9202, lvl = 5, m = 1411, x = 0.4, y = 0.4 },
            { k = "turnin", q = 9202, lvl = 5, m = 1411, x = 0.4, y = 0.4 },
        },
    }
    playerLevel = 30
    assert(FG.Guide:LowLevelQuests("low-test") == 2, "quests below the level")
    calls.StaticPopup_Show = nil
    FG.Guide:AskStartOver("low-test")
    assert(calls.StaticPopup_Show and calls.StaticPopup_Show[1] == "PATHWRIGHT_START_OVER_LOW", "asked which")
    assert(calls.StaticPopup_Show[3] == 2, "with their count")
    assert(FG.Guide:RouteName() == before, "nothing opened before the answer")
    StaticPopupDialogs.PATHWRIGHT_START_OVER_LOW.OnAlt(nil, "low-test")
    assert(FG.Guide:RouteName() == "low-test" and not char.guide.lowLevel, "skipping them")
    assert(FG.Guide:IsDone(FG.Routes["low-test"].steps[1], 1), "the low quest is passed")
    local percent, _, total = FG.GuideBrowser.Completion({ name = "low-test", route = FG.Routes["low-test"] })
    assert(percent == 100 and total == 0, "skipped: nothing left, " .. percent)
    StaticPopupDialogs.PATHWRIGHT_START_OVER_LOW.OnAccept(nil, "low-test")
    assert(char.guide.lowLevel == true and char.guide.step == 1, "completing them: back at the first step")
    assert(not FG.Guide:IsDone(FG.Routes["low-test"].steps[1], 1), "the low quest is to do")
    percent, _, total = FG.GuideBrowser.Completion({ name = "low-test", route = FG.Routes["low-test"] })
    assert(percent == 0 and total == 2, "completing them: both quests count, " .. total)
    -- The choice is the guide's: kept while another guide is followed.
    useRoute(before)
    assert(not char.guide.lowLevel, "not the other guide's")
    percent, _, total = FG.GuideBrowser.Completion({ name = "low-test", route = FG.Routes["low-test"] })
    assert(total == 2, "kept for the guide not followed: " .. total)
    -- At the guide's level there is no such quest: still confirmed, then the hand marks undone.
    playerLevel = 5
    assert(FG.Guide:LowLevelQuests("low-test") == 0)
    calls.StaticPopup_Show = nil
    FG.Guide:AskStartOver("low-test")
    assert(calls.StaticPopup_Show and calls.StaticPopup_Show[1] == "PATHWRIGHT_START_OVER", "confirmed first")
    assert(FG.Guide:RouteName() == before, "nothing opened before the answer")
    StaticPopupDialogs.PATHWRIGHT_START_OVER.OnAccept(nil, "low-test")
    assert(FG.Guide:RouteName() == "low-test" and not char.guide.lowLevel, "opened, the choice gone")
    char.guide.marks[3] = "skip"
    StaticPopupDialogs.PATHWRIGHT_START_OVER.OnAccept(nil, "low-test")
    assert(char.guide.marks[3] == nil and char.guide.step == 1, "hand marks undone")
    -- A quest that is not offered to who knows what it teaches (`ns`): passed, and not counted.
    playerLevel = 5
    local known = IsPlayerSpell
    IsPlayerSpell = function(id) return id == 1230117 end
    FG.Routes["low-test"].steps[3].ns = 1230117
    assert(not FG.Guide:IsDone(FG.Routes["low-test"].steps[1], 1), "another quest is still to take")
    local done, passed = FG.Guide:IsDone(FG.Routes["low-test"].steps[3], 3)
    assert(done and passed, "the recipe is known: the quest is passed")
    percent, _, total = FG.GuideBrowser.Completion({ name = "low-test", route = FG.Routes["low-test"] })
    assert(total == 1, "and not counted: " .. total)
    IsPlayerSpell = function() return false end
    assert(not FG.Guide:IsDone(FG.Routes["low-test"].steps[3], 3), "not known: to take")
    IsPlayerSpell = known
    -- A child quest (`pq`) is offered only during its parent: passed once the parent is done.
    FG.Routes["low-test"].steps[3].ns = nil
    FG.Routes["low-test"].steps[3].pq = 9201
    assert(not FG.Guide:IsDone(FG.Routes["low-test"].steps[3], 3), "the parent is not done: to take")
    completed[9201] = true
    done, passed = FG.Guide:IsDone(FG.Routes["low-test"].steps[3], 3)
    assert(done and passed, "the parent is done: the child is passed")
    done, passed = FG.Guide:IsDone(FG.Routes["low-test"].steps[4], 4)
    assert(done and passed, "and its turn-in with it")
    percent, _, total = FG.GuideBrowser.Completion({ name = "low-test", route = FG.Routes["low-test"] })
    assert(percent == 100 and total == 1, "the child is not counted: " .. total)
    completed[9201] = nil
    FG.Routes["low-test"].steps[3].pq = nil
    playerLevel = level
    useRoute(before)
    FG.Routes["low-test"] = nil
    print("start over from the guides window ok")
end
-- An item that starts a quest the guide takes is used once in the bags (its quest is then accepted
-- like any other): not in combat, not at a merchant, not for a quest the guide does not want.
do
    local before, container, combat, time = FG.Guide:RouteName(), C_Container, InCombatLockdown, GetTime
    local now, used, bags = 1000, {}, { 111, 7777 }
    GetTime = function() return now end
    C_Container = {
        GetContainerNumSlots = function(bag) return bag == 0 and #bags or 0 end,
        GetContainerItemID = function(_, slot) return bags[slot] end,
        UseContainerItem = function(_, slot) used[#used + 1] = bags[slot] end,
    }
    FG.Routes["item-test"] = {
        time = 1,
        steps = {
            { k = "accept", q = 9301, e = "item", id = 7777, m = 1411, x = 0.4, y = 0.4 },
            { k = "turnin", q = 9301, m = 1411, x = 0.4, y = 0.4 },
            { k = "accept", q = 9302, e = "item", id = 111, min = 60, m = 1411, x = 0.4, y = 0.4 },
        },
    }
    useRoute("item-test")
    used = {}
    now = now + 60
    InCombatLockdown = function() return true end
    fire("BAG_UPDATE_DELAYED")
    assert(#used == 0, "not in combat")
    InCombatLockdown = function() return false end
    MerchantFrame = { IsShown = function() return true end }
    fire("PLAYER_REGEN_ENABLED")
    assert(#used == 0, "not at a merchant")
    MerchantFrame = nil
    fire("PLAYER_REGEN_ENABLED")
    assert(#used == 1 and used[1] == 7777, "the item of the guide's quest is used, not the one above our level")
    fire("BAG_UPDATE_DELAYED")
    assert(#used == 1, "not again at once")
    now = now + 60
    onQuest[9301] = true
    fire("BAG_UPDATE_DELAYED")
    assert(#used == 1, "the quest is in the log: nothing to start")
    onQuest[9301] = nil
    local auto = FG:Get("autoAccept")
    FG:Set("autoAccept", false)
    fire("BAG_UPDATE_DELAYED")
    assert(#used == 1, "automatic accepting is off")
    FG:Set("autoAccept", auto)
    C_Container, InCombatLockdown, GetTime = container, combat, time
    useRoute(before)
    FG.Routes["item-test"] = nil
    print("item quests started ok")
end
-- A step without a quest marked by hand, undone with the window's button.
FG.Guide:ToggleSkip(5)
assert(char.guide.marks[5] == "skip", "step marked")
Press("undo")
assert(char.guide.marks[5] == nil, "step mark undone")
-- The time per level, in the chat.
local printed = {}
local realPrint = print
print = function(text) printed[#printed + 1] = text end
Press("time")
print = realPrint
assert(#printed > 0, "time per level printed")
print("start over ok")

-- The next steps' tab, kept.
FG:Save("nextTab", "pickup")
assert(FG:Get("nextTab") == "pickup" and PathwrightDB.settings.nextTab == "pickup", "tab kept")
FG.Guide:Refresh()
FG:Save("nextTab", nil)
assert(FG:Get("nextTab") == "next", "default back")
print("next steps tab ok")

-- The compass: the target, the other current task, the quest to pick up close by (not the far
-- one) and the next turn-in.
FG.Routes["compass-test"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 1,
    toLevel = 60,
    time = 1,
    steps = {
        { k = "objective", t = "Kill A", n = "A", q = 8001, o = 1, id = 1, m = 1426, x = 29.93, y = 71.2, lvl = 1 },
        { k = "objective", t = "Kill B", n = "B", q = 8002, o = 1, id = 1, m = 1426, x = 29.95, y = 71.25, lvl = 1 },
        { k = "turnin", t = "Turn in A", q = 8001, id = 3, m = 1426, x = 40, y = 40, lvl = 1 },
        { k = "accept", t = "Accept Close", q = 8003, id = 4, m = 1426, x = 30, y = 71.3, lvl = 1 },
        { k = "accept", t = "Accept Far", q = 8004, id = 5, m = 1426, x = 50, y = 50, lvl = 1 },
        { k = "grind", t = "Grind", lvl = 60 },
    },
}
onQuest[8001], onQuest[8002] = true, true
useRoute("compass-test")
local byIndex = {}
for _, p in ipairs(FG.Compass:Points()) do
    byIndex[p.index] = p
end
assert(byIndex[1] and byIndex[1].main, "the target first")
assert(byIndex[2] and not byIndex[2].main, "the other task")
assert(byIndex[3] and byIndex[3].kind == "turnin", "the next turn-in")
assert(byIndex[4] and byIndex[4].kind == "accept", "the close quest to pick up")
assert(not byIndex[5], "not the far quest to pick up")
-- Clicking the other task's point: the guide points at it.
FG.Guide:PointToStep(2)
assert(FG.Compass:Points()[1].index == 2 and FG.Compass:Points()[1].main, "the point clicked is the target")
onQuest[8001], onQuest[8002] = nil, nil
print("compass points ok")

-- With Poulpix UI Immersive the guide's windows fade with its HUD, and are full under the mouse.
assert(FG.Poulpix.Alpha(0.2, false) == 0.2 and FG.Poulpix.Alpha(0.2, true) == 1, "faded, full under the mouse")
print("poulpix ok")

-- The compass's places (tests/fixtures/Services.lua): for a gnome mage, the mage trainer, not
-- another class's nor the Horde's, the flight masters; not the trainer of a profession neither
-- learned nor planned, the innkeepers (off by default), the stable masters (hunters), the far
-- ones. A kind turned on shows; a profession the guide plans shows its trainers.
do
    local function Names()
        local names = {}
        for _, p in ipairs(FG.Nearby:Around(0, 299.3, 712)) do
            names[p.name] = p
        end
        return names
    end
    local names = Names()
    assert(names["Marryk Nurribit"] and names["Marryk Nurribit"].service == "class", "the mage trainer")
    assert(not names["Thran Khorman"] and not names["Horde Mage"], "not another class's nor the Horde's")
    assert(names["Flight Master"], "flight masters by default")
    assert(not names["Innkeeper"] and not names["Stable Master"], "no innkeepers by default, stables for hunters")
    assert(not names["Far Mage Trainer"] and not names["Smith"], "not the far ones nor other professions")
    FG:Set("compassInn", true)
    assert(Names()["Innkeeper"], "innkeepers turned on")
    FG:Set("compassInn", nil)
    local route = FG.Guide:Route()
    route.professions = { { line = 197 } }
    FG.Nearby:Forget()
    assert(Names()["Tailor"] and not Names()["Smith"], "the trainers of a profession the guide plans")
    route.professions = nil
    FG.Nearby:Forget()

    -- A click on a place: the compass and the game's waypoint point at it, until reached.
    FG.Guide:PointToPlace(names["Flight Master"])
    local first = FG.Compass:Points()[1]
    assert(first.main and first.place and first.name == "Flight Master", "the place is the target")
    assert(waypoint and close(waypoint.x, 0.32), "the waypoint on the place")
    local realPosition = C_Map.GetPlayerMapPosition
    C_Map.GetPlayerMapPosition = function()
        return { GetXY = function() return 0.32, 0.712 end }
    end
    FG.Guide:Refresh()
    first = FG.Compass:Points()[1]
    assert(first.main and not first.place and first.index, "reached: back to the guide's step")
    C_Map.GetPlayerMapPosition = realPosition

    -- The compass turned off.
    FG:Set("compassShown", false)
    assert(#FG.Compass:Points() == 0, "no compass")
    FG:Set("compassShown", nil)
    assert(#FG.Compass:Points() > 0, "the compass back")
    -- Hidden and shown in game (the window's compass button), kept.
    Press("compass")
    assert(
        FG:Get("compassShown") == false and PathwrightDB.settings.compassShown == false,
        "compass button: hidden, kept"
    )
    assert(#FG.Compass:Points() == 0, "compass button: no compass")
    Press("compass")
    assert(FG:Get("compassShown") == true and #FG.Compass:Points() > 0, "compass button again: back")
    FG:Save("compassShown", nil)
end
print("compass places ok")

-- The planned walk (`wp`: its start and turns, world yards): the compass points along it, a bit
-- ahead of its closest point; going back to it when beside it; not when far from it, nor on its
-- last leg (straight to the place), nor with the setting off.
FG.Routes["walk-test"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 1,
    toLevel = 60,
    time = 1,
    steps = {
        {
            k = "accept",
            t = "Accept Far",
            q = 8101,
            id = 6,
            m = 1426,
            x = 40,
            y = 71.2,
            lvl = 1,
            wp = { 299, 712, 299, 800, 400, 800 },
        },
        {
            k = "objective",
            t = "Kill wolves",
            n = "Wolf",
            q = 8102,
            o = 1,
            id = 7,
            m = 1426,
            x = 35,
            y = 71.2,
            lvl = 1,
        },
        { k = "grind", t = "Grind", lvl = 60 },
    },
}
useRoute("walk-test")
do
    local n, w, back = FG.Pathing:Aim(0, 299.3, 712)
    assert(n and math.abs(n - 299) < 1 and math.abs(w - 742) < 1 and not back, "along the first leg")
    n, w, back = FG.Pathing:Aim(0, 240, 712)
    assert(n and math.abs(w - 742) < 1 and back, "beside the walk: back to it")
    assert(FG.Pathing:Aim(0, 0, 712) == nil, "far from the walk")
    FG:Set("pathMode", "off")
    assert(FG.Pathing:Aim(0, 299.3, 712) == nil, "the walk turned off")
    FG:Set("pathMode", nil)
    assert(FG.Pathing:Aim(0, 400, 790) == nil, "on the last leg: straight to the place")
    assert(FG.Pathing:Aim(0, 299.3, 712) == nil, "a leg passed is not pointed at again")
end
print("walk ok")

-- Shortest Path Forever: the target sent once, with what stands there; while it guides, no
-- walk on the compass ("auto") and the game's waypoint is its; a journey the player replaces is
-- not sent again until picked on the compass; an objective stays held on its quest's area;
-- the compass follows its way; unlinked, the journey is cancelled.
do
    local sent, current, ended, subscribers = {}, nil, nil, {}
    ShortestPathForever = {
        API = {
            NavigateRoute = function(owner, stops)
                table.insert(sent, { owner = owner, stop = stops[1] })
                current = 1
                return true
            end,
            CurrentStop = function() return current end,
            Ended = function() return ended end,
            Cancel = function()
                current, ended = nil, "cancelled"
                return true
            end,
            Subscribe = function(fn)
                table.insert(subscribers, fn)
                return function() end
            end,
        },
    }
    FG.Pathing:Forget()
    useRoute("walk-test")
    assert(#sent == 1 and sent[1].owner == "Pathwright", "the target sent")
    local stop = sent[1].stop
    assert(stop.map == 1426 and close(stop.x, 0.4) and close(stop.y, 0.712) and stop.kind == "pickup", "where and what")
    waypoint = nil
    FG.Guide:Refresh()
    assert(#sent == 1, "sent once")
    assert(waypoint == nil, "the game's waypoint left to it")
    assert(FG.Pathing:Aim(0, 299.3, 712) == nil, "no walk on the compass while it guides")

    current, ended = nil, "replaced"
    for _, fn in ipairs(subscribers) do
        fn({ ended = true })
    end
    FG.Guide:Refresh()
    assert(#sent == 1, "the player's journey kept")
    assert(waypoint ~= nil, "the game's waypoint back")
    FG.Pathing:Forget()
    FG.Guide:PointToStep(1)
    assert(#sent == 2, "picked on the compass: sent again")

    -- A clear holds while the guide stays on A, not after it points to B or no place.
    do
        local api = ShortestPathForever.API
        local navigate = api.NavigateRoute
        local a, b = { m = 1426, x = 10, y = 20 }, { m = 1426, x = 30, y = 40 }
        local function clear()
            current, ended = nil, "cleared"
            for _, fn in ipairs(subscribers) do
                fn({ ended = true })
            end
        end
        local function sentA(count, what) assert(#sent == count and close(sent[count].stop.x, 0.1), what) end

        FG.Pathing:SetTarget(a)
        local count = #sent
        sentA(count, "A sent")
        clear()
        FG.Pathing:SetTarget(a)
        assert(#sent == count, "manual clear survives a refresh of A")
        FG.Pathing:SetTarget(b)
        assert(#sent == count + 1 and close(sent[count + 1].stop.x, 0.3), "B sent")
        FG.Pathing:SetTarget(a)
        sentA(count + 2, "A sent again after B")

        clear()
        api.NavigateRoute = function() return false end
        FG.Pathing:SetTarget(b)
        api.NavigateRoute = navigate
        assert(#sent == count + 2, "B was rejected")
        FG.Pathing:SetTarget(a)
        sentA(count + 3, "A sent again even after a rejected B")

        clear()
        FG.Pathing:SetTarget(nil)
        FG.Pathing:SetTarget(a)
        sentA(count + 4, "A sent again after there was no target")

        FG.Pathing:Forget()
        FG.Guide:PointToStep(1)
    end

    onQuest[8102] = true
    FG.Guide:PointToStep(2)
    stop = sent[#sent].stop
    assert(stop.kind == "objective" and stop.hold and stop.questID == 8102 and stop.radius, "an objective held")
    onQuest[8102] = nil

    -- Its way on the compass and the arrow: the next point it leads to on the guide's journey
    -- (not on the player's own, nor with the walk forced or off), its leg's words, and the way
    -- to another continent.
    local guidance = { owner = "Pathwright", leg = 1, index = 1, point = { map = 1426, x = 0.31, y = 0.75 } }
    local api = ShortestPathForever.API
    api.Guidance = function()
        if not guidance then return nil, "paused" end
        return guidance
    end
    api.Journey = function() return { owner = "Pathwright", legs = { { mode = "walk", text = "Walk to the dock" } } } end
    FG.Guide:PointToStep(1)
    local n, w, back = FG.Pathing:Aim(0, 299.3, 712)
    assert(close(n, 310) and close(w, 750) and not back, "its next point")
    assert(FG.Pathing:Way().text == "Walk to the dock", "its leg's words")
    assert(FG.Pathing:Aim(1, 299.3, 712) == nil, "its point on another continent")
    assert(FG.Pathing:Remaining(0, 299.3, 712) == nil, "its way is drawn by it")
    FG:Set("pathMode", "on")
    n, w = FG.Pathing:Aim(0, 299.3, 712)
    assert(n and math.abs(w - 742) < 1, "the guide's walk forced")
    FG:Set("pathMode", "off")
    assert(FG.Pathing:Aim(0, 299.3, 712) == nil, "no way with it off")
    FG:Set("pathMode", nil)
    guidance.point.x = 0.32
    assert(close(FG.Pathing:Aim(0, 299.3, 712), 310), "read again only when it changes")
    for _, fn in ipairs(subscribers) do
        fn({ guidance = true })
    end
    assert(close(FG.Pathing:Aim(0, 299.3, 712), 320), "a turn passed: its next point")
    guidance.owner = nil
    for _, fn in ipairs(subscribers) do
        fn({ changed = true })
    end
    assert(FG.Pathing:Aim(0, 299.3, 712) == nil, "the player's own journey is not followed")
    guidance = nil
    FG.Pathing:Forget()
    FG.Guide:PointToStep(1)
    assert(FG.Pathing:Aim(0, 299.3, 712) == nil, "no point to give: none")

    FG:Set("spfLink", false)
    assert(current == nil and ended == "cancelled", "unlinked: cancelled")
    FG:Set("spfLink", nil)
    ShortestPathForever = nil
    FG.Pathing:Forget()
end
print("shortest path ok")

-- The walk drawn on the maps: what is left of it from where the character is (its closest point
-- on it, then its turns, then the place), dots along it, and where they go on the minimap (north
-- up, or turned with the character).
do
    onQuest[8102] = true
    FG.Guide:PointToStep(2)
    onQuest[8102] = nil
    FG.Guide:PointToStep(1)
    local left = FG.Pathing:Remaining(0, 299.3, 712)
    assert(#left == 4 and math.abs(left[1][1] - 299) < 1 and math.abs(left[1][2] - 712) < 1, "from its closest point")
    assert(left[2][2] == 800 and left[3][1] == 400 and math.abs(left[4][1] - 400) < 1, "its turns, then the place")
    left = FG.Pathing:Remaining(0, 240, 712)
    assert(left[1][1] == 240 and #left == 5, "beside it: from the character")
    FG:Set("pathMode", "off")
    assert(FG.Pathing:Remaining(0, 299.3, 712) == nil, "not drawn when off")
    FG:Set("pathMode", nil)

    local dots = FG.PathLines.Sample({ { 0, 0 }, { 0, 10 } }, 5, 100)
    assert(#dots == 3 and dots[3][2] == 10, "a dot every step")
    assert(#FG.PathLines.Sample({ { 0, 0 }, { 0, 100 } }, 5, 4) == 4, "at most so many")
    local x, y = FG.PathLines.OnMinimap(10, 0, 2, nil)
    assert(close(x, 0) and close(y, 20), "north: up")
    x, y = FG.PathLines.OnMinimap(0, 10, 2, nil)
    assert(close(x, -20) and close(y, 0), "west: left")
    x, y = FG.PathLines.OnMinimap(0, 10, 2, math.pi / 2)
    assert(math.abs(x) < 1e-9 and close(y, 20), "facing west on a turning minimap: west is up")
    -- The dots' sizes are settings; larger ones are further apart, smaller ones no closer.
    local size, apart = FG.PathLines.DotSize("pathDotSize")
    assert(size == 5 and apart == 1, "the minimap's dots as before: " .. tostring(size))
    size, apart = FG.PathLines.DotSize("pathMapDotSize")
    assert(size == 6 and apart == 1, "the world map's dots as before: " .. tostring(size))
    FG:Set("pathDotSize", 10)
    FG:Set("pathMapDotSize", 3)
    size, apart = FG.PathLines.DotSize("pathDotSize")
    assert(size == 10 and apart == 2, "twice as large, twice as far apart")
    size, apart = FG.PathLines.DotSize("pathMapDotSize")
    assert(size == 3 and apart == 1, "smaller dots keep their spacing")
    FG:Set("pathDotSize", nil)
    FG:Set("pathMapDotSize", nil)
end
print("walk on the maps ok")

-- The NPC pointed at is marked above its head when its nameplate shows: a place picked on the
-- compass (Marryk Nurribit, NPC 944), on the nameplate showing him, gone with it, back when it
-- shows again.
do
    local realGUID, realExists = UnitGUID, UnitExists
    local plates = { nameplate2 = "Creature-0-1-2-3-299-0000", nameplate3 = "Creature-0-1-2-3-944-0000" }
    UnitGUID = function(u) return plates[u] or realGUID(u) end
    UnitExists = function(u) return plates[u] ~= nil end
    C_NamePlate = { GetNamePlateForUnit = function(u) return plates[u] and CreateFrame("Frame") end }
    local marryk
    for _, p in ipairs(FG.Nearby:Around(0, 299.3, 712)) do
        if p.npc == 944 then marryk = p end
    end
    assert(marryk, "the place knows its NPC")
    -- Out of reach for the arrival test: far from the character.
    marryk.x = 40
    FG.Guide:PointToPlace(marryk)
    assert(FG.NpcMark:Unit() == "nameplate3", "marked on his nameplate")
    plates.nameplate3 = nil
    fire("NAME_PLATE_UNIT_REMOVED", "nameplate3")
    assert(FG.NpcMark:Unit() == nil, "gone with it")
    plates.nameplate3 = "Creature-0-1-2-3-944-0000"
    fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
    assert(FG.NpcMark:Unit() == "nameplate3", "back with it")
    FG.Guide:PointToStep(1)
    assert(FG.NpcMark:Unit() == nil, "another target: no mark")
    UnitGUID, UnitExists, C_NamePlate = realGUID, realExists, nil
    FG.Nearby:Forget()
end
print("npc mark ok")

-- The arrow (off by default): the chevron's frame for a turn (64 frames, 8 a row, counter-
-- clockwise), on the guide's place when turned on.
do
    local f, left, right, top, bottom = FG.Arrow.Frame(0)
    assert(f == 0 and left == 0 and right == 0.125 and top == 0 and bottom == 0.125, "straight ahead: the first")
    f, left, _, top = FG.Arrow.Frame(math.pi / 2)
    assert(f == 16 and left == 0 and top == 0.25, "a quarter turn left: the third row")
    assert(FG.Arrow.Frame(2 * math.pi - 0.01) == 0, "almost a full turn: ahead again")
    assert(FG.Arrow:Target() == nil, "off by default")
    FG:Set("arrowShown", true)
    local t = FG.Arrow:Target()
    assert(t and t.m == 1426 and t.x == 40, "on the guide's place")
    FG:Set("arrowShown", nil)
    assert(FG.Arrow:Target() == nil, "off again")
end
print("arrow ok")

-- The quest panel: one line a quest in both modes; folded, no line.
local logEntries, logInfo = C_QuestLog.GetNumQuestLogEntries, C_QuestLog.GetInfo
C_QuestLog.GetNumQuestLogEntries = function() return 6 end
C_QuestLog.GetInfo = function(i) return { questID = 8100 + i, title = "Quest " .. i, level = 1 } end
FG:Set("trackerAll", true)
FG.Tracker:Refresh()
assert(#FG.Tracker.shown == 6 and FG.Tracker.lines == 6, "a line a quest, got " .. FG.Tracker.lines)
-- A quest item button shows the item's cooldown, and clears it once the item is ready.
do
    local realInfo, realLogIndex, realCooldown =
        GetQuestLogSpecialItemInfo, C_QuestLog.GetLogIndexForQuestID, GetQuestLogSpecialItemCooldown
    local realContainer = C_Container
    C_QuestLog.GetLogIndexForQuestID = function(q) return q - 8100 end
    GetQuestLogSpecialItemInfo = function(i) return i == 1 and "item:123" or nil, 134 end
    local cd = { 100, 30 }
    GetQuestLogSpecialItemCooldown = function() return cd[1], cd[2], 1 end
    FG.Tracker:Refresh()
    local button
    for _, f in ipairs(frames) do
        if f:GetName() == "PathwrightItemButton1" then button = f end
    end
    assert(button and button.link == "item:123", "the quest item button is made")
    local applied
    button.cooldown.SetCooldown = function(_, start, duration) applied = { start, duration } end
    FG.Tracker:Cooldowns()
    assert(applied and applied[1] == 100 and applied[2] == 30, "the cooldown shows on the quest item button")
    cd = { 0, 0 }
    FG.Tracker:Cooldowns()
    assert(applied[1] == 0 and applied[2] == 0, "no spinner once the item is ready")
    GetQuestLogSpecialItemInfo, C_QuestLog.GetLogIndexForQuestID, GetQuestLogSpecialItemCooldown =
        realInfo, realLogIndex, realCooldown
    C_Container = realContainer
    FG.Tracker:Refresh()
end
-- Hovering a quest line: whether the quest can be shared, asked when the tooltip opens.
do
    local realPush, realIndex = C_QuestLog.IsPushableQuest, C_QuestLog.GetLogIndexForQuestID
    local realSelect, realPushable, realSelection = SelectQuestLogEntry, GetQuestLogPushable, GetQuestLogSelection
    local realSecret, realLines = issecretvalue, GameTooltip.lines
    C_QuestLog.GetLogIndexForQuestID = function(q) return q - 8100 end
    local line
    for _, f in ipairs(frames) do
        if rawget(f, "questID") == 8102 and f._shown then line = f end
    end
    assert(line, "a quest line")
    local function hover()
        GameTooltip.lines = {}
        line:GetScript("OnEnter")(line)
        return GameTooltip.lines
    end
    local function has(lines, text)
        for i, l in ipairs(lines) do
            if l:find(text, 1, true) then return i end
        end
    end
    local hint = "Maj-clic" -- the click hint, in the language of the moment
    C_QuestLog.IsPushableQuest = function() return true end
    local lines = hover()
    assert(has(lines, "can be shared with your party") and not has(lines, "can't be shared"), "the sharable line")
    assert(has(lines, "can be shared") < has(lines, hint) and has(lines, hint) == #lines, "before the click hint")
    C_QuestLog.IsPushableQuest = function() return false end
    lines = hover()
    assert(has(lines, "can't be shared with your party") < has(lines, hint), "the not sharable line")
    C_QuestLog.GetLogIndexForQuestID = function() return nil end
    lines = hover()
    assert(not has(lines, "shared with your party") and has(lines, hint), "no line when it cannot tell")
    C_QuestLog.GetLogIndexForQuestID = function(q) return q - 8100 end
    -- A hidden answer: no line, no error.
    local hidden = {}
    C_QuestLog.IsPushableQuest = function() return hidden end
    issecretvalue = function(v) return v == hidden end
    local ok, err = pcall(hover)
    assert(ok, "no error on a hidden value: " .. tostring(err))
    assert(not has(GameTooltip.lines, "shared with your party"), "no line for a hidden value")
    assert(FG.QuestLog.IsSharable(8102) == nil, "a hidden value is no answer")
    issecretvalue = realSecret
    -- The older path: select the entry, ask, put the selection back.
    C_QuestLog.IsPushableQuest = nil
    local selected, answer = 5, true
    GetQuestLogSelection = function() return selected end
    SelectQuestLogEntry = function(i) selected = i end
    GetQuestLogPushable = function()
        assert(selected == 2, "asked for the quest's own entry")
        return answer
    end
    assert(FG.QuestLog.IsSharable(8102) == true and selected == 5, "the older path: yes, selection restored")
    answer = false
    assert(FG.QuestLog.IsSharable(8102) == false and selected == 5, "the older path: no, selection restored")
    answer = hidden
    issecretvalue = function(v) return v == hidden end
    assert(FG.QuestLog.IsSharable(8102) == nil and selected == 5, "the older path: hidden, selection restored")
    issecretvalue = realSecret
    C_QuestLog.IsPushableQuest, C_QuestLog.GetLogIndexForQuestID = realPush, realIndex
    SelectQuestLogEntry, GetQuestLogPushable, GetQuestLogSelection = realSelect, realPushable, realSelection
    GameTooltip.lines = realLines
end
-- A click on a quest makes the game track it, as from the game's own tracker.
for _, f in ipairs(frames) do
    if rawget(f, "questID") == 8102 and f._shown then
        f:GetScript("OnClick")(f, "LeftButton")
        break
    end
end
assert(C_SuperTrack.quest == 8102, "the clicked quest tracked by the game: " .. tostring(C_SuperTrack.quest))
FG:Save("guideMode", "minimal")
FG.Tracker:Refresh()
assert(FG.Tracker.lines == 6, "the same with the minimal guide")
FG:Save("guideMode", nil)
-- The guide's button hides the whole panel (kept), the bank shows it while open.
FG.Tracker:Toggle()
FG.Tracker:Refresh()
assert(not FG.Tracker.visible and PathwrightDB.settings.questPanel == false, "hidden by the guide's button")
FG.Tracker:ShowItems(true)
assert(FG.Tracker.visible, "shown at the bank")
FG.Tracker:ShowItems(false)
assert(not FG.Tracker.visible, "hidden again after the bank")
FG.Tracker:Toggle()
FG.Tracker:Refresh()
assert(FG.Tracker.visible, "shown again")
FG:Set("trackerAll", false)
C_QuestLog.GetNumQuestLogEntries, C_QuestLog.GetInfo = logEntries, logInfo
print("quest panel ok")

-- A list longer than the screen: the panel stops above the bottom, the wheel reaches the rest.
do
    local entries, info = C_QuestLog.GetNumQuestLogEntries, C_QuestLog.GetInfo
    local realItem, realIndex = GetQuestLogSpecialItemInfo, C_QuestLog.GetLogIndexForQuestID
    local realControl, realLockdown = IsControlKeyDown, InCombatLockdown
    C_QuestLog.GetNumQuestLogEntries = function() return 10 end
    C_QuestLog.GetInfo = function(i) return { questID = 8200 + i, title = "Long " .. i, level = 1 } end
    C_QuestLog.GetLogIndexForQuestID = function(q) return q - 8200 end
    local used -- the log index of the quest with a usable item
    GetQuestLogSpecialItemInfo = function(i) return i == used and "item:456" or nil, 134 end
    IsControlKeyDown = function() return false end
    local panel
    for _, f in ipairs(frames) do
        if f:GetName() == "PathwrightTracker" then panel = f end
    end
    local height, wheel
    local top = 150
    panel.SetHeight = function(_, h) height = h end
    panel.GetTop = function() return top end
    panel.EnableMouseWheel = function(_, on) wheel = on end
    FG:Set("trackerAll", true)
    FG:Set("trackerQuests", 10)
    -- The titles of the lines shown, from the top.
    local function titles()
        local out = {}
        for _, f in ipairs(frames) do
            local n = f._shown and rawget(f, "_parent") == panel and rawget(f, "questID")
            if n and n > 8200 then out[#out + 1] = n - 8200 end
        end
        table.sort(out)
        return table.concat(out, " ")
    end
    local function item()
        for _, f in ipairs(frames) do
            if f:GetName() == "PathwrightItemButton1" then return f._shown and f.link == "item:456" end
        end
    end
    FG.Tracker:Refresh()
    assert(#FG.Tracker.shown == 10, "ten quests listed")
    used = FG.Tracker.shown[10] - 8200
    FG.Tracker:Refresh()
    assert(height <= top - 10, "the panel stays on the screen: " .. height)
    local shown = FG.Tracker.last
    assert(FG.Tracker.first == 1 and shown < 10 and wheel == true, "the rest scrolls")
    assert(not item(), "no button for an item out of view")
    local before = titles()
    for _ = 1, 20 do
        panel.OnMouseWheel(panel, -1)
    end
    assert(FG.Tracker.last == 10 and FG.Tracker.first == 11 - shown, "scrolled to the last quest")
    assert(titles() ~= before and height <= top - 10, "other lines, same cap")
    assert(item(), "its item button comes with it")
    -- In combat a protected panel does not move: the wheel applies once the fight is over.
    panel.IsProtected = function() return true end
    InCombatLockdown = function() return true end
    local scrolled, kept = titles(), height
    panel.OnMouseWheel(panel, 1)
    assert(titles() == scrolled and height == kept, "nothing moves in combat")
    InCombatLockdown = realLockdown
    FG.Tracker:Refresh()
    assert(titles() ~= scrolled and FG.Tracker.first == 10 - shown, "scrolled after the fight")
    panel.IsProtected = nil
    -- The card above grows (docked): fitted again to the room left.
    top = 120
    panel.OnUpdate(panel)
    assert(height <= top - 10, "fitted to the new room: " .. height)
    -- Dragged by its lowest line towards the bottom of the screen: nothing is fitted until the drop.
    local lowest
    for _, f in ipairs(frames) do
        if rawget(f, "_parent") == panel and rawget(f, "questID") == FG.Tracker.shown[FG.Tracker.last] and f._shown then
            lowest = f
        end
    end
    local layout = FG.Guide:Layout()
    local point, moving = layout.trackerPoint, false
    panel.StartMoving = function() moving = true end
    panel.StopMovingOrSizing = function() moving = false end
    panel.GetLeft = function() return 40 end
    local held, tall, last = titles(), height, FG.Tracker.last
    local pin, refresh, pins, refreshes = FG.PinTopIfNeeded, FG.Tracker.Refresh, 0, 0
    FG.PinTopIfNeeded = function(...)
        pins = pins + 1
        return pin(...)
    end
    lowest.OnDragStart(lowest, "LeftButton")
    assert(moving, "dragged by a line")
    top = 80
    panel.OnUpdate(panel)
    FG.Tracker:Refresh()
    panel.OnMouseWheel(panel, 1)
    assert(titles() == held and height == tall and FG.Tracker.last == last, "nothing moves during the drag")
    assert(lowest._shown and pins == 0, "the line held stays, the panel is not placed again")
    lowest.OnDragStop(lowest)
    assert(not moving and layout.trackerPoint ~= point, "dropped, its place saved")
    FG.Tracker.Refresh = function(...)
        refreshes = refreshes + 1
        return refresh(...)
    end
    panel.OnUpdate(panel)
    panel.OnUpdate(panel)
    assert(refreshes == 1, "fitted once after the drop, got " .. refreshes)
    assert(height <= top - 10 and height < tall, "fitted where it was dropped: " .. height)
    FG.PinTopIfNeeded, FG.Tracker.Refresh = pin, refresh
    layout.trackerPoint, panel.placed = point, nil
    panel.StartMoving, panel.StopMovingOrSizing, panel.GetLeft = nil, nil, nil
    -- Another tab clicked in combat on a scrolled, protected panel: it waits for the fight's end.
    local bankItems, tab = FG.Bank.Items, FG:Get("trackerTab")
    FG.Bank.Items = function() return { { id = 1, name = "One", bags = 0, need = 1, quests = {} } }, 0 end
    panel.OnMouseWheel(panel, -1)
    panel.OnMouseWheel(panel, -1)
    local protected = { panel }
    for _, f in ipairs(frames) do
        if rawget(f, "_parent") == panel and rawget(f, "text") then protected[#protected + 1] = f end
    end
    for _, f in ipairs(protected) do
        f.IsProtected = function() return true end
    end
    InCombatLockdown = function() return true end
    local seen = titles()
    FG:Set("trackerTab", "items")
    FG.Tracker:Refresh()
    assert(FG.Tracker.tab == "quests" and titles() == seen, "the tab and its lines stay together")
    InCombatLockdown = realLockdown
    for _, f in ipairs(protected) do
        f.IsProtected = nil
    end
    FG.Tracker:Refresh()
    assert(FG.Tracker.tab == "items" and FG.Tracker.first == 1, "shown from its top after the fight")
    -- Protected by the item button's anchor alone: the line in view holding it, not the first one.
    FG:Set("trackerTab", "quests")
    FG.Tracker:Refresh()
    for _ = 1, 20 do
        panel.OnMouseWheel(panel, -1)
    end
    assert(FG.Tracker.first > 1 and item(), "scrolled to the item")
    local holder
    for _, f in ipairs(frames) do
        if rawget(f, "_parent") == panel and f._shown and rawget(f, "questID") == FG.Tracker.shown[10] then
            holder = f
        end
    end
    panel.IsProtected = function() return true end
    holder.IsProtected = panel.IsProtected
    InCombatLockdown = function() return true end
    seen = titles()
    FG:Set("trackerTab", "items")
    FG.Tracker:Refresh()
    assert(FG.Tracker.tab == "quests" and titles() == seen, "held for the item's line alone")
    InCombatLockdown = realLockdown
    panel.IsProtected, holder.IsProtected = nil, nil
    FG.Tracker:Refresh()
    assert(FG.Tracker.tab == "items" and FG.Tracker.first == 1, "then shown from its top")
    FG.Bank.Items = bankItems
    FG:Set("trackerTab", tab)
    FG.Tracker:Refresh()
    -- A place saved anchored by the bottom: the top is read with the whole list's height, saved, and
    -- the cap measured from it.
    local saved, anchor = layout.trackerPoint, "BOTTOMLEFT"
    height = nil
    panel.GetPoint = function() return anchor end
    panel.GetLeft = function() return 40 end
    panel.GetTop = function() return height and (anchor == "BOTTOMLEFT" and 20 + height or top) end
    local setPoint = panel.SetPoint
    panel.SetPoint = function(_, p, _, _, _, y)
        if p == "TOPLEFT" and y then
            anchor, top = p, y
        end
    end
    FG.Tracker:Refresh()
    local whole = 20 + 30 + 10 * 16 + 6
    assert(layout.trackerPoint[5] == whole, "the top of the whole list saved: " .. tostring(layout.trackerPoint[5]))
    assert(height <= whole - 10, "capped under that top: " .. height)
    panel.GetPoint, panel.GetLeft, panel.SetPoint = nil, nil, setPoint
    panel.GetTop = function() return top end
    layout.trackerPoint, panel.placed = saved, nil
    -- Everything fits: no scrolling, the wheel is the camera's again.
    top = 900
    panel.OnUpdate(panel)
    assert(FG.Tracker.first == 1 and FG.Tracker.last == 10 and wheel == false, "all shown")
    panel.SetHeight, panel.GetTop, panel.EnableMouseWheel = nil, nil, nil
    C_QuestLog.GetNumQuestLogEntries, C_QuestLog.GetInfo = entries, info
    GetQuestLogSpecialItemInfo, C_QuestLog.GetLogIndexForQuestID = realItem, realIndex
    IsControlKeyDown = realControl
    FG:Set("trackerAll", false)
    FG:Set("trackerQuests", nil)
    FG.Tracker:Refresh()
    print("quest panel scroll ok")
end

-- The windows' size: Ctrl + mouse wheel only, the wheel alone is the camera's.
local scaleBefore = FG:Get("scale")
IsControlKeyDown = function() return false end
FG.Card:Frame():OnMouseWheel(1)
assert(FG:Get("scale") == scaleBefore, "the wheel alone does not resize")
IsControlKeyDown = function() return true end
FG.Card:Frame():OnMouseWheel(1)
assert(FG:Get("scale") > scaleBefore, "Ctrl + wheel resizes")
FG:Save("scale", nil)
print("window size ok")

-- Items to keep: the common items of the quests not turned in yet (not quest items), in the bags
-- and the bank; the bank is read when opened, an item can be marked by hand as being there.
FG.Routes["keep-test"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 1,
    toLevel = 60,
    time = 1,
    steps = {
        { k = "accept", t = "Accept Cloth", q = 9001, id = 1, m = 1426, x = 29.93, y = 71.2, lvl = 1 },
        {
            k = "objective",
            t = "Linen Cloth x10",
            q = 9001,
            o = 1,
            e = "item",
            id = 2589,
            n = "Linen Cloth",
            c = 10,
            lvl = 1,
        },
        { k = "objective", t = "Wolf Meat x8", q = 9001, o = 2, e = "item", id = 750, n = "Wolf Meat", lvl = 1 },
        { k = "turnin", t = "Turn in Cloth", q = 9001, id = 1, m = 1426, x = 29.93, y = 71.2, lvl = 1 },
        { k = "grind", t = "Grind", lvl = 60 },
    },
}
itemClasses[2589] = 7
onQuest[9001] = true
useRoute("keep-test")
local keep = FG.Bank:Items()
assert(#keep == 1 and keep[1].id == 2589 and keep[1].need == 10, "the cloth, not the quest item")
bags[2589], bank[2589] = 4, 6
assert(FG.Bank:Items()[1].bags == 4 and FG.Bank:Items()[1].bank == nil, "the bank not seen yet")
FG.Bank:ToggleMark(2589)
assert(FG.Bank:Items()[1].marked, "marked by hand as in the bank")
fire("BANKFRAME_OPENED")
local atBank = FG.Bank:Items()[1]
assert(atBank.bank == 6 and not atBank.marked, "the bank read, the mark no longer needed")
assert(atBank.hint == "take", "needed soon: to take")
FG.Tracker:Refresh()
assert(FG.Tracker.tab == "items", "the bank shows the items tab")
fire("BANKFRAME_CLOSED")
FG.Tracker:Refresh()
assert(FG.Tracker.tab == "quests" and FG.Bank:Items()[1].hint == nil, "back to the quests")
-- An item needed much later shows once owned (or when all are asked for).
UnitLevel = function() return 1 end
FG.Routes["keep-test"].steps[3] =
    { k = "objective", t = "Silk x4", q = 9001, o = 2, e = "item", id = 4306, n = "Silk", c = 4, lvl = 20 }
itemClasses[4306] = 7
useRoute("keep-test")
local shownNow, later = FG.Bank:Items()
assert(#shownNow == 1 and later == 1, "the silk needed at 20 waits")
assert(#FG.Bank:Items(true) == 2, "all of them when asked")
bags[4306] = 2
assert(#FG.Bank:Items() == 2, "owned: shown")
bags[4306] = nil
UnitLevel = function() return playerLevel end
completed[9001], onQuest[9001] = true, nil
assert(#FG.Bank:Items(true) == 0, "turned in: nothing to keep")
-- Before the Profile addon made the character's saved data (early tracker refresh): nothing, no error.
do
    local realCharacters = PathwrightDB.characters
    PathwrightDB.characters = {}
    local none, later = FG.Bank:Items(true)
    assert(#none == 0 and later == 0, "no character data yet: no item")
    FG.Bank:ToggleMark(2589)
    PathwrightDB.characters = realCharacters
end
completed[9001], bags[2589], bank[2589] = nil, nil, nil
print("items to keep ok")

-- Gone back to a step already done: the minimal strip still shows it, marked done.
onQuest[9001] = true
FG:Save("guideMode", "minimal")
useRoute("keep-test")
FG.Guide:Go(1)
local strip = FG.Mini:Frame()
assert(strip.name:GetText() == "Accept Cloth", "the step gone back to: " .. tostring(strip.name:GetText()))
assert(strip.verb:GetText():find("faite", 1, true), "marked done: " .. strip.verb:GetText())
FG:Save("guideMode", nil)
onQuest[9001] = nil
print("minimal strip on a done step ok")

do
    -- A step done with mobs to kill on the way to it: their line stays, greyed with it (the XP
    -- bar's box still holds their XP).
    FG.Routes["farm-done-test"] = {
        race = 7,
        class = 8,
        faction = "Alliance",
        fromLevel = 1,
        toLevel = 60,
        time = 1,
        steps = {
            { k = "accept", t = "Accept A", q = 9111, id = 1, m = 1426, x = 10, y = 10, lvl = 1, fk = 10, fx = 2093 },
            { k = "grind", t = "Grind", lvl = 60 },
        },
    }
    onQuest[9111] = true
    useRoute("farm-done-test")
    FG.Guide:Go(1)
    local farmRow = FG.Guide.view.tasks[1]
    assert(farmRow.kind == "farm" and farmRow.done, "the mobs on the way, listed as done")
    assert(farmRow.count == "~2,093 XP", "their planned XP: " .. farmRow.count)
    assert(FG.Guide.view.tasks[2].index == 1 and FG.Guide.view.tasks[2].done, "then the step, done")
    onQuest[9111] = nil
    print("mobs on the way of a done step ok")
end

-- The next steps show those done already (greyed), not hidden.
FG.Routes["next-test"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 1,
    toLevel = 60,
    time = 1,
    steps = {
        { k = "accept", t = "Accept A", q = 9101, id = 1, m = 1426, x = 10, y = 10, lvl = 1 },
        { k = "accept", t = "Accept B", q = 9102, id = 2, m = 1426, x = 50, y = 50, lvl = 1 },
        { k = "accept", t = "Accept C", q = 9103, id = 3, m = 1426, x = 60, y = 60, lvl = 1 },
        { k = "grind", t = "Grind", lvl = 60 },
    },
}
onQuest[9102] = true
useRoute("next-test")
local nextSteps = {}
for _, v in ipairs(FG.Guide.view.next) do
    if v.index then nextSteps[v.index] = v end
end
assert(nextSteps[2] and nextSteps[2].done, "B, done already, listed as done")
assert(nextSteps[3] and not nextSteps[3].done, "C to do")
onQuest[9102] = nil
print("done next steps ok")

-- Pages: two objectives close together are one page, kept until both are done; the turn-in of
-- their quest, elsewhere, is the next page and does not show them again (its progress instead).
FG.Routes["page-test"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 1,
    toLevel = 60,
    time = 1,
    steps = {
        {
            k = "objective",
            t = "Kill Black Ravager",
            n = "Black Ravager",
            q = 9201,
            o = 1,
            id = 11,
            m = 1431,
            x = 66.8,
            y = 30.5,
            lvl = 1,
        },
        {
            k = "objective",
            t = "Kill Young Black Ravager",
            n = "Young Black Ravager",
            q = 9201,
            o = 2,
            id = 12,
            m = 1431,
            x = 68.3,
            y = 28.3,
            lvl = 1,
        },
        { k = "turnin", t = "Turn in Ira's Dagger", q = 9201, id = 13, m = 1431, x = 75, y = 45, lvl = 1 },
        { k = "grind", t = "Grind", lvl = 60 },
    },
}
local ravagers = {
    { text = "Black Ravager slain: 0/10", numFulfilled = 0, numRequired = 10, finished = false },
    { text = "Young Black Ravager slain: 0/10", numFulfilled = 0, numRequired = 10, finished = false },
}
local pageObjectives = C_QuestLog.GetQuestObjectives
C_QuestLog.GetQuestObjectives = function(q) return q == 9201 and ravagers or pageObjectives(q) end
onQuest[9201] = true
useRoute("page-test")
local function page()
    local out = {}
    for _, v in ipairs(FG.Guide.view.tasks) do
        table.insert(out, v.index)
    end
    return table.concat(out, ",")
end
assert(page() == "1,2", "the two objectives together: " .. page())
ravagers[1].numFulfilled, ravagers[1].finished = 10, true
fire("QUEST_LOG_UPDATE")
runTimers()
assert(page() == "1,2" and char.guide.step == 2, "the page stays until both are done: " .. page())
Press("next")
assert(page() == "3", "the turn-in alone, not its objectives again: " .. page())
local turnin = FG.Guide.view.tasks[1]
assert(turnin.have == 10 and turnin.need == 20, "the turn-in shows how far the quest is")
Press("prev")
assert(page() == "1,2", "back to the objectives' page: " .. page())
C_QuestLog.GetQuestObjectives = pageObjectives
onQuest[9201] = nil
print("pages ok")

-- Objectives whose names hold one another: "Night Web Spider" is not "Young Night Web Spider",
-- whichever comes first in the log and whatever the text's form (Forever's or Classic's).
FG.Routes["spider-test"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 1,
    toLevel = 60,
    time = 1,
    steps = {
        {
            k = "objective",
            t = "Kill Young Night Web Spider x10",
            n = "Young Night Web Spider",
            q = 9301,
            o = 1,
            e = "npc",
            id = 1504,
            m = 1431,
            x = 28.6,
            y = 57.7,
            lvl = 1,
        },
        {
            k = "objective",
            t = "Kill Night Web Spider x8",
            n = "Night Web Spider",
            q = 9301,
            o = 2,
            e = "npc",
            id = 1505,
            m = 1431,
            x = 24.8,
            y = 59.7,
            lvl = 1,
        },
        { k = "turnin", t = "Turn in Night Web's Hollow", q = 9301, id = 13, m = 1431, x = 32, y = 66, lvl = 1 },
        { k = "grind", t = "Grind", lvl = 60 },
    },
}
for _, texts in ipairs({
    { "10/10 Young Night Web Spider slain", "2/8 Night Web Spider slain", young = 1 },
    { "Young Night Web Spider slain: 10/10", "Night Web Spider slain: 2/8", young = 1 },
    { "2/8 Night Web Spider slain", "10/10 Young Night Web Spider slain", young = 2 },
}) do
    local spiders = {}
    for i, text in ipairs(texts) do
        local young = i == texts.young
        spiders[i] = {
            text = text,
            numFulfilled = young and 10 or 2,
            numRequired = young and 10 or 8,
            finished = young,
        }
    end
    C_QuestLog.GetQuestObjectives = function(q) return q == 9301 and spiders or pageObjectives(q) end
    onQuest[9301] = true
    useRoute("spider-test")
    FG.Guide:Resync()
    assert(char.guide.step == 2, "the older spiders still to kill (" .. texts[1] .. "), step " .. char.guide.step)
    -- On one page with the young ones (the same hollow).
    local task
    for _, v in ipairs(FG.Guide.view.tasks) do
        if v.index == 2 then task = v end
    end
    assert(task.have == 2 and task.need == 8, "their own count: " .. tostring(task.have) .. "/" .. tostring(task.need))
end
C_QuestLog.GetQuestObjectives = pageObjectives
onQuest[9301] = nil
print("objectives by name ok")

-- Texts: in the language chosen in the settings, else the game's; English without a
-- translation; Mexican Spanish as Spain's.
assert(FG.T("Accept") == "Prendre", "the game's language: " .. FG.T("Accept"))
FG:Save("locale", "deDE")
assert(FG.T("Accept") == "Annehmen" and FG.T("No such text") == "No such text", "the chosen language")
FG:Save("locale", "esMX")
assert(FG.T("Accept") == "Aceptar", "Mexican Spanish")
FG:Save("locale", "enUS")
assert(FG.T("Accept") == "Accept", "English")
FG:Save("locale", "xxXX")
assert(FG.T("Accept") == "Prendre", "an unknown language: the game's")
FG:Save("locale", nil)
print("languages ok")

-- The tracker lists the guide's quests in progress even when the quest log lists none
-- (headers collapsed in the quest log window).
FG.Routes["tracker-test"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 1,
    toLevel = 60,
    time = 1,
    steps = {
        { k = "accept", t = "Accept Logged", q = 7101, lvl = 1 },
        { k = "turnin", t = "Turn in Logged", q = 7101, lvl = 1 },
        { k = "grind", t = "Grind", lvl = 60 },
    },
}
useRoute("tracker-test")
onQuest[7101] = true
local entries = C_QuestLog.GetNumQuestLogEntries
C_QuestLog.GetNumQuestLogEntries = function() return 0 end
FG.Tracker:Refresh()
assert(FG.Tracker.shown[1] == 7101, "guide quest listed without the log")
C_QuestLog.GetNumQuestLogEntries = entries
onQuest[7101] = nil
print("tracker from the guide ok")

-- During combat, a box made protected by a secure button hanging on it (a quest item button)
-- keeps its size: the game would block the change. Resized after the fight.
local box = FG.Guide:Box()
local resized = false
box.SetHeight = function() resized = true end
box.IsProtected = function() return true end
InCombatLockdown = function() return true end
FG.Guide:Refresh()
assert(not resized, "a protected box resized during combat")
InCombatLockdown = function() return false end
fire("PLAYER_REGEN_ENABLED")
assert(resized, "resized after the fight")
print("combat layout ok")

-- Every window moves when dragged from anywhere on it, its rows and buttons too (GitHub #1); where
-- it was dropped is saved. Nothing moves while the windows are locked, nor a window the game
-- protects during combat. A click on a row still acts, not the release that ends a drag.
local function named(name)
    for _, f in ipairs(frames) do
        if f:GetName() == name then return f end
    end
end
local function childOf(window, test)
    for _, f in ipairs(frames) do
        local p = rawget(f, "_parent")
        while type(p) == "table" and p ~= window do
            p = rawget(p, "_parent")
        end
        if p == window and rawget(f, "OnDragStart") and test(f) then return f end
    end
end
local function watchMoves(window)
    local d = { moves = 0 }
    window.StartMoving = function() d.moves = d.moves + 1 end
    window.StopMovingOrSizing = function() d.stops = (d.stops or 0) + 1 end
    window.GetLeft = function() return 120 end
    window.GetTop = function() return 640 end
    window.GetPoint = function() return "TOPLEFT", UIParent, "BOTTOMLEFT", 120, 640 end
    return d
end
local function drag(handle)
    handle.OnDragStart(handle, "LeftButton")
    handle.OnDragStop(handle)
end
do
    local strip = named("PathwrightToolstrip")
    local motion = watchMoves(strip)
    local anchor
    strip.SetPoint = function(_, ...) anchor = { ... } end
    local state = FG.Guide:State()
    state.toolstripPoint = { "BOTTOM", "UIParent", "BOTTOM", 80, 140 }
    FG.Toolstrip:Refresh()
    assert(anchor[1] == "BOTTOMLEFT" and anchor[2] == FG.Card:Frame() and anchor[3] == "TOPLEFT" and anchor[5] == 6)
    drag(strip)
    assert(motion.moves == 0, "the docked toolstrip stays on the guide")
    Option("Pathwright_toolstripUnlocked"):SetValue(true)
    assert(anchor[4] == 80 and anchor[5] == 140, "unlock restores a previously saved position")
    drag(strip)
    assert(motion.moves == 1 and state.toolstripPoint[4] == 120, "unlocked drag saves the new position")
    InCombatLockdown = function() return true end
    FG:Save("toolstripUnlocked", false)
    assert(anchor[2] == UIParent and FG.Toolstrip.pending, "redocking waits for combat to end")
    InCombatLockdown = function() return false end
    fire("PLAYER_REGEN_ENABLED")
    assert(anchor[2] == FG.Card:Frame(), "redocked after combat")
    Press("mode")
    assert(anchor[2] == FG.Mini:Frame() and anchor[5] > 6, "the strip clears the minimal guide header")
    Press("mode")
    FG:Save("toolstripUnlocked", true)
    assert(anchor[4] == 120 and anchor[5] == 640, "unlock restores the last drag")
    FG.Toolstrip:ResetPosition()
    assert(anchor[2] == FG.Card:Frame() and not state.toolstripPoint, "reset returns above the guide")
    FG:Save("toolstripUnlocked", nil)
    strip.SetPoint = nil
end
do
    FG.Stats:ToggleBoard()
    local board = FG.Stats.board
    local motion = watchMoves(board)
    drag(board)
    assert(motion.moves == 1 and motion.stops == 1, "the leaderboard can be dropped without a position callback")
    board:Hide()
end
local realDragTime = GetTime
local dragNow = 100
GetTime = function() return dragNow end
local pointed
local realPointToStep = FG.Guide.PointToStep
FG.Guide.PointToStep = function(_, index) pointed = index end

local card = FG.Card:Frame()
local cardMoves = watchMoves(card)
local stepRow = card.rows[1]
assert(stepRow and stepRow.index and stepRow.OnDragStart, "the card's first step row passes drags on")
FG.Guide:State().point = nil
drag(stepRow)
local saved = FG.Guide:State().point
assert(cardMoves.moves == 1 and cardMoves.stops == 1, "dragging a step row moves the card")
assert(saved and saved[1] == "TOPLEFT" and saved[4] == 120 and saved[5] == 640, "the card's place saved")
pointed = nil
stepRow.OnClick(stepRow, "LeftButton")
assert(pointed == nil, "the release ending the drag is no click")
dragNow = dragNow + 1
stepRow.OnClick(stepRow, "LeftButton")
assert(pointed == stepRow.index, "a click on the row still points at its step")
assert(rawget(stepRow, "OnEnter"), "the row keeps its tooltip")
FG:Set("lockFrames", true)
FG.Guide:State().point = nil
drag(stepRow)
drag(card)
assert(cardMoves.moves == 1 and FG.Guide:State().point == nil, "locked windows do not move")
FG:Set("lockFrames", nil)
drag(card)
assert(cardMoves.moves == 2, "the card itself still moves")

-- The quest panel: its lines move it; protected by its secure quest item buttons, not in combat.
local tracker = named("PathwrightTracker")
local trackerMoves = watchMoves(tracker)
local trackerLine = childOf(tracker, function(f) return rawget(f, "track") ~= nil end)
assert(trackerLine, "the quest panel's lines pass drags on")
local secureItem = named("PathwrightItemButton1")
assert(not secureItem or not rawget(secureItem, "OnDragStart"), "secure quest item buttons left alone")
FG.Guide:Layout().trackerPoint = nil
drag(trackerLine)
assert(trackerMoves.moves == 1, "dragging a quest line moves the quest panel")
assert(FG.Guide:Layout().trackerPoint and FG.Guide:Layout().trackerPoint[4] == 120, "the quest panel's place saved")
tracker.IsProtected = function() return true end
InCombatLockdown = function() return true end
drag(trackerLine)
assert(trackerMoves.moves == 1, "a protected window does not move during combat")
InCombatLockdown = function() return false end
drag(trackerLine)
assert(trackerMoves.moves == 2, "it moves again after the fight")
tracker.IsProtected = nil
FG.Guide:Layout().trackerPoint = nil
tracker.placed = nil
FG.Tracker:Refresh()

-- A line that inherited the quest item buttons' protection (the newer clients): in combat it keeps
-- its place and visibility, its texts still change; all of it back once the fight ends.
do
    local frozenLine = childOf(tracker, function(f) return rawget(f, "track") ~= nil end)
    local frozenMoves = 0
    local realClear = frozenLine.ClearAllPoints
    frozenLine.ClearAllPoints = function() frozenMoves = frozenMoves + 1 end
    frozenLine.IsProtected = function() return true end
    frozenLine:Hide()
    InCombatLockdown = function() return true end
    FG.Tracker:Refresh()
    assert(frozenMoves == 0, "a protected line is not moved during combat")
    assert(not frozenLine._shown, "nor shown in combat")
    InCombatLockdown = function() return false end
    FG.Tracker:Refresh()
    assert(frozenMoves > 0 and frozenLine._shown, "placed and shown again after the fight: " .. frozenMoves)
    frozenLine.IsProtected = nil
    frozenLine.ClearAllPoints = realClear
end

-- The minimal guide: its strip, the next steps under it and the compass over it move the strip.
Press("mode")
local strip = FG.Mini:Frame()
local stripMoves = watchMoves(strip)
local drop = named("PathwrightMiniNext")
local dropRow = childOf(drop, function(f) return rawget(f, "dot") ~= nil end)
assert(dropRow, "the next steps under the strip pass drags on")
FG.Guide:State().miniPoint = nil
drag(dropRow)
assert(stripMoves.moves == 1, "dragging the next steps moves the strip")
assert(FG.Guide:State().miniPoint and FG.Guide:State().miniPoint[4] == 120, "the strip's place saved")
pointed = nil
strip.OnMouseUp(strip, "LeftButton")
assert(pointed == nil, "dropping the strip does not point at its step")
dragNow = dragNow + 1
strip.OnMouseUp(strip, "LeftButton")
assert(pointed ~= nil and pointed == strip.index, "a click on the strip still points at its step")
local compass = named("PathwrightCompass")
local compassMoves = watchMoves(compass)
drag(compass)
assert(stripMoves.moves == 2 and compassMoves.moves == 0, "the compass over the strip moves the strip")
Press("mode")
drag(compass)
assert(compassMoves.moves == 1, "on its own, the compass moves itself")
local compassPoint = FG.Guide:Layout().compassPoint
assert(compassPoint and compassPoint[4] == 120, "the compass's place saved")
FG.Guide:Layout().compassPoint, FG.Guide:State().miniPoint = nil, nil
FG.Guide.PointToStep = realPointToStep
GetTime = realDragTime
print("drag anywhere ok")

-- The compass: its ends dragged change its width (its middle stays), Ctrl + wheel its own size,
-- kept for the character; a hint on the bar says how; "Compass back to the top" puts it
-- back; "Lock the windows" locks the windows.
do
    local state = FG.Guide:Layout()
    compass.GetEffectiveScale = function() return 1 end
    compass.GetCenter = function() return 500, 700 end
    compass.SetWidth = function(self, w) self.width = w end
    compass.ClearAllPoints = function(self) self.points = {} end
    compass.SetPoint = function(self, ...) table.insert(self.points, { ... }) end
    compass.GetPoint = function(self) return unpack(self.points[1]) end
    compass.SetScale = function(self, s) self.scale = s end
    local cursor = 100
    local realCursor = GetCursorPosition
    GetCursorPosition = function() return cursor, 0 end
    local left, right = compass.grips[1], compass.grips[2]
    local function widen(grip, dx)
        cursor = 100
        grip.OnMouseDown(grip, "LeftButton")
        cursor = 100 + dx
        if rawget(grip, "OnUpdate") then grip.OnUpdate(grip, 0.03) end
        grip.OnMouseUp(grip, "LeftButton")
    end
    widen(right, 50)
    assert(compass.width == 520 and state.compassWidth == 520, "the right end dragged out: wider on both sides")
    local p = state.compassPoint
    assert(p and p[1] == "CENTER" and p[4] == 500 and p[5] == 700, "its middle stays where it was")
    widen(left, 30)
    assert(state.compassWidth == 460, "the left end dragged in: narrower")
    widen(left, 10000)
    assert(state.compassWidth == 240 and compass.width == 240, "not narrower than its least width")
    FG:Set("lockFrames", true)
    widen(right, 50)
    assert(compass.width == 240, "locked: its ends do not move")
    FG:Set("lockFrames", nil)
    assert(rawget(right, "OnUpdate") == nil, "no sizing left running")

    -- Ctrl + wheel over it: its own size, not the other windows'.
    local windows = FG:Get("scale")
    IsControlKeyDown = function() return false end
    compass.OnMouseWheel(compass, 1)
    assert(state.compassScale == nil, "the wheel alone is the camera's")
    IsControlKeyDown = function() return true end
    compass.OnMouseWheel(compass, 1)
    compass.OnMouseWheel(compass, 1)
    assert(state.compassScale == 1.1 and FG:Get("scale") == windows, "Ctrl + wheel: the compass alone grows")
    assert(math.abs(compass.scale - windows * 1.1) < 1e-9, "its size on top of the windows' size")
    IsControlKeyDown = function() return false end

    -- The hint on the bar.
    local lines = {}
    GameTooltip.AddLine = function(_, text) table.insert(lines, text) end
    local function hint()
        lines = {}
        compass.OnEnter(compass)
        return table.concat(lines, "\n")
    end
    assert(
        hint():find("Glisser : la déplacer", 1, true) and hint():find("Ctrl + molette", 1, true),
        "the hint says how"
    )
    Press("lock")
    assert(FG:Get("lockFrames") == true and PathwrightDB.settings.lockFrames == true, "lock button: kept")
    assert(
        hint():find("Verrouillée", 1, true) and not hint():find("Glisser : la déplacer", 1, true),
        "locked: the hint says so"
    )
    local moves = compassMoves.moves
    drag(compass)
    assert(compassMoves.moves == moves, "locked: it does not move")
    Press("lock")
    assert(FG:Get("lockFrames") == false, "lock button again: unlocked")
    FG:Save("lockFrames", nil)
    GameTooltip.AddLine = nil

    -- Back at the top, at its first size.
    Press("compassReset")
    assert(state.compassPoint == nil and state.compassWidth == nil and state.compassScale == nil, "reset: forgotten")
    assert(compass.width == 420 and math.abs(compass.scale - windows) < 1e-9, "reset: its first width and size")
    p = compass.points[1]
    assert(p and p[1] == "TOP" and p[5] == -14, "reset: at the top of the screen")

    -- Each mode keeps its own: widened in the full guide, the compass over the strip is not.
    widen(right, 50)
    assert(compass.width == 520, "full guide: widened")
    Press("mode")
    assert(compass.width == 420 and FG.Guide:Layout().compassWidth == nil, "minimal guide: its own width")
    widen(right, -50)
    assert(compass.width == 320 and FG.Guide:Layout().compassWidth == 320, "minimal guide: narrowed")
    Press("mode")
    assert(compass.width == 520 and state.compassWidth == 520, "full guide: its width back")
    Press("compassReset")
    GetCursorPosition = realCursor
end
print("compass layout ok")

-- Places kept for both modes by older versions: the compass's with the full guide, the others with
-- the mode shown.
do
    local guide = FG.Guide:State()
    local saved = guide.layout
    guide.layout = nil
    guide.trackerPoint = { "TOPLEFT", "UIParent", "TOPLEFT", 10, -10 }
    guide.compassWidth, guide.compassPoint = 300, { "TOP", "UIParent", "TOP", 0, -30 }
    FG:Save("guideMode", "minimal")
    local minimal = FG.Guide:Layout()
    assert(minimal.trackerPoint[4] == 10 and minimal.compassWidth == 300, "old places: the mode shown")
    assert(guide.layout.full.compassPoint[5] == -30, "old compass place: the full guide's")
    assert(guide.trackerPoint == nil and guide.compassWidth == nil and guide.compassPoint == nil, "moved once")
    FG:Save("guideMode", nil)
    assert(FG.Guide:Layout().trackerPoint == nil, "the full guide's panel at its first place")
    guide.layout = saved
end
print("layout per mode ok")

-- "Hide the addon's windows" (`/pw`) hides every window and mark of the addon at once (one parent
-- frame), for the session; clicked again it brings them back as they were. Progress and settings
-- are kept.
FG.Routes["visibility-test"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 1,
    toLevel = 60,
    time = 1,
    steps = {
        { k = "accept", t = "Accept Logged", q = 7101, lvl = 1, m = 1426, x = 45, y = 50 },
        { k = "grind", t = "Grind", lvl = 60, m = 1426, x = 46, y = 51 },
    },
}
useRoute("visibility-test")
local root = FG.UIRoot
local stepBeforeHide = char.guide.step
local originalSetShown = root.SetShown
local visibilityWrites = 0
root.SetShown = function(self, shown)
    assert(not InCombatLockdown(), "the addon's parent frame changed during combat")
    visibilityWrites = visibilityWrites + 1
    originalSetShown(self, shown)
end
local oldItemInfo, oldQuestIndex = GetQuestLogSpecialItemInfo, GetQuestLogIndexByID
GetQuestLogIndexByID = function() return 1 end
GetQuestLogSpecialItemInfo = function() return "item:123", 123 end
FG.Toolstrip:SetSteps({ { q = 7101 } })
GetQuestLogSpecialItemInfo, GetQuestLogIndexByID = oldItemInfo, oldQuestIndex
-- The quest's own item where the game names none: the one the quest hands out (QuestItems.lua),
-- when it is carried and can be used. On a client without GetQuestLogIndexByID too.
do
    local realIndex, realFind, realItems = GetQuestLogIndexByID, C_QuestLog.GetLogIndexForQuestID, FG.QuestItems
    local realCount, realInfo, realSpell = FG.ItemCount, FG.ItemInfo, GetItemSpell
    GetQuestLogIndexByID = nil
    C_QuestLog.GetLogIndexForQuestID = function(q) return (q == 1534 or q == 1535) and 4 or nil end
    FG.QuestItems = { [1534] = 7767, [1535] = 7768, [1536] = 7769 }
    local carried = { [7767] = 1, [7768] = 1, [7769] = 1 }
    FG.ItemCount = function(id) return carried[id] or 0 end
    FG.ItemInfo = function(id) return "Item " .. tostring(id), nil, nil, nil, nil, nil, nil, nil, nil, 134 end
    GetItemSpell = function(id) return id == 7767 and "Fill Waterskin" or nil end
    local actions = FG.Toolstrip.Actions({ { k = "objective", q = 1534, ic = "use" } })
    assert(actions[1] and actions[1].kind == "item" and actions[1].link == "item:7767", "the quest's item to use")
    assert(actions[1].name == "Item 7767" and actions[1].texture == 134, "its name and icon")
    assert(#FG.Toolstrip.Actions({ { q = 1535 } }) == 0, "an item that cannot be used is not offered")
    assert(#FG.Toolstrip.Actions({ { q = 1536 } }) == 0, "nor the item of a quest not in the log")
    carried[7767] = 0
    assert(#FG.Toolstrip.Actions({ { q = 1534 } }) == 0, "nor one not carried")
    -- Ukor's Lost Pack is started by an item Ukorsbane drops: the accept step offers his target button.
    do
        local def
        local register = FG.Builtin.Register
        FG.Builtin.Register = function(d) def = d end
        assert(loadfile("addon/Pathwright_Guide/Builtin/OrcTrollStarter113.lua"))()
        FG.Builtin.Register = register
        local found
        for _, step in ipairs(def.steps) do
            if step.k == "accept" and step.q == 96876 then found = step end
        end
        assert(found, "the Ukor's Lost Pack accept step")
        local kill
        for _, a in ipairs(FG.Toolstrip.Actions({ found })) do
            if a.kind == "kill" then kill = a end
        end
        assert(kill and kill.name == "Ukorsbane", "a target button for Ukorsbane on the accept step")
    end
    -- An item a step names (ui) is offered when carried, whatever the quest hands out.
    carried[7767] = 1
    GetItemSpell = function() return "Break" end
    local named = FG.Toolstrip.Actions({ { k = "objective", ui = 7767, mobs = { "Bael'dun Digger" } } })
    assert(named[1] and named[1].kind == "item" and named[1].link == "item:7767", "the step's item to use")
    assert(named[2] and named[2].kind == "kill" and named[2].name == "Bael'dun Digger", "then its mob")
    local realButton = FG:Get("questItemButton")
    FG:Set("questItemButton", false)
    local off = FG.Toolstrip.Actions({ { k = "objective", ui = 7767, mobs = { "Bael'dun Digger" } } })
    assert(#off == 1 and off[1].kind == "kill", "setting off: no item button for the step's item, its mob stays")
    FG:Set("questItemButton", realButton)
    carried[7767] = 0
    assert(#FG.Toolstrip.Actions({ { ui = 7767 } }) == 0, "not carried: not offered")
    -- Winna's Kitten Carrier: the note step names it, so it is offered with no quest in the log.
    carried[12565] = 1
    local kitten = FG.Toolstrip.Actions({ { k = "note", ui = 12565 } })
    assert(kitten[1] and kitten[1].link == "item:12565", "Winna's Kitten Carrier on its note step")
    FG:Set("questItemButton", false)
    assert(#FG.Toolstrip.Actions({ { k = "note", ui = 12565 } }) == 0, "setting off: carrier not offered")
    FG:Set("questItemButton", realButton)
    carried[12565] = 0
    -- Bag of Enchanted Seeds: the planting step names it, so it is offered with no quest in the log.
    carried[269944] = 1
    local seeds = FG.Toolstrip.Actions({ { k = "note", ui = 269944 } })
    assert(seeds[1] and seeds[1].link == "item:269944", "Bag of Enchanted Seeds on its note step")
    FG:Set("questItemButton", false)
    assert(#FG.Toolstrip.Actions({ { k = "note", ui = 269944 } }) == 0, "setting off: seeds not offered")
    FG:Set("questItemButton", realButton)
    carried[269944] = 0
    assert(#FG.Toolstrip.Actions({ { k = "note", ui = 269944 } }) == 0, "not carried: seeds not offered")
    GetQuestLogIndexByID, C_QuestLog.GetLogIndexForQuestID, FG.QuestItems = realIndex, realFind, realItems
    FG.ItemCount, FG.ItemInfo, GetItemSpell = realCount, realInfo, realSpell
    print("toolstrip quest item ok")
end
local owned = {}
for _, f in ipairs(frames) do
    if f:GetParent() == root and f:GetName() then owned[f:GetName()] = f end
end
for _, name in ipairs({
    "PathwrightTodo",
    "PathwrightMini",
    "PathwrightButtons",
    "PathwrightCompass",
    "PathwrightTracker",
    "PathwrightToolstrip",
}) do
    assert(owned[name], name .. " hangs on the addon's parent frame")
end
assert(FG.Card:Frame():IsVisible(), "the guide visible before hiding")
local popupHidden
StaticPopup_Hide = function(which) popupHidden = which end
Press("hide")
assert(not root:IsShown() and not FG:Get("uiShown"), "hidden")
assert(popupHidden == "PATHWRIGHT_RESET", "the guide's reset dialog closed")
FG.Guide:Refresh()
FG.Tracker:Refresh()
FG.Talents:Refresh()
for _, f in pairs(owned) do
    assert(not f:IsVisible(), "a refresh does not bring back " .. f:GetName())
end
assert(FG:Get("guideShown") and FG:Get("questPanel") and FG:Get("guideMode") == "full", "settings kept")
assert(char.guide.step == stepBeforeHide, "progress kept")
assert(PathwrightDB.settings.uiShown == nil, "hidden for the session only")
Press("hide")
assert(root:IsShown() and FG:Get("uiShown"), "shown again")
assert(FG.Card:Frame():IsVisible(), "the guide back")
-- "Hide the guide" stays the guide's own switch: shown again with the rest, it stays hidden.
Press("guide")
Press("hide")
Press("hide")
assert(not FG:Get("guideShown") and root:IsShown(), "the guide alone still hidden")
assert(not FG.Card:Frame():IsShown(), "the guide's card stays hidden")
Press("guide")
assert(FG.Card:Frame():IsVisible(), "the guide back")

-- In combat (the quest item buttons are secure), the change waits for the end of the fight; the
-- button says what comes, the last click wins.
InCombatLockdown = function() return true end
local writesBeforeCombat = visibilityWrites
Press("hide")
assert(root:IsShown() and FG:Get("uiShown"), "hide waits during combat")
assert(visibilityWrites == writesBeforeCombat, "nothing changed during combat")
assert(not FG:UIWanted(), "hidden after the fight")
InCombatLockdown = function() return false end
fire("PLAYER_REGEN_ENABLED")
assert(not root:IsShown(), "hidden after the fight")
InCombatLockdown = function() return true end
Press("hide")
Press("hide")
InCombatLockdown = function() return false end
fire("PLAYER_REGEN_ENABLED")
assert(not root:IsShown(), "the last click wins")
InCombatLockdown = function() return true end
Press("hide")
assert(not root:IsShown(), "show waits during combat")
InCombatLockdown = function() return false end
fire("PLAYER_REGEN_ENABLED")
assert(root:IsShown(), "shown after the fight")
fire("PLAYER_REGEN_ENABLED")
assert(root:IsShown(), "nothing pending any more")
root.SetShown = originalSetShown

-- The world map's pins and the game's waypoint go at once and stay away on later refreshes.
-- `pins`: the steps' pins (the walk's dots have their own template).
local provider, pins = nil, 0
WorldMapFrame = {
    AddDataProvider = function(self, p)
        provider = provider or p
        p.GetMap = function() return self end
    end,
    IsShown = function() return true end,
    RemoveAllPinsByTemplate = function(_, template)
        if template == "PWStepPinTemplate" then pins = 0 end
    end,
    GetMapID = function() return 1426 end,
    AcquirePin = function(_, template)
        if template == "PWStepPinTemplate" then pins = pins + 1 end
    end,
}
FG.MapPins:Refresh()
assert(pins > 0 and waypoint, "map pins and waypoint shown")
Press("hide")
assert(not waypoint, "the waypoint cleared on hide")
FG.Guide:Refresh()
assert(not waypoint, "a refresh does not set the waypoint again while hidden")
assert(pins == 0, "map pins removed on hide")
provider:RefreshAllData()
assert(pins == 0, "a map refresh adds no pin while hidden")

-- An NPC's walking path (`path`) is placed on the step's own map; none without it.
do
    local pts = FG.MapPins.PathOn({ m = 1412, path = { 50, 60, 55, 64 } }, 1412)
    assert(pts and #pts == 4 and pts[1] == 0.5 and pts[4] == 0.64, "the path on its map")
    assert(FG.MapPins.PathOn({ m = 1412, x = 1, y = 1 }, 1412) == nil, "no path, no line")
    assert(FG.MapPins.PathOn({ m = 1412, path = { 50, 60 } }, 1412) == nil, "one point is no line")
    local found, register = nil, FG.Builtin.Register
    FG.Builtin.Register = function(def)
        for _, s in ipairs(def.steps) do
            if not found and s.id == 2988 and s.k == "accept" then found = s end
        end
    end
    assert(loadfile("addon/Pathwright_Guide/Builtin/TaurenStarter113.lua"))()
    FG.Builtin.Register = register
    assert(found and found.path and #found.path >= 4 and #found.path % 2 == 0, "Morin's path in the guide data")
end

-- The path's lines are drawn on the map canvas, reused, and hidden again; the game calls
-- `RefreshAllData` itself, outside `FG:Try`, so the drawing code must run here from start to finish.
do
    local lines, created = {}, 0
    local function LineStub()
        local l = { shown = false }
        function l:SetThickness() end
        function l:SetColorTexture() end
        function l:SetStartPoint() end
        function l:SetEndPoint() end
        function l:Show() self.shown = true end
        function l:Hide() self.shown = false end
        return l
    end
    local function FrameStub()
        local f = {}
        function f:GetWidth() return 1000 end
        function f:GetHeight() return 500 end
        function f:GetFrameLevel() return 3 end
        function f:SetFrameLevel() end
        function f:SetAllPoints() end
        function f:SetParent() end
        function f:CreateLine()
            created = created + 1
            local l = LineStub()
            lines[#lines + 1] = l
            return l
        end
        return f
    end
    local canvas = FrameStub()
    -- `DrawPath` makes its own child frame of the canvas with the global `CreateFrame`: that one
    -- must be the recording stub, the others stay as they were.
    local createFrame = CreateFrame
    CreateFrame = function(kind, name, parent, ...)
        if parent == canvas then return FrameStub() end
        return createFrame(kind, name, parent, ...)
    end
    local map = WorldMapFrame
    local getCanvas, getMapID = map.GetCanvas, map.GetMapID
    map.GetCanvas = function() return canvas end
    map.GetMapID = function() return 1412 end
    local function Visible()
        local n = 0
        for _, l in ipairs(lines) do
            if l.shown then n = n + 1 end
        end
        return n
    end
    local get, route, current = FG.Get, FG.Guide.Route, FG.Guide.CurrentStep
    local steps = {
        { k = "accept", m = 1412, x = 10, y = 10, t = "a", path = { 50, 60, 55, 64, 60, 66, 62, 70 } },
        { k = "accept", m = 1412, x = 10, y = 10, t = "b" },
    }
    local at = 1
    FG.Get = function(self, key)
        if key == "uiShown" or key == "mapPins" then return true end
        return get(self, key)
    end
    FG.Guide.Route = function() return { steps = steps } end
    FG.Guide.CurrentStep = function() return at end
    local ok, err = pcall(function()
        provider:RefreshAllData()
        assert(Visible() == 3 and created == 3, "a path of 4 points draws 3 lines, got " .. Visible())
        provider:RefreshAllData()
        assert(Visible() == 3 and created == 3, "the lines are reused")
        at = 2
        provider:RefreshAllData()
        assert(Visible() == 0, "no line on a step without a path")
        at = 1
        provider:RefreshAllData()
        assert(Visible() == 3, "the path back")
        provider:RemoveAllData()
        assert(Visible() == 0, "RemoveAllData hides the lines")
    end)
    FG.Get, FG.Guide.Route, FG.Guide.CurrentStep = get, route, current
    map.GetCanvas, map.GetMapID = getCanvas, getMapID
    CreateFrame = createFrame
    assert(ok, err)
end

-- No safety alert while hidden.
local alerts = 0
UIErrorsFrame = { AddMessage = function() alerts = alerts + 1 end }
local health = 10
UnitHealth = function() return health end
UnitHealthMax = function() return 100 end
UnitIsDeadOrGhost = function() return false end
fire("UNIT_HEALTH", "player")
assert(alerts == 0, "no low health alert while hidden")
Press("hide")
assert(pins > 0 and waypoint, "map pins and waypoint back on show")
health = 100
fire("UNIT_HEALTH", "player")
health = 10
fire("UNIT_HEALTH", "player")
assert(alerts == 1, "the low health alert back on show")
WorldMapFrame.IsShown = function() return false end
UIErrorsFrame, UnitHealth, UnitHealthMax, UnitIsDeadOrGhost = nil, nil, nil, nil
StaticPopup_Hide = nil
print("whole addon hide and show ok")

-- WoW Forever's map sets each pin it acquires to let right clicks through, with a function the
-- game blocks from our code in combat: not done then, on the steps' pins and the walk's dots.
do
    local passthrough = 0
    MapCanvasPinMixin = { CheckMouseButtonPassthrough = function() passthrough = passthrough + 1 end }
    InCombatLockdown = function() return true end
    PWStepPinMixin.CheckMouseButtonPassthrough({}, "RightButton")
    PWWalkDotMixin.CheckMouseButtonPassthrough({}, "RightButton")
    assert(passthrough == 0, "not in combat")
    InCombatLockdown = function() return false end
    PWStepPinMixin.CheckMouseButtonPassthrough({}, "RightButton")
    PWWalkDotMixin.CheckMouseButtonPassthrough({}, "RightButton")
    assert(passthrough == 2, "done out of combat")
    MapCanvasPinMixin = nil
    PWStepPinMixin.CheckMouseButtonPassthrough({}, "RightButton")
    assert(passthrough == 2, "Classic Era and TBC: nothing to do")
end

-- The rested reminder on Forever uses the player's XP pool and Boosted Rested together.
do
    local savedXP, savedAuras, savedSecret = GetXPExhaustion, C_UnitAuras, issecretvalue
    local savedMax = UnitXPMax
    local xp, levelXP, debuff = 2540, 80800, nil
    GetXPExhaustion = function() return xp end
    UnitXPMax = function() return levelXP end
    C_UnitAuras = {
        GetPlayerAuraBySpellID = function(id)
            if id == 1229451 then return debuff end
        end,
    }
    local icon = named("PathwrightRestedXP")
    local bar = named("PathwrightToolstrip")
    local setWidth, width = bar.SetWidth, nil
    bar.SetWidth = function(self, w)
        width = w
        setWidth(self, w)
    end
    FG.Toolstrip:Refresh()
    local compactWidth = assert(width)
    local function check(event, lit, unit)
        fire(event, unit)
        assert(icon:IsShown() == lit, "rested XP visibility on " .. event)
    end
    check("PLAYER_ENTERING_WORLD", false)
    xp = 404
    check("UPDATE_EXHAUSTION", false)
    xp = 403
    check("UPDATE_EXHAUSTION", true)
    xp = nil
    check("UPDATE_EXHAUSTION", true)
    assert(width == compactWidth + 20, "a 16px reminder and one gap")
    debuff = { spellId = 1229451 }
    check("UNIT_AURA", true, "party1")
    local combat = InCombatLockdown
    InCombatLockdown = function() return true end
    check("UNIT_AURA", false, "player")
    assert(width > compactWidth and FG.Toolstrip.pending, "hide immediately and defer secure layout")
    InCombatLockdown = combat
    check("PLAYER_REGEN_ENABLED", false)
    assert(width == compactWidth, "the inactive reminder leaves no gap")
    xp = 405
    check("PLAYER_XP_UPDATE", false, "player")
    debuff = nil
    check("UNIT_AURA", false, "player")
    xp = 0
    check("PLAYER_XP_UPDATE", true, "player")
    local secret = {}
    issecretvalue = function(v) return v == secret end
    debuff = secret
    check("UNIT_AURA", false, "player")
    debuff, xp = nil, secret
    check("UPDATE_EXHAUSTION", false)
    xp, levelXP = 1, 0
    check("UPDATE_EXHAUSTION", false)
    -- Invalid inputs must hide a visible reminder without throwing.
    local function relight()
        xp, levelXP = 0, 80800
        check("UPDATE_EXHAUSTION", true)
    end
    for _, bad in ipairs({ false, "403", { 403 }, -1, math.huge, 0 / 0 }) do
        relight()
        xp = bad
        check("UPDATE_EXHAUSTION", false)
    end
    for _, bad in ipairs({ math.huge, -80800, "80800", { 80800 }, 0 / 0 }) do
        relight()
        levelXP = bad
        check("UPDATE_EXHAUSTION", false)
    end
    relight()
    levelXP = nil
    check("UPDATE_EXHAUSTION", false)
    UnitXPMax = savedMax
    GetXPExhaustion, C_UnitAuras, issecretvalue = savedXP, savedAuras, savedSecret
    bar.SetWidth = setWidth
    print("rested XP indicator ok")
end

-- XP buffs the guide counts on (WoW Forever): a warning when one is missing, not in combat, not
-- twice within ten minutes, nothing when the game hides the aura.
do
    local told, auras, fighting, hidden = {}, {}, false, {}
    UIErrorsFrame = { AddMessage = function(_, text) table.insert(told, text) end }
    UnitIsDeadOrGhost = function() return false end
    InCombatLockdown = function() return fighting end
    C_UnitAuras = {
        GetPlayerAuraBySpellID = function(id) return hidden[id] or (auras[id] and { spellId = id }) or nil end,
    }
    local route = FG.Guide:Route()
    route.buffs = { "food", "bag" }
    local savedSecret = issecretvalue
    local savedTime = GetTime
    local clock = 5000
    GetTime = function() return clock end
    local savedBagQuest = completed[79976]
    completed[79976] = nil
    fire("PLAYER_REGEN_ENABLED")
    assert(#told == 1 and told[1]:find("food XP"), "only food warns before the bag is earned")
    fire("UNIT_AURA", "player")
    assert(#told == 1, "an unearned bag never warns")
    completed[79976] = true
    fire("PLAYER_REGEN_ENABLED")
    assert(#told == 2 and told[2]:find("Sleeping Bag"), "the earned bag warns immediately")
    fire("UNIT_AURA", "player")
    assert(#told == 2, "not told twice in a row")
    clock = clock + 601
    auras[1243969] = true
    fire("UNIT_AURA", "player")
    assert(#told == 3 and told[3]:find("Sleeping Bag"), "only the bag is missing, told again later")
    clock = clock + 601
    auras[429959] = true
    fire("UNIT_AURA", "player")
    assert(#told == 3, "both active: no warning")
    clock = clock + 601
    auras[429959] = nil
    fighting = true
    fire("UNIT_AURA", "player")
    assert(#told == 3, "no warning in combat")
    fighting = false
    hidden[429959] = { secret = true }
    issecretvalue = function(v) return type(v) == "table" and v.secret == true end
    fire("UNIT_AURA", "player")
    assert(#told == 3, "an aura the game hides is not reported missing")
    issecretvalue, hidden[429959] = savedSecret, nil
    route.buffs = nil
    fire("UNIT_AURA", "player")
    assert(#told == 3, "a guide without buffs never warns")
    completed[79976] = savedBagQuest
    GetTime, C_UnitAuras, UIErrorsFrame, UnitIsDeadOrGhost = savedTime, nil, nil, nil
    InCombatLockdown = function() return false end
    print("buff warnings ok")
end

-- Classic Era (1.15) has no C_QuestLog log functions: the quest log is read through the older
-- globals, and the guide still draws.
local modern = {}
for _, name in ipairs({
    "GetNumQuestLogEntries",
    "GetInfo",
    "GetLogIndexForQuestID",
    "GetTitleForQuestID",
    "IsComplete",
}) do
    modern[name] = C_QuestLog[name]
    C_QuestLog[name] = nil
end
local classicLog = {
    { "Northshire", nil, nil, true, false, nil, nil, 0 },
    { "A Threat Within", 1, nil, false, false, 1, nil, 783 },
    { "Wolves Across the Border", 2, nil, false, false, nil, nil, 33 },
    { "Lost Necklace", 3, nil, false, false, -1, nil, 85 },
}
GetNumQuestLogEntries = function() return #classicLog, 3 end
GetQuestLogTitle = function(i) return unpack(classicLog[i] or {}) end
GetQuestLogIndexByID = function(q)
    for i, e in ipairs(classicLog) do
        if e[8] == q then return i end
    end
    return 0
end
local log = FG.QuestLog
assert(log.GetNumQuestLogEntries() == 4, "entries")
assert(log.GetInfo(1).isHeader and log.GetInfo(2).questID == 783, "headers and quests")
assert(log.GetLogIndexForQuestID(33) == 3 and log.GetLogIndexForQuestID(99) == nil, "log index")
assert(log.GetTitleForQuestID(33) == "Wolves Across the Border", "title")
assert(log.IsComplete(783) and not log.IsComplete(33) and log.IsFailed(85), "complete and failed")
FG.Guide:Refresh()
FG.Tracker:Refresh()
for name, fn in pairs(modern) do
    C_QuestLog[name] = fn
end
print("classic era quest log ok")

-- Collector: rows as the contribution format expects them, on Forever and Classic payloads.
-- Rows are strings (seq|time|event|quest|entityType|entityID|map|x|y|level|data): decoded here
-- into the tables they replace, as the app reads them (keys typed as in its schemas).
local BOOL_KEYS = { complete = true, trivial = true, repeatable = true, elite = true, pet = true, died = true }
local PAIR_KEYS = { items = true, nodes = true }
local TEXT_KEYS = { title = true, name = true, mode = true }
local function decodeRow(row)
    if type(row) ~= "string" then return row end
    local f = {}
    for field in (row .. "|"):gmatch("([^|]*)|") do
        f[#f + 1] = field
    end
    assert(#f == 11, "11 fields: " .. row)
    local function num(v) return v ~= "" and assert(tonumber(v), row) or false end
    local data = false
    if f[11] ~= "" then
        data = {}
        for pair in f[11]:gmatch("[^;]+") do
            local k, v = pair:match("^([^=]+)=(.*)$")
            assert(k and data[k] == nil, "data pair: " .. pair)
            if BOOL_KEYS[k] then
                assert(v == "1", "booleans written as 1: " .. pair)
                data[k] = true
            elseif PAIR_KEYS[k] then
                data[k] = {}
                for a, b in v:gmatch("(%d+):(%d+)") do
                    table.insert(data[k], { tonumber(a), tonumber(b) })
                end
            elseif TEXT_KEYS[k] then
                data[k] = v:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)
            else
                data[k] = assert(tonumber(v), "number: " .. pair)
            end
        end
    end
    local entityType = f[5] ~= "" and f[5] or false
    return {
        num(f[1]),
        num(f[2]),
        f[3],
        num(f[4]),
        entityType,
        num(f[6]),
        num(f[7]),
        num(f[8]),
        num(f[9]),
        num(f[10]),
        data,
    }
end
local function lastRow(event)
    for i = #char.events, 1, -1 do
        local row = decodeRow(char.events[i])
        if row[3] == event then return row, i end
    end
end
local function rowsSince(event, from)
    local out = {}
    for i = from + 1, #char.events do
        local row = decodeRow(char.events[i])
        if row[3] == event then table.insert(out, row) end
    end
    return out
end
local accepted = lastRow("accept")
assert(accepted and accepted[4] == 179, "Forever accept: (questID)")

-- Classic Era and TBC: QUEST_ACCEPTED gives (questLogIndex, questID), the log has no C_QuestLog.
for name in pairs(modern) do
    C_QuestLog[name] = nil
end
fire("QUEST_ACCEPTED", 3, 33)
accepted = lastRow("accept")
assert(accepted[4] == 33, "Classic accept: quest ID, not the log index: " .. tostring(accepted[4]))
assert(accepted[11].title == "Wolves Across the Border" and accepted[11].level == 2, "Classic accept title")

-- Quest greeting: Classic Era and TBC have no GetActiveQuestID, the title is found in the log.
local greetingActive = { "Wolves Across the Border", "Not In The Log" }
GetNumActiveQuests = function() return #greetingActive end
GetActiveTitle = function(i) return greetingActive[i], false end
GetActiveQuestID = nil
greeting = {}
fire("QUEST_GREETING")
local active = lastRow("active")
assert(active and active[4] == 33 and active[5] == "npc" and active[6] == 658, "Classic greeting active quest")
GetActiveQuestID = function(i) return i == 1 and 783 or 0 end
fire("QUEST_GREETING")
assert(lastRow("active")[4] == 783, "Forever greeting active quest")
GetNumActiveQuests = function() return 0 end

-- Classic Era: the completed quests come from GetQuestsCompleted.
local allCompleted = C_QuestLog.GetAllCompletedQuestIDs
C_QuestLog.GetAllCompletedQuestIDs = nil
GetQuestsCompleted = function() return { [33] = true, [12] = true } end
fire("PLAYER_LOGOUT")
do
    local done = PathwrightDB.profiles["Brouz-Realm"].completed
    assert(done[1] == 12 and done[2] == 33 and #done == 2, "Classic completed quests")
end
assert(char.completed == nil and char.questLog == nil, "not copied into the collector's table")
C_QuestLog.GetAllCompletedQuestIDs = allCompleted
for name, fn in pairs(modern) do
    C_QuestLog[name] = fn
end
print("collector quests ok")

-- Turn-ins are not recorded as removed, in either order; an abandon is.
runTimers() -- those queued so far (tracker, party, talents...)
local mark = #char.events
fire("QUEST_TURNED_IN", 4001, 100, 0)
fire("QUEST_REMOVED", 4001)
fire("QUEST_REMOVED", 4002) -- Classic: removed before turned in
fire("QUEST_TURNED_IN", 4002, 100, 0)
fire("QUEST_REMOVED", 4003)
runTimers()
local removed = rowsSince("removed", mark)
assert(#removed == 1 and removed[1][4] == 4003 and removed[1][11] == false, "only the abandon is removed")
print("collector removed ok")

-- Loot: read before fast loot takes the slots, one row per corpse with item quantities (AoE
-- loot), money skipped, a window read once.
local slots = {
    { link = nil, sources = { "Creature-0-1-2-3-299-00A", 1 } }, -- money
    { link = "|Hitem:750::|h", sources = { "Creature-0-1-2-3-299-00A", 1, "Creature-0-1-2-3-300-00B", 2 } },
    { link = "|Hitem:2589::|h", sources = { "Creature-0-1-2-3-299-00A", 3 } },
}
GetNumLootItems = function() return #slots end
GetLootSlotLink = function(i) return slots[i] and slots[i].link end
GetLootSourceInfo = function(i) return unpack(slots[i] and slots[i].sources or {}) end
LootSlot = function(i) slots[i] = nil end
local clock = GetTime
GetTime = function() return clock() + 5000 end
mark = #char.events
fire("LOOT_READY", false)
assert(not slots[1] and not slots[2] and not slots[3], "fast loot took the slots")
local loot = rowsSince("loot", mark)
assert(#loot == 2, "one loot row per corpse, got " .. #loot)
local a, b = loot[1][11].items, loot[2][11].items
assert(
    loot[1][6] == 299 and #a == 2 and a[1][1] == 750 and a[1][2] == 1 and a[2][1] == 2589 and a[2][2] == 3,
    "corpse A"
)
assert(loot[2][6] == 300 and #b == 1 and b[1][1] == 750 and b[1][2] == 2, "corpse B: its own quantity")
fire("LOOT_READY", false)
fire("LOOT_OPENED", false)
assert(#rowsSince("loot", mark) == 2, "a loot window recorded once")
GetTime = clock
print("collector loot ok")

-- Flight master: node IDs and states only, bounded; Classic: the continent's map.
mark = #char.events
fire("TAXIMAP_OPENED")
local taxi = rowsSince("taxi", mark)[1][11]
assert(taxi.map == 1415 and taxi.nodes[1][1] == 6 and taxi.nodes[1][2] == 0 and taxi.nodes[3][2] == 2, "taxi nodes")
local manyNodes = {}
for i = 1, 200 do
    manyNodes[i] = { nodeID = i, name = "A long flight master name " .. i, slotIndex = i }
end
NumTaxiNodes = function() return #manyNodes end
C_TaxiMap.GetAllTaxiNodes = function() return manyNodes end
TaxiNodeGetType = function(slot) return slot == 1 and "CURRENT" or slot == 2 and "REACHABLE" or "DISTANT" end
GetTaxiMapID = nil
fire("TAXIMAP_OPENED")
taxi = lastRow("taxi")[11]
assert(taxi.map == 1415, "Classic: continent map " .. tostring(taxi.map))
assert(#taxi.nodes == 128 and #taxi.nodes[1] == 2, "nodes bounded, ids and states only")
assert(taxi.nodes[1][2] == 0 and taxi.nodes[2][2] == 1 and taxi.nodes[3][2] == 2, "Classic node states")
assert(profile.flights[1] and profile.flights[2] and not profile.flights[199], "only confirmed Classic discoveries")
do
    local realNodes, realType, realCount = C_TaxiMap.GetAllTaxiNodes, TaxiNodeGetType, NumTaxiNodes
    local mapRead
    C_TaxiMap.GetAllTaxiNodes = function(map)
        mapRead = map
        return {
            { nodeID = 198, slotIndex = 10, state = 1 },
            { nodeID = 199, slotIndex = 20, name = "Test Post, Test Zone" },
        }
    end
    TaxiNodeGetType = function(slot) return slot == 20 and "REACHABLE" or nil end
    fire("TAXIMAP_OPENED")
    assert(mapRead == 1415 and not profile.flights[198] and profile.flights[199], "Classic map and slot state")
    local imported = { k = "fly", e = "npc", id = 198, n = "Departure NPC", t = "Fly to Test Post" }
    assert(FG.Taxi.Known(imported) and FG.Taxi.Slot(imported) == 20, "imported destination, not departure NPC")
    assert(
        not FG.Taxi.Known({ k = "fly", e = "npc", id = 199, t = "Fly to Unknown Post" }),
        "NPC ID is not a discovery"
    )
    assert(not FG.Taxi.Known({ e = "taxi", id = 198 }), "missing state stays unknown")
    NumTaxiNodes = nil
    assert(not FG.Taxi.Slot(imported), "no Forever flight without an open slot list")
    C_TaxiMap.GetAllTaxiNodes, TaxiNodeGetType, NumTaxiNodes = realNodes, realType, realCount
end
print("collector taxi ok")

-- Transit: a boat ride is timed from the docked boat, a hearthstone is told apart.
local now, speed, here = 10000, 7, { 1437, 0.10, 0.10 }
local clockTime = time
time = function() return now end
GetUnitSpeed = function() return speed end
local continents = { [1415] = true, [1414] = true }
C_Map.GetMapInfo = function(m)
    if continents[m] then return { mapID = m, mapType = 2, parentMapID = 947 } end
    return { mapID = m, mapType = 3, parentMapID = m < 1415 and 1414 or 1415 }
end
C_Map.GetBestMapForUnit = function() return here[1] end
C_Map.GetPlayerMapPosition = function()
    return {
        GetXY = function() return here[2], here[3] end,
    }
end
local function sample(t, map, x, y, v)
    now, here, speed = t, { map, x, y }, v
    fire("ZONE_CHANGED_NEW_AREA")
end
mark = #char.events
sample(10000, 1437, 0.10, 0.10, 7) -- walking on the dock
sample(10005, 1437, 0.105, 0.10, 0) -- on the boat
sample(10010, 1437, 0.105, 0.10, 0) -- waiting on board
sample(10015, 1437, 0.12, 0.10, 0) -- the boat leaves
sample(10020, 1437, 0.14, 0.10, 0)
sample(10090, 1411, 0.50, 0.50, 0) -- landed on the other continent
local transit = rowsSince("transit", mark)
assert(#transit == 1, "one transit")
local ride = transit[1][11]
assert(ride.mode == "ride" and ride.seconds == 80 and ride.fromMap == 1437 and ride.fromX == 10.5, "boat ride")
sample(10100, 1411, 0.50, 0.50, 0)
fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 8690)
sample(10130, 1426, 0.30, 0.70, 0)
local hearth = lastRow("transit")[11]
assert(hearth.mode == "hearth" and hearth.seconds == 30 and hearth.fromMap == 1411, "hearthstone")
sample(10200, 1426, 0.30, 0.71, 7) -- walking into a portal
sample(10203, 1411, 0.40, 0.40, 0)
local portal = lastRow("transit")[11]
assert(portal.mode == nil and portal.seconds == 3 and portal.fromY == 71, "walked in: no mode")
time = clockTime
print("collector transit ok")

-- Phase 2 recordings: fights, objective progress, guide steps, flights, spawn ages; Forever
-- secret values degrade to the fallbacks without errors.
local clockNow = 50000
local realGetTime = GetTime
GetTime = function() return clockNow end
GetServerTime = function() return 1000000 end
local function spawnGUID(npc, age) return string.format("Creature-0-1-2-3-%d-%010X", npc, (1000000 - age) % 8388608) end
local guids, levels, classes, exists = {}, {}, {}, {}
local unitGUID, unitLevel = UnitGUID, UnitLevel
UnitGUID = function(u)
    if guids[u] ~= nil then return guids[u] or nil end
    return unitGUID(u)
end
UnitLevel = function(u)
    if u == "player" then return playerLevel end
    return levels[u] or 1
end
UnitExists = function(u) return exists[u] or false end
UnitClassification = function(u) return classes[u] or "normal" end
UnitIsDead = function() return false end
UnitCanAttack = function() return true end
UnitName = function(u) return u == "player" and "Brouz" or "Kobold Vermin" end
UnitReaction = function() return 2 end
local secret = {}
issecretvalue = function(v) return v ~= nil and secret[v] == true end
local xpNow, xpMax = 100, 400
UnitXP = function() return xpNow end
UnitXPMax = function() return xpMax end
COMBATLOG_XPGAIN_FIRSTPERSON = "%s dies, you gain %d experience."
COMBATLOG_XPGAIN_EXHAUSTION1 = "%s dies, you gain %d experience. (%s exp %s bonus)"
playerLevel = 5

-- Target read out of combat: a seen row with its spawn age and elite.
local koboldGUID = spawnGUID(299, 90)
guids.target, levels.target, classes.target, exists.target = koboldGUID, 5, "elite", true
here = { 1426, 0.30, 0.70 }
mark = #char.events
fire("PLAYER_TARGET_CHANGED")
local seenRow = rowsSince("seen", mark)[1]
assert(seenRow and seenRow[6] == 299 and seenRow[11].age == 90 and seenRow[11].elite == true, "seen: age and elite")
assert(seenRow[11].name == "Kobold Vermin" and seenRow[11].level == 5, "seen: name and level")
-- The same NPC close by: one row per 5% of the map; elsewhere, a row without the name again.
guids.mouseover, exists.mouseover = spawnGUID(299, 30), true
here = { 1426, 0.301, 0.701 }
fire("UPDATE_MOUSEOVER_UNIT")
fire("UPDATE_MOUSEOVER_UNIT")
here = { 1426, 0.50, 0.50 }
fire("UPDATE_MOUSEOVER_UNIT")
local seenRows = rowsSince("seen", mark)
assert(#seenRows == 2 and seenRows[2][11].name == nil and seenRows[2][11].age == 30, "seen deduped, name once")
-- A secret GUID (Forever, restricted): nothing recorded, no error.
local hiddenGUID = spawnGUID(300, 5)
secret[hiddenGUID] = true
guids.mouseover = hiddenGUID
here = { 1426, 0.70, 0.70 }
fire("UPDATE_MOUSEOVER_UNIT")
assert(#rowsSince("seen", mark) == 2, "secret GUID: no seen row")
-- A static NPC up since the realm restart: seen without its age.
guids.mouseover = spawnGUID(302, 7200)
here = { 1426, 0.90, 0.90 }
fire("UPDATE_MOUSEOVER_UNIT")
local static = rowsSince("seen", mark)[3]
assert(static and static[6] == 302 and static[11].age == nil, "no age past an hour")
-- Safety alerts on a target whose level is secret (a table here: comparing it errors, as a
-- secret does): not compared, no error (checked below).
local secretLevel = {}
secret[secretLevel] = true
guids.target, levels.target = spawnGUID(301, 5), secretLevel
fire("PLAYER_TARGET_CHANGED")
guids.target, levels.target = koboldGUID, 5
fire("PLAYER_TARGET_CHANGED")
-- Low health alert while the health is secret (WoW Forever in combat; a table here: arithmetic
-- on it errors, as on a secret): not read, no error (checked below).
do
    local secretHealth = {}
    secret[secretHealth] = true
    UnitHealth, UnitHealthMax = function() return secretHealth end, function() return 100 end
    UnitIsDeadOrGhost = function() return false end
    fire("UNIT_HEALTH", "player")
    UnitHealth, UnitHealthMax, UnitIsDeadOrGhost = nil, nil, nil
end

-- Fight 1: the target turns secret when the fight begins (the GUID read before is used), the
-- kill is told by the XP message only (secret attacker on PARTY_KILL).
guids.pet, exists.pet = "Pet-0-1-2-3-416-0000000001", true
here = { 1426, 0.40, 0.40 }
secret[koboldGUID] = true
mark = #char.events
fire("PLAYER_REGEN_DISABLED")
secret["Player-1-2"] = true
fire("PARTY_KILL", "Player-1-2", koboldGUID)
secret["Player-1-2"] = nil
fire("CHAT_MSG_COMBAT_XP_GAIN", "Kobold Vermin dies, you gain 45 experience. (45 exp Rested bonus)")
fire("CHAT_MSG_COMBAT_XP_GAIN", "You gain 120 experience.") -- not a kill
fire("PLAYER_TARGET_DIED")
xpNow, clockNow = 145, clockNow + 12
fire("PLAYER_REGEN_ENABLED")
local fight = rowsSince("combat", mark)[1]
assert(fight and fight[5] == "npc" and fight[6] == 299, "fight against the target read before")
assert(fight[7] == 1426 and fight[8] == 40 and fight[9] == 40, "where the fight began")
local f = fight[11]
assert(f.seconds == 12 and f.kills == 1 and f.xp == 45 and f.mobLevel == 5, "fight 1: " .. tostring(f.kills))
assert(f.elite == true and f.pet == true and f.died == nil, "fight 1 flags")
secret[koboldGUID] = nil

-- Fight 2: PARTY_KILL readable (player then pet), counted once each despite the XP messages;
-- XP across a level up.
local wolf1, wolf2 = spawnGUID(525, 600), spawnGUID(525, 50000) -- wolf2: up since the restart
guids.target, levels.target, classes.target = wolf1, 6, "normal"
xpNow, xpMax = 380, 400
mark = #char.events
fire("PLAYER_REGEN_DISABLED")
fire("PARTY_KILL", "Player-1-2", wolf1)
fire("CHAT_MSG_COMBAT_XP_GAIN", "Mangy Wolf dies, you gain 50 experience.")
here = { 1426, 0.42, 0.40 } -- kill rows: one per NPC and spot
fire("PARTY_KILL", "Pet-0-1-2-3-416-0000000001", wolf2)
fire("PARTY_KILL", "Player-9-9", spawnGUID(525, 800)) -- someone else's
playerLevel, xpNow, clockNow = 6, 30, clockNow + 20
fire("PLAYER_REGEN_ENABLED")
f = rowsSince("combat", mark)[1][11]
assert(f.kills == 2 and f.xp == 50 and f.mobLevel == 6 and f.elite == nil, "fight 2: kills " .. tostring(f.kills))
local kills = rowsSince("kill", mark)
assert(#kills == 2 and kills[1][11].age == 600, "kill rows with spawn age")
assert(kills[2][11] == false, "no age past an hour (it would tell the time of day)")

-- Fight 3: nothing killed, short: no row. Fight 4: target died, the player too.
exists.target, exists.pet = false, false
mark = #char.events
fire("PLAYER_REGEN_DISABLED")
clockNow = clockNow + 1
fire("PLAYER_REGEN_ENABLED")
assert(#rowsSince("combat", mark) == 0, "short fight without kill skipped")
fire("PLAYER_REGEN_DISABLED")
fire("PLAYER_TARGET_DIED")
fire("PLAYER_DEAD")
clockNow = clockNow + 8
fire("PLAYER_REGEN_ENABLED")
f = rowsSince("combat", mark)[1]
assert(f[6] == false and f[11].kills == 1 and f[11].died == true and f[11].pet == nil, "fight 4")
-- In an instance: nothing.
IsInInstance = function() return true end
mark = #char.events
fire("PLAYER_REGEN_DISABLED")
fire("PLAYER_TARGET_DIED")
clockNow = clockNow + 10
fire("PLAYER_REGEN_ENABLED")
IsInInstance = function() return false end
assert(#rowsSince("combat", mark) == 0, "no fight recorded in instances")
print("collector combat ok")

-- Objective progress: a row when a count goes up, the log read once per burst of events.
local objectives = { [179] = { { numFulfilled = 2, numRequired = 8 } } }
local questLog = { 179 }
C_QuestLog.GetNumQuestLogEntries = function() return #questLog end
C_QuestLog.GetInfo = function(i) return { questID = questLog[i], title = "Q" .. questLog[i], level = 2 } end
C_QuestLog.GetQuestObjectives = function(q) return objectives[q] end
fire("QUEST_LOG_UPDATE")
runTimers()
mark = #char.events
objectives[179][1].numFulfilled = 4
objectives[180] = { { numFulfilled = 5, numRequired = 8 } }
questLog[2] = 180 -- accepted with some done already: not progress
fire("QUEST_LOG_UPDATE")
fire("QUEST_WATCH_UPDATE")
fire("UNIT_QUEST_LOG_CHANGED", "player")
local queued = #timers
runTimers()
local progress = rowsSince("progress", mark)
assert(#progress == 1 and progress[1][4] == 179, "one progress row, got " .. #progress)
assert(progress[1][11].index == 1 and progress[1][11].value == 4, "objective 1 at 4")
objectives[180][1].numFulfilled = 6
fire("UNIT_QUEST_LOG_CHANGED", "target")
runTimers()
assert(#rowsSince("progress", mark) == 1, "another unit's quest log: not read")
fire("QUEST_LOG_UPDATE")
assert(queued > 0 and #rowsSince("progress", mark) == 1, "read a moment later")
runTimers()
assert(#rowsSince("progress", mark) == 2, "the new quest's progress")
print("collector progress ok")

-- Guide steps: done while playing recorded with their index, not those marked by hand.
FG.Routes["step-test"] = {
    race = 7,
    class = 8,
    faction = "Alliance",
    fromLevel = 1,
    toLevel = 60,
    time = 1,
    steps = {
        { k = "accept", t = "Accept One", q = 9101, lvl = 6 },
        { k = "objective", t = "Boar Meat x4", q = 9101, o = 1, n = "Boar Meat", lvl = 6, d = 240 },
        { k = "train", t = "Train", lvl = 6 },
        { k = "grind", t = "Grind", lvl = 60 },
    },
}
objectives[9101] = { { text = "Boar Meat: 2/4", numFulfilled = 2, numRequired = 4, finished = false } }
useRoute("step-test")
mark = #char.events
onQuest[9101] = true
FG.Guide:Advance()
assert(char.guide.step == 2 and #rowsSince("step", mark) == 0, "an accept has its own row")
objectives[9101][1].finished = true
FG.Guide:Advance()
local steps = rowsSince("step", mark)
assert(#steps == 1 and steps[1][4] == 9101, "step done while playing")
assert(steps[1][11].step == 2 and steps[1][11].planned == 240, "its index and planned time")
Press("skip")
FG.Guide:Advance()
assert(char.guide.step == 4 and #rowsSince("step", mark) == 1, "a step marked by hand is not recorded")
onQuest[9101] = nil
print("collector steps ok")

-- Flights: from the flight master to the landing.
local onTaxi = false
UnitOnTaxi = function() return onTaxi end
here = { 1426, 0.30, 0.70 }
mark = #char.events
fire("PLAYER_CONTROL_LOST")
onTaxi = true
runTimers()
clockNow = clockNow + 125
onTaxi = false
here = { 1453, 0.60, 0.40 }
fire("PLAYER_CONTROL_GAINED")
local flightRow = rowsSince("flight", mark)[1]
assert(flightRow and flightRow[7] == 1453 and flightRow[8] == 60, "landing position")
assert(flightRow[11].fromMap == 1426 and flightRow[11].fromX == 30 and flightRow[11].seconds == 125, "flight")
fire("PLAYER_CONTROL_LOST") -- stunned, not a flight
runTimers()
fire("PLAYER_CONTROL_GAINED")
assert(#rowsSince("flight", mark) == 1, "control lost without a flight")
print("collector flight ok")

-- Quest details carry the XP reward when the client gives it.
GetRewardXP = function() return 450 end
GetQuestID = function() return 9201 end
fire("QUEST_DETAIL", 0)
GetQuestID = questID
assert(lastRow("detail")[4] == 9201 and lastRow("detail")[11].xp == 450, "detail XP")
print("collector detail ok")

-- Rows are strings; game text is percent-encoded where it would break the format.
C_QuestLog.GetLogIndexForQuestID = function() return 1 end
C_QuestLog.GetInfo = function() return { questID = 9301, title = "A|B;C=D%E\nF", level = 7 } end
fire("QUEST_ACCEPTED", 9301)
local raw = char.events[#char.events]
assert(type(raw) == "string" and raw:find("|accept|9301|", 1, true), "a string row: " .. tostring(raw))
assert(raw:find("level=7;title=A%7CB%3BC%3DD%25E%0AF", 1, true), "text encoded: " .. raw)
assert(lastRow("accept")[11].title == "A|B;C=D%E\nF", "and read back")
print("collector rows ok")

GetTime = realGetTime
issecretvalue = function() return false end

-- Handler errors are counted in the saved variables, a few short messages.
for msg in pairs(PathwrightDB.errors or {}) do
    error("handler error: " .. msg)
end
FG:On("FG_TEST", function() error("boom") end)
fire("FG_TEST")
fire("FG_TEST")
local errorKey, errorCount = pairs(PathwrightDB.errors)(PathwrightDB.errors)
assert(errorKey:find("FG_TEST", 1, true) and errorKey:find("boom", 1, true) and errorCount == 2, "error counted")
for i = 1, 30 do
    FG:Error("test", i .. string.rep("x", 300))
end
local kept = 0
for msg in pairs(PathwrightDB.errors) do
    kept = kept + 1
    assert(#msg <= 200, "message shortened")
end
assert(kept == 20, "errors capped, got " .. kept)
print("error counter ok")

-- Rows the app has (Sent.lua) are dropped at login, the seq keeps growing; at most 20000 rows.
PathwrightSent = { ["Brouz-Realm"] = decodeRow(char.events[3])[1] }
local before = #char.events
FG.Collector:Purge()
assert(#char.events == before - 3 and decodeRow(char.events[1])[1] > PathwrightSent["Brouz-Realm"], "sent rows dropped")
local output
local realPrint = print
print = function(s) output = s end
Press("status")
print = realPrint
assert(output:find(#char.events .. " not sent yet", 1, true), "status: " .. output)
for i = 1, 20010 do
    char.events[#char.events + 1] = { char.seq + i, 0, "kill", false, "npc", 6, false, false, false, 1, false }
end
char.seq = char.seq + 20010
PathwrightSent = { ["Brouz-Realm"] = char.seq + 50 } -- saved variables older than what the app has
FG.Collector:Purge()
assert(#char.events == 0 and char.seq == PathwrightSent["Brouz-Realm"], "all sent, the seq follows")
PathwrightSent = nil
PathwrightDB.errors = nil -- full after the error counter test
for i = 1, 20010 do
    char.events[i] = { char.seq + i, 0, "kill", false, "npc", 6, false, false, false, 1, false }
end
char.seq = char.seq + 20010
FG.Collector:Purge()
assert(#char.events == 20000 and char.events[20000][1] == char.seq, "capped, the newest kept")
local capLogged = false
for msg in pairs(PathwrightDB.errors) do
    if msg:find("oldest dropped", 1, true) then capLogged = true end
end
assert(capLogged, "the cap is logged")
print("collector purge ok")

-- In a function of their own: the main chunk is out of locals.
local function ExportImport()
    -- JSON for the profile export: exact text for the usual values, numbers read back the same.
    assert(
        FG.JSON({ b = { 1, 2, 3 }, a = 1, c = {}, d = 'q"\\\n\1', e = 0.1, g = true, h = -3, i = { [2] = "x" } })
            == [[{"a":1,"b":[1,2,3],"c":[],"d":"q\"\\\u000a\u0001","e":0.1,"g":true,"h":-3,"i":{"2":"x"}}]],
        "json: "
            .. FG.JSON({ b = { 1, 2, 3 }, a = 1, c = {}, d = 'q"\\\n\1', e = 0.1, g = true, h = -3, i = { [2] = "x" } })
    )
    for _, v in ipairs({ 1 / 3, 29.93, -1e-7, 1e300, 2 ^ 53 + 2, 1712345678 }) do
        assert(tonumber(FG.JSON(v)) == v, "json number " .. FG.JSON(v))
    end
    assert(FG.JSON(1712345678) == "1712345678" and FG.JSON(0 / 0) == "null", "json integers, NaN")

    --- Whether `text` parses as JSON, and passes the Python `check` (assertions on `d`); nil when
    --- python3 is not there.
    local function PythonJson(text, check)
        if os.execute("python3 -c '' 2>/dev/null") ~= 0 and os.execute("python3 -c '' 2>/dev/null") ~= true then
            return nil
        end
        local path = os.tmpname()
        local f = assert(io.open(path, "wb"))
        f:write(text)
        f:close()
        local script = "import json,sys; d = json.load(open(sys.argv[1], encoding='utf-8')); " .. (check or "")
        local status = os.execute("python3 -I -c " .. string.format("%q", script):gsub("%$", "\\$") .. " " .. path)
        os.remove(path)
        return status == 0 or status == true
    end

    local deflate = LibStub("LibDeflate")

    -- "Export my character": a fresh profile, compressed, in a window to copy (no collector rows).
    local profile = PathwrightDB.profiles["Brouz-Realm"]
    char.events = { "101|5|kill||npc|6|1426|30|70|1|", "102|6|kill||npc|6|1426|30|70|1|", { 103, 0, "kill" } }
    char.events[4] = '104|7|loot||npc|6|1426|30|70|1|name=Wolf "Meat"%0A'
    PathwrightDB.sent = { ["Brouz-Realm"] = 101 }
    profile.flights = { [12] = true, [2] = true, [7] = false }
    playerLevel = 4
    Press("export")
    local window, edit, action, status = FG.TextWindow:Parts()
    assert(window:IsShown() and not action:IsShown(), "export window shown, no second button")
    local exported = edit:GetText()
    -- `FG_PROFILE_EXPORT=<file> luajit addon/tests/smoke.lua`: this export also written into <file>
    -- (the web app's fixtures of the released addons' exports, crates/fg-web/tests/profiles), and
    -- with `FG_SAVED_VARIABLES=<file>` the saved variables as they are now (the desktop app's,
    -- crates/fg-contrib/tests/saved-variables).
    local function Fixture(variable, text)
        if not os.getenv(variable) then return end
        local file = assert(io.open(os.getenv(variable), "wb"))
        file:write(text, "\n")
        file:close()
    end
    Fixture("FG_PROFILE_EXPORT", exported)
    Fixture("FG_SAVED_VARIABLES", "PathwrightDB = " .. assert(FG.Import.Serialize(PathwrightDB)):gsub("^return ", ""))
    assert(exported:sub(1, 5) == "FGP1:" and exported:match("^FGP1:[%w%(%)]+$"), "export prefix and alphabet")
    local json = deflate:DecompressDeflate(deflate:DecodeForPrint(exported:sub(6)))
    assert(json == FG.Export:Json(), "export round trip")
    assert(json:find('"flights":[2,12]', 1, true), "flights as a sorted list")
    assert(not json:find('"collector"', 1, true) and not json:find("|kill|", 1, true), "no collector rows")
    assert(json:find('"level":4', 1, true), "a fresh snapshot")
    local parsed = PythonJson(
        json,
        "assert d['format'] == 'factoruide-profile' and d['version'] == 1 and d['edition'] == 'forever'; "
            .. "assert d['addon'] == '0.13.0' and d['character'] == 'Brouz-Realm'; "
            .. "assert d['profile']['flights'] == [2, 12] and d['profile']['class'] == 'MAGE'; "
            .. "assert sorted(d) == ['addon', 'character', 'edition', 'format', 'profile', 'version']"
    )
    assert(parsed ~= false, "export JSON read by Python")
    print("profile export ok" .. (parsed == nil and " (python3 missing: JSON not parsed)" or ""))

    -- "Import a guide…": guides pasted from the apps, one text each (or several in one); imports add up.
    local fixture = assert(io.open("addon/tests/fixtures/Routes.lua")):read("*a")
    -- Without the older apps' assignments.
    local plain = fixture:gsub("%-%- Which guide each character follows.-}\n", "")
    assert(not plain:find("Assignments", 1, true), "fixture without assignments")
    --- A guide's text as the apps export it: `name`, computed at `created`, for class `class`.
    local function GuideLua(name, created, class, extra)
        local lua = plain:gsub("gnome%-mage", name)
        if class then lua = lua:gsub("class = 8,", "class = " .. class .. ",", 1) end
        return lua
            .. string.format("FG.Routes[%q].created = %d\nFG.Routes[%q].version = 3\n", name, created, name)
            .. (extra or "")
    end
    local function Empty(t) return t == nil or pairs(t)(t) == nil end
    local function Encode(lua) return "FGG1:" .. deflate:EncodeForPrint(deflate:CompressDeflate(lua)) end
    local guideLua = GuideLua(
        "web-mage",
        1000,
        nil,
        'FG.Config = { locale = "enUS", compassShown = false }\n'
            .. 'PathwrightSent = { ["Brouz-Realm"] = 150, ["Other-Realm"] = 3 }\n'
    )
    local guideString = Encode(guideLua)
    Press("import")
    assert(window:IsShown() and action:IsShown() and (edit:GetText() or "") == "", "import window, empty box")
    local function Click(text)
        FG.Import:Open()
        edit:SetText(text)
        action.OnClick()
        return status:GetText()
    end
    reloaded = false
    assert(Click("hello"):find("FGG1:", 1, true), "bad prefix refused")
    assert(Click("FGG1:abc!!$"):find("abîmé", 1, true), "corrupt text refused: " .. status:GetText())
    assert(Click(guideString:sub(1, 200)):find("abîmé", 1, true), "cut text refused")
    local notLua = "FGG1:" .. deflate:EncodeForPrint(deflate:CompressDeflate("FG.Routes = {"))
    assert(Click(notLua):find("pas pu être lu", 1, true), "Lua errors refused")
    -- Made by a newer app for a newer addon (its format above the addon's): refused, the player
    -- told to update the addon. Today's format and none (older apps) are read (ReleasedGuides).
    local newer = GuideLua("web-next", 1000)
        .. string.format('FG.Routes["web-next"].format = %d\n', FG.Import.FORMAT + 1)
    assert(Click(Encode(newer)):find("mettez à jour l'addon", 1, true), "newer format refused: " .. status:GetText())
    assert(not reloaded and Empty(PathwrightDB.guides), "nothing kept from bad strings")
    -- Pasted: the game sends the characters one by one in the same frame (OnChar), the box
    -- itself holds little; the next frame joins them. Spaces and line breaks picked up with the
    -- copy do not matter.
    local pasteTime = GetTime
    GetTime = function() return 42 end
    local text = guideString:sub(1, 100) .. "\n  " .. guideString:sub(101)
    edit:SetText("")
    for i = 1, #text do
        edit.OnChar(edit, text:sub(i, i))
    end
    GetTime = pasteTime
    assert(rawget(edit, "OnUpdate"), "the paste is joined on the next frame")
    edit.OnUpdate(edit)
    assert(not rawget(edit, "OnUpdate"), "joined once")
    assert(edit:GetText():sub(1, 5) == "FGG1:" and #edit:GetText() < 80, "the box shows the paste's beginning only")
    assert(status:GetText():find("Ko", 1, true), "the paste's size told: " .. status:GetText())
    action.OnClick()
    local kept = PathwrightDB.guides["web-mage"]
    assert(reloaded and kept and kept.created == 1000 and kept.version == 3, "guide kept, interface reloaded")
    assert(PathwrightDB.sent["Brouz-Realm"] == 150 and PathwrightDB.sent["Other-Realm"] == 3, "sent seq imported")
    assert(#FG.Collector:Pending().events == 0, "rows up to the imported seq are sent")
    FG.Import:ApplySaved()
    assert(FG.Routes["web-mage"] and FG.Routes["gnome-mage"], "imported guides beside the files'")
    assert(FG.Routes["web-mage"].created == 1000 and #FG.Routes["web-mage"].steps > 10, "the guide read back")
    assert(FG.Import.info["web-mage"].source == "import" and FG.Import.info["gnome-mage"].source == "app", "sources")
    assert(
        FG.Config.locale ~= "enUS" and FG:Get("compassShown") == true and FG.Lang() == "frFR",
        "imported Config ignored"
    )
    useRoute("web-mage")
    assert(FG.Guide:Route() == FG.Routes["web-mage"] and char.guide.route == "web-mage", "imported guide followed")

    -- A second text adds its guide to the first one.
    reloaded = false
    Click(Encode(GuideLua("web-warrior", 1100, 1)))
    assert(reloaded and PathwrightDB.guides["web-mage"] and PathwrightDB.guides["web-warrior"], "imports add up")
    -- The same guide computed later: replaces it, no question; computed at the same time: too.
    calls.StaticPopup_Show = nil
    Click(Encode(GuideLua("web-mage", 1200)))
    assert(PathwrightDB.guides["web-mage"].created == 1200 and not calls.StaticPopup_Show, "newer replaces")
    Click(Encode(GuideLua("web-mage", 1200)))
    assert(PathwrightDB.guides["web-mage"].created == 1200 and not calls.StaticPopup_Show, "same: replaced quietly")
    -- Computed before the one kept: asked; "no" keeps it, "yes" replaces it. The other guides of
    -- the text are kept either way.
    reloaded = false
    Click(Encode(GuideLua("web-mage", 900) .. GuideLua("web-rogue", 1300, 4)))
    local popup = calls.StaticPopup_Show
    assert(popup and popup[1] == "PATHWRIGHT_OLDER_GUIDE", "asked")
    assert(popup[2]:find("web-mage", 1, true) and popup[2]:find("1970-01-01", 1, true), "question: " .. popup[2])
    assert(not reloaded and PathwrightDB.guides["web-mage"].created == 1200, "nothing kept before the answer")
    StaticPopupDialogs.PATHWRIGHT_OLDER_GUIDE.OnCancel()
    assert(PathwrightDB.guides["web-mage"].created == 1200, "no: kept")
    assert(PathwrightDB.guides["web-rogue"] and reloaded, "the newer guide of the text kept anyway")
    reloaded = false
    calls.StaticPopup_Show = nil
    Click(Encode(GuideLua("web-mage", 900)))
    assert(calls.StaticPopup_Show, "asked again")
    StaticPopupDialogs.PATHWRIGHT_OLDER_GUIDE.OnAccept()
    assert(PathwrightDB.guides["web-mage"].created == 900 and reloaded, "yes: replaced")
    -- Answered "no" with nothing else in the text: nothing to reload.
    reloaded = false
    Click(Encode(GuideLua("web-mage", 800)))
    StaticPopupDialogs.PATHWRIGHT_OLDER_GUIDE.OnCancel()
    assert(PathwrightDB.guides["web-mage"].created == 900 and not reloaded, "nothing imported")

    -- The sandbox: no globals, no game API, data only.
    local sandbox =
        assert(FG.Import.Run("Pathwright.ok = _G == nil and print == nil and loadstring == nil and string == nil"))
    assert(sandbox.ok == true, "nothing but Pathwright in the sandbox")
    assert(FG.Import.Run("Pathwright.Guide = function() end") == nil, "functions refused")
    assert(FG.Import.Run("Pathwright.x = { [function() end] = 1 }") == nil, "functions as keys refused")
    assert(
        FG.Import.Run("os.exit(1)") == nil and FG.Import.Run(string.dump(function() end)) == nil,
        "no os, no bytecode"
    )
    -- Guides made by the upstream Factoruide app (`local FG = Factoruide`) are read as they are;
    -- their FactoruideSent (upstream's recordings) is not taken.
    local upstream, upstreamSent = FG.Import.Run(
        'local FG = Factoruide\nFG.Routes = FG.Routes or {}\nFG.Routes["up"] = { class = 8, steps = {} }\n'
            .. 'FactoruideSent = { ["Brouz-Realm"] = 9999 }\n'
    )
    assert(upstream and upstream.Routes.up and upstream.Routes.up.class == 8, "Factoruide guides read")
    assert(upstreamSent == nil, "FactoruideSent not taken")
    local sentBefore = PathwrightDB.sent["Brouz-Realm"]
    reloaded = false
    local upstreamLua = GuideLua("upstream-mage", 3000):gsub("local FG = Pathwright", "local FG = Factoruide")
        .. 'FactoruideSent = { ["Brouz-Realm"] = 9999 }\n'
    assert(not upstreamLua:find("Pathwright", 1, true), "the upstream text names Factoruide only")
    Click(Encode(upstreamLua))
    assert(
        reloaded and PathwrightDB.guides["upstream-mage"] and PathwrightDB.guides["upstream-mage"].created == 3000,
        "a Factoruide guide string imports: " .. status:GetText()
    )
    assert(PathwrightDB.sent["Brouz-Realm"] == sentBefore, "its FactoruideSent left out")
    PathwrightDB.guides["upstream-mage"] = nil
    -- WoW's integer formatter can be signed 32-bit even when Lua numbers hold wider masks.
    -- Exercise the pasted-string preparation path, then reload the text kept for that guide.
    local wide = Encode([[
Pathwright.Routes = {}
Pathwright.Routes["wide-numbers"] = {
    race = 7, class = 8, format = 2, created = 1000, version = 1,
    steps = {{ k = "reputation", rp = { sources = {{ eligibility = { race_mask = 8589934770 } }} } }},
    numbers = {2147483647, 2147483648, -2147483648, -2147483649, 4294967295,
        8589934770, -8589934770, 9007199254740991, 8589934770.25},
    [8589934770] = "wide numeric key",
}
]])
    local format = string.format
    string.format = function(pattern, ...)
        local value = ...
        if pattern == "%d" and type(value) == "number" and (value < -2147483648 or value > 2147483647) then
            error("integer overflow attempting to store " .. format("%.0f", value))
        end
        return format(pattern, ...)
    end
    local ok, pending, wideErr = pcall(FG.Import.Read, FG.Import, wide)
    string.format = format
    assert(ok and pending, "wide-number guide import: " .. tostring(wideErr or pending))
    local restored = assert(loadstring(pending.guides["wide-numbers"].text))()
    assert(restored.steps[1].rp.sources[1].eligibility.race_mask == 8589934770, "race mask remains a number")
    assert(restored[8589934770] == "wide numeric key", "wide numeric table key survives")
    local expected = {
        2147483647,
        2147483648,
        -2147483648,
        -2147483649,
        4294967295,
        8589934770,
        -8589934770,
        9007199254740991,
        8589934770.25,
    }
    for i, value in ipairs(expected) do
        assert(restored.numbers[i] == value, "wide-number save/reload preserves value " .. i)
    end
    -- Kept as Lua text: read back the same, a table inside itself refused.
    local value = { 1, nil, 'a\n"b"\0', x = 0.1, [1.5] = true, ["end"] = { -3, 1 / 3, 2 ^ 60 } }
    local back = assert(loadstring(assert(FG.Import.Serialize(value))))()
    assert(back[1] == 1 and back[2] == nil and back[3] == value[3] and back.x == 0.1 and back[1.5], "serialized")
    assert(back["end"][1] == -3 and back["end"][2] == 1 / 3 and back["end"][3] == 2 ^ 60, "numbers exact")
    local loop = {}
    loop.self = loop
    assert(FG.Import.Serialize(loop) == nil, "loops refused")

    -- Which guide a character follows. Only guides kept from here on (no files' guides).
    FG.Import.file = { routes = {}, assignments = {} }
    PathwrightDB.guides, PathwrightDB.guideAssignments = {}, nil
    FG.Import:Apply()
    useRoute(nil)
    assert(char.guide.route == nil, "no guide: none followed")
    -- The only guide made for its race and class: followed by itself.
    Click(Encode(GuideLua("solo", 2000) .. GuideLua("warrior", 2000, 1)))
    FG.Import:Apply()
    FG.Guide:FollowChoice()
    assert(char.guide.route == "solo", "the only gnome mage guide followed: " .. tostring(char.guide.route))
    -- A second one: the guide followed stays; without a choice, none until one is chosen.
    Click(Encode(GuideLua("duo", 2100)))
    FG.Import:Apply()
    FG.Guide:FollowChoice()
    assert(char.guide.route == "solo", "kept following the guide")
    useRoute(nil)
    assert(char.guide.route == nil, "two gnome mage guides: none chosen")
    -- The guides on the options' main page: the gnome mage's first, follow, start over, delete.
    FG.Options:Refresh()
    local rows = FG.Options:GuideRows()
    local function Row(name)
        for _, row in ipairs(rows) do
            if row.guide and row.guide.name == name and row:IsShown() then return row end
        end
    end
    assert(rows[1].guide.fits and rows[2].guide.fits and not rows[3].guide.fits, "this character's guides first")
    assert(Row("warrior").name:GetText():find("autre personnage", 1, true), "another character's guide")
    assert(Row("duo").details:GetText():find("niveaux 1%-60") and Row("duo").delete:IsShown(), "details")
    assert(not Row("duo").restart:IsShown(), "start over: the guide followed only")
    Row("duo").follow.OnClick(Row("duo").follow)
    assert(char.guide.route == "duo" and FG.Guide:Route() == FG.Routes.duo, "chosen in the list")
    assert(Row("duo").follow:GetText() == "Suivi" and not Row("duo").follow:IsEnabled(), "followed")
    assert(Row("solo").follow:GetText() == "Suivre" and Row("solo").follow:IsEnabled(), "another to follow")
    assert(Row("duo").restart:IsShown() and Row("duo").lit._shown, "the guide followed: lit, start over")
    calls.StaticPopup_Show = nil
    char.guide.skippedQuests[5004] = true
    Row("duo").restart.OnClick(Row("duo").restart)
    assert(calls.StaticPopup_Show and calls.StaticPopup_Show[1] == "PATHWRIGHT_RESET", "start over: asked")
    char.guide.skippedQuests[5004] = nil
    -- The choice is the character's, kept in its saved state.
    assert(PathwrightDB.characters["Brouz-Realm"].guide.route == "duo", "choice saved per character")
    FG.Guide:FollowChoice()
    assert(char.guide.route == "duo", "and kept")
    -- Delete: asked first (the game's dialog); the guide followed gone, back to the automatic choice.
    calls.StaticPopup_Show = nil
    local delete = Row("duo").delete
    delete.OnClick(delete)
    local asked = calls.StaticPopup_Show
    assert(asked and asked[1] == "PATHWRIGHT_DELETE_GUIDE" and asked[2] == "duo", "asks first")
    assert(PathwrightDB.guides.duo, "not before the answer")
    StaticPopupDialogs.PATHWRIGHT_DELETE_GUIDE.OnAccept(nil, asked[4])
    assert(not PathwrightDB.guides.duo and not FG.Routes.duo and not Row("duo"), "deleted")
    assert(char.guide.route == "solo", "back to the only gnome mage guide: " .. tostring(char.guide.route))

    -- Pathwright_Data, written by the desktop app: its guides beside the imported ones, of two with
    -- the same name the one computed last. The profile part (Data.lua) only reads its sent seqs,
    -- as text; the guide part runs it (its memory counted to the guide part, not the profile's).
    local dataLua = GuideLua("solo", 5000)
        .. GuideLua("desk-mage", 5000):gsub("local FG = Pathwright\nFG.Routes = FG.Routes or {}\n", "")
        .. 'PathwrightSent = { ["Brouz-Realm"] = 170 }\nPathwright.Config = { compassShown = false }\n'
    local function LoadData(lua, when)
        PathwrightData, PathwrightDataTime = lua, when
        assert(loadfile("addon/Pathwright_Profile/Data.lua"))("Pathwright_Profile", FG)
        assert(PathwrightData == lua, "not run by the profile part, left to the guide part")
    end
    LoadData(dataLua, 6000)
    FG.Import:ApplySaved()
    assert(FG.Routes["desk-mage"] and FG.Routes.warrior and FG.Routes.solo.created == 5000, "union, newer data wins")
    assert(FG.Import.info.solo.source == "app" and FG.Import.info.warrior.source == "import", "sources")
    assert(PathwrightData == nil and FG.Import.data.time == 6000, "data run by the guide part, its text let go")
    assert(FG.DataSent["Brouz-Realm"] == 170, "its sent seqs read by the profile part")
    assert(FG:Get("compassShown") == true, "data's Config ignored")
    FG.Options:Refresh()
    assert(Row("desk-mage") and not Row("desk-mage").delete:IsShown(), "the app's guides are not deleted in game")
    assert(Row("desk-mage").details:GetText():find("géré par l'application", 1, true), "managed by the app")
    assert(not FG.Import:Delete("desk-mage"), "not even by name")
    LoadData(dataLua:gsub("= 5000", "= 10"), 10)
    FG.Import:ApplySaved()
    assert(FG.Routes.solo.created == 2000 and FG.Import.info.solo.source == "import", "newer import wins")
    -- A guide of Pathwright_Data made for a newer addon: left out, named for the login message.
    LoadData(
        GuideLua("desk-next", 5000) .. string.format('FG.Routes["desk-next"].format = %d\n', FG.Import.FORMAT + 1),
        6500
    )
    FG.Import:ApplySaved()
    assert(not FG.Routes["desk-next"] and FG.Import.tooNew[1] == "desk-next", "newer format left out")
    -- Data without `.created` (older apps): the time it was written.
    LoadData(plain:gsub("gnome%-mage", "old-desk"), 7000)
    FG.Import:ApplySaved()
    assert(FG.Import.info["old-desk"].created == 7000, "data's time")
    -- Data that is not data: nothing kept, the error counted.
    FG.Import.data = nil
    PathwrightData, PathwrightDataTime = "Pathwright.f = function() end", 3000
    assert(loadfile("addon/Pathwright_Profile/Data.lua"))("Pathwright_Profile", FG)
    FG.Import:ApplySaved()
    assert(FG.Import.data == nil and PathwrightData == nil, "functions refused in the data")
    assert(PathwrightDB.errors["Pathwright_Data: functions are not allowed"], "the error counted")

    -- An older app's text: the whole text kept before (guideImport) moves to one guide each, its
    -- assignments are the first choice of the characters they name when several guides fit.
    FG.Import.data = nil
    PathwrightDB.guideImport = { text = fixture:gsub("gnome%-mage", "old-mage"), time = 4000 }
    FG.Import:ApplySaved()
    assert(PathwrightDB.guideImport == nil and PathwrightDB.guides["old-mage"].created == 4000, "moved")
    assert(FG.Assignments["Brouz-Realm"] == "old-mage", "assignments kept")
    useRoute(nil)
    assert(char.guide.route == "old-mage", "two gnome mage guides: the one assigned")
    useRoute("solo")
    assert(char.guide.route == "solo", "a choice wins over the assignment")

    -- "Delete the imported guides": asked, then every imported guide deleted.
    calls.StaticPopup_Show = nil
    Press("clear")
    assert(calls.StaticPopup_Show and calls.StaticPopup_Show[1] == "PATHWRIGHT_CLEAR_GUIDES", "asked")
    assert(PathwrightDB.guides.solo, "not before the answer")
    StaticPopupDialogs.PATHWRIGHT_CLEAR_GUIDES.OnAccept()
    assert(Empty(PathwrightDB.guides) and not FG.Routes.solo and char.guide.route == nil, "imports cleared")
    local ok = pcall(Press, "clear")
    assert(not ok, "nothing left to delete: the button disabled")

    -- Empty generated files (the addon as published) and no import: a message, no guide.
    FG.Services, FG.Config = nil, nil
    FG.Import:Apply()
    local rendered
    local ui = FG.Guide:UI()
    local render = ui.Render
    ui.Render = function(self, view)
        rendered = view
        return render(self, view)
    end
    FG.Guide:FollowChoice()
    FG.Guide:Refresh()
    ui.Render = render
    assert(
        FG.Guide:Route() == nil and rendered and rendered.message == FG.Guide.L.noGuides,
        "no guide: use the web app"
    )
    FG.Guide:Advance()
    Press("next")
    print("guide import ok")
end
ExportImport()

-- The guides the released apps wrote (addon/tests/guides, one file per release whose guide
-- output changed, see its README): each still imported both ways (pasted, Pathwright_Data),
-- listed, followed from its first step shown, and walked through to its end without error.
local function ReleasedGuides()
    local deflate = LibStub("LibDeflate")
    local files = assert(loadfile("addon/tests/guides/index.lua"))()
    assert(#files > 0, "released guides listed")
    local level, quests, done = playerLevel, onQuest, completed
    local errors = {}
    for msg in pairs(PathwrightDB.errors or {}) do
        errors[msg] = true
    end
    for _, file in ipairs(files) do
        local lua = assert(io.open("addon/tests/guides/" .. file)):read("*a")
        local ns = assert(FG.Import.Run(lua), file .. " runs")
        local names = {}
        for name in pairs(ns.Routes) do
            names[#names + 1] = name
        end
        assert(#names > 0, file .. ": its guides")
        for _, way in ipairs({ "import", "app" }) do
            -- Only this guide.
            PathwrightDB.guides, PathwrightDB.guideExtras, PathwrightDB.guideAssignments = {}, nil, nil
            FG.Import.file, FG.Import.data = { routes = {}, assignments = {} }, nil
            if way == "import" then
                local text = "FGG1:" .. deflate:EncodeForPrint(deflate:CompressDeflate(lua))
                local count, err = FG.Import:FromString(text)
                assert(count == #names, file .. " pasted: " .. tostring(err))
            else
                PathwrightData, PathwrightDataTime = lua, 1700000000
                assert(loadfile("addon/Pathwright_Profile/Data.lua"))("Pathwright_Profile", FG)
            end
            FG.Import:ApplySaved()
            assert(way == "import" or FG.Import.data, file .. " in Pathwright_Data")
            local listed = {}
            for _, guide in ipairs(FG.Import:List()) do
                listed[guide.name] = guide
            end
            for _, name in ipairs(names) do
                local what = file .. " (" .. way .. ") " .. name
                assert(listed[name] and listed[name].source == way, what .. ": listed")
                -- A character at level 1 with no quest yet.
                playerLevel, onQuest, completed = 1, {}, {}
                local view
                local ui = FG.Guide:UI()
                local render = ui.Render
                ui.Render = function(self, v)
                    view = v
                    return render(self, v)
                end
                useRoute(name)
                local route = FG.Guide:Route()
                assert(route == FG.Routes[name] and char.guide.route == name, what .. ": followed")
                assert(char.guide.step == 1, what .. ": from its first step, not " .. char.guide.step)
                local first
                for _, task in ipairs(view and view.tasks or {}) do
                    if task.index == 1 then first = task end
                end
                assert(first and first.step == route.steps[1], what .. ": its first step shown")
                -- Its first quest accepted (or the next page): the guide moves on.
                local step = route.steps[1]
                if step.k == "accept" and step.q then
                    onQuest[step.q] = true
                    fire("QUEST_ACCEPTED", step.q)
                else
                    Press("next")
                end
                assert(char.guide.step > 1, what .. ": advanced")
                -- Page after page to its end.
                for _ = 1, #route.steps do
                    if char.guide.step > #route.steps then break end
                    local at = char.guide.step
                    Press("next")
                    assert(char.guide.step > at, what .. ": stuck at step " .. at)
                end
                assert(char.guide.step == #route.steps + 1 and view.message == FG.Guide.L.done, what .. ": to its end")
                ui.Render = render
            end
        end
    end
    for msg in pairs(PathwrightDB.errors or {}) do
        assert(errors[msg], "no error: " .. msg)
    end
    playerLevel, onQuest, completed = level, quests, done
    PathwrightDB.guides, PathwrightDB.guideExtras = {}, nil
    FG.Import.file, FG.Import.data = { routes = {}, assignments = {} }, nil
    FG.Import:ApplySaved()
    useRoute(nil)
    print("released guides ok: " .. #files)
end
ReleasedGuides()

-- The settings: their schema (addon/settings.json, written into SettingsSchema.lua), the window.
local function SettingsTest()
    local tool = assert(loadfile("addon/tools/settings.lua"))("module")
    local generated, current = tool.Compare()
    assert(generated == current, "SettingsSchema.lua differs from settings.json: luajit addon/tools/settings.lua")
    local schema = tool.Decode(assert(io.open("addon/settings.json")):read("*a"))
    local keys = {}
    for _, group in ipairs(schema.groups) do
        for _, section in ipairs(group.sections) do
            for _, option in ipairs(section.options) do
                keys[#keys + 1] = option
            end
        end
    end
    assert(#keys > 50, "every option read: " .. #keys)

    -- Nothing saved: the defaults; a saved value that does not fit: the default (numbers held
    -- within their bounds).
    PathwrightDB.settings = {}
    for _, option in ipairs(keys) do
        assert(FG:Get(option.key) == option.default, "default of " .. option.key)
    end
    PathwrightDB.settings = { scale = "big", guideMode = "weird", autoAccept = 1, trackerQuests = 99 }
    assert(FG:Get("scale") == 1 and FG:Get("guideMode") == "full" and FG:Get("autoAccept") == true, "bad values")
    assert(FG:Get("trackerQuests") == 35, "within bounds")
    -- What the tests before chose (the guide's mode, tabs...) is let go.
    PathwrightDB.settings = {}

    -- Settings kept before the window (PathwrightDB.ui) move over once.
    PathwrightDB.ui = { scale = 1.2, appGuideMode = "full", uiShown = false, compassShown = false }
    PathwrightDB.settings.scale, PathwrightDB.settings.compassShown = nil, nil
    FG.MoveOldSettings()
    assert(PathwrightDB.ui == nil and PathwrightDB.settings.scale == 1.2, "old settings moved")
    assert(PathwrightDB.settings.compassShown == false and PathwrightDB.settings.uiShown == nil, "not the session's")
    assert(PathwrightDB.settings.appGuideMode == nil, "nor the app's leftovers")
    FG:Save("scale", nil)
    FG:Save("compassShown", nil)

    -- The addon's category in the game's options (AddOns), its pages registered with it.
    local category = options.Category()
    assert(category and category.registered and category.frame, "a canvas page in the game's options (AddOns)")
    assert(#category.subcategories == 0, "no page of settings there: they are in the addon's own window")
    -- `/pw`, with anything after it: opens the options on the addon's page, nothing else happens.
    local function Now()
        return table.concat({
            tostring(FG:Get("guideMode")),
            tostring(FG:Get("uiShown")),
            tostring(FG:Get("lockFrames")),
            tostring(FG:Get("compassShown")),
            tostring(FG:Get("waypoints")),
            tostring(FG:Get("scale")),
            tostring(PathwrightDB.debug),
            tostring(char.guide.step),
            tostring(#char.events),
            tostring(FG.TextWindow:Parts() and FG.TextWindow:Parts():IsShown()),
        }, " ")
    end
    local before = Now()
    reloaded = false
    local Window = FG.SettingsWindow
    for _, old in ipairs({ "", "config", "hide", "next", "skip", "mode", "route x", "time", "reset", "export" }) do
        options.opened = nil
        if Window:IsShown() then Window:Toggle() end
        SlashCmdList.PATHWRIGHT(old)
        assert(Window:IsShown() and options.opened == nil, "/pw " .. old .. " opens the settings window")
        assert(Now() == before and not reloaded, "/pw " .. old .. " does nothing else: " .. Now())
    end
    assert(SLASH_PATHWRIGHT2 == "/pathwright", "/factoruide too")
    -- The button of the game's options and the key binding open it too; in combat as well (it is
    -- the addon's own window, not the game's options).
    Window:Toggle()
    FG:OpenSettings()
    assert(Window:IsShown(), "FG:OpenSettings opens the window")
    Window:Toggle()
    InCombatLockdown = function() return true end
    SlashCmdList.PATHWRIGHT("")
    InCombatLockdown = function() return false end
    assert(Window:IsShown(), "in combat too")
    -- The guide's cog: the quick menu; with Shift, the whole window.
    Window:Toggle()
    Window:Cog(nil)
    assert(Window:QuickShown() and not Window:IsShown(), "the cog opens the quick menu")
    local quickRows = Window:QuickRows()
    assert(quickRows.guideMode and quickRows.compassShown and quickRows.autoAccept, "its settings")
    quickRows.compassShown.set(false)
    assert(FG:Get("compassShown") == false, "a quick setting is saved")
    quickRows.compassShown.set(true)
    Click("All settings")
    assert(Window:IsShown() and not Window:QuickShown(), "All settings: the window, the menu closed")
    Window:Toggle()
    IsShiftKeyDown = function() return true end
    Window:Cog(nil)
    IsShiftKeyDown = function() return false end
    assert(Window:IsShown() and not Window:QuickShown(), "Shift and the cog: the whole window")

    -- Every option of the schema is a row of the window (those of this edition), once, with the
    -- control of its kind, and the language, the font and the debug messages.
    local controls, pages = Window:Rows()
    local placed = {}
    for _, page in ipairs(pages) do
        for _, row in ipairs(page.rows) do
            local key = row.option and row.option.key
            if key then
                assert(not placed[key], key .. " is in the window twice")
                placed[key] = page.title
            end
        end
    end
    for _, group in ipairs(FG.SettingsSchema) do
        for _, section in ipairs(group.sections) do
            for _, option in ipairs(section.options) do
                local row = controls[option.key]
                if not option.only or option.only == FG.Edition then
                    assert(row, "no row for " .. option.key)
                    if option.key ~= "uiTheme" then
                        row:Refresh()
                        assert(row.label:GetText():find(FG.T(option.label), 1, true), "label of " .. option.key)
                    end
                    Window:Help(row)
                    local _, _, shown = Window:HelpTexts()
                    if option.help then assert(shown:find(FG.T(option.help), 1, true), "help of " .. option.key) end
                else
                    assert(not row, "row of another edition: " .. option.key)
                end
            end
        end
    end
    assert(placed.toolstripIcon == "Toolstrip" and placed.autoAccept == "Automation", "on their pages")
    assert(controls.autoAccept.label:GetText() == "Accepter les quêtes automatiquement", "labels translated")
    assert(controls.locale and controls.uiFont and controls.debug, "the language, the font, the debug messages")
    assert(controls.suiteSkin == nil and FG.defaults.suiteSkin == nil, "no UI suite style any more")

    -- A check box: its setting reads FG:Get, writes FG:Save (saved, applied at once; the default
    -- saves nothing).
    local autoAccept = Option("Pathwright_autoAccept")
    local cardCheck = FG.Card:Frame().autoAccept
    assert(autoAccept:GetValue() == true, "read")
    assert(cardCheck:GetChecked(), "guide checkbox reflects auto-accept")
    cardCheck:SetChecked(false)
    cardCheck:OnClick()
    assert(
        autoAccept:GetValue() == false and PathwrightDB.settings.autoAccept == false,
        "guide checkbox disables auto-accept"
    )
    cardCheck:SetChecked(true)
    cardCheck:OnClick()
    assert(autoAccept:GetValue() == true, "guide checkbox enables auto-accept")
    autoAccept:SetValue(false)
    assert(not cardCheck:GetChecked(), "settings change updates guide checkbox")
    assert(PathwrightDB.settings.autoAccept == false and FG:Get("autoAccept") == false, "unchecked: saved")
    calls.AcceptQuest = nil
    fire("QUEST_DETAIL", 0)
    assert(not calls.AcceptQuest, "applied at once")
    autoAccept:SetValueToDefault()
    assert(cardCheck:GetChecked(), "reset updates guide checkbox")
    assert(PathwrightDB.settings.autoAccept == nil and FG:Get("autoAccept") == true, "the default: nothing saved")
    -- A number: on its steps, within its bounds; a percent shown as such.
    assert(FG.Options.Shown(controls.scale.option, 0.95) == "95%", "size in percent")
    Option("Pathwright_scale"):SetValue(0.95000001)
    assert(FG:Get("scale") == 0.95 and PathwrightDB.settings.scale == 0.95, "on its steps")
    Option("Pathwright_trackerQuests"):SetValue(9)
    assert(FG:Get("trackerQuests") == 9, "number saved")
    assert(FG.Options.Shown(controls.trackerQuests.option, 9) == "9", "9")
    Option("Pathwright_scale"):SetValueToDefault()
    Option("Pathwright_trackerQuests"):SetValueToDefault()
    -- A select of two or three choices: a switch of its choices, translated, the one chosen lit.
    local styles = controls.pathMode.choices
    assert(#styles == 3 and styles[2].value == "on" and styles[2]:GetText() == "Toujours", "the choices")
    Option("Pathwright_pathMode"):SetValue("on")
    assert(FG:Get("pathMode") == "on" and Option("Pathwright_pathMode"):GetValue() == "on", "select saved")
    controls.pathMode:Refresh()
    assert(styles[2].held and not styles[1].held, "the choice made is lit")
    Option("Pathwright_pathMode"):SetValueToDefault()
    -- Requires: indented under the setting it needs, dimmed while it is off.
    local function Enabled(key)
        controls[key]:Refresh()
        return controls[key].enabled
    end
    assert(controls.trackerQuests.indent > controls.trackerShown.indent, "under the setting it needs")
    assert(Enabled("trackerQuests"), "enabled while the tracker is on")
    Option("Pathwright_trackerShown"):SetValue(false)
    assert(not Enabled("trackerQuests") and not Enabled("replaceTracker"), "dimmed while off")
    Option("Pathwright_trackerShown"):SetValueToDefault()
    assert(Enabled("trackerQuests"), "back")
    Option("Pathwright_pathMode"):SetValue("off")
    assert(not Enabled("pathMap") and not Enabled("pathDotSize"), "a select turned off dims too, and what hangs on it")
    Option("Pathwright_pathMode"):SetValueToDefault()
    -- The themes: a swatch each; the one clicked is saved and applied at once.
    local swatches = controls.uiTheme.swatches
    assert(#swatches == 8 and swatches[2].value == "ember", "a swatch per theme")
    swatches[2]:GetScript("OnClick")(swatches[2])
    assert(FG:Get("uiTheme") == "ember" and FG.Skin.theme == "ember", "a swatch chooses its theme")
    local accent = FG.Skin.colors.accent
    assert(
        math.abs(accent[1] - 1) < 0.01 and math.abs(accent[2] - 0x9a / 255) < 0.01,
        "the window's colors are the theme's"
    )
    Option("Pathwright_uiTheme"):SetValueToDefault()
    -- Search: the rows that match are counted on each tab, the first page with one is shown.
    Window:Search("  " .. FG.T("Mark the target with a skull"):upper() .. " ")
    local _, pages = Window:Rows()
    local toolstrip
    for i, page in ipairs(pages) do
        if page.title == "Toolstrip" then toolstrip = i end
    end
    assert(pages[toolstrip].matches == 1 and pages[toolstrip].frame:IsShown(), "found on the Toolstrip page, shown")
    assert(pages[1].matches == 0 and not pages[1].frame:IsShown(), "none on the first page")
    assert(Window:Matches(controls.targetMark) and not Window:Matches(controls.targetPing), "the row that matches")
    Window:Search("")
    -- The page's defaults: its settings only.
    FG:Save("toolstripIcon", 30)
    FG:Save("autoRepair", false)
    Click("Defaults for this page")
    assert(FG:Get("toolstripIcon") == 24 and FG:Get("autoRepair") == false, "the page shown, not the others")
    FG:Save("autoRepair", nil)
    Window:Select(1)
    -- Applied after a /reload only: said in its help; the window says a reload is due, with its
    -- button, and the game's dialog is not shown over it.
    Window:Help(controls.poulpixFade)
    local _, _, help = Window:HelpTexts()
    assert(help:find("/reload", 1, true), "the help says /reload")
    Window:Help(controls.uiTheme)
    _, _, help = Window:HelpTexts()
    assert(not help:find("Applied after", 1, true), "a theme is applied at once")
    runTimers()
    calls.StaticPopup_Show = nil
    local asked = 0
    StaticPopup_Show = function(which)
        if which == "PATHWRIGHT_RELOAD" then asked = asked + 1 end
    end
    Option("Pathwright_autoAccept"):SetValue(false)
    runTimers()
    assert(asked == 0 and not Window.reload, "no reload for a setting applied at once")
    Option("Pathwright_autoAccept"):SetValueToDefault()
    Option("Pathwright_uiTheme"):SetValue("parchemin")
    assert(PathwrightDB.settings.uiTheme == "parchemin", "theme saved")
    assert(FG.Skin.theme == "parchemin" and FG.Skin.light, "and applied at once")
    Option("Pathwright_poulpixFade"):SetValue(not FG:Get("poulpixFade"))
    runTimers()
    assert(asked == 0 and Window.reload == true, "said in the window, no dialog over it")
    Click("Reload the interface")
    assert(reloaded, "the interface reloads")
    reloaded = false
    Option("Pathwright_uiTheme"):SetValueToDefault()
    Option("Pathwright_poulpixFade"):SetValueToDefault()
    -- With the window closed (a theme chosen with /pw colors): the game's dialog, once.
    Window:Toggle()
    Window.reload = nil
    FG.Options.AskReload()
    FG.Options.AskReload()
    runTimers()
    assert(asked == 1, "asked once: " .. asked)
    StaticPopupDialogs.PATHWRIGHT_RELOAD.OnAccept()
    assert(reloaded, "the interface reloads")
    reloaded = false
    StaticPopup_Show = record("StaticPopup_Show")
    assert(BINDING_NAME_PATHWRIGHT_NEXT == "Étape suivante", "translated: " .. BINDING_NAME_PATHWRIGHT_NEXT)
    Key("PATHWRIGHT_OPTIONS")
    assert(Window:IsShown(), "a key opens the settings window")
    Window:Toggle()
    local shown = FG:Get("guideShown")
    Key("PATHWRIGHT_GUIDE")
    assert(FG:Get("guideShown") == not shown and PathwrightDB.settings.guideShown == not shown, "the guide hidden")
    Key("PATHWRIGHT_GUIDE")
    assert(FG:Get("guideShown") == shown, "and shown")
    FG:Save("guideShown", nil)
    FG:Save("guideMode", nil)
    -- Nothing left over: every setting back to its default.
    for _, option in ipairs(keys) do
        assert(PathwrightDB.settings[option.key] == nil, "left saved: " .. option.key)
    end
    for msg in pairs(PathwrightDB.errors or {}) do
        assert(not msg:find("Settings", 1, true), "no error: " .. msg)
    end
    print("settings ok")
end
SettingsTest()

local function GuideSelectionTest()
    local list = FG.Import.List
    local guides = {}
    local function add(name, source, first, last, fits, origin)
        guides[#guides + 1] = {
            name = name,
            source = source,
            fits = fits,
            route = { fromLevel = first, toLevel = last, origin = origin, steps = {} },
        }
    end
    add("RestedXP personal copy", "import", 10, 60, true)
    add("Desktop", "app", 1, 60, true)
    add("Arathi", "builtin", 38, 39, true)
    add("Unknown levels", "builtin", nil, nil, true)
    add("Short route", "builtin", 38, 38, true)
    add("Another route", "builtin", 38, 39, true)
    for i = 12, 1, -1 do
        add("Pack / Route " .. i, "builtin", i + 29, i + 31, i % 2 == 0, "RXPGuides / Pack")
    end
    FG.Import.List = function() return guides end
    local function switch(bar, text)
        local prefix = text .. " ("
        for _, b in ipairs(frames) do
            if b:GetParent() == bar and type(b:GetText()) == "string" and b:GetText():sub(1, #prefix) == prefix then
                b.OnClick(b)
                return
            end
        end
        error("missing section " .. text)
    end
    local function typeIn(box, text)
        box:SetText(text)
        box.OnTextChanged(box, true)
    end
    FG.Options:Refresh()
    FG.GuideBrowser:Toggle()
    for _, name in ipairs({ "PathwrightSettingsGuideFilters", "PathwrightBrowserGuideFilters" }) do
        local bar = named(name)
        switch(bar, "RestedXP")
        assert(#bar:Results() == 12 and FG.Options.GuideTitle(bar:Results()[1]) == "Route 1")
        if name == "PathwrightSettingsGuideFilters" then
            local block, rows = bar:GetParent(), FG.Options:GuideRows()
            local height
            block.SetHeight = function(_, h) height = h end
            block:Refresh(244)
            assert(rows[3]:IsShown() and not rows[4]:IsShown() and height <= 244, "three rows and pager fit")
            block:Refresh(450)
            assert(rows[8]:IsShown() and height <= 450, "larger panel fits eight rows and pager")
            block.SetHeight = nil
        end
        typeIn(bar.level, "38")
        assert(#bar:Results() == 3, "both boundaries of a guide's levels included")
        typeIn(bar.level, "37-39")
        assert(#bar:Results() == 5, "guides overlapping the requested range")
        -- Only the relevant guides: made for the character, their levels yellow or orange for it.
        local level = UnitLevel
        UnitLevel = function() return 38 end
        bar.mine.GetChecked = function() return true end
        bar.mine.OnClick(bar.mine)
        assert(#bar:Results() == 2, "routes 8 and 10: route 6 (35-37) is green at 38")
        UnitLevel = function() return 45 end
        assert(#bar:Results() == 0, "all outgrown")
        UnitLevel = function() return 38 end
        typeIn(bar.search, "rOuTe 8")
        assert(#bar:Results() == 1 and bar:Results()[1].name == "Pack / Route 8")
        switch(bar, FG.T("Imported"))
        assert(#bar:Results() == 2 and bar.level:GetText() == "", "imported and desktop guides share a section")
        switch(bar, FG.T("Leveling Guides"))
        local defaults = bar:Results()
        assert(#defaults == 4 and defaults[1].name == "Short route" and defaults[2].name == "Another route")
        assert(defaults[3].name == "Arathi" and defaults[4].name == "Unknown levels")
        typeIn(bar.level, "60")
        assert(#bar:Results() == 0)
        switch(bar, "RestedXP")
        assert(bar.level:GetText() == "37-39" and #bar:Results() == 1, "section filters restored")
        -- The full zone guides have their own section, apart from the leveling guides.
        local before = FG.Import.List
        FG.Import.List = function()
            local all = {}
            for i, g in ipairs(before()) do
                all[i] = g
            end
            all[#all + 1] = {
                name = "The Hinterlands",
                source = "builtin",
                route = { builtin = true, zone = true, levelsIgnored = true, fromLevel = 46, toLevel = 55, steps = {} },
            }
            return all
        end
        typeIn(bar.level, "")
        switch(bar, FG.T("Leveling Guides"))
        local leveling = #bar:Results()
        switch(bar, FG.T("Full Zone Guides"))
        typeIn(bar.level, "")
        local zones = bar:Results()
        assert(#zones == 1 and zones[1].name == "The Hinterlands", "the zone guide in its own section: " .. #zones)
        switch(bar, FG.T("Leveling Guides"))
        assert(#bar:Results() == leveling, "and not among the leveling guides")
        assert(FG.Options.GuideSectionName(zones[1]) == FG.T("Full Zone Guides"))
        FG.Import.List = before
        -- And so do the dungeon guides (zone guides too, by their rules).
        FG.Import.List = function()
            local all = {}
            for i, g in ipairs(before()) do
                all[i] = g
            end
            all[#all + 1] = {
                name = "Zul'Farrak",
                source = "builtin",
                route = { builtin = true, zone = true, dungeon = true, levelsIgnored = true, steps = {} },
            }
            return all
        end
        switch(bar, FG.T("Dungeon Guides"))
        typeIn(bar.level, "")
        local dungeons = bar:Results()
        assert(#dungeons == 1 and dungeons[1].name == "Zul'Farrak", "the dungeon guide in its own section")
        switch(bar, FG.T("Full Zone Guides"))
        assert(#bar:Results() == 0, "and not among the zone guides")
        switch(bar, FG.T("Leveling Guides"))
        assert(#bar:Results() == leveling, "nor the leveling guides")
        assert(FG.Options.GuideSectionName(dungeons[1]) == FG.T("Dungeon Guides"))
        FG.Import.List = before
        switch(bar, "RestedXP")
        UnitLevel = level
    end
    FG.GuideBrowser:Toggle()
    FG.Import.List = list
    -- A guide's completion: its quests handed in, opened or not.
    local flagged = C_QuestLog.IsQuestFlaggedCompleted
    C_QuestLog.IsQuestFlaggedCompleted = function(q) return q == 9101 end
    local percent, done, total = FG.GuideBrowser.Completion({
        name = "never opened",
        route = {
            steps = {
                { k = "accept", q = 9101 },
                { k = "turnin", q = 9101 },
                { k = "turnin", q = 9102 },
                { k = "turnin", q = 9103 },
                { k = "accept", q = 9104 },
            },
        },
    })
    assert(percent == 33 and done == 1 and total == 3, "one of the three quests handed in: " .. percent)
    assert(select(
        4,
        FG.GuideBrowser.Completion({
            name = "never opened",
            route = {
                steps = {
                    { k = "turnin", q = 9101 },
                    { k = "turnin", q = 9102 },
                    { k = "turnin", q = 9103, lvl = 1 },
                },
            },
        })
    ) == 3, "the guide's own count, whoever plays it")
    percent, done, total = FG.GuideBrowser.Completion({ name = "never opened", route = { steps = {} } })
    assert(percent == 0 and total == 0, "a guide without quests, not started")
    -- Quests the guide passes for the character are not counted: planned well below its level,
    -- an alternative done, carried in from an earlier guide, needing a quest that is passed.
    local was = playerLevel
    playerLevel = 20
    local passing = {
        name = "never opened",
        route = {
            builtin = true,
            fromLevel = 1,
            toLevel = 13,
            steps = {
                { k = "accept", q = 9101, lvl = 5 },
                { k = "turnin", q = 9101, lvl = 5 },
                { k = "accept", q = 9102, lvl = 5 },
                { k = "turnin", q = 9102, lvl = 5 },
                { k = "accept", q = 9103, lvl = 18, alt = { 9101 } },
                { k = "turnin", q = 9103, lvl = 18 },
                { k = "turnin", q = 9104, lvl = 18 },
                { k = "accept", q = 9105, lvl = 18, pre = { 9102 } },
                { k = "turnin", q = 9105, lvl = 18 },
                { k = "accept", q = 9106, lvl = 18 },
                { k = "turnin", q = 9106, lvl = 18 },
            },
        },
    }
    percent, done, total = FG.GuideBrowser.Completion(passing)
    assert(percent == 50 and done == 1 and total == 2, "passed quests left out: " .. done .. "/" .. total)
    playerLevel = 30
    percent, done, total = FG.GuideBrowser.Completion(passing)
    assert(percent == 100 and done == 1 and total == 1, "nothing left to do: " .. percent)
    C_QuestLog.IsQuestFlaggedCompleted = function() return false end
    percent, done, total = FG.GuideBrowser.Completion(passing)
    assert(percent == 100 and total == 0, "every quest passed: " .. percent)
    playerLevel = 8
    percent, done, total = FG.GuideBrowser.Completion(passing)
    assert(
        percent == 0 and done == 0 and total == 5,
        "at the guide's level, only the carried quest is passed: " .. total
    )
    playerLevel = was
    -- A guide's plan, followed or not: the level planned where the character is in it, how far
    -- from it. A guide never opened: against its start.
    do
        local was, xp, max = playerLevel, UnitXP, UnitXPMax
        playerLevel = 12
        UnitXP, UnitXPMax = function() return 4400 end, function() return 8800 end
        local planned = { fromLevel = 10, toLevel = 12, steps = { { k = "accept", q = 9401, lvl = 10, px = 100 } } }
        local delta, level = FG.XpPlan:DeltaFor("never opened", planned)
        assert(
            level == 10 and math.abs(delta - 2.5) < 0.001,
            "two and a half levels ahead of its start: " .. tostring(delta)
        )
        assert(FG.XpPlan:Words(delta) == string.format(FG.T("%.1f levels ahead"), 2.5))
        planned.fromLevel = 14
        delta, level = FG.XpPlan:DeltaFor("never opened", planned)
        assert(level == 14 and math.abs(delta + 1.5) < 0.001, "behind a guide above us: " .. tostring(delta))
        assert(
            FG.XpPlan:DeltaFor("never opened", { fromLevel = 10, steps = { { k = "accept", q = 9401, lvl = 10 } } })
                == nil,
            "no XP in its steps: nothing to say"
        )
        playerLevel, UnitXP, UnitXPMax = was, xp, max
    end
    C_QuestLog.IsQuestFlaggedCompleted = flagged
    print("guide sections and filters ok")
end
GuideSelectionTest()

-- The way on foot found in game: the walkable ground (Terrain/*.lua, as the release ships it),
-- a walk on it around the steep ground and through a lift, the planned walk joined, and the
-- guide's pathing taking the way found from where the character stands. (In a function: the
-- file has its 200 locals.)
WalkerTest = function()
    local Terrain, Walker, Pathing = FG.Terrain, FG.Walker, FG.Pathing
    assert(not Terrain.Has(1), "no ground before its files are loaded")
    local list = io.popen("ls addon/Pathwright_Guide/Terrain")
    local names = {}
    for name in list:lines() do
        if name:match("^Tiles%d+%.lua$") then names[#names + 1] = name end
    end
    list:close()
    table.sort(names, function(a, b) return tonumber(a:match("%d+")) < tonumber(b:match("%d+")) end)
    assert(names[1] == "Tiles0.lua" and #names > 1, "the ground's files, the first one first")
    for _, name in ipairs(names) do
        assert(loadfile("addon/Pathwright_Guide/Terrain/" .. name))()
    end
    assert(loadfile("addon/Pathwright_Guide/Terrain/Passages.lua"))()
    Terrain.maps = nil
    assert(Terrain.Has(0) and Terrain.Has(1) and not Terrain.Has(530), "the continents whose ground is known")
    -- Every tile reads: its format, its floors counted as its records are.
    local read = 0
    for key in pairs(FG.TerrainData) do
        local map, tr, tc = key:match("^(%d+):(%d+):(%d+)$")
        if (tonumber(tr) + tonumber(tc)) % 7 == 0 then
            assert(Terrain.Tile(tonumber(map), tonumber(tr), tonumber(tc)), "tile " .. key .. " reads")
            read = read + 1
        end
    end
    assert(read > 100 and Terrain.Kept() <= 80, "tiles read, the least used forgotten: " .. Terrain.Kept())
    Terrain.Forget()
    -- Durotar, Razor Hill to the south-west: the app walks 1385 yards around the steep ground
    -- (1002 straight).
    local from, to = { 292.6, -4712.0 }, { -588.7, -4236.1 }
    local route = assert(Walker.Solve({ map = 1, north = from[1], west = from[2], target = to }))
    assert(route.yards > 1300 and route.yards < 1480, "around the steep ground: " .. route.yards)
    local first, last = route.points[1], route.points[#route.points]
    assert(first[1] == from[1] and first[2] == from[2], "from where the character stands")
    assert(last[1] == to[1] and last[2] == to[2] and not route.join, "to the place itself")
    assert(#route.points > 4 and #route.points < 40, "a few turns, not every floor: " .. #route.points)
    local shortest = assert(Walker.Solve({ map = 1, north = from[1], west = from[2], target = to, weight = 1 }))
    assert(shortest.yards <= route.yards and shortest.yards < 1400, "the shortest way: " .. shortest.yards)
    -- Each leg of the way is walked in a line: its length is the way's, near enough.
    local length = 0
    for k = 1, #shortest.points - 1 do
        local a, b = shortest.points[k], shortest.points[k + 1]
        length = length + math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
    end
    assert(length <= shortest.yards + 20 and length > 1002, "drawn straighter than floor by floor: " .. length)
    -- Up to Thunder Bluff: the floors do not hold the lifts, the passage does (1682 in the app).
    local bluff = assert(Walker.Solve({ map = 1, north = -2112.5, west = -474.8, target = { -1267.5, 47.0 } }))
    assert(bluff.yards > 1500 and bluff.yards < 1900, "by the lift: " .. bluff.yards)
    -- No ground: another continent, the open sea.
    local none, why = Walker.Solve({ map = 530, north = 0, west = 0, target = { 10, 10 } })
    assert(none == nil and why == "nodata", "no ground known there")
    none, why = Walker.Solve({ map = 1, north = from[1], west = from[2], target = { 292, -9000 } })
    assert(none == nil and why == "offmesh", "a place off the floors: " .. tostring(why))
    -- A walk planned to the place is joined where that is the shortest: here one that passes
    -- beside the character and counts little from there.
    local joined = assert(Walker.Solve({
        map = 1,
        north = from[1],
        west = from[2],
        target = to,
        joins = { { 262.5, -4729.2, left = 50, leg = 3 } },
    }))
    assert(joined.join and joined.join.leg == 3 and joined.yards < 200, "the planned walk joined: " .. joined.yards)
    last = joined.points[#joined.points]
    assert(last[1] == 262.5 and last[2] == -4729.2, "its way ends on the join")
    -- A place in a cave (Skull Rock: four floors there, the hill and the cave's under it): the
    -- floor is the one the planned walk leads to, and from beside that walk the way joins it.
    local cave = { 1462.9, -4701.4 }
    local walkIn = { { 1188, -4629 }, { 1346, -4629 }, { 1396, -4679 }, { 1421, -4679 }, cave }
    local joins, left = {}, 0
    for k = #walkIn - 1, 1, -1 do
        local a, b = walkIn[k], walkIn[k + 1]
        left = left + math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
        table.insert(joins, 1, { a[1], a[2], left = left, leg = k })
    end
    local inside = assert(Walker.Solve({ map = 1, north = 1000, west = -4500, target = cave, joins = joins }))
    local total = inside.yards + (inside.join and inside.join.left or 0)
    assert(total > 480 and total < 620, "into the cave by its mouth: " .. total)
    local alone = assert(Walker.Solve({ map = 1, north = 1000, west = -4500, target = cave }))
    assert(math.abs(alone.yards - total) < 60, "as without a planned walk here: " .. alone.yards)
    -- A little every frame: the job ends, its way given once.
    local got, calls = nil, 0
    local job = Walker:Start({ map = 1, north = from[1], west = from[2], target = to }, function(r)
        got, calls = r, calls + 1
    end)
    local dropped = Walker:Start(
        { map = 1, north = from[1], west = from[2], target = to },
        function() calls = calls + 10 end
    )
    Walker:Cancel(dropped)
    assert(job and got == nil, "not found at once")
    Walker:Finish()
    assert(got and calls == 1 and math.abs(got.yards - route.yards) < 1, "found, the job given up not called")
    -- The guide's pathing: the tests' world is the map's fractions times 1000 on continent 0,
    -- real ground there (the Hillsbrad foothills). A place 350 yards away, a planned walk that
    -- starts elsewhere: the compass follows the way from where the character stands.
    ShortestPathForever = nil
    FG:Save("spfLink", nil)
    FG:Save("pathMode", nil)
    FG:Save("pathLive", nil)
    local place = { m = 1426, x = 40, y = 71.2, wp = { 299, 712, 299, 800, 400, 800 } }
    Pathing:SetTarget(place, place, { title = "The place", kind = "objective" })
    assert(
        Pathing:Aim(0, 100, 600) == nil and Pathing:LiveState().state == "searching",
        "far from the planned walk: looked for"
    )
    Walker:Finish()
    local state = Pathing:LiveState()
    assert(
        state.state == "found" and state.yards > 300 and state.yards < 500,
        "the way from here: " .. tostring(state.yards)
    )
    local n, w, back = Pathing:Aim(0, 100, 600)
    assert(n and n > 100 and w > 600 and not back, "the compass follows it from where the character stands")
    local left = Pathing:Remaining(0, 100, 600)
    local ends = left and left[#left]
    assert(
        ends and #left >= 2 and math.abs(ends[1] - 400) < 0.01 and math.abs(ends[2] - 712) < 0.01,
        "drawn to the place"
    )
    -- On the way: nothing looked for again. Off it: found again from there.
    local clock, now = GetTime, 5000
    GetTime = function() return now end
    Pathing:Aim(0, 101, 601)
    assert(Pathing:LiveState().state == "found", "on the way: kept")
    now = now + 10
    Pathing:Aim(0, 100, 660)
    assert(Pathing:LiveState().state == "searching", "off the way: looked for again")
    Walker:Finish()
    assert(Pathing:LiveState().state == "found", "and found from there")
    -- Turned off: the guide's planned walk, as before. (A setting changed draws the guide again,
    -- which points at its own step: the tests' place is set again.)
    FG:Save("pathLive", false)
    Pathing:SetTarget(place, place, { title = "The place", kind = "objective" })
    now = now + 10
    assert(
        Pathing:Aim(0, 100, 600) == nil and Pathing:LiveState().state == "none",
        "turned off: the planned walk alone"
    )
    n = Pathing:Aim(0, 299.3, 712)
    assert(n and math.abs(n - 299) < 1, "which is followed when close to it")
    FG:Save("pathLive", nil)
    Pathing:SetTarget(nil)
    GetTime = clock
    Terrain.Forget()
    print("walker ok")
end
WalkerTest()
WalkerTest = nil

-- A quest taken in a party is shared with it (Party.lua): when every member runs the addon, or
-- with any party when that is not asked for; not shared back, nor with members who have it.
ShareTest = function()
    local P = FG.Party
    local saved = {
        group = IsInGroup,
        raid = IsInRaid,
        members = GetNumSubgroupMembers,
        name = UnitName,
        chat = C_ChatInfo,
        push = QuestLogPushQuest,
        pushable = C_QuestLog.IsPushableQuest,
        index = C_QuestLog.GetLogIndexForQuestID,
        select = C_QuestLog.SetSelectedQuest,
        selected = C_QuestLog.GetSelectedQuest,
        combat = InCombatLockdown,
        time = GetTime,
    }
    local now = 5000
    GetTime = function() return now end
    local party = { party1 = "Pata Blue", party2 = "Zed" }
    UnitName = function(unit) return unit == "player" and "Brouz" or party[unit] end
    IsInGroup = function() return true end
    IsInRaid = function() return false end
    GetNumSubgroupMembers = function() return 2 end
    local groupMembers = GetNumGroupMembers
    GetNumGroupMembers = function() return 3 end
    local said = {}
    C_ChatInfo = { SendAddonMessage = function(prefix, text) said[#said + 1] = prefix .. " " .. text end }
    local pushed, selection = {}, 77
    QuestLogPushQuest = function(index) pushed[#pushed + 1] = { index = index, selected = selection } end
    C_QuestLog.IsPushableQuest = function(q) return q ~= 9902 end
    C_QuestLog.GetLogIndexForQuestID = function(q) return q >= 9900 and q - 9897 or nil end
    C_QuestLog.SetSelectedQuest = function(q) selection = q end
    C_QuestLog.GetSelectedQuest = function() return selection end
    InCombatLockdown = function() return false end
    local function hear(text, sender) fire("CHAT_MSG_ADDON", "PWSYNC1", text, "PARTY", sender) end
    local fired = fire
    local function saidText(text)
        for _, m in ipairs(said) do
            if m == "PWSYNC1 " .. text then return true end
        end
        return false
    end
    runTimers()
    P.users, P.progress = {}, {}
    said = {}

    -- Nobody known to run the addon: asked on a roster change, and nothing shared.
    fired("GROUP_ROSTER_UPDATE")
    runTimers()
    assert(saidText("!?"), "who runs the addon is asked")
    assert(not P:Everyone() and not P:Uses("Pata Blue"))
    local shared, why = P:Share(9900)
    assert(not shared and why == "members", "not shared while a member does not run the addon: " .. tostring(why))

    -- One of two answered: still not everyone. Names are matched whatever the realm and the spaces.
    hear("!", "Pata Blue-Realm")
    assert(P:Uses("Pata Blue") and P:Uses("Pata") and not P:Everyone())
    -- A member asking says that it runs the addon, and is answered.
    said = {}
    hear("!?", "Zed-Realm")
    runTimers()
    assert(P:Everyone(), "everyone runs the addon")
    assert(saidText("!"), "a member who asks is answered")
    -- Our own message coming back (under our whole name on WoW Forever) is not a member's.
    assert(P.Own("Brouz") and P.Own("Brouz Red") and not P.Own("Pata Blue"))

    -- A quest taken: the party is told, and it is shared a moment later, the log's selection put back.
    said, pushed = {}, {}
    fired("QUEST_ACCEPTED", 9900)
    assert(saidText("A:9900"), "the party is told the quest was taken")
    assert(#pushed == 0, "not shared before the members could say they took it too")
    runTimers()
    assert(#pushed == 1 and pushed[1].index == 3 and pushed[1].selected == 9900, "the quest is shared")
    assert(selection == 77, "the log's selection is put back")
    assert(saidText("P:9900"), "the members are told it was shared")
    -- Classic Era and TBC pass the log's index first.
    pushed = {}
    fired("QUEST_ACCEPTED", 4, 9901)
    runTimers()
    assert(#pushed == 1 and pushed[1].index == 4, "the quest id is the second argument on Classic")

    -- A quest the game does not let share is not, and the party is not told it was.
    said, pushed = {}, {}
    fired("QUEST_ACCEPTED", 9902)
    runTimers()
    assert(#pushed == 0 and not saidText("P:9902"), "an unshareable quest is left alone")

    -- A quest a member shared with us is not shared back.
    pushed = {}
    hear("P:9903", "Zed")
    fired("QUEST_ACCEPTED", 9903)
    runTimers()
    assert(#pushed == 0, "not shared back")
    shared, why = P:Share(9903)
    assert(why == "offered", tostring(why))
    now = now + 400
    hear("A:9903", "Pata Blue")
    shared, why = P:Share(9903)
    assert(why == "have", "every member has it: " .. tostring(why))

    -- Members who took it at the same quest giver, or whose progress holds it, are not offered it.
    pushed = {}
    hear("A:9904", "Zed")
    P:Store("Pata Blue", 9904, { "0" })
    fired("QUEST_ACCEPTED", 9904)
    runTimers()
    assert(#pushed == 0, "everyone has the quest already")
    P:Forget("Pata Blue", 9904)
    shared = P:Share(9904)
    assert(shared and #pushed == 1, "shared when one member lacks it")

    -- In a fight: after it.
    pushed = {}
    InCombatLockdown = function() return true end
    shared, why = P:Share(9905)
    assert(not shared and why == "combat" and #pushed == 0)
    InCombatLockdown = function() return false end
    fired("PLAYER_REGEN_ENABLED")
    assert(#pushed == 1 and pushed[1].index == 8, "shared after the fight")

    -- A member without the addon: only when the setting does not ask for all.
    party.party2 = "Nob"
    pushed = {}
    fired("QUEST_ACCEPTED", 9906)
    runTimers()
    assert(#pushed == 0, "a member without the addon: not shared")
    FG:Save("questShareAll", false)
    fired("QUEST_ACCEPTED", 9906)
    runTimers()
    assert(#pushed == 1, "shared with any party when not asked for all")
    -- Turned off: nothing shared, the party still told the quest was taken.
    FG:Save("questShare", false)
    said, pushed = {}, {}
    fired("QUEST_ACCEPTED", 9907)
    runTimers()
    assert(#pushed == 0 and saidText("A:9907"), "turned off")
    shared, why = P:Share(9907)
    assert(why == "off")
    FG:Save("questShare", true)
    FG:Save("questShareAll", true)

    -- A raid, or no party: nothing, and who ran the addon is forgotten on leaving.
    IsInRaid = function() return true end
    shared, why = P:Share(9908)
    assert(why == "alone")
    IsInRaid = function() return false end
    IsInGroup = function() return false end
    GetNumSubgroupMembers = function() return 0 end
    fired("GROUP_ROSTER_UPDATE")
    local known = 0
    for _ in pairs(P.users) do
        known = known + 1
    end
    assert(known == 0, "forgotten on leaving the party")
    P:Say()

    IsInGroup, IsInRaid, GetNumSubgroupMembers, UnitName = saved.group, saved.raid, saved.members, saved.name
    C_ChatInfo, QuestLogPushQuest, InCombatLockdown, GetTime = saved.chat, saved.push, saved.combat, saved.time
    C_QuestLog.IsPushableQuest, C_QuestLog.GetLogIndexForQuestID = saved.pushable, saved.index
    C_QuestLog.SetSelectedQuest, C_QuestLog.GetSelectedQuest = saved.select, saved.selected
    P.progress = {}
    runTimers()
    GetNumGroupMembers = groupMembers
    print("share ok")
end
ShareTest()
ShareTest = nil

-- The danger alerts (Safety.lua) are for the open world: an elite target and low health warn
-- there, and neither does in instanced content. (In a function: the file has its 200 locals.)
SafetyTest = function()
    local saved = {
        UIErrorsFrame = UIErrorsFrame,
        IsInInstance = IsInInstance,
        UnitExists = UnitExists,
        UnitIsDead = UnitIsDead,
        UnitCanAttack = UnitCanAttack,
        UnitIsPlayer = UnitIsPlayer,
        UnitLevel = UnitLevel,
        UnitClassification = UnitClassification,
        UnitName = UnitName,
        UnitHealth = UnitHealth,
        UnitHealthMax = UnitHealthMax,
        UnitIsDeadOrGhost = UnitIsDeadOrGhost,
    }
    local said = {}
    UIErrorsFrame = { AddMessage = function(_, text) said[#said + 1] = text end }
    local inside, health = false, 100
    IsInInstance = function() return inside end
    UnitExists, UnitIsDead, UnitCanAttack =
        function() return true end, function() return false end, function() return true end
    UnitIsPlayer, UnitIsDeadOrGhost = function() return false end, function() return false end
    UnitLevel = function(unit) return unit == "player" and 20 or 22 end
    UnitClassification, UnitName = function() return "elite" end, function() return "Mogrosh Brute" end
    UnitHealth, UnitHealthMax = function() return health end, function() return 100 end
    local function Health(now)
        health = now
        fire("UNIT_HEALTH", "player")
    end

    fire("PLAYER_TARGET_CHANGED")
    assert(#said == 1 and said[1]:find("Mogrosh Brute", 1, true), "an elite target warns in the open world")
    Health(100) -- whatever the tests before left: not warned yet
    Health(20)
    assert(#said == 2 and said[2]:find("20", 1, true), "low health warns in the open world")
    Health(100)

    inside = true
    fire("PLAYER_TARGET_CHANGED")
    Health(20)
    assert(#said == 2, "no warning in instanced content: " .. tostring(said[3]))
    Health(100)

    inside = false
    fire("PLAYER_TARGET_CHANGED")
    Health(20)
    assert(#said == 4, "back in the open world, both warn again")
    Health(100)
    FG:Save("safetyAlerts", false)
    fire("PLAYER_TARGET_CHANGED")
    Health(20)
    assert(#said == 4, "nothing when the alerts are off")
    FG:Save("safetyAlerts", nil)
    Health(100)

    for name in pairs(saved) do
        _G[name] = saved[name]
    end
    for _, name in ipairs({ "UnitHealth", "UnitHealthMax", "UnitIsDeadOrGhost", "UIErrorsFrame" }) do
        if saved[name] == nil then _G[name] = nil end
    end
    print("danger alerts ok")
end
SafetyTest()
SafetyTest = nil

-- The toolstrip's buttons in the guide's card (Toolstrip.lua, "In the guide window"): in a row
-- under the header, beside the step they belong to, or both; none in minimal mode; held as they
-- are during a fight. (In a function: the file has its 200 locals.)
DockTest = function()
    local strip, Card = FG.Toolstrip, FG.Card
    local was = FG.Guide:State().route
    FG.Routes["dock-test"] = {
        race = 7,
        class = 8,
        faction = "Alliance",
        fromLevel = 1,
        toLevel = 60,
        time = 1,
        steps = {
            {
                k = "objective",
                t = "Kill kobolds",
                q = 7301,
                o = 1,
                e = "npc",
                id = 6,
                n = "Kobold Vermin",
                mobs = { "Kobold Vermin", "Kobold Worker" },
                lvl = 5,
            },
            { k = "turnin", t = "Turn in Kobold Camp", q = 7301, e = "npc", id = 197, n = "Marshal McBride", lvl = 5 },
        },
    }
    onQuest[7301] = true
    FG:Save("guideMode", "full")
    FG:Save("guideShown", true)
    useRoute("dock-test")
    local step = FG.Routes["dock-test"].steps[1]
    assert(#strip.actions == 2 and strip.actions[1].step == step, "two swords for the step: " .. #strip.actions)
    assert(#strip.Docked() == 0 and Card.places == nil, "none in the card unless asked")
    assert(strip.Docking(strip.actions) == nil, "and no room asked of the card")

    -- In a row under the header: every action, at the toolstrip's icon size.
    FG:Save("guideToolsTop", true)
    local shown = strip.Docked()
    assert(#shown == 2, "a row of them under the header: " .. #shown)
    assert(shown[1].action == strip.actions[1] and shown[2].action == strip.actions[2], "the same actions, in order")
    assert(shown[1]:GetAttribute("macrotext") == strip.actions[1].macro, "armed with the action's macro")
    local top = Card.places.top
    assert(top and top.size == 24 and top.x == 10, "at the icons' size, from the card's edge")
    assert(shown[1].place.x == 10 and shown[2].place.x == 38 and shown[2].place.y == top.y, "side by side")
    for _ in pairs(Card.places.rows) do
        error("none beside the steps")
    end
    -- A press aims as on the strip.
    shown[1].PreClick(shown[1])
    assert(type(shown[1].aimed) == "string" and strip.expect, "a press decides its macro")
    strip.expect = nil
    -- Larger icons than fit the card: as large as fit.
    FG:Save("toolstripIcon", 48)
    assert(Card.places.top.size == 48 and strip.Docked()[2].place.x == 62, "the size the toolstrip has")
    FG:Save("toolstripIcon", nil)

    -- Beside their step: after its icon on the left, the texts leaving them the room.
    local row = Card:Frame().rows[1]
    local nameAt, countAt
    row.name.SetPoint = function(_, point, x) nameAt = point == "TOPLEFT" and x or nameAt end
    row.count.SetPoint = function(_, point, x) countAt = point == "TOPRIGHT" and x or countAt end
    FG:Save("guideToolsTop", false)
    FG:Save("guideToolsSide", "left")
    shown = strip.Docked()
    local place = Card.places.rows[step]
    assert(#shown == 2 and Card.places.top == nil and place, "beside the step, no row at the top")
    assert(shown[1].place.x == 37 and shown[2].place.x == 59 and shown[1].place.size == 20, "after the step's icon")
    assert(shown[1].place.y == place.y and shown[2].place.y == place.y, "on the step's line")
    assert(nameAt == 37 + 44 and countAt == -10, "the name after them: " .. tostring(nameAt))
    FG:Save("guideToolsSide", "right")
    shown = strip.Docked()
    assert(shown[1].place.x == 270 and shown[2].place.x == 248, "from the card's right edge")
    assert(nameAt == 37 and countAt == -(10 + 44), "the count before them: " .. tostring(countAt))
    -- Both at once: the row and the step's own.
    FG:Save("guideToolsTop", true)
    assert(#strip.Docked() == 4, "in the row and beside the step: " .. #strip.Docked())

    -- During a fight nothing moves: the card keeps the room, the change comes when it ends.
    InCombatLockdown = function() return true end
    FG:Save("guideToolsTop", false)
    FG:Save("guideToolsSide", "off")
    assert(strip.pending and #strip.Docked() == 4, "held during the fight")
    assert(Card.places and Card.places.top and Card.places.rows[step], "the card keeps their room")
    InCombatLockdown = function() return false end
    fire("PLAYER_REGEN_ENABLED")
    assert(not strip.pending and #strip.Docked() == 0 and Card.places == nil, "gone when the fight ends")
    assert(nameAt == 37 and countAt == -10, "the texts back in their place")

    -- A step done during a fight: its buttons stay, shown done, and leave when the fight ends.
    FG:Save("guideToolsSide", "left")
    assert(#strip.Docked() == 2, "back beside the step")
    InCombatLockdown = function() return true end
    strip:SetSteps({})
    shown = strip.Docked()
    assert(#shown == 2 and strip.IsStale(shown[1]) and strip.IsStale(shown[2]), "done: held, shown done")
    InCombatLockdown = function() return false end
    fire("PLAYER_REGEN_ENABLED")
    assert(#strip.Docked() == 2 and not strip.IsStale(strip.Docked()[1]), "the guide's steps again after the fight")

    -- Not in minimal mode: the card is not shown.
    FG:Save("guideMode", "minimal")
    assert(#strip.Docked() == 0, "none in minimal mode")
    FG:Save("guideMode", "full")
    assert(#strip.Docked() == 2, "back with the card")

    FG:Save("guideToolsSide", nil)
    FG:Save("guideToolsTop", nil)
    FG:Save("guideMode", nil)
    FG:Save("guideShown", nil)
    assert(#strip.Docked() == 0, "none once the settings are back")
    row.name.SetPoint, row.count.SetPoint = nil, nil
    onQuest[7301] = nil
    FG.Routes["dock-test"] = nil
    if was and FG.Routes[was] then useRoute(was) end
    print("guide window tools ok")
end
DockTest()
DockTest = nil

-- The journey to a place that is more than a walk away: the flight paths known, the boats and
-- zeppelins, the hearthstone, the walks counted as the ground has them; then the guide's pathing
-- leading to its next stop. (In a function: the file has its 200 locals.)
JourneyTest = function()
    local Journey, Pathing, Walker = FG.Journey, FG.Pathing, FG.Walker
    local data = FG.TravelData
    assert(#data.links > 10 and data.nodes[23] and #data.flights > 100 and #data.inns > 20, "the travel data")
    local function said(plan) return plan and Journey.Text(plan) or "none" end
    local flights = {}
    for _, id in ipairs({ 22, 23, 25, 40, 42, 77, 80 }) do
        flights[id] = true
    end
    -- Orgrimmar to Hamur in the Riverglades, on the other continent.
    local org = { continent = 1, north = 1600, west = -4400 }
    local hamur = { continent = 0, north = -7170, west = -5153 }
    local who = { faction = "H", speed = 11.2, flights = flights }
    local plan = Journey.Plan(org, hamur, who)
    assert(
        said(plan) == "Fly to Gadgetzan, Tanaris > Boat Steamwheedle Port - Powderfuse Port > walk",
        "by the flight known and the boat: " .. said(plan)
    )
    local fly, boat = plan.stops[1], plan.stops[2]
    assert(
        fly.kind == "fly" and fly.continent == 1 and math.abs(fly.north - 1678) < 1,
        "from Orgrimmar's flight master"
    )
    assert(fly.to.continent == 1 and math.abs(fly.to.north + 7049) < 1, "to Gadgetzan's")
    assert(boat.kind == "link" and boat.continent == 1 and boat.to.continent == 0, "the boat across")
    assert(#plan.walks == 3 and plan.seconds > 600 and plan.seconds < 1500, "its walks and its time: " .. plan.seconds)
    -- No flight known: the zeppelin, then the long walk.
    plan = Journey.Plan(org, hamur, { faction = "H", speed = 11.2, flights = {} })
    assert(said(plan) == "Zeppelin Orgrimmar - Grom'gol > walk", "without flights: " .. said(plan))
    -- The hearthstone bound next to the place; not when it is far from ready.
    who.hearth = { continent = 0, north = -7924, west = -4783, name = "Rog'mar", wait = 0 }
    plan = Journey.Plan(org, hamur, who)
    assert(said(plan) == "Use your hearthstone (Rog'mar) > walk", "the hearthstone: " .. said(plan))
    assert(plan.stops[1].kind == "hearth" and plan.stops[1].north == nil, "done where the character stands")
    who.hearth.wait = 60
    assert(Journey.Plan(org, hamur, who).stops[1].text:find("in 60 s", 1, true), "ready soon: waited for")
    who.hearth.wait = 900
    assert(Journey.Plan(org, hamur, who).stops[1].kind == "fly", "far from ready: another way")
    who.hearth = nil
    -- The other faction's zeppelins and flight points are not taken; no way across is none.
    plan = Journey.Plan(
        org,
        { continent = 0, north = 1600, west = 240 },
        { faction = "A", speed = 7, flights = flights }
    )
    assert(said(plan):find("Zeppelin") == nil and said(plan):find("Fly to") == nil, "not the Horde's: " .. said(plan))
    assert(Journey.Plan(org, { continent = 530, north = 0, west = 0 }, who) == nil, "nothing leads there")
    -- A link a quest opens: only once it is taken.
    local isle = { continent = 2991, north = 1990, west = 900 }
    local mulgore = { continent = 1, north = -700, west = 400 }
    assert(Journey.Plan(isle, mulgore, who) == nil, "closed without its quest")
    who.quest = function(id) return id == 95349 end
    assert(said(Journey.Plan(isle, mulgore, who)) == "Zephras Isle - Mulgore > walk", "open with it")
    who.quest = nil
    -- A short walk is a walk. Counted as the ground has it: long, the flight is taken instead;
    -- not walkable, another way or none.
    local razor = { continent = 1, north = 300, west = -4700, key = "razor" }
    plan = Journey.Plan(org, razor, who)
    assert(plan and #plan.stops == 0 and #plan.walks == 1, "a walk: " .. said(plan))
    local taurajo = { continent = 1, north = -2300, west = -1900, key = "taurajo" }
    who.flights = { [23] = true, [25] = true }
    plan = Journey.Plan(org, taurajo, who)
    assert(said(plan) == "Fly to Crossroads, The Barrens > walk", "to the closest point known: " .. said(plan))
    who.measured = { ["start>taurajo"] = { blocked = true } }
    assert(said(Journey.Plan(org, razor, who)) == "walk", "what is known of another walk does not count")
    who.measured = { ["start>razor"] = { yards = 30000 } }
    plan = Journey.Plan(org, razor, who)
    assert(plan.stops[1] and plan.stops[1].kind == "fly", "a walk the ground makes long: a flight instead")
    who.measured = { ["start>razor"] = { blocked = true } }
    plan = Journey.Plan(org, razor, who)
    assert(plan and plan.stops[1] and plan.stops[1].kind == "fly", "no way on foot from here: by a flight")
    local far = { continent = 530, north = 0, west = 0 }
    who.measured = { ["start>there"] = { blocked = true } }
    assert(
        Journey.Plan(far, { continent = 530, north = 90, west = 0, key = "there" }, who) == nil,
        "and none without one"
    )
    who.measured = nil
    -- The stop being gone to is kept against one hardly faster.
    who.flights = flights
    local between = { continent = 1, north = -3900, west = -1700, key = "between" }
    plan = Journey.Plan(org, between, who)
    local first = plan.stops[1].to.name
    who.keep = plan.stops[1].key
    assert(Journey.Plan(org, between, who).stops[1].to.name == first, "the same stop, kept")
    who.keep = nil

    -- The guide's pathing. The tests' world is the map's fractions times 1000 on continent 0: the
    -- place there, the character in Orgrimmar (continent 1, the real ground).
    local faction, bound, count, taxi = UnitFactionGroup, GetBindLocation, GetItemCount, UnitOnTaxi
    UnitFactionGroup = function() return "Horde" end
    GetBindLocation = function() return nil end
    local clock, now = GetTime, 9000
    GetTime = function() return now end
    local printed = {}
    local print0 = FG.Print
    FG.Print = function(_, fmt, ...) printed[#printed + 1] = string.format(fmt, ...) end
    -- The guide is drawn again when the hearthstone is told: counted, its own place left out.
    local refresh, drawn = FG.Guide.Refresh, 0
    FG.Guide.Refresh = function() drawn = drawn + 1 end
    ShortestPathForever = nil
    FG:Save("spfLink", nil)
    FG:Save("pathMode", "on")
    Journey:Reset()
    local place = { m = 1426, x = 40, y = 71.2 }
    Pathing:SetTarget(place, place, { title = "The place", kind = "objective" })
    local n, w = Pathing:Aim(1, 1600, -4400)
    local stop = Pathing:Stop()
    assert(stop and stop.text == "Zeppelin Orgrimmar - Undercity", "the zeppelin to the place's continent")
    assert(n and math.abs(n - stop.north) < 1 and math.abs(w - stop.west) < 1, "the way leads to its tower")
    assert(#printed == 1 and printed[1]:find("way: Zeppelin Orgrimmar - Undercity > walk", 1, true), "said once")
    local left = Pathing:Remaining(1, 1600, -4400)
    assert(left and math.abs(left[#left][1] - stop.north) < 1, "drawn to the stop")
    -- The way to it is looked for on the ground; the journey stays, said once.
    Walker:Finish()
    now = now + 1
    Pathing:Aim(1, 1600, -4400)
    assert(
        Pathing:Stop() and Pathing:Stop().text:find("Zeppelin Orgrimmar", 1, true),
        "kept once the ground has answered"
    )
    now = now + 10
    Pathing:Aim(1, 1590, -4410)
    assert(#printed == 1, "not said again: " .. #printed)
    -- Off the zeppelin, on the place's continent: a walk again, to the place.
    now = now + 10
    Pathing:Aim(0, 420, 700)
    assert(Pathing:Stop() == nil, "arrived on its continent: no stop left")
    left = Pathing:Remaining(0, 420, 700)
    assert(left and math.abs(left[#left][1] - 400) < 0.01 and math.abs(left[#left][2] - 712) < 0.01, "to the place")
    -- The hearthstone bound on the place's continent, known by its inn's name.
    GetBindLocation = function() return "Undercity" end
    GetItemCount = function(id) return id == 6948 and 1 or 0 end
    local hearth = Journey.Hearth()
    assert(hearth and hearth.continent == 0 and hearth.name == "Undercity" and hearth.wait == 0, "the inn of that name")
    local drawnBefore = drawn
    now = now + 10
    n = Pathing:Aim(1, 1600, -4400)
    stop = Pathing:Stop()
    assert(stop and stop.kind == "hearth" and n == nil, "the hearthstone: nowhere to go to")
    assert(Pathing:Remaining(1, 1600, -4400) == nil, "and nothing drawn")
    -- The guide says so on the step gone to, with what it saves, and the toolstrip offers it.
    local home = Pathing:Hearth()
    assert(home and home.to.name == "Undercity" and home.saves and home.saves > 60, "the hearthstone, told")
    assert(Pathing:HearthText():find("Undercity", 1, true) and Pathing:HearthText():find("%d+ min"), "what it saves")
    local offered = FG.Toolstrip.Actions({})
    assert(#offered == 1 and offered[1].kind == "item" and offered[1].link:find("6948", 1, true), "its button")
    assert(drawn == drawnBefore + 1, "the guide drawn again with it: " .. drawn - drawnBefore)
    -- While Shortest Path Forever guides: its way stays, the hearthstone is still told (once).
    local sentTo
    ShortestPathForever = {
        API = {
            NavigateRoute = function(_, stops)
                sentTo = stops[1]
                return true
            end,
            CurrentStop = function() return sentTo end,
            Cancel = function() sentTo = nil end,
        },
    }
    FG:Save("pathMode", nil)
    local other = { m = 1426, x = 41, y = 71.2 }
    Pathing:SetTarget(other, other, { title = "The place", kind = "objective" })
    assert(Pathing:Guiding() and Pathing:Hearth() == nil, "it guides; nothing told before the plan")
    local before = #printed
    now = now + 10
    Pathing:Aim(1, 1600, -4400)
    assert(Pathing:Stop() == nil, "its journey, not ours")
    home = Pathing:Hearth()
    assert(home and home.to.name == "Undercity", "the hearthstone told while it guides")
    assert(#printed == before + 1 and printed[#printed]:find("hearthstone", 1, true), "said in the chat")
    now = now + 10
    Pathing:Aim(1, 1600, -4400)
    assert(#printed == before + 1, "once")
    -- Not ready for long: not told, no button.
    local cooldown = GetItemCooldown
    local container = C_Container
    C_Container = nil
    GetItemCooldown = function() return now - 10, 3600 end
    now = now + 10
    Pathing:Aim(1, 1600, -4400)
    assert(Pathing:Hearth() == nil and #FG.Toolstrip.Actions({}) == 0, "on a long cooldown: not told")
    GetItemCooldown, C_Container = cooldown, container
    Pathing:SetTarget(nil)
    ShortestPathForever = nil
    FG:Save("pathMode", "on")
    Pathing:SetTarget(place, place, { title = "The place", kind = "objective" })
    now = now + 10
    Pathing:Aim(1, 1600, -4400)
    -- In the air: nothing to go to either. Turned off: no journey.
    GetItemCount = function() return 0 end
    assert(Journey.Hearth() == nil, "no hearthstone, none")
    UnitOnTaxi = function() return true end
    now = now + 10
    assert(Pathing:Aim(1, 1600, -4400) == nil and Pathing:Stop() == nil, "on a flight: no stop")
    UnitOnTaxi = taxi
    now = now + 10
    Pathing:Aim(1, 1600, -4400)
    assert(Pathing:Stop() and Pathing:Stop().kind == "link", "landed: the journey again")
    -- A flight of the journey: the flight map's arrow goes over where it flies to, as for a fly
    -- step of the guide.
    local profile = PathwrightDB.profiles[FG:CharacterKey()]
    local known = profile.flights
    profile.flights = { [10] = true, [11] = true, [13] = true, [20] = true, [21] = true }
    Journey:Reset()
    now = now + 10
    Pathing:Aim(0, -6630, -2180)
    stop = Pathing:Stop()
    assert(stop and stop.kind == "fly" and stop.to.id and stop.text:find("Fly to", 1, true), "a flight from Kargath")
    local wanted = FG.Taxi.Wanted()
    assert(wanted and wanted.k == "fly" and wanted.id == stop.to.id, "the flight map's arrow: the journey's flight")
    assert(wanted.n == stop.to.name and FG.Taxi.Wanted() == wanted, "by its name too, the same while it lasts")
    profile.flights = known
    Journey:Reset()
    now = now + 10
    Pathing:Aim(1, 1600, -4400)
    assert(FG.Taxi.Wanted() == nil, "no flight asked once the journey has none")
    FG:Save("pathJourney", false)
    Pathing:SetTarget(place, place, { title = "The place", kind = "objective" })
    now = now + 10
    assert(Pathing:Aim(1, 1600, -4400) == nil and Pathing:Stop() == nil, "turned off: none")
    FG:Save("pathJourney", nil)
    -- Where the hearthstone takes the character is kept under the name it has.
    GetBindLocation = function() return "Some Camp" end
    GetItemCount = function(id) return id == 6948 and 1 or 0 end
    assert(Journey.Hearth() == nil, "a place not known")
    fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 8690)
    Pathing:SetTarget(place, place, { title = "The place", kind = "objective" })
    now = now + 10
    Pathing:Aim(0, 3000, 3000)
    hearth = Journey.Hearth()
    assert(hearth and hearth.continent == 0 and hearth.north == 3000, "learned on arrival")
    -- During an escort of the guide the hearthstone is not offered: it would abandon the escort.
    -- The real escort lookup (the game's list, which the built-in guides rely on); only the log is stubbed.
    local realLog, realData = C_QuestLog, FG.StatsData
    FG.StatsData = nil
    assert(loadfile("addon/Pathwright_Guide/StatsData.lua"))("Pathwright_Guide", {})
    local entry, failed = { questID = 1560 }, false
    C_QuestLog = {
        GetNumQuestLogEntries = function() return entry and 1 or 0 end,
        GetInfo = function() return entry end,
        IsFailed = function() return failed end,
    }
    assert(FG.Stats.IsEscort(1560), "Tooga's Quest is a known escort")
    assert(not FG.Guide:IsEscort(1560), "the built-in guide carries no escort flag")
    assert(Journey.Hearth() == nil, "escorting: no hearthstone")
    entry = { questID = 1560, isComplete = true }
    assert(Journey.Hearth() ~= nil, "escort complete: the hearthstone again")
    entry, failed = { questID = 1560 }, true
    assert(Journey.Hearth() ~= nil, "escort failed: the hearthstone again")
    entry, failed = nil, false
    assert(Journey.Hearth() ~= nil, "escort abandoned: the hearthstone again")
    -- Classic Era and TBC: C_QuestLog has no GetInfo, IsComplete or IsFailed; the log is read through
    -- GetQuestLogTitle, whose entries carry a state (1 complete, -1 failed) and no isComplete.
    local g1, g2, g3 = GetNumQuestLogEntries, GetQuestLogTitle, GetQuestLogIndexByID
    local state, present = nil, true
    C_QuestLog = {}
    GetNumQuestLogEntries = function() return present and 1 or 0 end
    GetQuestLogTitle = function(i)
        if i == 1 and present then return "Tooga's Quest", 20, nil, false, false, state, nil, 1560 end
    end
    GetQuestLogIndexByID = function(id) return id == 1560 and present and 1 or 0 end
    assert(Journey.Hearth() == nil, "classic escorting: no hearthstone")
    state = 1
    assert(Journey.Hearth() ~= nil, "classic escort complete: the hearthstone again")
    state = -1
    assert(Journey.Hearth() ~= nil, "classic escort failed: the hearthstone again")
    state, present = nil, false
    assert(Journey.Hearth() ~= nil, "classic escort abandoned: the hearthstone again")
    GetNumQuestLogEntries, GetQuestLogTitle, GetQuestLogIndexByID = g1, g2, g3
    C_QuestLog, FG.StatsData = realLog, realData

    UnitFactionGroup, GetBindLocation, GetItemCount, GetTime = faction, bound, count, clock
    FG.Print = print0
    FG.Guide.Refresh = refresh
    FG:Save("pathMode", nil)
    Journey:Reset()
    Pathing:SetTarget(nil)
    print("journey ok")
end
JourneyTest()
JourneyTest = nil

-- Waiting for the party on objectives (the "partyWait" setting): an objective we finished holds the
-- guide while a member running the addon has the quest and has not finished it; a member heard
-- through Questie only, an accept step, a step passed by hand and the setting off hold nothing.
function PartyWaitTest()
    local P = FG.Party
    local saved, users = P.progress, P.users
    local objectives, isOn, titleOf = C_QuestLog.GetQuestObjectives, C_QuestLog.IsOnQuest, C_QuestLog.GetTitleForQuestID
    local realParty, realGroup, realRaid, realAmb = UnitInParty, IsInGroup, IsInRaid, Ambiguate
    local realChat, realConnected = C_ChatInfo, UnitIsConnected
    local log = {
        [8811] = { { text = "Wolf Pelt: 8/8", numFulfilled = 8, numRequired = 8, finished = true } },
        [8813] = { { text = "Boar Tusk: 4/4", numFulfilled = 4, numRequired = 4, finished = true } },
    }
    C_QuestLog.GetQuestObjectives = function(q) return log[q] or objectives(q) end
    C_QuestLog.IsOnQuest = function(q) return log[q] ~= nil or isOn(q) end
    C_QuestLog.GetTitleForQuestID = function(q) return log[q] and ("Wait Quest " .. q) or titleOf(q) end
    UnitInParty = function(name) return name == "Amy" or name == "Questy" end
    IsInGroup, IsInRaid = function() return true end, function() return false end
    Ambiguate = function(n) return (n:gsub("%-.*", "")) end
    C_ChatInfo = { SendAddonMessage = function() end }
    local online = true
    UnitIsConnected = function() return online end
    FG.Routes["partywait-test"] = {
        race = 7,
        class = 8,
        faction = "Alliance",
        fromLevel = 1,
        toLevel = 60,
        time = 1,
        steps = {
            {
                k = "objective",
                t = "Wolf Pelt x8",
                q = 8811,
                o = 1,
                n = "Wolf Pelt",
                m = 1426,
                x = 10,
                y = 10,
                lvl = 1,
            },
            { k = "accept", t = "Accept", q = 8812, n = "Giver", m = 1426, x = 60, y = 60, lvl = 1 },
            {
                k = "objective",
                t = "Boar Tusk x4",
                q = 8813,
                o = 1,
                n = "Boar Tusk",
                m = 1426,
                x = 80,
                y = 80,
                lvl = 1,
            },
            { k = "grind", t = "Grind", lvl = 60 },
        },
    }
    local function at() return FG.Guide:CurrentStep() end
    -- On step `n`, its objective (quest `q`) just finished: as when the last of it is looted.
    local function finish(n, q)
        local o = log[q][1]
        o.finished, o.numFulfilled = false, 0
        FG.Guide:Go(n)
        o.finished, o.numFulfilled = true, o.numRequired
        FG.Guide:Advance()
    end
    local function chip()
        for _, v in ipairs(FG.Guide.view.tasks) do
            for _, c in ipairs(v.chips or {}) do
                if c.color == "orange" and c.text:find("Amy", 1, true) then return v end
            end
        end
    end
    P.progress, P.users = {}, {}
    -- Amy runs the addon and is 5/8 on our finished objective.
    fire("CHAT_MSG_ADDON", "PWSYNC1", "!", "PARTY", "Amy-Realm")
    fire("CHAT_MSG_ADDON", "PWSYNC1", "8811:5", "PARTY", "Amy-Realm")
    assert(P:Uses("Amy"), "Amy was heard running the addon")
    -- Off (the default): our finished objective is passed.
    assert(FG:Get("partyWait") == false, "off by default")
    assert(#P:Behind(8811, 1, 8) == 0, "nobody holds with the setting off")
    useRoute("partywait-test")
    finish(1, 8811)
    assert(at() == 2, "off: the finished objective is passed, step " .. at())
    -- On: the guide stays on it, and says for whom.
    FG:Save("partyWait", true)
    assert(P:Behind(8811, 1, 8)[1] == "Amy", "Amy is behind on the objective")
    finish(1, 8811)
    assert(at() == 1, "on: the guide waits on the finished objective, step " .. at())
    local v = chip()
    assert(v and v.step.q == 8811, "the finished objective says it waits for Amy")
    -- Its row stays a task to do: the party's progress is drawn (not on a done row), and the
    -- toolstrip keeps the step for its target buttons.
    assert(not v.done, "the row waiting for the party is not greyed as done")
    assert(v.party and v.party[1].name == "Amy" and v.party[1].have == 5, "it keeps the party line: Amy (5/8)")
    assert(v.have == 8 and v.need == 8, "with our own count, 8/8")
    local kept = false
    for _, s in ipairs(FG.Toolstrip.steps or {}) do
        if s.q == 8811 then kept = true end
    end
    assert(kept, "the toolstrip keeps the step waiting for the party")
    -- Offline, in a raid, or the progress sync off: nobody is waited for.
    online = false
    assert(#P:Behind(8811, 1, 8) == 0, "a member offline holds nobody")
    online = true
    IsInRaid = function() return true end
    assert(#P:Behind(8811, 1, 8) == 0, "nobody waits in a raid")
    IsInRaid = function() return false end
    FG:Save("partySync", false)
    assert(#P:Behind(8811, 1, 8) == 0, "nobody waits with the progress sync off")
    FG:Save("partySync", nil)
    -- Amy's count moves: still waiting; she finishes: the guide moves on by itself.
    fire("CHAT_MSG_ADDON", "PWSYNC1", "8811:7", "PARTY", "Amy-Realm")
    assert(at() == 1, "7/8: still waiting")
    fire("CHAT_MSG_ADDON", "PWSYNC1", "8811:x", "PARTY", "Amy-Realm")
    assert(at() == 2, "Amy finished: the guide moved on, step " .. at())
    assert(not chip(), "and nothing waits any more")
    -- An accept step waits for nobody, whatever the party's log says.
    P:Store("Amy", 8812, { "0" })
    onQuest[8812] = true
    FG.Guide:Advance()
    assert(at() == 3 or at() == 4, "the accept is passed without Amy, step " .. at())
    -- A member heard through Questie only holds nothing.
    P.progress = {}
    P:Store("Questy", 8813, { "1" })
    assert(#P:Behind(8813, 1, 4) == 0, "a member without the addon holds nobody")
    -- Amy is behind on the next objective: held, until we mark the step done by hand.
    P:Store("Amy", 8813, { "1" })
    finish(3, 8813)
    assert(at() == 3 and chip(), "held on the next objective")
    FG.Guide:SkipCurrent()
    FG.Guide:Advance()
    assert(at() == 4, "marked done by hand: on without Amy, step " .. at())
    FG.Guide:UndoLastMark()
    -- Amy handed the quest in (it left her log): nothing to wait for.
    finish(3, 8813)
    assert(at() == 3, "held again once unmarked")
    P:Forget("Amy", 8813)
    FG.Guide:Advance()
    assert(at() == 4, "the quest left Amy's log: the guide moved on")
    -- Turning the setting off lets a held step go.
    P:Store("Amy", 8813, { "1" })
    finish(3, 8813)
    assert(at() == 3, "held")
    FG:Save("partyWait", nil)
    assert(at() == 4, "the setting turned off: the guide moved on")
    C_QuestLog.GetQuestObjectives, C_QuestLog.IsOnQuest, C_QuestLog.GetTitleForQuestID = objectives, isOn, titleOf
    UnitInParty, IsInGroup, IsInRaid, Ambiguate, C_ChatInfo = realParty, realGroup, realRaid, realAmb, realChat
    UnitIsConnected = realConnected
    P.progress, P.users = saved, users
    onQuest[8812] = nil
    FG.Routes["partywait-test"] = nil
    useRoute("skip-test")
    print("party wait ok")
end
PartyWaitTest()
PartyWaitTest = nil
-- The blocks below each run once as `FG.testBlock = (function() ... end)()`: an assignment, not a
-- call starting with a parenthesis, so the formatter keeps the comment above each on its own line
-- (a local would count against the file's 200 locals).
-- Imported routes may omit the current planned level, even when a later step has one.
FG.testBlock = (function()
    local function route(current, upcoming)
        return {
            steps = {
                { k = "accept", t = "First", q = 991001, m = 1426, x = 10, y = 10, lvl = current },
                { k = "accept", t = "Second", q = 991002, m = 1426, x = 90, y = 90, lvl = upcoming },
            },
        }
    end
    local view
    local render = FG.Card.Render
    FG.Card.Render = function(self, v)
        view = v
        return render(self, v)
    end
    FG:Set("guideMode", "full")
    FG.Routes["unknown-plan"] = route(nil, nil)
    FG.Routes["mixed-plan"] = route(nil, playerLevel + 1)
    FG.Routes["numeric-plan"] = route(playerLevel, playerLevel + 1)
    local card = FG.Card:Frame()
    local function hover(over)
        card.wait = 0
        card.IsMouseOver = function() return over end
        card:OnUpdate(1)
    end
    local function choose(name)
        useRoute(name)
        assert(char.guide.route == name and char.guide.step == 1, "first synthetic step is active")
    end
    hover(false)
    choose("numeric-plan")
    assert(card.planned._shown and card.planned:GetText() ~= "", "numeric plan shown")
    assert(view.next[1].marker == playerLevel + 1, "numeric next-level marker kept")
    choose("mixed-plan")
    -- A current step without a plan: later levels are marked against the character's own level
    -- (commit aefd22b), using the later step's own planned level, never an invented one.
    assert(
        view.next[1] and view.next[1].marker == playerLevel + 1,
        "later planned level marked against the character's"
    )
    assert(view.next[2] and view.next[2].index == 2, "upcoming step follows its marker")
    assert(not card.planned._shown and card.planned:GetText() == "", "mixed route hides an absent current plan")
    choose("unknown-plan")
    assert(not card.planned._shown and card.planned:GetText() == "", "missing plan hidden and cleared")
    for _, v in ipairs(view.next) do
        assert(not v.marker, "no level marker invented for steps without a level")
    end
    assert(card.level:GetText():find(FG.Skin.Hex("text"), 1, true) == 1, "actual level neutral")
    hover(true)
    hover(false)
    assert(not card.planned._shown, "hover exit must not show a missing plan")
    hover(true)
    choose("numeric-plan")
    assert(not card.planned._shown, "numeric plan remains hidden while hovered")
    hover(false)
    assert(card.planned._shown and card.planned:GetText() ~= "", "hover exit restores numeric plan")
    assert(card.level:GetText():find(FG.Skin.Hex("green"), 1, true) == 1, "numeric color restored")
    FG.Card.Render = render
    print("optional planned level ok")
end)()

-- A flight path learned before its step is the current one still counts when the step comes up.
FG.testBlock = (function()
    FG.Routes["early-flight-test"] = {
        steps = {
            { k = "accept", t = "Before", q = 991101, m = 1426, x = 60, y = 60 },
            { k = "flight_master", t = "Get the flight path", e = "npc", id = 995, m = 1426, x = 50, y = 50 },
            { k = "flight_master", t = "Another master's path", e = "npc", id = 996, m = 1426, x = 50, y = 50 },
            { k = "flight_master", t = "A path with no place" },
        },
    }
    useRoute("early-flight-test")
    local steps = FG.Routes["early-flight-test"].steps
    assert(char.guide.step == 1 and not FG.Guide:IsDone(steps[2], 2), "flight step not done yet")
    local realGUID = UnitGUID
    UnitGUID = function(unit)
        if unit == "npc" then return "Creature-0-1-2-3-995-00A" end
        return realGUID(unit)
    end
    fire("TAXIMAP_OPENED")
    UnitGUID = realGUID
    assert(FG.Guide:IsDone(steps[2], 2), "flight master talked to before its step: step done")
    assert(not FG.Guide:IsDone(steps[3], 3), "another flight master's step is not done")
    assert(not FG.Guide:IsDone(steps[4], 4), "a later step with no data is not done")

    -- The current step with no data is still taken to be this flight master; an unreadable
    -- NPC does not mark a later step that names one.
    FG.Routes["current-flight-test"] = {
        steps = {
            { k = "flight_master", t = "Get the flight path" },
            { k = "flight_master", t = "Later path", e = "npc", id = 997 },
        },
    }
    useRoute("current-flight-test")
    local now = FG.Routes["current-flight-test"].steps
    local readableGUID = UnitGUID
    UnitGUID = function(unit)
        if unit == "npc" then return nil end
        return readableGUID(unit)
    end
    fire("TAXIMAP_OPENED")
    UnitGUID = readableGUID
    assert(FG.Guide:IsDone(now[1], 1), "current step with no data is marked")
    assert(not FG.Guide:IsDone(now[2], 2), "later npc step is not marked when the npc is unread")
    print("early flight path ok")
end)()

-- Visits with nothing to do are passed: a flight path known already, a class trainer seen at this
-- level with nothing left to learn, a merchant while the bags are half empty.
FG.testBlock = (function()
    FG.Routes["errand-test"] = {
        steps = {
            { k = "flight_master", t = "Get the flight path", e = "npc", id = 991, m = 1426, x = 50, y = 50 },
            { k = "train", t = "Train", e = "npc", id = 992, m = 1426, x = 50, y = 50 },
            { k = "sell", t = "Sell your loot", e = "npc", id = 993, m = 1426, x = 50, y = 50 },
            { k = "accept", t = "After", q = 991003, m = 1426, x = 60, y = 60 },
        },
    }
    local profile = PathwrightDB.profiles[FG:CharacterKey()]
    local flights, wasTrained, container = profile.flights, profile.trained, C_Container
    local services, numServices, serviceInfo = {}, GetNumTrainerServices, GetTrainerServiceInfo
    local free = 0
    profile.flights, profile.trained = {}, nil
    C_Container = {
        GetContainerNumSlots = function(bag) return bag == 0 and 16 or 0 end,
        GetContainerNumFreeSlots = function(bag) return bag == 0 and free or 0 end,
    }
    GetNumTrainerServices = function() return #services end
    GetTrainerServiceInfo = function(i) return "Spell " .. i, "Rank 1", services[i] end
    useRoute("errand-test")
    local steps = FG.Routes["errand-test"].steps
    local function done(i) return FG.Guide:IsDone(steps[i], i) end
    assert(char.guide.step == 1 and not done(1) and not done(2) and not done(3), "all three visits wanted")

    -- The flight point of the travel data that stands at the step, once the character knows it.
    FG.TravelData.nodes[99001] = { "Far Test", 0, 5000, 5000 }
    FG.TravelData.nodes[99002] = { "Near Test", 0, 500, 560 }
    profile.flights[99001] = true
    assert(not done(1), "another flight path known says nothing")
    profile.flights[99002] = true
    local isDone, passed = done(1)
    assert(isDone and passed, "flight path known already: passed")

    -- A trainer with a spell left (not enough money) is still wanted; with none left, not at
    -- this level any more, and again at the next.
    services = { "used", "available", "unavailable" }
    fire("TRAINER_SHOW")
    assert(profile.trained.left == 1 and profile.trained.level == playerLevel, "trainer seen, one spell left")
    char.guide.marks = {}
    assert(not done(2), "a spell left to learn: the trainer is still wanted")
    services = { "used", "used", "unavailable" }
    fire("TRAINER_UPDATE")
    isDone, passed = done(2)
    assert(isDone and passed, "nothing left to learn at this level: passed")
    playerLevel = playerLevel + 1
    assert(not done(2), "a level later the trainer is wanted again")
    playerLevel = playerLevel - 1

    -- The merchant: only with the bags half empty.
    free = 7
    assert(not done(3), "bags filling: the merchant is wanted")
    free = 8
    isDone, passed = done(3)
    assert(isDone and passed, "bags half empty: passed")
    FG.Guide:Resync()
    assert(char.guide.step == 4, "the guide moves past the three, step " .. char.guide.step)

    FG.TravelData.nodes[99001], FG.TravelData.nodes[99002] = nil, nil
    profile.flights, profile.trained, C_Container = flights, wasTrained, container
    GetNumTrainerServices, GetTrainerServiceInfo = numServices, serviceInfo
    FG.Routes["errand-test"] = nil
    useRoute(nil)
    print("errands with nothing to do ok")
end)()

-- Report Back to Fizzlebub (1122): Kravel offers it after either drinks quest, so the built step
-- carries exactly the group 1120 and 1121 (not the Fool's Stout, 1119, handed in just before).
FG.testBlock = (function()
    local def
    local register = FG.Builtin.Register
    FG.Builtin.Register = function(d) def = d end
    assert(loadfile("addon/Pathwright_Guide/Builtin/TanarisDustwallowMarsh4748.lua"))()
    FG.Builtin.Register = register
    local found
    for _, s in ipairs(def.steps) do
        if s.k == "accept" and s.q == 1122 then found = s end
    end
    assert(found and found.pre == nil and found.pa, "an any-of group, no single requirement")
    local has = {}
    for _, q in ipairs(found.pa) do
        has[q] = true
    end
    assert(#found.pa == 2 and has[1120] and has[1121] and not has[1119], "exactly 1120 or 1121")
    print("report back to fizzlebub built group ok")
end)()

-- The same shape as the Tanaris step: a quest handed in just before (like the Fool's Stout) that is
-- not in the group, the accept of the planned alternative passed, and the other alternative
-- planned by no guide. The step is passed until either alternative is done.
FG.testBlock = (function()
    FG.Builtin.Register({
        name = "drinks-test",
        variants = { { race = 7, class = 8, faction = "Alliance" } },
        steps = {
            { k = "accept", t = "Accept Stout", q = 6120, lvl = 21 },
            { k = "turnin", t = "Turn in Stout", q = 6120, lvl = 21 },
            { k = "accept", t = "Accept Gnomes", q = 6121, pre = { 6120 }, lvl = 21 },
            { k = "accept", t = "Accept Report", q = 6123, pa = { 6121, 6122 }, lvl = 21 },
            { k = "grind", t = "Grind", lvl = 60 },
        },
    })
    FG.Import:Apply()
    completed[6120] = true
    useRoute("drinks-test")
    FG.Guide:ToggleSkip(3)
    FG.Guide:Resync()
    assert(char.guide.step == 5, "stout done, gnomes passed, none done: the report is passed, step " .. char.guide.step)
    completed[6121] = true
    FG.Guide:Resync()
    assert(char.guide.step == 4, "the planned alternative done: the report is shown, step " .. char.guide.step)
    completed[6121] = nil
    completed[6122] = true
    FG.Guide:Resync()
    assert(char.guide.step == 4, "the other alternative done: the report is shown, step " .. char.guide.step)
    completed[6122] = nil
    FG.Guide:Resync()
    assert(char.guide.step == 5, "cleared again: passed, step " .. char.guide.step)
    FG.Guide:ToggleSkip(3)
    completed[6120] = nil
    FG.Guide:CloseTab("drinks-test")
    useRoute(nil)
    print("report back after either drinks quest ok")
end)()

-- The Super Egg-O-Matic is taken and handed in at the Egg-O-Matic in Gadgetzan (47-48) by a player
-- who carries a Hippogryph Egg from Feralas: the egg does not start it, so no other guide accepts it.
FG.testBlock = (function()
    local function load(file)
        local def
        local register = FG.Builtin.Register
        FG.Builtin.Register = function(d) def = d end
        assert(loadfile("addon/Pathwright_Guide/Builtin/" .. file))()
        FG.Builtin.Register = register
        return def
    end
    local function steps(def, kind, quest)
        local found = {}
        for _, s in ipairs(def.steps) do
            if s.k == kind and s.q == quest then found[#found + 1] = s end
        end
        return found
    end
    local tanaris = load("DustwallowMarshTanaris4344.lua")
    assert(#steps(tanaris, "accept", 2741) == 0, "Gadgetzan does not offer The Super Egg-O-Matic")
    local feralas = load("Feralas4546.lua")
    assert(#steps(feralas, "accept", 2741) == 0, "the egg does not start The Super Egg-O-Matic")
    local egg
    for _, s in ipairs(feralas.steps) do
        if s.k == "note" and s.hv == 8564 then egg = s end
    end
    assert(egg, "Feralas has a note step done by the Hippogryph Egg")
    assert(egg.m == 1444 and egg.x == 57.1 and egg.y == 76.3, "at the nests")
    local back = load("TanarisDustwallowMarsh4748.lua")
    local at
    for i, s in ipairs(back.steps) do
        if s.k == "accept" and s.q == 2741 then at = i end
    end
    assert(at and back.steps[at].e == "object" and back.steps[at].id == 142071, "taken at the Egg-O-Matic")
    local nxt = back.steps[at + 1]
    while nxt and nxt.k == "tip" do
        at = at + 1
        nxt = back.steps[at + 1]
    end
    assert(nxt and nxt.k == "turnin" and nxt.q == 2741, "handed in right after")
    print("super egg-o-matic is taken and handed in at the machine ok")
end)()

-- Stranglethorn Vale & Swamp of Sorrows (46-47): Unbagwa offers Stranglethorn Fever only to a player
-- who holds ten Gorilla Fangs, so the fangs are a note counted in the bags, then the quest is taken
-- and handed in. Replayed for a player without fangs, with some, with ten, and after the hand-in.
FG.testBlock = (function()
    local def
    local register = FG.Builtin.Register
    FG.Builtin.Register = function(d) def = d end
    assert(loadfile("addon/Pathwright_Guide/Builtin/StranglethornValeSwampofSorrows4647.lua"))()
    FG.Builtin.Register = register
    for _, q in ipairs(def.carry) do
        assert(q ~= 349, "349 is not carried in")
    end
    local fang, accept, turnin, mokk
    for i, s in ipairs(def.steps) do
        if s.k == "note" and s.hv == 2799 then fang = i end
        if s.k == "accept" and s.q == 349 then accept = i end
        if s.k == "turnin" and s.q == 349 then turnin = i end
        if s.k == "objective" and s.q == 348 then mokk = i end
    end
    assert(fang and accept and turnin and mokk, "fang note, accept, hand-in and Heart of Mokk")
    assert(def.steps[fang].hn == 10 and def.steps[fang].hq == 349, "the note needs ten fangs for 349")
    assert(fang < accept and accept + 1 == turnin and turnin < mokk, "fangs, then Unbagwa, then Mokk")
    -- A minimal route with the same steps (the guide's own are judged by the same rules).
    local steps = {}
    for i, s in ipairs(def.steps) do
        -- Heart of Mokk is taken in Booty Bay, before the gorillas: the player has it in the log.
        if (s.k == "accept" and s.q == 348) or (i >= fang and i <= mokk) then steps[#steps + 1] = s end
    end
    onQuest[348] = true
    local first = (steps[1].q == 348) and 1 or 0
    FG.Routes["fang-test"] = {
        race = 2,
        class = 7,
        faction = "Horde",
        fromLevel = 46,
        toLevel = 47,
        time = 1,
        builtin = true,
        steps = steps,
    }
    local function current()
        useRoute("fang-test")
        FG.Guide:Advance()
        return FG.Guide:CurrentStep()
    end
    local last = #steps
    assert(current() == 1 + first, "without fangs the guide stops at the fang note")
    assert(not FG.Guide:IsDone(steps[1 + first], 1 + first), "the fang note is not done without fangs")
    -- The partner without fangs right-clicks what the tip names: the fang note and Stranglethorn
    -- Fever at Unbagwa (a quest step, so one mark passes the accept and the hand-in). Done before
    -- the hand-in cases, which leave the fang note marked as visited.
    FG.Guide:ToggleSkip(1 + first)
    FG.Guide:ToggleSkip(2 + first)
    assert(
        FG.Guide:CurrentStep() == last,
        "both right-clicks pass the block to the Heart of Mokk: " .. FG.Guide:CurrentStep()
    )
    FG.Guide:ToggleSkip(2 + first)
    FG.Guide:ToggleSkip(1 + first)
    assert(FG.Guide:CurrentStep() == 1 + first, "the marks are undone: " .. FG.Guide:CurrentStep())
    bags[2799] = 5
    assert(current() == 1 + first, "with five fangs it stays at the fang note")
    bags[2799] = 10
    assert(current() == 2 + first, "with ten fangs it goes to Unbagwa: " .. current())
    -- Quest taken, not handed in: the hand-in is the step to do.
    onQuest[349] = true
    assert(current() == 3 + first, "with 349 in the log the hand-in is current: " .. current())
    assert(not FG.Guide:IsDone(steps[3 + first], 3 + first), "the hand-in is not done before it is handed in")
    onQuest[349] = nil
    -- Taken and handed in: the fangs are gone and the quest is flagged completed.
    bags[2799] = nil
    completed[349] = true
    local now = current()
    assert(now == last, "after the hand-in the guide goes on to the Heart of Mokk: " .. now)
    assert(FG.Guide:IsDone(steps[1 + first], 1 + first), "the fang note stays done after the hand-in")
    completed[349] = nil
    FG.Guide:CloseTab("fang-test")
    useRoute(nil)
    FG.Routes["fang-test"] = nil
    onQuest[348] = nil
    print("stranglethorn fangs counted ten, then Unbagwa, then Mokk ok")
end)()

-- Dustwallow Marsh & Tanaris (43-44): the Shimmering Flats chain runs in an order the game allows.
-- News for Fizzle opens Keeping Pace, which opens Rizzle's Schematics (1194), so each accept comes
-- after what it needs and each turn-in after its accept.
FG.testBlock = (function()
    local def
    local register = FG.Builtin.Register
    FG.Builtin.Register = function(d) def = d end
    assert(loadfile("addon/Pathwright_Guide/Builtin/DustwallowMarshTanaris4344.lua"))()
    FG.Builtin.Register = register
    local accept, turnin = {}, {}
    for i, s in ipairs(def.steps) do
        local seen = s.k == "accept" and accept or s.k == "turnin" and turnin
        if seen and s.q and not seen[s.q] then seen[s.q] = i end
    end
    assert(turnin[1137] and accept[1190] and turnin[1137] < accept[1190], "News for Fizzle before Keeping Pace")
    assert(accept[1190] < turnin[1190], "Keeping Pace taken before it is handed in")
    assert(turnin[1190] < accept[1194], "Keeping Pace handed in before Rizzle's Schematics")
    assert(accept[1194] < turnin[1194], "Rizzle's Schematics taken before it is handed in")
    local step = def.steps[accept[1194]]
    assert(step.pa and step.pa[1] == 1190, "Rizzle's Schematics needs Keeping Pace")
    assert(def.steps[accept[1190]].pa[1] == 1137, "Keeping Pace needs News for Fizzle")
    print("shimmering flats prerequisite order ok")
end)()

-- The same guide replayed for a level 45 character whose log has neither Rumors for Kravel (1117)
-- nor News for Fizzle (1137), both in the guide's `carry`: the two turn-ins are passed as quests
-- the character does not have, and so are the accepts and turn-ins of Keeping Pace and Rizzle's
-- Schematics, which need them. The guide goes on to the next step it can do instead of staying on
-- the Kravel Koalbeard turn-in or sending the player to Rizzle's Unguarded Plans.
FG.testBlock = (function()
    local def
    local register = FG.Builtin.Register
    FG.Builtin.Register = function(d) def = d end
    assert(loadfile("addon/Pathwright_Guide/Builtin/DustwallowMarshTanaris4344.lua"))()
    FG.Builtin.Register = register
    local carried = {}
    for _, q in ipairs(def.carry) do
        carried[q] = true
    end
    assert(carried[1117] and carried[1137], "both quests are carried in")
    -- The guide is for the Horde and so was the reporter (an Orc Shaman): replay it as one, so no
    -- Alliance variant or class step decides what is shown.
    local race, class, faction = UnitRace, UnitClass, UnitFactionGroup
    UnitRace = function() return "Orc", "Orc", 2 end
    UnitClass = function() return "Shaman", "SHAMAN", 7 end
    UnitFactionGroup = function() return "Horde" end
    def.variants = { { race = 2, class = 7, faction = "Horde" } }
    def.name = "shimmering-flats-replay"
    FG.Builtin.Register(def)
    FG.Import:Apply()
    local wasLevel = playerLevel
    playerLevel = 45
    useRoute(def.name)
    local steps = FG.Builtin.Expand(def, 1).steps
    local index = {}
    local function find(k, q)
        for i, s in ipairs(steps) do
            if s.k == k and s.q == q and not index[k .. q] then index[k .. q] = i end
        end
        return assert(index[k .. q], k .. " " .. q)
    end
    local lost = { { "accept", 1190 }, { "turnin", 1190 }, { "accept", 1194 }, { "turnin", 1194 } }
    local gone = { { "turnin", 1117 }, { "turnin", 1137 } }
    local first = find("turnin", 1117)
    char.guide.step = first
    local last
    -- Zamek's note belongs to Keeping Pace (it only gets Rizzle's plans out): passed with it. The
    -- guide lands on the first step after the Rizzle block, the Bulkrek Ragefist flight path.
    local note, after
    for i, s in ipairs(steps) do
        if s.k == "note" and s.n == "Zamek" then note = i end
    end
    assert(note and note > first, "Zamek's note follows the Kravel turn-in")
    for i, s in ipairs(steps) do
        if not after and i > note and s.k == "flight_master" and s.n == "Bulkrek Ragefist" then after = i end
    end
    assert(after, "the Bulkrek Ragefist flight path follows the Rizzle block")
    for _ = 1, 200 do
        assert(pcall(FG.Guide.Advance, FG.Guide))
        last = char.guide.step
        if last >= after then break end
    end
    for _, w in ipairs(gone) do
        local i = find(w[1], w[2])
        local done, passed = FG.Guide:IsDone(steps[i], i)
        assert(done and passed, "carried quest not in the log is passed: " .. w[1] .. " " .. w[2])
    end
    for _, w in ipairs(lost) do
        local i = find(w[1], w[2])
        local done, passed = FG.Guide:IsDone(steps[i], i)
        assert(done and passed, "step of a lost chain is passed: " .. w[1] .. " " .. w[2])
    end
    local done, passed = FG.Guide:IsDone(steps[note], note)
    assert(done and passed, "Zamek's note is passed with Keeping Pace")
    assert(last == after, "the guide lands after the Rizzle block, step " .. tostring(last))
    -- The player is told why on the step the guide lands on, through its tooltip (the passed
    -- accepts are never shown): News for Fizzle, and that Keeping Pace and Rizzle's Schematics go.
    local function tooltip(index)
        local lines = {}
        local addLine = GameTooltip.AddLine
        GameTooltip.AddLine = function(_, text) table.insert(lines, text) end
        FG.Guide:StepTooltip({}, index)
        GameTooltip.AddLine = addLine
        return table.concat(lines, "\n")
    end
    local shown = tooltip(last)
    assert(shown:find("Keeping Pace", 1, true), "the landing step's tooltip names Keeping Pace: " .. shown)
    assert(shown:find("Rizzle's Schematics", 1, true), "and Rizzle's Schematics: " .. shown)
    assert(shown:find("News for Fizzle", 1, true), "and News for Fizzle: " .. shown)
    assert(shown:find("passed", 1, true), "and says they were passed: " .. shown)
    -- A character who handed in News for Fizzle takes Keeping Pace, and its step says nothing of passing it.
    completed[1117], completed[1137], completed[1183] = true, true, true
    local keeping = find("accept", 1190)
    assert(not FG.Guide:IsDone(steps[keeping], keeping), "Keeping Pace is to take with News for Fizzle done")
    local taken = tooltip(keeping)
    assert(not taken:find("passes", 1, true) and not taken:find("passed", 1, true), "nothing of passing it: " .. taken)
    assert(not tooltip(last):find("passed", 1, true), "and nothing passed to tell on the step after")
    completed[1117], completed[1137], completed[1183] = nil, nil, nil
    UnitRace, UnitClass, UnitFactionGroup = race, class, faction
    FG.Guide:CloseTab(def.name)
    useRoute(nil)
    table.remove(FG.Builtin.defs)
    playerLevel = wasLevel
    print("shimmering flats chain without the carried quests ok")
end)()

-- An optional quest the player holds but skipped (Pawn Captures Queen): the quests that follow it
-- are passed, so no turn-in is left stuck for a quest the character does not have.
FG.testBlock = (function()
    FG.Builtin.Register({
        name = "held-skip-test",
        variants = { { race = 7, class = 8, faction = "Alliance" } },
        steps = {
            { k = "accept", t = "Accept Queen from Zed", n = "Zed", q = 6241, lvl = 21 },
            { k = "turnin", t = "Turn in Queen to Zed", n = "Zed", q = 6241, lvl = 21 },
            { k = "accept", t = "Accept Storm from Zed", n = "Zed", q = 6242, pa = { 6241 }, lvl = 21 },
            { k = "turnin", t = "Turn in Storm to Kra", n = "Kra", q = 6242, lvl = 21 },
            { k = "accept", t = "Accept Last from Kra", n = "Kra", q = 6243, pa = { 6242 }, lvl = 21 },
            { k = "turnin", t = "Turn in Last to Kra", n = "Kra", q = 6243, lvl = 21 },
            { k = "grind", t = "Grind here", lvl = 60 },
        },
    })
    FG.Import:Apply()
    useRoute("held-skip-test")
    local steps = FG.Routes["held-skip-test"].steps
    onQuest[6241] = true
    -- Held and not skipped: the quests that follow are still to come.
    assert(not FG.Guide:IsDone(steps[3], 3), "Storm is to take while Queen is held")
    FG.Guide:ToggleSkip(1)
    for i = 2, 6 do
        local done, passed = FG.Guide:IsDone(steps[i], i)
        assert(done and passed, "step " .. i .. " is passed with Queen skipped and held")
    end
    FG.Guide:Resync()
    assert(char.guide.step == 7, "no step left stuck: step " .. char.guide.step)
    FG.Guide:ToggleSkip(1)
    -- The reported state: held, unfinished, never skipped, the position past its turn-in.
    char.guide.step = 4
    for i = 4, 6 do
        local done, passed = FG.Guide:IsDone(steps[i], i)
        assert(done and passed, "step " .. i .. " is passed with Queen held and left behind")
    end
    FG.Guide:Resync(true)
    assert(char.guide.step == 7, "no step left stuck when Queen is left behind: " .. char.guide.step)
    -- Before the turn-in of Queen, Storm is still to take.
    char.guide.step = 1
    assert(not FG.Guide:IsDone(steps[3], 3), "Storm is to take while the position is before Queen's turn-in")
    -- A character that holds Storm still gets its turn-in.
    onQuest[6242] = true
    char.guide.step = 4
    assert(not FG.Guide:IsDone(steps[4], 4), "Storm's turn-in stays when Storm is held")
    onQuest[6242] = nil
    onQuest[6241] = nil
    FG.Guide:CloseTab("held-skip-test")
    useRoute(nil)
    table.remove(FG.Builtin.defs)
    print("skipped quest still held passes what follows ok")
end)()

-- The notice on the landing step, read the way the player reads it (the tooltip and the card's
-- mark): a quest name with " to " in it when the game has no title, an accept passed for want of
-- either of two quests (neither is named alone), and one note mark when the step has notes too.
FG.testBlock = (function()
    FG.Builtin.Register({
        name = "notice-test",
        variants = { { race = 7, class = 8, faction = "Alliance" } },
        steps = {
            { k = "accept", t = "Accept Back to Booty Bay from Zed", n = "Zed", q = 6141, lvl = 21 },
            { k = "accept", t = "Accept Crates from Kra", n = "Kra", q = 6142, lvl = 21 },
            { k = "accept", t = "Accept Gnomes from Zed", n = "Zed", q = 6143, lvl = 21 },
            { k = "accept", t = "Accept Goblins from Zed", n = "Zed", q = 6144, lvl = 21 },
            { k = "accept", t = "Accept Report from Kra", n = "Kra", q = 6145, pa = { 6143, 6144 }, lvl = 21 },
            { k = "accept", t = "Accept Cargo from Kra", n = "Kra", q = 6146, pre = { 6141 }, lvl = 21 },
            { k = "accept", t = "Accept Pack from Zed", n = "Zed", q = 6147, lvl = 21 },
            -- 6199 is in the data but planned by no guide.
            { k = "accept", t = "Accept Manifest from Kra", n = "Kra", q = 6148, pa = { 6147, 6199 }, lvl = 21 },
            { k = "accept", t = "Accept Follow-up from Kra", n = "Kra", q = 6149, pre = { 6148 }, lvl = 21 },
            {
                k = "grind",
                t = "Grind here",
                lvl = 60,
                nt = { { l = 3, t = "Read me" }, { l = 1, t = "Good to know" } },
            },
        },
    })
    FG.Import:Apply()
    useRoute("notice-test")
    local function tooltip(index)
        local lines = {}
        local addLine = GameTooltip.AddLine
        GameTooltip.AddLine = function(_, text) table.insert(lines, text) end
        FG.Guide:StepTooltip({}, index)
        GameTooltip.AddLine = addLine
        return table.concat(lines, "\n")
    end
    local shown
    local card, mini = FG.Card.Render, FG.Mini.Render
    FG.Card.Render = function(_, view) shown = view end
    FG.Mini.Render = FG.Card.Render
    local function marks(text) return select(2, text:gsub("|T", "")) end
    -- The game has no title for any of these quests: the names come from the steps' text.
    for _, i in ipairs({ 1, 2, 3, 4, 7 }) do
        FG.Guide:ToggleSkip(i)
    end
    FG.Guide:Resync()
    assert(char.guide.step == 10, "the landing step, step " .. char.guide.step)
    local text = tooltip(10)
    assert(text:find("Cargo because Back to Booty Bay was never handed in", 1, true), "the whole name: " .. text)
    assert(text:find("Report because Gnomes or Goblins was never handed in", 1, true), "both alternatives: " .. text)
    assert(not text:find("because Gnomes was", 1, true) and not text:find("because Goblins was", 1, true), text)
    -- One alternative open (Gnomes done) while the Report accept is passed by hand (it is not in the
    -- log): the accept is a passed step before the landing step, so only the group judgement keeps
    -- the notice silent. A group wrongly judged lost would name Report here.
    completed[6143] = true
    FG.Guide:ToggleSkip(5)
    FG.Guide:Resync()
    assert(char.guide.step == 10, "still the landing step, step " .. char.guide.step)
    assert(not tooltip(10):find("Report", 1, true), "an alternative still open: no notice for it")
    FG.Guide:ToggleSkip(5)
    completed[6143] = nil
    FG.Guide:Resync()
    -- A group of a skipped planned quest and one no guide plans: both are named when the game has
    -- a title for the unplanned one, the planned one alone (no "#id") when it has none.
    local titleOf = C_QuestLog.GetTitleForQuestID
    C_QuestLog.GetTitleForQuestID = function(q) return q == 6199 and "Doomed Cargo" or titleOf(q) end
    local named = tooltip(10)
    assert(named:find("Manifest, Follow-up because Pack or Doomed Cargo was never handed in", 1, true), named)
    C_QuestLog.GetTitleForQuestID = titleOf
    local unnamed = tooltip(10)
    assert(unnamed:find("because Pack was never handed in", 1, true), unnamed)
    assert(not unnamed:find("#", 1, true), "no quest id shown: " .. unnamed)
    -- The card: one mark on the landing step, at the higher level (the note's red, not the notice's).
    FG.Guide:Refresh()
    local mark = shown.tasks[1].mark
    assert(marks(mark) == 1, "one note mark: " .. mark)
    assert(mark:find(":255:40:40|t", 1, true), "at the higher level: " .. mark)
    FG.Card.Render, FG.Mini.Render = card, mini
    FG.Guide:CloseTab("notice-test")
    useRoute(nil)
    table.remove(FG.Builtin.defs)
    print("guide passed notice as the player reads it ok")
end)()
-- The quest data of the dynamic guide (QuestData.lua, read by Quests.lua): the format reads back,
-- and it agrees with the built guides, which place the same quests from the same database with a
-- script's care: nearly every hand-in of a built guide is one of the places the data gives.
;
(function()
    local Q = FG.Quests
    assert(Q.Ready(), "QuestData.lua is loaded and of the format Quests.lua reads")
    -- The Shattered Hand (orc and troll rogues): Tazan's Satchel, from Tazan, south of Ratchet.
    local q = assert(Q.Get(1963), "The Shattered Hand is in the data")
    assert(q.side == "H" and q.min == 10 and q.classes == 8, "a Horde rogue quest of level 10")
    assert(#q.objectives == 1 and q.objectives[1].type == "item" and q.objectives[1].item == 7209)
    local at = Q.ObjectivePlaces(1963, 1, "H")
    assert(#at == 1 and at[1].name == "Tazan" and at[1].m == 1413, "the satchel is on Tazan, in the Barrens")
    local back = Q.TurnInPlaces(1963, "H")
    assert(#back == 1 and back[1].name == "Therzok" and back[1].m == 1454, "handed in to Therzok, in Orgrimmar")
    -- Voodoo Feathers: its three objectives are inside the Temple of Atal'Hakkar, so each is placed
    -- at the dungeon's entrance.
    local feathers = Q.ObjectivePlaces(8425, 2, "H")
    assert(#feathers > 0 and feathers[1].dungeon == "The Temple of Atal'Hakkar", "placed at the temple's door")
    -- A place to reach (The Horn of Xelthos) and a quest the data does not have.
    local horn = Q.ObjectivePlaces(78261, 1, "H")
    assert(#horn == 1 and horn[1].m == 1421 and not horn[1].kind, "a place, no NPC")
    assert(Q.Get(999999) == nil and #Q.TurnInPlaces(999999, "H") == 0, "an unknown quest has nothing")
    -- A hand-in that both factions have: each is led to its own NPC only.
    for _, side in ipairs({ "H", "A" }) do
        for _, place in ipairs(Q.TurnInPlaces(8254, side)) do
            local e = Q.Entity(place.kind, place.id)
            assert(not e.friend or e.friend == "B" or e.friend == side, place.name .. " is not for " .. side)
        end
    end
    -- Against the built guides: every turn-in step with a place.
    local defs = {}
    local register = FG.Builtin.Register
    FG.Builtin.Register = function(d) defs[#defs + 1] = d end
    local list = io.popen('ls "addon/Pathwright_Guide/Builtin"')
    for name in list:lines() do
        if name:match("%.lua$") then assert(loadfile("addon/Pathwright_Guide/Builtin/" .. name))() end
    end
    list:close()
    FG.Builtin.Register = register
    local steps, known, near = 0, 0, 0
    for _, def in ipairs(defs) do
        local faction = def.faction == "Alliance" and "A" or "H"
        for _, step in ipairs(def.steps or {}) do
            if step.k == "turnin" and step.q and step.m and step.x and not step.di then
                steps = steps + 1
                local places = Q.TurnInPlaces(step.q, faction)
                if #places > 0 then known = known + 1 end
                for _, place in ipairs(places) do
                    if place.m == step.m and math.abs(place.x - step.x) < 3 and math.abs(place.y - step.y) < 3 then
                        near = near + 1
                        break
                    end
                end
            end
        end
    end
    assert(steps > 1000, "the built guides' hand-ins were read: " .. steps)
    assert(known / steps > 0.97, ("the data places %d of %d hand-ins"):format(known, steps))
    assert(near / steps > 0.9, ("%d of %d hand-ins where the built guides have them"):format(near, steps))
    -- And every objective step outside a dungeon: the data has a place for most, and one of its
    -- places is in the guide's zone, close to where the script sends the character.
    local objectives, placed, close = 0, 0, 0
    for _, def in ipairs(defs) do
        for _, step in ipairs(def.steps or {}) do
            if step.k == "objective" and step.q and step.o and step.m and step.x and not step.di then
                objectives = objectives + 1
                local places = Q.ObjectivePlaces(step.q, step.o, "H")
                if #places > 0 then placed = placed + 1 end
                for _, place in ipairs(places) do
                    if place.m == step.m and math.abs(place.x - step.x) < 10 and math.abs(place.y - step.y) < 10 then
                        close = close + 1
                        break
                    end
                end
            end
        end
    end
    assert(placed / objectives > 0.9, ("the data places %d of %d objectives"):format(placed, objectives))
    assert(close / objectives > 0.85, ("%d of %d objectives near the built guides' place"):format(close, objectives))
    print(("quest data: %d of %d built objectives placed, %d near the guide's place"):format(placed, objectives, close))
    Q.Forget()
    print(("quest data ok: %d of %d built hand-ins placed, %d at the guide's place"):format(known, steps, near))
end)()
-- The planner of the dynamic guide (Planner.lua): the order of a set of tasks, on a flat world
-- where a second is a yard.
;
(function()
    local P = FG.Planner
    local function at(n, w) return { c = 0, n = n, w = w or 0, key = n .. ":" .. (w or 0) } end
    local function cost(a, b) return math.sqrt((a.n - b.n) ^ 2 + (a.w - b.w) ^ 2) end
    local function ids(order)
        local out = {}
        for i, stop in ipairs(order) do
            out[i] = stop.task.id
        end
        return table.concat(out, " ")
    end
    -- A hand-in comes after its objective, however close it is to the start.
    local order = P.Plan({
        { id = "in", places = { at(5) }, after = { "kill" } },
        { id = "kill", places = { at(100) } },
        { id = "near", places = { at(10) } },
    }, at(0), cost)
    assert(ids(order) == "near kill in", "the hand-in after its objective: " .. ids(order))
    -- Two areas whose tasks alternate by distance: each area is done in one visit.
    local zig = P.Plan({
        { id = "a1", places = { at(100) } },
        { id = "b1", places = { at(-110) } },
        { id = "a2", places = { at(125) } },
        { id = "b2", places = { at(-140) } },
    }, at(0), cost)
    assert(ids(zig) == "a1 a2 b1 b2", "one visit an area: " .. ids(zig))
    -- A task with several places is done at the one on the way.
    local pick, seconds = P.Plan({
        { id = "far", places = { at(300) } },
        { id = "herb", places = { at(-500), at(290) } },
    }, at(0), cost)
    assert(pick[1].task.id == "herb" and pick[1].place.n == 290, "the place on the way")
    assert(seconds == 300, "290 yards then 10: " .. seconds)
    -- A task kept for the end is last even when it is the nearest, and so is what comes after it.
    local late = P.Plan({
        { id = "dungeon", places = { at(1) }, later = true },
        { id = "dungeon-in", places = { at(2) }, after = { "dungeon" }, later = true },
        { id = "far", places = { at(400) } },
    }, at(0), cost)
    assert(ids(late) == "far dungeon dungeon-in", "kept for the end: " .. ids(late))
    -- The task being done stays first while that costs little; not when it costs much.
    local two = { { id = "left", places = { at(-100) } }, { id = "right", places = { at(95) } } }
    assert(ids(P.Plan(two, at(0), cost)) == "right left", "the nearest first")
    assert(ids(P.Plan(two, at(0), cost, "left")) == "left right", "the task being done is kept")
    two[1].places = { at(-400) }
    assert(ids(P.Plan(two, at(0), cost, "left")) == "right left", "not when it makes the way much longer")
    -- A task nothing leads to is left out, with what comes after it.
    local function wall(a, b) return (a.n < 0) == (b.n < 0) and cost(a, b) or nil end
    local cut = P.Plan({
        { id = "here", places = { at(50) } },
        { id = "beyond", places = { at(-50) } },
        { id = "beyond-in", places = { at(60) }, after = { "beyond" } },
    }, at(10), wall)
    assert(ids(cut) == "here", "what cannot be reached is left out: " .. ids(cut))
    -- A full quest log (60 tasks) is planned at once, every hand-in after its objectives.
    local many = {}
    local seed = 7
    local function rnd()
        seed = (seed * 1103515245 + 12345) % 2147483648
        return seed / 2147483648
    end
    for q = 1, 20 do
        many[#many + 1] =
            { id = q .. ".1", places = { at(rnd() * 4000, rnd() * 4000), at(rnd() * 4000, rnd() * 4000) } }
        many[#many + 1] = { id = q .. ".2", places = { at(rnd() * 4000, rnd() * 4000) } }
        many[#many + 1] =
            { id = q .. ".in", places = { at(rnd() * 4000, rnd() * 4000) }, after = { q .. ".1", q .. ".2" } }
    end
    local calls = 0
    local function counted(a, b)
        calls = calls + 1
        return cost(a, b)
    end
    local big, total = P.Plan(many, at(0), counted)
    assert(#big == 60, "every task planned: " .. #big)
    local seen = {}
    for _, stop in ipairs(big) do
        for _, id in ipairs(stop.task.after or {}) do
            assert(seen[id], stop.task.id .. " before " .. id)
        end
        seen[stop.task.id] = true
    end
    -- Shorter than nearest-first alone would be on this log, and cheap.
    assert(calls < 200000, "few enough cost calls: " .. calls)
    print(("planner ok: 60 tasks in %d s of travel, %d cost calls"):format(total, calls))
end)()
-- The dynamic guide (Dynamic.lua): the quest log planned and followed as a guide, and planned
-- again when the log changes.
;
(function()
    local D = FG.Dynamic
    local real = {
        count = C_QuestLog.GetNumQuestLogEntries,
        info = C_QuestLog.GetInfo,
        objectives = C_QuestLog.GetQuestObjectives,
        complete = C_QuestLog.IsComplete,
        level = UnitLevel,
        faction = UnitFactionGroup,
    }
    -- The Shattered Hand to do, Path of Defense ready to hand in, Voodoo Feathers (inside the
    -- Temple of Atal'Hakkar) to do, and a quest the data does not know.
    local log = { 1963, 1498, 8425, 999999 }
    local finished = { [1498] = true }
    local done = {}
    local texts = {
        [1963] = { "Tazan's Satchel: 0/1" },
        [1498] = { "Singed Scale: 5/5" },
        [8425] = { "Amber Voodoo Feather: 0/2", "Blue Voodoo Feather: 0/2", "Green Voodoo Feather: 0/2" },
        [999999] = { "Something: 0/1" },
    }
    C_QuestLog.GetNumQuestLogEntries = function() return #log end
    C_QuestLog.GetInfo = function(i) return log[i] and { questID = log[i], title = "Quest " .. log[i], level = 20 } end
    C_QuestLog.IsComplete = function(q) return finished[q] or false end
    C_QuestLog.GetQuestObjectives = function(q)
        local out = {}
        for i, text in ipairs(texts[q] or {}) do
            out[i] = { text = text, finished = finished[q] or done[q .. "." .. i] or false }
        end
        return out
    end
    UnitLevel = function() return 60 end
    UnitFactionGroup = function() return "Horde" end
    onQuest[1963], onQuest[1498], onQuest[8425], onQuest[999999] = true, true, true, true

    FG.Import:Apply()
    assert(FG.Routes[D.NAME] == D.Route(), "the dynamic guide is listed with the others")
    local n = D:Follow()
    assert(FG.Guide:RouteName() == D.NAME, "followed")
    local steps = D.Route().steps
    assert(n == #steps and n == 8, "eight steps: " .. tostring(n))
    local kinds, at = {}, {}
    for i, step in ipairs(steps) do
        kinds[i] = step.k .. (step.q and (":" .. step.q) or "")
        at[kinds[i]] = at[kinds[i]] or i
    end
    local line = table.concat(kinds, " ")
    assert(at["objective:1963"] < at["turnin:1963"], "the satchel before its hand-in: " .. line)
    assert(at["turnin:1498"], "the finished quest is handed in: " .. line)
    assert(not line:find("999999", 1, true), "a quest the data does not know is left out")
    -- The dungeon last: entered once, its three objectives inside, then its hand-in.
    assert(
        line:match("dungeon objective:8425 objective:8425 objective:8425 turnin:8425$"),
        "the temple last, entered once: " .. line
    )
    assert(steps[at["dungeon"]].n == "The Temple of Atal'Hakkar" and steps[at["dungeon"] + 1].di == true)
    local satchel = steps[at["objective:1963"]]
    assert(satchel.e == "item" and satchel.id == 7209 and satchel.ic == "get" and satchel.o == 1)
    assert(satchel.t == "Tazan's Satchel" and satchel.mobs[1] == "Tazan" and satchel.mi[1] == 6494)
    local back = steps[at["turnin:1963"]]
    assert(back.n == "Therzok" and back.t == "Turn in Quest 1963 to Therzok", back.t)
    -- Nothing changed: not planned again. An objective finished: planned again, without its step.
    assert(D:Plan() == nil, "the same log is not planned twice")
    done["1963.1"] = true
    assert(D:Plan() == 7 and D.Route().steps ~= steps, "planned again once the satchel is looted")
    for _, step in ipairs(D.Route().steps) do
        assert(not (step.k == "objective" and step.q == 1963), "the finished objective has no step")
    end
    -- The quest handed in and gone from the log: its hand-in goes too.
    table.remove(log, 1)
    onQuest[1963], completed[1963] = nil, true
    assert(D:Plan() == 6, "planned again once the quest is handed in")
    -- An empty log: the guide says so instead of "finished".
    log = {}
    assert(D:Plan() == 0, "nothing to plan")
    local rendered
    local ui = FG.Guide:UI()
    local render = ui.Render
    ui.Render = function(self, view) rendered = view end
    FG.Guide:Refresh()
    ui.Render = render
    assert(rendered and rendered.message == FG.Guide.L.nothingPlanned, "an empty log is told")

    C_QuestLog.GetNumQuestLogEntries, C_QuestLog.GetInfo = real.count, real.info
    C_QuestLog.GetQuestObjectives, C_QuestLog.IsComplete = real.objectives, real.complete
    UnitLevel, UnitFactionGroup = real.level, real.faction
    onQuest[1498], onQuest[8425], onQuest[999999], completed[1963] = nil, nil, nil, nil
    FG.Guide:Choose(nil)
    print("dynamic guide ok")
end)()
-- A quest's own guide (Dynamic:Quest): the quest log's "Guide this quest" button opens a guide for
-- the selected quest alone, which ends with the quest and gives the guide followed before back.
;
(function()
    local D = FG.Dynamic
    local real = {
        count = C_QuestLog.GetNumQuestLogEntries,
        info = C_QuestLog.GetInfo,
        objectives = C_QuestLog.GetQuestObjectives,
        complete = C_QuestLog.IsComplete,
        level = UnitLevel,
        faction = UnitFactionGroup,
        selection = GetQuestLogSelection,
    }
    local log = { 1963, 1498 }
    local done = {}
    local texts = { [1963] = { "Tazan's Satchel: 0/1" }, [1498] = { "Singed Scale: 0/5" } }
    C_QuestLog.GetNumQuestLogEntries = function() return #log end
    C_QuestLog.GetInfo = function(i) return log[i] and { questID = log[i], title = "Quest " .. log[i], level = 20 } end
    C_QuestLog.IsComplete = function() return false end
    C_QuestLog.GetQuestObjectives = function(q)
        local out = {}
        for i, text in ipairs(texts[q] or {}) do
            out[i] = { text = text, finished = done[q .. "." .. i] or false }
        end
        return out
    end
    UnitLevel = function() return 60 end
    UnitFactionGroup = function() return "Horde" end
    onQuest[1963], onQuest[1498] = true, true

    -- The whole log's guide is followed; the button is made over the quest log's details.
    D:Follow()
    assert(D.Button() == nil, "no quest log window, no button")
    QuestLogDetailScrollFrame = CreateFrame("Frame")
    local button = assert(D.Button(), "the button over the quest log's details")
    assert(D.Button() == button, "made once")
    -- Nothing selected: the click does nothing. The second quest selected: its own guide.
    GetQuestLogSelection = function() return 0 end
    button:GetScript("OnClick")(button)
    assert(D.QuestGuide() == nil, "no quest selected, no guide")
    GetQuestLogSelection = function() return 2 end
    button:GetScript("OnClick")(button)
    local name, quest = D.QuestGuide()
    assert(name == "Quest: Quest 1498" and quest == 1498, tostring(name))
    assert(FG.Guide:RouteName() == name and FG.Routes[name], "opened and followed")
    local steps = FG.Routes[name].steps
    assert(#steps == 2 and steps[1].k == "objective" and steps[2].k == "turnin", "its objective, then its hand-in")
    assert(steps[1].q == 1498 and steps[2].q == 1498, "this quest only")
    -- Another quest given one: it replaces the first, and still leads back to the log's guide.
    GetQuestLogSelection = function() return 1 end
    button:GetScript("OnClick")(button)
    local other = D.QuestGuide()
    assert(other == "Quest: Quest 1963" and not FG.Routes[name], "one quest's guide at a time")
    assert(FG.Guide:RouteName() == other)
    -- Its objective done: planned again, the hand-in left.
    done["1963.1"] = true
    assert(D:Changed() == 1 and FG.Routes[other].steps[1].k == "turnin", "the hand-in is left")
    -- Handed in: the guide is gone and the guide followed before is back.
    table.remove(log, 1)
    onQuest[1963], completed[1963] = nil, true
    D:Changed()
    assert(D.QuestGuide() == nil and not FG.Routes[other], "gone with its quest")
    assert(FG.Guide:RouteName() == D.NAME, "back to the guide followed before: " .. tostring(FG.Guide:RouteName()))
    -- A quest that is not in the log, or one the data knows nothing of: no guide, a word instead.
    local said = {}
    local realPrint = print
    print = function(text) said[#said + 1] = text end
    assert(D:Quest(4242) == nil, "not in the log")
    log[#log + 1] = 999999
    onQuest[999999] = true
    assert(D:Quest(999999) == nil and D.QuestGuide() == nil, "nothing known of it")
    print = realPrint
    assert(#said == 2 and said[2]:find("nothing is known", 1, true), "said in the chat")

    C_QuestLog.GetNumQuestLogEntries, C_QuestLog.GetInfo = real.count, real.info
    C_QuestLog.GetQuestObjectives, C_QuestLog.IsComplete = real.objectives, real.complete
    UnitLevel, UnitFactionGroup, GetQuestLogSelection = real.level, real.faction, real.selection
    QuestLogDetailScrollFrame = nil
    onQuest[1498], onQuest[999999], completed[1963] = nil, nil, nil
    FG.Guide:Choose(nil)
    print("quest guide button ok")
end)()
-- The food and water window: the best food and drink of the bags on two secure buttons.
;
(function()
    local C = assert(FG.Consumables, "Consumables.lua loaded")
    local real = {
        container = C_Container,
        info = FG.ItemInfo,
        instant = FG.ItemInfoInstant,
        count = FG.ItemCount,
        spell = GetItemSpell,
        cItemSpell = C_Item and C_Item.GetItemSpell,
        spellInfo = GetSpellInfo,
        cSpell = C_Spell,
        level = UnitLevel,
        power = UnitPowerMax,
        combat = InCombatLockdown,
        tooltip = GameTooltip,
    }
    GameTooltip = {
        SetOwner = function(self, owner) self.owner = owner end,
        SetHyperlink = function() end,
        Show = function() end,
        Hide = function(self) self.owner = nil end,
        SetText = function(self, text) self.lines = { text } end,
        AddLine = function(self, text) table.insert(self.lines, text) end,
        IsOwned = function(self, frame) return self.owner == frame end,
    }
    if C_Item then C_Item.GetItemSpell = nil end
    C_Spell = nil
    GetSpellInfo = function(id)
        return id == 433 and "Food" or id == 430 and "Drink" or id == 167152 and "Refreshment" or nil
    end
    -- name, level needed, item level, spell
    local items = {
        [98001] = { "Old Bread", 5, 5, "Food" },
        [98002] = { "Good Bread", 25, 35, "Food" },
        [98003] = { "Feast Bread", 45, 55, "Food" },
        [98004] = { "Spring Water", 25, 35, "Drink" },
        [98005] = { "Small Bread", 25, 30, "Food" },
        [98006] = { "Potion", 1, 5, "Healing Potion" },
        [98007] = { "Mage Table", 35, 45, "Refreshment" },
    }
    local bags = { 98001, 98002, 98003, 98004, 98005, 98006 }
    local counts = { [98001] = 20, [98002] = 4, [98003] = 5, [98004] = 10, [98005] = 2, [98006] = 1, [98007] = 20 }
    C_Container = {
        GetContainerNumSlots = function(bag) return bag == 0 and #bags or 0 end,
        GetContainerItemInfo = function(_, slot)
            local id = bags[slot]
            return id and { itemID = id, stackCount = counts[id] } or nil
        end,
        GetItemCooldown = function() return 0, 0, 1 end,
    }
    FG.ItemInfoInstant = function(id) return id, nil, nil, nil, 134400, items[id] and 0 or 12, 0 end
    FG.ItemInfo = function(id)
        local it = items[id]
        if not it then return nil end
        return it[1], nil, 1, it[3], it[2], nil, nil, nil, nil, 1000 + id
    end
    FG.ItemCount = function(id) return counts[id] or 0 end
    GetItemSpell = function(id) return items[id] and items[id][4] or nil end
    local level, mana, combat = 30, 100, false
    UnitLevel = function() return level end
    UnitPowerMax = function() return mana end
    InCombatLockdown = function() return combat end

    -- What the bags hold, and the best of it at level 30: the highest level needed that the
    -- character has, then the highest item level. The potion is neither.
    local scanned = C.Scan()
    assert(#scanned == 5, "five foods and drinks, not the potion: " .. #scanned)
    local best = C.Pick(scanned, 30)
    assert(best.food.id == 98002 and best.drink.id == 98004, "level 25 food and drink at level 30")
    assert(C.Pick(scanned, 45).food.id == 98003, "the level 45 food once it may be eaten")
    assert(C.Pick(scanned, 4).food == nil, "nothing below what the food needs")
    -- Equal tiers: the smaller stack first.
    assert(C.Pick({
        { id = 1, kind = "food", level = 5, itemLevel = 5, count = 9 },
        { id = 2, kind = "food", level = 5, itemLevel = 5, count = 3 },
    }, 10).food.id == 2, "the smaller stack")
    -- A mage's table is both food and drink.
    local both = C.Pick({ { id = 98007, kind = "both", level = 35, itemLevel = 45, count = 20 } }, 40)
    assert(both.food and both.drink and both.food.id == 98007 and both.drink.id == 98007, "both")

    -- Off by default: no window.
    assert(FG:Get("consumables") == false, "off by default")
    C:Refresh()
    assert(not C.Frame() or not C.Frame():IsShown(), "hidden while off")
    -- On: the window, its food and drink buttons with their items (the button for both is off).
    FG:Save("consumables", true)
    C:Refresh()
    assert(C.Frame() and C.Frame():IsShown(), "shown once on")
    local food, drink, both = C.buttons.food, C.buttons.drink, C.buttons.both
    assert(food and drink and both, "three buttons")
    assert(food:GetName() == "PWFood" and drink:GetName() == "PWDrink", "the names the key bindings click")
    assert(both:GetName() == "PWBoth" and not both:IsShown(), "the button for both is off by default")
    assert(food:GetAttribute("type") == "item" and food:GetAttribute("item") == "item:98002", "the food's item")
    assert(drink:GetAttribute("item") == "item:98004" and drink:IsShown(), "the drink's item")
    assert(food.count.text == "4", "its count: " .. tostring(food.count.text))
    -- Eaten up during a fight: nothing changes until it ends, then the next best.
    combat = true
    bags[2], counts[98002] = 98006, 0
    fire("BAG_UPDATE_DELAYED")
    assert(food:GetAttribute("item") == "item:98002", "a secure button is not changed in a fight")
    combat = false
    fire("PLAYER_REGEN_ENABLED")
    assert(food:GetAttribute("item") == "item:98005", "the next best after the fight")
    -- A level up: the level 45 food.
    level = 45
    fire("PLAYER_LEVEL_UP", 45)
    assert(food:GetAttribute("item") == "item:98003", "the better food at 45")
    -- The button for both: one click uses the food and the drink, each count on it.
    FG:Save("consumablesBoth", true)
    C:Refresh()
    assert(both:IsShown() and food:IsShown() and drink:IsShown(), "the three buttons")
    assert(both:GetAttribute("type") == "macro", "a macro")
    assert(
        both:GetAttribute("macrotext") == "/use item:98003\n/use item:98004",
        tostring(both:GetAttribute("macrotext"))
    )
    assert(both.count.text == "5" and both.drinks.text == "10", "the food's and the drink's counts")
    both:GetScript("OnEnter")(both)
    assert(GameTooltip.lines[1] == FG.T("Eat and drink") and GameTooltip.lines[2] == "Feast Bread", "names both")
    assert(GameTooltip.lines[3] == "Spring Water", tostring(GameTooltip.lines[3]))
    both:GetScript("OnLeave")(both)
    -- Each turned off on its own: the button for both alone.
    FG:Save("consumablesFood", false)
    FG:Save("consumablesDrink", false)
    C:Refresh()
    assert(both:IsShown() and not food:IsShown() and not drink:IsShown(), "the button for both alone")
    -- No mana: the button for both only eats.
    mana = 0
    C:Refresh()
    assert(both:GetAttribute("type") == "item" and both:GetAttribute("item") == "item:98003", "it only eats")
    -- And no drink button even when asked for.
    FG:Save("consumablesDrink", true)
    C:Refresh()
    assert(not drink:IsShown(), "no drink for a character without mana")
    mana = 100
    FG:Save("consumablesFood", true)
    FG:Save("consumablesBoth", false)
    -- None asked for: no window.
    FG:Save("consumablesFood", false)
    FG:Save("consumablesDrink", false)
    C:Refresh()
    assert(not C.Frame():IsShown(), "no button, no window")
    FG:Save("consumablesFood", true)
    FG:Save("consumablesDrink", true)
    -- No drink left: dimmed, no item, says so.
    bags[4] = 98006
    C:Refresh()
    assert(drink:GetAttribute("type") == nil and drink:GetAlpha() < 1, "dimmed when there is none")
    drink:GetScript("OnEnter")(drink)
    assert(GameTooltip.lines[1] == FG.T("No drink in your bags"), tostring(GameTooltip.lines[1]))
    drink:GetScript("OnLeave")(drink)
    -- Off again: hidden.
    FG:Save("consumables", false)
    C:Refresh()
    assert(not C.Frame():IsShown(), "hidden once off")

    C_Container, FG.ItemInfo, FG.ItemInfoInstant, FG.ItemCount = real.container, real.info, real.instant, real.count
    GetItemSpell, GetSpellInfo, C_Spell = real.spell, real.spellInfo, real.cSpell
    if C_Item then C_Item.GetItemSpell = real.cItemSpell end
    UnitLevel, UnitPowerMax, InCombatLockdown = real.level, real.power, real.combat
    GameTooltip = real.tooltip
    print("food and water window ok")
end)()
-- Follow a chosen player: one key chooses the target, another follows that player.
;
(function()
    local F = assert(FG.Follow, "Follow.lua loaded")
    local real = {
        exists = UnitExists,
        isPlayer = UnitIsPlayer,
        isUnit = UnitIsUnit,
        name = UnitName,
        fullName = GetUnitName,
        follow = FollowUnit,
        raid = IsInRaid,
        print = print,
    }
    local units = { target = { name = "Murloc", player = false } }
    UnitExists = function(u) return units[u] ~= nil end
    UnitIsPlayer = function(u) return units[u] and units[u].player or false end
    UnitIsUnit = function(a, b) return a == b end
    UnitName = function(u) return units[u] and units[u].name end
    GetUnitName = function(u, withRealm)
        local unit = units[u]
        if not unit then return nil end
        return withRealm and unit.realm and (unit.name .. "-" .. unit.realm) or unit.name
    end
    IsInRaid = function() return false end
    local followed
    FollowUnit = function(u) followed = u end
    local said = {}
    print = function(text) said[#said + 1] = text end
    local state = FG.Guide:State()
    state.followName = nil

    -- Nothing chosen: the follow key says how to choose.
    assert(F:Go() == nil and followed == nil, "nothing to follow")
    local hint = FG.T('No player chosen to follow: target one and press "Choose the player to follow".')
    assert(said[#said]:find(hint, 1, true), tostring(said[#said]))
    -- A mob targeted: not chosen.
    assert(F:Choose() == nil and F.Chosen() == nil, "not a mob")
    -- A player targeted: chosen, with the realm when another.
    units.target = { name = "Thrall", realm = "Other", player = true }
    assert(F:Choose() == "Thrall-Other" and state.followName == "Thrall-Other", "the target chosen")
    -- Another target later: the key still follows the chosen player, by name when not near.
    units.target = { name = "Murloc", player = false }
    assert(F:Go() == "Thrall-Other" and followed == "Thrall-Other", "by name")
    -- In the party: followed as the party member.
    units.party2 = { name = "Thrall", realm = "Other", player = true }
    assert(F:Go() == "party2" and followed == "party2", "the party member")
    -- No target and a choice: says who is chosen, keeps it.
    units.target = nil
    assert(F:Choose() == nil and F.Chosen() == "Thrall-Other", "kept")
    -- By name with the chat command.
    SlashCmdList.PATHWRIGHT("follow  Jaina ")
    assert(F.Chosen() == "Jaina", tostring(F.Chosen()))
    -- The key bindings have their names.
    assert(BINDING_NAME_PATHWRIGHT_FOLLOW and BINDING_NAME_PATHWRIGHT_FOLLOW_CHOOSE, "named")

    state.followName = nil
    UnitExists, UnitIsPlayer, UnitIsUnit, UnitName = real.exists, real.isPlayer, real.isUnit, real.name
    GetUnitName, FollowUnit, IsInRaid, print = real.fullName, real.follow, real.raid, real.print
    print("follow a player ok")
end)()
-- Tabbed out: a group member's addon says it, the others show "AFK".
;
(function()
    local A = assert(FG.Away, "Away.lua loaded")
    local real = {
        exists = UnitExists,
        name = UnitName,
        connected = UnitIsConnected,
        isPlayer = UnitIsPlayer,
        group = IsInGroup,
        raid = IsInRaid,
        chat = C_ChatInfo,
        cvar = GetCVar,
        cCVar = C_CVar,
        plate = C_NamePlate,
        ambiguate = Ambiguate,
        frame = PartyMemberFrame1,
        portraitTexture = SetPortraitTexture,
    }
    local units = { player = "Me", party1 = "Thrall", party2 = "Jaina" }
    UnitExists = function(u) return units[u] ~= nil end
    UnitName = function(u) return units[u] end
    UnitIsPlayer = function(u) return units[u] ~= nil or u == "nameplate1" end
    local online = true
    UnitIsConnected = function() return online end
    IsInGroup = function() return true end
    IsInRaid = function() return false end
    Ambiguate = function(n) return (n:gsub("%-.*", "")) end
    SetPortraitTexture = function(tex, unit) tex.unit = unit end
    local sent = {}
    C_ChatInfo = { SendAddonMessage = function(prefix, text, channel) sent[#sent + 1] = text .. "@" .. channel end }
    local cvars = { useMaxFPSBk = "1", maxFPSBk = "30", useMaxFPS = "0", maxFPS = "200" }
    C_CVar = nil
    GetCVar = function(k) return cvars[k] end

    -- The background cap, and a frame rate held at it.
    assert(A.BackgroundCap() == 30, "the background cap")
    cvars.useMaxFPS, cvars.maxFPS = "1", "30"
    assert(A.BackgroundCap() == nil, "a foreground cap as low cannot be told apart")
    cvars.useMaxFPS = "0"
    assert(A.Backgrounded({ 30, 29.8, 30.1, 30, 29.9 }, 30), "held at the cap")
    assert(not A.Backgrounded({ 30, 29.8, 45, 30, 29.9 }, 30), "a frame rate that moves is played")
    assert(not A.Backgrounded({ 30, 30 }, 30), "not long enough")
    -- The character's own: "here" now and every 10 seconds, "away" once at the cap, back at once.
    A:Tick({ 60, 61, 59, 60, 60 }, 100)
    assert(sent[#sent] == "H@PARTY", tostring(sent[#sent]))
    local n = #sent
    A:Tick({ 60, 61, 59, 60, 60 }, 105)
    assert(#sent == n, "not again before 10 seconds")
    A:Tick({ 60, 61, 59, 60, 60 }, 110)
    assert(#sent == n + 1 and sent[#sent] == "H@PARTY", "the heartbeat")
    A:Tick({ 30, 30, 30, 30, 30 }, 111)
    assert(sent[#sent] == "A@PARTY", "away")
    A:Tick({ 30, 30, 30, 30, 30 }, 112)
    assert(#sent == n + 2, "said once")
    A:Tick({ 30, 30, 30, 30, 60 }, 113)
    assert(sent[#sent] == "H@PARTY", "back")
    -- Sharing off: "O" once, then nothing.
    FG:Save("awayShare", false)
    A:Tick({}, 114)
    assert(sent[#sent] == "O@PARTY", "stops sharing")
    n = #sent
    A:Tick({}, 130)
    assert(#sent == n, "nothing more")
    FG:Save("awayShare", true)

    -- The others: a member who says "away" is shown so; one heard "here" goes out after 25 s of silence.
    A:Heard("Thrall", "H", 200)
    A:Heard("Jaina", "H", 200)
    A:Heard("Me", "A", 200)
    assert(not A.Is("Thrall") and not A.Is("Me"), "here, and never ourselves")
    A:Heard("Thrall", "A", 201)
    assert(A.Is("Thrall") and A.Is("party1"), "away, by name and by unit")
    A:Check(220)
    assert(not A.Is("Jaina"), "20 s of silence is not out yet")
    A:Check(226)
    assert(A.Is("Jaina"), "25 s of silence in fullscreen")
    -- A loading screen is not being out; nor is being offline.
    A:Heard("Jaina", "L", 227)
    A:Check(300)
    assert(not A.Is("Jaina"), "loading")
    online = false
    assert(not A.Is("Thrall"), "offline")
    online = true
    local list = A.List()
    assert(#list == 1 and list[1].name == "Thrall" and list[1].unit == "party1", "the list")

    -- Shown: on the party frame's portrait, over the head, in the party lines, above the guide.
    PartyMemberFrame1 = CreateFrame("Button", "PartyMemberFrame1", UIParent)
    PartyMemberFrame1.unit = "party1"
    PartyMemberFrame1.portrait = PartyMemberFrame1:CreateTexture()
    local plate = CreateFrame("Frame", nil, UIParent)
    C_NamePlate = { GetNamePlateForUnit = function(u) return u == "nameplate1" and plate or nil end }
    units.nameplate1 = "Thrall"
    A:Show()
    local mark = A.Mark(PartyMemberFrame1)
    assert(mark:IsShown() and mark.text.text == FG.T("AFK"), "on the party frame")
    assert(A.Mark(plate):IsShown(), "over the head")
    -- A complete quest is sent as finished even when its objective still reads 0/1 (quest 4287).
    do
        local QL, was = FG.QuestLog, {}
        for _, k in ipairs({ "GetNumQuestLogEntries", "GetInfo", "GetQuestObjectives", "IsComplete" }) do
            was[k] = QL[k]
        end
        QL.GetNumQuestLogEntries = function() return 1 end
        QL.GetInfo = function() return { questID = 4287, isHeader = false } end
        QL.GetQuestObjectives = function() return { { finished = false, numFulfilled = 0, numRequired = 1 } } end
        QL.IsComplete = function() return true end
        assert(FG.Party.Encode()[1] == "4287:x", "complete quest sent as finished")
        QL.IsComplete = function() return false end
        assert(FG.Party.Encode()[1] == "4287:0", "incomplete quest keeps its count")
        for k, v in pairs(was) do
            QL[k] = v
        end
    end
    FG.Party.progress.Thrall = { [1963] = { "2" } }
    local members = FG.Party:Members(1963, 1, 5)
    assert(members[1] and members[1].away == true, "the party line's member")
    assert(FG.Party:Suffix(1963, 1, 5):find("Thrall " .. FG.T("AFK"), 1, true), FG.Party:Suffix(1963, 1, 5))
    for message in pairs(PathwrightDB.errors or {}) do
        assert(not message:find("^away"), message)
    end
    -- Back: everything goes.
    A:Heard("Thrall", "H", 301)
    assert(not mark:IsShown() and not A.Mark(plate):IsShown(), "gone once back")
    assert(FG.Party:Members(1963, 1, 5)[1].away == false, "the party line too")
    -- Showing off: nothing shown.
    A:Heard("Thrall", "A", 302)
    FG:Save("awayShow", false)
    A:Show()
    assert(not A.Is("Thrall") and not mark:IsShown(), "not shown when off")
    FG:Save("awayShow", true)
    -- Left the group: forgotten.
    units.party1, units.nameplate1 = nil, nil
    A:Check(303)
    assert(A.members.Thrall == nil, "forgotten")

    FG.Party.progress.Thrall = nil
    A.members = {}
    UnitExists, UnitName, UnitIsConnected, UnitIsPlayer = real.exists, real.name, real.connected, real.isPlayer
    IsInGroup, IsInRaid, C_ChatInfo, GetCVar, C_CVar = real.group, real.raid, real.chat, real.cvar, real.cCVar
    C_NamePlate, Ambiguate, PartyMemberFrame1, SetPortraitTexture =
        real.plate, real.ambiguate, real.frame, real.portraitTexture
    print("tabbed out ok")
end)()
-- Following: the game says whom the character follows; the group's Pathwright users hear it.
;
(function()
    local F = FG.Follow
    local real = {
        exists = UnitExists,
        name = UnitName,
        isPlayer = UnitIsPlayer,
        group = IsInGroup,
        raid = IsInRaid,
        chat = C_ChatInfo,
        plate = C_NamePlate,
        ambiguate = Ambiguate,
        frame = PartyMemberFrame1,
        frame2 = PartyMemberFrame2,
        portraitTexture = SetPortraitTexture,
        fullName = GetUnitName,
    }
    local units = { player = "Me", party1 = "Thrall", party2 = "Jaina" }
    UnitExists = function(u) return units[u] ~= nil end
    UnitName = function(u) return units[u] end
    GetUnitName = function(u) return units[u] end
    UnitIsPlayer = function(u) return units[u] ~= nil end
    IsInGroup = function() return true end
    IsInRaid = function() return false end
    Ambiguate = function(n) return (n:gsub("%-.*", "")) end
    SetPortraitTexture = function(tex, unit) tex.unit = unit end
    local sent = {}
    C_ChatInfo = {
        SendAddonMessage = function(prefix, text, channel) sent[#sent + 1] = prefix .. ":" .. text .. "@" .. channel end,
    }
    PartyMemberFrame1 = CreateFrame("Button", "PartyMemberFrame1", UIParent)
    PartyMemberFrame1.unit = "party1"
    PartyMemberFrame2 = CreateFrame("Button", "PartyMemberFrame2", UIParent)
    PartyMemberFrame2.unit = "party2"
    local plate = CreateFrame("Frame", nil, UIParent)
    C_NamePlate = { GetNamePlateForUnit = function(u) return u == "nameplate1" and plate or nil end }
    units.nameplate1 = "Thrall"

    -- We follow Thrall: told to the group, his portrait above the guide, "Following" on him.
    fire("AUTOFOLLOW_BEGIN", "Thrall")
    assert(F.following == "Thrall", "following")
    assert(sent[#sent] == "PWFOLLOW1:FThrall@PARTY", tostring(sent[#sent]))
    local shown = F.Shown()
    assert(#shown == 1 and shown[1].unit == "party1" and shown[1].label == FG.T("Following"), "shown")
    assert(F.Bar() and F.Bar():IsShown(), "the bar")
    assert(F.Portraits[1].face.unit == "party1", "his portrait")
    assert(
        F.Badge(PartyMemberFrame1):IsShown() and F.Badge(PartyMemberFrame1).text.text == FG.T("Following"),
        "on his frame"
    )
    assert(F.Badge(plate):IsShown(), "over his head")
    assert(not F.Badge(PartyMemberFrame2):IsShown(), "not on Jaina")
    -- Stops: told, and gone.
    fire("AUTOFOLLOW_END")
    assert(F.following == nil and sent[#sent] == "PWFOLLOW1:S@PARTY", "stopped")
    assert(not F.Bar():IsShown() and not F.Badge(PartyMemberFrame1):IsShown(), "gone")

    -- Jaina follows us: her portrait, "Follows you" on her. Following Thrall instead is not shown.
    fire("CHAT_MSG_ADDON", "PWFOLLOW1", "FMe", "PARTY", "Jaina-Realm")
    shown = F.Shown()
    assert(#shown == 1 and shown[1].name == "Jaina" and shown[1].label == FG.T("Follows you"), "follows us")
    assert(
        F.Badge(PartyMemberFrame2):IsShown() and F.Badge(PartyMemberFrame2).text.text == FG.T("Follows you"),
        "on her frame"
    )
    fire("CHAT_MSG_ADDON", "PWFOLLOW1", "FThrall", "PARTY", "Jaina-Realm")
    assert(#F.Shown() == 0 and not F.Badge(PartyMemberFrame2):IsShown(), "she follows another")
    fire("CHAT_MSG_ADDON", "PWFOLLOW1", "FMe", "PARTY", "Jaina-Realm")
    fire("CHAT_MSG_ADDON", "PWFOLLOW1", "S", "PARTY", "Jaina-Realm")
    assert(#F.Shown() == 0, "she stopped")
    -- Settings: sharing off says nothing; showing off shows nothing.
    FG:Save("followShare", false)
    local n = #sent
    fire("AUTOFOLLOW_BEGIN", "Thrall")
    assert(#sent == n, "not told")
    FG:Save("followShow", false)
    F:Show()
    assert(#F.Shown() == 0 and not F.Bar():IsShown(), "not shown")
    FG:Save("followShow", true)
    FG:Save("followShare", true)
    fire("AUTOFOLLOW_END")
    -- Someone not in the group: the bar still shows them, without a portrait of a unit.
    fire("AUTOFOLLOW_BEGIN", "Stranger")
    shown = F.Shown()
    assert(#shown == 1 and shown[1].unit == nil, "a stranger")
    fire("AUTOFOLLOW_END")
    for message in pairs(PathwrightDB.errors or {}) do
        assert(not message:find("^follow"), message)
    end

    F.heard = {}
    UnitExists, UnitName, UnitIsPlayer, GetUnitName = real.exists, real.name, real.isPlayer, real.fullName
    IsInGroup, IsInRaid, C_ChatInfo = real.group, real.raid, real.chat
    C_NamePlate, Ambiguate, SetPortraitTexture = real.plate, real.ambiguate, real.portraitTexture
    PartyMemberFrame1, PartyMemberFrame2 = real.frame, real.frame2
    print("following shown ok")
end)()

-- Importing a guide: a button in the settings window and in the Guides window.
;(function()
    local realOpen, opened = FG.Import.Open, 0
    FG.Import.Open = function() opened = opened + 1 end
    FG.SettingsWindow:Open()
    local f = FG.SettingsWindow:HelpTexts()
    assert(f.import, "an import button in the settings window")
    f.import:GetScript("OnClick")(f.import, "LeftButton")
    assert(opened == 1, "it opens the import window")
    local realAsk, asked = FG.Import.AskClear, 0
    FG.Import.AskClear = function() asked = asked + 1 end
    assert(f.clearImported, "a delete button in the settings window")
    f.clearImported:GetScript("OnClick")(f.clearImported, "LeftButton")
    assert(asked == 1, "it asks to delete the imported guides")
    FG.Import.AskClear = realAsk
    if not FG.GuideBrowser:IsShown() then FG.GuideBrowser:Toggle() end
    assert(FG.GuideBrowser:IsShown(), "the Guides window")
    FG.GuideBrowser:Toggle()
    FG.Import.Open = realOpen
    print("import guide button ok")
end)()

-- Nathanos' Chest gives two things, and taking the Crusader documents first loses the Rotten Apple:
-- the step that opens it says which to take first.
;(function()
    for _, file in ipairs({ "WesternEasternPlaguelands5658", "EasternPlaguelands" }) do
        local registered
        local register = FG.Builtin.Register
        FG.Builtin.Register = function(d) registered = d end
        assert(loadfile("addon/Pathwright_Guide/Builtin/" .. file .. ".lua"))()
        FG.Builtin.Register = register
        local said
        for _, step in ipairs(registered.steps) do
            if step.q == 6146 and step.k == "objective" then
                for _, note in ipairs(step.nt or {}) do
                    said = said or note.t:find("take the Rotten Apple first", 1, true)
                end
            end
        end
        assert(said, file .. ": the chest step says to take the apple first")
    end
    print("Nathanos' Chest loot order ok")
end)()

-- Onyxia Attunement: it opens on the note that names the guide to do first; ticked off, it goes on
-- to Emberstrife for a character who did Oculus Illusions, and passes all of it for one who did not.
;(function()
    local registered
    local register = FG.Builtin.Register
    FG.Builtin.Register = function(d) registered = d end
    assert(loadfile("addon/Pathwright_Guide/Builtin/OnyxiaAttunement.lua"))()
    FG.Builtin.Register = register
    assert(registered.dungeon, "listed with the dungeon guides")
    local level = UnitLevel
    UnitLevel = function() return 60 end
    for _, did in ipairs({ true, false }) do
        local name = "builtin-onyxia-" .. tostring(did)
        FG.Routes[name] = FG.Builtin.Expand(registered, 1)
        completed[6569] = did or nil
        FG.Guide:Choose(name)
        assert(char.guide.route == name and char.guide.step == 1, "it opens on the first step")
        local steps = FG.Routes[name].steps
        assert(steps[1].k == "note" and steps[1].nt[1].t:find("Blackrock Spire guide", 1, true), "the lead-in")
        FG.Guide:ToggleSkip(1)
        FG.Guide:Advance()
        local now = steps[char.guide.step]
        if did then
            assert(now and now.k == "accept" and now.q == 6570, "on to Emberstrife, step " .. char.guide.step)
        else
            assert(char.guide.step > #steps, "passed without the lead-in, step " .. char.guide.step)
        end
        FG.Guide:CloseTab(name)
        FG.Routes[name] = nil
    end
    completed[6569], UnitLevel = nil, level
    print("Onyxia Attunement guide ok")
end)()
