#!/usr/bin/env python3
"""Write the class quest inventory of this folder from the game data.

    python3 -I notes/class_quests/make_inventory.py data/forever.sqlite

One file per class (warrior.md ...) and README.md (how to read them, the counts, the class quests
the guide scripts already hold, and what looks wrong in the data). Read-only on the database.
"""
import glob, json, os, re, sqlite3, sys
from collections import defaultdict

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
db = sqlite3.connect(sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "data", "forever.sqlite"))
qa = lambda sql, *a: db.execute(sql, a).fetchall()

CLASSES = [("warrior", 1), ("paladin", 2), ("hunter", 3), ("rogue", 4), ("priest", 5), ("shaman", 7),
           ("mage", 8), ("warlock", 9), ("druid", 11)]
CLASS_NAME = {i: n for n, i in CLASSES}
RACES = {1: "Human", 2: "Orc", 3: "Dwarf", 4: "Night Elf", 5: "Undead", 6: "Tauren", 7: "Gnome", 8: "Troll",
         95: "High Order", 96: "Windshaper"}
RACE_BIT = {1: 0, 2: 1, 3: 2, 4: 3, 5: 4, 6: 5, 7: 6, 8: 7, 95: 32, 96: 33}
ALLIANCE, HORDE = [1, 3, 4, 7, 95], [2, 5, 6, 8, 96]
ALL_MASK = sum(1 << RACE_BIT[r] for r in RACES)

# ---- tables ------------------------------------------------------------------------------------
area_name = dict(qa("select ID, AreaName_lang from client_areatable"))
npc = {i: (n, sub) for i, n, sub in qa("select id, name, subname from m_npc")}
obj = dict(qa("select id, name from m_object"))
item = dict(qa("select id, name from m_item"))
spell = dict(qa("select ID, Name_lang from client_spellname"))
sort_name = dict(qa("select ID, SortName_lang from client_questsort"))

dungeon_of_area = {}
for area, name, alt in qa("select area, name, alt_areas from dungeon"):
    dungeon_of_area[area] = name
    for a in json.loads(alt) if alt and alt != "null" else []:
        dungeon_of_area[a] = name

spawns = defaultdict(list)  # (type, id) -> [(zone, x, y)]
for t, i, z, x, y in qa("select entity_type, entity_id, zone_id, x, y from m_spawn"):
    spawns[(t, i)].append((z, x, y))
dspawns = defaultdict(set)  # (type, id) -> {instance name}
for t, i, a in qa("select entity_type, entity_id, area from dungeon_spawn"):
    dspawns[(t, i)].add(dungeon_of_area.get(a) or area_name.get(a) or f"area {a}")

sources = defaultdict(list)  # item -> [(from_type, from_id, chance)]
for i, ft, fi, ch in qa("select item_id, from_type, from_id, chance from m_item_source"):
    sources[i].append((ft, fi, ch or 0))
for n, i in qa("select npc_id, item_id from m_vendor_stock"):
    if not any(ft == "vendor" and fi == n for ft, fi, _ in sources[i]):
        sources[i].append(("vendor", n, 0))

quests = {}
cols = ("id name level min_level races_mask classes_mask zone_or_sort objectives_text source_item_id "
        "next_in_chain breadcrumb_for parent_quest special_flags required_skill_id required_skill_value "
        "required_min_rep_faction required_min_rep_value required_spell in_client extra requirements "
        "time_limit reward_spell status").split()
for row in qa(f"select {', '.join(cols)} from m_quest"):
    quests[row[0]] = dict(zip(cols, row))
links = defaultdict(lambda: defaultdict(list))
for q, kind, other in qa("select quest_id, kind, other_id from m_quest_link"):
    links[q][kind].append(other)
needed_by = defaultdict(list)
for q, kinds in links.items():
    for kind in ("pre_all", "pre_any"):
        for other in kinds.get(kind, []):
            needed_by[other].append(q)
relations = defaultdict(lambda: defaultdict(list))
for q, role, t, i in qa("select quest_id, role, entity_type, entity_id from m_quest_relation"):
    relations[q][role].append((t, i))
objectives = defaultdict(list)
for row in qa("select quest_id, idx, type, target_id, amount, text, extra from m_quest_objective order by quest_id, idx"):
    objectives[row[0]].append(row[1:])
rewards = defaultdict(list)
for q, i, c, choice in qa("select quest_id, item_id, count, choice from m_quest_reward"):
    rewards[q].append((i, c, choice))
abilities = defaultdict(list)
for q, cls, name, sp, lvl in qa("""select c.quest_id, r.class_id, r.name, r.spell_id, r.min_level
        from m_class_requirement_quest c join m_class_requirement r on r.id = c.requirement_id"""):
    abilities[q].append((cls, name, sp, lvl))
combos = defaultdict(set)  # class -> races of the client's own table (the two new races are not in it)
for r, c in qa("select RaceID, ClassID from client_charbaseinfo"):
    if r in RACES:
        combos[c].add(r)

# ---- class quests in the guide scripts ---------------------------------------------------------
in_scripts = defaultdict(lambda: defaultdict(set))  # quest -> script -> {verbs}
only_lines = defaultdict(list)  # class -> [(script, line no, line)]
for path in sorted(glob.glob(os.path.join(ROOT, "addon", "guides", "*.guide"))):
    script = os.path.basename(path)
    for n, line in enumerate(open(path, encoding="utf-8"), 1):
        line = line.strip()
        m = re.match(r"(accept|turnin|do)\s+(.*)", line)
        if not m:
            continue
        verb, rest = m.groups()
        ids = []
        for word in rest.split():
            w = re.match(r"(\d+)(\.\d+)?$", word)
            if not w:
                break
            ids.append(int(w.group(1)))
        for i in ids:
            in_scripts[i][script].add(verb)
        o = re.search(r"\bonly\s+([a-z ]+?)(?=\s+(?:at|icon|in|r|spots|after|have)\b|\s*\"|\s*$)", rest)
        if o:
            for word in o.group(1).split():
                if word in dict(CLASSES):
                    only_lines[word].append((script, n, line))


# ---- words -------------------------------------------------------------------------------------
def races_of(mask):
    mask = mask or 0
    return [r for r in RACES if mask >> RACE_BIT[r] & 1] if mask else list(RACES)


def faction(mask):
    mask = mask or 0
    if not mask or mask & ALL_MASK == ALL_MASK:
        return "both"
    rs = races_of(mask)
    for name, side in (("Horde", HORDE), ("Alliance", ALLIANCE)):
        if all(r in side for r in rs):
            return name if len(rs) == len(side) else f"{name}: " + ", ".join(RACES[r] for r in rs)
    return ", ".join(RACES[r] for r in rs) or f"mask {mask}"


def classes_of(mask):
    return [n for n, i in CLASSES if (mask or 0) >> (i - 1) & 1]


def zone(z):
    name = area_name.get(z) or dungeon_of_area.get(z) or f"area {z}"
    return f"{name} [INSTANCE]" if z in dungeon_of_area else name


def place(kind, i):
    """Where an npc or object stands: its zone with the most spawns, then the others."""
    rows = spawns.get((kind, i), [])
    inst = sorted(dspawns.get((kind, i), ()))
    out = []
    by = defaultdict(list)
    for z, x, y in rows:
        by[z].append((x, y))
    for z, pts in sorted(by.items(), key=lambda kv: -len(kv[1]))[:3]:
        pts = [(x, y) for x, y in pts if x is not None and y is not None and x >= 0 and y >= 0]
        if not pts:
            out.append(zone(z))
        elif len(pts) <= 3:
            out.append(zone(z) + " " + " / ".join(sorted({f"{x:.1f},{y:.1f}" for x, y in pts})))
        else:
            cx, cy = sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts)
            out.append(f"{zone(z)} around {cx:.1f},{cy:.1f} ({len(pts)} spawns)")
    if len(by) > 3:
        out.append(f"and {len(by) - 3} more zones")
    inst = [n for n in inst if not any(n in text for text in out)]
    if inst:
        out.append("INSTANCE: " + ", ".join(inst))
    return "; ".join(out) if out else None


def entity(kind, i, where=True):
    if kind == "npc":
        name = npc.get(i, (None, None))[0] or "?"
    elif kind == "object":
        name = obj.get(i) or "?"
    else:
        name = item.get(i) or "?"
    label = f"{name} ({kind} {i})"
    if not where or kind == "item":
        return label
    return f"{label} at {place(kind, i) or 'NO SPAWN IN DATA'}"


def item_sources(i, limit=3):
    rows = sources.get(i, [])
    if not rows:
        return "no source in data"
    out = []
    # Those with a place first: the data holds copies of some mobs that stand nowhere.
    drops = sorted((r for r in rows if r[0] in ("npc", "object")),
                   key=lambda r: (not (spawns.get((r[0], r[1])) or dspawns.get((r[0], r[1]))), -r[2]))
    for ft, fi, ch in drops[:limit]:
        pct = f" {ch * 100:.3g}%" if ch else ""
        out.append(f"{entity(ft, fi)}{pct}")
    if len(drops) > limit:
        out.append(f"and {len(drops) - limit} more droppers")
    vendors = [r for r in rows if r[0] == "vendor"]
    for ft, fi, _ in vendors[:2]:
        out.append("sold by " + entity("npc", fi))
    if len(vendors) > 2:
        out.append(f"and {len(vendors) - 2} more vendors")
    for ft, fi, _ in [r for r in rows if r[0] == "item"][:2]:
        out.append(f"inside {entity('item', fi)}")
    return "; ".join(out)


def qref(i):
    q = quests.get(i)
    if not q:
        return f"{i} (not in data)"
    note = "" if q["status"] == "available" else f", {q['status']}"
    cls = "" if q["classes_mask"] else ", any class"
    return f"{i} {q['name']} (min {q['min_level']}{cls}{note})"


problems = defaultdict(list)  # class -> [text]


def objective_line(q, o):
    idx, kind, target, amount, text, extra = o
    count = f" x{amount}" if amount and amount > 1 else ""
    if kind in ("creature", "killcredit"):
        where = place("npc", target)
        if not where:
            problems[q].append(f"objective {idx}: npc {target} has no spawn")
        return f"{idx}. {kind}: {entity('npc', target)}{count}" + (f" \"{text}\"" if text else "")
    if kind == "object":
        if not place("object", target):
            problems[q].append(f"objective {idx}: object {target} has no spawn")
        return f"{idx}. object: {entity('object', target)}{count}"
    if kind == "item":
        src = item_sources(target)
        if src == "no source in data":
            problems[q].append(f"objective {idx}: item {target} {item.get(target)} has no source")
        return f"{idx}. item: {item.get(target) or '?'} (item {target}){count}; from: {src}"
    if kind == "trigger":
        at = ""
        try:
            for z, pts in (json.loads(extra) if extra else {}).items():
                at += f" at {zone(int(z))} " + " / ".join(f"{x},{y}" for x, y in pts)
        except (ValueError, TypeError):
            pass
        if not at:
            problems[q].append(f"objective {idx}: trigger without a place")
        return f"{idx}. trigger: \"{text or ''}\"{at or ' (no place in data)'}"
    if kind == "reputation":
        return f"{idx}. reputation: faction {target} to {amount}"
    if kind == "spell":
        return f"{idx}. spell: {spell.get(target) or '?'} (spell {target})" + (f" \"{text}\"" if text else "")
    if kind == "talk":
        return f"{idx}. talk: {entity('npc', target)}" + (f" \"{text}\"" if text else "")
    return f"{idx}. {kind}: {target} {text or ''}"


def quest_block(i, cls):
    q = quests[i]
    out = [f"### {i} {q['name']}", ""]
    head = [f"min level {q['min_level']}", f"quest level {q['level']}", f"faction: {faction(q['races_mask'])}"]
    if (q["special_flags"] or 0) & 1:
        head.append("REPEATABLE")
    shared = [c for c in classes_of(q["classes_mask"]) if c != cls]
    if shared:
        head.append("shared with " + ", ".join(shared))
    z = q["zone_or_sort"] or 0
    head.append("sorted in " + (zone(z) if z > 0 else sort_name.get(-z) or f"sort {-z}"))
    if q["in_client"] == 0:
        head.append("not in the client's data")
    if q["time_limit"]:
        head.append(f"timed: {q['time_limit']} s")
    if q["required_skill_id"]:
        head.append(f"needs skill {q['required_skill_id']} at {q['required_skill_value']}")
    if q["required_min_rep_faction"]:
        head.append(f"needs reputation {q['required_min_rep_value']} with faction {q['required_min_rep_faction']}")
    if q["required_spell"]:
        head.append(f"needs spell {spell.get(q['required_spell']) or q['required_spell']}")
    out.append("- " + "; ".join(head))

    rel = relations.get(i, {})
    starts = rel.get("start", [])
    if not starts:
        out.append("- Start: NONE IN DATA" + (f" (source item {q['source_item_id']} {item.get(q['source_item_id'])})"
                                             if q["source_item_id"] else ""))
        problems[i].append("no giver in data")
    for kind, e in starts:
        if kind == "item":
            out.append(f"- Start: item {item.get(e) or '?'} (item {e}); from: {item_sources(e)}")
        else:
            out.append(f"- Start: {entity(kind, e)}")
            if not place(kind, e):
                problems[i].append(f"giver {kind} {e} has no spawn")
    ends = rel.get("end", [])
    if not ends:
        out.append("- End: NONE IN DATA")
        problems[i].append("no taker in data")
    for kind, e in ends:
        out.append(f"- End: {entity(kind, e)}")
        if not place(kind, e):
            problems[i].append(f"taker {kind} {e} has no spawn")

    ln = links.get(i, {})
    for kind, label in (("pre_all", "Needs all of"), ("pre_any", "Needs any of"), ("exclusive", "Exclusive with"),
                        ("in_group", "In a group with"), ("breadcrumb", "Breadcrumb to it"), ("child", "Child")):
        if ln.get(kind):
            out.append(f"- {label}: " + "; ".join(qref(o) for o in sorted(ln[kind])))
    if q["breadcrumb_for"]:
        out.append(f"- Breadcrumb for: {qref(q['breadcrumb_for'])}")
    if q["parent_quest"]:
        out.append(f"- Parent quest: {qref(q['parent_quest'])}")
    if q["next_in_chain"]:
        out.append(f"- Next in chain: {qref(q['next_in_chain'])}")
    opens = sorted(set(needed_by.get(i, [])) - {q["next_in_chain"]})
    if opens:
        out.append("- Opens: " + "; ".join(qref(o) for o in opens))

    objs = objectives.get(i, [])
    if objs:
        out.append("- Objectives:")
        out += ["  " + objective_line(i, o) for o in objs]
    else:
        out.append("- Objectives: none in data (a talk or delivery quest, or not recorded)")
    if q["requirements"]:
        try:
            out.append("- Quest log lines: " + "; ".join(json.loads(q["requirements"])))
        except ValueError:
            pass
    if q["source_item_id"]:
        out.append(f"- Given with the quest: {item.get(q['source_item_id']) or '?'} (item {q['source_item_id']})")
    if q["objectives_text"]:
        text = re.sub(r"\$[Bb]", " ", q["objectives_text"]).strip()
        out.append("- Text: " + (text if len(text) < 320 else text[:317] + "..."))

    rw = []
    if q["reward_spell"]:
        rw.append(f"spell {spell.get(q['reward_spell']) or '?'} ({q['reward_spell']})")
    for c, name, sp, lvl in abilities.get(i, []):
        rw.append(f"class ability: {name} (spell {sp}, {CLASS_NAME.get(c, c)}, level {lvl})")
    given = [f"{item.get(it) or '?'} ({it})" + (f" x{c}" if c and c > 1 else "") for it, c, ch in rewards.get(i, []) if not ch]
    choice = [f"{item.get(it) or '?'} ({it})" for it, c, ch in rewards.get(i, []) if ch]
    if given:
        rw.append("items: " + ", ".join(given[:8]))
    if choice:
        rw.append("choice of: " + ", ".join(choice[:8]))
    out.append("- Reward: " + ("; ".join(rw) if rw else "none in data"))
    if in_scripts.get(i):
        out.append("- In the guide scripts: " + ", ".join(f"{s} ({'/'.join(sorted(v))})" for s, v in sorted(in_scripts[i].items())))
    out.append("")
    return out


# ---- chains ------------------------------------------------------------------------------------
def chains(ids):
    """Connected groups over prerequisites and next_in_chain, each in an order that respects them."""
    ids = set(ids)
    before = defaultdict(set)
    for i in ids:
        for kind in ("pre_all", "pre_any"):
            for o in links.get(i, {}).get(kind, []):
                if o in ids:
                    before[i].add(o)
        nxt = quests[i]["next_in_chain"]
        if nxt in ids and i not in before[nxt]:
            before[nxt].add(i)
    parent = {i: i for i in ids}

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    for i, bs in before.items():
        for b in bs:
            parent[find(i)] = find(b)
    groups = defaultdict(list)
    for i in ids:
        groups[find(i)].append(i)
    out = []
    for members in groups.values():
        left, order = set(members), []
        while left:
            ready = [i for i in left if not (before[i] & left)] or list(left)  # a loop: break it
            nxt = min(ready, key=lambda i: (quests[i]["min_level"] or 0, i))
            order.append(nxt)
            left.remove(nxt)
        branches = any(len(before[i]) > 1 for i in members) or len({b for i in members for b in before[i]}) < len(members) - 1
        out.append((order, branches))
    out.sort(key=lambda c: (min(quests[i]["min_level"] or 0 for i in c[0]), c[0][0]))
    return out, before


def union_faction(ids):
    mask = 0
    for i in ids:
        m = quests[i]["races_mask"] or 0
        if not m:
            return "both"
        mask |= m
    return faction(mask)


INTRO = """Made by `make_inventory.py` from `data/forever.sqlite`; do not edit by hand. See README.md of this
folder for how to read it.
"""

summary = []
class_ids = {}
for cls, cid in CLASSES:
    bit = 1 << (cid - 1)
    ids = [i for i, q in quests.items() if q["status"] == "available" and (q["classes_mask"] or 0) & bit]
    class_ids[cls] = ids
    groups, before = chains(ids)
    multi = [g for g in groups if len(g[0]) > 1]
    single = [g[0][0] for g in groups if len(g[0]) == 1]
    out = [f"# {cls.capitalize()} class quests", "", INTRO]
    n_h = sum(1 for i in ids if faction(quests[i]["races_mask"]).startswith("Horde"))
    n_a = sum(1 for i in ids if faction(quests[i]["races_mask"]).startswith("Alliance"))
    n_shared = sum(1 for i in ids if len(classes_of(quests[i]["classes_mask"])) > 1)
    n_rep = sum(1 for i in ids if (quests[i]["special_flags"] or 0) & 1)
    out += [f"{len(ids)} quests: {n_h} Horde, {n_a} Alliance, {len(ids) - n_h - n_a} both or mixed; "
            f"{n_shared} shared with another class; {n_rep} repeatable. "
            f"{len(multi)} chains of two quests or more, {len(single)} standalone quests.", ""]
    summary.append((cls, len(ids), n_h, n_a, len(ids) - n_h - n_a, n_shared, n_rep, len(multi), len(single)))

    out += ["## Chains in level order", "",
            "First min level, who can do it, then the quests in an order that respects the prerequisites "
            "(`id Name (min level)`). \"branches\" marks a chain that is not a single line: read the "
            "quests' own prerequisites below.", ""]
    for order, branches in multi:
        first = min(quests[i]["min_level"] or 0 for i in order)
        out.append(f"- **{first}** [{union_faction(order)}] {len(order)} quests" + (", branches" if branches else "") + ": "
                   + " -> ".join(f"{i} {quests[i]['name']} ({quests[i]['min_level']})" for i in order))
    out += ["", "## Standalone quests in level order", ""]
    for i in sorted(single, key=lambda i: (quests[i]["min_level"] or 0, i)):
        q = quests[i]
        rep = ", repeatable" if (q["special_flags"] or 0) & 1 else ""
        out.append(f"- **{q['min_level']}** [{faction(q['races_mask'])}] {i} {q['name']}{rep}")

    out += ["", "## Starter quests by race", "",
            "Quests of min level 10 or less with no class quest before them, for each race the quest is "
            "open to. Races follow the quests' own race masks; a quest open to both factions is listed "
            "under \"any race\".", ""]
    heads = [i for i in ids if (quests[i]["min_level"] or 0) <= 10 and not before[i]]
    anyrace = [i for i in heads if not quests[i]["races_mask"]]
    if anyrace:
        out.append("- any race: " + "; ".join(f"{i} {quests[i]['name']} ({quests[i]['min_level']})"
                                              for i in sorted(anyrace, key=lambda i: (quests[i]["min_level"], i))))
    for r in ALLIANCE + HORDE:
        mine = [i for i in heads if quests[i]["races_mask"] and r in races_of(quests[i]["races_mask"])]
        if mine:
            known = "" if r in combos[cid] or r in (95, 96) else " (not a race of this class in the client's table)"
            out.append(f"- {RACES[r]}{known}: " + "; ".join(
                f"{i} {quests[i]['name']} ({quests[i]['min_level']})" for i in sorted(mine, key=lambda i: (quests[i]["min_level"], i))))

    out += ["", "## Quests", "", "In chain order (the chains above, then the standalone quests).", ""]
    for order, _ in multi:
        first = min(quests[i]["min_level"] or 0 for i in order)
        out += [f"<!-- chain from level {first}: {quests[order[0]]['name']} -->", ""]
        for i in order:
            out += quest_block(i, cls)
    for i in sorted(single, key=lambda i: (quests[i]["min_level"] or 0, i)):
        out += quest_block(i, cls)
    with open(os.path.join(HERE, f"{cls}.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(out) + "\n")

# ---- README ------------------------------------------------------------------------------------
every = sorted({i for ids in class_ids.values() for i in ids})
out = ["# Class quest inventory", "",
       "Every quest of `data/forever.sqlite` with status `available` whose `classes_mask` names a class, "
       "one file per class. Made by `make_inventory.py` (run it again after the data changes):", "",
       "    python3 -I notes/class_quests/make_inventory.py data/forever.sqlite", "",
       "For planning the class quest guides; nothing here is read by the app, the addon or the builder "
       "(this folder holds no `.toml` note).", "",
       "## Counts", "",
       "| Class | Quests | Horde | Alliance | Both or mixed | Shared with another class | Repeatable | Chains | Standalone |",
       "|---|---|---|---|---|---|---|---|---|"]
for row in summary:
    out.append(f"| [{row[0]}]({row[0]}.md) | " + " | ".join(str(x) for x in row[1:]) + " |")
out += ["", f"{len(every)} different quests in all (a quest shared by several classes is in each of their files).", "",
        "## How to read a quest", "",
        "- **faction**: from the quest's race mask. `both` is no mask; `Horde: Orc, Troll` is a mask of only those races. "
        "High Order (race 95, Alliance) and Windshaper (race 96, Horde) are this game's two added races.",
        "- **REPEATABLE**: `special_flags` bit 1.",
        "- **shared with**: the quest's class mask names several classes; it is listed in each class's file. "
        "Quests with no class mask are left out, even when only one class can use their reward.",
        "- **Start / End**: giver and taker with the zone holding most of their spawns: up to three places, or the middle "
        "of them and their number. Coordinates are the zone's map percent. `INSTANCE:` names the dungeon or raid "
        "the entity is recorded in; `[INSTANCE]` after a zone marks a zone that is one. A start of kind item gives where the item comes from.",
        "- **Needs all of / Needs any of**: `pre_all` / `pre_any` links (before the fixes of `overrides/database/*/quests.toml`, "
        "which the builder applies on top). **Opens**: the quests that name this one as a prerequisite. "
        "**Next in chain** is the data's own field. A quest named `(any class)` is not a class quest; `removed` or `incomplete` is its status.",
        "- **Objectives**: `m_quest_objective` rows in order. An item objective lists its three best droppers "
        "(npc or object, with the drop chance when known), vendors and containers. "
        "**Quest log lines** are the client's own lines when the data has them; their order is the log's.",
        "- **Reward**: the reward spell, the class ability the data ties to the quest (`m_class_requirement`: a stance, a form, "
        "a totem, a mount...), then items. `none in data` is common: many class quest rewards are cast by the NPC and not recorded.",
        "- **In the guide scripts**: the scripts of `addon/guides` that already have an accept, do or turnin line for the quest.", "",
        "## Chains", "",
        "A chain is a group of a class's quests tied by prerequisites or `next_in_chain`, in an order that respects them; "
        "ties are broken by min level, then id. Race variants of the same step (one quest per race, each leading to the same "
        "next quest) fall into one chain marked `branches`; the \"Starter quests by race\" list of each file sorts those out. "
        "Prerequisites that are not class quests do not join chains; they are named on the quest.", ""]

out += ["## Class quests already in the guide scripts", "",
        "Quests of this inventory that a script of `addon/guides` accepts, does or hands in, whether the line "
        "says `only <class>` or the builder filters it from the quest's class mask.", ""]
for cls, _ in CLASSES:
    mine = [i for i in class_ids[cls] if in_scripts.get(i)]
    out += [f"### {cls.capitalize()}: {len(mine)} of {len(class_ids[cls])}", ""]
    for i in sorted(mine, key=lambda i: (quests[i]["min_level"] or 0, i)):
        q = quests[i]
        out.append(f"- {i} {q['name']} (min {q['min_level']}, {faction(q['races_mask'])}): "
                   + ", ".join(f"{s} ({'/'.join(sorted(v))})" for s, v in sorted(in_scripts[i].items())))
    out.append("")
out += ["### Lines written `only <class>`", "",
        "Every accept, do or turnin line of the scripts with `only` and a class, for their steps and tips "
        "(the tip lines follow them in the script).", ""]
for cls, _ in CLASSES:
    rows = only_lines.get(cls, [])
    out += [f"#### {cls.capitalize()}: {len(rows)} lines", ""]
    for script, n, line in rows:
        out.append(f"- `{script}:{n}` `{line if len(line) < 150 else line[:147] + '...'}`")
    out.append("")
strangers = sorted(i for i in in_scripts if i in quests and not quests[i]["classes_mask"]
                   and any(i in [int(x) for x in re.findall(r"\b(\d+)(?:\.\d+)?\b", line.split(' only ')[0])]
                           for rows in only_lines.values() for _, _, line in rows))
out += ["### `only <class>` lines on quests with no class mask", "",
        "Quests a script keeps to a class although the data gives them no class mask "
        "(often a quest only one class can take for another reason):", ""]
for i in strangers:
    out.append(f"- {i} {quests[i]['name']} (min {quests[i]['min_level']}): " + ", ".join(sorted(in_scripts[i])))
out.append("")

out += ["## What looks wrong or cannot be placed", "",
        "From the data alone; nothing was checked in game.", ""]
wide = [i for i in every if len(classes_of(quests[i]["classes_mask"])) >= 5]
out += ["### Class masks that look wrong", "",
        "A mask naming five classes or more is probably not a class quest:", ""]
out += [f"- {i} {quests[i]['name']} (min {quests[i]['min_level']}, {faction(quests[i]['races_mask'])}): "
        + ", ".join(classes_of(quests[i]["classes_mask"])) for i in wide] or ["- none"]
odd = [(i, cls) for cls, cid in CLASSES for i in class_ids[cls]
       if quests[i]["races_mask"] and combos[cid]
       and not any(r in combos[cid] or r in (95, 96) for r in races_of(quests[i]["races_mask"]))]
out += ["", "### Race masks that fit no race of the class", "",
        "By the client's race and class table (which does not know the two added races):", ""]
out += [f"- {cls}: {i} {quests[i]['name']} ({faction(quests[i]['races_mask'])})" for i, cls in odd] or ["- none"]
out += ["", "### Not in the client's data", "",
        f"{sum(1 for i in every if quests[i]['in_client'] == 0)} of the {len(every)} quests are marked "
        "`in_client = 0` (each file says so on the quest): known from other sources only, so they may not exist in this game.", "",
        "### Givers, takers and objectives without a place", ""]
kinds = defaultdict(list)
for i in every:
    for p in problems.get(i, []):
        key = ("no giver in data" if p.startswith("no giver") else "no taker in data" if p.startswith("no taker")
               else "giver without a spawn" if p.startswith("giver") else "taker without a spawn" if p.startswith("taker")
               else "item objective without a source" if "has no source" in p
               else "trigger objective without a place" if "trigger" in p else "objective npc or object without a spawn")
        kinds[key].append((i, p))
for key in sorted(kinds):
    rows = sorted(set(kinds[key]))
    out += [f"#### {key}: {len(rows)}", ""]
    for i, p in rows:
        q = quests[i]
        out.append(f"- {i} {q['name']} ({', '.join(classes_of(q['classes_mask']))}; {faction(q['races_mask'])}): {p}")
    out.append("")
out += ["An item objective without a source is often an item another quest of the chain gives, or one made "
        "by using a quest item; read the quest's text.", ""]
with open(os.path.join(HERE, "README.md"), "w", encoding="utf-8") as f:
    f.write("\n".join(out) + "\n")
print(f"{len(every)} quests;", ", ".join(f"{r[0]} {r[1]}" for r in summary))
