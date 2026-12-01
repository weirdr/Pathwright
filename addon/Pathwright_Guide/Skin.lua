-- Look of the addon's frames, decided in one place: Pathwright's own (a theme's colors, the
-- setting `uiTheme`) or, with the setting `suiteSkin`, the style of a loaded UI suite (ElvUI,
-- EllesmereUI, SpartanUI); skins registered through PathwrightAPI apply on top. A theme is
-- applied at once (Skin:Apply): the colors are one table changed in place, and every texture and
-- text painted with one of them is repainted. The suite's style is read when frames are created:
-- changing it needs a /reload.
--
-- Frame kinds: "window" (the guide: full card or minimal strip), "panel" (secondary boxes: quest
-- tracker, the minimal mode's next steps and labels), "button" (a text button), "icon" (a quest
-- item button: `.icon`, maybe `.cooldown`). Windows may have `.title`.

local FG = Pathwright

local Skin = { frames = {} }
FG.Skin = Skin

local external = {}
-- What styled each frame already: frame -> { [style name] = true }.
local done = setmetatable({}, { __mode = "k" })

--- A field the addon set on a frame (not one of its methods).
local function field(frame, key) return rawget(frame, key) end

--- r, g, b of "rrggbb".
local function rgb(hex)
    return { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255 }
end

-- Colors (r, g, b), the app's: its night-blue theme, or its light one, the parchment (a soft
-- yellowed ground, darker inks so that the texts stay readable on it).
local PALETTES = {
    dark = {
        bg = { 0.035, 0.067, 0.122 },
        edge = { 0.137, 0.204, 0.31 },
        line = { 0.082, 0.137, 0.227 },
        blue = { 0.227, 0.302, 1 },
        cyan = { 0.122, 0.659, 0.847 },
        accent = { 0.49, 0.553, 1 },
        text = { 1, 1, 1 },
        text2 = { 0.729, 0.769, 0.839 },
        muted = { 0.494, 0.545, 0.639 },
        dim = { 0.365, 0.416, 0.51 },
        gold = { 1, 0.82, 0 },
        green = { 0.29, 0.871, 0.502 },
        orange = { 1, 0.565, 0.251 },
        red = { 1, 0.4, 0.3 },
        purple = { 0.69, 0.486, 1 },
        lightBlue = { 0.5, 0.827, 0.941 },
        -- The XP bar: its empty part and the XP.
        xpTrack = { 0.016, 0.035, 0.071 },
        xp = { 0.616, 0.361, 1 },
    },
}
local LIGHT = {
    -- An old paper, a little yellow; amber where the other themes have blue (the step under
    -- way, the top line, the links, the XP).
    parchemin = {
        bg = "efe2c4",
        edge = "b9a47c",
        line = "e2d1ac",
        blue = "b8691e",
        cyan = "d9a441",
        accent = "8a4512",
        text = "2a2219",
        text2 = "4d4334",
        muted = "5f5341",
        dim = "7a6c58",
        gold = "7f4f00",
        green = "26672e",
        orange = "a0430a",
        red = "a63128",
        purple = "7d3f86",
        lightBlue = "2f6358",
        xpTrack = "dcc9a2",
        xp = "b5621b",
    },
}
for name, hexes in pairs(LIGHT) do
    local palette = { blue = PALETTES.dark.blue, cyan = PALETTES.dark.cyan, light = true }
    for key, hex in pairs(hexes) do
        palette[key] = rgb(hex)
    end
    PALETTES[name] = palette
end

-- More dark themes, each a ground and its own accents where the first has blue (`blue`: the step
-- under way, the top line; `accent`: links, the tab chosen; `cyan`: a second accent). The colors
-- that say something (gold, green, orange, red) keep their meaning and shift a little.
local DARK = {
    -- Neutral charcoal, one orange accent.
    ember = {
        bg = "1c1c1c", edge = "454545", line = "333333", blue = "f26a1b", cyan = "ffb347", accent = "ff9a52",
        text = "f0f0f0", text2 = "c4c4c4", muted = "949494", dim = "6e6e6e", gold = "ffc233", green = "3fd65a",
        orange = "ff9040", red = "ff6b57", purple = "c58cff", lightBlue = "ffc48a", xpTrack = "0e0e0e", xp = "f26a1b",
    },
    -- Near-black indigo, violet and blue.
    twilight = {
        bg = "0c0c1b", edge = "34346a", line = "1f1f42", blue = "7c4dff", cyan = "4f8dff", accent = "b79cff",
        text = "f1efff", text2 = "c2bfe0", muted = "8f8cb5", dim = "6a6790", gold = "ffd166", green = "4ade80",
        orange = "ff9d57", red = "ff6b7a", purple = "c58cff", lightBlue = "9cc2ff", xpTrack = "06060f", xp = "9d6bff",
    },
    -- Dark oxblood, crimson and brass.
    warchief = {
        bg = "170c0c", edge = "552525", line = "331919", blue = "b3261e", cyan = "d9a441", accent = "ff8a70",
        text = "f7eeea", text2 = "d6bfb8", muted = "a68a83", dim = "7d645e", gold = "f0c14b", green = "5fd67f",
        orange = "ff9d4d", red = "ff7a6b", purple = "d19cff", lightBlue = "ffc2a8", xpTrack = "0b0505", xp = "d43d2f",
    },
    -- Deep forest, a teal accent kept apart from the green of what is done.
    jade = {
        bg = "0b1614", edge = "2a4a47", line = "172d2b", blue = "14806f", cyan = "7fb2ff", accent = "5fd9c4",
        text = "eef7f4", text2 = "b9cfca", muted = "84a39d", dim = "5f7d77", gold = "f2cf5b", green = "7be05a",
        orange = "ff9d4d", red = "ff7566", purple = "c5a3ff", lightBlue = "9be8da", xpTrack = "050c0b", xp = "2fbf9f",
    },
    -- Graphite, a single gold accent.
    slate = {
        bg = "121416", edge = "3a4047", line = "262a2f", blue = "d9a520", cyan = "9aa7b3", accent = "f0c64f",
        text = "f4f5f6", text2 = "c2c7cc", muted = "8d949b", dim = "666d74", gold = "f0c64f", green = "4fd68a",
        orange = "ff9550", red = "ff6f61", purple = "c3a6ff", lightBlue = "c9d3dc", xpTrack = "090a0b", xp = "d9a520",
    },
}
for name, hexes in pairs(DARK) do
    local palette = {}
    for key, hex in pairs(hexes) do
        palette[key] = rgb(hex)
    end
    PALETTES[name] = palette
end
Skin.Palettes = PALETTES

--- "rrggbb" as typed by a player ("#1C1C1C", "1c1c1c", "abc"), nil when it is not a color.
function Skin.ParseHex(text)
    local hex = type(text) == "string" and text:gsub("^%s*#?", ""):gsub("%s+$", ""):lower() or ""
    if #hex == 3 and hex:match("^%x%x%x$") then hex = hex:gsub("%x", "%0%0") end
    if #hex ~= 6 or not hex:match("^%x%x%x%x%x%x$") then return nil end
    return hex
end

local function Mix(a, b, t) return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t } end

--- How light a color is, 0 to 1.
local function Luma(c) return 0.299 * c[1] + 0.587 * c[2] + 0.114 * c[3] end
Skin.Luma = Luma

--- The player's own theme from three colors ("rrggbb": the ground, the accent, the texts): the
--- edges, lines and quieter texts are worked out from them; the colors that say something are
--- the dark themes' on a dark ground, the parchment's on a light one. A text too close to the
--- ground to be read becomes white or near black, so that a theme cannot hide its own texts.
function Skin.CustomPalette(bgHex, accentHex, textHex)
    local bg = rgb(Skin.ParseHex(bgHex) or "101418")
    local accent = rgb(Skin.ParseHex(accentHex) or "e0903a")
    local text = rgb(Skin.ParseHex(textHex) or "f2f2f2")
    local light = Luma(bg) > 0.5
    if math.abs(Luma(text) - Luma(bg)) < 0.4 then text = light and { 0.1, 0.1, 0.1 } or { 0.96, 0.96, 0.96 } end
    -- An accent as dark (or as light) as the ground would vanish on it: pulled toward the text.
    if math.abs(Luma(accent) - Luma(bg)) < 0.15 then accent = Mix(accent, text, 0.45) end
    local base = light and PALETTES.parchemin or PALETTES.dark
    return {
        light = light or nil,
        bg = bg,
        edge = Mix(bg, text, 0.24),
        line = Mix(bg, text, 0.13),
        blue = accent,
        cyan = Mix(accent, text, 0.5),
        accent = Mix(accent, text, 0.3),
        text = text,
        text2 = Mix(text, bg, 0.25),
        muted = Mix(text, bg, 0.45),
        dim = Mix(text, bg, 0.6),
        gold = base.gold,
        green = base.green,
        orange = base.orange,
        red = base.red,
        purple = base.purple,
        lightBlue = Mix(accent, text, 0.5),
        xpTrack = Mix(bg, light and text or { 0, 0, 0 }, light and 0.12 or 0.5),
        xp = accent,
    }
end

--- The palette of theme `name` ("custom": from the player's three colors), the first one's when
--- it is unknown.
function Skin.Palette(name)
    if name == "custom" then
        return Skin.CustomPalette(FG:Get("customBg"), FG:Get("customAccent"), FG:Get("customText"))
    end
    return PALETTES[name] or PALETTES.dark
end

-- The setting `uiTheme` (from the app's Config.lua). `Skin.colors` is a table of its own, never
-- a theme's: a change of theme writes the new colors into it (Skin:Apply), so that whoever kept
-- the table, or one of its colors, has the new ones.
local chosen = FG:Get("uiTheme")
Skin.theme = (chosen == "custom" or PALETTES[chosen]) and chosen or "dark"
Skin.colors = {}
Skin.worldColors = {}
local world = Skin.worldColors
-- The colors as they were when the addon loaded: a file that copied their numbers then still
-- paints with them, and is given the theme's instead (Track).
local loaded = {}

local COLOR_KEYS = {
    "bg", "edge", "line", "text", "text2", "muted", "dim", "blue", "accent", "cyan", "gold", "green", "orange", "red",
    "purple", "lightBlue", "xpTrack", "xp",
}

--- Write the colors of `from` into `into`, color by color, keeping its tables.
local function Pour(into, from)
    for _, key in ipairs(COLOR_KEYS) do
        local c, t = from[key], into[key]
        if not t then
            t = {}
            into[key] = t
        end
        t[1], t[2], t[3] = c[1], c[2], c[3]
    end
end

-- Over the game world (the compass, the arrow, the mark over an NPC, the map's pins): the first
-- theme's light inks, which read on any ground, with the theme's own accents in place of its
-- blue (the parchment's amber; a custom theme's accent, lightened when it is a dark one).
local WORLD_AMBER = { blue = "c46a1c", cyan = "f2b445", accent = "f0a948", lightBlue = "f5c76a" }

--- The colors of theme `name` into `Skin.colors` and the world's.
local function Load(name)
    local palette = Skin.Palette(name)
    Pour(Skin.colors, palette)
    Skin.light = palette.light == true
    Pour(world, PALETTES.dark)
    if name == "parchemin" then
        for key, hex in pairs(WORLD_AMBER) do
            local c = rgb(hex)
            world[key][1], world[key][2], world[key][3] = c[1], c[2], c[3]
        end
    elseif name ~= "dark" then
        for _, key in ipairs({ "blue", "cyan", "accent", "lightBlue" }) do
            local c = Skin.colors[key]
            -- Seen against the world, not the theme's ground: never darker than a mid tone.
            if Luma(c) < 0.45 then c = Mix(c, { 1, 1, 1 }, 0.4) end
            world[key][1], world[key][2], world[key][3] = c[1], c[2], c[3]
        end
    end
end
Load(Skin.theme)
Pour(loaded, Skin.colors)

-- What is painted with the theme ----------------------------------------------------------------
-- A texture or a text given one of the theme's colors is remembered with the color's name, by
-- what it was last painted with: its color (SetColorTexture), its tint (SetVertexColor), its ink
-- (SetTextColor), a frame's ground and edge. The name is told from the numbers, so that the many
-- places that paint by hand (a row turning green, a button under the mouse) are followed too. A
-- color that is none of the theme's (a mix, a class color) is left to whoever painted it.
local tracked = setmetatable({}, { __mode = "k" })
local gradients = setmetatable({}, { __mode = "k" })
local repainting = false
local PAINTS = { "SetColorTexture", "SetVertexColor", "SetTextColor", "SetBackdropColor", "SetBackdropBorderColor" }

local function Near(c, r, g, b)
    return math.abs(c[1] - r) < 0.002 and math.abs(c[2] - g) < 0.002 and math.abs(c[3] - b) < 0.002
end

--- The name of the color r, g, b in `colors` (`prefer`: the name it had, when it still is).
local function NameIn(colors, r, g, b, prefer)
    if prefer and Near(colors[prefer], r, g, b) then return prefer end
    for _, key in ipairs(COLOR_KEYS) do
        if Near(colors[key], r, g, b) then return key end
    end
    return nil
end

local function Painted(region, method, r, g, b, a)
    local rec = tracked[region]
    if repainting or not rec or rec.own then return end
    if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then
        rec[method] = nil
        return
    end
    -- A tint of plain white or black resets an icon: not the theme's text or ground.
    if method == "SetVertexColor" and ((r == 1 and g == 1 and b == 1) or (r == 0 and g == 0 and b == 0)) then
        rec[method] = nil
        return
    end
    local was = rec[method]
    local key, inWorld, stale
    if rec.world then
        -- Over the game world: the world's colors, else the theme's.
        key, inWorld = NameIn(world, r, g, b, was and was.world and was.key), true
        if not key then
            key, inWorld = NameIn(Skin.colors, r, g, b, was and not was.world and was.key), false
        end
    else
        key, inWorld = NameIn(Skin.colors, r, g, b, was and was.key), false
        if not key then
            -- Numbers copied when the addon loaded: the color they were then.
            key, stale = NameIn(loaded, r, g, b), true
        end
    end
    if not key then
        rec[method] = nil
        return
    end
    rec[method] = { key = key, world = inWorld, alpha = a }
    if stale then
        local c = (inWorld and world or Skin.colors)[key]
        if not Near(c, r, g, b) then
            repainting = true
            if a == nil then region[method](region, c[1], c[2], c[3]) else region[method](region, c[1], c[2], c[3], a) end
            repainting = false
        end
    end
end

--- The color `a` mixed with `b` by `t` (names of the theme's colors, or r, g, b tables): shades
--- worked out from the theme, for the fades of the leaderboard and of the feedback window.
function Skin.Blend(a, b, t)
    a = type(a) == "table" and a or Skin.colors[a]
    b = type(b) == "table" and b or Skin.colors[b]
    return Mix(a, b, t)
end

--- The theme's ground, deeper by `t`: toward black on a dark theme, a little toward the text's
--- ink on a light one (which stays light).
function Skin.Deep(t)
    if Skin.light then return Mix(Skin.colors.bg, Skin.colors.text, t * 0.18) end
    return Mix(Skin.colors.bg, { 0, 0, 0 }, t)
end

--- A color of the theme lighter (`t` above 0) or darker (below).
function Skin.Tone(name, t)
    local c = Skin.colors[name]
    if t >= 0 then return Mix(c, { 1, 1, 1 }, t) end
    return Mix(c, { 0, 0, 0 }, -t)
end

--- `region` draws its colors itself (a fade): what it is painted with is not followed.
function Skin:Own(region)
    self:Track(region)
    tracked[region].own = true
    return region
end

local appliers = {}
--- Call `fn` after each change of theme, once the colors are the new ones: for what draws
--- itself from them (fades).
function Skin:OnApply(fn) appliers[#appliers + 1] = fn end

--- Follow what `region` (a texture, a text, a frame with a backdrop) is painted with: when it
--- is a color of the theme, it changes with the theme. `inWorld`: its colors are the world's.
--- Safe to call again.
function Skin:Track(region, inWorld)
    if not region or tracked[region] then return region end
    tracked[region] = { world = inWorld == true or self.colors == world or nil }
    for _, method in ipairs(PAINTS) do
        if region[method] then
            if hooksecurefunc then
                hooksecurefunc(region, method, function(r, ...) Painted(r, method, ...) end)
            else
                local plain = region[method]
                region[method] = function(r, ...)
                    plain(r, ...)
                    Painted(r, method, ...)
                end
            end
        end
    end
    return region
end

--- The setting's theme, or the player's own colors, changed: every color takes its new numbers,
--- and what was painted with one is painted again. The windows then redraw (the setting's other
--- listeners), which repaints what follows their state.
function Skin:Apply(name)
    name = (name == "custom" or PALETTES[name]) and name or "dark"
    local wasLight = Skin.light
    Skin.theme = name
    Load(name)
    repainting = true
    for region, rec in pairs(tracked) do
        for _, method in ipairs(PAINTS) do
            local paint = rec[method]
            if paint then
                local c = (paint.world and world or Skin.colors)[paint.key]
                if paint.alpha == nil then
                    pcall(region[method], region, c[1], c[2], c[3])
                else
                    pcall(region[method], region, c[1], c[2], c[3], paint.alpha)
                end
            end
        end
    end
    repainting = false
    for texture, how in pairs(gradients) do
        if how.accent then
            how.skin:AccentLine(texture)
        else
            how.skin:Gradient(texture, how.color, how.a1, how.a2)
        end
    end
    Skin:Restyle()
    for _, fn in ipairs(appliers) do
        pcall(fn)
    end
    if FG.GuideBrowser and FG.GuideBrowser:IsShown() then FG.GuideBrowser:Fill() end
    if FG.Stats and FG.Stats.board and FG.Stats.board:IsShown() and FG.Stats.FillBoard then FG.Stats:FillBoard() end
    -- A light ground after a dark one (or the reverse) also changes the outlines of the texts
    -- over the world and the arrow's drawing, which are made once.
    if wasLight ~= Skin.light and FG.Options and FG.Options.AskReload then FG.Options.AskReload() end
end

FG:OnSetting("uiTheme", function(name) Skin:Apply(name) end)
for _, key in ipairs({ "customBg", "customAccent", "customText" }) do
    FG:OnSetting(key, function()
        if Skin.theme == "custom" then Skin:Apply("custom") end
    end)
end

--- The same methods with the world's colors and shadowed texts (outlined on the parchment,
--- whose compass has a lighter veil).
function Skin:World()
    local w = setmetatable({ colors = world }, { __index = Skin })
    local flags = Skin.light and "OUTLINE" or nil
    w.FontObject = function(size, f) return Skin.FontObject(size, f or flags, true) end
    return w
end

--- A game color ("rrggbb": a quest's difficulty, a step's kind) readable on the theme's ground:
--- as is on the dark one, half mixed with the text's ink on a light one.
function Skin.Ink(hex)
    if not Skin.light then return hex end
    local c, t = rgb(hex), Skin.colors.text
    return string.format("%02x%02x%02x", (c[1] + t[1]) / 2 * 255, (c[2] + t[2]) / 2 * 255, (c[3] + t[3]) / 2 * 255)
end

--- "|cffrrggbb" of a color of `Skin.colors`.
function Skin.Hex(name)
    local c = Skin.colors[name]
    return string.format("|cff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255)
end

local WHITE = "Interface\\Buttons\\WHITE8x8"
Skin.WHITE = WHITE

--- A flat texture of a color of `Skin.colors` (or r, g, b), with alpha.
function Skin:Fill(parent, layer, color, alpha)
    local t = self:Track(parent:CreateTexture(nil, layer or "ARTWORK"))
    local c = type(color) == "table" and color or self.colors[color]
    t:SetColorTexture(c[1], c[2], c[3], alpha or 1)
    return t
end

--- Left-to-right fade of a color (alpha `a1` to `a2`); a flat texture of the mean alpha where the
--- client has no gradients.
function Skin:Gradient(texture, color, a1, a2)
    local c = type(color) == "table" and color or self.colors[color]
    -- Drawn again with the theme's colors when it changes; its white ground is its own.
    if type(color) == "string" then gradients[texture] = { skin = self, color = color, a1 = a1, a2 = a2 } end
    if tracked[texture] then tracked[texture].own = true end
    texture:SetColorTexture(1, 1, 1, 1)
    local ok = CreateColor
        and texture.SetGradient
        and pcall(
            texture.SetGradient,
            texture,
            "HORIZONTAL",
            CreateColor(c[1], c[2], c[3], a1),
            CreateColor(c[1], c[2], c[3], a2)
        )
    if not ok then texture:SetColorTexture(c[1], c[2], c[3], (a1 + a2) / 2) end
end

--- The app's blue to cyan line (the top of the guide).
function Skin:AccentLine(texture)
    gradients[texture] = { skin = self, accent = true }
    if tracked[texture] then tracked[texture].own = true end
    texture:SetColorTexture(1, 1, 1, 1)
    local b, c = self.colors.blue, self.colors.cyan
    local ok = CreateColor
        and texture.SetGradient
        and pcall(
            texture.SetGradient,
            texture,
            "HORIZONTAL",
            CreateColor(b[1], b[2], b[3], 1),
            CreateColor(c[1], c[2], c[3], 1)
        )
    if not ok then texture:SetColorTexture(b[1], b[2], b[3], 1) end
end

-- Fonts: the game's font (each client's own, so every language shows) unless the player chose
-- another (the setting `uiFont`), in a few sizes, shadowed.
local fonts = {}
--- Every font object made: { font, size, flags }, given another face when the setting changes.
local made = {}
--- The font strings that went through Font (theirs changes with the setting), and those a UI
--- suite wrote its font on: the game then keeps that text's face whatever font object it has, so
--- another face is to be written on the text itself.
local texts = setmetatable({}, { __mode = "k" })
local pinned = setmetatable({}, { __mode = "k" })
--- The size last asked for a text through Resize: text -> size and flags.
local sized = setmetatable({}, { __mode = "k" })

-- The fonts to choose from are those the player's addons share through LibSharedMedia (the
-- library most addons list their fonts in: the game's own are there too, each client's own
-- files). Without it, the game's four, on the clients whose language they can write.
local GAME_FONTS = {
    { "Arial Narrow", "Fonts\\ARIALN.TTF" },
    { "Friz Quadrata TT", "Fonts\\FRIZQT__.TTF" },
    { "Morpheus", "Fonts\\MORPHEUS.TTF" },
    { "Skurri", "Fonts\\SKURRI.TTF" },
}
local OTHER_ALPHABETS = { ruRU = true, koKR = true, zhCN = true, zhTW = true }

local function Media() return LibStub and LibStub("LibSharedMedia-3.0", true) or nil end

local function GameFonts()
    if OTHER_ALPHABETS[GetLocale and GetLocale() or "enUS"] then return {} end
    return GAME_FONTS
end

--- The names of the fonts to choose from, in order.
function Skin.Fonts()
    local names = {}
    local media = Media()
    local ok, list = pcall(function() return media and media:List("font") end)
    if ok and type(list) == "table" then
        for _, name in ipairs(list) do
            if type(name) == "string" then names[#names + 1] = name end
        end
    else
        for _, font in ipairs(GameFonts()) do
            names[#names + 1] = font[1]
        end
    end
    return names
end

--- The file of font `name` (the one chosen in the settings when nil). Nil for the game's own
--- font: none chosen, or one that is no longer there (its addon is gone).
function Skin.FontFile(name)
    if name == nil then name = FG:Get("uiFont") end
    if type(name) ~= "string" or name == "" then return nil end
    local media = Media()
    local ok, path = pcall(function() return media and media:Fetch("font", name, true) end)
    if ok and type(path) == "string" and path ~= "" then return path end
    for _, font in ipairs(GameFonts()) do
        if font[1] == name then return font[2] end
    end
    return nil
end

--- Give a font object this face; the game's own when the file cannot be read.
local function Face(font, path, size, flags)
    local game = GameFontNormal:GetFont()
    if not path or font:SetFont(path, size, flags) == false or not font:GetFont() then
        font:SetFont(game, size, flags)
    end
end

--- Font object of `size` (and `flags`), cached.
function Skin.FontObject(size, flags, shadowed)
    shadowed = shadowed or not Skin.light
    local key = size .. (flags or "") .. (shadowed and "" or "flat")
    if fonts[key] then return fonts[key] end
    if not CreateFont or not GameFontNormal then return "GameFontHighlightSmall" end
    local font = CreateFont("PathwrightFont" .. key:gsub("%W", ""))
    Face(font, Skin.FontFile(), size, flags or "")
    made[#made + 1] = { font = font, size = size, flags = flags or "" }
    -- A dark shadow under the light texts; none under the dark inks of a light theme.
    font:SetShadowColor(0, 0, 0, shadowed and 1 or 0)
    font:SetShadowOffset(1, -1)
    font:SetTextColor(1, 1, 1)
    fonts[key] = font
    return font
end

--- A font string of `size` in a color of `Skin.colors`, left-justified on one line.
function Skin:Text(parent, size, color, layer)
    local fs = self:Track(parent:CreateFontString(nil, layer or "OVERLAY"))
    fs:SetFontObject(self.FontObject(size))
    local c = self.colors[color or "text"]
    fs:SetTextColor(c[1], c[2], c[3])
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    self:Font(fs)
    return fs
end

-- Controls in the theme's colors ---------------------------------------------------

--- An edge of one pixel and a ground inside it, on `frame`; returns both textures.
local function Boxed(frame)
    local c = Skin.colors
    local edge = Skin:Track(frame:CreateTexture(nil, "BACKGROUND"))
    edge:SetAllPoints()
    edge:SetColorTexture(c.edge[1], c.edge[2], c.edge[3], 1)
    local fill = Skin:Track(frame:CreateTexture(nil, "BORDER"))
    fill:SetPoint("TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMRIGHT", -1, 1)
    fill:SetColorTexture(c.bg[1], c.bg[2], c.bg[3], 1)
    return edge, fill
end

--- A flat button, at least `width` wide: lit under the mouse, dimmed when disabled, in the
--- accent's color while `LockHighlight` holds it (a tab chosen).
function Skin:Button(parent, text, width, onClick)
    local c = self.colors
    local b = CreateFrame("Button", nil, parent)
    b.edge, b.fill = Boxed(b)
    b.label = self:Text(b, 11, "text")
    b.label:SetPoint("CENTER", 0, 0)
    b.label:SetJustifyH("CENTER")
    if b.SetFontString then b:SetFontString(b.label) end
    b:SetText(text)
    b:SetSize(math.max(width or 0, (tonumber(b.label:GetStringWidth()) or 0) + 20), 22)
    local function Paint()
        local over = field(b, "over") and b:IsEnabled()
        local held = field(b, "held")
        local ground = held and c.accent or c.bg
        local alpha = held and 0.3 or 1
        if over and not held then
            ground, alpha = c.accent, 0.16
        end
        b.fill:SetColorTexture(ground[1], ground[2], ground[3], alpha)
        local line = (held or over) and c.accent or c.edge
        b.edge:SetColorTexture(line[1], line[2], line[3], 1)
        local ink = b:IsEnabled() and c.text or c.dim
        b.label:SetTextColor(ink[1], ink[2], ink[3])
    end
    function b:LockHighlight()
        self.held = true
        Paint()
    end
    function b:UnlockHighlight()
        self.held = false
        Paint()
    end
    b:SetScript("OnEnter", function(self)
        self.over = true
        Paint()
    end)
    b:SetScript("OnLeave", function(self)
        self.over = false
        Paint()
    end)
    b:SetScript("OnEnable", Paint)
    b:SetScript("OnDisable", Paint)
    b:SetScript("OnClick", onClick)
    Paint()
    return b
end

--- A window's close button: a small square with an x, red under the mouse.
function Skin:CloseButton(window)
    local c = self.colors
    local b = CreateFrame("Button", nil, window)
    b:SetSize(16, 16)
    b:SetPoint("TOPRIGHT", -8, -8)
    b.edge, b.fill = Boxed(b)
    b.x = self:Text(b, 12, "text2")
    b.x:SetPoint("CENTER", 0, 1)
    b.x:SetText("x")
    b:SetScript("OnEnter", function()
        b.fill:SetColorTexture(c.red[1] * 0.7, c.red[2] * 0.7, c.red[3] * 0.7, 1)
        b.x:SetTextColor(1, 1, 1)
    end)
    b:SetScript("OnLeave", function()
        b.fill:SetColorTexture(c.bg[1], c.bg[2], c.bg[3], 1)
        b.x:SetTextColor(c.text2[1], c.text2[2], c.text2[3])
    end)
    b:SetScript("OnClick", function() window:Hide() end)
    return b
end

--- A box to type one line in, its edge in the accent's color while typed in.
function Skin:Input(parent, width)
    local c = self.colors
    local box = CreateFrame("EditBox", nil, parent)
    box:SetSize(width, 20)
    box.edge, box.fill = Boxed(box)
    box:SetFontObject(self.FontObject(11))
    self:Track(box)
    box:SetTextColor(c.text[1], c.text[2], c.text[3])
    box:SetTextInsets(6, 6, 0, 0)
    box:SetScript("OnEditFocusGained", function() box.edge:SetColorTexture(c.accent[1], c.accent[2], c.accent[3], 1) end)
    box:SetScript("OnEditFocusLost", function() box.edge:SetColorTexture(c.edge[1], c.edge[2], c.edge[3], 1) end)
    return box
end

--- A check box: a square, filled in the accent's color when checked.
function Skin:Check(parent)
    local c = self.colors
    local b = CreateFrame("CheckButton", nil, parent)
    b:SetSize(16, 16)
    b.edge, b.fill = Boxed(b)
    b:SetCheckedTexture(WHITE)
    local mark = b:GetCheckedTexture()
    if mark and mark.SetVertexColor then
        mark:ClearAllPoints()
        mark:SetPoint("TOPLEFT", 4, -4)
        mark:SetPoint("BOTTOMRIGHT", -4, 4)
        self:Track(mark)
        mark:SetVertexColor(c.accent[1], c.accent[2], c.accent[3], 1)
    end
    b:SetScript("OnEnter", function() b.edge:SetColorTexture(c.accent[1], c.accent[2], c.accent[3], 1) end)
    b:SetScript("OnLeave", function() b.edge:SetColorTexture(c.edge[1], c.edge[2], c.edge[3], 1) end)
    return b
end

-- Base style --------------------------------------------------------------------

local FLAT_BACKDROP = {
    bgFile = WHITE,
    edgeFile = WHITE,
    edgeSize = 1,
}

local function Base(frame, kind)
    local c = Skin.colors
    if kind == "window" or kind == "panel" then
        frame:SetBackdrop(FLAT_BACKDROP)
        local alpha = kind == "window" and 0.9 or 0.85
        if Skin.light then alpha = alpha + 0.05 end
        frame:SetBackdropColor(c.bg[1], c.bg[2], c.bg[3], alpha)
        frame:SetBackdropBorderColor(c.edge[1], c.edge[2], c.edge[3], 1)
        if kind == "window" and not field(frame, "accent") then
            frame.accent = frame:CreateTexture(nil, "BORDER")
            frame.accent:SetPoint("TOPLEFT", 1, -1)
            frame.accent:SetPoint("TOPRIGHT", -1, -1)
            frame.accent:SetHeight(2)
            Skin:AccentLine(frame.accent)
        end
    elseif kind == "icon" then
        -- A gold ring around the item, as the guide's quest items.
        if field(frame, "icon") then frame.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
        if not field(frame, "ring") then
            frame.ring = Skin:Track(frame:CreateTexture(nil, "BACKGROUND"))
            frame.ring:SetPoint("TOPLEFT", -2, 2)
            frame.ring:SetPoint("BOTTOMRIGHT", 2, -2)
            frame.ring:SetColorTexture(c.gold[1], c.gold[2], c.gold[3], 1)
            local inner = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
            inner:SetPoint("TOPLEFT", -1, 1)
            inner:SetPoint("BOTTOMRIGHT", 1, -1)
            inner:SetColorTexture(0, 0, 0, 1)
        end
    end
end

-- UI suites ---------------------------------------------------------------------

-- Each suite: `ready` once it can style frames, `apply(frame, kind, fonts)`. Tried in order.
local suites = {}

local function Refresh()
    for _, entry in ipairs(Skin.frames) do
        Skin:Style(entry.frame, entry.kind, entry.fonts, true)
    end
end

--- The theme changed: the frames in Pathwright's own style take its ground and edge (those a UI
--- suite styled keep the suite's).
function Skin:Restyle()
    for _, entry in ipairs(self.frames) do
        local styled = done[entry.frame]
        if styled and styled.base then pcall(Base, entry.frame, entry.kind) end
    end
end

-- ElvUI: its Skins module, once it has loaded us.
if ElvUI then
    local elv = { name = "ElvUI" }
    local E = unpack(ElvUI)
    local S = E and E.GetModule and E:GetModule("Skins", true)
    if S and S.AddCallbackForAddon then
        S:AddCallbackForAddon("Pathwright_Guide", "Pathwright", function()
            elv.ready = true
            Refresh()
        end)
        elv.apply = function(frame, kind, fonts)
            if kind == "window" or kind == "panel" then
                frame:SetTemplate("Transparent")
            elseif kind == "button" and field(frame, "Left") then
                S:HandleButton(frame)
            elseif kind == "icon" then
                S:HandleItemButton(frame, true)
            end
            for _, fs in ipairs(fonts or {}) do
                if fs.FontTemplate then
                    local _, size = fs:GetFont()
                    fs:FontTemplate(nil, size)
                end
            end
        end
        elv.font = function(fs)
            if fs.FontTemplate then
                local _, size = fs:GetFont()
                fs:FontTemplate(nil, size)
            end
        end
        suites[#suites + 1] = elv
    end
end

-- EllesmereUI: its third-party skinning API (Retail and Forever).
if EllesmereUI and EllesmereUI.RegisterSkin then
    local eui = { name = "EllesmereUI" }
    EllesmereUI.RegisterSkin("Pathwright", function(S)
        eui.S = S
        eui.ready = true
        Refresh()
    end)
    eui.apply = function(frame, kind, fonts)
        local S = eui.S
        if kind == "window" then
            S.Shell(frame, { noTopBar = true })
        elseif kind == "panel" then
            S.Panel(frame)
        elseif kind == "button" then
            S.Button(frame)
        elseif kind == "icon" and field(frame, "icon") then
            S.SquareIcon(frame.icon, frame)
        end
        for _, fs in ipairs(fonts or {}) do
            S.Font(fs)
        end
    end
    eui.font = function(fs) eui.S.Font(fs) end
    suites[#suites + 1] = eui
end

-- SpartanUI: its Skins handler.
if SUI and SUI.Skins and SUI.Skins.Register then
    local sui = { name = "SpartanUI" }
    SUI.Skins:Register("Pathwright", function()
        sui.ready = true
        Refresh()
    end)
    sui.apply = function(frame, kind)
        if kind == "window" or kind == "panel" then
            SUI.Skins.SetTemplate(frame)
        elseif kind == "button" and field(frame, "Left") then
            SUI.Skins.SkinObj("Button", frame, nil, "Pathwright")
        end
    end
    suites[#suites + 1] = sui
end

local function ActiveSuite()
    if not FG:Get("suiteSkin") then return nil end
    for _, suite in ipairs(suites) do
        if suite.ready then return suite end
    end
    return nil
end

-- Styling -------------------------------------------------------------------------

--- Style `frame` (see the kinds above), with `fonts` its font strings, and remember it for the
--- skins registered later. Safe to call again.
function Skin:Style(frame, kind, fonts, again)
    if not again then self.frames[#self.frames + 1] = { frame = frame, kind = kind, fonts = fonts } end
    local suite = ActiveSuite()
    local styled = done[frame] or {}
    done[frame] = styled
    if suite then
        if not styled[suite.name] then
            styled[suite.name] = true
            if field(frame, "accent") then frame.accent:Hide() end
            local ok, err = pcall(suite.apply, frame, kind, fonts)
            if not ok then FG:Debug("%s skin: %s", suite.name, tostring(err)) end
            -- The suite wrote its font on these: the font chosen in the settings goes over it.
            local chosen = Skin.FontFile() ~= nil
            for _, fs in ipairs(fonts or {}) do
                texts[fs], pinned[fs] = true, true
                if chosen then self:Font(fs) end
            end
        end
    elseif not styled.base then
        styled.base = true
        Base(frame, kind)
    end
    for _, skin in ipairs(external) do
        if not styled[skin.name] then
            styled[skin.name] = true
            local ok, err = pcall(skin.fn, frame, kind)
            if not ok then FG:Debug("%s skin: %s", skin.name, tostring(err)) end
        end
    end
end

--- Give a font string its face, same size: the font chosen in the settings (its font object has
--- it: written on the text only when a UI suite's font is), else the UI suite's (rows created
--- after the frame), else the game's.
function Skin:Font(fs)
    texts[fs] = true
    local path = Skin.FontFile()
    local suite = not path and ActiveSuite() or nil
    if suite and suite.font then
        pinned[fs] = true
        pcall(suite.font, fs)
    elseif pinned[fs] then
        pcall(function()
            local _, size, flags = fs:GetFont()
            if type(size) ~= "number" then return end
            local game = GameFontNormal and GameFontNormal:GetFont()
            if not path or fs:SetFont(path, size, flags or "") == false then fs:SetFont(game, size, flags or "") end
        end)
    end
end

--- The font chosen in the settings changed (or its addon has just shared it): every font object
--- and every text takes it.
function Skin:ApplyFont()
    local path = Skin.FontFile()
    for _, f in ipairs(made) do
        pcall(Face, f.font, path, f.size, f.flags)
    end
    for fs in pairs(texts) do
        self:Font(fs)
    end
end

FG:OnSetting("uiFont", function() Skin:ApplyFont() end)
-- The addons loaded after this one have shared their fonts by now; one shared later still (an
-- addon loaded on demand) is taken when it comes.
FG:On("PLAYER_LOGIN", function()
    if Skin.FontFile() then Skin:ApplyFont() end
    local media = Media()
    if media and media.RegisterCallback then
        pcall(media.RegisterCallback, Skin, "LibSharedMedia_Registered", function(_, kind, name)
            if kind == "font" and name == FG:Get("uiFont") then Skin:ApplyFont() end
        end)
    end
end)

--- Give a font string letters of `size` (and `flags`), at any time. A UI suite writes its font
--- on the text itself (Font, above), and the game then keeps that text's face and size whatever
--- font object it is given later: so the size is written on the text too, when the font object
--- did not give it.
function Skin:Resize(fs, size, flags, shadowed)
    -- A row drawn again asks for the size it has: nothing to do.
    local asked = size .. (flags or "") .. (shadowed and "+" or "")
    if sized[fs] == asked then return end
    sized[fs] = asked
    fs:SetFontObject(self.FontObject(size, flags, shadowed))
    self:Font(fs)
    pcall(function()
        local path, current, style = fs:GetFont()
        if type(path) ~= "string" or type(current) ~= "number" then return end
        if math.abs(current - size) > 0.05 then fs:SetFont(path, size, style or flags or "") end
    end)
end

--- Name of the UI suite styling the addon, nil when none.
function Skin:Suite()
    local suite = ActiveSuite()
    return suite and suite.name
end

-- Public API for other skins (AddOnSkins, NDui, a skin of your own) ---------------

PathwrightAPI = PathwrightAPI or {}
PathwrightAPI.version = 2

--- Call `fn(frame, kind)` on every Pathwright frame, now and when created later. Kinds:
--- "window", "panel", "button", "icon" (see Skin.lua). Frames are named PathwrightTodo (full
--- guide), PathwrightMini (minimal guide), PathwrightMiniNext, PathwrightTracker, PathwrightToolstrip
--- (its buttons PWStrip<n> and PathwrightTrash), PathwrightItemButton<n>.
function PathwrightAPI.RegisterSkin(name, fn)
    for _, skin in ipairs(external) do
        if skin.name == name then return end
    end
    external[#external + 1] = { name = name, fn = fn }
    Refresh()
end

--- The frames styled so far: { { frame = frame, kind = kind }, ... }.
function PathwrightAPI.GetFrames()
    local out = {}
    for _, entry in ipairs(Skin.frames) do
        out[#out + 1] = { frame = entry.frame, kind = entry.kind }
    end
    return out
end
