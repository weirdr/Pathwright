"""The quests of the built guides that hang on a low drop rate.

    python3 addon/tools/guide_drops.py [--min <kills>] [name part ...]

For every quest a guide does whose objective is an item dropped by mobs: the kills one character
needs on average (amount / best drop chance of the data, m_item_source), its experience, and what
speaks for keeping it: another quest of the guides needs it handed in first (a chain), the same
mobs are killed for another quest of the guide anyway, or the item also comes from an object or a
vendor. Quests above --min kills (default 30) are listed, the worst experience per kill first.
"""
import glob, os, re, sqlite3, sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
args = sys.argv[1:]
least = 30
if args[:1] == ["--min"]:
    least, args = int(args[1]), args[2:]
db = sqlite3.connect(os.path.join(ROOT, "data/forever.sqlite"))
guides = {}
for path in sorted(glob.glob(os.path.join(ROOT, "addon/Pathwright_Guide/Builtin/*.lua"))):
    text = open(path).read()
    name = re.search(r'name = "([^"]+)"', text).group(1)
    steps = []
    for m in re.finditer(r'\{ k = "(\w+)", t = "((?:[^"\\]|\\.)*)"(.*)', text):
        rest = m.group(3)
        one = lambda key: (lambda r: int(r.group(1)) if r else None)(re.search(r"\b%s = (\d+)" % key, rest))
        many = lambda key: (lambda r: [int(x) for x in re.findall(r"\d+", r.group(1))] if r else [])(re.search(r"\b%s = \{([^}]*)\}" % key, rest))
        steps.append({"k": m.group(1), "q": one("q"), "o": one("o"), "pre": many("pre"), "pa": many("pa"), "mi": many("mi"),
                      "only": " only = " in rest, "lvl": one("lvl")})
    guides[name] = steps
needed = set()  # quests another quest of the guides waits for
done = set()
for steps in guides.values():
    for s in steps:
        if s["k"] == "accept":
            needed |= set(s["pre"]) | set(s["pa"])
        if s["k"] == "turnin":
            done.add(s["q"])
rows = []
for name, steps in guides.items():
    mobs_of = {}  # quest -> mobs its objectives kill, in this guide
    for s in steps:
        if s["k"] == "objective" and s["q"]:
            mobs_of.setdefault(s["q"], set()).update(s["mi"])
    for q in sorted({s["q"] for s in steps if s["k"] == "turnin" and s["q"]}):
        if any(s["only"] for s in steps if s["q"] == q):
            continue  # a class or race quest
        quest = db.execute("select name, level, coalesce(xp, 0), next_in_chain from m_quest where id=?", (q,)).fetchone()
        if not quest:
            continue
        worst = None
        for item, amount in db.execute("select target_id, coalesce(amount, 1) from m_quest_objective where quest_id=? and type='item'", (q,)):
            src = db.execute("select from_type, from_id, chance from m_item_source where item_id=?", (item,)).fetchall()
            if any(t in ("vendor", "object", "item", "quest") for t, _, _ in src) or not src:
                continue
            chances = [(c / 100 if c > 1 else c, i) for t, i, c in src if t == "npc" and c]
            if not chances:
                continue
            best = max(c for c, _ in chances)
            kills = amount / best
            droppers = {i for c, i in chances if c >= best / 3}
            if worst is None or kills > worst[0]:
                worst = (kills, item, amount, best, droppers)
        if not worst or worst[0] < least:
            continue
        kills, item, amount, best, droppers = worst
        shared = sorted(o for o, mobs in mobs_of.items() if o != q and mobs & droppers)
        iname = (db.execute("select name from m_item where id=?", (item,)).fetchone() or ["?"])[0]
        lvl = next((s["lvl"] for s in steps if s["q"] == q and s["lvl"]), None)
        rows.append((quest[2] / kills, name, q, quest[0], quest[1], quest[2], amount, iname, best, kills,
                     q in needed or bool(quest[3] and quest[3] in done), shared, lvl))
for xpk, name, q, qn, ql, xp, amount, iname, best, kills, chain, shared, lvl in sorted(rows):
    if args and not any(a.lower() in name.lower() for a in args):
        continue
    why = ("CHAIN " if chain else "") + (f"same mobs as {shared} " if shared else "")
    print(f"{int(xpk):>4} XP/kill  {int(kills):>4} kills  {amount} x {iname} at {best:.0%}  {q} {qn} (L{ql}, {xp} XP, done at {lvl})  [{name}]  {why}")
print(len(rows), "quests listed")
