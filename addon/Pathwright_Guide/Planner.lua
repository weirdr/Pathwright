-- The order to do a set of tasks in, for the dynamic guide (Dynamic.lua): the shortest way found
-- through the objectives and hand-ins of the quest log, from where the character stands.
--
-- A task is one thing to do at one of several places:
--   { id, places = { { c = continent, n = north, w = west, key = , ... } }, after = { task ids },
--     later = true }
-- `places` are its candidates, the best first as the data ranks them (world yards, with a `key`
-- naming the area a place is in, for the costs kept); `after` the tasks it comes after (a quest's
-- hand-in after its objectives); `later` a task left for the end (inside a dungeon, far above the
-- character's level).
--
-- The way is built by going to the nearest task that can be done next, then made shorter by
-- moving one task at a time to a better place in the order while that helps. Nearest-first alone
-- zigzags between two areas whose tasks alternate; the moves undo that. A full quest log is a few
-- dozen tasks, so this is quick enough to do again whenever the log changes.
--
-- Nothing of the game is called here: the cost between two places is a function given by the
-- caller (seconds), so the planner is tested without the game.

local FG = Pathwright

local Planner = {}
FG.Planner = Planner

local CANDIDATES = 3 -- places looked at for one task
local PASSES = 6 -- rounds of moves at most
local KEEP = 1.1 -- the task being done is kept while the plan with it first costs at most this much more

-- Whether every task `task` comes after is in `done`.
local function Ready(task, done)
    for _, id in ipairs(task.after or {}) do
        if done[id] == false then return false end
    end
    return true
end

-- Nearest-first: { { task, place } ... } from `start`, the tasks of `first` (a list, in order)
-- before the others. `pending[id] == false` marks a task not done yet.
local function Greedy(tasks, start, cost, first)
    local order, done, left = {}, {}, 0
    for _, task in ipairs(tasks) do
        done[task.id] = false
        left = left + 1
    end
    local at = start
    local function Take(task, place)
        order[#order + 1] = { task = task, place = place }
        done[task.id] = true
        left = left - 1
        at = place
    end
    local function Nearest(task)
        local best, bestCost
        for i = 1, math.min(#task.places, CANDIDATES) do
            local c = cost(at, task.places[i])
            if c and (not bestCost or c < bestCost) then
                best, bestCost = task.places[i], c
            end
        end
        return best, bestCost
    end
    for _, task in ipairs(first or {}) do
        if done[task.id] == false and Ready(task, done) then
            local place = Nearest(task)
            if place then Take(task, place) end
        end
    end
    while left > 0 do
        local pick, pickPlace, pickCost
        -- The tasks kept for the end are only looked at once nothing else can be done.
        for _, later in ipairs({ false, true }) do
            for _, task in ipairs(tasks) do
                if done[task.id] == false and (task.later == true) == later and Ready(task, done) then
                    local place, c = Nearest(task)
                    if place and (not pickCost or c < pickCost) then
                        pick, pickPlace, pickCost = task, place, c
                    end
                end
            end
            if pick then break end
        end
        if not pick then break end -- what is left cannot be reached, or waits on such a task
        Take(pick, pickPlace)
    end
    return order
end

--- Seconds of an order from `start`.
function Planner.Cost(order, start, cost)
    local total, at = 0, start
    for _, stop in ipairs(order) do
        total = total + (cost(at, stop.place) or 0)
        at = stop.place
    end
    return total
end

-- Whether the order respects every `after`, and keeps the `later` tasks behind the others.
local function Valid(order)
    local index, later = {}, false
    for i, stop in ipairs(order) do
        index[stop.task.id] = i
    end
    for i, stop in ipairs(order) do
        local task = stop.task
        if task.later then
            later = true
        elseif later then
            return false
        end
        for _, id in ipairs(task.after or {}) do
            if index[id] and index[id] > i then return false end
        end
    end
    return true
end

local FAR = 1e9 -- a leg nothing leads along

-- One round of moves: each stop tried at every position its `after` and `later` allow, and put
-- where the way is shortest. Returns whether anything moved.
local function Improve(order, start, cost)
    local moved = false
    local function Leg(a, b) return cost(a, b) or FAR end
    for from = 1, #order do
        local stop = table.remove(order, from)
        local task = stop.task
        local comesAfter = {}
        for _, id in ipairs(task.after or {}) do
            comesAfter[id] = true
        end
        -- The positions it may take: after what it comes after, before what comes after it, and
        -- on its side of the tasks kept for the end.
        local lo, hi, firstLater = 1, #order + 1, #order + 1
        for i, other in ipairs(order) do
            if comesAfter[other.task.id] then lo = math.max(lo, i + 1) end
            for _, id in ipairs(other.task.after or {}) do
                if id == task.id then hi = math.min(hi, i) end
            end
            if other.task.later and firstLater > i then firstLater = i end
        end
        if task.later then
            lo = math.max(lo, firstLater)
        else
            hi = math.min(hi, firstLater)
        end
        local function Added(to)
            local before = to > 1 and order[to - 1].place or start
            local after = order[to] and order[to].place
            if not after then return Leg(before, stop.place) end
            return Leg(before, stop.place) + Leg(stop.place, after) - Leg(before, after)
        end
        local best, bestAt = Added(from), from
        for to = lo, hi do
            if to ~= from then
                local added = Added(to)
                if added < best - 0.5 then
                    best, bestAt = added, to
                end
            end
        end
        table.insert(order, bestAt, stop)
        moved = moved or bestAt ~= from
    end
    return moved
end

-- The place of each stop chosen again, the ones before and after it known.
local function Replace(order, start, cost)
    for i, stop in ipairs(order) do
        local before = i > 1 and order[i - 1].place or start
        local after = order[i + 1] and order[i + 1].place
        local best, bestCost
        for j = 1, math.min(#stop.task.places, CANDIDATES) do
            local place = stop.task.places[j]
            local a, b = cost(before, place), after and cost(place, after) or 0
            if a and b and (not bestCost or a + b < bestCost) then
                best, bestCost = place, a + b
            end
        end
        if best then stop.place = best end
    end
end

local function Build(tasks, start, cost, first)
    local order = Greedy(tasks, start, cost, first)
    for _ = 1, PASSES do
        if not Improve(order, start, cost) then break end
        Replace(order, start, cost)
    end
    return order
end

--- The order to do `tasks` in from `start` ({ c, n, w, key }): a list of { task, place }, the
--- place being the one of the task's candidates the way goes through. `cost(a, b)` gives the
--- seconds from a place to another, nil when nothing leads there (such a task is left out).
--- `keep` (a task id) is the task being done: it stays first unless leaving it for later makes the
--- whole way clearly shorter, so the guide does not waver between two tasks as the character
--- moves. Also returns the way's seconds.
function Planner.Plan(tasks, start, cost, keep)
    local order = Build(tasks, start, cost)
    local total = Planner.Cost(order, start, cost)
    if keep and order[1] and order[1].task.id ~= keep then
        for _, task in ipairs(tasks) do
            if task.id == keep and Ready(task, setmetatable({}, { __index = function() return false end })) then
                local kept = Greedy(tasks, start, cost, { task })
                if Valid(kept) and kept[1] and kept[1].task.id == keep then
                    local keptTotal = Planner.Cost(kept, start, cost)
                    if keptTotal <= total * KEEP then return kept, keptTotal end
                end
            end
        end
    end
    return order, total
end
