#!/usr/bin/env python3
"""Every quest of the game for the addon's dynamic guide: addon/Pathwright_Guide/QuestData.lua.

The dynamic guide plans a route for whatever is in the quest log (Quests.lua reads this file). It
needs, for each quest, what a built guide's steps carry for theirs: the objectives, where each is
done, and who takes the quest back. This writes that for all the quests a character can take:

    q   quest   -> "level,min,side,classes|starts|ends|objectives"
    n   NPC     -> "name|friend|spots"
    o   object  -> "name||spots"
    d   dungeon -> "name|uiMap,x,y|H:uiMap,x,y|A:uiMap,x,y" (entrance; a faction's own when it has one)

    side        H, A or B (both), from the quest's race mask
    starts,ends entities, comma separated: n<id> NPC, o<id> object, i<id> item
    objectives  ";" separated, in the quest log's order: "idx:type:target:amount:sources"
                type k kill, c kill credit (target "id+id..."), i item, o object, t talk,
                x place to reach (target "uiMap/x/y"), u nothing the guide can place
                sources (items) "+" separated: n<id>*<percent> NPC drop, o<id> object, v<id> vendor
    friend      H, A, B or nothing: the faction an NPC is friendly to
    spots       ";" separated "uiMap,x,y,count": the entity's spawn points grouped as guide_build.py
                groups them, the biggest groups first; or "D<area>": inside that dungeon

    python3 addon/tools/quest_export.py [--db data/forever.sqlite] [--out ...] [--check]

--check writes nothing and fails when the file on disk differs from what would be written.
"""
import argparse
import json
import math
import os
import sqlite3
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
FORMAT = 1
MAX_SPOTS = 6  # groups kept for one NPC or object
MAX_SOURCES = 6  # droppers and containers kept for one item
MAX_VENDORS = 2
RADIUS = 4.0  # map units, as guide_build.py's groups()
HORDE_RACES, ALLIANCE_RACES = 178 | (1 << 33), 77 | (1 << 32)


def open_db(path):
    """The database, unpacked first when only its .zst is there. Returns (connection, temp file)."""
    if os.path.exists(path):
        return sqlite3.connect(path), None
    handle = tempfile.NamedTemporaryFile(suffix=".sqlite", delete=False)
    try:
        import compression.zstd as zstd  # Python 3.14

        with zstd.open(path + ".zst", "rb") as src:
            while chunk := src.read(1 << 20):
                handle.write(chunk)
        handle.close()
    except ImportError:
        import subprocess

        handle.close()
        subprocess.run(["zstd", "-d", "-f", "-q", path + ".zst", "-o", handle.name], check=True)
    return sqlite3.connect(handle.name), handle.name


def groups(points):
    """Points grouped by distance, biggest group first: [(x, y, count)] (guide_build.py's)."""
    out = []
    for x, y in points:
        for g in out:
            if math.hypot(x - g[0] / g[2], y - g[1] / g[2]) < RADIUS:
                g[0] += x
                g[1] += y
                g[2] += 1
                break
        else:
            out.append([x, y, 1])
    out.sort(key=lambda g: -g[2])
    return [(g[0] / g[2], g[1] / g[2], g[2]) for g in out]


def num(v):
    """A coordinate with one decimal, without a useless ".0"."""
    s = "%.1f" % v
    return s[:-2] if s.endswith(".0") else s


def lua_str(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", " ") + '"'


class Export:
    def __init__(self, db):
        self.db = db
        rows = self.rows
        # uiMap of an area of the data, by name (guide_build.py's area_map).
        uimap = {}
        for mid, name, typ, system in rows("select ID, Name_lang, Type, System from client_uimap order by ID"):
            if str(typ) == "3" and str(system) == "0" and name not in uimap:
                uimap[name] = int(mid)
        self.area_map = {int(a): uimap[n] for a, n in rows("select ID, AreaName_lang from client_areatable") if n in uimap}
        # Dungeons: every area of one (its own and its floors') leads to its entrance.
        self.dungeon_of, self.dungeons = {}, {}
        for area, name, alt, zone, x, y in rows(
            "select area, name, alt_areas, entrance_zone, entrance_x, entrance_y from dungeon"
        ):
            self.dungeon_of[int(area)] = int(area)
            for a in json.loads(alt or "[]") or []:
                self.dungeon_of[int(a)] = int(area)
            self.dungeons[int(area)] = [name, (zone, x, y), {}]
        for area, faction, zone, x, y in rows("select area, faction, zone, x, y from dungeon_entrance"):
            if int(area) in self.dungeons:
                self.dungeons[int(area)][2][faction] = (zone, x, y)
        # Spawn points of every NPC and object, by area.
        self.spawns = {}
        for kind, eid, zone, x, y in rows(
            "select entity_type, entity_id, zone_id, x, y from m_spawn where x is not null and x >= 0 and y >= 0"
        ):
            self.spawns.setdefault((kind, int(eid)), {}).setdefault(int(zone), []).append((float(x), float(y)))
        self.inside = {}
        for kind, eid, area in rows("select distinct entity_type, entity_id, area from dungeon_spawn"):
            self.inside.setdefault((kind, int(eid)), int(area))
        self.used = {"npc": set(), "object": set()}
        self.used_dungeons = set()
        self.stats = {}

    def rows(self, sql, *a):
        return self.db.execute(sql, a).fetchall()

    def count(self, key, by=1):
        self.stats[key] = self.stats.get(key, 0) + by

    def spawn_count(self, kind, eid):
        return sum(len(p) for p in self.spawns.get((kind, eid), {}).values())

    def placed(self, kind, eid):
        """Whether the guide can lead to this NPC or object: a spawn on a map, or a dungeon."""
        return self.spots(kind, eid) != ""

    def spots(self, kind, eid):
        found, dungeon = [], None
        for zone, points in self.spawns.get((kind, eid), {}).items():
            if zone in self.area_map:
                found += [(c, self.area_map[zone], x, y) for x, y, c in groups(points)]
            elif zone in self.dungeon_of:
                dungeon = dungeon or self.dungeon_of[zone]
        if found:
            found.sort(key=lambda s: -s[0])
            return ";".join("%d,%s,%s,%d" % (m, num(x), num(y), c) for c, m, x, y in found[:MAX_SPOTS])
        dungeon = dungeon or self.dungeon_of.get(self.inside.get((kind, eid)))
        if dungeon is not None and self.dungeons[dungeon][1][0] is not None:
            self.used_dungeons.add(dungeon)
            return "D%d" % dungeon
        return ""

    def ref(self, kind, eid):
        if kind in self.used:
            self.used[kind].add(eid)
        return {"npc": "n", "object": "o", "item": "i"}[kind] + str(eid)

    def item_sources(self, item, depth=0):
        """The best places for an item: droppers by (spawns x chance), objects, then vendors."""
        ranked, vendors = [], []
        for kind, eid, chance in self.rows("select from_type, from_id, chance from m_item_source where item_id=?", item):
            eid = int(eid)
            if kind == "vendor":
                if self.placed("npc", eid):
                    vendors.append(eid)
            elif kind == "item" and depth == 0:
                # Inside another item (a satchel, a lockbox): where that one comes from.
                ranked += self.item_sources(eid, 1)[0]
            elif kind in ("npc", "object") and self.placed(kind, eid):
                # chance is a fraction (0.8 is four in five); unknown counts as one in ten for an NPC.
                pct = min(100.0, float(chance) * 100.0) if chance is not None else (100.0 if kind == "object" else 10.0)
                n = max(1, self.spawn_count(kind, eid))
                ranked.append((n * max(pct, 0.1), kind, eid, pct))
        ranked.sort(key=lambda r: (-r[0], r[2]))
        return ranked[:MAX_SOURCES], sorted(vendors)[:MAX_VENDORS]

    def objective(self, idx, typ, target, amount, extra):
        amount = int(amount or 1)
        if typ in ("creature", "talk") and target and self.placed("npc", int(target)):
            self.ref("npc", int(target))
            return "%d:%s:%d:%d:" % (idx, "k" if typ == "creature" else "t", int(target), amount)
        if typ == "killcredit":
            ids = [int(i) for i in json.loads(extra or "[]")] or ([int(target)] if target else [])
            ids = [i for i in ids if self.placed("npc", i)]
            if ids:
                for i in ids:
                    self.ref("npc", i)
                return "%d:c:%s:%d:" % (idx, "+".join(map(str, ids)), amount)
        if typ == "object" and target and self.placed("object", int(target)):
            self.ref("object", int(target))
            return "%d:o:%d:%d:" % (idx, int(target), amount)
        if typ == "item" and target:
            ranked, vendors = self.item_sources(int(target))
            parts = []
            for _, kind, eid, pct in ranked:
                r = self.ref(kind, eid)
                parts.append(r + ("*%d" % max(1, round(pct)) if kind == "npc" else ""))
            for v in vendors:
                self.ref("npc", v)
                parts.append("v%d" % v)
            self.count("item objectives")
            if not parts:
                self.count("item objectives with no place")
            return "%d:i:%d:%d:%s" % (idx, int(target), amount, "+".join(parts))
        if typ == "trigger" and extra:
            for zone, points in json.loads(extra).items():
                if int(zone) in self.area_map and points:
                    return "%d:x:%d/%s/%s:1:" % (idx, self.area_map[int(zone)], num(points[0][0]), num(points[0][1]))
        self.count("objectives with no place")
        return "%d:u::%d:" % (idx, amount)

    def quests(self):
        out = {}
        relations = {}
        for qid, role, kind, eid in self.rows(
            "select quest_id, role, entity_type, entity_id from m_quest_relation order by quest_id, role, entity_type, entity_id"
        ):
            relations.setdefault((int(qid), role), []).append((kind, int(eid)))
        objectives = {}
        for qid, idx, typ, target, amount, extra in self.rows(
            "select quest_id, idx, type, target_id, amount, extra from m_quest_objective order by quest_id, idx"
        ):
            objectives.setdefault(int(qid), []).append((int(idx), typ, target, amount, extra))
        for qid, level, min_level, races, classes in self.rows(
            """select id, level, min_level, races_mask, classes_mask from m_quest
               where status = 'available' and in_client = 1 and coalesce(hidden, 0) = 0 order by id"""
        ):
            qid, races = int(qid), int(races or 0)
            horde = races == 0 or races & HORDE_RACES
            alliance = races == 0 or races & ALLIANCE_RACES
            side = "B" if horde and alliance else "H" if horde else "A"
            ends = [self.ref(k, e) for k, e in relations.get((qid, "end"), []) if k == "item" or self.placed(k, e)]
            starts = [self.ref(k, e) for k, e in relations.get((qid, "start"), []) if k == "item" or self.placed(k, e)]
            objs = [self.objective(*o) for o in objectives.get(qid, [])]
            self.count("quests")
            self.count("objectives", len(objs))
            if not ends:
                self.count("quests with no place to hand in")
            out[qid] = "%d,%d,%s,%d|%s|%s|%s" % (
                int(level or 0), int(min_level or 0), side, int(classes or 0), ",".join(starts), ",".join(ends), ";".join(objs)
            )
        return out

    def entities(self, kind):
        table = "m_npc" if kind == "npc" else "m_object"
        friend = "friendly_to" if kind == "npc" else "null"
        info = {int(i): (n, f) for i, n, f in self.rows(f"select id, name, {friend} from {table}")}
        out = {}
        for eid in sorted(self.used[kind]):
            name, friendly = info.get(eid, (None, None))
            name = " ".join((name or "").split())
            f = {"A": "A", "H": "H", "AH": "B", "HA": "B", "B": "B"}.get(str(friendly or "").upper(), "")
            out[eid] = "%s|%s|%s" % (name.replace("|", "/"), f, self.spots(kind, eid))
            self.count(kind + "s")
        return out

    def dungeon_table(self):
        out = {}

        def where(place):
            zone, x, y = place
            return "%d,%s,%s" % (self.area_map[int(zone)], num(float(x)), num(float(y))) if zone is not None and int(zone) in self.area_map else ""

        for area in sorted(self.used_dungeons):
            name, entrance, by_faction = self.dungeons[area]
            s = "%s|%s" % (name, where(entrance))
            for faction in sorted(by_faction):
                s += "|%s:%s" % (faction, where(by_faction[faction]))
            out[area] = s
        return out


def render(db):
    ex = Export(db)
    quests = ex.quests()
    npcs, objects = ex.entities("npc"), ex.entities("object")
    dungeons = ex.dungeon_table()
    lines = [
        "-- Generated by addon/tools/quest_export.py from the game database: do not edit.",
        "-- Every quest, its objectives and where they are done (see Quests.lua for the format).",
        "-- An extract of the quest database of data/, a compilation distributed under the GNU General",
        "-- Public License, version 3: its sources and their terms are in NOTICE.md and data/LICENSE.",
        "Pathwright.QuestData = { format = %d," % FORMAT,
    ]
    for key, table in (("q", quests), ("n", npcs), ("o", objects), ("d", dungeons)):
        lines.append("%s = {" % key)
        lines += ["[%d]=%s," % (i, lua_str(s)) for i, s in table.items()]
        lines.append("},")
    lines.append("}")
    return "\n".join(lines) + "\n", ex.stats


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--db", default=os.path.join(ROOT, "data", "forever.sqlite"))
    ap.add_argument("--out", default=os.path.join(ROOT, "addon", "Pathwright_Guide", "QuestData.lua"))
    ap.add_argument("--check", action="store_true")
    args = ap.parse_args()
    db, tmp = open_db(args.db)
    try:
        text, stats = render(db)
    finally:
        db.close()
        if tmp:
            os.unlink(tmp)
    if args.check:
        with open(args.out, encoding="utf-8", newline="") as f:
            if f.read() != text:
                sys.exit("%s is not what quest_export.py writes: run it again" % args.out)
        print("%s: up to date" % args.out)
        return
    with open(args.out, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    print("%s: %d bytes" % (args.out, len(text.encode("utf-8"))))
    for key in sorted(stats):
        print("  %-36s %d" % (key, stats[key]))


if __name__ == "__main__":
    main()
