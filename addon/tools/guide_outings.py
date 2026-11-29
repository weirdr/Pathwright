"""A second opinion, from the app's planner, on the order of each outing in the built guides.

    python3 addon/tools/guide_outings.py [--dir <built guides>] [--min <yards>] [name part ...]

An outing is the run of steps done in the field between two visits to a hub (accept, hand in,
trainer, inn, flight master at an NPC). For each outing of three places or more, the planner's
walking distances (target/release/fg guide-walks: the walks the guides are built with) between
every pair of its places give the walk of the script's order and the shortest order that starts
from the step before the outing, ends at the step after it, and keeps the steps of one quest in
their order. Outings whose best order saves at least --min yards (default 400) and 15% are listed
with that order. An objective's place is one point of an area, so this is a hint, not a verdict:
read the outing before moving anything. Outings the planner cannot walk through (another zone, no
terrain data) are counted as "not measured".
"""
import glob, itertools, json, math, os, re, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
args = sys.argv[1:]
built, least = os.path.join(ROOT, "addon/Pathwright_Guide/Builtin"), 400
while args[:1] and args[0] in ("--dir", "--min"):
    if args[0] == "--dir":
        built = args[1]
    else:
        least = int(args[1])
    args = args[2:]
VISIT = {"accept", "turnin", "train", "bind", "flight_master", "sell"}


def load(path):
    text = open(path).read()
    name = re.search(r'name = "([^"]+)"', text).group(1)
    out = []
    for m in re.finditer(r'\{ k = "(\w+)", t = "((?:[^"\\]|\\.)*)"(.*)', text):
        rest = m.group(3)
        num = lambda key: (lambda r: float(r.group(1)) if r else None)(re.search(r"\b%s = (-?[\d.]+)" % key, rest))
        out.append({"k": m.group(1), "t": m.group(2).replace('\\"', '"'), "q": num("q"), "m": num("m"), "x": num("x"),
                    "y": num("y"), "bg": " bg = true" in rest, "only": " only = " in rest,
                    "npc": ' e = "npc"' in rest or ' e = "object"' in rest})
    return name, out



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
    cmd = [os.path.join(ROOT, "target/release/fg"), "--db", os.path.join(ROOT, "data/forever.sqlite"), "guide-walks", "-"]
    ask = {"faction": "horde", "legs": [{"from": a, "to": b, "level": 40} for a, b in legs]}
    p = subprocess.run(cmd, input=json.dumps(ask), capture_output=True, text=True, cwd=ROOT)
    if p.returncode != 0:
        sys.exit(p.stderr)
    return straight_lines([(x["from"], x["to"]) for x in ask["legs"]], json.loads(p.stdout)["walks"])


def place(s):
    return (int(s["m"]), s["x"], s["y"])


def outings(steps):
    """[(place before, [nodes], place after)]: a node is [place, [steps]] of one spot."""
    out, cur, before = [], None, None
    for s in steps:
        if s["bg"] or s["only"] or not s["m"] or s["x"] is None:
            continue
        hub = s["k"] in VISIT and s["npc"]
        if hub:
            if cur:
                out.append((before, cur, place(s)))
            cur, before = None, place(s)
        elif s["k"] in ("objective", "accept", "turnin", "note", "goto"):
            cur = cur or []
            if cur and cur[-1][0] == place(s):
                cur[-1][1].append(s)
            else:
                cur.append([place(s), [s]])
    return [o for o in out if len(o[1]) >= 3 and o[0]]


def best_order(n, dist, must):
    """The cheapest order of nodes 1..n from node 0 to node n + 1, `must`: (a, b) a before b."""
    def cost(order):
        path = [0] + list(order) + [n + 1]
        return sum(dist[a][b] for a, b in zip(path, path[1:]))
    def ok(order):
        at = {v: i for i, v in enumerate(order)}
        return all(at[a] < at[b] for a, b in must)
    nodes = list(range(1, n + 1))
    if n <= 8:
        return min((o for o in itertools.permutations(nodes) if ok(o)), key=cost)
    order, better = nodes[:], True
    while better:  # move one node elsewhere while it shortens the walk
        better = False
        for i in range(n):
            for j in range(n):
                if i == j:
                    continue
                trial = order[:]
                trial.insert(j, trial.pop(i))
                if ok(trial) and cost(trial) < cost(order) - 1:
                    order, better = trial, True
    return tuple(order)


total = unmeasured = 0
for path in sorted(glob.glob(built + "/*.lua")):
    name, steps = load(path)
    if args and not any(a.lower() in name.lower() for a in args):
        continue
    found = outings(steps)
    legs, index = [], {}
    for before, nodes, after in found:
        pts = [before] + [n[0] for n in nodes] + [after]
        for a in pts:
            for b in pts:
                if a != b and (a, b) not in index:
                    index[(a, b)] = len(legs)
                    legs.append(({"m": a[0], "x": a[1], "y": a[2]}, {"m": b[0], "x": b[1], "y": b[2]}))
    yards = walks(legs) if legs else []
    lines = []
    for before, nodes, after in found:
        pts = [before] + [n[0] for n in nodes] + [after]
        n = len(nodes)
        dist = [[0 if a == b else yards[index[(a, b)]] for b in pts] for a in pts]
        if any(d is None for row in dist for d in row):
            unmeasured += 1
            continue
        must = set()
        for i in range(n):
            for j in range(i + 1, n):
                if {s["q"] for s in nodes[i][1] if s["q"]} & {s["q"] for s in nodes[j][1] if s["q"]}:
                    must.add((i + 1, j + 1))
        script = sum(dist[a][b] for a, b in zip(range(n + 1), range(1, n + 2)))
        order = best_order(n, dist, must)
        chain = [0] + list(order) + [n + 1]
        best = sum(dist[a][b] for a, b in zip(chain, chain[1:]))
        if script - best >= least and best <= script * 0.85 and list(order) != list(range(1, n + 1)):
            total += 1
            label = lambda node: node[1][0]["t"][:46]
            lines.append(f"  {int(script)} yd as written, {int(best)} yd reordered (saves {int(script - best)}):")
            lines.append("      now:  " + " > ".join(label(nd) for nd in nodes))
            lines.append("      best: " + " > ".join(label(nodes[i - 1]) for i in order))
    print(f"{name}: {len(found)} outings of three places or more, {len(lines) // 3} worth a look")
    for line in lines:
        print(line)
print(f"{total} outings worth a look; {unmeasured} not measured")
