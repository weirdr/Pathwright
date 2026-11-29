"""Return trips to town in the built guides: visits to a quest hub that could wait for the next
visit to the same hub, because nothing taken there is done or handed in in between.

    python3 addon/tools/guide_trips.py [--dir <built guides>] [--walk] [name part ...]

--walk asks the app's planner (target/release/fg guide-walks, the walks the guides are built
with) how far out of the way each such visit is: the walk from the step before to the hub and on
to the step after, less the walk straight from the one to the other. A visit a few hundred yards
out of the way is on the way; one the planner cannot walk (another zone, a flight) shows "far".

Reads addon/Pathwright_Guide/Builtin/*.lua. A hub is the visit steps (accept, hand in, trainer,
inn, flight master, vendor) within HUB map units of each other; a visit is a run of steps there.
"""
import glob, json, math, os, re, subprocess, sys

HUB = 5.0
VISIT = {"accept", "turnin", "train", "bind", "flight_master", "sell"}


def steps_of(path):
    text = open(path).read()
    name = re.search(r'name = "([^"]+)"', text).group(1)
    out = []
    for m in re.finditer(r'\{ k = "(\w+)", t = "((?:[^"\\]|\\.)*)"(.*)', text):
        rest = m.group(3)
        num = lambda key: (lambda r: float(r.group(1)) if r else None)(re.search(r"\b%s = (-?[\d.]+)" % key, rest))
        out.append({"k": m.group(1), "t": m.group(2), "q": num("q"), "m": num("m"), "x": num("x"), "y": num("y"),
                    "bg": " bg = true" in rest, "npc": ' e = "npc"' in rest or ' e = "object"' in rest,
                    "only": " only = " in rest})
    return name, out


def trips(steps):
    hubs = []  # (map, x, y)
    def hub_of(s):
        for i, (m, x, y) in enumerate(hubs):
            if m == s["m"] and math.hypot(x - s["x"], y - s["y"]) < HUB:
                return i
        hubs.append((s["m"], s["x"], s["y"]))
        return len(hubs) - 1
    seq = []  # (hub or None, step index)
    for i, s in enumerate(steps):
        if s["bg"] or s["only"]:
            continue
        if s["k"] in VISIT and s["npc"] and s["m"] and s["x"] is not None:
            seq.append((hub_of(s), i))
        elif s["k"] in ("objective", "accept", "turnin", "note", "goto", "grind") and s["m"]:
            seq.append((None, i))
    visits = []  # [hub, [step indexes]]
    for h, i in seq:
        if h is not None and visits and visits[-1][0] == h and visits[-1][2]:
            visits[-1][1].append(i)
        elif h is not None:
            visits.append([h, [i], True])
        elif visits:
            visits[-1][2] = False  # left the hub
    found = []
    for a, (h, idx, _) in enumerate(visits):
        nxt = next((b for b in range(a + 1, len(visits)) if visits[b][0] == h), None)
        if nxt is None or not any(visits[c][0] != h for c in range(a + 1, nxt)) and idx[-1] + 1 == visits[nxt][1][0]:
            continue
        taken = {steps[i]["q"] for i in idx if steps[i]["k"] == "accept"}
        handed = {steps[i]["q"] for i in idx if steps[i]["k"] == "turnin"}
        between = steps[idx[-1] + 1:visits[nxt][1][0]]
        used = {s["q"] for s in between if s["q"]}
        if taken & used:
            continue
        first = not any(visits[c][0] == h for c in range(a))
        if first and not handed:
            continue  # the first stop only takes quests: nothing to merge it into
        place = lambda t: {"m": int(t["m"]), "x": t["x"], "y": t["y"]}
        before = next((place(steps[i]) for i in range(idx[0] - 1, -1, -1)
                       if steps[i]["m"] and steps[i]["x"] is not None and not steps[i]["bg"]), None)
        after = next((place(t) for t in between if t["m"] and t["x"] is not None and not t["bg"]), None)
        found.append((steps[idx[0]], [steps[i] for i in idx], len(between), (before, place(steps[idx[0]]), after)))
    return found, len([v for v in visits]), len(hubs)


def straight_lines(legs, raw):
    """Yards of each leg from the planner's walks. A walk lists its start and its turns, not its
    end, and is empty when the straight line is clear (at any distance): the world position of
    every place comes from a line fitted per map and axis through the starts of the measured
    walks, which closes each walk to its end and gives the straight line of the empty ones."""
    def length(w):
        return sum(math.hypot(w[i + 2] - w[i], w[i + 3] - w[i + 1]) for i in range(0, len(w) - 3, 2))
    pts = {}  # map -> [(map x, map y, world north, world west)]
    for (a, b), w in zip(legs, raw):
        if len(w) >= 2:
            pts.setdefault(a["m"], []).append((a["x"], a["y"], w[0], w[1]))
    def line(pairs):
        n = len(pairs)
        mx, my = sum(p for p, _ in pairs) / n, sum(q for _, q in pairs) / n
        var = sum((p - mx) ** 2 for p, _ in pairs)
        if var <= 25:
            return None
        k = sum((p - mx) * (q - my) for p, q in pairs) / var
        return k, my - k * mx
    world = {}
    for m, ps in pts.items():
        north, west = line([(y, n) for _, y, n, _ in ps]), line([(x, w) for x, _, _, w in ps])
        if north and west:
            world[m] = lambda p, north=north, west=west: (north[0] * p["y"] + north[1], west[0] * p["x"] + west[1])
    out = []
    for (a, b), w in zip(legs, raw):
        if a["m"] != b["m"] or a["m"] not in world:
            out.append(length(w) if len(w) >= 4 else None)
            continue
        start, end = world[a["m"]](a), world[b["m"]](b)
        direct = math.hypot(end[0] - start[0], end[1] - start[1])
        if len(w) >= 2:
            out.append(max(direct, length(w) + math.hypot(end[0] - w[-2], end[1] - w[-1])))
        else:
            out.append(direct)
    return out


def walks(legs):
    """Yards of each leg ((from, to) places) from the planner, None where it finds no walk."""
    root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    cmd = [os.path.join(root, "target/release/fg"), "--db", os.path.join(root, "data/forever.sqlite"), "guide-walks", "-"]
    ask = {"faction": "horde", "legs": [{"from": a, "to": b, "level": 30} for a, b in legs]}
    p = subprocess.run(cmd, input=json.dumps(ask), capture_output=True, text=True, cwd=root)
    if p.returncode != 0:
        sys.exit(p.stderr)
    return straight_lines([(x["from"], x["to"]) for x in ask["legs"]], json.loads(p.stdout)["walks"])


args = sys.argv[1:]
built = "addon/Pathwright_Guide/Builtin"
if args[:1] == ["--dir"]:
    built, args = args[1], args[2:]
walk = "--walk" in args
args = [a for a in args if a != "--walk"]
total = 0
for path in sorted(glob.glob(built + "/*.lua")):
    name, steps = steps_of(path)
    if args and not any(a.lower() in name.lower() for a in args):
        continue
    found, visits, hubs = trips(steps)
    total += len(found)
    print(f"{name}: {hubs} hubs, {visits} visits, {len(found)} that could wait for the next visit")
    detours = {}
    if walk and found:
        legs = []
        for _, _, _, (a, h, b) in found:
            legs += [(a or h, h), (h, b or h), (a or h, b or h)]
        yards = walks(legs)
        for n in range(len(found)):
            to, on, straight = yards[3 * n:3 * n + 3]
            a, h, b = found[n][3]
            same = lambda u, v: not u or not v or u == v
            ok = lambda u, v, d: d is not None or same(u, v)
            if ok(a, h, to) and ok(h, b, on) and ok(a, b, straight):
                detours[n] = f"{int((to or 0) + (on or 0) - (straight or 0))} yd out of the way"
            else:
                detours[n] = "far (another zone, or no place on this map measured)"
    for n, (first, here, gap, _) in enumerate(found):
        what = ", ".join(s["t"].replace("Turn in ", "hand in ").replace("Accept ", "take ") for s in here[:4])
        print(f"    {what}{' ...' if len(here) > 4 else ''}  [{len(here)} steps; back here {gap} steps later{'; ' + detours[n] if n in detours else ''}]")
print(total, "in all")
