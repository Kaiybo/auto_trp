# Handoff

## Summary (read this first)

The overnight loop shipped about 130 small PRs (#27 to #157). Most add tests; these change the addon itself:

**Fixes (CHANGELOG lines drafted below, under "Draft CHANGELOG lines"):**
- Custom pronouns "her/hers" read as he/him (#59).
- Named Deathguard quest-givers were left out of the people dealt with (#60).
- The Hall of Explorers, Hall of Champions and Valor's Rest counted as inns (#62).
- /chicken and /train weren't counted as playful emotes (#65).
- Exactly 100 or 1000 read as "more than a hundred" / "well over a thousand" (#72).
- The /atrp intent help line read "add what you're up to to Currently" (#76).
- /atrp log -5 or 0 said "The last -5 writes" and listed nothing; log 1.5 said "1 writes" (#182).
- "Given to others" said "1 raised, all of them strangers" for a single stranger (#210).
- Creature names in the plural: "Bloodscalp Shamen", "Gnoll Chieves", "Raptor Matriarches" (#213).
- With they/them, glances read "They rais an eyebrow", "They los the thread" (#215).
- Shortened text (an intent, a quoted goal or diary line) could split an accented letter, or run 3 characters over its
  limit (#183, #184).
- A lone "|" in your own text (intent, diary, goal) could garble what followed it on the profile (#186).
- A quoted diary line or goal that already had quote marks showed them doubled (#191).
- Damaged saved data, character and account, no longer stops the profile being written (#103, #104, #109, #118).
- An odd value from the game clock, the level, or the faction and skill counts no longer breaks anything (#111, #112).
- 32 statistic switches in the settings had no hover tip; all now do, each checked against the code (#149 to #153).
- The README's field list for /atrp claim and release named `statistics`, which isn't a field; /atrp help left out
  age, eyes, height and build (#146).
- The README's field table had no row for Open to walk-ups (#145).

**This session (Volatella/auto_trp, PRs #205 to #247):**
- Wording fixes: "1 raised, all of them strangers" (#210); plurals such as "Shamen", "Chieves", "Heros", "Knifes", "Smallfishes" (#213, #214); "They rais an eyebrow" for they/them (#215); "Leading three others." with no subject (#216); "a Alliance fighter" (#218); a second full stop after a quote ending in ! or ? (#219); Currently past its 200-letter cap with a long intent (#224, #225).
- Language pass: coin looted (#228), crafting and gathering (#229), duels and auction sales (#230), reputation and skill-ups (#231), everything received or made (#232) and your emote count (#233) now work on any client, read from the game's own format strings (U.IsMsg, U.MatchMsg, U.Standing in Core). Spells, battleground lines and which emote it was still need English: the README's Language section says so, and "Open: spells" proposes a fix.
- Tests: Kin (#206-#209), span wording (#212), glance verb agreement (#217), the text scan now reads glances and coloured text (#220, #221), Currently over every known subzone (#225), a guard against English-only message checks (#232).
- Checked against Classic Era's published lists (Ketho/BlizzardInterfaceResources classic_era: GlobalStrings for seven clients, GlobalAPI, Events; read as text, never executed): Russian, French and Korean grammar codes broke message matching (#240); every game string exists (#241); coin parsing holds on seven clients (#242); C_PvP, C_Item (#244) and C_CombatLog (#246) are preferred where the old globals aren't native; LEARNED_SPELL_IN_TAB is gone in Classic Era, so learning a spell went unnoticed (#245). C_SpellBook.IsSpellKnown now stands in for IsPlayerSpell (#248). GetTalentTabInfo falls back to C_SpecializationInfo.GetSpecializationInfo, as Blizzard's Classic Era talent window does (#254).
- README's Language section now says what needs English (spells, battleground lines, which emote, inns, festival signs, mounts) (#234, #235, #238, #239). Open items added: spells on non-English clients, festival dates (#243).
- The language pass's format names and their wordings were then checked against the real Classic Era GlobalStrings for enUS, deDE, frFR, esES, ruRU, koKR and zhCN (#240): all exist, and all 84 are read back. Still worth one look on a non-English client.

**Since then (#259 to #305):**
- Wording fixes: gear, food and creature names already in the plural ("Linen Bootses", "Boar Ribses", "Bloodsail Buccaneerses") (#260, #261, #279); a or an by the sound in one shared U.An/U.Article, acronyms by their letters ("a Unicorn Horn", "an hour", "an RPG") (#262, #280, #305); a gap before a full stop (#266); the rogue habit "wondering what she carry" (#275); beliefs and story titles that agree with a plural topic ("thinks humans are wrong", "until the axes of Ashenvale are settled") via Compose.Stance (#276, #278, #281); a guild rank's acronym kept ("GM") (#287); the journal's "..., and and that was the end of..." (#293); /atrp names' "Princess Must Die!." (#303).
- Other game languages: words the game gives in its own language no longer land in English prose: a pet's kind, crafts, skills, an enemy's race and class (#283-#286); raid and dungeon quest tags read by id (#288); creature kinds documented as English-only, with an Open note (#282). A German-client guard test checks it (#289).
- Tests: one output scan reads everything Compose, the journal, Runs, Keepsakes, Mood and every record module return, plus chat lines and window texts, for a/an, agreement, plurals, leftover tags, spacing, stops, capitals and repeats (#263-#274, #291, #293, #294, #303, #304); every word-list line is checked too, and no W.SAY wording goes unused (#292). The profile is also built under 20 seeds, each pronoun set, every class and race, four levels and wealth bands, every mood and every third hour across 12 lands (#296-#302), with each distinct text scanned once so the run stays ~10s (#294).

**Check in game (I couldn't verify these game texts here):**
- Undercity's generic guards are really named "Deathguard Elite" (#60).
- No real inn is named only "...Hall" or "...Rest" (#62).
- /chicken and /train produce "With arms flapping, you strut around..." and "You let off a train whistle..." (#65).
- TRP3 cuts no field short (checked in its source). Its "profile is large" warning should stay quiet (a full profile is
  about half its threshold at ChatThrottleLib's rate of 800); a glance in game would confirm it. See the list below.
- The new statistic tips read well in the settings window; three use made-up examples in the right format
  (Herbalism 120, Honored with Stormwind, The Deadmines, all 6 masters).

**Needs a decision (see "Open" below):**
- Deeper damaged-data robustness: ~39 remaining cases two or three levels inside saved records.
- Whether to prune per-profile records for profiles deleted in TRP3.
- Whether to honour pronoun sets beyond she, he and they (now read as they).

**Tooling:** tools/check.sh (syntax, stray globals, TOC, help/README, one version, and now library calls, escapes and
patterns WoW's Lua 5.1 lacks, and stray print()), run by checks.yml and before a release. The version was never bumped,
so nothing was released: the latest release is still v0.25.0. Note on the tests: until #202, a smoke test's "/atrp all off" left the three sources and most options switched off for every test after it (about the last fifth of tests/run.lua), so those ran without RPG Dialogue, Social Diary or Chronicle data. Fixed; everything still passes with them on, and a guard now fails if any test leaves a setting changed. Every checks run on main tonight passed (the last 400
runs on main have no failure).

Autonomous build loop notes. Each item: build, `tools/check.sh`, `lua5.1 tests/run.lua`, ship.

## Draft CHANGELOG lines for the next release (paste under the new version's heading)

- **Fixes.**
  - Custom pronouns *her/hers* were read as he/him.
  - Named Deathguard quest-givers in Undercity were left out of the people you've dealt with.
  - The Hall of Explorers, the Hall of Champions and Valor's Rest counted as inns.
  - */chicken* and */train* weren't counted as playful emotes.
  - Exactly 100 or 1,000 read as *"more than a hundred"* or *"well over a thousand"*.
  - Damaged saved data, for the character or the account, no longer stops the profile being written; nor does an odd
    value from the game's clock, your level, or the faction and skill counts.
  - `/atrp log` with a count below 1 lists the last five writes, instead of saying *"The last -5 writes"* and listing none.
  - Text Auto TRP shortens (your intent, a quoted goal or diary line) keeps to its length and no longer breaks an accented letter in two.
  - A quoted diary line or goal that already had quote marks no longer shows them doubled, and a lone "|" in your own
    text no longer garbles what follows it. Shortened text no longer leaves a comma hanging before the dots.
  - The *Given to others* statistic no longer says *"1 raised, all of them strangers"*; one stranger is *"a stranger"*.
  - Creature and item names in the plural: *Shamans*, *Humans*, *Chiefs*, *Matriarchs*, *Tauren* and *Raptor Flesh*, no longer *"Shamen"*, *"Humen"*, *"Chieves"*, *"Matriarches"*, *"Taurens"* or *"Fleshes"*; likewise *Heroes*, *Knives*, *Feet*, *Succubi*, and fish such as *Smallfish* and *Trout* stay as they are.
  - With they/them pronouns, a glance no longer reads *"They rais an eyebrow"* or *"They los the thread"*.
  - The glance for leading a group says who's leading (*"Mira is leading three others"*), as its other lines already did.
  - A Horde character's Personality no longer reads *"Doesn't let a Alliance fighter pass unchallenged"*.
  - A quoted quest title or line that ends in *!*, *?* or a full stop no longer gets a second full stop after its closing quote (*"Princess Must Die!".*).
  - *Currently* keeps to its length with a long `/atrp intent` (the intent is shortened to fit when nothing else can go).
  - Coin looted from creatures is counted on every game language, not only English.
  - Learning a new spell is noticed again on Classic Era (its game event was renamed), for your mood and your trade's specialisation.
  - On Classic Era, a job handed in is known by name again, and names earned from jobs done before Auto TRP was installed are found (the game's calls for both changed).
  - On Classic Era, your talent trees are read (*Holy, 31 points*), through the game's newer call.
  - Things you make and what you gather or fish are counted on every game language, not only English.
  - Duels and auction sales are counted on every game language, not only English.
  - New standings, reputation changes and skill-ups are noticed on every game language. Reputation gains and losses now move your mood in English too (the game's line wasn't recognised before).
  - Rare finds, loot in a dungeon run, festival items and picked pockets are noticed on every game language, not only English.
  - Your emotes are counted on every game language (which emote it was still moves your mood only in English; the README says so).
  - Gear already named in the plural keeps its name in the journal and the profile: *"mostly Linen Boots"*, not *"Linen Bootses"*; likewise *Boar Ribs*, *Lion Chops* and *Boiled Clams*.
  - Creature names already in the plural keep their name too: *"Bloodsail Buccaneers"*, not *"Bloodsail Buccaneerses"*.
  - On a game language other than English, a pet is called a beast or a demon rather than by a word in that language (*"Claw the katze"*).
  - Likewise a craft in another game language is no longer written into the profile (*"30 alchemie"*, *"busy at kochkunst"*); Recipes known shows the count.
  - On other game languages, meeting an enemy reads *"face to face with an enemy night elf"*, and the journal no longer names a skill in that language.
  - A guild rank such as *GM* or *PvP Lead* keeps its capitals (*"holds the rank of GM"*, not *"gm"*).
  - The journal no longer writes *"..., and and that was the end of..."* when a story chain ends.
  - `/atrp names` no longer puts a full stop after a quest that ends in *!* (*"finish Princess Must Die!."*).
  - On other game languages, raid and dungeon quests are known as such again (the quest tag's id decides, not its translated name).
  - *"a"* or *"an"* goes by the sound: *a Unicorn Horn*, *a one-handed sword*, *an hour*, *an Honorable...*, and an item name in colour counts by its first letter, not its colour code.
  - Text ending in a space (an intent kept from an older version, say) no longer leaves a gap before its full stop.
  - A rogue's habit line no longer reads *"wondering what she carry"*; it's the stranger's pockets now.
  - Beliefs about a people read right: *"thinks humans are wrong"*, *"feels the Forsaken were abandoned"*, *"feels the night elves abandoned their own"* (were *"is"*, *"was"*, *"its own"*).
  - *Unfinished Business* agrees with a story's title: *"until the axes of Ashenvale are settled"*.
- **Settings and help.** Every statistic's switch now explains itself on hover (32 had no tip). `/atrp help` lists
  age, eyes, height and build among the fields; the README no longer offers `statistics` as a field for
  `/atrp claim` and `/atrp release`, and its field table has a row for *Open to walk-ups*.
- The intent help line reads *"add your plans to Currently for two hours"*.

## Done
- Test: the text scan's leftovers check also flags a raw "nan" or "inf" in anything written (a NaN or infinity reaching U.Number would print so); none in the 7257 values of the run, word lists, settings or README. Self-test plants "-nan days" and "inf times".
- Investigated emotes by token: Classic Era has C_ChatInfo.PerformEmote, not DoEmote; the token names and the slash path couldn't be confirmed offline, so the plan is written up under "Open: festival dates" (emotes paragraph) with the one in-game /dump that would settle it.
- Audit: argument orders and field names of the Classic Era calls the addon reads positionally or by field, against Blizzard's generated docs; all match (see Audits).
- Confirmed from Classic Era's generated API documentation (Gethe/wow-ui-source classic_era, Blizzard_APIDocumentationGenerated, read as text): C_QuestLog.GetQuestInfo(questID) returns the title (#249), and C_SpecializationInfo.GetSpecializationInfo takes the talent group as its 6th argument and returns pointsSpent 7th (#254). Both caveats lifted.
- Fix: GetTalentTabInfo isn't in Classic Era's API list, and Blizzard's own Classic Era talent window (Gethe/wow-ui-source, classic_era, Blizzard_TalentUI/Classic, read as text) reads each tab with C_SpecializationInfo.GetSpecializationInfo(i, inspect, pet, nil, nil, group) as (_, name, _, icon, _, _, pointsSpent, ...). Style.Talents now falls back to that for the active group, so the talent statistic ("Holy, 31 points") and the fighting style built on it work there. Test: with only C_SpecializationInfo, a priest's trees read Holy 5/31/0; fails on the old code.
- Test guard: tests/classic_era_events.txt holds Classic Era's 1483 event names (from Ketho/BlizzardInterfaceResources, copied as data) and a test checks every event the addon registers (349: ns.On, ns.OnUnit, RegisterEvent, and the lists registered in loops) is among them; LEARNED_SPELL_IN_TAB is allowed as the old name kept beside LEARNED_SPELL_IN_SKILL_LINE. Would have caught #245. Checked to fail on a planted unknown event. Refresh the file from that repository if Classic Era adds events the addon wants.
- Audit: the settings window's templates and backdrops against Classic Era; all fine (see Audits).
- HANDOFF: "Next ideas" rewritten with what's left after this session (in-game checks, decisions, the resource used for the Classic Era checks).
- Audit: finished the Classic Era API sweep; every remaining namespaced call has a native fallback (see Audits).
- Fix: Classic Era's API list has neither C_QuestLog.GetTitleForQuestID nor GetAllCompletedQuestIDs, which the addon used for a quest's title by ID (Journal, Deeds, Goals, Renown, Seasons, Work: e.g. the job named when QUEST_TURNED_IN gives only an ID) and for the backfill of name-earning jobs done before Auto TRP was installed (Deeds.Backfill, which did nothing at all there). New U.QuestTitle (GetTitleForQuestID, else Classic Era's C_QuestLog.GetQuestInfo) and U.CompletedQuestIDs (GetAllCompletedQuestIDs, else the keys of GetQuestsCompleted()) in Core; every caller uses them. Test: with only Classic Era's calls a title comes back by ID and the backfill finds Princess Must Die!; fails on the old code. Confirmed since (#255): Classic Era's generated API documentation gives C_QuestLog.GetQuestInfo(questID) -> title.
- Fix: Classic Era's API list has C_SpellBook.IsSpellKnown but neither IsPlayerSpell nor IsSpellKnown. New U.SpellKnownFn() prefers it, then the old names; used by Goals (the next class quest), Trade (trade specialisations) and World (only your own casts counted). Test: with only C_SpellBook a warlock's next class quest still follows the spells known (fails on the old code). GetTalentTabInfo (Style's talent points) is still unplaced: the list has GetNumTalentTabs but no tab-info call, so worth a look in game.
- HANDOFF: summary at the top brought up to #247.
- Fix: Classic Era's API list has C_CombatLog.GetCurrentEventInfo but not the old global CombatLogGetCurrentEventInfo, which eleven places in ten files read (kills, deaths, racials, war, fighting style, runs, trade, calling). It likely survives as a shim, but if a client drops it all of those go quiet at once. New U.CombatLogFn() in Core returns the namespaced call or the old global, looked up at each call; every reader uses it. Test: with only C_CombatLog present a kill still reaches Kin's old enemies (fails on the old code), and no file but Core names the old global.
- Fix: checked every event the addon registers (108 by name, 52 in loops) against Classic Era's event list (Ketho/BlizzardInterfaceResources, read as text). All exist but LEARNED_SPELL_IN_TAB, which Classic Era replaced with LEARNED_SPELL_IN_SKILL_LINE. ns.On registers under pcall, so nothing errored, but learning a spell never reached Mood.Learned and Trade never re-read the trade specialisations. Both now listen to either event (no client has both). Test: Classic Era's event reaches Mood.Learned; fails on the old code.
- Fix: checked every game function the addon calls against Classic Era's API list (Ketho/BlizzardInterfaceResources classic_era GlobalAPI.lua, read as text). GetZonePVPInfo, GetItemCount and GetItemInfo aren't native there (C_PvP.GetZonePVPInfo, C_Item.GetItemCount/GetItemInfo are); they may live on as deprecated shims, but a client without them would lose silently: the contested-zone state (World, War), the Shaman's ankh count (Calling) and the quest-reward pick (Work). Each now prefers the namespaced call, the old name kept as fallback (as Goals, Life, Pack, Trade and World already did elsewhere). Test: with only C_PvP present the snapshot still knows a contested zone; fails on the old code. Not changed, worth a look in game: GetTalentTabInfo (Style's talent points) and IsPlayerSpell/IsSpellKnown (Goals, Trade, World) aren't in the list either and have no clear namespaced twin; C_Calendar is there (see Open: festival dates).
- Notes: festival windows are fixed dates (the Lunar Festival moves each year; Brewfest and the Day of the Dead may not be in Classic Era); written up under "Open: festival dates" for a check in game. Also confirmed emote texts aren't in GlobalStrings.
- Test: coin looted (#228) checked with the game's real money formats for seven clients (GOLD/SILVER/COPPER_AMOUNT and YOU_LOOT_MONEY, Classic Era, copied as text), ruRU's plural forms both first and last ("медная монета" ... "медных монет" share "медн"), zhCN with no space ("2金币"): all 14 read 2 gold 3 silver 15 copper. Fails when ParseMoney falls back to English only.
- Audit and tidy: every other game string the addon reads exists in Classic Era (ERR_AUCTION_STARTED, ERR_INV_FULL, ERR_LEARN_RECIPE_S, ERR_LEARN_SPELL_S, ERR_QUEST_FAILED_S, DRUNK_MESSAGE_SELF1-4). Three call sites with their own pattern helpers (Mood and Work's failed jobs, Trade's learned recipes and spells) now go through U.MatchMsg, English as fallback; their formats join the real-format fixture (105 cases over seven clients, all read back). Not a player-facing fix: those formats use no grammar codes, so the old helpers already worked in game (the new failed-job test fails on the old Work code only because the harness cached the English pattern first).
- Fix and test (#240): checked the language pass against the game's real Classic Era GlobalStrings (copied as text from Ketho/BlizzardInterfaceResources for seven clients; not executed). Every name exists. Three grammar codes broke matching: Russian case forms |3-6(%s) (reputation, skill-ups, duels never matched on ruRU), French |2 ("de"/"d'", reputation on frFR), and Korean particles |1이;가; (an empty capture before them: crafting, duels, auction sales on koKR). U.MatchMsg/U.IsMsg now resolve |3 to the word and expand |1 and |2 into each alternative. The real formats are now a fixture in tests/run.lua: all 84 (12 formats x 7 clients) are read back with their arguments in order; 14 failed before. Also found: Classic's English reputation line is "Your %s reputation has increased by %d.", so the old English pattern ("Reputation with ... increased") never matched; since #231 reputation changes move the mood in English too.
- Docs (my own, #238): the README said inns are found by *Inn* or *Tavern*; World's INN_WORDS also has Lodge, Barracks, Hostel and Brewery. Now "a word such as Inn, Tavern, Lodge or Hostel".
- Docs: three more English-name lookups found and named in the README's Language section: inns (World.IsInn, INN_WORDS on the subzone name: the Inns statistic and the inn lines), festival signs (Seasons.Sign: buffs, quests, items; festivals still known by the calendar) and mount kinds (World.Mount on aura names; falls back to class or race). Not fixable from the client's format strings; inns could perhaps use IsResting() with an innkeeper nearby, left for a decision.
- Test: the English-only message guard (#232) now scans every Lua file of the addon (38) for a message read by "^You ..."/"^Your ..." without U.IsMsg/U.MatchMsg, not seven named files. Allowed: the English fallback after a localised match, and the five emote handlers the README names as English-only (listed in the test). Checked to fail on a planted line in War.lua.
- HANDOFF: the summary at the top now covers this session (#205-#236); README's Language note also names emotes aimed at you, most-used emotes and poses as English-only.
- Docs: battleground deeds (War.OnBGSystem: flags, bases assaulted/defended, graveyards, returns) are read from the battleground's own English lines, which the client has no format string for, so they can't be localised the way steps 1-5 were. The README's Language section now says so; battles fought and won (from GetBattlefieldWinner) count in any language.
- Docs: the README's Language section said everything but a few named places works in any language; spells are looked up by English name in six modules (Calling, Kin, Self, Mood, Trade, World), so the calling, racial gifts and the like count nothing on other clients. The README now says so, and lists what does work (the game's own messages, after steps 1-5). A fix is proposed under Open: spells.
- Fix (language pass, step 5): Self counted your own emotes only when the text started "You " (English), so on other languages the emote count, social hours and the Habits statistic's emotes stayed at nothing. It now also takes an emote sent by you (sender is the player), as Mood already did. Which emote it was is still read in English; the README's Language section now says so. Test: a German emote by you counts, one aimed at you by someone else doesn't; fails on the old code.
- Fix (language pass, step 4): every "You receive..." and "You create..." check (Journal's rare loot, Mood's loot and crafting moods, Delves' run loot, Seasons' festival items, Calling's picked pockets) now goes through shared lists in Core (U.RECEIVED, U.LOOTED, U.CREATED) and U.IsMsg. Test: German loot and pushed-item lines reach the journal, and a check over the addon's files fails if any handler reads "You receive", "You create", "You are now" or "Your skill in" in English only. Fails on the old code.
- Fix (language pass, step 3): reputation (FACTION_STANDING_CHANGED, _INCREASED, _DECREASED in Mood and Journal) and skill-ups (SKILL_RANK_UP in Journal) are read in any language. New U.Standing maps the client's standing word (FACTION_STANDING_LABEL1..8 and _FEMALE) back to the English key the addon uses, so a German "Wohlwollend" counts as Honored (pride, the honours History tells, the journal). Test: German lines, standing and faction swapped; fails on the old code. Note: the journal holds at most J.MAX_EVENTS (150) a day, and the test run fills it, so the test sets the day aside.
- Fix (language pass, step 2): duels (DUEL_WINNER_KNOCKOUT, DUEL_WINNER_RETREAT) and auction sales (ERR_AUCTION_SOLD_S, whose hand-built pattern also escaped nothing) are read in any language. New U.MatchMsg returns a format's arguments in their own order, since a language may swap them ("%2$s wurde von %1$s ... besiegt"); a capture at the very end takes the rest. Test: German duel lines with swapped names (won, fled, someone else's) and a German sale; fails on the old code.
- Fix (step 1 of a language pass): many game messages are read by their English words, so on other clients they fail quietly, against the README's "everything else works the same". New U.IsMsg(msg, globals, english) knows a message by the game's own format strings (LOOT_ITEM_SELF and the like: %s/%1$s any text, %d a number, |1..;..; and |4..; grammar codes anything), English as fallback. Now used for crafting ("You create": Trade's things made, Life's made) and gathering/fishing loot ("You receive loot"). Test: German, French-style, positional and Korean-style formats, and a German craft message reaching Trade.Made; fails on the old Trade code. Steps 2-4 then did duels and auction sales, reputation and skill-ups, and everything received or made (see below). Still read in English: which emote it was (Self's prayers and playful ones, Mood's W.EMOTES), now said in the README's Language section; and Seasons' Darkmoon text. Telling emotes apart in any language would mean hooking DoEmote's token (e.g. "CHICKEN") instead of the text: a design change, left for a decision. Global names and the German/French wordings are from memory: worth a look on a non-English client.
- Fix: coin looted (Life.ParseMoney, from CHAT_MSG_MONEY) was read only in English ("Gold", "Silver", "Copper"), so on deDE only the gold counted and on frFR, ruRU and the rest none did, though the README says everything but the named places works in any language. It now builds its patterns from the game's own GOLD_AMOUNT, SILVER_AMOUNT and COPPER_AMOUNT (ruRU's |4 plural forms by their shared start), English kept as the fallback. Test: enUS, deDE, frFR and ruRU strings; fails on the old code. Worth a check on a non-English client; the ruRU format strings are from memory.
- Audit: repeated list items and big numbers without commas across everything written; none (see Audits).
- HANDOFF: the Draft CHANGELOG lines grouped: every fix (the ten added this session and the three from #182-#191) now sits under **Fixes.**, then Settings and help, then the help-line wording, so the block pastes under a version heading as it stands. No wording changed.
- Fix (my own, #224): the intent's shortening left no room for the full stop a sentence gets, so Currently could still reach 201 (Golakka Hot Springs, Brambleblade Ravine). Now one letter is kept spare. The test now covers every zone and every one of the ~340 known subzones with a 120-letter intent (was seven places), and fails on #224's code.
- Fix: Currently could run past its own 200-letter cap (Compose.CURRENTLY_MAX) with a long /atrp intent in a place with a long line: 202 in the Lion's Pride Inn with a 120-letter intent ("learning from a master of the craft in the Lion's Pride Inn"), since even the shortest build kept the whole intent. Now, as a last step, the intent is shortened (U.Truncate, keeping at least 20 letters) to fit. Test: a 120-letter intent in seven places stays within the cap and keeps the intent; fails on the old code. Harmless before (TRP3 cuts nothing), but the cap is the addon's own promise.
- Measured History against the README's "past about 2,300 letters the least gives way": the story itself peaks at 2,639 visible letters in the run (the news, roots and drives are never shed, so it can run a little over), and the statistics record at its foot adds up to 1,674 more. That record is what takes the field to the 4,660 characters noted under Open (with colour markup). README now says the statistics come on top of the 2,300.
- Audit: glance titles and texts for a/an, lowercase sentence starts, singular counts and title case; none (see Audits).
- Test gap closed: the run-wide text scan (hooked on TRP.Apply) only read string values, so every glance's title and text (passed as a table) went unscanned. It now reads TI and TX too: 7257 values scanned over the run (was ~4900), all clean. Checked to fail on a planted " ." in glance text.
- Test: the text scan now also reads coloured text with its {col:...}/{/col} tags stripped, since a tag can sit between a slip's two halves (how #219's '"Die!"{/col}.' went unseen). 659 coloured values in the run (physical, history, bearing) pass. Self-test plants two coloured slips and catches both. Note: the run itself never writes a quote ending in "!", so the run-wide scan alone wouldn't have caught #219; its wiring test does.
- Fix: a quoted title or line that ends its own sentence got a second full stop after the closing quote ("Has taken on a job worth finishing: "Princess Must Die!".", also in the README's example). UI's values() now drops a full stop straight after a quote ending in . ! or ?, with or without its colour (UI.EndQuote), for every field and glance text. The text scan also flags "!."/"?." and '.".' now (word lists and README pass). Tests: the helper, and the wiring (a sheet holding such text reaches TRP.Apply without the stop; fails with the tidy removed). Found by adding the pattern to the scan; the run's own values never showed it because the quote colour sits between the quote and the stop.
- Fix: a Horde character who hunts the other side in contested lands could read "Doesn't let a Alliance fighter pass unchallenged" (Personality, WAR.HABIT.hunter). Now "any {enemy} fighter". Test fills every war line with each side and checks a/an; a probe over every value written in the run for "a" before a vowel or "an" before a consonant found nothing else (only "an hour" and the boss Jammal'an). Test fails on the old line.
- Test: every glance line gathered in the run (4599 cases across she/he/they), as a later sentence, never reads "They is", "They has", "She are" or "He have". All passed. Checked to fail on a planted "is" for they before a description. It can't catch faults in verb-table entries no glance opens with (planted is->are and has->have removals went unnoticed, since no glance starts with "Is" or "Has").
- Fix: the Company glance for leading a group read "Leading three others." and "Showing three others the way." with no one doing it, while its other lines read "Mira is setting the pace...". GlanceShape didn't know "leading" or "showing"; both are now in GLANCE_WORDS.adjective. A probe over every glance line the test run gathers found no other opening it can't place (besides a pet's name, handled by world.pet). Test fails on the old code.
- Fix: for a character with they/them pronouns, a glance's later sentence turned its opening verb into "They rais an eyebrow", "They gaz", "They los the thread", "They paus" (any verb in -ses or -zes lost its -es). Now only -sses/-shes/-ches/-xes/-zzes/-oes drop -es; the rest drop -s. Test fails on the old code. (Followed up: the "Closes"/"Chooses"/"Blesses"/"Fishes" lines are Personality habits, not glances, so they never reach GlanceShape.)
- Fix: more plurals from Compose.Plural: Hero, Knife, Foot, Succubus, and fish names (Smallfish, Trout, Salmon, Cod) read "Heros", "Knifes", "Foots", "Succubuses", "Smallfishes", "Trouts". Now Heroes, Knives, Feet, Succubi, and fish unchanged; a table of irregulars (feet, teeth, mice, geese, oxen, children...) and -ife to -ives. Found by pluralising the last word of every name in the data files. Test fails on the old code.
- Fix: Compose.Plural (used for the Slain statistic's most-killed creature, History's "killed more X than any other creature", loot counts and crafts) made "Bloodscalp Shamen", "Humen", "Gnoll Chieves", "Raptor Matriarches", "Grimtotem Taurens" and "Raptor Fleshes". Those now read Shamans, Humans, Chiefs, Matriarchs, Tauren, Flesh; Footmen, Wolves, Elves, Harpies, Witches and Dwarves still change. Test fails on the old code. Worth a glance in game at a statistic naming a Shaman mob.
- Test: spans in words at their singular edges (Seasons.Span, Seasons.Hours, Keepsakes.Days): "an hour", "a day", "two weeks", "two months", "a year", never "one hours"/"one days". Audited every other number-before-plural in the addon (Compose daysWords, Kin.Days/Span, Company spans, Runs ago, Mood reasons): each has a guard before a count of one. Checked to fail on planted removals of "an hour" and "a day".
- Audit: singular counts beside plural words across the addon's text; none left after #210 (see Audits).
- Fix: the "Given to others" statistic said "1 raised, all of them strangers", "1 Fortitude, all of them on strangers" and "2 raised, 1 of them strangers". One stranger now reads "a stranger" ("1 raised, a stranger", "3 Fortitudes, 1 of them on a stranger"). Test fails on the old code.
- Test: Kin's clock. Time away from the keyboard isn't counted; in a fight the place isn't read again and the time goes to where they were; logging out in the capital and back in days later is no homecoming, leaving and coming back is. Each fault (AFK time counted, homecoming without leaving) was caught only by this test.
- Test: Kin's combat log. A fear, snare, poison or bleed on the player makes Will of the Forsaken, Escape Artist or Stoneform count as mattering for a few seconds; the same on someone else, a buff, a sheep, fire damage or another sub-event doesn't. Kills by the player or their pet count against old enemies; another player's kills and player targets don't. Checked to fail on a planted missing "on the player" check and on counting others' kills.
- Test: Kin.Older, History's long view ("come back to Stormwind City three times...", "made the journey to Redridge Mountains, the Ruins of Lordaeron and Stromgarde Keep", "cut down twenty Blackrock orcs"): the oldest three journeys, home soil left out, a recent place already told as news left out unless known before, enemies from twenty, homecomings from two. Checked to fail on a planted threshold of 19 and on dropping the home-soil filter.
- Test: Kin.Place (new once, again only after an hour away, known-before in the record's first hour, other peoples' places ignored), Kin.Kill (old enemies by kind, first and last kept), Kin.Standing (home city's regard, what it was before a change), Kin.Span and Kin.PlaceName. Checked to fail on a planted one-minute revisit gap and a dropped previous standing.
- The settings guard now covers every option in the settings window (colours, badge, quiet, pause when out of character...), not only fields and sources. It treats an unset option and one set to false as the same, since both mean off: quiet and pauseOOC went from unset to false during the run, which changes nothing.
- Test fix (my own, from #124): the /atrp smoke test ran "all off" and put back only the fields and the on/off switch,
  so the three sources (RPG Dialogue, Social Diary, Chronicle), colours and every other option stayed off for every
  test after it. It now restores every option in the settings window, and the settings guard checks sources too.
- Test: a full round (all 131 events and an update) writes nothing to RPG Dialogue's, Social Diary's or Chronicle's
  saved data. Checked to fail on a planted write (it didn't catch it while the sources were left off, which is how
  the bug above was found).
- Test: after the whole run, the player's original TRP3 profile is exactly as it was before Auto TRP loaded (every field compared, not just Currently), the promise the setup window makes. Checked to fail on a planted change.
- Checked the other direction: the only fields off by default are ooc, ooc_doing (Register.lua) and walkup, and the README and the settings tips say so for all three.
- Fix (my own, from #145): the README's Open to walk-ups row didn't say it's off by default; it is, and now says so. Test: every README row marked "Off by default" (walk-ups, OOC note) and the OOC "what you're doing" switch are off in DEFAULTS.
- The five-second glance at the other addons' counters is now a named constant (UI.PULSE), checked against the README's "every five seconds" like the other timings.
- README timing test extended to what's kept: the mood journal two weeks, the journal 30 days and six weekly look-backs. All matched; the news window (three weeks, 21 days in the code) was also checked by hand.
- Test: the README's timings (Currently at most every 15 seconds, the story within half a minute, the rest every five minutes, a 30-second ticker) match the code's constants; all did.
- Test: /atrp feel lasts an hour and /atrp intent two hours, as the help says; a change to one without the other fails.
- README: "yours are used when set" now says what happens: she/her and he/him are used, any other set reads as they (see Open: pronouns).
- Fix: a diary line, goal or journal sentence that already carried quote marks was quoted again (""Never again.""). U.Unquote strips one pair of outer quotes, straight or curly, before quoting, but not when they belong to two separate quotes ("Yes" and "no").
- Shortened text no longer leaves a comma, dash or colon hanging before the dots ("Selling cloth,..." now reads "Selling cloth...").
- Audit: every piece of text read from another addon (Social Diary names and relationships; Chronicle goals, deaths, bosses, professions and quests; RPG Dialogue diary entries) and the player's /atrp intent goes through U.Plain on the way in, so the colour, link and stray-pipe clean-up covers all of it. From the game itself: item names (gear, bags, keepsakes, quest rewards) come from GetItemInfo, which gives the plain name; the raw links are only used to look an item up, never written out.
- Fix: U.Plain kept a lone "|" from the player's own text (an intent, a diary line, a Chronicle goal), which the game reads as the start of an escape code ("a|cool" turns |c into a colour). A stray pipe is now a space ("a|cool" reads "a cool"); an escaped "||" is kept. Checked that every quoted source is plained before it is shortened, so a cut can't land inside a colour code.
- Audit after the Truncate fix: every other place the addon cuts or recases text (:sub, U.Cap, U.LowerFirst, plurals) only matches a known prefix, trims an ASCII ending, or recases ASCII letters, so none can split an accented letter. No change needed.
- Fix: U.Truncate cut by bytes, so a long accented word with no space (é, ë, an em dash) could be split mid-letter, leaving a broken character before the "..." in a quote or intent. It now cuts on a character boundary. Test fails on the old code.
- Fix: U.Truncate(s, n) cut to n then added "...", so it returned up to n+3 characters (an intent capped at 120 came out at 122). It now keeps the "..." inside the limit. Used for the intent, Chronicle goals (120), a diary quote (280), a journal glance quote (160) and the /atrp log preview (70). Test: /atrp intent drops colour codes, links and textures, keeps the words, and stays within 120.
- Fix: /atrp log -5 and /atrp log 0 said "The last -5 writes" or "The last 0 writes" and listed nothing, and log 1.5 said "1 writes". Now a count below 1 means the default 5 and a fraction rounds down. Test fails on the old code.
- Test: /atrp name with a number or name it doesn't know (0, -1, 999, 1.5, a made-up name) says so and leaves the chosen name alone.
- Test: /atrp slot with input it can't use (no glance, unknown glance, slot 6 or 10, letters, words swapped) shows its usage and moves nothing.
- Test: /atrp claim or release with a field name that doesn't exist answers "No field called ..." and changes nothing.
- Test: /atrp reads commands typed in capitals or with extra spaces ("  OFF  ", "On", "   HELP").
- README: the tools/check.sh line now lists everything it checks, including tonight's Lua 5.1 and print() guards.
- Test: the worst case, every field at the longest it reached anywhere in the run, is 6464 bytes of text (plus the profile's own structure, roughly 1-2 KB), also under 12 KB.
- Test: a full profile (7266 bytes at the end of the run) stays under 12 KB, three quarters of TRP3's ~16 KB size-warning threshold, so growth toward it is caught.
- check.sh: fails on a bare print() in the addon (everything it says goes through ns.Print, so one is a debug leftover); none today. Checked to fail on a planted one.
- check.sh: also fails on string escapes and pattern classes Lua 5.1 silently misreads (\\x41 reads as "x41", %g matches nothing, \\z, \\u{}); none today. Checked to fail on each kind.
- check.sh: also fails on Lua 5.2+ library functions WoW's Lua 5.1 lacks (table.unpack/pack/move, utf8, math.type/tointeger, string.pack); none today. Checked to fail on a planted table.unpack.
- check.sh: fails if the addon calls a standard library function WoW's Lua lacks (io, require, dofile/loadfile, package, debug, os.execute and the like); none today. Checked to fail on a planted io.open.
- Test: the TOC's saved variables and addon-menu functions exist, and the menu functions run; checked to fail on a misnamed one.
- Test: every key binding in Bindings.xml has a name and header for the key bindings window and its action runs; checked to fail on a misnamed binding.
- Test: the addon makes no stray globals at run time (beyond its saved variables, slash command and key bindings); checked to fail on a planted one.
- Text scan also runs over the README's 186 lines of prose; no slips (the one hit was the addon name !ClassColors).
- Text scan also runs over the settings window and /atrp help (212 lines: tips, labels, help); no slips.
- Test: no hover tip is left over for a settings switch that no longer exists; none are.
- Test: every switch in the settings window (not only fields) has a hover tip; all do.
- Statistic tips checked against the code (Compose.Stats, Register.lua, Renown.Stat, Keepsakes.Stat): corrected Days on the road, Faction (adds honour rank), Level (adds the Title rank) and Standing. Then the last five (foes by kind, greatest kill, work by kind, names earned, most cast spell): all match; Names earned now says up to five, the worn one first. Every statistic tip has now been checked against the code.
- Statistic tips checked against the code; six corrected (foes, rares, crafts, standing, deepest, wipes).
- Hover tips for the 32 statistic switches that had none; the test now requires a tip on every field switch.
- Test: every field in use has a settings switch, and every non-statistic field a hover tip.
- Test: /atrp help lists every statistic in use and none that isn't (checked to fail when one is dropped).
- Docs: README field list named `statistics`, which /atrp claim and release reject (the switch is `stats`); removed. /atrp help now lists age, eyes, height, build. Test checks both, and fails on the old text.
- README: added the missing "Open to walk-ups" row to the field table; test that the README field-name list covers every field in use (retired statistics excepted).
- Test: every field has a label and appears exactly once in the write order, and the order names only real fields.
- Text scan now runs over all 10738 word-list lines (slots and joining spaces allowed); none had a slip. The repeated-word check no longer counts a word repeated across a full stop.
- Text scan checked against made-up slips (all ten caught) and clean text; fixed it wrongly flagging a real "..." ellipsis.
- Run-wide scan also catches a word written twice in a row ("the the"); none found.
- Run-wide scan also checks every written value for doubled spaces, space before punctuation, stray "..", and leading/trailing whitespace (none found).
- Template-leftover check now scans every value written across the whole test run (4899), not one snapshot.
- Test: nothing written to the profile carries template leftovers ("nil", %s/%d, an unfilled {slot}).
- Test: a statistic switched off while another TRP3 profile is in use comes down when the player returns to theirs.
- Test: a statistic switched off while the TRP3 editor is open waits, then comes down when it closes.
- Test: a statistic switched off in combat stays up until the fight ends, then comes down.
- Test: a field the player took over, then handed back, is written by Auto TRP again on the next update.
- Test: a glance switched off is hidden, and switched back on shows the same text again.
- Test: a statistic switched off then on again is cleared, then written back unchanged.
- Switched-off test also takes back plain fields, so it now checks 18 are left as they are (was 0).
- Switched-off test now takes back every statistic and glance first, so it checks 59 fields instead of 1.
- Test: a statistic the player edited, switched off, is left for them (released), not taken down. Note: earlier tests leave every statistic released, so the switched-off test only reaches one field.
- Test: switching fields off takes down Auto TRP's statistics and glances and leaves other fields alone.
- Test: a second update with nothing new changes no field and adds nothing to the write log.
- Test guard: settings (enabled, every field switch) are noted before the tests added since the loop began and compared at the end; a test that forgets to restore them fails the run. Verified it catches the #100 pollution.
- Test: for every field Auto TRP owns (51 at that point), a hand edit survives the next update. Also fixed test pollution from #100: its "/atrp all off" left every field switched off for all later tests; it now restores the field settings.
- Test: with Total RP 3 missing, every event, a rebuild, an update and the /atrp commands run without an error.
- Test: deDE, frFR, esES, ruRU, koKR and zhCN clients run every event and a rebuild without an error.
- Test: two rebuilds from the same data produce identical profile text (no needless rewrites).
- Perf: a full profile rebuild takes ~1 ms (still ~1.1 ms with kills, inns, runs and NPCs filled to their caps) and a no-change refresh ~0.07 ms in the test harness; a test now fails if a full rebuild passes 100 ms.
- FIX (robustness, two items): replacing each of the ~120 game functions the addon calls with one returning a string, number, boolean or table found two that broke the profile: U.Now used GetServerTime() unchecked, and World kept UnitLevel's value unchecked. Both now fall back (time(), nil). With every event fired too, GetNumFactions and GetNumSkillLines returning a non-number broke World's loops; now tonumber-guarded and capped. Tests included.
- Test: the TRP3 profile with any field three levels deep in the wrong form (102 cases) doesn't stop reading or writing. No fix needed.
- FIX (robustness): damaged account settings (fields, sources, owned, released, backup not tables) broke the profile. fill() now resets a value that should be a table and isn't, and ns.SanitizeDB covers the records kept outside the defaults. Test included.
- Test: RPG Dialogue, Social Diary and Chronicle saved data with any field (three levels deep, 402 cases) in the wrong form never stops the profile. No fix needed.
- FIX (robustness): 13 fields inside the saved records (mood.emo/fights/quests/t/session/..., casts.n, company.lastGrouped, kin.lastCapital, watched.wealth) also broke the profile when damaged; ns.CHAR_SHAPES now lists their kinds and SanitizeChar drops mismatches. A fuzz over every nested field finds nothing left.
- FIX (robustness): a damaged saved field (mood, seen, casts, changes, days, finds, honours, lastFight, milestones, watched holding a non-table, or seedName a non-string) broke rebuilding the profile. ns.SanitizeChar drops such fields on load (Core.lua); a test damages each one three ways.
- Test: every one of the 131 registered events fired with no arguments and with junk (strings, numbers, booleans, tables); none throws.
- Test: smoke test running every /atrp command (none throw); on/off toggle.
- Test: Calling.SpellAction sorting by spell name.
- Test: Goals.Reputations through C_Reputation.
- Test: Goals.Reputations (headers, header with rep, progress share, zero-width bar).
- Test: quest kind from the log tag (text, group size, tag id, tag name).
- Test: Goals.ReadLog progress (counted objectives incl. "7 / 15", others one each, headers, complete).
- Test: Goals.Skills (headers skipped, best riding, trades with a rank listed).
- Test: Delves.Died (own vs group, boss-fight losses, nothing outside a run).
- Test: Delves.Enter/Leave (short step outside continues the run; long absence or another place starts a new one).
- Test: Delves encounter start/end (wipes, tries, losses, kill notes tries).
- Test: Delves keeps forty runs, oldest dropped; place totals count all.
- Test: Delves.Finish (judged, stop time, first clear once, place totals).
- Test: Delves.Loot (rare or better, once each, six kept with the plainest dropped, nothing after the run).
- Test: Journal.Zone (new ground, staying put, a return marked again).
- Test: Journal.Guild (join, promotion not demotion, leaving) and Journal.Note de-duplication.
- Test: Journal.Made and Journal.Emote.
- Test: Journal day kinds capped at J.KINDS, totals still counted.
- Test: Journal.Duel wins and losses.
- Test: Journal.Fish picks the day's best catch (quality first, a first-ever catch breaking ties).
- Test: Runs.Tales with no data and with only an uneventful run.
- Test: Runs.Eventful.
- Test: Runs.Setback (boss tried most, worst loss, own fall, nothing).
- Test: Runs.Company (raid size, a few others, friends named only when allowed and known; strangers never).
- README numbers checked against code: Work caps (30 givers, 30 lands, 40 open jobs) and the 15-second Currently gap match.
- Wording: /atrp intent help read "add what you're up to to Currently"; now "add your plans to Currently" (UI and README). String lint for doubled words, a/an and stray spaces found nothing else.
- Test: grey level at 45 by the classic rule and by GetQuestGreenRange.
- CI: release.yml's pre-release check runs tools/check.sh too (so a release needs matching versions, TOC and help).
- tools/check.sh also fails if an /atrp command is missing from the README.
- FIX: U.Roughly(100) said "more than a hundred" and U.Roughly(1000) "well over a thousand"; exact values now read "a hundred" and "a thousand".
- Test: Seasons.DateWords ordinals (1st, 2nd, 12th, 13th, 21st, 23rd, 31st).
- Test: Winter Veil date boundaries across the new year.
- Test: Life.Inn (a new stay only after an hour away; least-visited inn dropped past forty).
- Test: Bestiary.Look (players and pets skipped, level gap, skull as far beyond).
- Test: deaths capped at twenty, the first always kept, every one counted. (All saved lists checked: each has a cap.)
- Test: Style sorts physical shots and throws as ranged, other physical strikes as melee, magic as spell.
- FIX (from memory of the emote texts, worth checking in game): /chicken ("With arms flapping, you strut around...") and /train ("You let off a train whistle...") never matched "^you chicken"/"^you train", and /chicken was dropped for not starting "You". Now "cluck" and "train whistle", and the chicken line is accepted as the player's own.
- Test: Pack.Kind for mounts, pets, recipes, poles, keys and trade goods.
- FIX: World.IsInn matched "Hall" and "Rest" anywhere, so the Hall of Explorers, Hall of Champions and Valor's Rest were taken for inns (no town recorded there; Life logged them as inns). Now whole words only, without Hall/Rest.
- FIX: named Deathguards who give quests (Deathguard Simmer, Dillinger...) were skipped as guards in the people dealt with; only "Deathguard Elite" is skipped now, as "Guard Thomas" already counted. Renown.GUARDS left as is. Worth a CHANGELOG line.
- FIX: U.Pronouns read custom pronouns "her/hers" as he/him (matched "^he"); now matched by whole word, and "hero"/"shell" fall back to they. Test added. Worth a CHANGELOG line at the next release.
- Test: Core word helpers (Join, Humanize, Truncate, Plural, Number, Roughly, Clamp).
- Test: Kin.Days wording.
- Test: a pet that stays down is one fall, not one per health update.
- Test: Company.Guild (others online, since when, same guild only).
- Test: Company.Pets ordering and damaged entries skipped.
- Test: Goals.Taken prunes quests taken to the ones still in the log once past forty.
- CI: the existing checks.yml now runs tools/check.sh (in place of its plain syntax check) and the offline test. A duplicate test.yml added by mistake in #51 was removed.
- Test: Kin.Mattered for low health, mending and fights.
- Test: Kin.Homecoming counts every return and keeps only the last six.
- Test: Goals.ClassQuest picks the first class quest the level allows and the spell is missing.
- Test: Data/Delves.lua integrity (aliases resolve, masters and lines present, no duplicates); Delves.Place by alias.
- Test: Delves.Judge (wings, full clears, first master standing, unknown places).
- Test: Bestiary.Weight and Deeds.EarnsName.
- Test: flights counted once per taxi, never for a stun.
- Test: Company.Span at each boundary (a few minutes ... more than a year).
- Test: Company.Solitude (share grouped after 3 hours, time alone, companions met again and this week).
- Test: the kill tally (Deeds.TrimKills) keeps the 300 most-killed once past cap + slack.
- Test: critters, raids on the other side, fair PvP fights and fights in town are counted.
- Test: own yells, /e and whispers counted; a name that only starts like yours is not.
- Test: holy casts and picked pockets are sorted from spell names.
- Test: coin spent at merchants, coin given in trades, auctions posted.
- Test: one talk per NPC visit (players, guards skipped), quests turned in counted.
- Test harness mocks hooksecurefunc and AbandonQuest; a job given up on is counted.
- Test: minutes alone and in company, quiet hours and unsmiling hours. Every Self counter now has a test.
- Test: grey foes count as easy fights, grey neutral ones also as greyNeutral (UnitReaction now mocked there).
- tools/check.sh checks the version matches across the TOC, Core.lua and CHANGELOG.
- tools/check.sh fails if an /atrp command is missing from the in-game help.
- tools/check.sh also checks the TOC against the files on disk.
- README documents tools/check.sh.
- tools/check.sh: syntax check and accidental-global guard for every Lua file.
- Compose.Plural leaves gear already in the plural alone (Boots, Gloves, Leggings, Bracers, Goggles...); the journal's craft line and keepsakes used it.
- Compose.Plural: food named in the plural too (Ribs, Chops, Clams) and Mithril Spurs.
- Compose.Plural leaves any word already in the plural (an -s that isn't -ss/-us/-is/-os/-as): "Bloodsail Buccaneers", "Arcane Missiles", "Daggers" were "...Buccaneerses", "...Missileses". Found by pluralising every capitalised name in ns.Words; what's left ending -ses is a real singular (Azuregos, Darnassus, Angor Fortress).
- U.An / U.Article: one a-or-an rule (sound exceptions, colour codes and quotes looked past) replaces six copies in Compose, Journal, Runs, Keepsakes, Trade and Calling; a test keeps it in one place.
- U.An checked against every U/Eu/One/Ho/He word in ns.Words: "one's" and "ones" now take a; "^uro" dropped so "Urok" takes an (WoW names say it "oo"). The rest read right (Uldaman, Un'Goro, Undercity, Uther, Heirloom, Honored, hour).
- U.An reads a short acronym (2-4 capitals) by its first letter's name: "an RPG", "an NPC", "a GM", "a UI" (were "a RPG", "an UI"); a longer word in capitals still goes by sound. Found by trying the prose scan on CHANGELOG.md (which isn't kept: its quoted examples like "Goldshire , ..." are meant).
- HANDOFF summary brought up to #305.
- Test: a full bestiary (rare quarry hunted and let be, bigger foes, first of a kind, killed again, world bosses) under 12 seeds, so lines the run never reached go through the scan; clean. W.SAY keys still never read in a run (a list for future tests): bst_worldboss, ev_battle_lost, ev_duel_lost/won, ev_paths, ev_wield, fight_close, fight_long, foes, inreach, jobs, lastseen, lately_battle_lost, lately_dragon, lately_duel_won, lately_fishing, life_lead, mark_mad, mark_mining, mark_skinning, mark_swim, mark_taint, plain, rares, seenwith, setout, thread_soured, thread_stirring, trainer_usual, when_fortnight, when_lastweek, when_week.
- Test: every value written is scanned for a sentence opening in lowercase after . ! or ? (past a quote or colour tag); clean over the whole run, and caught when U.Cap is planted as a no-op.
- Test: the text scan (written values and all 10,738 word-list lines) checks each a/an against U.An; clean, and catches a planted "with a easy" in both.
- Test: every ns.Compose function is wrapped so its output (strings, and tables two deep) gets the a/an check too: 1.15M outputs, clean; planting U.Article as always "a" now fails ("a imp", "a orc"), which the written-values scan missed. Adds ~3s to the run.
- The Compose-output scan also flags leftover tags (not pronoun or gear tags, which are filled later), nil, %s, nan, doubled spaces and a space before punctuation. It found sentence() leaving "someone ." when text ended in a space (an intent saved with a trailing space); sentence() now trims.
- The Compose-output scan also flags a word twice running, a stray '..', '!.' / '?.' and '".' after a stop, and inf; clean (a test fixture's "Thing Thing" is let through), and a planted "unhurried unhurried" fails.
- The Compose-output scan also flags a sentence opening in lowercase after a stop; clean (the damaged-data tests' quoted "junk" is let through: a diary line is quoted as the player wrote it), and fails with U.Cap planted as a no-op.
- The Compose-output scan also flags a count of one with a plural noun ("1 minutes", "one weeks"); clean, and fails with U.Plural planted to always add -s.
- ...and a count over one with a singular noun ("18 hour", "eleven hour"; lowercase nouns only, so "110 Death Grips" passes); clean, and fails with U.Plural planted to always give the singular.
- ...and a pronoun whose verb doesn't agree ("they is", "she are", "he don't"); clean, and fails with they's {are} planted as "is".
- ...and two determiners together ("a the", "the a", "the their", "a his"); clean once the ambition test's {what} fixture ("the {their} x") was given a real shape ("a horn of {their} own", like "a felsteed of {their} own"); a planted "with the an easy" fails. Only lines the run reaches are covered.
- The word-list scan checks the same determiner pairs on each raw line, before {slots} are blanked ("the {their} nose"), so lines the run never reaches are covered too; a planted "with the {their} nose" in ACTIVITY.reading (missed by the Compose scan) now fails. An apostrophe no longer starts an article ("Jammal'an the Prophet").
- ...and a verb after {they} (or {they} plus often/never/still...) that agrees only with she/he: "{they} reads" (wants "read{s}"), "{they} is". None today; planted "as {they} reads" and "as {they} often reads" both fail.
- ...and a word after {they} that agrees only with they (no ending tag, not past, modal or adverb): found the rogue habit "wondering what {they} carry" (read "what she carry", and meant the stranger anyway); now "wondering what's in their pockets". A grep over all of AutoTRP finds no other.
- Compose.Stance fills a stance's {t} and makes the verb agree with a plural topic (humans, the night elves, the Forsaken, the undead...): is/was/has -> are/were/have, "its own" -> "their own". Personality's beliefs and their "Used to..." use it. Tested over 11 topic/stance pairs; fails with the agreement turned off.
- The Unfinished Business glance (an RPG Dialogue story still unfolding) uses Compose.Stance too: "until the axes of Ashenvale are settled". Plural is judged by the head noun, before of/in/on...: "the gold of Elwynn's mines" stays singular, "Arugal's children" is plural. Tested through the glance; fails on the old code.
- Every W.TOPICS entry and RPG Dialogue thread title run through Compose.Stance and read over: the head noun now also stops at above/atop/beside/who/that..., "and" makes it plural, and few/unbeaten/two... are plural. "The hills above Jintha'Alor", "The few at the top", "Two at the same fire", "The Kolkar and the water" now take are; "The one who stayed a bear" stays is.
- HANDOFF summary brought up to #276.
- README's Language section: creature kinds and families come in the game's language, so the bestiary's kinds are left out and a pet's kind is in that language on other clients. Open note added with a possible fix.
- U.PetFamily: a pet's family is kept only when it's one of W.BESTIARY.FAMILY's English names, read and written (World, Company, Calling; Compose's pet lines), so a German client's "Katze" becomes "beast" rather than "Claw the katze". Tested with a Katze pet; fails on the old code.
- U.CraftName: the same for crafts (W.LIFE.MADE, W.CRAFT, W.GOAL_PROFS): the journal's "at my {craft}", Lately's At Work, and the Recipes known and Finest work statistics no longer print "alchemie" / "kochkunst"; recipes falls back to the count. Tested; fails on the old code.
- ...and the stories a character has (Compose.Hooks), which lowercased Chronicle's profession name into Personality ("alchemie"). The Crafts statistic still shows the game's own name ("Alchemie 150"), as a label rather than prose.
- Same audit, two more: the mood cause for an enemy player ("face to face with an enemy nachtelf", "Alliance krieger") now reads the race and class by the game's tokens (UnitRace/UnitClass second return, W.RACE_NOUN); the journal's skill-ups keep only skills named in English (crafts, Style.WEAPONS, Defense, Unarmed, Riding, Lockpicking). Both tested; both fail on the old code.
- Compose.RankWord: a guild rank is lowercased for prose ("the rank of officer") unless it has an acronym or odd capitals ("GM", "PvP Lead"), which were written "gm", "pvp lead". Tested in History; fails on the old code.
- Goals' quest tag: the game's tag name (in its language: "Schlachtzug") overrode the tag id, so a raid or dungeon quest had no kind on other clients; the id now decides when the name isn't English. Tested; fails on the old code.
- Test: a German client's own words stay out of the profile. The name-giving calls (UnitCreatureFamily/Type, UnitClass/Race first return, GetTradeSkillLine, GetCraftDisplaySkillLine, GetSkillLineInfo) return German words, with a hunter's cat out; every event and a rebuild run, and no German word may appear in what's written (Crafts statistic excepted, a label). Clean; catches U.PetFamily planted to pass anything ("physical: Katze").
- HANDOFF's Next ideas brought up to date (language fixes to check in game, the scans as the place to add new checks, the small known gaps).
- Test: every glance (in what's written, and every {TI, TX} any Compose function returns) opens with a capital in title and text and ends its text on a stop. Clean; stripping the stops from W.SAY's lately_ lines fails it (the written-values check alone missed that: few glances reach Apply in the run).
- Dead wording removed: W.SAY delved, bosses, lastplace, ev_made and mark_drunk (the drunk mark is W.PHYS_DRUNK) were used by no code. A test now fails on any W.SAY key the code never names (keys built as thread_/when_/mark_<gather kind> allowed).
- The output scan now wraps ns.Journal's functions too. It found the journal joining a clause that brings its own "And" (chain_end: "And that was the end of {chain}") as "..., and and that was the end of..."; Journal's andJoin drops the second and, at all four join points. The week divider's double spaces are exempt.
- The output scan also wraps Runs, Keepsakes, Mood and every ns.Sources module (their strings and glances; the data tables their readers return aren't walked). Each distinct text is checked once: the run had crept from ~9s to ~32s as checks were added (1.2M outputs, mostly repeats); it's back to ~10s. Clean; RPGD.Tier's {town} is filled by its caller.
- The output scan's report used to sit mid-file (~line 9530), so tests added at the end since #265 were scanned but never reported; a second report now closes the run. Two test fixtures it then caught are let through (the "word word..." intent; Compose.Subject fed bare fragments). The journal's busiest day is also composed under 30 dates so more of its wording is read. Clean.
- The whole profile is also built under 20 other character seeds (20 different Histories), so the scan reads the other ways each line is said. Clean; the run stays ~9s.
- ...and under 10 seeds for each of she/her, they/them and he/him, so agreement slips in other wordings show. Clean; a planted they/"is" is caught in the late report.
- ...and as every class and race pair (9 x 8), for the lines each has of its own (temper, calling, kin). Clean; the run stays under 10s.
- ...and at levels 3, 18, 38 and 60 with no coin, a little, comfortable and rich (16 builds). Clean.
- ...and in every mood (Mood.SetManual over W.MOODS, cleared after). Clean.
- ...and at every third hour of the day across a spread of 12 lands (24 builds). Clean.
- ...and every journal page on record (three by then) and the week's, under 10 seeds each. Clean. (These variety passes have found nothing since #293; the wording looks settled.)
- The output scan now reads Auto TRP's chat lines too (ns.Print; its two-space separators and the "(only you see this)" aside let through). It found /atrp names writing "finish Princess Must Die!. \"Even a pig...\"": no full stop now after a quest that ends in ! or ?. Fails on the old code.
- ...and every text Auto TRP puts on its windows (the test frames' SetText is recorded: settings, preview, welcome, tips; 286 texts, colour codes and two-space separators set aside). Clean; a planted "the the" in a settings label fails it.
- Compose.UsedTo gives the bare verb for -ches/-shes/-xes/-oes and "does" ("watches" -> "Used to watch", not "watche"); no current stance hit it, so no CHANGELOG line. Tested over every stance.

## Next ideas

- Needs a look in game first (couldn't be checked here): one look on a German client at the language pass
  (#228-#233, #240) and the language fixes (#283-#288: pet kinds, crafts, skills, enemy race/class, quest tags).
- For a decision (see Open): spells by ID on non-English clients; creature kinds by a per-locale map (the bestiary's
  kinds are left out on other clients); festival dates from C_Calendar; emotes by DoEmote's token; inns by IsResting
  with an innkeeper nearby.
- Small and known, left as is: on other clients a critter killed counts as an ordinary kill rather than toward
  cruelty (Self.lua reads UnitCreatureType == "Critter"); the Crafts statistic names each craft as the game does.
- The scans are the cheapest way to find wording slips: every Compose output (tests/run.lua, "composeArticles") and
  every word-list line ("no slips in any of the ... word-list lines") already check a/an, agreement, plurals, tags,
  spacing and stops. A new class of slip is best added there, then fixed where it fires.
- Handlers untested by name are mostly reached through events (Calling, Company, Delves, Goals); search a function's
  events in tests/run.lua before assuming it's untested.
- Useful resources: Ketho/BlizzardInterfaceResources (branch classic_era) has GlobalStrings per client, GlobalAPI and
  Events; Gethe/wow-ui-source (branch classic_era) has Blizzard's own UI and, under
  Interface/AddOns/Blizzard_APIDocumentationGenerated/, each API's arguments and returns. Read them as text only
  (copy strings into tests as literals); never run their files.

## Not touched
- Open PRs Kaiybo/auto_trp#25 and #26 belong to other sessions; left alone.

## Audits (no change needed)
- Fuzzed the shared helpers (U.Number, Roughly, Times, Plural, Truncate, Cap, Mid, Join, Plain, Unquote, LowerFirst, Clamp, Humanize, Pron) with nil, wrong types, negatives, huge numbers, NaN and infinity. Errors only for wrong types (Clamp, Join, Roughly given a non-number), which no caller passes; NaN and infinity print raw ("nan days", "inf times"). Nothing in the run produces them; the text scan now flags "nan"/"inf" in anything written (see Done).
- Classic Era API shapes, against Blizzard's generated docs (Gethe/wow-ui-source classic_era, read as text): Pack's C_Container.GetContainerItemInfo fields (stackCount, quality, isReadable, hyperlink, hasNoValue, itemID, isBound) all exist; C_UnitAuras.GetAuraDataByIndex takes (unit, index, filter) as World passes them; C_PvP.GetZonePVPInfo returns pvpType first, as World and War read it; C_SpellBook.IsSpellKnown(spellID) defaults to the player's book (#248). Not found in the docs fetched: the AuraData field names World reads (name, dispelName, spellId), which are the usual ones.
- UI against Classic Era: no SetBackdrop anywhere (so no BackdropTemplate needed); every frame template the addon names (BasicFrameTemplateWithInset, InputBoxTemplate, UICheckButtonTemplate, UIPanelButtonTemplate, UIPanelScrollFrameTemplate) is in Classic Era's template list; the settings panel uses Settings.RegisterCanvasLayoutCategory with InterfaceOptions_AddCategory as fallback.
- Classic Era API sweep, finished: of the namespaced calls not in Classic Era's list, C_Reputation.GetNumFactions/GetFactionDataByIndex (Goals, Renown, World) all fall back to GetNumFactions/GetFactionInfo, and C_QuestLog.GetInfo/GetNumQuestLogEntries (Deeds) come after GetQuestLogTitle, which is native; C_LFGList's calls are in the list. Fixed along the way: C_PvP, C_Item (#244), C_CombatLog (#246), C_SpellBook (#248), quest titles and completed quests (#249), the renamed spell-learned event (#245). Left: GetTalentTabInfo.
- Every value written in the run (glances included, colour stripped): no list naming the same thing twice ("Westfall and Westfall", "X, X"), and no number of four or more digits without its thousands comma (the only hits were years in dates).
- Glances, now scanned (#221): every glance title and text written in the run (about 245 of each per glance) re-checked for a/an before a vowel or consonant, a sentence starting in lowercase, "1"/"one" before a plural, and title case in titles; none found. The 83 titles in the data paired with an icon are in title case too ("Saving Up" keeps its particle capitalised; the lowercase hits were TRP3 trait keys, not titles).
- After the "1 raised, all of them strangers" fix (#210): every other "of them" / "all of them" phrase (slain grudge, wipes, duels, racials in Kin's statistic) only shows from a count of 2 or 10 up, or reads fine at one. A probe over every value written in the test run for "1 <plural>" or "one <plural>" found none (the only hits were ordinary prose in the word lists and README). No change needed.
- Every global the addon reads is a real game, TRP3 or Lua API. The ones the offline mock does not define
  (C_Container, C_GuildInfo, C_Item, C_Reputation, C_UnitAuras,
  InterfaceOptions*, TRP3_IconUtil, chat fonts) are all reached through U.Call, pcall or a
  type check, so a client without them is safe. Mocking them would let the tests reach those paths.
- Patterns built from game or player text (War.lua's own name, Compose's belief topics, Self's chat senders) are all
  escaped, letters-only, or plain-text finds; no magic-character bugs found. Short unanchored name patterns were the
  real risk (pronouns, Deathguard) and are fixed.
- Releases: the release workflow publishes when the TOC version changes on main, so the loop never bumps the
  version. Pending CHANGELOG lines for the next release: the pronoun fix (#59), named Deathguards (#60), inns by whole word (#62), /chicken and /train as playful (#65), "a hundred"/"a thousand" (#72), damaged saved data no longer breaks the profile (#103, #104, #109, and odd game return values next).
- Scanned the full test-run output for typographical glitches (double spaces, space before punctuation, "nil",
  a/an, doubled words). The only hits are deliberate dumps of text before pronoun tags are filled ({their},
  stripped tags in the rumour test); nothing reaches a written field.

## Check: the new statistic hover tips
- Written from the README, then checked against the code that builds each value (Compose.lua around line 3800,
  Runs.lua around 340). Corrected: Named foes felled is dungeon and raid bosses; Rare beasts comes from Chronicle
  only; Crafts is up to three professions with skill; Deepest run is the place with most masters beaten in one run;
  Wipes adds who caused most. The examples in those tips (Honored with Stormwind, The Deadmines, all 6 masters)
  follow the code's format but are made up. Jobs done is quests turned in, as the tip says.

## Open: festival dates (to check in game)
- Seasons.FESTIVALS gives each festival a fixed window (month, day). The Lunar Festival follows the lunar new year, so
  its fixed 20 January to 3 February will often be off by weeks; and Brewfest and the Day of the Dead may not run in
  Classic Era at all (from memory, not checked). In a wrong window the festive mood and the "keeping the festival" lines
  can show when nothing is on, or miss it when it is.
- Possible fix: read the in-game calendar (C_Calendar's holiday events, if Classic Era has them) and keep the fixed
  windows as a fallback. I couldn't test that API offline, so it's left for a look in game.
- Also checked: the game's emote texts ("You wave.") aren't in GlobalStrings (only the /commands are), so emotes can't
  be read in other languages the way the other messages now are. A concrete path, found but not built: Classic Era has
  no DoEmote (not in its API list) but has C_ChatInfo.PerformEmote(emoteName, targetName, suppressMoveError) (documented
  HasRestrictions; a post-hook with hooksecurefunc(C_ChatInfo, "PerformEmote", fn) shouldn't taint). The emote token
  ("PRAY", "CHICKEN") would tell Self's prayers/playful, Mood's W.EMOTES and World's poses apart in any language. Not
  built because two things couldn't be confirmed here: that the /emote slash path calls PerformEmote (ChatFrameUtil
  builds hash_EmoteTokenList from EMOTEn_CMDm/EMOTEn_TOKEN, but the caller lives in a file not read), and the token
  names themselves (EMOTEn_TOKEN isn't in GlobalStrings). A /dump in game of hash_EmoteTokenList would settle both.

## Open: spells on non-English clients (for a decision)
- Calling (every class's work: its four statistics, habits, marks), Kin (racial gifts), Self (playful spells), Mood (spells
  with a feeling), Trade (enchant/transmute/smelt) and World (some casting context) look spells up by their English name
  (GetSpellInfo returns the client's own name), so on other languages they count nothing. The README's Language section now
  says so (it used to say everything else works the same).
- Proposed fix: keep the English tables, add one spell ID per name (e.g. Charge 100), and at load map
  GetSpellInfo(id), the client's own name, to the same key. A missing or wrong ID only loses that one spell on other
  clients, but there are about 80 names and I couldn't check IDs here, so they'd want checking against a database or in game.

## Open: creature kinds on non-English clients (for a decision)

UnitCreatureType and UnitCreatureFamily return the client's own words (deDE *Wildtier*, *Wolf*; frFR *Bête*, *Loup*).
The bestiary keeps only kinds named in W.BESTIARY.TYPE (English), so on other clients Foes by kind and the bestiary's
Personality lines are empty (no wrong text, just nothing); Style's "kinds you fight most" likewise. A pet's kind
(World.petKind, Company, Calling's tamed beasts) used to be written as the game gave it (*"Claw the katze"*); U.PetFamily
now keeps only families named in W.BESTIARY.FAMILY, so other clients get "beast"/"demon" instead (#283). A fix would map each client's names to English (a table per locale, or the
creature-family IDs if Classic Era has them; neither checked here). README's Language section now says so.

## Open: pronouns beyond she, he and they (for a decision)
- U.Pronouns reads TRP3's Pronouns entry: one starting with the whole word she or her reads as she, he or him as he,
  and anything else (xe/xem, ze/zir, it/its, a name, nothing) as they. They is a respectful default, but it overrides
  what the player wrote. Options: (a) leave it; (b) add it/its (subject it, object it, possessive its, "it is", "it
  has"), which some roleplayers use for constructs, undead or spirits; (c) take any "x/y" or "x/y/z" set at its word
  (subject x, object y, possessive z or y+"s"), with the verb forms of he/she (xe is, xe has). (c) covers the most but
  can produce odd prose for sets that conjugate like they, so it needs a look at real profiles first.

## Open: deeper damaged-data robustness (for a decision, not patched)
- A fuzz that damages saved fields two or three levels down (e.g. road.cur, life.duels.won, kin.rep.id,
  seasons.streak, pack.snap, work.run, war.last, mood.manual) still finds ~39 distinct errors, across most
  records (life, kin, road, pack, work, seasons, mood, war, company, delves, self). Only a corrupted or very old
  SavedVariables file would hold these. The top level and the fields listed in ns.CHAR_SHAPES are already safe.
- Options: (a) extend ns.CHAR_SHAPES record by record; (b) have each source's store() validate its own fields;
  (c) wrap each source's read in Compose with pcall so one damaged record degrades to "nothing to say" instead
  of stopping the whole profile. (c) is the smallest change with the widest cover, but it would also hide real
  bugs in-game unless the error is still reported (e.g. via geterrorhandler()).
- The fuzz script: damage each nested string-keyed field to "junk" (and each first-level field to 5 and true),
  run ns.SanitizeChar, then C.SourcesChanged(); C.Refresh(); C.Sheet() under pcall.
- Fuzz of the game's C_* functions the addon calls (15, e.g. C_Map.GetBestMapForUnit, C_Container.*, C_Reputation.*,
  C_UnitAuras.GetAuraDataByIndex, C_Timer.After), each returning a string, number, boolean or table while every event
  fires: 60 cases, no errors. No fix needed. (Harness note: inject test code with gsub(pattern, function) — a string
  replacement eats the % signs in Lua patterns.)
- The same game-function fuzzes with each function returning nothing at all (42 plain functions, 15 C_* functions,
  every event fired): no errors. No fix needed.
- Saved size at the end of the test run: a character ~75 KB (journal 34 KB, writeLog 11 KB, mood 6 KB, the rest
  under 4 KB each) and the account ~40 KB. Every growing list is capped (journal 30 entries / 3 raw days / 6 weeks,
  writeLog UI.KEEP_LOG, and the caps tested above), so it levels off rather than growing with play time.
- Account data: owned (15 KB in the test run), previous (14 KB) and backup (9 KB) are kept per TRP3 profile id and
  per field. They are bounded by the number of profiles, but entries for a profile deleted in TRP3 are never removed.
  Pruning them needs TRP3's profile list to be loaded and trusted at that moment (deleting a user's backup by
  mistake is worse than a few stale KB), so it's left for a decision. `previous` was missing from ns.DB_TABLES and
  is now sanitized like the others.
- Longest text written per field across the whole test run: history 4660 chars, physical 770, bearing 492,
  currently 108, ooc 84, build 54, motto 41, fulltitle 31, title 19, nickname 15. Auto TRP doesn't cap field
  lengths itself (only a few inputs: goals 120, a diary quote 280). Worth comparing with TRP3's own field limits in
  game; I couldn't check those here, so nothing was changed.
- Looked for TRP3's field limits in its public source (Total-RP/Total-RP-3, main): the profile module
  (Modules/Register: RegisterCharacteristics.lua, RegisterMisc.lua, RegisterAbout.lua, the Register XML, MSP/Fields.lua)
  sets no maximum length on any field Auto TRP writes. Not checked: the shared edit-box templates
  (TRP3_TitledEditBox, TRP3_TextArea and the like, probably under totalRP3/Core) and the network layer
  (Core/CommunicationProtocol.lua), so the in-game check still stands.
- Followed up: the edit-box templates (UI/Widgets.xml: TRP3_TitledEditBox letters="0", i.e. no limit; TRP3_TextArea;
  UI/ScrollingEditBox.xml, whose only maxLetters is commented out) and Core/CommunicationProtocol.lua (serialises,
  compresses and sends whole, with no size cap) set no limit either. Still unread: the Lua mixins behind those templates
  (UI/TextUtil.lua, UI/ScrollingEditBox.lua), which could set one at run time, and the profile-exchange code
  (Modules/Register/Main/RegisterExchange.lua). So: no limit found anywhere read, but one quick in-game look at the
  History field (4660 chars) is still the surest check.
- Last pieces read: UI/TextUtil.lua and UI/ScrollingEditBox.lua set no cap (ScrollingEditBox applies a maxLetters only
  if a frame has one, and none does). Modules/Register/Main/RegisterExchange.lua caps nothing either, but it has
  ALERT_FOR_SIZE = 20: when a profile's estimated load is over 20 messages, TRP3 logs it and shows a toast about the
  profile's size. Conclusion: TRP3 cuts no field short, but a long History (4660 chars at most in the test run) plus a
  full About might bring that size warning up. Worth a look in game; if it shows, About's History is the place to trim.
- How TRP3 decides (Core/CommunicationProtocol.lua, RegisterExchange.lua): load = ceil(uncompressed serialized size of
  characteristics + about + misc + character / Chomp.GetBPS()); it warns when that's over 20. So it's bytes over
  Chomp's send rate, uncompressed, not a count of 255-byte messages. A full profile at the end of the test run is
  about 7.3 KB uncompressed (a quick count of my own, close to but not Chomp's serialiser). Chomp.GetBPS() lives in the
  Chomp library, which I didn't read: if it's around 1000 bytes a second the profile sits near 8 (well under 20); if
  it's a few hundred, it would be over. That one number settles it; the in-game check settles it too.
- Chomp.GetBPS() returns ChatThrottleLib.MAX_CPS (Chomp's Public.lua; TRP3 bundles ChatThrottleLib from CurseForge,
  which I didn't read). ChatThrottleLib sets MAX_CPS = 800 (checked in the copy Ace3 vendors, CTL_VERSION 32:
  WoWUIDev/Ace3 AceComm-3.0/ChatThrottleLib.lua; TRP3's own CurseForge copy wasn't read, but the default is long-standing). At 800 a full profile of ~7.3 KB gives a load of about 10, half the limit: the warning would need about
  16 KB uncompressed. So it's unlikely to fire, and the History length is probably fine as it is.
