"""Check the built guides as one chain, from each starter guide to 60.

    python3 addon/tools/guide_check.py [--dir <built guides>] [-v]

For every quest taken, along the chain of `next` guides:
  - its prerequisites (the built step's `pre`: all of them, `pa`: any of them, which are the
    database's unless the script says `after` or `nopre`) that some guide of the chain does are
    handed in before it is taken, by the same kind of character;
  - the planned level has reached its minimum level;
  - it is taken before its objectives and its hand-in, and handed in once.
The builder checks a single guide; this follows a quest through the guides it is carried across.
-v also lists prerequisites no guide of the chain does (class, race or profession quests, or data).
"""
import glob, re, sys

args = sys.argv[1:]
built = "addon/Pathwright_Guide/Builtin"
if args[:1] == ["--dir"]:
    built, args = args[1], args[2:]
verbose = "-v" in args


def ints(text):
    return [int(x) for x in re.findall(r"\d+", text)]


def load(path):
    text = open(path).read()
    name = re.search(r'name = "([^"]+)"', text).group(1)
    nxt = re.search(r'\bnext = (?:\{ *\w+ = )?"([^"]+)"', text)
    carry = re.search(r"\bcarry = \{([^}]*)\}", text)
    steps = []
    for m in re.finditer(r'\{ k = "(\w+)", t = "((?:[^"\\]|\\.)*)"(.*)', text):
        rest = m.group(3)
        one = lambda key: (lambda r: int(r.group(1)) if r else None)(re.search(r"\b%s = (\d+)" % key, rest))
        many = lambda key: (lambda r: ints(r.group(1)) if r else [])(re.search(r"\b%s = \{([^}]*)\}" % key, rest))
        steps.append({"k": m.group(1), "t": m.group(2), "q": one("q"), "lvl": one("lvl"), "min": one("min"),
                      "pre": many("pre"), "pa": many("pa"), "only": set(many("only")), "by": " by = true" in rest})
    return name, {"next": nxt.group(1) if nxt else None, "steps": steps, "carry": set(ints(carry.group(1))) if carry else set()}


guides = dict(load(p) for p in sorted(glob.glob(built + "/*.lua")))
targets = {g["next"] for g in guides.values()}
starts = sorted(n for n in guides if n not in targets)
problems, notes = set(), set()
for start in starts:
    chain, n = [], start
    while n in guides and n not in chain:
        chain.append(n)
        n = guides[n]["next"]
    if len(chain) < 3:
        continue  # a zone guide on its own: the builder's checks cover it
    done_somewhere = {s["q"] for g in chain for s in guides[g]["steps"] if s["k"] == "turnin"}
    taken, handed = {}, {}  # quest -> the variants (empty set: all) that took / handed it in
    def covers(have, who):
        return have is not None and (not have or (who and who <= have))
    first = True
    everyone = set()
    def together(quests, who):
        """Whether the characters `who` (empty: all) have each handed in one of `quests`."""
        have = set()
        for p in quests:
            if p in handed:
                if not handed[p]:
                    return True
                have |= handed[p]
        return bool(have) and (who or everyone) <= have
    for g in chain:
        # The characters a step is for are numbered per guide: what an earlier guide did for some
        # of them counts for all here (a class quest is taken and handed in by its class).
        taken, handed = {q: set() for q in taken}, {q: set() for q in handed}
        everyone = set()
        for s in guides[g]["steps"]:
            everyone |= s["only"]
        for s in guides[g]["steps"]:
            q, who = s["q"], s["only"]
            if q is None:
                continue
            where = f"{g}: {s['t']}"
            if s["k"] == "accept":
                for p in s["pre"]:
                    if p in done_somewhere and not covers(handed.get(p), who):
                        problems.add(f"{where}: its prerequisite {p} is not handed in before (chain from {start})")
                    elif p not in done_somewhere:
                        notes.add(f"{where}: prerequisite {p} is done by no guide of the chain from {start}")
                any_of = [p for p in s["pa"] if p in done_somewhere]
                if any_of and not together(any_of, who):
                    problems.add(f"{where}: none of its prerequisites {any_of} is handed in before (chain from {start})")
                elif s["pa"] and not any_of:
                    notes.add(f"{where}: none of its prerequisites {s['pa']} is done by a guide of the chain from {start}")
                if s["min"] and s["lvl"] and s["lvl"] < s["min"]:
                    problems.add(f"{where}: needs level {s['min']}, planned at {s['lvl']}")
                if q in handed and covers(handed[q], who):
                    problems.add(f"{where}: taken again after it was handed in (chain from {start})")
                taken[q] = set() if (q in taken and not taken[q]) or not who else taken.get(q, set()) | who
            elif s["k"] in ("objective", "turnin"):
                carried = q in guides[g]["carry"] and (first or q not in done_somewhere or q not in taken)
                if not covers(taken.get(q), who) and not carried and not s["by"]:
                    problems.add(f"{where}: quest {q} is not taken before (chain from {start})")
                if s["k"] == "turnin":
                    if q in handed and covers(handed[q], who):
                        problems.add(f"{where}: handed in twice (chain from {start})")
                    handed[q] = set() if (q in handed and not handed[q]) or not who else handed.get(q, set()) | who
        first = False
for line in sorted(problems):
    print("PROBLEM", line)
if verbose:
    for line in sorted(notes):
        print("note", line)
print(f"{len(guides)} guides, {len(starts)} chains, {len(problems)} problem(s), {len(notes)} note(s)")
sys.exit(1 if problems else 0)
