# Pathwright Guide

What changes for players in each version of this addon, shown on its CurseForge and Wago pages.
Same rules as the app's CHANGELOG.md: one short line per change, what the player sees. New lines go
under Unreleased; `scripts/release.sh` gives them the release's version.

## Unreleased
- A long quest tracker now stops above the bottom of the screen: scroll the rest with the mouse wheel over it.
- The Poisoned Water and Stormers and Rumblers quests are left out until WoW Forever offers them, and Eye of the Emberseer, which needs both, is left out of the guides with them.
- New Onyxia Attunement guide (Horde), under Dungeon Guides: from Emberstrife and the Tests of Skulls to the Drakefire Amulet. The quests before Emberstrife are in the Blackrock Spire guide.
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
- The Zul'Farrak guide no longer offers Tabetha's Task, a quest that is no longer in the game.
- The Dustwallow Marsh guide no longer offers Tabetha's Task, a quest that is no longer in the game.
- Mount Hyjal 1 (58-59), Mount Hyjal 2 (59-60) and the Mount Hyjal full zone guide now go into the zone the only way there is on WoW Forever, down Darkwhisper Gorge from Winterspring: the route starts in the Tainted Foothills and works west, with Elderwild and the Barkskin Burrow last before the Cradle. On the way in you pick up Shroud of the Winter Wilds in Everlook for its Potion of Winterspring Shrouding.
- **Party progress:** a complete quest whose objective still reads 0/1, like The Eastern Pylon in Un'Goro Crater, now completes its step and stays "done" for the party.
- **Escorts:** the guide no longer offers the hearthstone while you are on an escort quest (such as Tooga's Quest), which it would have failed.
- **Party progress:** a quest you have finished (such as using the Eastern Crystal Pylon) now shows as done to your group, not as still to do.
- **Following, shown:** when you follow a player (the game's Follow, or Pathwright's follow key), their portrait shows above your guide with "Following", and "Following" shows on their party frame and over their head. Group members who run Pathwright see your portrait above their guide and "Follows you" on you when you follow them. Two settings in the Party and Sync tab: tell the group whom you follow, and show it.
- **Tabbed out:** group members who run Pathwright now see "AFK" on you when you switch away from the game (Alt+Tab): on the party frames, over your head (friendly nameplates), next to your name in the guide's and tracker's party lines, and as your portrait above their guide. It is guessed (the game has no way to tell an addon): windowed, the game drops to its background frame rate; in fullscreen your addon goes quiet. Two settings in the Party and Sync tab: tell the group, and show the group's.
- **Follow a player:** two new key bindings (game key bindings, Pathwright). "Choose the player to follow (your target)" remembers the player you have targeted; "Follow the chosen player" follows them whatever you target afterwards. You can also type `/pw follow Name`. The choice is kept for each character.
- The Temple of Atal'Hakkar guide now says, before the Bloodpetal Zapper hand-in, that Bloodpetal Sprouts drop from the crater's devilsaurs, pterrordax and Simone the Inconspicuous, and that you need one before you go back to Larion.
- **Food and water window:** a new option (Settings, Toolstrip tab, off by default) shows a small window with the best food and drink in your bags, the highest level you can use. Choose its buttons separately: one for food, one for drink (only for characters with mana), and one that eats and drinks with the same click. A mage's table counts as both. Each button has a key in the game's key bindings (Pathwright); move the window by its edge.
- **Guide this quest:** the quest log has a new button over a quest's details. It opens a guide for that quest alone: what is left to do, then where to hand it in, planned from where you stand. The guide closes itself when the quest is handed in or abandoned and gives you back the guide you were following; it is never kept.
- **Dynamic guide:** a new guide, "Quest Log (dynamic)", plans a route through whatever is in your quest log, from where you stand: the objectives still to do, then each hand-in, ordered by travel time with the flight paths you know, boats, zeppelins and your hearthstone. It plans again when you take, finish, hand in or abandon a quest. Follow it from the Guides window (Imported tab) or type `/pw dynamic`. Objectives inside dungeons and quests well above your level come last; an objective the game data has no place for is left to you.
- **Leaderboard:** a quest that drops its items with no known drop rate now shows "drop unknown" instead of no drop text.
- **Leaderboard:** quests whose mobs drop several items to a kill now show "2.3 per kill" instead of "100.0% drop", and every row of a quest shows the same drop figure.
- **Leaderboard:** a player's quests that drop their items now show the drop chance (such as "12.5% drop", or "drop unknown") next to the luck score.
- **Class Quests:** eight more Horde class quest guides join the warlock's, one each for druids, hunters, mages, paladins, priests, rogues, shamans and warriors: every class quest in level order, from the first trainer quest to the level 50 chain and its dungeon, with the race's own quests where they differ (the totems, the druid forms, taming, Redemption and the paladin's charger, the rogue's poisons and Ravenholdt, the warrior's stances and Whirlwind weapon). Raid quests are left out.
- **Class Quests:** a new tab in the Guides window for guides that walk a class through all of its class quests in level order, dungeons included. The first one is for Horde warlocks: the imp, the voidwalker, the succubus and the incubus, the Orb of Soran'ruk, the felhunter, the Enchanted Gold Bloodrobe, the Orb of Orahil, the Felsteed, Niby's infernal and Impsy's requests, the Dreadsteed and the Ritual of Doom. Quests your character is still too low for come back with the level. The "Default" tab is now called "Leveling Guides".
- Strange Pylons in Shen'dralas (Maraudon and Razorfen Downs dungeon guides, the Shen'dralas guides): the guide now takes you to the eastern pylon and to the one inside the temple before the hand-in, and says how the Coalesced Mana Crystals of Powering the Pylons are gathered.
- Dungeon guides now do the outdoor quest chains that open their quests before sending you inside, instead of passing those quests: Wailing Caverns (the oasis quests, Raptor Horns), Ruins of Lordaeron (A Recipe For Death), Scarlet Monastery (Dorn Plainstalker's tests), Uldaman (Tabetha's mage chain), Krol'dok Stronghold (the story of Rog'mar), Blackmaw Hold (the Blackmaw quests), Blackrock Spire (Tinkee Steamboil's chain, Emberstrife and the Tests of Skulls), Scholomance (the Bulwark's quests, Material Assistance) and Stratholme (Tirion Fordring's and Nathanos Blightcaller's chains). Chains that pass through another dungeon are done too, with a run of that dungeon: Razorfen Downs (the Shen'dralas story and Maraudon), the Temple of Atal'Hakkar (Yeh'kinya's chain, Zul'Farrak), Blackrock Spire (the same chain, with the Temple), Scarlet Monastery (Razorfen Kraul; rogues, Shadowfang Keep), Scholomance (Upper Blackrock Spire, Stratholme) and Stratholme (Scholomance).
- The Maraudon dungeon guide now does the Shen'dralas chain that leads to Rot and Regret (seven quests, from Strange Pylons to Word of the Woods) before the dungeon, instead of passing Rot and Regret for a character who never did it.
- A guide's report step (such as Deathguard Dillinger's in Undead Starter) is now done once its objective shows finished in your quest log, instead of stopping the guide.
- Undead Starter (1-13) and the Tirisfal Glades zone guide: the Vile Fin scales and murloc skins are now taken on the western shore, right after the pumpkins and the Scarlet Warriors, and A New Plague is handed in at the following Brill stop.
- Settings now have their own window, in your theme's colors (`/pw`, or Shift-click the guide's cog): tabs for Guide, Appearance, Quest tracker, Navigation, Toolstrip, Automation, Party and Sync and Advanced, the full help of the setting under the mouse at the bottom, a search box, the color themes as swatches with your own colors on the same page, and it opens in combat. The game's options keep the guide list and a button to the window.
- The guide's cog opens a quick menu: guide mode, compass, arrow, quest tracker, toolstrip, lock the windows, accept and turn in quests automatically, and buttons to all settings and to the guides.
- The "UI suite style" setting is removed: the addon always uses its own color themes, and no longer takes the look of ElvUI, EllesmereUI or SpartanUI.
- Score sharing is much quieter: at most one message a second, and only friends who have answered as Pathwright users are whispered to (a friend who never answered gets one hello per session). This should end the server's "doing that too fast" warnings. No scores are lost: what was not sent yet is asked for again later.
- Mount Hyjal 1 (58-59), Mount Hyjal 2 (59-60) and the Mount Hyjal full zone guide: Mourning's Rest is now one stay, with Elderwild's quests and the Wild Gods' quests done together; Moonglade comes before Everlook, so Nami's timed crate is taken last and flown straight to Kaylaena; and a tip from the first Deadwood camp says to keep the Deadwood Tribal Beads for Brerufa.
- Western & Eastern Plaguelands (56-58) and the Western Plaguelands zone guide: the guide now waits for you to take the Flame in a Bottle from the Box of Incendiaries before moving on to Mickey Levine.
- Guides window: a Full Zone Guide's quest count no longer drops for quests your character is still too low for. Every quest of the zone is counted at any level.
- The Hinterlands steps that finish Wildkin Muisek and Skylord Plume now show their tips.
- Steps where you use a quest item now stand out with a gold "!" and the name of the item to use.
- Felwood & Winterspring (54-56): the guide no longer has Crate Expectations, whose timer and debuff got in the way of the steps in between.
- **Dungeon Guides:** a new tab in the Guides window for guides that do every quest of one dungeon: they take the quests at their givers, lead you to the entrance, list what to do inside as one group (with the quests given inside), and hand everything in. 24 Horde dungeons: Ragefire Chasm, Wailing Caverns, Shadowfang Keep, Blackfathom Deeps, Razorfen Kraul, Gnomeregan, Scarlet Monastery, Razorfen Downs, Uldaman, Zul'Farrak, Maraudon, The Temple of Atal'Hakkar, Blackrock Depths, Blackrock Spire, Dire Maul, Scholomance, Stratholme, and the custom dungeons Excavation Site: Wetlands, City of Dalaran, Ruins of Lordaeron, Drowned City, Krol'dok Stronghold, Alcaz Prison and Blackmaw Hold. A visit with nothing left for your character inside is passed by itself.
- **Full Zone Guides:** 21 more Horde zones, which covers the rest of the Horde's questing zones: The Barrens, Durotar, Mulgore, Tirisfal Glades, Zephras Isle, Silverpine Forest, Stonetalon Mountains, Ashenvale, Hillsbrad Foothills, Thousand Needles, Alterac Mountains, Arathi Highlands, Desolace, Shen'dralas, Stranglethorn Vale, Dustwallow Marsh, Badlands, Swamp of Sorrows, Riverglades, Felwood and Duskwood.
- Full Zone Guides: a quest your character is still too low for is passed by itself, with its steps, and comes back once you have the level.
- Felwood & Winterspring (54-56) and Mount Hyjal 1 (58-59): Stolen Power now has its own step to speak with Orokai and wait until he has finished, before the hand-in.
- **Full Zone Guides:** twelve more Horde zones, each with every quest of the zone in one guide: Un'Goro Crater, Feralas, Tanaris, Searing Gorge, Burning Steppes, Blasted Lands, Azshara, Winterspring, Mount Hyjal, Silithus, Western Plaguelands and Eastern Plaguelands.
- The quest item button in the quest panel now shows the item's cooldown, and the toolstrip's item button does too on clients where it did not.
- **Full Zone Guides:** a new tab in the Guides window, beside Imported, Default and RestedXP, for guides that do every quest of one zone, at any level. The first is The Hinterlands (Horde): the leveling guide's route plus the Shadra chain to its end, Cortello's Treasure, The Ancient Egg, the quests brought in from other zones with their hand-ins, and the dungeon and class quests with a part in the zone. A quest that follows one you never did is passed by itself.
- Flight masters: a flight path you get before the guide reaches its step now counts, so the step is passed instead of asking for it again; a step for another flight master is never passed by it.
- **Guides window:** the Length line now gives the number of quests the guide itself has, and beside it how many count for your character when some do not (left behind by its level, or their lead-in quest never done): "118 steps, 33 quests (4 for this character)". It showed only the second number, which read as the guide's size.
- **Accept quests automatically:** when a party member starts an escort or event quest, the game's prompt to join it is now accepted for you, so a member whose quest giver window was closed is not left behind. With "Only the guide's quests" on, only for a quest your guide still takes. Not in a raid, and not with "Escorts: wait for the party" off.
- Felwood & Winterspring (54-56): the Top of the Post hand-in to Sebelia, after Skylord Omnuron, now says to talk to Highfeather Maverick at the Shrine of Aviana for a slow fall buff to get down the mountain.
- **Accept quests automatically:** in a party, an escort or event quest no longer depends on the leader. Each member using Pathwright waits until every such member nearby has been offered the quest, so one still handing in the quest it needs is not left behind, then all accept it together. A chat line names who is waited for; accepting the quest by hand starts it at once. The setting is now named "Escorts: wait for the party".
- Felwood & Winterspring (54-56): the Stolen Power hand-in step now says you have to speak with Orokai to complete the quest.
- Felwood & Winterspring (54-56): Unfrozen Deliveries is handed in as soon as the Missing Mail is collected, before the Raging Owlbeasts, so its slowing effect ends sooner.
- Felwood & Winterspring (54-56): the Enchanted Seeds and Sacred Stag Bundle steps are now the quests' own objectives, so they complete by themselves and show a toolstrip button for the Bag of Enchanted Seeds and the Sacred Stag Bundle; the seeds step points to the spot the Mount Hyjal guide uses (taken from that guide and the route data, not yet checked in the game), and the Sacred Stag Bundle step points between the two standing stones south-west of the cave, at 66.6, 84.2.
- Tauren Starter (1-13): the guide no longer sends you to Veren Tallstrider for Gathering Leather, or to buy Light Leather for it, unless you have Skinning; the quest needs it. Other guides now skip any quest that needs a profession you do not have, and what you would buy for it: Liquid Stone in Arathi Highlands, Alterac Mountains & Badlands (38-40) now needs Alchemy.
- Buy food, water and ammo: food and water now go by tier. Only the best tier you can use at your level is bought: never an item above your level, and never a lower tier when the merchant has nothing better. Everything of that tier in your bags counts toward the amount to keep, whichever item it is: with 23 of one level 45 water and 40 to keep, 17 of another level 45 water are bought, not 40. Food and water the addon has no list of (another merchant's, a mage's) are recognized too.
- Accept quests automatically: a new setting, "Escorts: alone or as party leader" (on by default). An escort or event quest, which starts as soon as it is taken, is accepted by itself only when you play alone or lead a party whose every member uses Pathwright; the other members wait for the leader to start it. Turned off, these quests are never accepted by themselves. It covers every such quest of the game, in any guide; handing quests in is unchanged.
- Felwood & Winterspring (54-56): the Release the kitten step now has a button on the toolstrip to use Winna's Kitten Carrier.
- Felwood & Winterspring (54-56) and other guides: a quest that only leads to a later one (Trouble in Winterspring! leads to Threat of the Winterfall) is now passed once you have taken or finished the later quest, instead of stopping the guide at it.
- Felwood & Winterspring (54-56): the guide no longer asks you to take A Strange One or Trouble in Winterspring! when you already handed in Well of Corruption or Threat of the Winterfall; it passes those steps.
- Felwood & Winterspring (54-56): the Mystery Goo step at Donova Snowden's camp now tells you how to catch up if you never started the chain for Meet at the Grave: It's a Secret to Everybody starts at A Wrecked Raft in Un'Goro Crater, then A Small Pack, then Linken at Marshal's Refuge, then Donova and Gregan Brewspewer in Feralas.
- The leveling guides no longer send you into dungeons: Zul'Farrak in Tanaris & Dustwallow Marsh (47-48), Razorfen Downs in Dustwallow Marsh (36-37), Gnomeregan in Stranglethorn Vale (37-38), Uldaman and Blackrock Depths in Searing Gorge & Burning Steppes (51-52), Alcaz Prison in Un'Goro Crater (53-54) and Stratholme in Western & Eastern Plaguelands (56-58); their quests are left out.
- Orc & Troll Starter (1-13): the Ukor's Lost Pack step now has a button on the toolstrip to target Ukorsbane, the spider that drops the pack.
- Thousand Needles (28-30): the Assassination Plot step now has a button on the toolstrip to target the Galak Messenger.
- Addon colors: five new dark themes beside the blue one and the parchment (Ember, Twilight, Warchief, Jade, Slate), and your own: choose Custom, or type /pw colors, to pick the background, the accent and the text color; the rest is worked out from them. A theme is now applied at once, without /reload, and your own colors show on every window as you pick them.
- The Start over questions of the Guides window and the words beside the planned level ("1.8 levels ahead", "on track") are now translated: they were shown in English in every language.
- Azshara (54-54): the Korsa step now warns that he can be hostile when your Timbermaw standing is too low (players' reports), and says to skip both his quests, Thinning Their Forces and Later, Satyr.
- Un'Goro Crater (53-54): if you leave Pawn Captures Queen unfinished, the guide no longer sends you to turn in Calm Before the Storm, or to the quests after it, in Orgrimmar.

- The Guides window: a guide's details now show the level it plans where you are in it and how far ahead or behind you are, with the same bar as the guide's card.
- The bar at the top of the guide now shows how far ahead of the guide's plan you are, or behind, in place of your experience: full and green when you are on track or ahead, shorter and turning yellow, orange then red the further behind you fall (empty at three levels behind), with the figure beside the planned level ("1.8 levels ahead", "on track"). Quests the guide passed for you are not counted against you. The built-in guides now say the experience each step should leave you at, which they did not.
- A quest offered only during another quest (Finding the Antidote, during Need for a Cure) is now passed once that other quest is done: the guide no longer sends you to a giver who does not offer it.
- An item that starts a quest your guide takes (a note, a head, a flask dropped by a mob) is now used as soon as you loot it, and its quest accepted, when quests are accepted automatically. Not in combat, nor at a merchant, the bank, the mail or the auction house; hold Shift to keep it from happening.
- The starter guides no longer send you to take a Camping 101 quest whose recipe you already know: its giver does not offer it then.
- The Guides window: a Start over button in a guide's details opens it from its first step. You are asked first, with what it does. When the guide has quests well below your level, which it skips, you choose whether to complete them too or skip them; the choice is kept for that guide.
- The Guides window: its buttons, text boxes, check box and close button now wear the addon's theme. Each guide shows how much of it you have done, as the share of its quests handed in, also for a guide you never opened (quests the guide passes for your character, such as those far below your level, are not counted, so a guide with nothing left for you reads 100%); the tooltip gives the count ("(Quests Complete 12/40)") and the details add it beside your step. The level box beside each name is gone: the row itself takes the difficulty's color, and the list shows 13 guides in place of 10. "Only guides for this character" is now "Only relevant guides": the guides made for your character whose levels are yellow or orange for you, and those you have open.
- Stranglethorn Vale & Swamp of Sorrows (46-47): the tip on the Gorilla Fangs step now tells a pair that one set of ten fangs and one hand-in is enough, and that the other player right-clicks that step and Stranglethorn Fever at Unbagwa to pass the block.
- Stranglethorn Vale & Swamp of Sorrows (46-47): Stranglethorn Fever is no longer a step to accept before you hold the Gorilla Fangs; you collect the ten fangs first, then take the quest from Witch Doctor Unbagwa and hand it in.
- When the guide passes quests because an earlier quest was never handed in, the step you land on now says so (in its tooltip, with a mark on the card), naming the quests passed and the earlier quest; in Dustwallow Marsh & Tanaris (43-44), Keeping Pace and Rizzle's Schematics are passed because News for Fizzle was never handed in, instead of sending you to Rizzle's Schematics you cannot take.
- The guide card no longer raises an error, which stopped the guide from moving on, when it cannot read your level or the planned level.
- Dustwallow Marsh & Tanaris (43-44), Feralas (45-46) and Tanaris & Dustwallow Marsh (47-48): The Super Egg-O-Matic is no longer a step to take at the machine in Gadgetzan before you have an egg; Feralas now has you take a Hippogryph Egg from the nests, and in Gadgetzan (47-48) you take the quest from the machine and hand it in with the egg.
- Dustwallow Marsh & Tanaris (43-44): a character whose level or planned level the guide card cannot read no longer gets an error on every tick that stopped the guide from moving past steps such as Rizzle's Schematics.
- Azshara, Felwood & Winterspring (52-53): the Verifying the Corruption markers in Shatter Scar Vale (the Entropic Beast and Entropic Horror kills and the Explore the craters step) are now at 41.22, 42.66.
- Azshara, Felwood & Winterspring (52-53): the Delivery to Archmage Xylem hand-in is now marked at Sanath Lim-yo's spot at the foot of the mountain, and its note says Sanath teleports you up, Xylem is in his tower and Nyrill at the top sends you back down; a mage hands in Magecraft to Sanath first.
- Tanaris & Dustwallow Marsh (47-48): Report Back to Fizzlebub is now taken from Kravel Koalbeard once you have handed in Get the Gnomes Drunk or Get the Goblins Drunk, whichever you chose; before, the step could stay open without the quest being offered.
- Azshara, Felwood & Winterspring (52-53): the tips for the Orgrimmar class quests now say what to do when the trainer doesn't offer them: The Hunter's Charm (one hunter reported Ormak Grimshot not offering it) and Magecraft say to right-click and skip the step, and Cenarion Aid also says the Ichor of Undeath purchase is then not needed.
- Azshara, Felwood & Winterspring (52-53): the Betrayed tip now says A Grim Discovery is handed in to Belgrom Rockmaul in Feralas (45-46), and that without it Betrayed and the Betrayed quests that follow in Azshara are left out.
- Azshara, Felwood & Winterspring (52-53): Betrayed is now taken from Belgrom Rockmaul only when you have handed in A Grim Discovery, which is when he offers it.
- When your hearthstone is the fastest way to the next step, the guide now says so on the step itself ("Use your hearthstone (Gadgetzan): about 4 min faster") and the toolstrip offers a hearthstone button, besides the arrow and the compass. It is also said while Shortest Path Forever leads the way, when it saves at least a minute.
- The journey planning knows where your hearthstone takes you at any inn a guide has a bind step for, not only at the inns it had a list of.
- Guide steps that send you to a flight master, a class trainer or a merchant are now passed when there is nothing for you there: you already know that flight path, a trainer had nothing left to teach you at your level, or at least half your bag slots (and eight of them) are free.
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
- The leaderboard window (/pw board) has a search box above a player's quests: type part of a quest name to list only the quests that match.
- Duskwood (42-42): if you still carry Ongeku unfinished, the guide now takes you past Ongeku in the Swamp of Sorrows before the flight to Desolace, and no longer stops at Uthek the Wise.
- Duskwood (42-42): the Desolace step now hands in Ongeku to Uthek the Wise in Gelkis Village before the Deepstrider Tumor, instead of leaving it in the log.
- Duskwood (42-42): the Shadow Panther Heart step now leads to the bigger packs in the south-east of the Swamp of Sorrows, with markers for the other spots, including the north-east and the one south-east of Stonard.
- New setting under Display, Party and Sync: "Wait for the party on quest objectives" (off by default). In a party with a player who runs Pathwright and has the same quest, the guide stays on an objective you finished until they have finished it too, and says who it waits for; the step keeps the party's progress line and its target buttons on the toolstrip. Taking and turning in quests waits for nobody; mark the step done to move on without them.
- The party settings (sharing progress, with Questie players too, and sharing the quests you take) moved from "World map and group" to the new Party and Sync section; the section they left is now "World map".
- The guide now plans the fastest journey to a step that is more than a walk away, from where you stand: the flight paths you know, boats, zeppelins and the hearthstone, with the walks between them found on the ground as inside a zone. The arrow and the compass lead to the next stop (a flight master, a dock) and say what to do there, the flight master's map marks the flight to take as it does for a fly step, the whole journey is said once in the chat, and `/pw way` says it again. Before, a step on another continent showed only "elsewhere". New setting under Path, on by default: "Fastest journey: flights, boats, zeppelins, hearthstone". Not while Shortest Path Forever guides.
- The arrow over the flight to take on the flight master's map no longer has a dark border: it has a soft glow of its own green that fades out within a few pixels.
- Tauren Starter (1-13): the Broken Tools step now offers the Bael'dun Digger as its first target button, and a button to use the Prospector's Pick once you carry one.
- Tauren Starter (1-13): the Broken Tools step now also offers the Bael'dun Appraiser as a target button after the Digger, and the Prospector's Pick button follows the quest item button setting.
- Tauren Starter (1-13): the steps with Morin Cloudstalker now point to where he stands (50.4, 62.8).
- Tauren Starter (1-13): the steps at Krang Stonehoof, the warrior trainer in Bloodhoof Village, now point to where he stands (48.3, 63.6) instead of a spot north of him.
- An accept step for a quest above your level now says "Level 3 needed to take this quest, you are 2: do the next steps and come back" instead of looking available. The Tauren Starter guide now takes Break Sharptusk! on the second visit to Camp Narache, when a level 2 character has reached level 3.
- The toolstrip's icons (quest item, swords, speech bubbles) can also show inside the guide window, and are pressed there as on the toolstrip. Two settings under Toolstrip, both off by default: "Toolstrip icons beside the guide's steps" puts each left or right of the step it belongs to, and "Toolstrip icons at the top of the guide" lines them up under the header. Not in minimal mode.
- The danger alerts (elite or much higher target, low health) are now only given in the open world, never in a dungeon, a raid, a battleground or any other instanced content.
- The dots of the path can be made larger or smaller: "Minimap path dot size" and "World map path dot size" under Path. Larger dots are spaced further apart, so the path stays dotted.
- Undead Starter (1-13): the Gordo's Report step now has a button that targets Gordo.
- Undead Starter (1-13), Ashenvale (21-22) and Ashenvale (26-28): the steps that ask an NPC for a report or hand one in (Dillinger, Kristof, the Warsong Runner, Scout and Outrider) now have a button that targets them.
- Undead Starter (1-13): the Samuel Fipps step now completes by itself once you have looted his remains.
- Undead Starter (1-13): the Samuel Fipps step now completes by itself once you have looted his remains. It stays done after you bury them or hand in Marla's Last Wish.
- A bind step is passed when your hearthstone is already set to that inn, instead of asking you to talk to the innkeeper again.
- Ashenvale (21-22) and Ashenvale (26-28): the Warsong Runner and Warsong Scout steps of The Warsong Reports now follow the right update on a game client that is not in English.
- Desolace (34-36), Ashenvale (26-28), Desolace & Shen'dralas (43) and Western & Eastern Plaguelands (56-58): the steps that ask you to kill for an item (the Flayed Demon Skin, the Etched Phial, the Tattered Journal, the Dalson Cabinet Key) now complete by themselves once you have looted it.
- A quest you take in a party is shared with it at once, so the others need not find the quest giver. Two settings under World map and group:
  - "Share the quests you take with the party": on by default.
  - "Only when the whole party uses Pathwright": on by default, so players without the addon get no quest offers they did not ask for. Unticked, quests are shared with any party.
  - A quest is not offered to members who already have it or took it at the same moment, is not shared back by who receives it, and one taken in a fight is shared after it. `/pw party` says who in your party runs the addon.
- The way to the guide's place is now found in game from where you stand, on the same walkable ground the app plans its walks on: around steep ground and water, over bridges, through caves, and by the lifts of Thunder Bluff, the Undercity and the Great Lift. It is found again when you leave it, and shown on the compass, the world map and the minimap. Before, the guide's walk started at the previous step and was only followed when you were near it. "Route found from where you stand" under Path turns it off; `/pw way` says what it is doing. With Shortest Path Forever linked, that addon still leads.
- Skyborne Starter (1-13): Vulgara's Head now warns that Vulgara is an elite who may need a group, and that the quest can be skipped if it is too hard.
- Stranglethorn Vale (46-47): the guide no longer asks for the Booty Bay flight path after it has already had you fly there, because you already know it.
- Tauren Starter (1-13): the Palemane Tanner step now points its marker at the Palemane camp south of the Winterhoof well (51.5, 73.5).
- Riverglades is now one guide, Riverglades (40-43), instead of two visits (40-41 and 44-45): the whole zone in one stay after the Badlands. The hardest fights (the Twilight's Shroud elites, the last two of the Bloodmaster's Ring) come last, and their steps say they can be skipped.
- Around the new Riverglades guide: I Know a Guy is handed in at Booty Bay in Stranglethorn Vale & Swamp of Sorrows (41-43), Shipping and Handling at Steamwheedle Port in Tanaris (43-43), and the Lost Shipping Crate is picked up in Desolace (34-36). Overseas Delivery is no longer taken in Tanaris (44-44), which now leads straight to Feralas (45-46).
- Riverglades (40-43): Step One: Rock is now taken from Hamur after Jom-jom's Escape, when he offers it, instead of on the first visit to Bolder'ok, when he does not.
- On the step that takes The Ravaged Caravan from Morin Cloudstalker, the world map draws the road he walks as a line, for as long as that step is the one to do.
- Players' shared quest stats whose seal has the top bit set (about half of them) are no longer dropped with "integer overflow attempting to store".
- WoW Forever: the merchant's automatic purchase of food, water and ammo works again, instead of raising an error at every merchant.
- With a UI suite's look (EllesmereUI, ElvUI), the guide's texts that change size are drawn at the right size again: the party line shrinks to fit, and the "mobs on the way" rows and the level marks of the next steps are small as intended.
- You can choose the addon's font: "Addon font" under Display, after the addon's colors. The list is every font your other addons share (through LibSharedMedia, as most addons with a font choice do), and the change shows at once in the guide, the quest panel, the toolstrip, the compass and the leaderboard. Without such an addon, the game's four fonts are offered.
- The toolstrip can be laid out as a list, and from either side, so long names no longer push it off the screen. Five new settings under Toolstrip:
  - "Toolstrip layout": Row (as before: the buttons side by side, a short name under each icon) or List (one button a line, its whole name beside its icon).
  - "Toolstrip side": Left (the icons at the left edge, the names running to the right) or Right (the icons at the right edge, the names running to the left and ending at the icon). The strip is then held over the guide by that corner.
  - "Toolstrip icon size": from 12 to 48 pixels, one pixel at a time.
  - "Toolstrip name length": how many characters of each name are kept, from 0 (no names, the icons alone) to 40.
  - "Toolstrip text size": the size of the names and of the objective progress, from 8 to 20.
- The toolstrip shows the key each button is bound to over its icon, and how far the objective is after the name, such as "Highland Strider (3/10)", kept up to date as you kill and loot, in a fight too. Each can be turned off under Toolstrip: "Key on the toolstrip icons" and "Objective progress on the toolstrip".

- WoW Forever: each character has its own guide again. The characters of one account were kept as a single one (the game gives them the same name, "Weirdman" for both "Weirdman Dan" and "Weirdman Blueback"), so one character opened on another's guide at its step, and they shared their quest scores, bank notes and profile. Each is now told apart by its own number in the game.
  - What was kept so far goes to the character it was last used by (its class and race). Your other characters start on their own: the guide for their level, no scores yet.
- WoW Forever: the leaderboard takes your friends' records. Every record was refused, because a record is sealed with its character's name and the two sides did not name the character the same way (its first word alone on its own game, its whole name on the others'). Records refused so far are asked for again at your next login.

- The built-in guides show the walk to each step on the map and the compass follows its turns, as in the guides made in the app.

- On the flight master's map, a green arrow bobs over the destination the guide's step says to fly to (setting "Arrow on the flight's destination"). With "Take the step's flight automatically" on, the flight is still taken as the map opens: the arrow shows when that is off, or with Shift held to choose by hand. A destination you cannot fly to from there gets no arrow, and the chat says so.
- The toolstrip shows the quest item to use for more quests. It only knew the item the game itself names for a quest, which the game does for some quests only, and on WoW Forever it could not find the quest in the log at all. It now also offers the item the quest hands out when you take it, when you carry it and it can be used.

- A Feedback button: the white speech bubble under the guide, left of the leaderboard's crown (or `/pw feedback`). It asks "What went wrong?" and makes a report of your answer and of the game at that moment, so a guide's mistake can be found without questions.
  - The window shows what is sent with your words: your level, class and race, where you stand, the guide and its step, your quest log with its progress, the addon's and the game's versions. No character or account name is included.
  - With the Pathwright Updater running on your computer, "Reload and send" sends it: the game reloads, the updater picks the report up and opens the issue, and the addon tells you its address at your next login.
  - Without it, the report shows selected: copy it and paste it in a message to @Pathwright on Discord.

- The leaderboard scores quests by new rules. The scores you already have stay in your total as they are; the new rules apply to the quests you hand in from this version on.
  - Which quests count: those with something to count (kills, items, objects to use) and escorts. Deliveries, talks, breadcrumbs and "explore this place" quests score nothing. A quest scores once per character, when you hand it in.
  - Score = (base + speed + luck − deaths) × difficulty, never below 0.
    - Base: 40 + 1 for each kill or item the quest asks.
    - Speed: 60 × par ÷ your time, at most 150. Par is 20 seconds a kill and 15 seconds any other objective.
    - Luck: −40 to +60, the kills your drops took against the kills they take on average. The average comes from the other players' records of the same quest, and from the game data until they hold 20 kills. The guide in use no longer changes any score.
    - Deaths: −15 each, on one quest only: the one whose mob you were fighting, else an escort under way, else the quest you last made progress on nearby.
    - Difficulty: the quest's color for your level when its objectives complete. Red ×1.5, orange ×1.25, yellow ×1, green ×0.75, gray ×0.5.
  - Time: a quest's clock starts with the fight of its first kill, for an item quest the first kill of a mob that drops the item, not the first drop. It stops when the objectives complete; the walk to hand it in is not timed. When you do several quests in one place, the time before each kill goes to that kill's quest.
  - Bought items: a unit you looted yourself counts in full. A unit you bought, traded or got by mail counts for half the base when the item also drops in the world, and brings no speed or luck (buy 9 of 10 and a tenth of the speed and luck points is left). An item nothing drops (crafted, sold by a vendor) scores as before. What you loot before taking a quest counts as looted.
  - Escorts: a flat 100 × difficulty, less 15 for each death and each failed attempt.
  - Abandoning a quest and taking it again no longer starts it over: the time, kills and deaths of every attempt add up.
  - Your total is kept forever (the limit of 2000 quests is gone).
- A new leaderboard window (/pw board or the crown under the guide).
  - Two tabs, Friends and Guild. Each player's row shows their class color, total, quests, average, and a bar of what their average quest is made of: base, speed, luck, and what deaths or bad luck cost.
  - Beside the list, the detail of one player: the parts of their average quest, the colors of their quests, and their latest quests with time, luck and points. It opens on you; click a player to see theirs.
  - Drag the corner at the bottom right to make the window taller (more players) or wider, and the line between the list and the detail to give one more room than the other. The mouse wheel scrolls the list and the quests.
  - Scores from before the new rules show as a gray part of the bars, since what they were made of is not known.
- The leaderboard is shared with your guild as well as your friends and your party (setting "Share my scores with my friends and guild").
- Keeping scores honest: what is shared is each quest's facts (kills, drops, time, deaths, levels), and every player's addon works the score out itself.
  - The first record a player sends for a quest stays; a different one for the same quest is refused and the player's name turns red on the board.
  - A record that cannot be (30 kills in 2 seconds) is refused.
  - Each record is sealed with its facts and its character's name: edited by hand in the saved file, it no longer matches and is left out.
  - This stops edited and impossible records. It cannot stop someone who writes code to fake records from the start: only the game server knows what really happened.

- WoW Forever: the sword buttons (a mob to kill) target the nearest mob of their name that no other player has tagged, and are never disabled. Out of combat, just before it fires, a press decides from your target and the mob nameplates on screen:
  - Your target is already an untagged mob of that name: it stays your target and gets the skull and the Attack ping. To pick the mob yourself, click it, then press the sword.
  - The nearest mob of that name is untagged: the press targets it by name, with the skull and the ping.
  - The nearest one is tagged by another player: the press targets it by name, then Tabs once (`/targetenemy`) to the next nearest enemy.
  - The skull and the ping only go on when Pathwright is sure the press ends on an untagged mob of that name. Otherwise you get the target alone, so a tagged or wrong mob is never marked or pinged.
  - With "Aim at a mob no other player has tagged" off, tagged mobs count as any other.
- Why it works this way: what WoW Forever lets an addon do.
  - A button can only target a mob by its name, and the game then takes the nearest one of that name. Pressing again doesn't move on to the next: it stays on the nearest.
  - The game refuses to target a mob through its nameplate (`/target nameplate1`, `[@nameplate1]`), so Pathwright can see the right mob but cannot name that one mob to the game.
  - A button cannot have another button check the target after it is taken: on Forever the hidden checker's `/click` never runs from the sword. The previous version relied on it, which is why tagged mobs were still targeted, marked and pinged.
  - So everything is decided before the press, from the nameplates Pathwright already reads (four times a second): which mobs of that name are tagged, and roughly how far each one is.
- What it cannot know, and what it does then:
  - Distance is coarse: for a hostile mob the game only answers whether it is within about 10 yards, about 28 yards, or the range of one of your attack spells. Two mobs in the same band count as equally near; the press then targets by name without the skull and the ping instead of guessing.
  - Tab follows the game's own order: when another enemy is as near as the untagged mob, Tab may land on it, so there is no skull or ping.
  - Mobs with no nameplate on screen (behind you, out of nameplate range, nameplates off) can't be seen: the press takes the nearest by name.
  - In combat the game locks every button: the sword targets the nearest by name, with the skull and the ping, without these checks.

- The guide pickers group routes into Imported, Default and RestedXP. Each section remembers its name search, level range and character filter while you browse.

- The toolstrip docks above the guide. Enable “Unlock the toolstrip” to drag it by its left edge.
- Smaller toolstrip icons show short names underneath to distinguish targets at a glance.
- WoW Forever: with Shortest Path Forever installed, the compass and the arrow follow the route it plans to the step (the next turn of the walk, the flight master, the dock), even when the step is on another continent; the guide's own walk shows again whenever it is not guiding.

## 0.21.0 (2026-11-16)

- WoW Forever: a click on a quest in the quest panel makes the game track it, as from the game's own tracker, and a click on the step already shown sets the game's waypoint again.
- WoW Forever: the items a quest needs are bought at the merchant, as on Classic and TBC, and the low health alert in combat and the items to keep at login no longer run into errors.

## 0.20.0 (2026-11-13)

- Escort and event quests are never accepted automatically, nor joined when a party member starts them: in a group, everyone has time to turn in the quest before.

## 0.19.0 (2026-11-12)

- Steps show how their quest is taken or their objective done, and a yellow, orange or red mark when a note tells more about the quest; the step's tooltip lists the notes.
- A quest handed in far ahead of the guide no longer marks the merchants, trainers and flight masters before it as visited.

## 0.18.0 (2026-11-10)

- No more blocked-action errors from the quest panel during a fight; its layout catches up afterwards.
- Guides pasted on Windows no longer fail to import on large numbers.

## 0.17.0 (2026-11-09)

- An objective guide done below the level its quests ask says so on the current step until you reach it.
- World map pins and the walk's dots keep their size on a map enlarged by another addon.

## 0.16.0 (2026-11-07)

- WoW Forever: no more "ADDON_ACTION_BLOCKED: SetPassThroughButtons" message when the world map is open during a fight.
- A dungeon's quests show together until each is done, even after leaving it; "Skip the dungeon" leaves the ones not finished aside.
- WoW Forever: the Sleeping Bag XP reminder starts after its reward quest is completed.

## 0.15.0 (2026-11-01)

- Two flights in a row: taking the first no longer counts the next one as done; each is done by its own take-off.
- Group guides: quest XP counts each player's own reward, including its Sleeping Bag bonus.
- WoW Forever: a guide made with the food or Sleeping Bag XP bonus warns when that buff is missing (out of combat, at most every ten minutes).
- Logging in (or reloading) puts the guide back on the step you were on, instead of the first step the game cannot tell is done (GitHub #81).
- The addon's separators are a bullet (•), which every client font has: the dot they used was a missing glyph in Russian (GitHub #78).
- Death skip steps: done once back at the spirit healer.
- A quest that needs a number of other quests done (ten library books) is offered once enough of them are.
- Group guides: each player follows its own profession curve.
- Group guides made for characters the app had no profile of: the addon finds yours by race and class; when several match, choose yours in /pw, Guides ("Player: …").
- The wind guide (a gust of wind towards the step instead of the compass) is gone, with its settings and key binding; the compass stays.
- Objectives done in the same area (mobs next to each other) are shown together in Now, and a level checkpoint between them no longer cuts them apart: it comes after them (GitHub #41).
- Merchant, trainer, flight master and inn steps before the last quest you handed in are done on their own when a guide is loaded or reset, instead of each needing a right click.

## 0.14.0 (2026-10-20)

- The guide's XP bars show a hollow gold box over the XP the current steps give, from where the guide expects you before them to after them.
- In the game's addon list, the Pathwright addons are under Quests, with their own icon, Guide and Data grouped under Profile.
- The full and minimal guides each keep their own layout: moving or resizing the quest panel or the compass in one mode no longer changes the other.
- No mark on the game's XP bar any more, and the game's XP tooltip is back: the guide's own XP bar shows where you should be (GitHub #36).
- A step to sell your loot at a vendor on the way, ticked when the merchant's window opens.
- A kind of step this version does not know yet (a guide from a newer app) is shown and passed on its own.

## 0.13.0 (2026-10-19)

- First version on CurseForge and Wago: the guide made in the Pathwright app, its compass, quest automation and fast loot. Needs Pathwright Profile.
