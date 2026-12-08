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
