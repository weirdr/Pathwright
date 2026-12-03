# Built-in guides

The guides that ship with the addon, written by us. Each `*.guide` file is a guide script: the
order of the steps (take, do and hand in quests, train, sell, set the hearthstone), in our own
words. `addon/tools/guide_build.py` (its docstring lists the script lines) fills in the rest from
the game data, `data/forever.sqlite.zst`: who gives and takes each quest and where they stand,
what each objective needs and where its mobs or objects are, who drops its items, levels and
prerequisites, which races and classes each quest is for.

    python3 addon/tools/guide_build.py addon/guides/skyborne_starter.guide

writes `addon/Pathwright_Guide/Builtin/SkyborneStarter.lua`; `scripts/install-addon.sh` installs
the folder with an index the addon loads. The addon offers each guide to the characters it has a
variant for (`Builtin.lua`).

## Full zone guides

A script with a `zone` line is a full zone guide: every quest of one zone in one guide, whatever
the character's level, listed in the picker under "Full Zone Guides" and not among the leveling
guides. It follows no guide and leads to none (no `next`, no `carry`). It takes the quests given
outside the zone whose objectives or hand-in are in it, follows the chains that leave the zone to
their end, and names the dungeon quests with a part in the zone (left to the dungeon with
`leave`). A quest taken outside the zone often follows one the guide does not do: the addon
passes it, with its steps, for a character who never did that lead-in (in a zone guide a
prerequisite no guide plans is judged, so `nopre` or `after` must correct the ones the data has
wrong). No step is passed for a character above its level; a quest the character is still too low
for is passed and comes back with the level, so `levels` only says the zone's own range. `the_hinterlands_full_zone.guide` is the
first.

## Dungeon guides

A script with a `dungeon` line is a dungeon guide: every quest of one dungeon in one guide, listed
in the picker under "Dungeon Guides". The rules of a zone guide apply to it. It takes the quests at
their givers, goes in (`enter <dungeon>`: one step at the entrance, done on entering), does them
inside (the steps up to `exit`, in the script's order, shown as one group with a "Skip the
dungeon" button; the quests given inside are taken and handed in there), then hands in. A chain
that goes in twice has two `enter` ... `exit` parts.

## Walks

Each step also gets the walk to it from the step before (`wp`, world coordinates, as in an app
guide), planned by the app's pathfinding: `guide_build.py` sends the legs of every variant to
`fg guide-walks` (through `cargo run --release -p fg`, or the binary given by `--fg <path>` or
`FG_BIN`). A step whose walk differs between variants keeps the most common one in `wp` and the
others in `wv`, which `Builtin.Expand` resolves for the character. After a flight the walk starts
at the flight master it lands at, after the hearthstone at the inn. No walk leads to a hearthstone
or to a step whose text says to fly or take a zeppelin, boat or portal, and none follows a note
that says so (it has no place to start from). A failing `fg` stops the build; `--no-walks` builds
without walks.

    scripts/build-builtin-guides.sh                 # every guide, fg built once
    scripts/build-builtin-guides.sh addon/guides/skyborne_starter.guide --out /tmp/x

`scripts/addon-test.sh` checks that every shipped guide has its walks.

## Travel

A guide does not spell out how to get somewhere: no `fly`, `hearth`, or `goto` and `note` lines
that only say to fly, ride, or take a zeppelin or boat. The addon plans the journey to the next
step from where the character stands (`Journey.lua`: flight paths, boats, zeppelins, the
hearthstone, then the walk), so such a step would only send players to a place where nothing is
left to do. `bind` and `fpath` stay: they change what the journey can use. A walk over 4,000 yards
is left out of the built guide for the same reason.

## Writing a guide

1. List the zone's quests from the game data (`m_quest` by `zone_or_sort`, plus the quests whose
   givers or turn-ins spawn there) and check the list against a quest database such as
   outof.games (`/realms/forever/quests/zone/<area id>-<zone>/`); read the quest pages for
   anything the data leaves unclear (prerequisites, who can take it, where an item comes from).
2. Group the quests by hub and by the area their objectives are in, and write the route.
3. Build it, then compare it with another guide for the zone, such as Zygor's, as a check:
   `luajit addon/tools/zygor_convert.lua <Zygor guide file> "<title>"` writes a reference copy in
   `debug/zygor` (never shipped), and `luajit addon/tools/guide_compare.lua <ours> <reference>`
   lists the quests one has and not the other and the steps whose place or NPC differ.
