# Changelog

Each version's tag message (`scripts/release.sh`), shown in the app's update prompt, is kept short: a link to this file.

Writing an entry: one short line per change, saying what the player sees or gets (not how it works inside), grouped under App, Guides, Addon and WoW data. Numbers and examples only when they tell the change better than words; details go to the commit.

An addon change also goes, in the same words, under Unreleased in that addon's own `addon/<addon>/CHANGELOG.md`: its changelog on CurseForge and Wago.

## Unreleased

### Addon
- A long quest tracker now stops above the bottom of the screen: scroll the rest with the mouse wheel over it.
- Plaguelands guides: the Nathanos' Chest step of Nathanos' Ruse now says to turn auto loot off and take the Rotten Apple before the Crusader documents, so the apple is not lost.
- Azshara full zone guide: Thinning Their Forces is now skipped by itself, like Master Feardred, while your Timbermaw Hold standing is below Neutral.
- Azshara, Felwood & Winterspring (52-53) and the Azshara full zone guide: the Ursolan furbolg quests (Report to Rageroar, Encroaching Corruption and what follows them) are now skipped by themselves while your Timbermaw Hold standing is below Neutral, instead of stopping on a note.
- Ctrl + mouse wheel zoom no longer causes a blocked-action error when Ctrl is pressed during combat; the windows get the wheel back after the fight.
- Mount Hyjal 2 (59-60) and the Mount Hyjal full zone guide: Threading a Solution is now only offered to Tailors with 230 Tailoring, after Final Death and Blight No More are handed in.
- Mount Hyjal 1 (58-59), Mount Hyjal 2 (59-60) and the Mount Hyjal full zone guide: To the Summit of Eternity is now taken from Zet'gan after Blight No More and Final Death are handed in, when he offers it.
- Mount Hyjal 1 (58-59) and the Mount Hyjal full zone guide: a new step before handing in A Revenge Now Bitter says to talk to the goblin in the cage by the Curious Crow and choose whether to give him the key, as the quest cannot be turned in until you have.
- Mount Hyjal 1 (58-59) and the Mount Hyjal full zone guide: Now We're Cooking is only taken with Cooking 225, and its step says so.
- **Delete the imported guides:** the button is back too, next to "Import a guide…" in the Guides window and at the bottom of the settings window. It asks before deleting.
- **Import a guide:** the "Import a guide…" button is back. It went missing when the settings moved to their own window; it now sits at the top of the settings window (/pw) and of the Guides window.
- Hovering a quest in the tracker now also says whether it can be shared with your party.
- Hovering a quest's step in the guide or tracker now says whether the quest can be shared with your party, for quests in your log.
- Mount Hyjal 1 (58-59): Ketharas' Aid from Moonglade tip now says to go to the summit first and fly to Moonglade from there, as in the full zone guide.
- Mount Hyjal 1 (58-59) and the Mount Hyjal full zone guide: the summit's flight path and Sebelia's mail are now picked up just before the trip to Moonglade, after the foothills' quests, instead of on an early ride across the zone.
- Mount Hyjal 1 (58-59), Mount Hyjal 2 (59-60) and the Mount Hyjal full zone guide now go into the zone the only way there is on WoW Forever, down Darkwhisper Gorge from Winterspring: the route starts in the Tainted Foothills and works west, with Elderwild and the Barkskin Burrow last before the Cradle. On the way in you pick up Shroud of the Winter Wilds in Everlook for its Potion of Winterspring Shrouding.
- **Party progress:** a complete quest whose objective still reads 0/1, like The Eastern Pylon in Un'Goro Crater, now completes its step and stays "done" for the party.
- **Escorts:** the guide no longer offers the hearthstone while you are on an escort quest (such as Tooga's Quest), which it would have failed.
- **Party progress:** a quest you have finished (such as using the Eastern Crystal Pylon) now shows as done to your group, not as still to do.
- **Following, shown:** when you follow a player (the game's Follow, or Pathwright's follow key), their portrait shows above your guide with "Following", and "Following" shows on their party frame and over their head. Group members who run Pathwright see your portrait above their guide and "Follows you" on you when you follow them. Two settings in the Party and Sync tab: tell the group whom you follow, and show it.
- **Tabbed out:** group members who run Pathwright now see "AFK" on you when you switch away from the game (Alt+Tab): on the party frames, over your head (friendly nameplates), next to your name in the guide's and tracker's party lines, and as your portrait above their guide. It is guessed (the game has no way to tell an addon): windowed, the game drops to its background frame rate; in fullscreen your addon goes quiet. Two settings in the Party and Sync tab: tell the group, and show the group's.
- **Follow a player:** two new key bindings (game key bindings, Pathwright). "Choose the player to follow (your target)" remembers the player you have targeted; "Follow the chosen player" follows them whatever you target afterwards. You can also type `/pw follow Name`. The choice is kept for each character.
- **Food and water window:** a new option (Settings, Toolstrip tab, off by default) shows a small window with the best food and drink in your bags, the highest level you can use. Choose its buttons separately: one for food, one for drink (only for characters with mana), and one that eats and drinks with the same click. A mage's table counts as both. Each button has a key in the game's key bindings (Pathwright); move the window by its edge.
- **Guide this quest:** the quest log has a new button over a quest's details. It opens a guide for that quest alone: what is left to do, then where to hand it in, planned from where you stand. The guide closes itself when the quest is handed in or abandoned and gives you back the guide you were following; it is never kept.
- **Dynamic guide:** a new guide, "Quest Log (dynamic)", plans a route through whatever is in your quest log, from where you stand: the objectives still to do, then each hand-in, ordered by travel time with the flight paths you know, boats, zeppelins and your hearthstone. It plans again when you take, finish, hand in or abandon a quest. Follow it from the Guides window (Imported tab) or type `/pw dynamic`. Objectives inside dungeons and quests well above your level come last; an objective the game data has no place for is left to you.
- The leaderboard's drop chance ("12.5% drop", "drop unknown") is now translated into every language the addon supports.
- **Leaderboard:** a quest that drops its items with no known drop rate now shows "drop unknown" instead of no drop text.
- **Leaderboard:** quests whose mobs drop several items to a kill now show "2.3 per kill" instead of "100.0% drop", and every row of a quest shows the same drop figure.
- **Leaderboard:** a player's quests that drop their items now show the drop chance (such as "12.5% drop", or "drop unknown") next to the luck score.
- **Class Quests:** eight more Horde class quest guides join the warlock's, one each for druids, hunters, mages, paladins, priests, rogues, shamans and warriors: every class quest in level order, from the first trainer quest to the level 50 chain and its dungeon, with the race's own quests where they differ (the totems, the druid forms, taming, Redemption and the paladin's charger, the rogue's poisons and Ravenholdt, the warrior's stances and Whirlwind weapon). Raid quests are left out.
- **Class Quests:** a new tab in the Guides window for guides that walk a class through all of its class quests in level order, dungeons included. The first one is for Horde warlocks: the imp, the voidwalker, the succubus and the incubus, the Orb of Soran'ruk, the felhunter, the Enchanted Gold Bloodrobe, the Orb of Orahil, the Felsteed, Niby's infernal and Impsy's requests, the Dreadsteed and the Ritual of Doom. Quests your character is still too low for come back with the level. The "Default" tab is now called "Leveling Guides".
- Strange Pylons in Shen'dralas (Maraudon and Razorfen Downs dungeon guides, the Shen'dralas guides): the guide now takes you to the eastern pylon and to the one inside the temple before the hand-in, and says how the Coalesced Mana Crystals of Powering the Pylons are gathered.
- Dungeon guides now do the outdoor quest chains that open their quests before sending you inside, instead of passing those quests: Wailing Caverns (the oasis quests, Raptor Horns), Ruins of Lordaeron (A Recipe For Death), Scarlet Monastery (Dorn Plainstalker's tests), Uldaman (Tabetha's mage chain), Krol'dok Stronghold (the story of Rog'mar), Blackmaw Hold (the Blackmaw quests), Blackrock Spire (Tinkee Steamboil's chain, Emberstrife and the Tests of Skulls), Scholomance (the Bulwark's quests, Material Assistance) and Stratholme (Tirion Fordring's and Nathanos Blightcaller's chains). Chains that pass through another dungeon are done too, with a run of that dungeon: Razorfen Downs (the Shen'dralas story and Maraudon), the Temple of Atal'Hakkar (Yeh'kinya's chain, Zul'Farrak), Blackrock Spire (the same chain, with the Temple), Scarlet Monastery (Razorfen Kraul; rogues, Shadowfang Keep), Scholomance (Upper Blackrock Spire, Stratholme) and Stratholme (Scholomance).
- The Maraudon dungeon guide now does the Shen'dralas chain that leads to Rot and Regret (seven quests, from Strange Pylons to Word of the Woods) before the dungeon, instead of passing Rot and Regret for a character who never did it.
- A guide's report step (such as Deathguard Dillinger's in Undead Starter) is now done once its objective shows finished in your quest log, instead of stopping the guide.
- Settings now have their own window, in your theme's colors (`/pw`, or Shift-click the guide's cog): tabs for Guide, Appearance, Quest tracker, Navigation, Toolstrip, Automation, Party and Sync and Advanced, the full help of the setting under the mouse at the bottom, a search box, the color themes as swatches with your own colors on the same page, and it opens in combat. The game's options keep the guide list and a button to the window.
- The guide's cog opens a quick menu: guide mode, compass, arrow, quest tracker, toolstrip, lock the windows, accept and turn in quests automatically, and buttons to all settings and to the guides.
- The "UI suite style" setting is removed: the addon always uses its own color themes, and no longer takes the look of ElvUI, EllesmereUI or SpartanUI.
- Score sharing is much quieter: at most one message a second, and only friends who have answered as Pathwright users are whispered to (a friend who never answered gets one hello per session). This should end the server's "doing that too fast" warnings. No scores are lost: what was not sent yet is asked for again later.
- Mount Hyjal 1 (58-59), Mount Hyjal 2 (59-60) and the Mount Hyjal full zone guide: Mourning's Rest is now one stay, with Elderwild's quests and the Wild Gods' quests done together; Moonglade comes before Everlook, so Nami's timed crate is taken last and flown straight to Kaylaena; and a tip from the first Deadwood camp says to keep the Deadwood Tribal Beads for Brerufa.
- Steps where you use a quest item now stand out with a gold "!" and the name of the item to use.

### Guides
- New Onyxia Attunement guide (Horde), under Dungeon Guides: from Emberstrife and the Tests of Skulls to the Drakefire Amulet. The quests before Emberstrife are in the Blackrock Spire guide.
- The Zul'Farrak guide no longer offers Tabetha's Task, a quest that is no longer in the game.
- The Dustwallow Marsh guide no longer offers Tabetha's Task, a quest that is no longer in the game.
- The Temple of Atal'Hakkar guide now says, before the Bloodpetal Zapper hand-in, that Bloodpetal Sprouts drop from the crater's devilsaurs, pterrordax and Simone the Inconspicuous, and that you need one before you go back to Larion.
- Undead Starter (1-13) and the Tirisfal Glades zone guide: the Vile Fin tip now says the murlocs are on the western shore just north of Crusader's Outpost and the pumpkin farm.
- Undead Starter (1-13) and the Tirisfal Glades zone guide: the Vile Fin scales and murloc skins are now taken on the western shore, right after the pumpkins and the Scarlet Warriors, and A New Plague is handed in at the following Brill stop.
- Western & Eastern Plaguelands (56-58) and the Western Plaguelands zone guide: the guide now waits for you to take the Flame in a Bottle from the Box of Incendiaries before moving on to Mickey Levine.
- The Hinterlands steps that finish Wildkin Muisek and Skylord Plume now show their tips.
- Felwood & Winterspring (54-56): the guide no longer has Crate Expectations, whose timer and debuff got in the way of the steps in between.
- Felwood & Winterspring (54-56) and Mount Hyjal 1 (58-59): Stolen Power now has its own step to speak with Orokai and wait until he has finished, before the hand-in.
- Felwood & Winterspring (54-56): the Top of the Post hand-in to Sebelia, after Skylord Omnuron, now says to talk to Highfeather Maverick at the Shrine of Aviana for a slow fall buff to get down the mountain.
- Felwood & Winterspring (54-56): the Stolen Power hand-in step now says you have to speak with Orokai to complete the quest.
- Felwood & Winterspring (54-56): Unfrozen Deliveries is handed in as soon as the Missing Mail is collected, before the Raging Owlbeasts, so its slowing effect ends sooner.
- Felwood & Winterspring (54-56): the Enchanted Seeds and Sacred Stag Bundle steps are now the quests' own objectives, so they complete by themselves and show a toolstrip button for the Bag of Enchanted Seeds and the Sacred Stag Bundle; the seeds step points to the spot the Mount Hyjal guide uses (taken from that guide and the route data, not yet checked in the game), and the Sacred Stag Bundle step points between the two standing stones south-west of the cave, at 66.6, 84.2.
- Tauren Starter (1-13): the guide no longer sends you to Veren Tallstrider for Gathering Leather, or to buy Light Leather for it, unless you have Skinning; the quest needs it. Other guides now skip any quest that needs a profession you do not have, and what you would buy for it: Liquid Stone in Arathi Highlands, Alterac Mountains & Badlands (38-40) now needs Alchemy.
- Felwood & Winterspring (54-56): the Release the kitten step now has a button on the toolstrip to use Winna's Kitten Carrier.
- Felwood & Winterspring (54-56) and other guides: a quest that only leads to a later one (Trouble in Winterspring! leads to Threat of the Winterfall) is now passed once you have taken or finished the later quest, instead of stopping the guide at it.
- Felwood & Winterspring (54-56): the guide no longer asks you to take A Strange One or Trouble in Winterspring! when you already handed in Well of Corruption or Threat of the Winterfall; it passes those steps.
- Felwood & Winterspring (54-56): the Mystery Goo step at Donova Snowden's camp now tells you how to catch up if you never started the chain for Meet at the Grave: It's a Secret to Everybody starts at A Wrecked Raft in Un'Goro Crater, then A Small Pack, then Linken at Marshal's Refuge, then Donova and Gregan Brewspewer in Feralas.
- The leveling guides no longer send you into dungeons: Zul'Farrak in Tanaris & Dustwallow Marsh (47-48), Razorfen Downs in Dustwallow Marsh (36-37), Gnomeregan in Stranglethorn Vale (37-38), Uldaman and Blackrock Depths in Searing Gorge & Burning Steppes (51-52), Alcaz Prison in Un'Goro Crater (53-54) and Stratholme in Western & Eastern Plaguelands (56-58); their quests are left out.
- Orc & Troll Starter (1-13): the Ukor's Lost Pack step now has a button on the toolstrip to target Ukorsbane, the spider that drops the pack.
- Thousand Needles (28-30): the Assassination Plot step now has a button on the toolstrip to target the Galak Messenger.
- Azshara (54-54): the Korsa step now warns that he can be hostile when your Timbermaw standing is too low (players' reports), and says to skip both his quests, Thinning Their Forces and Later, Satyr.
- Un'Goro Crater (53-54): if you leave Pawn Captures Queen unfinished, the guide no longer sends you to turn in Calm Before the Storm, or to the quests after it, in Orgrimmar.
- A quest offered only during another quest (Finding the Antidote, during Need for a Cure) is now passed once that other quest is done: the guide no longer sends you to a giver who does not offer it.
- The starter guides no longer send you to take a Camping 101 quest whose recipe you already know: its giver does not offer it then.
- Stranglethorn Vale & Swamp of Sorrows (46-47): the tip on the Gorilla Fangs step now tells a pair that one set of ten fangs and one hand-in is enough, and that the other player right-clicks that step and Stranglethorn Fever at Unbagwa to pass the block.
- Stranglethorn Vale & Swamp of Sorrows (46-47): Stranglethorn Fever is no longer a step to accept before you hold the Gorilla Fangs; you collect the ten fangs first, then take the quest from Witch Doctor Unbagwa and hand it in.
- When the guide passes quests because an earlier quest was never handed in, the step you land on now says so (in its tooltip, with a mark on the card), naming the quests passed and the earlier quest; in Dustwallow Marsh & Tanaris (43-44), Keeping Pace and Rizzle's Schematics are passed because News for Fizzle was never handed in, instead of sending you to Rizzle's Schematics you cannot take.
- Dustwallow Marsh & Tanaris (43-44), Feralas (45-46) and Tanaris & Dustwallow Marsh (47-48): The Super Egg-O-Matic is no longer a step to take at the machine in Gadgetzan before you have an egg; Feralas now has you take a Hippogryph Egg from the nests, and in Gadgetzan (47-48) you take the quest from the machine and hand it in with the egg.
- Dustwallow Marsh & Tanaris (43-44): a character whose level or planned level the guide card cannot read no longer gets an error on every tick that stopped the guide from moving past steps such as Rizzle's Schematics.
- Azshara, Felwood & Winterspring (52-53): the Verifying the Corruption markers in Shatter Scar Vale (the Entropic Beast and Entropic Horror kills and the Explore the craters step) are now at 41.22, 42.66.
- Azshara, Felwood & Winterspring (52-53): the Delivery to Archmage Xylem hand-in is now marked at Sanath Lim-yo's spot at the foot of the mountain, and its note says Sanath teleports you up, Xylem is in his tower and Nyrill at the top sends you back down; a mage hands in Magecraft to Sanath first.
- Tanaris & Dustwallow Marsh (47-48): Report Back to Fizzlebub is now taken from Kravel Koalbeard once you have handed in Get the Gnomes Drunk or Get the Goblins Drunk, whichever you chose; before, the step could stay open without the quest being offered.
- Azshara, Felwood & Winterspring (52-53): the tips for the Orgrimmar class quests now say what to do when the trainer doesn't offer them: The Hunter's Charm (one hunter reported Ormak Grimshot not offering it) and Magecraft say to right-click and skip the step, and Cenarion Aid also says the Ichor of Undeath purchase is then not needed.
- Azshara, Felwood & Winterspring (52-53): the Betrayed tip now says A Grim Discovery is handed in to Belgrom Rockmaul in Feralas (45-46), and that without it Betrayed and the Betrayed quests that follow in Azshara are left out.
- Azshara, Felwood & Winterspring (52-53): Betrayed is now taken from Belgrom Rockmaul only when you have handed in A Grim Discovery, which is when he offers it.
- Undead Starter (1-13): the Gordo's Report step now has a button that targets Gordo.
- Undead Starter (1-13), Ashenvale (21-22) and Ashenvale (26-28): the steps that ask an NPC for a report or hand one in (Dillinger, Kristof, the Warsong Runner, Scout and Outrider) now have a button that targets them.
- Ashenvale (21-22) and Ashenvale (26-28): the Warsong Runner and Warsong Scout steps of The Warsong Reports now follow the right update on a game client that is not in English.
- Duskwood (42-42): if you still carry Ongeku unfinished, the guide now takes you past Ongeku in the Swamp of Sorrows before the flight to Desolace, and no longer stops at Uthek the Wise.

- The built-in guides no longer have steps that only tell you to travel: "Fly to...", "Use your hearthstone", "Take the zeppelin..." and "Ride east to..." are gone from all 48. The guide's own journey planning leads you to the next step from where you stand, so you are no longer sent somewhere with nothing left to do there.
- The guides from 21 to 60 are regrouped so that you no longer cross the world for a quest or two: 48 guides are now 39. Small neighbouring guides are one guide each: The Barrens, Stonetalon Mountains & Ashenvale (24-28); Hillsbrad Foothills & Arathi Highlands (30-33); Arathi Highlands, Alterac Mountains & Badlands (38-40); Dustwallow Marsh & Tanaris (43-44); Stranglethorn Vale & Swamp of Sorrows (46-47); Stranglethorn Vale, Swamp of Sorrows & Blasted Lands (50-51); Searing Gorge & Burning Steppes (51-52); Azshara, Felwood & Winterspring (52-53). Dustwallow Marsh (36-37) now comes before Stranglethorn Vale (37-38), which crosses the sea once in place of three times. A lone hand-in or pick-up far away waits for a guide that goes there anyway: Deadmire is hunted when a guide is in the marsh, the OOX robots are handed in together at Booty Bay, Zinge's errands and the Badlands auction buys are done in Undercity on the way to Arathi, Riverglades goes to Undercity twice, not three times. If you were on a guide that was merged or renamed, pick its new guide: it starts at your first step not done.
- At a quest hub the guides now take every quest they will do that is already offered there, also from a giver across the village: fourteen quests are taken a visit earlier (five in Valanaar in the Skyborne Starter, Boulderslide Ravine at Sun Rock Retreat, the cloth donations in Undercity among them).
- Each Stranglethorn Vale quest is now done on the visit where it still pays in full. About forty quests moved to an earlier guide: the Green Hills of Stranglethorn and its chapters, The Vile Reef and The Defense of Grom'gol to Stranglethorn Vale (37-38); Excelsior, The Big Payback, Panther Mastery, the Bloodsail Buccaneers and the second Lack of Surplus to Stranglethorn Vale & Swamp of Sorrows (41-43); Raptor Mastery, Big Game Hunter and the Bloodsail captains to (46-47). Thousand Needles (33-34) no longer goes to Booty Bay.
- Fewer return trips to town: a visit to a hub that only handed in quests nothing needed yet, and lay hundreds of yards out of the way, is now part of the next visit there, with the outing in between walked as one sweep (Booty Bay and Steamwheedle Port, Rog'mar, Hammerfall, Kargath, the Emerald Sanctuary, Everlook, Bloodhoof Village, Valanaar).
- The order of about twenty outings follows the shorter walk the app's route planner finds: Jintha'Alor is climbed from the bottom, the Hinterlands coast, the Searing Gorge towers, Kolkar Village and Sargeron, the Webwinder Path, the quilboar camps by Camp Taurajo, the first battle of Hillsbrad and the north-east of the Eastern Plaguelands are each one loop.
- Hand-ins that waited until they paid less are made sooner: Cortello's Riddle is found on the Bloodsail ships and answered in the Swamp at 46-47 and handed in at Dustwallow by Tanaris & Dustwallow Marsh (47-48), which also fights Overlord Mok'Morokk; The Troll Witchdoctor is handed in at Grom'gol by Stranglethorn Vale (37-38).
- Left out for their drop rates: Bloody Bone Necklaces and Split Bone Necklace in Stranglethorn (some 140 kills a character each), Jin'Zil's Forest Magic in Stonetalon (about 60 kills over four kinds of mob) and the second Chen's Empty Keg in the Barrens.
- A last sweep for travel wording: the Investigate the Camp step in Stranglethorn Vale (37-38) now says what to find instead of "Ride north...", and five tips no longer tell you to fly, ride or use your hearthstone.
- Left out for the travel they cost: the Venom Bottles chain in the Hinterlands (two round trips to Tarren Mill and one to Sen'jin Village), Return to Tinkee (a trip from Felwood to the Burning Steppes for one hand-in), Razzeric's Tweaking and both Safety First (two more visits to the Shimmering Flats), and All's Well That Ends Well and Consolation Prize (a trip to Powderfuse Port). The last two parts of Mok'thardin's Enchantment are left out too: the gorilla sinew drops from about one gorilla in sixty.
- Stranglethorn Vale & Swamp of Sorrows (46-47) no longer asks for the first Lack of Surplus again: the (41-43) guide has done it, and Tok'Kar gives the second part there now.
- Western & Eastern Plaguelands (56-58): the Head of Balnazzar is kept from Stratholme and only starts The Truth Comes Crashing Down once The Archivist is handed in, as the game requires.
- Duskwood (42-42): the Desolace step now hands in Ongeku to Uthek the Wise in Gelkis Village before the Deepstrider Tumor, instead of leaving it in the log.
- Duskwood (42-42): the Shadow Panther Heart step now leads to the bigger packs in the south-east of the Swamp of Sorrows, with markers for the other spots, including the north-east and the one south-east of Stonard.
- Bind steps in guides the app writes now name the inn at the capitals and at most towns, so a hearthstone already set there passes the step.
- Tauren Starter (1-13): the Broken Tools step now offers the Bael'dun Digger as its first target button, and a button to use the Prospector's Pick once you carry one.
- Tauren Starter (1-13): the Broken Tools step now also offers the Bael'dun Appraiser as a target button after the Digger, and the Prospector's Pick button follows the quest item button setting.
- Tauren Starter (1-13): the steps with Morin Cloudstalker now point to where he stands (50.4, 62.8).
- Tauren Starter (1-13): the steps at Krang Stonehoof, the warrior trainer in Bloodhoof Village, now point to where he stands (48.3, 63.6) instead of a spot north of him.
- Guides the app writes now point to where Krang Stonehoof (48.3, 63.6) and Morin Cloudstalker (50.4, 62.8) stand in Bloodhoof Village, as the built-in guides do.
- Guides the app writes now walk you to Krang Stonehoof and Morin Cloudstalker where they stand, not to a spot nearby.
- Skyborne Starter (1-13): Vulgara's Head now warns that Vulgara is an elite who may need a group, and that the quest can be skipped if it is too hard.
- Undead Starter (1-13): the Samuel Fipps step now completes by itself once you have looted his remains. It stays done after you bury them or hand in Marla's Last Wish.
- Desolace (34-36), Ashenvale (26-28), Desolace & Shen'dralas (43) and Western & Eastern Plaguelands (56-58): the steps that ask you to kill for an item (the Flayed Demon Skin, the Etched Phial, the Tattered Journal, the Dalson Cabinet Key) now complete by themselves once you have looted it.
- Stranglethorn Vale (46-47): the guide no longer asks for the Booty Bay flight path after it has already had you fly there, because you already know it.
- Riverglades is now one guide, Riverglades (40-43), instead of two visits (40-41 and 44-45): the whole zone in one stay after the Badlands. The hardest fights (the Twilight's Shroud elites, the last two of the Bloodmaster's Ring) come last, and their steps say they can be skipped.
- Around the new Riverglades guide: I Know a Guy is handed in at Booty Bay in Stranglethorn Vale & Swamp of Sorrows (41-43), Shipping and Handling at Steamwheedle Port in Tanaris (43-43), and the Lost Shipping Crate is picked up in Desolace (34-36). Overseas Delivery is no longer taken in Tanaris (44-44), which now leads straight to Feralas (45-46).
- Riverglades (40-43): Step One: Rock is now taken from Hamur after Jom-jom's Escape, when he offers it, instead of on the first visit to Bolder'ok, when he does not.

### Addon
- Guides window: a Full Zone Guide's quest count no longer drops for quests your character is still too low for. Every quest of the zone is counted at any level.
- **Dungeon Guides:** a new tab in the Guides window for guides that do every quest of one dungeon: they take the quests at their givers, lead you to the entrance, list what to do inside as one group (with the quests given inside), and hand everything in. 24 Horde dungeons: Ragefire Chasm, Wailing Caverns, Shadowfang Keep, Blackfathom Deeps, Razorfen Kraul, Gnomeregan, Scarlet Monastery, Razorfen Downs, Uldaman, Zul'Farrak, Maraudon, The Temple of Atal'Hakkar, Blackrock Depths, Blackrock Spire, Dire Maul, Scholomance, Stratholme, and the custom dungeons Excavation Site: Wetlands, City of Dalaran, Ruins of Lordaeron, Drowned City, Krol'dok Stronghold, Alcaz Prison and Blackmaw Hold. A visit with nothing left for your character inside is passed by itself.
- **Full Zone Guides:** 21 more Horde zones, which covers the rest of the Horde's questing zones: The Barrens, Durotar, Mulgore, Tirisfal Glades, Zephras Isle, Silverpine Forest, Stonetalon Mountains, Ashenvale, Hillsbrad Foothills, Thousand Needles, Alterac Mountains, Arathi Highlands, Desolace, Shen'dralas, Stranglethorn Vale, Dustwallow Marsh, Badlands, Swamp of Sorrows, Riverglades, Felwood and Duskwood.
- Full Zone Guides: a quest your character is still too low for is passed by itself, with its steps, and comes back once you have the level.
- **Full Zone Guides:** twelve more Horde zones, each with every quest of the zone in one guide: Un'Goro Crater, Feralas, Tanaris, Searing Gorge, Burning Steppes, Blasted Lands, Azshara, Winterspring, Mount Hyjal, Silithus, Western Plaguelands and Eastern Plaguelands.
- The quest item button in the quest panel now shows the item's cooldown, and the toolstrip's item button does too on clients where it did not.
- **Full Zone Guides:** a new tab in the Guides window, beside Imported, Default and RestedXP, for guides that do every quest of one zone, at any level. The first is The Hinterlands (Horde): the leveling guide's route plus the Shadra chain to its end, Cortello's Treasure, The Ancient Egg, the quests brought in from other zones with their hand-ins, and the dungeon and class quests with a part in the zone. A quest that follows one you never did is passed by itself.
- Flight masters: a flight path you get before the guide reaches its step now counts, so the step is passed instead of asking for it again; a step for another flight master is never passed by it.
- **Guides window:** the Length line now gives the number of quests the guide itself has, and beside it how many count for your character when some do not (left behind by its level, or their lead-in quest never done): "118 steps, 33 quests (4 for this character)". It showed only the second number, which read as the guide's size.
- **Accept quests automatically:** when a party member starts an escort or event quest, the game's prompt to join it is now accepted for you, so a member whose quest giver window was closed is not left behind. With "Only the guide's quests" on, only for a quest your guide still takes. Not in a raid, and not with "Escorts: wait for the party" off.
- **Accept quests automatically:** in a party, an escort or event quest no longer depends on the leader. Each member using Pathwright waits until every such member nearby has been offered the quest, so one still handing in the quest it needs is not left behind, then all accept it together. A chat line names who is waited for; accepting the quest by hand starts it at once. The setting is now named "Escorts: wait for the party".
- Buy food, water and ammo: food and water now go by tier. Only the best tier you can use at your level is bought: never an item above your level, and never a lower tier when the merchant has nothing better. Everything of that tier in your bags counts toward the amount to keep, whichever item it is: with 23 of one level 45 water and 40 to keep, 17 of another level 45 water are bought, not 40. Food and water the addon has no list of (another merchant's, a mage's) are recognized too.
- Accept quests automatically: a new setting, "Escorts: alone or as party leader" (on by default). An escort or event quest, which starts as soon as it is taken, is accepted by itself only when you play alone or lead a party whose every member uses Pathwright; the other members wait for the leader to start it. Turned off, these quests are never accepted by themselves. It covers every such quest of the game, in any guide; handing quests in is unchanged.
- Addon colors: five new dark themes beside the blue one and the parchment (Ember, Twilight, Warchief, Jade, Slate), and your own: choose Custom, or type /pw colors, to pick the background, the accent and the text color; the rest is worked out from them. A theme is now applied at once, without /reload, and your own colors show on every window as you pick them.
- The Start over questions of the Guides window and the words beside the planned level ("1.8 levels ahead", "on track") are now translated: they were shown in English in every language.
- The Guides window: a guide's details now show the level it plans where you are in it and how far ahead or behind you are, with the same bar as the guide's card.
- The bar at the top of the guide now shows how far ahead of the guide's plan you are, or behind, in place of your experience: full and green when you are on track or ahead, shorter and turning yellow, orange then red the further behind you fall (empty at three levels behind), with the figure beside the planned level ("1.8 levels ahead", "on track"). Quests the guide passed for you are not counted against you. The built-in guides now say the experience each step should leave you at, which they did not.
- An item that starts a quest your guide takes (a note, a head, a flask dropped by a mob) is now used as soon as you loot it, and its quest accepted, when quests are accepted automatically. Not in combat, nor at a merchant, the bank, the mail or the auction house; hold Shift to keep it from happening.
- The Guides window: a Start over button in a guide's details opens it from its first step. You are asked first, with what it does. When the guide has quests well below your level, which it skips, you choose whether to complete them too or skip them; the choice is kept for that guide.
- The Guides window: its buttons, text boxes, check box and close button now wear the addon's theme. Each guide shows how much of it you have done, as the share of its quests handed in, also for a guide you never opened (quests the guide passes for your character, such as those far below your level, are not counted, so a guide with nothing left for you reads 100%); the tooltip gives the count ("(Quests Complete 12/40)") and the details add it beside your step. The level box beside each name is gone: the row itself takes the difficulty's color, and the list shows 13 guides in place of 10. "Only guides for this character" is now "Only relevant guides": the guides made for your character whose levels are yellow or orange for you, and those you have open.

- The guide card no longer raises an error, which stopped the guide from moving on, when it cannot read your level or the planned level.
- When your hearthstone is the fastest way to the next step, the guide now says so on the step itself ("Use your hearthstone (Gadgetzan): about 4 min faster") and the toolstrip offers a hearthstone button, besides the arrow and the compass. It is also said while Shortest Path Forever leads the way, when it saves at least a minute.
- The journey planning knows where your hearthstone takes you at any inn a guide has a bind step for, not only at the inns it had a list of.
- Guide steps that send you to a flight master, a class trainer or a merchant are now passed when there is nothing for you there: you already know that flight path, a trainer had nothing left to teach you at your level, or at least half your bag slots (and eight of them) are free.
- The leaderboard's quest search box (/pw board) and its "no quest matches" message are now translated into every language the addon supports.
- The leaderboard window (/pw board) has a search box above a player's quests: type part of a quest name to list only the quests that match.
- New setting under Display, Party and Sync: "Wait for the party on quest objectives" (off by default). In a party with a player who runs Pathwright and has the same quest, the guide stays on an objective you finished until they have finished it too, and says who it waits for; the step keeps the party's progress line and its target buttons on the toolstrip. Taking and turning in quests waits for nobody; mark the step done to move on without them.
- The party settings (sharing progress, with Questie players too, and sharing the quests you take) moved from "World map and group" to the new Party and Sync section; the section they left is now "World map".
- The guide now plans the fastest journey to a step that is more than a walk away, from where you stand: the flight paths you know, boats, zeppelins and the hearthstone, with the walks between them found on the ground as inside a zone. The arrow and the compass lead to the next stop (a flight master, a dock) and say what to do there, the flight master's map marks the flight to take as it does for a fly step, the whole journey is said once in the chat, and `/pw way` says it again. Before, a step on another continent showed only "elsewhere". New setting under Path, on by default: "Fastest journey: flights, boats, zeppelins, hearthstone". Not while Shortest Path Forever guides.
- The arrow over the flight to take on the flight master's map no longer has a dark border: it has a soft glow of its own green that fades out within a few pixels.
- An accept step for a quest above your level now says "Level 3 needed to take this quest, you are 2: do the next steps and come back" instead of looking available. The Tauren Starter guide now takes Break Sharptusk! on the second visit to Camp Narache, when a level 2 character has reached level 3.
- The toolstrip's icons (quest item, swords, speech bubbles) can also show inside the guide window, and are pressed there as on the toolstrip. Two settings under Toolstrip, both off by default: "Toolstrip icons beside the guide's steps" puts each left or right of the step it belongs to, and "Toolstrip icons at the top of the guide" lines them up under the header. Not in minimal mode.
- The danger alerts (elite or much higher target, low health) are now only given in the open world, never in a dungeon, a raid, a battleground or any other instanced content.
- The dots of the path can be made larger or smaller: "Minimap path dot size" and "World map path dot size" under Path. Larger dots are spaced further apart, so the path stays dotted.
- A bind step is passed when your hearthstone is already set to that inn, instead of asking you to talk to the innkeeper again.
- A quest you take in a party is shared with it at once. Two settings under World map and group, both on by default: "Share the quests you take with the party" and "Only when the whole party uses Pathwright". `/pw party` says who in your party runs the addon.
- The way to the guide's place is now found in game from where you stand, around steep ground and water and by the lifts, and found again when you leave it. "Route found from where you stand" under Path turns it off; `/pw way` says what it is doing.
- WoW Forever: the merchant's automatic purchase of food, water and ammo works again, instead of raising an error at every merchant.

### WoW data
- The Poisoned Water and Stormers and Rumblers quests are left out until WoW Forever offers them, and Eye of the Emberseer, which needs both, is left out of the guides with them.
- WoW Forever: the latest quest data, with named monsters and quest givers at the places they really stand instead of dozens of sightings, and more quests seen in game by players.
- WoW Forever: more quest and creature names right in Spanish and French, and drop rates measured in game by players.
- WoW Forever: Krol'dok Moulding for the Horde, begun by the mould Tunk drops in Krol'dok Stronghold.
- WoW Forever: Step One: Rock needs Jom-jom's Escape first, as Hamur offers it in game.
- WoW Forever: more Mount Hyjal quests in the guides (A Thorn in the Paw, Praise and Ends Meet), The Darkreaver Menace for Alliance shamans only, and the newest quests of the client.
- WoW Forever: Just Compensation, Anthion's Parting Words and the epic riding quests now have their giver, the Magram clan quests of Desolace for the Horde only, and more Alterac Valley and Warsong Gulch names in French and Spanish.
- WoW Forever: In Demand - Plague Records, In Demand - Titan Relics and Ott's Finest Work now have their giver, more quest and object names in French, German and Spanish, and fresher drop rates measured in game by players.
- WoW Forever: nine quest chains no longer broken, Your First Horse, Swift as the Wind, Scalebeard and Bait the Beast in the guides, creatures at fresher places, and more names in Spanish, French, Russian and Korean.

### Guides

- Tauren Starter (1-13): the Palemane Tanner step now points its marker at the Palemane camp south of the Winterhoof well (51.5, 73.5).

### Addon

- Players' shared quest stats whose seal has the top bit set (about half of them) are no longer dropped with "integer overflow attempting to store".

## 0.21.0 (2026-11-16)

Kills count for every quest that wants them, trainers that teach the rank you need, guides exported as a Polestar addon, and more WoW Forever quests in the guides.

### App

- WoW Forever: **Export → Polestar: addon** puts one guide, however long, into the Factoruide_Polestar addon folder you choose, next to the guides already there, ready to copy into the game. It replaces the export to Polestar's .guide format, which the game could not load.

### Guides

- Two new settings for quest items that drop rarely: a minimum drop rate under which their quest is left out, and a weight that makes the guide avoid them the rarer they drop. Both are off by default.
- Monsters count at the average of their level range, and a camp of several kinds at the average of them all rather than its lowest: fewer camps turn out tougher than the guide planned.
- Kills count for every quest in your log that wants them, as in the game (the scarlet warriors to kill also drop the rings to bring back): guide times and levels are closer to what you play, and quests on the same monsters are done together.
- Profession trainer visits go to trainers that teach the rank you need: Expert Cooking, Fishing and First Aid come from their book, bought from its vendor, and crafting trainers teach the rank below their title (an Expert Blacksmith teaches Journeyman).
- WoW Forever, Riverglades: notes on where the lost horse waits and its ambushes, on Ghostmaw's path down the river, and on the way into the caves under Sunnyglade.

### Addon

- WoW Forever: a click on a quest in the quest panel makes the game track it, as from the game's own tracker, and a click on the step already shown sets the game's waypoint again.
- WoW Forever: the items a quest needs are bought at the merchant, as on Classic and TBC, and the low health alert in combat and the items to keep at login no longer run into errors.

### WoW data

- WoW Forever: the latest quest data, with the Shen'dralas chains in their order, quest givers corrected in Stranglethorn Vale, Riverglades and Desolace, and more names checked in Spanish, Korean and Russian.
- WoW Forever: Riverglades places measured in game (the Foreman's Crate, the lost horse, Ghostmaw along the river), with the horse escort and What We Lost back in the guides, more quest XP measured by players, and more names checked in Spanish, French, German and Korean.
- WoW Forever: 75 more quests with their objectives, known from the game itself (In Memoriam, Get the Goods, Upstream Contamination...), back in the guides.

## 0.20.0 (2026-11-13)

WoW Forever's new dungeons and reputation quests in the guides, class quests always planned, and fixes from players' reports.

### App

- A new version of a guide (set up again, computed again, edited or imported) is the one sent to the game, even after an older one was chosen with "Use this version".
- A new guide's name filled in from its character follows the level to reach: lowering it to 40 no longer leaves "Name 25-60" on the guide, its file and its Polestar title.

### Guides

- Class quests are always in the guide, started as soon as they can be: the dwarf shaman's and the Horde rogues' guides could not be made.
- Townsfolk the game data knows little of no longer pass for monsters guarding the quests around them, nor do creatures far above the quest's level: the guides keep those quests (Southshore, Tarren Mill, Lakeshire, Goldshire, and many in Feralas and Winterspring).
- Skyborne guides no longer take the portal from Stormwind to Dalaran, removed from the game; the one from Dalaran to Stormwind is taken for Welcome to Azeroth only.
- Quests asking for a reputation are planned: the guide first kills the creatures whose kills give it ("Kill 50 Gelkis Mauler for reputation with Magram Clan Centaur"). A new setting picks Desolace's centaur clan: Auto, Magram or Gelkis.

### Addon

- Escort and event quests are never accepted automatically, nor joined when a party member starts them: in a group, everyone has time to turn in the quest before.

### WoW data

- The latest quest data: more quests known in Riverglades, Shen'dralas and Stranglethorn Vale, and Riverglades chains completed with their missing objectives.
- The Drowned City, a dungeon of levels 35-40 off Stranglethorn Vale: its quests are done during its run (the four tablets of The Drowned City, the Saltseers, Var'Taka).
- Krol'dok Stronghold (40-45), Alcaz Prison (48-53) and Blackmaw Hold (55-60), WoW Forever's other new dungeons: their quests are done during their run.
- The Magram and Gelkis quests of the Valley of Bones ask for Honored with their clan, with their objectives.
- WoW Forever: Skyborne shamans of the Horde get Storm, Earth, and Fire and the rest of its chain.

## 0.19.0 (2026-11-12)

Quest notes in the guides, with tips and warnings on tricky quests, and fixes to the quest data from players' reports.

### App

- Steps show how their quest is taken (an item, an object, a mob's drop, an event) or their objective done, and a mark when a note tells more about the quest.

### Guides

- Quest notes: tips and warnings about a quest (good to know, watch out, must read), written in the guide's language; Jungle Secrets says how to get it from Private Thorsen.

### Addon

- Steps show how their quest is taken or their objective done, and a yellow, orange or red mark when a note tells more about the quest; the step's tooltip lists the notes.
- A quest handed in far ahead of the guide no longer marks the merchants, trainers and flight masters before it as visited.

### WoW data

- WoW Forever: the latest quest data, with 115 more quests a guide can take (most in Riverglades and Desolace), the Duskwood Missions left out again, and more names checked in Spanish and Korean.
- About 200 more NPCs who walk a road (Gann Stonespire, the Defias Messenger, Duskwing...) show where to find them along their path.
- Classic Era: hundreds of quest objectives shown in English again, not French.
- Fixes from players' reports: rare drops and long respawns counted as players see them (Thick Yeti Hide, Book: The Powers Below, Zzarc' Vul...), quests that need an event or a rare item first (Assassin's Contract, Arena Master, Dagun, Gahz'rilla), the teleport up to Xylem's tower, and a few WoW Forever chains.

## 0.18.0 (2026-11-11)

WoW Forever's guide map on one seamless map of Azeroth, and the latest WoW Forever data.

### App

- The web app no longer runs out of memory while making a guide, nor after making a few.
- A web app built on Windows includes its game databases and map images.
- The guide map zooms in further, draws only the steps from the current one (a slider sets how many of the zone's), and arrows show which way the route goes.
- WoW Forever: the guide map is one seamless map of Azeroth, every zone's art blended into its neighbours, the game's minimap showing through as you zoom in; Zephras Isle floats in its frame between the continents.
- Zoomed in on the guide map, caves, Ironforge and Undercity show as the game's minimap draws them inside.
- The zone maps no longer miss pieces of their explored areas (Duskwood's Twilight Grove, among others).

### Guides

- A forced dungeon is run even when it has no quest for your character (Shadowfang Keep for the Alliance).
- Loot is no longer sold to warlock-only demon trainers in a guide for another class.
- The quests inside a dungeon are finished before leaving for another forced dungeon.

### Addon

- No more blocked-action errors from the quest panel during a fight; its layout catches up afterwards.
- Guides pasted on Windows no longer fail to import on large numbers.

### WoW data

- WoW Forever: the latest quest data, with 85 more quests a guide can take (Riverglades, the Duskwood Missions) and more names checked in French and Spanish.
- WoW Forever: Corma Villard's Wetlands quests, no longer offered in game, are left out of the guides.
- WoW Forever: Murloc Gills, The Gurubashi Legends of Old and Blackfathom Villainy come after the quest that opens them.

## 0.17.0 (2026-11-09)

Objective guides: several dungeons, zones and quests at once, in the best order whatever their level, and the latest WoW Forever data.

### App

- Objective guides replace the dungeon guide: pick several dungeons, zones and quests at once, and get every quest of them with what leads to them, in the best order, whatever their level; the guide tells the level its quests ask and lists those above yours.

### Addon

- An objective guide done below the level its quests ask says so on the current step until you reach it.
- World map pins and the walk's dots keep their size on a map enlarged by another addon.

### WoW data

- WoW Forever: the latest quest data and the game's new build, with 58 more contributions from players (quests seen in game, measured XP and drop rates, creature places) and 134 Spanish, French, German and English names checked; most of the Riverglades quests are in the guides, dungeon quests give their new, higher XP, and Lakeshire's guards and Guard Parker's supply crates no longer count as hostile creatures.
- WoW Forever: quests offered only after another one in game (Heart of Disruption, The Broodmother, Lightforge Ingots, Highland Hides, Forgotten Loa Idols, Whuut's the Rush) wait for it in the guides, From the Ashes is taken with War Banners, and Alonso's Dragonslayer quests in Ashenvale are for Warriors only.

## 0.16.0 (2026-11-07)

A guide for one dungeon from your character, dungeons as zones with their steps on their floor maps, every quest of a dungeon forced with its quests, and the fixes of your reports (GitHub #97 to #125).

### App

- A Dungeon tab: pick a character and a dungeon for a short guide of every quest of that dungeon, with the quests leading to them, and nothing else. A character below the level its quests need gets a warning.
- The steps inside a dungeon are a block of their own on the guide page, shown on the map of the dungeon's floor they are on (Classic and WoW Forever dungeons, from the game's own dungeon maps).
- The first guide of a game version no longer fails now and then because another command removed its data while unpacking it.
- A settings change made while the addon installs, or while a character is added back or forgotten, is no longer lost.
- A dungeon quest with one objective inside shows its name in the guide ("An Ancient Grudge: Faldrim Anvilmar"), not the dungeon's ("The Hall of Thanes: Faldrim Anvilmar").

### Guides

- A dungeon's quests are steps inside it: taken from a boss's drop or a giver inside, objectives and hand-ins, each where it is done, the dungeon entered once (its run's time and mobs counted then). Guides made before get those steps when opened.
- After a quest at an NPC who walks around, the level checkpoint's arrow points at the checkpoint, not along the NPC's path.
- A guide text with a control character or a character name with an unusual letter is written into the data addon as the game reads it, not as stray letters.
- "On the way: buy ... at the auction house" comes before the flight, boat or zeppelin that leaves the city, not after it (GitHub #115).
- WoW Forever: the Orc mage takes the Undercity mage quests (Investigate the Alchemist Shop, Spellfire Robes, Speak with Deino...), the Troll warlock the Voidwalker's Creature of the Void and The Binding, and the High Order Skyborne mage and druid the Human, Gnome and Night Elf quests of their sides, instead of leaving them out of the guide (GitHub #111, #114).
- Class quests: the guide takes one version of each (the Skyborne shaman's two Call of Fire chains, the human priest's Divine Grace, the warlocks' demons by race...) instead of all of them, and a class quest no version of which can be planned is reported. The races of the class quests follow the quests' pages (the troll warlock gets its Voidwalker and Incubus, Piercing the Veil is the orc and undead warlocks') (GitHub #110, #111, #112, #114).
- Web app: when the backend stops, the message carries what it wrote on its error output (a panic's place and reason) and the error's own message, so that a report says why (GitHub #109).
- A must-have quest asked at a minimum level ("complete it at level 18") has its dungeon run from that level, instead of before it and the hand-in after (GitHub #108).
- WoW Forever: Lost in the Thicket Things (Excavation Site: Wetlands) is ended to Ardin Grassman inside the dungeon, who gives Heartwoven to take back to Caitlin Grassman in Menethil Harbor: the guide runs the dungeon once for both (GitHub #107).
- A quest the guide takes and never hands in is grinding in all but name: the time of its kills counts as grinding, in the planner's score and against the grind limit. Guides no longer end on a many-hour step for a quest they never hand in, nor keep quests only for their kills (GitHub #117, #124).
- A must-have quest (one you ask for, or a class quest the guide requires) is done while the game shows it yellow (orange with the risky profile) or green, not before and not once it is gray; a guide that cannot do it in time is refused instead of doing it levels late: the warlock's Felhunter comes by level 37 and the Felsteed by 50 instead of 44-51 (GitHub #113). Guides already made are not refused for it.
- A quest started by an item found in a dungeon's object is planned with the run and taken in it: WoW Forever's The Treaty of Understanding, from the Hall of Thanes.
- Dungeons run above their monsters' level: the level-60 dungeons are run at 60 instead of leaving the guide impossible to make (GitHub #99).
- "Profession trainer stops" option (under the professions of a player of the new guide, off by default): with professions, the route goes to the trainer to learn each profession and, before the skill reaches the cap of its rank, each next rank. A trainer near the route is a detour, a far one a trip, both counted in the route's time; a rank no trainer teaches has no stop (GitHub #106).
- A dungeon forced with its quests does all of them: a delivery filed under a dungeon ("Speak with Nara Wildmane") no longer asks for a run of its own, a breadcrumb the guide needs comes before the quest it leads to, a quest taken inside a dungeon is no longer held back by the creatures at its entrance, and the quest unlocking one of the dungeon's is done before its last level (GitHub #125).
- WoW Forever: the rogue quests of C's dead drop near Pyrewood (The Horn of Xelthos, The Eye of Bhossca) can be in a guide: the infiltration alone at the dungeon's entrance, then the letter at a capital's mailbox and the reward at the dead drop (GitHub #125).
- "Buy at the auction house" option (advanced settings, off by default): the items a quest asks for that nothing else gives, made by a profession like Rough Dynamite, are bought at the nearest auction house instead of leaving the quest out (GitHub #97).

### Addon

- WoW Forever: the Sleeping Bag XP reminder starts after its reward quest is completed.

### WoW data

- WoW Forever: the Emeraldon Oracles are no longer placed in Orgrimmar, where they kept Thrall's Hidden Enemies chain (Ragefire Chasm) out of reach of every Horde guide (GitHub #125).
- WoW Forever: the latest quest data and the game's new build, with 26 more contributions from players (quests seen in game, measured XP, creature places) and 90 contributed facts checked: Spanish and French names, seven Lordaeron and Undercity quests open at level 15, Khan Hratha asks only for the Maraudine Key Fragment.
- WoW Forever's Hall of Thanes: Underground Map is planned (the Dark Iron Map drops from the Dark Iron Spies and Captain Beld), and Old Ironforge Incursion after it (GitHub #98).
- WoW Forever: the warlocks' pets and the Theramore Emissaries no longer count as hostile creatures in Stormwind (they kept low-level characters from its auction house), and A Dynamite Plan asks for its 10 Rough Dynamite.
- The players' latest contributions: more quests seen in game, creature ranks and object names (WoW Forever).
- WoW Forever: the library's books (Friend of the Library) are planned again, the game files them with the event quests.
- The XP players measure in game where the quest data was off (TBC: Your Place In The World and Rude Awakening give 40, not 60), with the latest quest data and the game's new builds.
- WoW Forever: the latest quest data (the priests' Divine Grace and Confounding Flash versions exclude each other, An Enticing Offer's objectives in the game's order) and more object and creature names checked from players' reports.
- Names checked from players' reports: the Spanish names and titles of the Classic game (not the Latin American ones), German names in TBC, French titles in WoW Forever.
- WoW Forever: the latest quest data and creature places, the XP players measure in game for 60 more quests, Latin American Spanish names and pet names checked from players' reports, and Khan Hratha from level 35.

## 0.15.0 (2026-11-01)

Forced dungeons run inside their levels, optional XP buffs and turn-in levels for must-have quests, class unlocks kept and done soon, flights followed one by one in the addon, and the fixes of your reports (GitHub #73 to #88).

### App

- Optional Forever food and Sleeping Bag XP bonuses, with the bag's quest chain included.
- Must-have quests can have an optional minimum and maximum turn-in level.
- The dungeons' levels are chosen with a slider above their list: from how many levels below their monsters to how many above (the progression profile sets them back to its own). Each dungeon shows the levels it will be run at, and the guide never runs it outside them.
- A dungeon can be forced with its quests (a click more): the guide takes every quest of it the character can take, even those worth little (GitHub #46).
- New guide: a block for the guide (name, target level) and one for each player (a recorded character, a pasted export or a new one, its level, race, class and professions); "+ Add a player" makes a group guide, up to 5 players.
- Choose must-have quests at the bottom of the new guide page, searched among your race and class's quests by name, zone, level or ID ("barrens 20").
- Group guides: in the desktop app too, a player who plays on another computer is added by pasting the export of their character (in game: /fg, "Export my character").
- The web app can send a problem report from its form, like the desktop app (GitHub #80).
- Problem reports of a group guide call the players Player 1, Player 2... instead of their characters' names (GitHub #88).
- A search box above the guide's steps marks every step of a quest (typed by name or ID) and goes from one to the next (GitHub #79).
- In the guide editor, a quest already in the guide says at which step ("already in the guide · step 313"); the number shows that step.
- Advanced settings let you turn off the assumption that movement talents are learned.
- In the guide editor, a step that only a zone too strong for the character makes possible (the flight path of Gadgetzan from Thousand Needles at level 34) is accepted, with a warning on the step, instead of being impossible. Computed guides still keep out of those zones.
- A new guide's character shows the flight paths it knows, by continent, and you can tick or untick them: the game only gives the addon those of the continent where a flight master's map is open, so the others are deduced from the quests done in their towns (marked as such), and what you change is kept for the character.
- Before a guide is computed for a character already on its way, the app can show a few ways to begin (a zone, a flight, the hearthstone) with their estimated time, steps and quests, and you choose; the fastest is chosen at first. It is only shown when there is really a choice, and can be turned off ("Compare the starts").

### Guides

- Rested XP reduces pre-grinding and group catch-up work in every edition and is consumed from the character's finite pool. Group kill work is rounded only at the final player reward in every edition. Group guides export each player's quest XP, including its own Sleeping Bag bonus.
- Death skips (option, off by default, in the play style): up to level 10 and a half, the guide has the character die to respawn at the nearest spirit healer when that is faster (no resurrection sickness before level 11). The guide editor has them as steps ("Die here").
- Group guides: each player levels its own professions, from its own skill: their profession quests are planned for them, the group goes to the vendor when the fullest bags are, and each player's addon follows its own profession curve.
- A quest item that rots is looted right before the objective using it: the Fresh Zhevra Carcass (30 minutes) just before Ishamuhale, instead of hours earlier (WoW Forever and Classic).
- A must-have quest is planned even when its mobs are elites (Forever's Rare Books, whose books drop from Mother Fang and two other elites).
- A quest item whose name holds a colon ("Picture Book: Fun with Elementals") is looted once, not six times.
- Missing class unlocks keep their prerequisites; known unlocks are not repeated. Druids include Moonglade by default.
- Without a combat spell catalog, trainer steps let the addon train all available spells.
- Learned class movement spells affect walks entirely on exposed ground without swimming; most walks keep the usual estimate.
- Guides complete must-have quests and their prerequisites, even past the target level.
- Deadmines' Collecting Memories and Oh Brother... say they are done outside the dungeon, beside its entrance, with the dungeon's group (GitHub #82).
- A quest started by an item lying in a camp of the other side (the Aged Envelope among the Kul Tiras marines, for the Horde) waits for a level that can face them, instead of being fetched at level 1 (GitHub #83).
- Repeatable quests are planned like any other, once. A child quest (Finding the Antidote, for Need for a Cure) is taken while its parent is in the log and turned in before it, with its own accept and turn-in steps; a timed parent and its children are done one after the other (GitHub #74).
- A must-have quest whose objectives are inside a dungeon (Trolls of a Feather, Sunken Temple) runs that dungeon, without having to force it too.
- WoW Forever: the new dungeons follow the game's level ranges, not their quests' levels: Ruins of Lordaeron 15-20 (was 21-22), Excavation Site 24-29, City of Dalaran 28-33.
- WoW Forever: Ruins of Lordaeron's quests started by an item found inside (Crest of Lordaeron, Remember That I Love You) are planned, taken during the run.
- A new character knows its capital's flight path from the start, as in the game (Stormwind for humans, Ironforge for dwarves and gnomes, Orgrimmar for orcs and trolls...): guides no longer stop to learn it, and fly from there right away.
- Class quests teach their spells; form attacks count only after the form and attack rank are learned. Imported profiles supply known spells and completed quests; starts without a profile assume earlier class unlocks are known.
- Quest prerequisites keep the eligible race and class branches; Sleeping Bag uses your faction's starter.
- Walks jump down higher cliffs the bolder the profile: 15 yards for "cautious" (no fall damage), 30 for "normal" (about a third of the health), 50 for "risky" (two thirds); the health lost is paid as time resting.
- Quests in your log with nothing done are no longer tied to the guide: it takes them like any other, or abandons them first. The ones you can turn in, and those you have begun, are still kept.
- The walks the addon follows are the ones the guide shows, whole: long walks follow the ground between the tiles instead of cutting across it, and the guide no longer simplifies a walk (only the addon gets a lighter one).
- Guides leave a zone with almost nothing left to do sooner, and a few of the routes compared at the start begin in another zone rich in quests.
- The inn your hearthstone is bound to is found whatever the language of your game (the guide no longer starts with a trip back to your starting place).
- A spell you know a higher rank of (Seal of the Crusader, Divine Protection, Hammer of Justice) no longer sends you back to the trainer: the spell book only shows the best rank.
- Walks no longer go into a zone whose monsters are far above the character (Stranglethorn Vale at level 17 on the way to Booty Bay's boat): the guide goes round, by Ashenvale for the Barrens, or takes a boat or a flight.
- Guides are computed about 40 % faster.
- Dungeons are run later: not before the weakest of the group is within 3 levels of the dungeon's monsters (the Deadmines at 18, not 15), at their level in the cautious profile, 5 levels below in the risky one.
- WoW Forever: City of Dalaran is entered from the Alliance's own quarter (the pipe in the Alterac Mountains) in Alliance guides, and by the tunnel at the west edge only in Horde guides.
- Profession quests turned in at a city trainer (Camping 101: Skinning, Leatherworking in Orgrimmar) are planned too, even once they are gray.
- Guides are computed about a third faster again (walks between zones had slowed them down in 0.14.0).
- TBC: places in Outland, the blood elf and draenei zones are walked to on the floor they stand on (towers, ramps, cave levels), not the nearest ground.
- Valley of Trials: walks leave by the valley's road instead of over the mountains, and Burning Blade Medallion is done in the valley.
- Walks follow the game's real ground: into caves and mines, through tunnels, over bridges and up city levels, around buildings, walls and rocks. The app's download is a little smaller.
- Walks up Mount Hyjal and out of Timbermaw Hold follow Darkwhisper Gorge and the tunnel all the way instead of cutting their last corners.
- The Affray: the grate is stepped on before Big Will is fought, and timed quests are only taken once the character is strong enough to finish them in time.
- Mobs, NPCs and objects stand on their real floor: the kobolds inside Fargodeep Mine rather than on the hill above it, Undercity's NPCs down in the city, the watchtower's NPCs on Zephras Isle at its top.
- Dungeons forced together are all run, each inside its levels (GitHub #66, #71, #84).
- Warlock quests asking for Soul Shards, Robes of Arcana or Fine Gold Thread (Components for the Enchanted Gold Bloodrobe) can be planned, and items dropped under 3% no longer keep a quest from being planned (GitHub #72, #73).
- A trip step (flight, boat, hearthstone, teleport, death skip) shows the time its trip takes, instead of the step after it (GitHub #68).
- Mages learn each city's teleport from its trainer: the guide teleports only to the cities where it has trained (GitHub #75).
- WoW Forever: the Alliance warlock's The Binding looks for the voidwalker in Stormwind, not Undercity; A Pain in the Neck (Enchanting, Echo Isles) is planned with the trolls' Hexed Pendants (GitHub #69, #76).
- WoW Forever: the library's rewards ask for ten, twenty and twenty-five different books, not every book, and the guide can take books on its way to earn them (GitHub #56).
- A forced dungeon is run around the middle of its levels, with its quests first (Ragefire Chasm at 16, not 47). A guide that cannot run every forced dungeon is refused, and so is one that starts after a forced dungeon's levels (GitHub #84).
- A must-have quest you already handed in, or finished in your log, no longer asks for its dungeon (GitHub #87).
- A class unlock you lack is done soon, not late, even when its quests are gray (advanced setting "Coût d'un déblocage de classe tardif").

### Addon

- Two flights in a row: taking the first no longer counts the next one as done; each is done by its own take-off.
- Group guides: quest XP counts each player's own reward, including its Sleeping Bag bonus.
- WoW Forever: a guide made with the food or Sleeping Bag XP bonus warns when that buff is missing (out of combat, at most every ten minutes).
- The addon's separators are a bullet (•), which every client font has: the dot they used was a missing glyph in Russian (GitHub #78).
- Death skip steps: done once back at the spirit healer.
- Group guides: each player follows its own profession curve.
- Group guides made for characters the app had no profile of: the addon finds yours by race and class; when several match, choose yours in /fg, Guides ("Player: …").
- The wind guide (a gust of wind towards the step instead of the compass) is gone, with its settings and key binding; the compass stays.
- Objectives done in the same area are shown together under Now; a level checkpoint between them comes after them.
- Merchant, trainer, flight master and inn steps before the last quest you handed in are done on their own when a guide is loaded or reset, instead of each needing a right click.

### WoW data

- WoW Forever's Hall of Thanes: An Ancient Grudge is planned (its giver and its objective were missing), and The Restless Dead asks to put Faldrim Anvilmar to rest (GitHub #82).
- Quest, NPC and spawn data brought up to date, with 51 more contributions from players: WoW Forever gets quests it had wrongly left out or marked unavailable, and corrected XP, races, classes and zones; TBC gets 11 quests it lacked; Classic is unchanged.
- 206 contributed names, titles, levels and objectives checked against public pages and added: Spanish and French translations that were old or literal, minimum levels, a few objectives.

## 0.14.0 (2026-10-21)

> **Important: install the addons from CurseForge (or Wago) now.** The app no longer installs or updates them. Install [Factoruide Guide](https://www.curseforge.com/wow/addons/factoruide-guide) (it brings [Factoruide Profile](https://www.curseforge.com/wow/addons/factoruide-profile) with it) with the CurseForge app, then restart the game. The copy an older app installed stays at its old version: replace it, your settings and progress are kept.

Factoruide in your browser, the addon from CurseForge and set up in the game's options, and a home page.

### App

- The web app: the whole app in a browser, nothing to install; guides are computed on your computer and stay in the browser.
- A home page: what Factoruide does, how it works, and your latest guides.
- Guides shown as boxes, each with its Export: a text to import in game, a file to share, a Polestar guide.
- Export all: every guide in the game at once (the web app downloads them as a folder to unzip in your addons).
- New guide starts from a character saved by the addon; in the web app, paste the character exported in game.
- The Characters and Addon pages are gone: the addon is installed from CurseForge and set up in game.
- A bar says when the addon is missing or out of date, with a link to its page.
- WoW Forever is also found in its new `_forever_` game folder (GitHub #32).
- The steps list starts a new zone where the hearthstone, a flight or a boat takes you, even for a short stop (GitHub #37).
- WoW Forever: a guide's Export gives the text to paste on Polestar's Import page (`/polestar import`); for now Polestar takes only short guides (60 steps), and the app says when a guide is too long.
- Factoruide's own icon in the menu and on the home page.
- The home page shows screenshots of the app and of the addon in game, one after the other.
- WoW Forever: an example guide to look around (human paladin, levels 1 to 30), from the home page or the empty Guides page.
- Manual creation next to Generate: a new guide that starts from your character and the form's settings, built step by step in the editor.
- WoW Forever: the guide map shows Zephras Isle, where the Skyborne start, with the guide's route and steps on it and the game's minimap when zoomed in.
- Web app: opening a guide, its replay and the editor at the same time no longer stops the app or says "database disk image is malformed".

### Addon

- Two addons on CurseForge and Wago: Factoruide Profile (your character, for the app) and Factoruide Guide (which needs it).
- Everything is set in the game's options (AddOns → Factoruide), opened with `/fg`: your character, the guides, every setting.
- Imported guides are listed there: choose the one each character follows, start over, delete; one is picked by itself when it is the only one for your race and class.
- Importing a guide again replaces it, and asks first when the new one is older.
- Pasting a guide no longer freezes the game.
- New key bindings: next and previous step, mark a step done, undo, next spot, show or hide the guide or every window, time per level, the options.
- A guide made by a newer app asks you to update the addon instead of going wrong; a new kind of step it does not know yet is shown and passed on its own.
- The guide's mark on the game's XP bar is gone, and the game's XP tooltip with it back: the guide's own XP bar shows where you should be (GitHub #36).
- The full and minimal guides each keep their own layout: moving or resizing the quest panel or the compass in one mode no longer changes the other.
- In the game's addon list, the Factoruide addons are under Quests, with their own icon, Guide and Data grouped under Profile.
- The guide's XP bars show a hollow gold box over the XP the current steps give, from where the guide expects you before them to after them.

### Guides

- The Great Outdoors is done in the starting camp right after The Adventurer: sitting at the campfire waits for no level (GitHub #35).
- Camping 101 quests offered, optional, for the professions you level.
- Tauren shamans get their Call of Earth quests again (GitHub #33), and Stars of Elune is planned.
- Timed quests are done within their time limit (GitHub #34).
- Quests started by a rare drop are no longer planned as if it dropped often.
- Forever's dungeon quests give the XP the game gives.
- Library books: the book is looted before going to the librarian.
- The Warsong scouts' updates are planned, and Flight to Auberdine uses the free hippogryph.
- Polestar guides wait for a quest to be complete before its turn-in.
- Walks follow the roads, passes and tunnels instead of a straight line over mountains, so guides fly where walking is long (GitHub #37).
- A trip can fly to a port before a boat, or fly on from where it lands; flight paths are picked up the first time the route passes near them (GitHub #37).
- Gold spent on flights counts most up to level 30, when the trainers take most of it, and much less after (GitHub #37).
- Mount Hyjal's flight paths are no longer picked up: the mountain is reached only through Winterspring (GitHub #37).
- In Polestar guides, the steps done around the same place (a town's NPCs, a keep's mobs, within 200 yards, up to 10) make one step (GitHub #39).
- Guides keep room in your bags: they count the loot and quest items you carry, with more room as you level, and sell at a vendor on the way when the bags fill up (a step that ticks when the merchant opens).
- Polestar guides collect an item a quest only uses (Sunscale Feather) without counting it as one of its objectives, and count the others in the game's order.
- Hunters' Taming the Beast quests say to tame the beast, once, instead of killing eight.
- Quests started by an item a rare creature drops (The Collector) are no longer planned as killing that rare: its common droppers at their own chance, or the quest is left out.
- A dungeon is no longer run for none of the guide's quests once you are past its levels (Ragefire Chasm at level 27).

## 0.13.0 (2026-10-18)

An assistant to set up the addon, help finding the game and fixing install problems, light themes, guides that follow your class and gear, and items in limited supply bought where they can be found.

### App

- Two light themes (Settings > Theme): the dark theme's look by day, and an old parchment, a yellowed page scorched at the edges with amber instead of blue.
- Theme "Automatic": dark or light as your system is set, switching with it.
- Advanced settings, Character power: your class's power curve level by level and how much its gear counts, to adjust what the guide has it take on.
- Addon setup assistant: a few questions (how to be guided, the screen, how much automation, advice) set the addon in one go; asked the first time, run again from the Addon page.
- The Addon page in five groups (display, navigation, automation, advice, immersion); an option that depends on one switched off is greyed out.
- First launch: the app looks for World of Warcraft on your computer; when it is not found, a few questions ask where it is and which game version you play.
- A World of Warcraft folder chosen too precisely (a game version's folder, or AddOns inside it) is taken back to the right one: the addon no longer goes where the game does not read it.
- A red bar over every page while the addon cannot go into the game (folder not found, game version not installed, no right to write there) or the game did not load it; an orange one when the addon in the game is out of date, with a button to install it.
- The Addon page tells what the game did with the addon: installed by which version, last seen in game, turned off for some characters, WoW to restart after new files.
- No characters yet: the Characters page names the likely cause.
- Problem reports can join the state of the game and the addon (no account or character name), to help with install problems.
- Guide map: a step chosen in the list, with the arrow keys or the playback bar is shown on the map, even when the map no longer follows the character.
- Linux: an AppImage that updates itself, and the executable alone (#30).

### Guides

- WoW Forever's library books (The Dalaran Digest and the others): the guide sends you to find the book first, then to the librarian, who only offers the quest once you have it (#29).
- Forsaken: A Light in the Darkness for every class, once The Damned is handed in; Hilda's and Ephram's quests after A Righteous Cause.
- The Blackwood Corrupted: the bowl and the three samples first, then the bowl by the bonfire to bring out Xabraxxis and his Talisman.
- What a guide asks of your character follows your class and your gear: plain gear holds you back more the higher you are, good rewards let you go further, warriors wait longer for the hard quests in their twenties, hunters and warlocks take them sooner.
- A timed quest whose time is up is given up where you stand, with no trip to its giver.
- With nothing left to do, the guide grinds to the level a quest's mobs need, not only to the level to take it (#31).
- An item to buy names its vendor, says when it is sold in limited supply (the vendor may be out), and lists other vendors of your side with their zone; your target macro targets them.
- An item in limited supply no longer holds the guide at its vendor: it stays listed along the way until you have it (the turn-in waits for it). The other vendors and auction houses you pass by offer it too, from the quest's level on, even before you have the quest.
- The server's crowd decides where such an item is bought: from the vendor on a quiet server, at an auction house on a busy one (the vendor often sold out, many players selling it).
- At any merchant, the addon buys the items your guide still needs for its quests.
- The map no longer shows far-off places for an objective: The Great Outdoors points to your starting area's campfire, not the other races'.

### Addon

- The same parchment in game ("Addon colors" on the Addon page): the guide and the quest panel on a light page, the compass, the arrow and the marks in amber.
- A library book's step is ticked as soon as the book is in your bags, and the librarian's quest is taken and turned in together.

### WoW data

- Latest quest data: the Forsaken priests' A Lesson in Divinity taken in order, more prerequisites of WoW Forever's new quests, quest NPCs in the right place.
- Discipline (Executor Zygand) only once Vital Intelligence is handed in, as a player checked in game for the "Need help" page.

## 0.12.0 (2026-10-18)

Guides watched and edited on a big map, quests that need others planned whole, camps counted with their real number of mobs, walks round places too strong, a "Need help" page to check things in game, a compass that shows the way (and moves where you want), mobs on the way counted in XP, and guides for Polestar's latest version.

### App

- A guide's page shows it on a big map: play it back in real time or faster, with its steps beside it and your character's level, quests, items, flight paths and hearthstone at each moment.
- Guides are edited on that same page: drag the steps, add from the map the quests left out (in the game's level colors) and the objectives or turn-ins the guide forgets (in red); Ctrl+Z and Ctrl+Y undo and redo.
- The guide line by line is now in the Summary tab of its page.
- Zoomed in, the guide's map shows the game's minimap: roads, buildings and paths instead of the blurry world map.
- Each step has its own line in the list and its own marker on the map, in the guide's order; hover a line for its details. Long guides scroll and edit without slowing the window.
- The guide's map shows the continents side by side, with the boats and zeppelins between them; no continent to pick any more.
- "Need help" page: questions to check in game (does this NPC offer this quest yet?), answered in one click; each answer fixes the guides of every player.
- Guides are made two to three times faster, and come out a little shorter (about an hour on a 1-60).
- The window no longer freezes while a guide opens, two versions are compared or the addon is installed.
- WoW Forever: Polestar can be chosen even when the app does not find it in the game: your guides are installed for it all the same.
- WoW Forever: "Export for Polestar…" on a guide writes it in Polestar's own guide format into a pack folder, to open in Polestar's tools (Planner, Play).

### Guides

- Quests finished by handing in other quests on the way are planned whole: for Bitter Rivals, Jarven gets his Thunder Ale first; Keeping Pace has Zamek's distraction.
- NPCs of your own side are no longer to "kill": Sentinel Shaya is healed, the Lazy Peons woken with the Foreman's Blackjack.
- Walks go round places with mobs far above your level (no more crossing the Western Plaguelands at level 20 on the way to Hillsbrad), and only those really on the way.
- WoW Forever: camps are no longer counted with several times their mobs: guides go back to zones they avoided (Darkshore for the Alliance), and their times count the real waits for respawns (a little longer).
- Starting from your character: the quests already in your log are kept when the guide goes their way, a complete one is turned in on the way instead of abandoned, and none has to be taken again from its giver.

### Addon

- The compass shows the step to go to much more clearly, with its distance even when it is behind you.
- The way the guide planned on foot, around cliffs and water, shows on the compass, the world map and the minimap.
- Trainers of your class and professions, flight masters, innkeepers, vendors, bankers and mailboxes close by on the compass, each kind chosen in the app; a click takes you there.
- A mark above the head of the NPC to go to, once its nameplate shows.
- An optional 3D arrow next to the compass.
- The compass can be moved (drag it), resized (Ctrl + mouse wheel) and widened (drag its ends); /fg compass hides or shows it, /fg lock locks the windows.
- WoW Forever: with Shortest Path Forever installed, it takes you to the step, and a click on the compass changes where.
- Mobs on the way are counted in XP ("1,240/3,000 XP"), and the mobs of a quest objective count again once that objective is done.
- The guide and the quest panel take less of the game's time while you loot or sell.
- Polestar: guides made for its latest version (0.2.5): none refused any more, flight paths in every language, the planned camp first, elites marked "group advised", profession quests only for those who have it.

### WoW data

- WoW Forever: quests the guides took too early now wait for the one the game asks first: Bandarion Keep, Scout Support, Ivar the Foul, Holy Diver, Stop the Spread, The Cult of the Damned, Remnants of War, Farsen's Watch, Horrors in the Highland.
- WoW Forever: quests whose objectives were only described are back: Discipline, A Light in the Darkness, Unwelcome Guests, Gatehouse Goods, Hillsbrad's Hoard, several escorts and deliveries.
- WoW Forever: The Great Outdoors says to sit by the campfire, The Gift of Skysight and Reading the Ley Lines to cast the racial spell; Finding the Source to use Krakle's Thermometer (all versions).
- WoW Forever: mob places recorded on a quest giver where the game has none are gone (Scrawny Ursera in Thendal Village).
- WoW Forever: the undead paladin's letter, A Difficult Path, is offered after The Mindless Ones, as in the game (GitHub #26).

## 0.11.0 (2026-10-17)

A new look for the addon (one card, minimal mode, compass bar, quest panel, 10 languages), farming on the way and respawn waits closer to the game, patrolling NPCs followed along their path, class quests planned for their spell, and windows that move from anywhere.

### App

- Report a problem from the app: on a guide, with the steps concerned ticked in its step table, or about anything else (menu, under "What's new"); a name to be thanked by is optional.
- WoW Forever: the dungeon list shows the new dungeons with quests: Ruins of Lordaeron, Excavation Site: Wetlands, City of Dalaran (GitHub #18).
- Classic and TBC: the dungeon list no longer shows The Hall of Thanes, a WoW Forever dungeon.
- Check for updates again from Settings, under the version, or from the macOS app menu; an update no longer restarts the app over a generation or unsaved edits (GitHub #21). Thanks to @csselement.

### Guides

- WoW Forever: Skyborne guides do Zephras Isle before leaving it by its teleport, instead of leaving at the first step (GitHub #19).
- Class quests are planned for the spell they teach: an undead warlock gets the Imp in Tirisfal Glades instead of going to Durotar for the orc's Vile Familiars (GitHub #22).
- The start zone's letter to the class trainer is always taken (Encrypted Sigil, Consecrated Rune, Simple Parchment…).
- A quest started by a boss's drop is taken during the dungeon run, not before entering (Unending Torment, Ruins of Lordaeron).
- "Speak with" objectives are talks, no longer kills of the NPC.
- Mobs killed on the way no longer include the mobs of the quests in the log: their kills were counted twice, on the way and for the objective (GitHub #20).
- Guides count on killing 80% of the mobs met on the way, fewer on a crowded server; the share is a new setting next to the other farming on the way settings.
- A trip to a grinding spot is a step of the guide even when the mobs on the way there already give the level.
- Steps at an NPC who walks a patrol say so and give places along the path; the addon points at the closest first (Gordo in Tirisfal Glades, GitHub #20).
- Waiting for respawns counts each mob's own respawn time, and crowded servers bring mobs back faster: a lone mob like Meven Korgal no longer costs a quarter of an hour of waiting (GitHub #20).

### Addon

- New look in the app's colors: the guide is one card with the current tasks, progress bars, the next steps and the talent to learn.
- Minimal mode: a strip at the top of the screen, the next steps on mouse-over (`/fg mode`, a key binding or the guide's button).
- A compass bar replaces the arrow: the step to go to, the other current tasks, the quests to pick up close by and the next turn-in; click a point to go there.
- Steps done at the same place are one page, passed together once all are done: a step no longer shows twice; ‹ › and `/fg next` / `/fg prev` go page by page.
- Quest panel: one line per quest (objectives on mouse-over), shown or hidden from the guide, with tabs for the guide's professions and reputation goals (progress bars).
- Items to keep: the common items the guide's quests still need (cloth, meat…), in the bags and in the bank; at the bank, what to take and what can stay.
- The addon speaks the app's 10 languages, in the language chosen on the Addon page (else the game's).
- ElvUI, EllesmereUI and SpartanUI: their style only when "UI suite style" is on (Addon page).
- `/fg hide` hides all of the addon's windows and marks until `/fg show`, for the session (GitHub #16). Thanks to @jdille.
- Right after accepting a quest, its kill or loot step is no longer passed before the game shows the objectives (Kolkar Leaders).
- A kill step is no longer passed when another objective of its quest holding its name is done: Night Web Spider after Young Night Web Spider (GitHub #20).
- Mobs on the way no longer count the mobs the current steps are done on (GitHub #20).
- The windows move when dragged from anywhere on them, their lines and buttons included (GitHub #1). Thanks to @maenorhio.

### WoW data

- WoW Forever: quests of a chain are taken in the order the game offers them (Walton and Vrang in the Barrens, Mankrik's Olgra, the Scourge paladin's quests…).
- WoW Forever: Return to Quinn (Again) only after Wild Eyes, no longer at the same time as Return to Quinn.
- WoW Forever: the dwarf shaman's Call of Water, the night elf hunter's Taming the Beast and the Skyborne and tauren druids' To Thunder Bluff and To Darnassus are back in their guides.
- TBC: the human and dwarf paladin's Tome of Divinity and Tome of Valor, the draenei shaman's Call of Fire and the Horde rogue's Hinott's Assistance (Poisons) are back in their guides.
- WoW Forever: Beer Basted Boar Ribs is offered without Cooking, as in game.
- WoW Forever: Secure the Mountain (Dun Morogh) is back in Alliance guides: Mountaineer Cornelius is found in the Grizzled Den.
- Quests whose place was unknown are back with the rest of their chain: Overmaster Pyron, Glyph Chasing, Jail Break!, Elemental Bracers (Classic); WoW Forever: Testing the Wells, From the Ashes, Accessories of the Lost, Key to the City, Bloom of the Heavens, Blackrock Blockade, Vengeful Trail; TBC: Ar'tor's Charge, Nat's Bargain, Imbuing the Headpiece.
- Quest data refreshed, with the players' latest contributions.
- WoW Forever: game data read again from the latest client update (1.60.1.70425).

## 0.10.0 (2026-10-15)

Polestar integration on WoW Forever, reputation goals, forced zones, and anonymous contributions.

### App

- WoW Forever: Polestar can show your guides instead of the Factoruide addon (Addon page).
- Reputation goals: pick factions and the standing to reach by the end of the guide (GitHub #15).
- Forced zones: every quest of the zone is done, even past the guide's target level (click the zone on the map, or ⚑ in the list).
- Contribute page: send what your game saw to the Factoruide server, anonymously, by hand or once a day.
- Guide editor: grinding over several camps no longer fails.

### Guides

- A quest started by an item a mob drops names the mob to kill.
- Mobs living in several places: the guide knows up to five other places to find them.
- Required class quests still in the log at the guide's end are now turned in (the druid's Body and Heart).

### Addon

- The addon is now two addons, Factoruide_Profile and Factoruide_Guide. Installing from the app replaces the old one and keeps your data; restart WoW once.
- The arrow moves on to another place when a mob's place is empty (or at once with `/fg spot`).
- WoW Forever: the target macro no longer marks the target with a skull (the game blocked it with a popup).
- Records your reputations, and what helps guides match the game (fights, loot, time per step): about 30 KB per hour of play, dropped once sent.
- Classic Era and TBC: quests taken and turned in are recorded right.
- WoW Forever: no error when the game hides a target's level.

### WoW data

- WoW Forever: about 720 more quests have their XP, and 100 have WoW Forever's own value: less grinding.
- WoW Forever: mobs Forever made elite or rare are avoided like other elites.
- WoW Forever: class quests teaching a spell are in their class's guides (Holy Light for undead paladins, Taming the Beast, totems...) (GitHub #17).
- WoW Forever: the Skyborne get their side's race-restricted quests; the library books' quests are in the guides.
- TBC: quest items drop at the rate of a player on the quest: fewer kills planned.
- Creatures and objects seen by the game client fill names and ranks missing elsewhere.

## 0.9.0 (2026-10-14)

Guides closer to the game: shorter walks, real drop rates, grinding at camps, and a comparison of a guide's versions.

### App

- Compare two versions of a guide side by side ("Compare" in its versions).
- Characters page: a character deleted in game can be removed.
- Smaller app: about 38 MB lighter to download, 60 MB less on disk per game version.
- Windows: the What's new page displays correctly again.
- Guide editor: two fixes (off-road shortcuts, objectives in several places).

### Guides

- Walks were counted about 30% too long: 1-60 guides are 9 to 12 hours shorter.
- Walks follow the terrain: rivers swum, the open sea avoided, cliffs jumped down but never climbed.
- No more walking over the mountains between the south and north of the Eastern Kingdoms: tram, flight or boat instead.
- Off-road shortcuts are steps of their own ("Take the shortcut: ...").
- Grinding happens at a camp of mobs of your level, shown on the map.
- Preferred zones weigh on the whole guide; excluded zones are no longer used for turn-ins or the hearthstone.
- Class quests teaching a spell are in by default (Redemption, pets, totems, forms...): untick those you do not want.
- No more quests taken, half done and abandoned hours later.
- Cloth donations and quests asking for common loot are in the guides: what earlier kills dropped counts.
- Quests needing an item another quest hands are in the guides (The Green Hills of Stranglethorn).
- Mobs killed on the way are those along the path really walked.
- Quest XP is the game's own when your game has seen the quest.
- WoW Forever: mobs below your level give the XP the game gives.

### Addon

- Abandon steps show a red cross and the quest's name.

### WoW data

- Quest items drop at their real rate, not a placeholder 80%: guides count the kills quests really take.
- The Feathermoon ferry (Feralas) is in the guides.
- WoW Forever: the new boats are in the guides (Stormwind Harbor, Menethil Harbor's loop, Steamwheedle Port).
- WoW Forever: the Dalaran to Stormwind portals are for the Skyborne only.
- WoW Forever: class quests of the new race and class pairs stay with their class (a troll hunter no longer gets the orc mage's quests).
- WoW Forever: the undead paladin's Redemption quests are done in order; The Adventurer is taken after The Red Messenger.
- More class quests teaching a spell are required: priest, druid forms, warrior's Defensive Stance, and TBC paladins, hunters and warlocks.

## 0.8.0 (2026-10-14)

The app on Mac, a new look, a Characters page, and class quests planned again.

### App

- macOS: the app now runs on Mac (Apple Silicon and Intel), with automatic updates. Thanks to @csselement.
- New look: a night-blue theme, explanations in tooltips, readable at the keyboard (visible focus, stronger contrast). The light theme is gone.
- Characters page: each recorded character with its full name, level and professions, and the guide it follows. A character follows only the guide chosen for it in the app.
- No character shown? The Characters page tells why: wrong game version chosen, addon not installed, or character not recorded yet (log in, then /reload, log out or quit).
- New guide: character, professions, dungeons by level and zone map on one screen; profession skill set on a curve.
- Advanced settings as sliders with their default marked, a search, and folded expert sections.
- Guides: every action on each row, "Clone" to start a new guide from the same setup, gold spent on flights.
- Addon page: settings saved as you change them; "Install in game" appears when the game is not up to date.
- Contribute page: the tools that send what your game sees to the community quest databases.
- What's new page, and links, licenses and data notice under Settings.
- Guide editor: leaving it with changes not saved (another page, another game version) asks first.
- New guide: each game version keeps its configuration; switching back finds it as you left it.
- Faster start and game version switch (the dungeon list took seconds), the window stays responsive meanwhile.

### Guides

- Fixed: camps around a mob of unknown level are counted right.
- Quests needing an item first now send you to get it: Marla's Last Wish has you kill Samuel Fipps before burying his remains.
- Night elves: Rut'theran Village and the top of Teldrassil are linked by the portal, no longer walked between.
- TBC: portals and orbs no longer count a boat's wait.
- Druids: the bear form quests are planned again. Moonglade is reached with the teleport the quest "Moonglade" teaches, and Lunaclaw is met at the right Moonkin Stone (the Barrens for the Horde).
- Warlocks: The Binding (Voidwalker, Succubus) is planned again, at the summoning circle.
- WoW Forever: class quests filed under a zone count as class quests: the dwarf shaman's Call of Earth, and Archaic Rune before it, are always in the guide.
- Classic and WoW Forever: Blackrock Depths, Blackrock Spire and the Sunken Temple are in the dungeon list again.

### WoW data

- In Search of Thaelrid is no longer offered to the Horde.

## 0.7.1 (2026-10-13)

- Addon on WoW Classic and TBC: the guide now shows, and quests are accepted automatically.

## 0.7.0 (2026-10-13)

A security fix (updating is recommended), and better guides.

### Security

- The addon's saved data is now read as plain data: a tampered file can no longer run anything on your PC.
- A tampered file can no longer freeze or crash the app either.

### Guides

- Better guides: shorter on average, by tens of minutes on a 1-60.
- Short guides (a few levels) are now optimized as carefully as long ones.
- The same settings now give the same guide on any PC; only the computing time differs.
- The calculation presets (Preview, Normal, Thorough) set how hard the app searches.
- Faster calculations.
- Fixed: some starting routes ended with a full quest log.
- Fixed: guides asked for too many of some items or mobs (6 sacks instead of 1, Henze Faulk killed 8 times).

### WoW Forever data

- Tauren guides start in Mulgore again, instead of walking to Durotar at level 1.
- Human guides start in Northshire again, instead of going through Ironforge to the dwarf start.
- Both came from vendors and trainers taken for hostile monsters.

### App

- The calculation screen shows its progress, and the best route so far on the map.

## 0.6.0 (2026-10-12)

The guide editor, and a much faster optimizer.

### Guide editor

- "Edit the steps" on a guide's page: move, remove or add steps by hand.
- Steps you can add: quests, hearthstone, flights, flight paths, dungeons, mobs to kill.
- After each change the guide is replayed: its time, and each step's time, level and XP.
- Impossible steps are shown with the reason, and block saving.
- Saving makes a new version of the guide.
- Each step does one thing: flights, training and grinding are steps of their own.
- A quest step can also kill every mob met on the way to it.
- The zone map beside the steps follows the pointer.

### Guides

- Much faster optimization, using less memory.
- Every quest taken, done or turned in is its own step, so it can be edited.
- Objectives at the same place come one after the other.
- Fixed: a generation that hit an internal error never ended.

### App

- New guide in two steps: setup, then generation; the guide then opens in "My guides".
- Fixed: on Linux with an NVIDIA card under Wayland, the window closed at start.

## 0.5.0 (2026-10-11)

Better use of the hearthstone, mage teleports and Astral Recall, timed quests, and no more addon popups.

### Guides

- Objectives in several places: the guide picks the closest worthwhile one.
- The hearthstone is set again as you move on, at the best inn.
- The hearthstone is used where it saves the most time.
- Mage teleports and the shaman's Astral Recall are used.
- No more grinding for a quest you are not strong enough for yet.
- No more "mobs" to kill in capitals.
- Timed quests are turned in on time ("timed: turn it in within 60 min").
- Fixed: a grind step could land between a dungeon and its quests.

### Addon

- No more "blocked action" popups.
- The guide's buttons have their own bar, with tooltips.
- The XP bar shows where the current tasks should take you.
- Mobs to kill on the way have their own line, with a counter.
- The box under the guide has two tabs: "Next" and "To pick up".
- Start over also undoes steps marked done by hand (`/fg restart`).
- The quest tracker follows the guide, not the game's quest log.
- "Only the guide's quests" no longer accepts quests the guide gave up.

### WoW Forever data

- Fixed wrong positions for 179 quest NPCs.
- Added 59 missing prerequisites: no more guides sending you to a quest you cannot take yet.

## 0.4.0 (2026-10-11)

Stop or cancel a generation, a new guide page, dungeon quests step by step.

### Generation

- "Stop and keep this guide" ends the calculation and keeps the best guide so far.
- "Cancel" goes back to the setup without saving.
- The chosen computing time is now all spent on optimizing.
- Paths around mountains are remembered, so the next guides are faster to compute.

### Guide page

- All steps in one table by zone, with filters and colors.
- The zone map beside the table on wide windows.
- A cleaner guide map, colored from start to end.
- Easier-to-read figures.

### Setup and settings

- A clearer setup screen.
- Advanced settings changed from their default are marked, with a reset button.
- Addon tab: the save bar stays visible.
- Settings: a "Browse…" button for the game folder.
- Dates and numbers follow the app's language.

### Dungeons

- Quests done in a dungeon are steps of their own.

### Addon

- New "To pick up" box: the quests you can take now, with their distance.
- Left-click a step to point the arrow at it.
- The quest tracker shows the next 10 quests in the guide's order.
- A yellow mark on the XP bar shows where the guide expects you.
- Grind steps count the XP of quests ready to turn in.

### Guides

- A catch-up step when you fall more than 10% of a level behind.
- Groups of mobs are harder than lone ones; the wait for respawns is counted.
- "Crowded server" becomes a slider.
- Killing mobs on the way has its own limit per level.

### Fixes

- WoW Forever, Redridge: Blackrock Blockade is no longer abandoned too early.

## 0.3.0 (2026-10-11)

Guides in every language, and guides started from your character.

### Languages

- Guides follow the app's language; the addon page picks the language in game.
- Guide texts in 10 languages.
- Older guides keep their texts: generate them again to translate them.
- Older guide files are updated when opened; newer ones ask you to update the app.

### Starting from your character

- Quests already in your log no longer have to be finished: the guide keeps the useful ones.

### Fixes

- Objects among stronger mobs wait until you are strong enough.
- Group: a companion whose class your race cannot play still gets their class quests.
- App: the window no longer stays scrolled down after ticking a box.

## 0.2.0 (2026-10-10)

Personalized leveling guides for WoW Forever, Classic Era / Hardcore and TBC Anniversary.

### Character power

- Fights depend on your level, gear and class spells.
- The guide wears quest rewards and dungeon loot when they are upgrades.
- The addon picks the reward the guide planned.
- Training happens when the new spells are worth it, and only for useful spells.
- Each step shows your power and what your gear brings.

### What the character takes on

- New play styles: cautious (hardcore), normal or risky.
- Cautious avoids groups of mobs above your level.
- Normal does yellow quests, never orange; risky takes orange ones and some elites.
- Elite camps need more power the more elites you pull.
- No more quests started by a mob far above your level.
- Quest NPCs inside a camp wait until you can fight through it.
- New "Crowded server" option: the guide counts the wait for contested mobs and events.

### Grinding

- New "Grind on the way" option: kill mobs met on the way, near your level.
- Grinding is limited to a share of each level (10% by default).
- New "Grinding allowed" option: without it, the guide takes more quests.
- Quest objects among other quests' mobs are picked up between kills.

### Start from your character

- The addon keeps a profile of your character (`/fg profile` saves it at once).
- New guide: pick one of your characters; race, class and level follow.
- The guide goes on from where you are: quests done, log, hearthstone, flight paths.
- Rested XP is counted.
- Flight paths are known once you open a flight master's map in game.

### Professions

- Professions no longer add time or steps.
- The addon tells you if your skill is ahead or behind for your level.
- The profession curve starts when you take it.
- Profession quests are suggested as optional.

### Checkpoints

- Checkpoints from level 20: ahead of plan, skip to the next one.
- Behind plan, grind before going on: "be level 19 and 93%".

### Quests

- No dungeon quests without dungeons, no battleground quests unless asked.
- Quests are taken and turned in together at quest hubs.
- A zone is done in one go.
- Walks go around mountains and cliffs.
- Mobs and objects of quests in the log are done on the way.
- Pet and form class quests are done early.
- No more quests started by rare drops, nor gray quests.
- Fewer trips for just one or two quests.
- Fixed: Deeprun Tram quests, Frostmane Hold, the paladin's Tome of Divinity.

### In the app

- During generation, the best routes and their curves are shown live.
- The calculation keeps to the time chosen.
- My guides: class colors, faction emblems, sortable columns.
- The addon accepts only the guide's quests by default.

### Addon look

- The addon takes the game's look, or the style of ElvUI, EllesmereUI or SpartanUI.
- New "Look" option: automatic, game style or dark.
- A big arrow points to the current step.
- Ctrl + mouse wheel (or `/fg scale 1.3`) resizes the windows.

### Fixes

- Fixed quests taken or turned in on the way too early, or dropped at the end.
- Group: every class's required class quests are planned.
- Addon: quests marked done by hand belong to their guide only.
- Addon: opening the world map no longer raises a Lua error.
- TBC: correct XP in the blood elf and draenei starting zones, and in Outland.
- A dropped quest no longer opens its follow-up.
- Dungeon mobs give the right XP when you outlevel them.
- Correct flight prices; only real flight paths are shown.
- Forever: quests with unknown objectives are left out.
- The hearthstone takes a new character back to its starting area.
- Hearthstone, flight and boat steps name the town and show their own time.
- Ratchet and the Crossroads flight paths are in the Barrens.
- The time shown during the calculation is the guide's play time.
- Mobs on the way are no longer counted twice.
- The guide windows always grow downwards.
- Objectives in progress stay in the guide until done.
- Quest names fall back to English.
- Updates are checked only in published builds.
