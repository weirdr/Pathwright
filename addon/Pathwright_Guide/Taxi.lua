-- The flight map: when the guide's step says to fly somewhere, a green arrow with a soft glow
-- bobs over that destination on the flight master's map, so it is found at a glance among the
-- others. So does the flight of the journey to the step (Journey.lua: "Fly to ..."), when the
-- guide's steps ask for none themselves.
--
-- With "Take the step's flight automatically" on, the flight is taken as the map opens
-- (Automation.lua) and the arrow is hardly seen; it shows when that setting is off, when Shift
-- is held to choose by hand, or when the fly step is shown but is not the current one.
--
-- The destination is the step's flight point (its TaxiNodes ID): the map's nodes are asked for
-- theirs (C_TaxiMap), which holds in every language; where the client has no such list, the
-- node is found by its name (the step's is English). The arrow sits on the map's own button of
-- that node: TaxiButton<slot> on the flight map of Classic, the node's pin on the newer one.
-- A destination that cannot be flown to from here (not learned yet, another continent) gets no
-- arrow, and a line in the chat says so.

local FG = Pathwright
local T = FG.T
local Taxi = {}
FG.Taxi = Taxi

local TEXTURE = "Interface\\AddOns\\Pathwright_Guide\\Media\\TaxiArrow"
-- The texture (addon/tools/taxi_arrow.py) holds the arrow with room for its glow around it: SIZE
-- px wide, the arrow itself is 30, and ROOM px under its tip are the glow's (the arrow sits that
-- much lower, its tip just over the button).
local SIZE, ROOM = 40, 5
--- The arrow bobs: how far up it goes (pixels), and how long one bob up and back takes (seconds).
local BOB, PERIOD = 8, 0.9
local L = {
    none = T("%s is not a flight you can take from here."),
}

local function Plain(name) return type(name) == "string" and name:lower():match("^%s*(.-)%s*$") or nil end

local function Town(name) return name and name:match("^[^,]+") end

-- Some imported guides put the departure NPC in n/id and name the destination in the instruction.
-- Match a zone only when it identifies one flight point for this faction.
local destinations = setmetatable({}, { __mode = "k" })
local function FindID(name)
    local id, best = nil, 0
    if name then
        local side = UnitFactionGroup("player")
        local faction = side == "Alliance" and "A" or side == "Horde" and "H"
        for node, info in pairs(FG.TravelData and FG.TravelData.nodes or {}) do
            if not info[5] or info[5] == faction then
                local full = Plain(info[1])
                local rank = full == name and 3
                    or Town(full) == name and 2
                    or (full:match(",%s*(.+)$") == name and 1 or 0)
                if rank > best then
                    id, best = node, rank
                elseif rank > 0 and rank == best then
                    id = nil
                end
            end
        end
    end
    return id
end

local function ResolveNames()
    local names = FG.Profile:KnownFlightNames()
    for label, node in pairs(names or {}) do
        if node == true then
            local id = FindID(Plain(label))
            if id then FG.Profile:RecordFlight(id, label) end
        end
    end
end

FG:On("PLAYER_LOGIN", ResolveNames)
FG:On("TAXIMAP_OPENED", ResolveNames)

local function Destination(step)
    if step.e == "taxi" then return step.id, Plain(step.n) end
    local cached = destinations[step]
    if cached then return cached.id, cached.name end
    local text = Plain(step.t) or ""
    local name = text:match("^fly to (.+)") or text:match("^along the way: fly to (.+)")
    if name then name = name:gsub(" from your nearest flight master$", "") end
    local id = FindID(name)
    destinations[step] = { id = id, name = name }
    return id, name
end

local function SameName(label, name)
    local full = Plain(label)
    return name and (full == name or Town(full) == name)
end

function Taxi.Unavailable(step) return step.k == "fly" and not Taxi.Known(step) end

function Taxi.Known(step)
    local id, name = Destination(step)
    if id and FG.Profile:KnowsFlight(id) then return true end
    for label, node in pairs(FG.Profile:KnownFlightNames() or {}) do
        if (not id or node == true) and SameName(label, name) then return true end
    end
    return false
end

--- Slot and reachability on the open map. Only a reachable destination can be taken.
function Taxi.Slot(step)
    if not step then return nil end
    local id, name = Destination(step)
    for _, node in ipairs(FG.Profile:TaxiNodes()) do
        local nodeID = node.nodeID or (node.name and (FG.Profile:KnownFlightNames() or {})[node.name])
        if (id and nodeID == id) or ((not id or not node.nodeID) and SameName(node.name, name)) then
            return node.slotIndex, node.state == 1, node.nodeID
        end
    end
end

--- The flight the guide asks for now: the first "fly" step not taken among the steps shown,
--- else the current step when it is one, else the flight the journey to the step takes next
--- (as a step: { k = "fly", id, n }). Nil when no flight is asked.
function Taxi.Wanted()
    local Guide = FG.Guide
    local route, state = Guide and Guide:Route(), Guide and Guide:State()
    if not route or not state then return nil end
    for _, index in ipairs(Guide:CurrentSteps() or {}) do
        local step = route.steps[index]
        if step and step.k == "fly" and not Guide:IsDone(step, index) then return step end
    end
    local step = route.steps[Guide:CurrentStep()]
    if step and step.k == "fly" and not Guide:IsDone(step, Guide:CurrentStep()) then return step end
    local stop = FG.Pathing and FG.Pathing.Stop and FG.Pathing:Stop()
    local to = stop and stop.kind == "fly" and stop.to
    if not to or not to.id then return nil end
    -- The same table while the flight is the same (what was said of it is not said again).
    local flight = Taxi.journey
    if not flight or flight.id ~= to.id then
        flight = { k = "fly", e = "taxi", id = to.id, n = to.name }
        Taxi.journey = flight
    end
    return flight
end

--- The map's own button of a node: Classic's TaxiButton<slot>, or the node's pin on the newer
--- flight map.
local function Pin(slot, id)
    local button = _G["TaxiButton" .. slot]
    if button and (not button.IsShown or button:IsShown()) then return button end
    local map = FlightMapFrame
    if map and map.EnumeratePinsByTemplate and (not map.IsShown or map:IsShown()) then
        for pin in map:EnumeratePinsByTemplate("FlightMap_FlightPointPinTemplate") do
            local data = pin.taxiNodeData
            if type(data) == "table" and (data.slotIndex == slot or (id and data.nodeID == id)) then return pin end
        end
    end
    return button
end

local function Arrow()
    if Taxi.arrow then return Taxi.arrow end
    local arrow = CreateFrame("Frame", "PathwrightTaxiArrow", UIParent)
    arrow:SetSize(SIZE, SIZE)
    arrow:SetFrameStrata("TOOLTIP")
    arrow.texture = arrow:CreateTexture(nil, "OVERLAY")
    FG.Skin:Track(arrow.texture)
    arrow.texture:SetAllPoints()
    arrow.texture:SetTexture(TEXTURE)
    -- It bobs, up a little and back, for as long as it shows: placed anew each frame along a
    -- sine, which has no end to jump back from (a looping animation of the game snapped back
    -- to its start on this client).
    arrow.clock = 0
    arrow:SetScript("OnUpdate", function(self, elapsed)
        local pin = Taxi.pin
        if not pin then return end
        self.clock = (self.clock + (tonumber(elapsed) or 0)) % PERIOD
        local lift = BOB * (1 - math.cos(2 * math.pi * self.clock / PERIOD)) / 2
        self:SetPoint("BOTTOM", pin, "TOP", 0, 1 - ROOM + lift)
    end)
    arrow:Hide()
    Taxi.arrow = arrow
    return arrow
end

function Taxi:Hide()
    self.pin = nil
    if self.arrow then self.arrow:Hide() end
end

--- Put the arrow over the destination of the flight the guide asks for, on the flight map open
--- now. `quiet`: say nothing when the destination cannot be flown to. Returns the button it
--- points at.
function Taxi:Show(quiet)
    self:Hide()
    if not self.open or not FG:Get("taxiArrow") then return nil end
    local step = Taxi.Wanted()
    if not step then return nil end
    local slot, reachable, id = Taxi.Slot(step)
    local pin = slot and reachable and Pin(slot, id)
    if not pin then
        if not quiet and (step.n or step.t) and self.told ~= step then
            self.told = step
            FG:Print(L.none, step.e == "taxi" and step.n or step.t)
        end
        return nil
    end
    local arrow = Arrow()
    arrow:SetParent(pin)
    arrow:SetFrameStrata("TOOLTIP")
    arrow:ClearAllPoints()
    arrow:SetPoint("BOTTOM", pin, "TOP", 0, 1 - ROOM)
    arrow.clock = 0
    self.pin = pin
    arrow:Show()
    return pin
end

FG:On("TAXIMAP_OPENED", function()
    Taxi.open, Taxi.told = true, nil
    -- The map lays its buttons out as it opens: once it has, and once more for a slow one.
    if C_Timer and C_Timer.After then
        C_Timer.After(0.1, function() FG:Try("taxi arrow", Taxi.Show, Taxi, true) end)
        C_Timer.After(0.6, function() FG:Try("taxi arrow", Taxi.Show, Taxi) end)
    else
        FG:Try("taxi arrow", Taxi.Show, Taxi)
    end
end)
FG:On("TAXIMAP_CLOSED", function()
    Taxi.open = false
    Taxi:Hide()
end)
