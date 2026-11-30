-- XP compared with the guide: how far ahead of its plan the character is, or behind, drawn on the
-- guide's own bars (Card, Mini) from their middle; for a guide whose steps do not say the XP they
-- leave the character at, the character's XP alone.

local FG = Pathwright
local T = FG.T

local XpPlan = {}
FG.XpPlan = XpPlan

local L = {
    ahead = T("%.1f levels ahead"),
    behind = T("%.1f levels behind"),
    onTrack = T("on track"),
}

-- XP from each level to the next (index 1 = level 1), as addon/tools/guide_build.py counts it.
local XP_TO_NEXT = {
    400, 900, 1400, 2100, 2800, 3600, 4500, 5400, 6500, 7600, 8800, 10100, 11400, 12900, 14400, 16000, 17700, 19400,
    21300, 23200, 25200, 27300, 29400, 31700, 34000, 36400, 38900, 41400, 44300, 47400, 50800, 54500, 58600, 62800,
    67100, 71600, 76100, 80800, 85700, 90700, 95800, 101000, 106300, 111800, 117500, 123200, 129100, 135100, 141200,
    147500, 153900, 160400, 167100, 173900, 180800, 187900, 195000, 202300, 209800,
}
-- Levels from the bar's middle to either end.
local SPAN = 3
-- Closer to the plan than this share of a level: on track (the plan is an estimate).
local ON_TRACK = 0.1

--- The XP earned from level 1 to reach `level` with `xp` in it.
local function Total(level, xp)
    local total = xp or 0
    for l = 1, math.min(level - 1, #XP_TO_NEXT) do
        total = total + XP_TO_NEXT[l]
    end
    return total
end

--- A total XP as a level and its fraction (12.5: half of level 12 done).
local function Levels(total)
    local level = 1
    while XP_TO_NEXT[level] and total >= XP_TO_NEXT[level] do
        total = total - XP_TO_NEXT[level]
        level = level + 1
    end
    return level + (XP_TO_NEXT[level] and math.max(0, total) / XP_TO_NEXT[level] or 0)
end

--- Where step `s` leaves the character: its level and XP in it (nil without the XP).
local function After(s)
    if not s or not s.px then return nil end
    return s.pl or s.lvl, s.px
end

--- Where the guide expects the character before the current tasks (the first step of the group
--- shown): its level and XP in it.
function XpPlan:Planned()
    local route = FG.Guide and FG.Guide:Route()
    local state = FG.Guide and FG.Guide:State()
    if not route or not state then return nil end
    local steps = FG.Guide:CurrentSteps()
    local first = steps and steps[1] or state.step
    local level, xp = After(route.steps[first - 1])
    if level then return level, xp end
    if first <= 1 then return route.fromLevel or 1, 0 end
    return nil
end

--- The XP the plan counts, before step `first`, for quests the guide passed without the character
--- handing them in (below its level, marked done, an alternative taken): not to be asked of it.
--- Kept a moment: it is asked at every redraw.
local passedFor, passedXP, passedAt
local function PassedXP(route, first)
    local now = GetTime()
    if passedFor == route and passedAt and passedAt.first == first and now - passedAt.time < 2 then return passedXP end
    local flagged = FG.QuestLog and FG.QuestLog.IsQuestFlaggedCompleted
    local total, before = 0, Total(route.fromLevel or 1, 0)
    for i = 1, first - 1 do
        local s = route.steps[i]
        local level, xp = After(s)
        local here = level and Total(level, xp) or before
        if s.k == "turnin" and s.q and here > before then
            local done, passed = FG.Guide:IsDone(s, i)
            if done and passed and not (flagged and FG.Readable(flagged(s.q)) == true) then
                total = total + (here - before)
            end
        end
        before = here
    end
    passedFor, passedXP, passedAt = route, total, { first = first, time = now }
    return total
end

--- How far the character is from the guide's plan before the current tasks, in levels (above 0:
--- ahead), nil when the guide does not say or the XP cannot be read.
function XpPlan:Delta()
    local route = FG.Guide and FG.Guide:Route()
    local state = FG.Guide and FG.Guide:State()
    local level, xp = self:Planned()
    if not route or not state or not level then return nil end
    local mine, max, own = UnitLevel("player"), UnitXPMax("player"), UnitXP("player")
    if type(max) ~= "number" or type(own) ~= "number" or max <= 0 then return nil end
    if issecretvalue and (issecretvalue(max) or issecretvalue(own)) then return nil end
    local steps = FG.Guide:CurrentSteps()
    local first = steps and steps[1] or state.step
    local plan = Levels(math.max(0, Total(level, xp) - PassedXP(route, first)))
    return mine + math.min(1, own / max) - plan
end

--- The same in words ("1.8 levels ahead", "on track"), nil when unknown.
function XpPlan:Text()
    local delta = self:Delta()
    if not delta then return nil end
    if math.abs(delta) < ON_TRACK then return L.onTrack end
    return string.format(delta > 0 and L.ahead or L.behind, math.abs(delta))
end

--- XP `xp` of `level` on the current level's scale (above its size: the next level, below 0: an
--- earlier one), or nil with `level` when it is further away.
local function OnScale(level, xp)
    local here, max = UnitLevel("player"), UnitXPMax("player")
    if level == here then return xp end
    if level == here + 1 then return max + xp end
    if level == here - 1 and xp >= max then return xp - max end
    return nil, level
end

--- Where the guide expects the character once the current tasks are done: level and XP in it.
function XpPlan:PlannedAfter()
    local route = FG.Guide and FG.Guide:Route()
    local steps = FG.Guide and FG.Guide:CurrentSteps()
    return After(route and steps and route.steps[steps[#steps]])
end

--- The character's XP, where the guide expects it before the step shown and once the current
--- tasks are done, as shares of the current level (0 to 1; the last two nil when unknown).
function XpPlan:Shares()
    local max = UnitXPMax("player")
    if not max or max <= 0 then return 0, nil, nil end
    local function Share(value, level)
        if value then return math.max(0, math.min(1, value / max)) end
        if level then return level > UnitLevel("player") and 1 or 0 end
        return nil
    end
    local from = Share(OnScale(self:Planned()))
    local afterLevel, afterXp = self:PlannedAfter()
    local to = afterLevel and Share(OnScale(afterLevel, afterXp)) or nil
    return math.min(1, UnitXP("player") / max), from, to
end

--- A hollow gold box on `parent`'s XP bar: the XP the current tasks give (see `XpPlan:Draw`).
function XpPlan:Box(parent)
    local box = {}
    for _, side in ipairs({ "top", "bottom", "left", "right" }) do
        box[side] = FG.Skin:Fill(parent, "OVERLAY", "gold", 1)
    end
    return box
end

--- The fill of `bar` from `left` (px from the track's left end), `wide` px, in `color`.
local function Fill(bar, left, wide, color)
    local c = FG.Skin.colors[color]
    bar.fill:ClearAllPoints()
    bar.fill:SetPoint("TOPLEFT", bar.track, "TOPLEFT", left, 0)
    bar.fill:SetPoint("BOTTOMLEFT", bar.track, "BOTTOMLEFT", left, 0)
    bar.fill:SetWidth(math.max(1, wide))
    bar.fill:SetColorTexture(c[1], c[2], c[3], 1)
end

--- The bar (`bar.track` and its textures), `width` wide. With a plan to compare with: the plan is
--- the bar's middle (`mark`), and `fill` runs from it to the right as far as the character is
--- ahead (green) or to the left as far as it is behind (orange), an end of the bar being SPAN
--- levels. Without: `fill` is the character's XP in its level, `mark` where the guide expects it
--- before the current tasks and `box` from there to after them, when the guide says.
function XpPlan:Draw(bar, width)
    local delta = self:Delta()
    if delta then
        local half = width / 2
        local reach = math.max(-1, math.min(1, delta / SPAN)) * half
        if math.abs(delta) < ON_TRACK then
            Fill(bar, half - 1, 2, "green")
        else
            Fill(bar, half + math.min(0, reach), math.abs(reach), delta > 0 and "green" or "orange")
        end
        bar.mark:SetShown(true)
        bar.mark:ClearAllPoints()
        bar.mark:SetPoint("CENTER", bar.track, "LEFT", half, 0)
        -- The box: from where the character is to where the current tasks take it.
        local level, xp = self:Planned()
        local afterLevel, afterXp = self:PlannedAfter()
        local gain = afterLevel and (Levels(Total(afterLevel, afterXp)) - Levels(Total(level, xp))) or 0
        local to = math.max(-1, math.min(1, (delta + gain) / SPAN)) * half
        self:DrawBox(bar, to - reach >= 2 and half + reach or nil, half + to)
        return
    end
    local xp, from, to = self:Shares()
    Fill(bar, 0, width * (xp or 0), "xp")
    local boxed = from ~= nil and to ~= nil and to > from
    bar.mark:SetShown(from ~= nil and not boxed)
    if from and not boxed then
        bar.mark:ClearAllPoints()
        bar.mark:SetPoint("CENTER", bar.track, "LEFT", width * from, 0)
    end
    self:DrawBox(bar, boxed and width * from or nil, width * (to or 0))
end

--- The hollow box of `bar` from `left` to `right` (px from the track's left end; `left` nil: none).
function XpPlan:DrawBox(bar, left, right)
    local box = bar.box
    for _, t in pairs(box) do
        t:SetShown(left ~= nil)
        t:ClearAllPoints()
    end
    if not left then return end
    -- 1 px lines right around the bar.
    local track = bar.track
    box.top:SetPoint("BOTTOMLEFT", track, "TOPLEFT", left - 1, 0)
    box.top:SetPoint("BOTTOMRIGHT", track, "TOPLEFT", right + 1, 0)
    box.top:SetHeight(1)
    box.bottom:SetPoint("TOPLEFT", track, "BOTTOMLEFT", left - 1, 0)
    box.bottom:SetPoint("TOPRIGHT", track, "BOTTOMLEFT", right + 1, 0)
    box.bottom:SetHeight(1)
    box.left:SetPoint("TOPRIGHT", box.top, "TOPLEFT", 1, 0)
    box.left:SetPoint("BOTTOMRIGHT", box.bottom, "BOTTOMLEFT", 1, 0)
    box.left:SetWidth(1)
    box.right:SetPoint("TOPLEFT", box.top, "TOPRIGHT", -1, 0)
    box.right:SetPoint("BOTTOMLEFT", box.bottom, "BOTTOMRIGHT", -1, 0)
    box.right:SetWidth(1)
end

for _, event in ipairs({ "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP", "PLAYER_ENTERING_WORLD" }) do
    FG:On(event, function()
        if FG.Guide then FG.Guide:Refresh() end
    end)
end
