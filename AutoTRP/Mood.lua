-- How the character feels. Dozens of small signals feed a few dozen emotions:
--   * events push an emotion up and time lets it fade (a death, a level, a rare drop, an
--     emote you used, a choice in conversation that went against your nature);
--   * the moment adds its own (buffs, sickness, wounds, an inn, enemy land, an empty purse,
--     a festival, a fresh run of deaths).
-- Your RPG Dialogue temperament bends all of it. The strongest feeling wins and a close
-- second colours it. Every score keeps its reasons, which /atrp mood shows.
local _, ns = ...

local U = ns.U
local W = ns.Words
local Mood = {}
ns.Mood = Mood

-- Minutes for a pushed emotion to halve.
Mood.HALF_LIFE = {
  shaken = 40, rattled = 15, elated = 60, triumphant = 45, satisfied = 20, wonder = 30,
  homecoming = 40, sociable = 20, intrigued = 90, sorrowful = 45, angry = 25, smitten = 40,
  devout = 30, merry = 30, ease = 20, thrilled = 40, flush = 60, conflicted = 60, righteous = 45,
  proud = 60, ashamed = 60, newsy = 45, fierce = 10, accomplished = 40, determined = 60,
  grateful = 45, humbled = 50, smug = 30, bitter = 60, cheerful = 40, bored = 30, homesick = 60, exhausted = 60,
  worried = 40, uneasy = 30, eager = 40, chilled = 20, sweltering = 20, nostalgic = 40,
}
-- More live feelings, added by other files (Sources/Triggers.lua): fn(world, add, now).
Mood.Extra = {}
Mood.THRESHOLD = 15
Mood.TICK = 30

local function state()
  local st = ns.char.mood
  st.emo = st.emo or {}
  st.why = st.why or {}
  st.fights = st.fights or {}
  st.quests = st.quests or {}
  return st
end

---------------------------------------------------------------------------
-- Temperament: how hard each feeling lands for this character.
---------------------------------------------------------------------------
local BIAS = {
  brave = { shaken = 0.7, rattled = 0.7, tense = 0.7, fierce = 1.3, frustrated = 1.2 },
  cautious = { shaken = 1.2, tense = 1.3, uneasy = 1.3, fierce = 0.7 },
  kind = { sorrowful = 1.3, conflicted = 1.3, righteous = 1.2, angry = 0.8 },
  cruel = { angry = 1.3, fierce = 1.3, conflicted = 0.5, sorrowful = 0.7 },
  pious = { devout = 1.4, righteous = 1.3, haunted = 0.8, conflicted = 1.2 },
  skeptical = { devout = 0.6, righteous = 0.7, haunted = 0.8 },
  greedy = { flush = 1.4, thrilled = 1.4, worried = 1.4 },
  generous = { worried = 0.7, flush = 0.8, sociable = 1.2 },
  curious = { wonder = 1.3, intrigued = 1.3, newsy = 1.2 },
  witty = { merry = 1.2, frustrated = 0.8 },
  stern = { merry = 0.7, angry = 1.1 },
  charming = { sociable = 1.3, smitten = 1.2, lonely = 1.3 },
  reserved = { sociable = 0.6, lonely = 0.6, company = 0.8 },
}
-- The 0.23.0 moods, by the same traits.
local BIAS_MORE = {
  brave = { humbled = 0.8, bitter = 1.15, exhausted = 0.9, smug = 1.1 },
  cautious = { humbled = 1.15, grateful = 1.15, smug = 0.8 },
  kind = { grateful = 1.3, bitter = 0.7, smug = 0.6, cheerful = 1.1 },
  cruel = { bitter = 1.3, smug = 1.3, grateful = 0.6, cheerful = 0.8 },
  pious = { grateful = 1.3, humbled = 1.25, smug = 0.7 },
  skeptical = { grateful = 0.85, cheerful = 0.9 },
  greedy = { smug = 1.3, bitter = 1.3 },
  generous = { grateful = 1.2, bitter = 0.7 },
  curious = { bored = 1.3, cheerful = 1.1, homesick = 0.8 },
  witty = { cheerful = 1.2, bored = 1.15, smug = 1.1 },
  stern = { cheerful = 0.8, smug = 0.8, humbled = 0.9 },
  charming = { cheerful = 1.3, smug = 1.1, bored = 1.1 },
  reserved = { cheerful = 0.8, grateful = 0.9, bored = 0.8 },
}
for trait, list in pairs(BIAS_MORE) do
  BIAS[trait] = BIAS[trait] or {}
  for k, v in pairs(list) do BIAS[trait][k] = v end
end

-- Traits from RPG Dialogue, or from Auto TRP's own reading of play (ns.cache.self, shaped
-- like RPG Dialogue's), whichever says more. Neither is needed: race and class still bend.
local function traits()
  local c = ns.cache or {}
  local a = c.rpgd and c.rpgd.traits
  local b = c.self and (c.self.traits or c.self)
  if type(b) ~= "table" then b = nil end
  if not b then return a or {} end
  if not a then return b end
  local out = {}
  for k, v in pairs(a) do if type(v) == "number" then out[k] = v end end
  for k, v in pairs(b) do if type(v) == "number" and v > (out[k] or 0) then out[k] = v end end
  return out
end
Mood.Traits = traits

-- RPG Dialogue's reading of the character, else Auto TRP's own (Compose.Persona).
local function persona() return ns.Compose and ns.cache and ns.Compose.Persona(ns.cache) or nil end

function Mood.Bias(name)
  local t = traits()
  local m = 1
  for trait, list in pairs(BIAS) do
    if type(t[trait]) == "number" and t[trait] >= 3 and list[name] then m = m * list[name] end
  end
  local world = ns.cache and ns.cache.world
  if world then
    -- Veterans are steadier: harder to shake, harder to impress.
    if (world.level or 1) >= 50 and (name == "shaken" or name == "rattled" or name == "wonder" or name == "tense") then m = m * 0.8 end
    local rb = W.RACE_BIAS[world.race or ""]
    local cb = W.CLASS_BIAS[world.class or ""]
    if rb and rb[name] then m = m * rb[name] end
    if cb and cb[name] then m = m * cb[name] end
  end
  return m
end

---------------------------------------------------------------------------
-- Stored emotions
---------------------------------------------------------------------------
local function decayed(name, v, dt)
  local hl = Mood.HALF_LIFE[name] or 30
  if dt <= 0 then return v end
  return v * 0.5 ^ (dt / (hl * 60))
end

local function settle()
  local st, now = state(), U.Now()
  local dt = now - (st.t or now)
  for name, v in pairs(st.emo) do
    local nv = decayed(name, v, dt)
    if nv >= 1 then st.emo[name] = nv else st.emo[name] = nil; st.why[name] = nil end
  end
  st.t = now
end

-- Pushes an emotion up. why: a few words for /atrp mood ("died in Duskwood").
function Mood.Push(name, amount, why)
  if not ns.char then return end
  settle()
  local st = state()
  st.emo[name] = U.Clamp((st.emo[name] or 0) + amount * Mood.Bias(name), 0, 100)
  if why then st.why[name] = why end
  if amount >= 15 then ns.Fire("MOOD_CHANGED", name) end
end

---------------------------------------------------------------------------
-- The moment
---------------------------------------------------------------------------
local function allDeaths()
  local list = {}
  local c = ns.cache or {}
  local cutoff = U.Now() - 6 * 3600
  for _, d in ipairs(c.rpgd and c.rpgd.deaths or {}) do if d.t >= cutoff then list[#list + 1] = d.t end end
  for _, d in ipairs(c.chronicle and c.chronicle.deaths or {}) do
    if d.t < cutoff then break end   -- Chronicle lists newest first
    local dup = false
    for _, t in ipairs(list) do if math.abs(t - d.t) < 30 then dup = true break end end
    if not dup then list[#list + 1] = d.t end
  end
  return list
end

local function within(list, seconds, now)
  local n = 0
  for _, t in ipairs(list) do if type(t) == "number" and now - t <= seconds then n = n + 1 end end
  return n
end

-- Scores right now, and why. Returns scores, reasons (name -> { text, ... }).
function Mood.Scores(world)
  settle()
  local st, now = state(), U.Now()
  local s, why = {}, {}
  -- Live feelings are bent by temperament here; pushed ones were bent on the way in.
  local function add(name, v, reason, stored)
    if not v or v <= 0 then return end
    if not stored then v = v * Mood.Bias(name) end
    s[name] = (s[name] or 0) + v
    if reason then why[name] = why[name] or {}; table.insert(why[name], U.Pron(reason)) end
  end
  for name, v in pairs(st.emo) do add(name, v, st.why[name], true) end

  world = world or ns.World.Snapshot()
  local c = ns.cache or {}
  local rpgd, chron, sd = c.rpgd, c.chronicle, c.sd
  local auras = world.auras or {}
  local calm = not world.combat and not world.dead

  -- Death: grief settles in after the shock, and a run of them is maddening.
  local deaths = allDeaths()
  local recent = within(deaths, 6 * 3600, now)
  if recent > 0 and not world.dead then
    local fresh = within(deaths, 3600, now) > 0
    add("downcast", 22 + 12 * (recent - 1) + (fresh and 12 or 0), recent == 1 and "died not long ago" or ("died " .. recent .. " times today"))
  end
  local streak = within(deaths, 2 * 3600, now)
  if streak >= 2 then add("frustrated", math.min(60, 22 * (streak - 1)), "keeps dying") end
  if auras.resSick then add("drained", 50, "resurrection sickness") end

  -- What's on them: blessings lift, sickness drags.
  if (auras.worldBuffs or 0) > 0 then add("glorious", 45 + 15 * auras.worldBuffs, "a city's blessing") end
  if (auras.buffs or 0) >= 3 then add("bolstered", math.min(60, 8 + 8 * auras.buffs), auras.buffs .. " blessings and wards") end
  if auras.wellFed then add("fed", 22, "a good meal") end
  if auras.eating or auras.drinking then add("ease", 12, "eating"); add("fed", 15) end
  if calm and (auras.debuffs or 0) > 0 then
    local k = auras.kinds or {}
    add("ailing", 15 + 10 * auras.debuffs + ((k.Disease or k.Poison) and 12 or 0), k.Disease and "diseased" or k.Poison and "poisoned" or "afflicted")
    if k.Curse then add("haunted", 15, "cursed") end
  end

  -- The body
  if calm and world.health and world.health < 0.5 then add("wounded", (0.5 - world.health) * 120, "badly hurt") end
  if calm and world.mana and world.mana < 0.15 and (world.class == "MAGE" or world.class == "PRIEST" or world.class == "WARLOCK") then
    add("weary", 15, "spent")
  end
  if world.xp and world.xp >= 0.9 then add("eager", 20 + (world.xp - 0.9) * 200, "close to something") end
  if (world.level or 99) < 6 then add("wonder", 18, "new to the world") end

  -- The road, rest and company
  local road = st.road or 0
  add("weary", U.Clamp((road / 3600 - 1) * 25, 0, 80), road > 3600 and "long hours on the road" or nil)
  if world.resting and ns.World.IsInn(world.subzone) then add("ease", 35 + (world.rested and 5 or 0), "at an inn")
  elseif world.resting then add("ease", 12, "somewhere safe") end
  if world.grouped then
    add("company", 22, "in a group")
    local friends = 0
    if sd then
      for i = 1, (world.groupSize or 0) do
        local n = U.Call(UnitName, (U.Call(IsInRaid) and "raid" or "party") .. i)
        for _, f in ipairs(sd.friends) do if n and f.name == n then friends = friends + 1 end end
      end
    end
    if friends > 0 then add("elated", 15 + 10 * friends, "with friends") end
  end
  if world.grouped then st.lastSocial = now end
  local lastSocial = st.lastSocial or now
  if not world.grouped and now - lastSocial > 2 * 3600 then
    add("lonely", U.Clamp((now - lastSocial) / 3600 - 2, 0, 1) * 22, "alone a long while")
  end
  local fights = within(st.fights, 600, now)
  if fights >= 4 then add("fierce", math.min(50, 8 * fights), fights .. " fights in ten minutes") end
  local quests = within(st.quests, 1800, now)
  if quests >= 3 then add("accomplished", 12 * quests, quests .. " jobs done") end

  -- The place
  if world.instance == "party" or world.instance == "raid" then add("tense", 30, "in a dungeon") end
  if world.instance == "pvp" then add("fierce", 30, "on a battlefield") end
  if not world.instance then
    if world.pvpZone == "hostile" then add("tense", 18, "enemy land")
    elseif world.pvpZone == "sanctuary" then add("ease", 10, "a sanctuary")
    elseif world.pvpZone == "contested" and world.pvpFlag then add("tense", 10, "contested land") end
  end
  if world.stealthed then add("tense", 10, "hiding") end
  if world.zoneKey and W.EERIE_ZONES[world.zoneKey] and not world.resting then
    add("uneasy", 18 + (world.night and 15 or 0), world.night and (world.zone .. " at night") or world.zone)
  elseif world.night and not world.resting and not world.grouped and not world.instance then
    add("uneasy", 8, "alone at night")
  end
  if world.festival and W.FESTIVALS[world.festival] then add("festive", 20, "the season") end

  -- Places that mean something to this race or class (subzone first, then zone).
  for _, list in ipairs(ns.db.reactPlaces and { W.RACE_PLACES[world.race or ""] or false, W.CLASS_PLACES[world.class or ""] or false } or {}) do
    local hit = list and ((world.subzone and list[world.subzone]) or (world.zoneKey and list[world.zoneKey]))
    if hit then add(hit[1], hit[2], hit[3]) end
  end
  local rt = W.RACE_TIME[world.race or ""]
  if rt and not world.indoors and not world.instance then
    local hit = (world.night and rt.night) or (world.dawn and rt.dawn) or (world.dusk and rt.dusk)
    if hit then add(hit[1], hit[2], hit[3]) end
  end
  if world.zoneKey and world.zoneKey == W.CAPITALS[world.race or ""] then add("ease", 15, "among {their} own people") end
  if world.zone and W.ENEMY_CAPITALS[world.faction or ""] and W.ENEMY_CAPITALS[world.faction][world.zoneKey] then
    add("tense", 25, "the enemy's capital")
  end
  if world.petHappy == 1 then add("uneasy", 15, (world.pet or "the pet") .. " is unhappy")
  elseif world.petHappy == 3 then add("ease", 6, (world.pet or "the pet") .. " is happy") end
  local ctx = world.context
  if ctx then
    if ctx.kind == "fishing" then add("ease", 22, "fishing")
    elseif ctx.kind == "craft" then add("satisfied", 15, "at work on a craft")
    elseif ctx.kind == "mail" then add("newsy", 8) end
  end

  -- Purse and pack
  if type(world.money) == "number" and world.level then
    local poor = (world.level ^ 2) * 20
    if world.money < poor then add("worried", 25, "a thin purse") end
  end
  if world.freeSlots and world.freeSlots == 0 then add("burdened", 25, "bags full")
  elseif world.freeSlots and world.freeSlots <= 2 then add("burdened", 12, "bags nearly full") end
  local dur = world.gear and world.gear.durability
  if dur and dur < 0.2 then
    add("weary", 15, "gear falling apart")
    if dur < 0.05 then add("frustrated", 15, "gear broken") end
  end

  -- Inside: drink, madness, taint, purpose
  if rpgd then
    if (rpgd.insanity or 0) > 0 then add("haunted", rpgd.insanity * 0.8, "madness") end
    if (rpgd.align.taint or 0) >= 30 then add("haunted", rpgd.align.taint / 3, "a taint") end
    if (rpgd.drunk or 0) > 0 and now - (rpgd.drunkAt or 0) < 1800 then
      add("merry", 30 + 10 * math.min(rpgd.drunk, 3), "drink")
    end
  end
  if chron and #chron.goals > 0 then add("determined", 14, "a goal") end

  Mood.ScoresMore(world, add, st, now)
  for _, fn in ipairs(Mood.Extra) do fn(world, add, now) end
  return s, why
end

-- A line from a list, among only those the game backs up (see U.Backed).
local function pick(list, seed, world)
  local ok = U.BackedList(list, world)
  if #ok == 0 then return nil end
  return U.Pron(U.Pick(ok, seed))
end

local function def(name, world)
  if name == "festive" and world and W.FESTIVALS[world.festival or ""] then
    local f = W.FESTIVALS[world.festival]
    return { title = f.title, icon = W.MOODS.festive.icon, adj = f.adj, tells = f.tells }
  end
  return W.MOODS[name]
end

-- The mood to show: { key, title, icon, adj, tell, also, reasons }
function Mood.Current(world)
  world = world or (ns.cache and ns.cache.world) or ns.World.Snapshot()
  local scores, why = Mood.Scores(world)
  local st, now = state(), U.Now()
  if st.manual and st.manual.untilT and now < st.manual.untilT and W.MOODS[st.manual.name] then
    scores[st.manual.name] = 1000
    why[st.manual.name] = { "your choice" }
  end
  local ranked = {}
  for name, v in pairs(scores) do
    if W.MOODS[name] and v >= Mood.THRESHOLD then ranked[#ranked + 1] = { name = name, v = v } end
  end
  table.sort(ranked, function(a, b) if a.v ~= b.v then return a.v > b.v end return a.name < b.name end)
  local seed = (ns.char and ns.char.seedName or "") .. math.floor(now / 3600)
  local d, key
  if ranked[1] then
    key = ranked[1].name
    d = def(key, world)
  else
    local rpgd = persona()
    key = rpgd and rpgd.dominant and rpgd.dominant[1] or Mood.TopTrait() or "default"
    d = W.CALM[key] or W.CALM.default
    key = "calm:" .. key
  end
  -- A tell from the general list, this race's, or this class's: one of the three.
  -- Only pools with a line the game backs up (no naming a weapon they aren't carrying).
  local pools = {}
  local function pool(list) if #U.BackedList(list, world) > 0 then pools[#pools + 1] = list end end
  pool(d.tells)
  local rt = W.RACE_TELLS[world.race or ""]
  if rt and rt[key] then pool(rt[key]) end
  local ct = W.CLASS_TELLS[world.class or ""]
  if ct and ct[key] then pool(ct[key]) end
  local tell = #pools > 0 and pick(pools[(U.Hash(seed .. key .. "pool") % #pools) + 1], seed .. key .. "t", world)
    or pick(W.CALM.default.tells, seed .. "t", world)
  local adj = pick(d.adj, seed .. key, world) or pick(W.CALM.default.adj, seed .. key, world) or "Steady"
  -- A feeling from something that happened, mostly worn off now: say it's fading.
  if ranked[1] and st.emo[key] and st.emo[key] >= 0.6 * ranked[1].v and ranked[1].v < 30
    and not adj:find("^Still") and not adj:find("^Not") then
    adj = "Still " .. adj:gsub("^%u", string.lower)
  end
  local out = {
    key = key, title = d.title, icon = d.icon,
    adj = adj, tell = tell,
    reasons = ranked[1] and why[ranked[1].name] or nil, ranked = ranked,
  }
  local second = ranked[2]
  if second and second.v >= ranked[1].v * 0.6 then
    local d2 = def(second.name, world)
    -- Never the same word twice ("Flushed with success and flushed with victory"): the
    -- seeded pick first, then the rest of the list, skipping any that repeat a word of adj.
    local words = {}
    for w in (adj or ""):lower():gmatch("%a+") do if #w >= 4 then words[w] = true end end
    local function clashes(s)
      for w in s:gmatch("%a+") do if words[w] then return true end end
      return false
    end
    local ok = U.BackedList(d2.adj, world)
    local first = U.Pick(ok, seed .. second.name)
    local start = 1
    for i, v in ipairs(ok) do if v == first then start = i; break end end
    out.also = nil
    for n = 0, #ok - 1 do
      -- Only the first letter lowered: "full of Winter Veil cheer" keeps its festival's name.
      local cand = U.LowerFirst(U.Pron(ok[(start - 1 + n) % #ok + 1]) or "")
      if cand ~= "" and not clashes(cand:lower()) then out.also = cand; break end
    end
    out.alsoKey = second.name
  end
  return out
end

-- Every line the mood could show as its glance, from all three pools, pronouns filled:
-- for when the one picked says what another glance already does.
function Mood.Tells(key, world)
  world = world or (ns.cache and ns.cache.world) or {}
  local calm = type(key) == "string" and key:match("^calm:(.+)$")
  local d = calm and (W.CALM[calm] or W.CALM.default) or def(key, world)
  local out = {}
  local rt, ct = W.RACE_TELLS[world.race or ""], W.CLASS_TELLS[world.class or ""]
  for _, list in ipairs({ d and d.tells or {}, rt and rt[key] or {}, ct and ct[key] or {} }) do
    for _, l in ipairs(U.BackedList(list, world)) do out[#out + 1] = U.Pron(l) end
  end
  return out
end

-- /atrp feel <mood>: the player decides, for an hour.
function Mood.SetManual(name)
  local st = state()
  if not name then st.manual = nil return true end
  if not W.MOODS[name] then return false end
  st.manual = { name = name, untilT = U.Now() + 3600 }
  return true
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local lowest, fightStart = 1, nil

local function prune(list, seconds)
  local now = U.Now()
  for i = #list, 1, -1 do if now - list[i] > seconds then table.remove(list, i) end end
end

ns.On("PLAYER_DEAD", function()
  local zone = (ns.World.Zone())
  Mood.Push("shaken", 70, zone and ("died in " .. zone) or "died")
end)
ns.On("PLAYER_LEVEL_UP", function(_, level)
  Mood.Push("elated", 55, "grew stronger")
  Mood.LevelClimb()
  -- A new rank every ten levels: remember where it happened and how it felt.
  level = tonumber(level)
  if not ns.char or not level or (level % 10 ~= 0 and level ~= 60) then return end
  -- The same ladder as the Title (race and faction first), so History and Title agree.
  local who = { class = select(2, U.Call(UnitClass, "player")), race = select(2, U.Call(UnitRace, "player")),
    faction = U.Call(UnitFactionGroup, "player") }
  local ranks = (ns.Compose and ns.Compose.Ranks(who)) or W.RANKS[who.class or ""] or W.RANKS.default
  local band = level >= 60 and 7 or (math.floor(level / 10) + 1)
  ns.char.milestones = ns.char.milestones or {}
  local current = Mood.Current()
  table.insert(ns.char.milestones, {
    level = level, rank = ranks[band], zone = (ns.World.Zone()), t = U.Now(),
    mood = current and not current.key:find("^calm:") and current.title or nil,
  })
end)
ns.On("QUEST_TURNED_IN", function()
  if not ns.char then return end
  Mood.Stir()
  Mood.Push("satisfied", 18, "a job done")
  local st = state()
  table.insert(st.quests, U.Now()); prune(st.quests, 3600)
end)
ns.On("ENCOUNTER_END", function(_, _, name, _, _, success)
  if success == 1 then Mood.Push("triumphant", 60, type(name) == "string" and ("brought down " .. name) or "a great foe fell") end
end)
local foe
ns.On("PLAYER_REGEN_DISABLED", function()
  lowest = 1; fightStart = U.Now()
  foe = nil
  if U.Call(UnitCanAttack, "player", "target") then
    local name = U.Plain(ns.World.Safe(U.Call(UnitName, "target")))
    -- Generic creatures take "a"; bosses, rares and elites are named as they are. Another
    -- player is never named (this reaches the Lately glance): only what they are, "a Horde rogue".
    local kind = ns.World.Safe(U.Call(UnitClassification, "target"))
    local named = kind and kind ~= "normal" and kind ~= "minus" and kind ~= "trivial"
    if U.Call(UnitIsPlayer, "target") then
      local class = ns.World.Safe(select(2, U.Call(UnitClass, "target")))
      class = type(class) == "string" and (class == "DEATHKNIGHT" and "death knight" or class:lower()) or nil
      local faction = ns.World.Safe(U.Call(UnitFactionGroup, "target"))
      name = (type(faction) == "string" and faction ~= "Neutral" and (faction .. " ") or "")
        .. (type(class) == "string" and class:lower() or "enemy")
      named = "player"
    elseif U.Call(UnitPlayerControlled, "target") then
      name = nil   -- another player's pet or demon: its name is its owner's choice
    end
    foe = name and { name = name, named = named == true or nil, player = named == "player" or nil } or nil
  end
  Mood.Sizeup()
end)
local function onHealth(_, unit)
  if unit == "player" then
    local hp, max = ns.World.Safe(U.Call(UnitHealth, "player")), ns.World.Safe(U.Call(UnitHealthMax, "player"))
    if type(hp) == "number" and type(max) == "number" and max > 0 and hp > 0 then
      lowest = math.min(lowest, hp / max)
      -- Low and on the move in a fight: running for it (one more call, only when low).
      if hp / max < 0.25 and fightStart and not Mood.fleeing then
        local speed = U.Call(GetUnitSpeed, "player")
        if type(speed) == "number" and speed > 0 then Mood.fleeing = true end
      end
    end
  elseif type(unit) == "string" and unit:find("^party%d$") then
    -- A companion falls
    ns.partyDead = ns.partyDead or {}
    local dead = ns.World.Safe(U.Call(UnitIsDeadOrGhost, unit)) and true or false
    local name = U.Call(UnitName, unit)
    if dead and name and not ns.partyDead[name] then
      -- The reason is saved with the mood: only a Social Diary friend is named in it.
      local f = Mood.Friend and Mood.Friend(name)
      Mood.Push("sorrowful", 18, "watched " .. (f or "a companion") .. " fall")
      Mood.Push("angry", 10)
    end
    if name then ns.partyDead[name] = dead end
  end
end
-- A companion falls: a hunter grieves, a warlock is merely put out.
local petDead = false
ns.OnUnit("UNIT_HEALTH", "pet", function()
  local dead = ns.World.Safe(U.Call(UnitIsDeadOrGhost, "pet")) and true or false
  if dead and not petDead then
    local name = U.Plain(ns.World.Safe(U.Call(UnitName, "pet"))) or "the pet"
    local class = select(2, U.Call(UnitClass, "player"))
    if class == "HUNTER" then Mood.Push("sorrowful", 30, name .. " fell")
    elseif class == "WARLOCK" then Mood.Push("frustrated", 10, name .. " was banished back") end
  end
  petDead = dead
end)

-- Only these units: the game filters, so the rest of the world's health bars cost nothing.
for _, u in ipairs({ "player", "party1", "party2", "party3", "party4" }) do ns.OnUnit("UNIT_HEALTH", u, onHealth) end
ns.On("PLAYER_REGEN_ENABLED", function()
  if not ns.char or U.Call(UnitIsDeadOrGhost, "player") then return end
  local st = state()
  table.insert(st.fights, U.Now()); prune(st.fights, 900)
  if lowest < 0.25 then Mood.Push("rattled", 40, "a close call") elseif lowest < 0.5 then Mood.Push("rattled", 15, "a hard fight") end
  if fightStart and U.Now() - fightStart > 45 and lowest >= 0.25 then Mood.Push("triumphant", 15, "won a long fight") end
  -- The fight, for the Lately glance.
  ns.char.lastFight = { foe = foe, t = U.Now(), close = lowest < 0.25, long = fightStart and U.Now() - fightStart > 45 }
  lowest, fightStart, foe = 1, nil, nil
  Mood.Stir()
  Mood.Flush()
end)
-- Company: any change to the group (leaving it included) counts as being with people, so
-- the loneliness clock starts when the group breaks up, not when it formed.
ns.On("GROUP_ROSTER_UPDATE", function()
  if ns.char then state().lastSocial = U.Now() end
end)

-- Loot: a rare find thrills, an epic one more so.
local QUALITY_HEX = { a335ee = 4, ["0070dd"] = 3, ff8000 = 5 }
ns.On("CHAT_MSG_LOOT", function(_, msg)
  msg = ns.World.Safe(msg)
  -- Only "You receive loot/item": a roll won says "You won: [x]" and then "You receive
  -- loot: [x]" for the same piece, which would count the find twice (and the roll itself
  -- is felt below).
  if type(msg) ~= "string" or not U.IsMsg(msg, U.RECEIVED, "^You receive") then return end
  local q = tonumber(msg:match("|cnIQ(%d+):"))
  if not q then local hex = msg:match("|cff(%x%x%x%x%x%x)"); q = hex and QUALITY_HEX[hex:lower()] end
  local item = msg:match("%[(.-)%]")
  if q and q >= 4 and item and ns.char then
    -- Remember the great finds (the last five).
    ns.char.finds = ns.char.finds or {}
    table.insert(ns.char.finds, { item = item, quality = q, zone = (ns.World.Zone()), t = U.Now() })
    while #ns.char.finds > 5 do table.remove(ns.char.finds, 1) end
  end
  if q and q >= 4 then Mood.Push("thrilled", 60, item and ("found " .. item) or "a rare find")
  elseif q == 3 then Mood.Push("thrilled", 30, item and ("found " .. item) or "a good find") end
end)

-- Money: a windfall
local lastMoney
ns.On("PLAYER_MONEY", function()
  local m = U.Call(GetMoney)
  if type(m) ~= "number" then return end
  local level = U.Call(UnitLevel, "player") or 1
  if lastMoney and m - lastMoney >= level ^ 2 * 25 then Mood.Push("flush", 35, "came into money") end
  lastMoney = m
end)

-- Duels are handled with the other 0.23.0 signals below (no names but friends').

-- Reputation: rising, falling, a new standing (remembered for History).
-- Reputation: a gentle push at most once per faction every half hour (never from the
-- endless ticks inside a dungeon); reaching a new standing is a big moment, remembered.
local repAt = {}
local STANDINGS = { Honored = true, Revered = true, Exalted = true }
local function standing(msg)
  local args = U.MatchMsg(msg, { "FACTION_STANDING_CHANGED" })
  local word, faction
  if args then word, faction = args[1], args[2] else word, faction = msg:match("^You are now (%a+) with (.-)%.?$") end
  word, faction = U.Standing(word), faction and faction:gsub("%.$", "")
  if not word or not STANDINGS[word] or not ns.char then return false end
  Mood.Push("proud", word == "Exalted" and 50 or 30, word:lower() .. " with " .. faction)
  ns.char.honours = ns.char.honours or {}
  table.insert(ns.char.honours, { standing = word, faction = faction, t = U.Now(), zone = (ns.World.Zone()) })
  while #ns.char.honours > 6 do table.remove(ns.char.honours, 1) end
  return true
end
ns.On("CHAT_MSG_COMBAT_FACTION_CHANGE", function(_, msg)
  msg = ns.World.Safe(msg)
  if type(msg) ~= "string" or standing(msg) then return end
  if U.Call(IsInInstance) then return end
  local inc, dec = U.MatchMsg(msg, { "FACTION_STANDING_INCREASED" }), U.MatchMsg(msg, { "FACTION_STANDING_DECREASED" })
  local up = inc and inc[1] or msg:match("^Reputation with (.-) increased")
  local down = dec and dec[1] or msg:match("^Reputation with (.-) decreased")
  local faction = up or down
  if not faction then return end
  local now = U.Now()
  if repAt[faction] and now - repAt[faction] < 1800 then return end
  repAt[faction] = now
  if up then Mood.Push("proud", 10, "standing with " .. faction) else Mood.Push("ashamed", 12, "lost standing with " .. faction) end
end)
ns.On("CHAT_MSG_SYSTEM", function(_, msg)
  msg = ns.World.Safe(msg)
  if type(msg) == "string" then standing(msg) end
end)
-- A new home: noticed by the hearthstone's bind point changing (works in any language).
local boundTo
function Mood.CheckHome()
  local bind = U.Plain(U.Call(GetBindLocation))
  if bind and boundTo and bind ~= boundTo then Mood.Push("homecoming", 25, "made " .. bind .. " home") end
  boundTo = bind or boundTo
end
ns.On("CHAT_MSG_LOOT", function(_, msg)
  msg = ns.World.Safe(msg)
  local item = U.IsMsg(msg, U.CREATED, "^You create") and msg:match("%[(.-)%]")
  if item then Mood.Push("satisfied", 8, "made " .. item) end
end)


-- Emotes the player uses.
ns.On("CHAT_MSG_TEXT_EMOTE", function(_, msg, sender)
  msg = ns.World.Safe(msg)
  if type(msg) ~= "string" then return end
  local me = U.Call(UnitName, "player")
  sender = ns.World.Safe(sender)
  if not (msg:find("^You ") or (type(sender) == "string" and me and sender:match("^[^%-]+") == me)) then return end
  local lower = msg:lower()
  for name, verbs in pairs(W.EMOTES) do
    for _, v in ipairs(verbs) do
      if lower:find("^you " .. v) then
        if name == "ease" then state().road = math.max(0, (state().road or 0) - 1800) end
        Mood.Push(name, 35, "you " .. v)
        return
      end
    end
  end
end)

ns.On("ZONE_CHANGED_NEW_AREA", function()
  if not ns.char then return end
  local zone = (ns.World.Zone())
  if not zone then return end
  local seen = ns.char.seen
  seen.zones = seen.zones or {}
  local st, now = state(), U.Now()
  if not seen.zones[zone] then
    seen.zones[zone] = now
    -- A dungeon or raid's first time is Mood.CheckInstance's to feel (once, not twice).
    local _, kind = U.Call(GetInstanceInfo)
    if U.Count(seen.zones) > 1 and kind ~= "party" and kind ~= "raid" then
      Mood.Push("wonder", 45, "first time in " .. zone)
      -- Somewhere new after dark is another thing.
      local hour = U.Call(GetGameTime)
      if type(hour) == "number" and (hour >= 21 or hour < 5) and not U.Call(IsResting) then
        Mood.Push("uneasy", 18, "somewhere new, after dark")
      end
    end
  end
  local bind = U.Plain(U.Call(GetBindLocation))
  local home = ns.cache and ns.cache.rpgd and ns.cache.rpgd.homeInn
  local sub = U.Plain(U.Call(GetSubZoneText))
  local isHome = (bind and (zone == bind or sub == bind)) or (home and (zone == home or sub == home))
  if isHome and st.awayFrom and now - st.awayFrom > 3600 then Mood.Push("homecoming", 35, "home again") end
  if isHome then st.awayFrom, st.awayPlayed = nil, 0 elseif not st.awayFrom then st.awayFrom = now end
  Mood.Stir()
end)

-- Running into people you know (Social Diary friends and foes), at most once every half hour
-- per person. Only your target: cheap, and only someone you chose to look at.
local metAt = {}
ns.On("PLAYER_TARGET_CHANGED", function()
  if not ns.db.reactPeople or not U.Call(UnitIsPlayer, "target") then return end
  local name = ns.World.Safe(U.Call(UnitName, "target"))
  if type(name) ~= "string" then return end
  local now = U.Now()
  if metAt[name] and now - metAt[name] < 1800 then return end
  local sd = ns.cache and ns.cache.sd
  for _, f in ipairs(sd and sd.friends or {}) do
    if f.name == name then metAt[name] = now; Mood.Push("elated", 20, "ran into " .. name) return end
  end
  for _, f in ipairs(sd and sd.foes or {}) do
    if f.name == name then metAt[name] = now; Mood.Push("angry", 20, "crossed paths with an old foe") return end
  end
  -- Someone of the other faction (not a duel partner of your own).
  local theirs, mine = ns.World.Safe(U.Call(UnitFactionGroup, "target")), ns.World.Safe(U.Call(UnitFactionGroup, "player"))
  if type(theirs) == "string" and type(mine) == "string" and theirs ~= mine and theirs ~= "Neutral" then
    metAt[name] = now
    -- (The race by the game's own token, "NightElf", so it reads in English on any client.)
    local race = ns.World.Safe(select(2, U.Call(UnitRace, "target")))
    race = type(race) == "string" and W.RACE_NOUN and W.RACE_NOUN[race]
    Mood.Push("tense", 15, "face to face with " .. (race and ("an enemy " .. race) or "the enemy"))
  end
end)

ns.On("ZONE_CHANGED", function()
  if not ns.char then return end
  local sub = U.Plain(U.Call(GetSubZoneText))
  if not sub then return end
  local seen = ns.char.seen
  seen.places = seen.places or {}
  if not seen.places[sub] then
    seen.places[sub] = U.Now()
    if U.Count(seen.places) > 3 then Mood.Push("wonder", 10, "found " .. sub) end
  end
end)

---------------------------------------------------------------------------
-- 0.23.0: more of what the game itself shows, so the mood is lively with no other addon.
-- Other players are never named (and never kept) unless they're Social Diary friends.
-- The combat log only notes things in a few small counters; feelings are pushed once the
-- fight is over (Mood.Flush), never in the middle of one.
---------------------------------------------------------------------------
local myGUID
local function me()
  if not myGUID then myGUID = U.Call(UnitGUID, "player") end
  return myGUID
end
function Mood.ResetGUID() myGUID = nil end

-- A Social Diary friend's first name, or nil for anyone else.
local function friend(name)
  if type(name) ~= "string" or not (ns.db and ns.db.nameFriends) then return nil end
  local short = name:match("^[^%-]+")
  local sd = ns.cache and ns.cache.sd
  for _, f in ipairs(sd and sd.friends or {}) do if f.name == short then return short end end
  return nil
end
Mood.Friend = friend

-- A game message format ("%s won: %s") as a Lua pattern, the English one if the game has none.
local function pattern(global, fallback, open)
  local fmt = type(_G[global]) == "string" and _G[global] or fallback
  fmt = fmt:gsub("%%%d%$", "%%")
  fmt = fmt:gsub("([%(%)%.%[%]%*%+%-%?%^%$])", "%%%1")
  fmt = fmt:gsub("%%s", "(.-)"):gsub("%%d", "(%%d+)")
  return "^" .. fmt .. (open and "" or "$")
end
Mood.Pattern = pattern

local function hasFlag(flags, bit)
  return type(flags) == "number" and math.floor(flags / bit) % 2 == 1
end
local TYPE_PLAYER, REACTION_HOSTILE = 0x400, 0x40

local function inCombat() return U.Call(InCombatLockdown) or U.Call(UnitAffectingCombat, "player") end

-- Something happened: boredom resets.
function Mood.Stir() if ns.char then state().stirred = U.Now() end end

-- What the combat log noticed, waiting for the fight to end.
local pend = { healers = {}, buffers = {}, crits = 0, run = 0 }
Mood.pending = pend
local helpedBy = {}         -- GUID -> when they last helped (this session only, never saved)
local lastHostileHit = 0    -- an enemy player's blow on you
local lastKillAt = 0
local foeGUID, foeSize

-- The foe at the start of a fight: how it measures up.
local function greyGap(level)
  if level <= 5 then return 5 end
  if level <= 39 then return 5 + math.floor(level / 10) end
  return 1 + math.floor(level / 5)
end
function Mood.Sizeup()
  Mood.fleeing = false
  pend.run = 0
  foeGUID, foeSize = nil, nil
  if not U.Call(UnitCanAttack, "player", "target") or U.Call(UnitIsPlayer, "target") then return end
  local lvl, mine = U.Call(UnitLevel, "target"), U.Call(UnitLevel, "player")
  if type(lvl) ~= "number" or type(mine) ~= "number" then return end
  foeGUID = U.Call(UnitGUID, "target")
  local kind = U.Call(UnitClassification, "target")
  if lvl < 0 or kind == "worldboss" then foeSize = "skull"
  elseif lvl - mine >= 4 or (lvl - mine >= 2 and (kind == "elite" or kind == "rareelite")) then foeSize = "red"
  elseif mine - lvl > greyGap(mine) then foeSize = "grey" end
end
ns.On("PLAYER_TARGET_CHANGED", function() if fightStart and not foeGUID then Mood.Sizeup() end end)

-- The combat log: one call, two comparisons, and out for anything not about you.
local DAMAGE = { SWING_DAMAGE = 18, SPELL_DAMAGE = 21, RANGE_DAMAGE = 21 }
local HURT = { SWING_DAMAGE = true, SPELL_DAMAGE = true, RANGE_DAMAGE = true, SPELL_PERIODIC_DAMAGE = true }
local function onLog(_, sub, _, src, _, srcFlags, _, dest, _, _, _, a12, a13, a14, a15, ...)
  local mine = me()
  if not mine or (src ~= mine and dest ~= mine) then return end
  if dest == mine and src ~= mine then
    if HURT[sub] then
      if hasFlag(srcFlags, TYPE_PLAYER) and hasFlag(srcFlags, REACTION_HOSTILE) then lastHostileHit = U.Now() end
    elseif sub == "SPELL_HEAL" then
      if src and (a15 or 0) > (select(1, ...) or 0) then pend.healers[src] = true end
    elseif sub == "SPELL_AURA_APPLIED" then
      if a15 == "BUFF" and src and not hasFlag(srcFlags, REACTION_HOSTILE) then pend.buffers[src] = true
      elseif a15 == "DEBUFF" and type(a13) == "string" and W.CROWD_CONTROL[a13] then pend.cc = W.CROWD_CONTROL[a13] end
    elseif sub == "ENVIRONMENTAL_DAMAGE" and type(a12) == "string" then
      local kind = a12:upper()
      if kind == "FALLING" then pend.fall = (pend.fall or 0) + (tonumber(a13) or 0)
      elseif kind == "DROWNING" or kind == "FATIGUE" then pend.scare = kind end
    end
  end
  if src == mine then
    if sub == "PARTY_KILL" then
      lastKillAt = U.Now()
      if dest and dest == foeGUID and foeSize then pend.kill = foeSize; foeGUID = nil end
    elseif DAMAGE[sub] then
      local crit = select(DAMAGE[sub] - 11, a12, a13, a14, a15, ...)
      if crit then pend.run = pend.run + 1; if pend.run >= 3 then pend.crits = pend.crits + 1; pend.run = 0 end
      else pend.run = 0 end
    end
  end
end
ns.On("COMBAT_LOG_EVENT_UNFILTERED", function()
  onLog(U.CallAll(U.CombatLogFn()))
end)

-- Helpers count once each in half an hour, so a healer's every spell isn't a new kindness.
local function newHelpers(set, now)
  local n = 0
  for guid in pairs(set) do
    if not helpedBy[guid] or now - helpedBy[guid] > 1800 then n = n + 1 end
    helpedBy[guid] = now
    set[guid] = nil
  end
  return n
end

local function pushAll(list, why)
  for _, p in ipairs(list or {}) do Mood.Push(p[1], p[2], p[3] or why) end
end

-- What the fight left behind (after combat, or on the next tick).
function Mood.Flush()
  if not ns.char or inCombat() then return end
  local now = U.Now()
  local healed, blessed = newHelpers(pend.healers, now), newHelpers(pend.buffers, now)
  if healed > 0 then
    Mood.Push("grateful", math.min(40, 18 + 8 * (healed - 1)),
      healed == 1 and "someone tended {their} wounds" or (U.Number(healed) .. " people tended {their} wounds"))
  elseif blessed > 0 then
    Mood.Push("grateful", math.min(25, 10 + 5 * (blessed - 1)),
      blessed == 1 and "a blessing from a stranger" or ("blessings from " .. U.Number(blessed) .. " people"))
  end
  if pend.cc then pushAll(W.CC_MOOD[pend.cc]); pend.cc = nil end
  if pend.crits > 0 then
    Mood.Push("smug", math.min(45, 22 + 10 * (pend.crits - 1)), "a run of telling blows")
    Mood.Push("fierce", 10)
    pend.crits = 0
  end
  if pend.kill == "skull" or pend.kill == "red" then
    Mood.Push("proud", pend.kill == "skull" and 45 or 30, "brought down something far stronger")
    Mood.Push("triumphant", 20)
  elseif pend.kill == "grey" then
    local st = state()
    st.greys = st.greys or {}
    table.insert(st.greys, now); prune(st.greys, 1800)
    if #st.greys >= 5 then Mood.Push("bored", 8 + 2 * #st.greys, "nothing here is a match for {them} now") end
  end
  pend.kill = nil
  if pend.fall then
    local max = U.Call(UnitHealthMax, "player")
    local share = type(max) == "number" and max > 0 and pend.fall / max or 0
    if share >= 0.25 and not U.Call(UnitIsDeadOrGhost, "player") then
      Mood.Push("rattled", share >= 0.6 and 40 or 25, "a long fall")
      if share >= 0.6 then Mood.Push("shaken", 15) end
    end
    pend.fall = nil
  end
  if pend.scare then
    Mood.Push("shaken", 25, pend.scare == "DROWNING" and "nearly drowned" or "nearly lost in deep water")
    pend.scare = nil
  end
  if Mood.fleeing then
    if now - lastKillAt > 10 then
      Mood.Push("humbled", 28, "ran for {their} life")
      Mood.Push("rattled", 12)
    end
    Mood.fleeing = false
  end
end

-- Killed by an enemy player: bitter in the open world, part of the war on a battlefield.
ns.On("PLAYER_DEAD", function()
  if U.Now() - lastHostileHit > 10 then return end
  local _, kind = U.Call(IsInInstance)
  if kind == "pvp" or kind == "arena" then Mood.Push("bitter", 15, "fell to the enemy in battle")
  else Mood.Push("bitter", 45, "cut down by the enemy"); Mood.Push("humbled", 15) end
  lastHostileHit = 0
end)

-- Brought back by someone.
ns.On("RESURRECT_REQUEST", function(_, name)
  local f = friend(ns.World.Safe(name))
  Mood.Push("grateful", 45, f and (f .. " came back for {them}") or "someone came back for {them}")
end)

-- Other players' emotes aimed at you ("Mirelle waves at you."). Names are kept only for a
-- ten-minute throttle in memory, hashed, and shown only for friends.
local emotedAt = {}
ns.On("CHAT_MSG_TEXT_EMOTE", function(_, msg, sender)
  msg, sender = ns.World.Safe(msg), ns.World.Safe(sender)
  if type(msg) ~= "string" or type(sender) ~= "string" or msg:find("^You ") then return end
  local myName = U.Call(UnitName, "player")
  if myName and sender:match("^[^%-]+") == myName then return end
  local lower = " " .. msg:lower() .. " "
  if not lower:find("[^%a]you[^%a]") then return end
  local now, key = U.Now(), U.Hash(sender)
  if emotedAt[key] and now - emotedAt[key] < 600 then return end
  for _, e in ipairs(W.EMOTES_AT_YOU) do
    if lower:find(e[1], 1, true) then
      emotedAt[key] = now
      local f = friend(sender)
      Mood.Push(e[2], f and e[3] + 10 or e[3], f and (f .. " " .. e[5]) or e[4])
      state().lastSocial = now
      return
    end
  end
end)

-- Loot rolls: won, or lost after asking for it (no winner named).
local rolling = {}
local P_WON, P_OTHER = pattern("LOOT_ROLL_YOU_WON", "You won: %s"), pattern("LOOT_ROLL_WON", "%s won: %s")
local P_NEED = pattern("LOOT_ROLL_NEED_SELF", "You have selected Need for: %s")
local P_GREED = pattern("LOOT_ROLL_GREED_SELF", "You have selected Greed for: %s")
local P_PASS = pattern("LOOT_ROLL_PASSED_SELF", "You passed on: %s")
local function itemOf(s) return type(s) == "string" and (s:match("%[(.-)%]") or U.Plain(s)) or nil end
ns.On("CHAT_MSG_LOOT", function(_, msg)
  msg = ns.World.Safe(msg)
  if type(msg) ~= "string" then return end
  local item = itemOf(msg:match(P_WON))
  if item then
    Mood.Push("smug", rolling[item] == "need" and 30 or 22, "won the roll for " .. item)
    rolling[item] = nil
    return
  end
  item = itemOf(msg:match(P_NEED))
  if item then rolling[item] = "need" return end
  item = itemOf(msg:match(P_GREED))
  if item then rolling[item] = "greed" return end
  item = itemOf(msg:match(P_PASS))
  if item then rolling[item] = nil return end
  local _, lost = msg:match(P_OTHER)
  lost = itemOf(lost)
  if lost and rolling[lost] then
    Mood.Push("bitter", rolling[lost] == "need" and 25 or 12, "lost the roll for " .. lost)
    rolling[lost] = nil
  end
end)

-- Duels ("X has defeated Y in a duel", "X has fled from Y in a duel").
local P_DUEL_KO = pattern("DUEL_WINNER_KNOCKOUT", "%1$s has defeated %2$s in a duel", true)
local P_DUEL_RUN = pattern("DUEL_WINNER_RETREAT", "%2$s has fled from %1$s in a duel", true)
ns.On("CHAT_MSG_SYSTEM", function(_, msg)
  msg = ns.World.Safe(msg)
  if type(msg) ~= "string" then return end
  local winner, loser = msg:match(P_DUEL_KO)
  if not winner then
    local fled, other = msg:match(P_DUEL_RUN)
    if fled then winner, loser = other, fled end
  end
  if not winner then return end
  local myName = U.Call(UnitName, "player")
  winner, loser = winner:match("^[^%-]+"), loser:match("^[^%-]+")
  if winner == myName then
    local f = friend(loser)
    Mood.Push("smug", 30, f and ("bested " .. f .. " in a duel") or "won a duel")
    Mood.Push("proud", 10)
  elseif loser == myName then
    local f = friend(winner)
    Mood.Push("humbled", 30, f and ("lost a duel to " .. f) or "lost a duel")
    Mood.Push("bitter", 8)
  end
end)

-- A job failed or given up.
local P_QFAIL = pattern("ERR_QUEST_FAILED_S", "%s failed.")
local failedAt = {}
local function failed(msg)
  msg = ns.World.Safe(msg)
  local args = U.MatchMsg(msg, { "ERR_QUEST_FAILED_S" })
  local title = type(msg) == "string" and U.Plain(args and args[1] or msg:match(P_QFAIL))
  if not title or (failedAt[title] and U.Now() - failedAt[title] < 10) then return end
  failedAt[title] = U.Now()
  Mood.Push("bitter", 22, "failed at \"" .. title .. "\"")
  Mood.Push("humbled", 10)
end
ns.On("CHAT_MSG_SYSTEM", function(_, msg) failed(msg) end)
ns.On("UI_INFO_MESSAGE", function(_, a, b) failed(type(b) == "string" and b or a) end)
function Mood.Abandoned(title)
  title = U.Plain(title)
  Mood.Push("humbled", 12, title and ("gave up on \"" .. title .. "\"") or "gave up on a job")
end
if type(_G.AbandonQuest) == "function" then
  U.Call(hooksecurefunc, "AbandonQuest", function() Mood.Abandoned(U.Call(GetAbandonQuestName)) end)
end

-- Honourable kills: a little pride, throttled.
local honourAt = 0
ns.On("CHAT_MSG_COMBAT_HONOR_GAIN", function()
  local now = U.Now()
  if now - honourAt < 120 then return end
  honourAt = now
  Mood.Push("proud", 14, "an honourable kill")
  Mood.Push("fierce", 10)
end)

-- Holding breath, deep water.
local breathAt
ns.On("MIRROR_TIMER_START", function(_, timer)
  if timer == "BREATH" then breathAt = U.Now()
  elseif timer == "EXHAUSTION" then Mood.Push("uneasy", 22, "out too far in deep water") end
end)
ns.On("MIRROR_TIMER_STOP", function(_, timer)
  if timer == "BREATH" and breathAt and U.Now() - breathAt >= 45 then Mood.Push("rattled", 20, "came up for air just in time") end
  if timer == "BREATH" then breathAt = nil end
end)

-- The pet's temper.
local petMood
ns.OnUnit("UNIT_HAPPINESS", "pet", function()
  local h = U.Call(GetPetHappiness)
  local name = U.Plain(U.Call(UnitName, "pet")) or "the pet"
  if h == 1 and petMood and petMood > 1 then Mood.Push("worried", 22, name .. " is going hungry")
  elseif h == 3 and petMood and petMood < 3 then Mood.Push("cheerful", 12, name .. " is content again") end
  if type(h) == "number" then petMood = h end
end)

-- Learning: one push for a visit to the trainer, however many lessons.
local learnt = { n = 0, t = 0 }
function Mood.Learned(spellID)
  local now = U.Now()
  if now - learnt.t > 60 then learnt.n = 0 end
  learnt.n, learnt.t = learnt.n + 1, now
  local name = U.Plain(U.Call(GetSpellInfo, spellID))
  if learnt.n == 1 then Mood.Push("satisfied", 14, name and ("learned " .. name) or "learned something new")
  else Mood.Push("satisfied", 4, "learned " .. U.Number(learnt.n) .. " new things") end
  if learnt.n == 1 then Mood.Push("eager", 10) end
end
-- LEARNED_SPELL_IN_TAB on older clients; Classic Era has LEARNED_SPELL_IN_SKILL_LINE (the spell first in both).
for _, e in ipairs({ "LEARNED_SPELL_IN_TAB", "LEARNED_SPELL_IN_SKILL_LINE" }) do ns.On(e, function(_, id) Mood.Learned(id) end) end

-- A craft getting better, and a new rank in it (75, 150, 225, 300).
local P_SKILL = pattern("SKILL_RANK_UP", "Your skill in %s has increased to %d.")
local skillAt = 0
local RANK_AT = { [75] = true, [150] = true, [225] = true, [300] = true }
ns.On("CHAT_MSG_SKILL", function(_, msg)
  msg = ns.World.Safe(msg)
  if type(msg) ~= "string" then return end
  local skill, value = msg:match(P_SKILL)
  value = tonumber(value)
  if skill and value and RANK_AT[value] then
    Mood.NoteCraft(U.Plain(skill), value)
    Mood.Push("accomplished", 30, U.Plain(skill) .. " up to " .. value)
    Mood.Push("proud", 15)
    return
  end
  local now = U.Now()
  if now - skillAt < 300 then return end
  skillAt = now
  Mood.Push("satisfied", 8, skill and ("getting better at " .. U.Plain(skill)) or "getting better at a craft")
end)

-- A level after a long climb.
function Mood.LevelClimb()
  if not ns.char then return end
  local st = state()
  local played = st.played or 0
  local climb = played - (st.levelPlayed or played)
  st.levelPlayed = played
  if climb >= 3 * 3600 then
    Mood.Push("proud", 35, "a long climb, over at last")
    Mood.Push("satisfied", 20)
  end
end

-- A new mount, the first time it's ridden (none counted on the very first look).
function Mood.CheckMount(world)
  if not ns.char or not world or not world.mounted then return end
  local seen = ns.char.seen
  local first = not seen.mounts
  seen.mounts = seen.mounts or {}
  for name in pairs(world.auras and world.auras.names or {}) do
    for _, m in ipairs(W.MOUNTS) do
      if name:find(m[1]) then
        if not seen.mounts[name] then
          seen.mounts[name] = U.Now()
          if not first then Mood.Push("cheerful", 40, "a new mount: " .. name); Mood.Push("proud", 15) end
        end
        return
      end
    end
  end
end

-- Back after days away: missed the road.
function Mood.Welcome()
  local st, now = state(), U.Now()
  st.session = 0
  st.afk = 0
  if st.levelPlayed == nil then st.levelPlayed = st.played or 0 end
  local away = st.lastSeen and now - st.lastSeen or 0
  if away >= 3 * 86400 then
    local days = math.floor(away / 86400)
    Mood.Push("cheerful", 40, "back on the road after " .. (days >= 14 and "weeks" or (U.Number(days) .. " days")))
    Mood.Push("eager", 20)
  end
  st.lastSeen = now
end

-- The highest trait, from Auto TRP's own reading when RPG Dialogue isn't there.
function Mood.TopTrait()
  local t = traits()
  local best, n
  for k, v in pairs(t) do
    if type(v) == "number" and v >= 3 and W.CALM[k] and (not n or v > n or (v == n and k < best)) then best, n = k, v end
  end
  return best
end

-- The moment, from the game alone: the hour, a long session, idleness, home, the season.
function Mood.ScoresMore(world, add, st, now)
  -- The hour (in the world).
  local hour = world.hour
  if hour and hour >= 0 and hour < 4 and not world.instance then add("exhausted", 12, "the small hours") end
  if world.dawn and not world.indoors then add("cheerful", 10, "early light") end
  -- A long session.
  local hours = (st.session or 0) / 3600
  if hours >= 3 then
    add("exhausted", math.min(60, 18 + 12 * (hours - 3)), "on the go for " .. U.Number(math.floor(hours)) .. " hours")
  end
  -- Idle: away from the keyboard, or nothing happening for a long while.
  local afk = st.afk or 0
  if world.away and afk >= 600 then
    add("bored", math.min(50, 15 + (afk - 600) / 60 * 2), "idle " .. U.Number(math.floor(afk / 60)) .. " minutes")
  elseif not world.resting and not world.grouped and not world.instance and not world.combat then
    local quiet = now - (st.stirred or now)
    if quiet >= 2700 and (st.session or 0) >= 2700 then add("bored", math.min(35, 12 + (quiet - 2700) / 300), "nothing much happening") end
  end
  -- Far from home a long while.
  local away = (st.awayPlayed or 0) / 3600
  if away >= 2 and not world.resting then
    local v = U.Clamp(10 + 8 * (away - 2), 0, 40) + (world.night and 8 or 0)
    if world.grouped then v = v / 2 end
    add("homesick", v, world.bind and ("a long way from " .. world.bind) or "a long way from home")
  end
  -- Well rested.
  if type(world.rested) == "number" and world.rested > 0 and (world.level or 60) < 60 then
    local max = U.Call(UnitXPMax, "player")
    if type(max) == "number" and max > 0 and world.rested >= max * 1.5 - 1 then add("cheerful", 14, "well rested") end
  end
  -- The pet's temper (the live signal for others is above; hunters only).
  if world.petHappy == 3 then add("cheerful", 6) end
  -- The season, beyond the festive mood.
  local fm = world.festival and W.FESTIVAL_MOODS[world.festival]
  if fm then
    for _, f in ipairs(fm) do
      if (f.when == "night" and world.night) or (f.when == "alone" and not world.grouped) or not f.when then
        add(f[1], f[2], f[3])
      end
    end
  end
end

---------------------------------------------------------------------------
-- Every tick: road-weariness, and news from the other addons.
---------------------------------------------------------------------------
local function sumStanding(rpgd)
  local n = 0
  for _, t in ipairs(rpgd.towns) do n = n + t.value end
  return n
end

-- Compares a number with what it was last tick and calls back on a change.
local function watch(seen, key, value, onChange)
  if value == nil then return end
  local before = seen[key]
  seen[key] = value
  if before ~= nil and value ~= before then onChange(value - before) end
end

-- Time on the road (called by the ticker only).
function Mood.Road(seconds)
  if not ns.char then return end
  local st = state()
  if U.Call(IsResting) then
    st.road = math.max(0, (st.road or 0) - seconds * 6)
  else
    st.road = (st.road or 0) + seconds
  end
  -- Time played (this session and in all), time away from home, time idle.
  st.session = (st.session or 0) + seconds
  st.played = (st.played or 0) + seconds
  st.lastSeen = U.Now()
  if st.awayFrom then st.awayPlayed = (st.awayPlayed or 0) + seconds end
  if U.Call(UnitIsAFK, "player") then st.afk = (st.afk or 0) + seconds
  elseif (st.afk or 0) > 0 then
    if st.afk >= 1800 then Mood.Push("bored", 20, "idle a long while") end
    st.afk = 0
  end
end

function Mood.Tick()
  Mood.Road(Mood.TICK)
  Mood.Watch()
end

-- News from the other addons since last time (safe to call any time).
function Mood.Watch()
  if not ns.char then return end
  Mood.Flush()
  Mood.CheckMount(ns.cache and ns.cache.world)
  local st = state()
  local seen = ns.char.seen
  local rpgd = ns.cache and ns.cache.rpgd
  if rpgd then
    watch(seen, "conversations", rpgd.conversations, function(d)
      if d > 0 then Mood.Push("sociable", math.min(24, d * 8), "talking with people"); st.lastSocial = U.Now() end
    end)
    local beats = 0
    for _, t in ipairs(rpgd.threads) do beats = beats + t.beats end
    watch(seen, "beats", beats, function(d) if d > 0 then Mood.Push("intrigued", 30, "heard something that matters") end end)
    watch(seen, "cleared", #rpgd.cleared, function(d) if d > 0 then Mood.Push("triumphant", 50, "cleared " .. U.Mid(rpgd.cleared[1].name)) end end)
    watch(seen, "light", math.floor(rpgd.align.light), function(d)
      if d <= -2 then Mood.Push("conflicted", 30, "did something dark") elseif d >= 2 then Mood.Push("righteous", 25, "did the right thing") end
    end)
    watch(seen, "honor", math.floor(rpgd.align.honor), function(d)
      if d <= -2 then Mood.Push("conflicted", 20, "told a lie") end
    end)
    -- A new friend or a new rival, not a point of affinity either way (a friend slipping
    -- from 3 to 2 is no falling-out).
    watch(seen, "friendsN", #rpgd.friends, function(d)
      if d > 0 then Mood.Push("sociable", 10, "made a friend") end
    end)
    watch(seen, "rivalsN", #rpgd.rivals, function(d)
      if d > 0 then Mood.Push("angry", 12, "a falling-out") end
    end)
    watch(seen, "standing", math.floor(sumStanding(rpgd)), function(d)
      if d >= 3 then Mood.Push("proud", 30, "earned some goodwill") elseif d <= -3 then Mood.Push("ashamed", 30, "lost some goodwill") end
    end)
    watch(seen, "letters", rpgd.lettersArrived, function(d) if d > 0 then Mood.Push("newsy", 35, "a letter came") end end)
    watch(seen, "lies", rpgd.liesExposed, function(d) if d > 0 then Mood.Push("ashamed", 35, "caught in a lie") end end)
    watch(seen, "deathsRPGD", rpgd.deathCount, function() end)
  end
  -- Without RPG Dialogue, Auto TRP's own reading: a story moving on, a town warming to
  -- you, someone you keep going back to, kindness to strangers.
  local own = not rpgd and ns.cache and ns.cache.self
  if own then
    local beats = 0
    for _, t in ipairs(own.threads) do beats = beats + t.beats end
    watch(seen, "ownBeats", beats, function(d) if d > 0 then Mood.Push("intrigued", 20, "a story moved on") end end)
    watch(seen, "ownResolved", (function() local n = 0 for _, t in ipairs(own.threads) do if t.state == "resolved" then n = n + 1 end end return n end)(),
      function(d) if d > 0 then Mood.Push("proud", 35, "saw a story through") end end)
    watch(seen, "ownStanding", math.floor(sumStanding(own) / 10), function(d) if d > 0 then Mood.Push("proud", 15, "earned some goodwill") end end)
    watch(seen, "ownFriends", #own.friends, function(d) if d > 0 then Mood.Push("sociable", 10, "a familiar face") end end)
    watch(seen, "ownLight", math.floor(own.align.light / 5), function(d) if d > 0 then Mood.Push("righteous", 15, "did some good") end end)
  end
  local chron = ns.cache and ns.cache.chronicle
  if chron then
    watch(seen, "goalsDone", chron.goalsDone, function(d) if d > 0 then Mood.Push("elated", 40, "reached a goal") end end)
    watch(seen, "rares", chron.rares, function(d) if d > 0 then Mood.Push("thrilled", 25, "spotted a rare beast") end end)
  end
  -- A name earned: proud, and a quiet line in your own chat (never sent to anyone).
  if ns.Compose and ns.Compose.NoticeNames then
    for _, e in ipairs(ns.Compose.NoticeNames()) do
      Mood.Push("proud", 40, "came to be called " .. e.nick)
      if not ns.db.quiet then
        local worn = ns.Compose.Earned()
        local still = worn and worn.key ~= e.key and (" You still go by \"" .. worn.nick .. "\"; |cffffd100/atrp names|r to choose.") or ""
        ns.Print("|cffd0d0ffA name has stuck: \"" .. e.nick .. "\" (" .. e.deed:gsub("^%u", string.lower) .. ")."
          .. (e.motto and (" The saying that came with it: \"" .. e.motto .. "\"") or "") .. "|r" .. still)
      end
    end
  end
end

ns.Listen("LOGIN", function()
  local st = state()
  st.t = st.t and st.t > 0 and st.t or U.Now()
  -- Time logged out isn't time spent alone.
  st.lastSocial = U.Now()
  lastMoney = U.Call(GetMoney)
  Mood.Welcome()
end)

---------------------------------------------------------------------------
-- The mood journal: each real day's feelings and places, kept for two weeks, so History
-- can say how the last few days have gone.
---------------------------------------------------------------------------
Mood.KEEP_DAYS = 14

local function today(offset)
  local t = U.Now() - (offset or 0) * 86400
  return date and date("%Y-%m-%d", t) or tostring(math.floor(t / 86400))
end
Mood.Day = today

function Mood.Log(current, world)
  if not ns.char or not current then return end
  ns.char.days = ns.char.days or {}
  local days = ns.char.days
  local key = today()
  local d = days[key]
  if not d then
    d = { moods = {}, zones = {} }
    days[key] = d
    -- Forget the oldest days.
    local list = {}
    for k in pairs(days) do list[#list + 1] = k end
    table.sort(list)
    for i = 1, #list - Mood.KEEP_DAYS do days[list[i]] = nil end
  end
  if not current.key:find("^calm:") then d.moods[current.key] = (d.moods[current.key] or 0) + 1 end
  if world and world.zone then d.zones[world.zone] = (d.zones[world.zone] or 0) + 1 end
end

local function most(t)
  local best, n
  for k, v in pairs(t or {}) do if not n or v > n or (v == n and k < best) then best, n = k, v end end
  return best
end

-- { { label = "today", mood = "downcast", zone = "Duskwood" }, ... } newest first.
function Mood.RecentDays(count)
  local out = {}
  local days = ns.char and ns.char.days or {}
  local labels = { [0] = "today", [1] = "yesterday", [2] = "the day before" }
  local weekday = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" }
  for i = 0, (count or 3) - 1 do
    local d = days[today(i)]
    if d then
      local m = most(d.moods)
      if m or most(d.zones) then
        local wd = date and tonumber(date("%w", U.Now() - i * 86400))
        out[#out + 1] = { label = labels[i] or (wd and ("on " .. weekday[wd + 1])) or (i .. " days ago"), mood = m, zone = most(d.zones) }
      end
    end
  end
  return out
end

-- A quiet line in your own chat when your mood turns (never sent to anyone).
local lastNoteKey, lastNoteAt = nil, 0
function Mood.Note(current)
  if not ns.db or not ns.db.moodNotes or ns.db.quiet or not current then return end
  if current.key:find("^calm:") or current.key == lastNoteKey then return end
  local now = U.Now()
  if lastNoteKey ~= nil and now - lastNoteAt < 300 then return end
  local first = lastNoteKey == nil
  lastNoteKey, lastNoteAt = current.key, now
  if first then return end   -- not on login
  local why = current.reasons and current.reasons[1]
  ns.Print("|cffd0d0ffYou feel " .. U.LowerFirst(current.adj or current.title) .. (why and (": " .. why) or "") .. ".|r")
end

---------------------------------------------------------------------------
-- Firsts and milestones: a dungeon or raid entered for the first time, a battleground won
-- or lost, a new rank in a craft, a long flight. Each is remembered for History's annals.
---------------------------------------------------------------------------
-- The first time inside: { [instance name] = { t, kind } }. Started from Auto TRP's own
-- record of the places entered (Sources/Deeds.lua), so a dungeon known before this record
-- began isn't a first time again, and keeps the day it really was.
local function instancesSeen()
  if type(ns.char.instances) ~= "table" then
    local seen = {}
    local d = ns.char.deeds and ns.char.deeds.instances
    for name, v in pairs(type(d) == "table" and d or {}) do
      if type(v) == "table" and (v.kind == "party" or v.kind == "raid") and tonumber(v.t) then
        seen[name] = { t = v.t, kind = v.kind, seeded = true }   -- told already, as a land reached
      end
    end
    ns.char.instances = seen
  end
  return ns.char.instances
end
function Mood.CheckInstance()
  if not ns.char then return end
  local name, kind = U.Call(GetInstanceInfo)
  name = U.Plain(name)
  if not name or (kind ~= "party" and kind ~= "raid") then return end
  local seen = instancesSeen()
  if seen[name] then return end
  seen[name] = { t = U.Now(), kind = kind }
  Mood.Push("wonder", kind == "raid" and 40 or 30, "the first time inside " .. U.Mid(name))
end
ns.On("PLAYER_ENTERING_WORLD", function() Mood.CheckInstance() end)
ns.On("ZONE_CHANGED_NEW_AREA", function() Mood.CheckInstance() end)

-- A battleground's end, won or lost: Sources/Life.lua counts it once per battleground and
-- calls this. The first win is kept for History's annals.
function Mood.Battle(name, won)
  if not ns.char then return end
  local bg = type(ns.char.battles) == "table" and ns.char.battles or {}
  ns.char.battles = bg
  if won then
    if not bg.firstWin then bg.firstWin = { t = U.Now(), zone = U.Plain(name) } end
    Mood.Push("triumphant", 45, "a battleground won")
  else
    Mood.Push("frustrated", 30, "a battleground lost")
  end
  if ns.UI and ns.UI.Poke then ns.UI.Poke(true) end
end

-- A craft reaching a new rank (75, 150, 225, 300), kept once for History's annals; the
-- feeling itself is the CHAT_MSG_SKILL handler's above.
Mood.CRAFT_STEPS = RANK_AT
function Mood.NoteCraft(skill, rank)
  if not ns.char or type(skill) ~= "string" or not RANK_AT[rank] or not W.PROF_NOUN[skill:lower()] then return end
  ns.char.crafts = type(ns.char.crafts) == "table" and ns.char.crafts or {}
  local key = skill:lower() .. ":" .. rank
  if not ns.char.crafts[key] then ns.char.crafts[key] = { t = U.Now(), skill = skill, rank = rank } end
end

-- A long flight: stiff and tired on landing.
local flightStart
ns.On("PLAYER_CONTROL_LOST", function() ns.After(1, function() if U.Call(UnitOnTaxi, "player") then flightStart = U.Now() end end) end)
ns.On("PLAYER_CONTROL_GAINED", function()
  if not flightStart then return end
  local took = U.Now() - flightStart
  flightStart = nil
  if took >= 180 then Mood.Push("weary", math.min(25, 8 + took / 30), "a long flight") end
end)
