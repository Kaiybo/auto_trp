-- Auto TRP: namespace, events, saved data, small helpers.
-- Auto TRP reads RPG Dialogue, Social Diary and Chronicle (never writes to them) and writes
-- only to the Total RP 3 profile it was given (see TRP.lua for the safety rules).
local addonName, ns = ...

ns.name = addonName
ns.VERSION = "0.25.0"

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local frame = CreateFrame("Frame")
local handlers = {}

-- Event payloads can carry Midnight-era "secret" values (combat, chat, units): testing or
-- comparing one taints the add-on, so handlers only ever see them as nil.
local function unsecret(v)
  local fn = _G.issecretvalue
  if v ~= nil and type(fn) == "function" then
    local ok, secret = pcall(fn, v)
    if not ok or secret then return nil end
  end
  return v
end
ns.Unsecret = unsecret

local function scrub(...)
  local n = select("#", ...)
  if n == 0 then return end
  -- Clients without secret values (the classic era) pass the payload on as it is: no table
  -- per event and handler.
  if type(_G.issecretvalue) ~= "function" then return ... end
  local t = { ... }
  for i = 1, n do t[i] = unsecret(t[i]) end
  return unpack(t, 1, n)
end

-- Events a client won't let an addon register. Asking anyway is refused, and the game puts
-- up its "blocked from an action only available to the Blizzard UI" warning on every load.
-- Clients with secret values (the Midnight era) keep the combat log to themselves: what
-- Auto TRP reads from it is simply not counted there.
ns.RESTRICTED_EVENTS = { COMBAT_LOG_EVENT_UNFILTERED = true, COMBAT_LOG_EVENT = true }
function ns.Restricted(event)
  return ns.RESTRICTED_EVENTS[event] and type(_G.issecretvalue) == "function" or false
end

function ns.On(event, fn)
  if ns.Restricted(event) then return false end
  local list = handlers[event]
  if not list then
    if not pcall(frame.RegisterEvent, frame, event) then return false end
    list = {}
    handlers[event] = list
  end
  list[#list + 1] = fn
  return true
end

local function dispatch(event, list, ...)
  for i = 1, #list do
    local ok, err = pcall(list[i], event, ...)
    if not ok then ns.Error(event, err) end
  end
end
-- The payload is scrubbed once per event, not once per handler.
frame:SetScript("OnEvent", function(_, event, ...)
  local list = handlers[event]
  if not list then return end
  dispatch(event, list, scrub(...))
end)

-- Unit events for one unit only (the game filters, so other units cost nothing).
function ns.OnUnit(event, unit, fn)
  local f = CreateFrame("Frame")
  if not pcall(f.RegisterUnitEvent, f, event, unit) then
    return ns.On(event, function(_, u, ...) if u == unit then fn(event, u, ...) end end) -- already scrubbed
  end
  f:SetScript("OnEvent", function(_, e, ...)
    local ok, err = pcall(fn, e, scrub(...))
    if not ok then ns.Error(e, err) end
  end)
  return true
end

-- Internal messages between our own files.
local listeners = {}
function ns.Listen(msg, fn)
  listeners[msg] = listeners[msg] or {}
  table.insert(listeners[msg], fn)
end
function ns.Fire(msg, ...)
  for _, fn in ipairs(listeners[msg] or {}) do
    local ok, err = pcall(fn, ...)
    if not ok then ns.Error(msg, err) end
  end
end

function ns.After(seconds, fn)
  if C_Timer and C_Timer.After then
    C_Timer.After(seconds, function()
      local ok, err = pcall(fn)
      if not ok then ns.Error("timer", err) end
    end)
  end
end

function ns.Ticker(seconds, fn)
  if C_Timer and C_Timer.NewTicker then
    return C_Timer.NewTicker(seconds, function()
      local ok, err = pcall(fn)
      if not ok then ns.Error("ticker", err) end
    end)
  end
end

---------------------------------------------------------------------------
-- Chat
---------------------------------------------------------------------------
local PREFIX = "|cffc8a165Auto TRP:|r "
function ns.Print(msg)
  if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. tostring(msg)) end
end

local reported = {}
function ns.Error(where, err)
  err = tostring(err)
  if reported[err] then return end
  reported[err] = true
  ns.Print("|cffff6060something went wrong (" .. tostring(where) .. "): " .. err .. "|r")
end

---------------------------------------------------------------------------
-- Saved data
---------------------------------------------------------------------------
ns.DEFAULTS = {
  enabled = true,
  -- What Auto TRP writes. Each one can be switched off; anything you edit yourself in
  -- Total RP 3 is left alone from then on (see TRP.lua).
  fields = {
    currently = true,   -- the "Currently" line: mood, what you're doing, where
    glances = true,     -- the five "At first glance" slots
    glance_mood = true, glance_lately = true, glance_company = true, glance_ambition = true, glance_marks = true,
    traits = true,      -- personality bars from your choices in RPG Dialogue
    bearing = true,     -- About > Personality: how you carry yourself, what you believe
    history = true,     -- About > History: origin, roads walked, people, deeds
    physical = true,    -- About > Physical: a sketch from your gear and build
    title = true,       -- short title from your alignment ("Lightsworn")
    fulltitle = true,   -- full title from your standing ("Respected in Goldshire")
    residence = true,   -- where your hearthstone is
    birthplace = true,  -- from your RPG Dialogue origin
    age = true, eyes = true, height = true, build = true,   -- by race, body type and years on the road
    motto = true,       -- a saying taken from a story or quest chain you saw through
    nickname = true,    -- what people call you, for a story, quest chain or foe you saw through
    icon = true,        -- the profile icon: your nickname's, else your class crest
    relationship = true, -- relationship status, from a partner you named in Social Diary
    ooc = false,        -- an out-of-character note that the profile updates itself
    walkup = false,     -- "open to walk-ups" follows your mood (off by default)
    stats = true,       -- Statistics in Additional information (each one has its own switch too)
    stat_deaths = true, stat_lands = true, stat_road = true, stat_dungeons = true, stat_foes = true,
    stat_rares = true, stat_slain = true, stat_jobs = true, stat_wealth = true, stat_crafts = true,
    stat_standing = true, stat_names = true, stat_spell = true, stat_met = true, stat_books = true, stat_letters = true,
    stat_fish = true, stat_made = true, stat_gathered = true, stat_duels = true, stat_battles = true, stat_gold = true,
    stat_kinds = true, stat_greatest = true,
    stat_inns = true, stat_hit = true, stat_grounds = true, stat_honour = true, stat_work = true, stat_longest = true, stat_keepsake = true, stat_deepest = true, stat_wipes = true, stat_since = true, stat_festivals = true,
    stat_kinhome = true, stat_racial = true, stat_kinfoes = true,
    stat_calling = true, stat_escapes = true, stat_given = true, stat_forms = true, -- the class's own work (Sources/Calling.lua)
    stat_recipes = true, stat_finest = true,
  },
  glanceSlots = { mood = 1, lately = 2, company = 3, ambition = 4, marks = 5 },
  sources = { rpgd = true, socialDiary = true, chronicle = true },
  annals = true,           -- History tells the character's moments month by month, and keeps them
  diaryExcerpt = true,     -- quote your latest RPG Dialogue diary entry in History
  journalInProfile = true, -- without one, quote Auto TRP's own journal in History (and Lately, when nothing's fresher)
  timeNotes = true,        -- anniversaries, returns and festivals kept, in History and Lately
  richText = true,         -- colour quotes and item names on the About page
  chronicleGoals = true,   -- your open Chronicle goals as an ambition
  nameFriends = true,      -- name players you marked friend (or gave a relationship) in Social Diary
  currentlyEvery = 15,     -- seconds, at least, between rewrites of "Currently" and the glances
  quiet = false,           -- no chat lines when the profile is updated
  pauseOOC = false,        -- leave "Currently" and the glances alone while you're out of character
  reactPeople = true,      -- friends, foes and enemies you target move your mood
  reactPlaces = true,      -- places and spells that matter to your race and class
  moodNotes = true,        -- a quiet line in your own chat when your mood turns
  showBadge = true,        -- the small mood badge on screen
  -- badgePos = nil,       -- where the badge was dragged to
}

ns.CHAR_DEFAULTS = {
  profileID = nil,   -- the TRP3 profile Auto TRP may write to
  declined = false,  -- said "not now" to the first-time setup
  mood = { emo = {}, t = 0 },
  seen = {},         -- snapshots of the sources, to notice what changed
  -- names = nil,    -- earned name key -> when it was earned (nil until first looked at)
  -- chosenName = nil, -- the earned name to wear (/atrp name), else the best one
  -- casts = nil,    -- { since, n = { [spell name] = times cast } }, for the most cast spell
  -- deeds = nil,    -- Auto TRP's own record of quests turned in and masters felled (Sources/Deeds.lua)
  -- journal = nil,  -- the day-by-day journal: { days = raw logs, entries = written days } (Journal.lua)
}

local function fill(db, defaults)
  for k, v in pairs(defaults) do
    if db[k] == nil then
      if type(v) == "table" then db[k] = {}; fill(db[k], v) else db[k] = v end
    elseif type(v) == "table" and type(db[k]) == "table" then
      fill(db[k], v)
    elseif type(v) == "table" then
      -- Should be a table and isn't (a damaged file, an old version): back to the default.
      db[k] = {}; fill(db[k], v)
    end
  end
  return db
end

-- Saved fields that must be tables (or absent), and seedName a string. Anything else (an older
-- version's leftovers, a damaged file) is dropped and refilled rather than break the profile.
ns.CHAR_TABLES = { "mood", "seen", "casts", "changes", "days", "finds", "honours", "lastFight", "milestones", "watched" }
ns.CHAR_SHAPES = {
  mood = { emo = "table", why = "table", fights = "table", quests = "table", t = "number", awayPlayed = "number",
    lastSocial = "number", road = "number", session = "number", stirred = "number", afk = "number" },
  casts = { n = "table" },
  company = { lastGrouped = "number" },
  kin = { lastCapital = "number" },
  watched = { wealth = "number" },
}
-- The account-wide settings, the same way: tables that aren't (the defaults' and the per-profile
-- records kept outside them) are reset.
ns.DB_TABLES = { "owned", "released", "previous", "backup" }
function ns.SanitizeDB(d)
  if type(d) ~= "table" then d = {} end
  for _, k in ipairs(ns.DB_TABLES) do if d[k] ~= nil and type(d[k]) ~= "table" then d[k] = nil end end
  return fill(d, ns.DEFAULTS)
end
function ns.SanitizeChar(c)
  if type(c) ~= "table" then c = {} end
  for _, k in ipairs(ns.CHAR_TABLES) do if c[k] ~= nil and type(c[k]) ~= "table" then c[k] = nil end end
  if c.seedName ~= nil and type(c.seedName) ~= "string" then c.seedName = nil end
  -- Fields inside the records, by the kind each must be when present.
  for rec, fields in pairs(ns.CHAR_SHAPES) do
    local t = c[rec]
    if type(t) == "table" then
      for k, kind in pairs(fields) do if t[k] ~= nil and type(t[k]) ~= kind then t[k] = nil end end
    end
  end
  return fill(c, ns.CHAR_DEFAULTS)
end

ns.On("ADDON_LOADED", function(_, loaded)
  if loaded ~= addonName then return end
  AutoTRPDB = ns.SanitizeDB(AutoTRPDB)
  -- 0.4.0: reactive by default (was 90 seconds).
  if AutoTRPDB.currentlyEvery == 90 then AutoTRPDB.currentlyEvery = 15 end
  AutoTRPCharDB = ns.SanitizeChar(AutoTRPCharDB)
  ns.db, ns.char = AutoTRPDB, AutoTRPCharDB
  -- 0.5.0: who wrote what is kept per profile for the whole account (two characters can
  -- share a profile), and each character has its own glance slots.
  for _, name in ipairs({ "owned", "released" }) do
    ns.db[name] = ns.db[name] or {}
    for id, t in pairs(type(ns.char[name]) == "table" and ns.char[name] or {}) do
      ns.db[name][id] = ns.db[name][id] or t
    end
    ns.char[name] = nil
  end
  ns.char.backup = nil
  if type(ns.char.glanceSlots) ~= "table" then
    ns.char.glanceSlots = {}
    for k, v in pairs(ns.db.glanceSlots) do ns.char.glanceSlots[k] = v end
  end
  ns.Fire("INIT")
end)

ns.On("PLAYER_LOGIN", function() ns.Fire("LOGIN") end)

-- The game refusing one of Auto TRP's calls (a Blizzard-only or protected function): said
-- once a session in chat, by name, and kept (AutoTRPDB.blocked) so it can be reported.
local refused = {}
local function onRefused(event, addon, fn)
  if addon ~= "AutoTRP" then return end
  fn = tostring(fn or "?")
  local db = type(AutoTRPDB) == "table" and AutoTRPDB or nil
  if db then
    if type(db.blocked) ~= "table" then db.blocked = {} end
    local b = db.blocked[fn] or { n = 0 }
    b.n, b.t, b.event = (tonumber(b.n) or 0) + 1, (type(GetServerTime) == "function" and GetServerTime()) or 0, event
    db.blocked[fn] = b
  end
  if not refused[fn] then
    refused[fn] = true
    ns.Print("the game refused a call to " .. fn .. "() (" .. event .. "). Please report it.")
  end
end
ns.On("ADDON_ACTION_FORBIDDEN", onRefused)
ns.On("ADDON_ACTION_BLOCKED", onRefused)

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
local U = {}
ns.U = U

function U.Now()
  local t = GetServerTime and GetServerTime()
  if type(t) == "number" then return t end
  return time()
end

-- One of the game's own message formats (a GlobalStrings name such as LOOT_ITEM_SELF,
-- "You receive loot: %s.") as a pattern, so a message is known in any client's language:
-- %s and %1$s match any text, %d a number (each captured), and grammar codes (|1a;b; |4a:b;)
-- anything. Also the order of the captures' arguments, since a language may swap them
-- ("%2$s wurde von %1$s besiegt").
local formatPatterns = {}
local standingWords
-- Grammar codes with fixed alternatives become one variant per alternative: Korean particles
-- (|1이;가;) and French "de"/"d'" (|2 ). Russian case forms (|3-6(%s)) keep just the word.
local function variants(v)
  local s, e, a, b = v:find("|1([^;]*);([^;]*);")
  local alts
  if s then alts = { a, b } else
    s, e = v:find("|2 ", 1, true)
    if s then alts = { "de ", "d'" } end
  end
  if not s then return { v } end
  local out = {}
  for _, alt in ipairs(alts) do
    for _, x in ipairs(variants(v:sub(1, s - 1) .. alt .. v:sub(e + 1))) do out[#out + 1] = x end
  end
  return out
end
local function toPattern(fmt)
  local slots, args, nextArg = {}, {}, 0
  local function slot(pat) slots[#slots + 1] = pat; return "\0" .. #slots .. "\0" end
  local f = fmt:gsub("|4[^;]*;", function() return slot(".-") end)
    :gsub("%%(%d?)%$?([sd])", function(i, k)
      nextArg = nextArg + 1
      args[#args + 1] = tonumber(i) or nextArg
      return slot(k == "d" and "(%d+)" or "(.-)")
    end)
  f = f:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
  local p = "^" .. f:gsub("%z(%d+)%z", function(i) return slots[tonumber(i)] end)
  -- A capture at the very end would match nothing at all: there it takes the rest.
  p = p:gsub("%(%.%-%)$", "(.+)")
  return p, args
end
local function formatPattern(name)
  local cached = formatPatterns[name]
  if cached ~= nil then return cached or nil end
  local fmt = _G[name]
  local out = false
  if type(fmt) == "string" and fmt ~= "" then
    fmt = fmt:gsub("|3%-%d+%((.-)%)", "%1")
    out = { pats = {} }
    for _, v in ipairs(variants(fmt)) do
      local p, args = toPattern(v)
      out.pats[#out.pats + 1] = p
      out.args = args
    end
  end
  formatPatterns[name] = out
  return out or nil
end
-- The arguments of the first of these messages that msg is, in the format's own order
-- (argument 1 first), or nil.
function U.MatchMsg(msg, names)
  if type(msg) ~= "string" then return nil end
  for _, name in ipairs(names) do
    local fp = formatPattern(name)
    for _, p in ipairs(fp and fp.pats or {}) do
      local caps = { msg:match(p) }
      if caps[1] ~= nil then
        local out = {}
        for i, a in ipairs(fp.args) do out[a] = caps[i] end
        return out, name
      end
    end
  end
  return nil
end
-- Is msg one of these game messages? names: GlobalStrings format names; english: a pattern
-- for when the client gives none of them (and for tests).
function U.IsMsg(msg, names, english)
  if type(msg) ~= "string" then return false end
  for _, name in ipairs(names) do
    local fp = formatPattern(name)
    for _, p in ipairs(fp and fp.pats or {}) do if msg:find(p) then return true end end
  end
  return english ~= nil and msg:find(english) ~= nil
end
-- Something the player received ("You receive loot: %s.", "You receive item: %s.") and
-- looted ("You receive loot" only), in the client's words.
U.RECEIVED = { "LOOT_ITEM_SELF", "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_PUSHED_SELF", "LOOT_ITEM_PUSHED_SELF_MULTIPLE" }
U.LOOTED = { "LOOT_ITEM_SELF", "LOOT_ITEM_SELF_MULTIPLE" }
U.CREATED = { "LOOT_ITEM_CREATED_SELF", "LOOT_ITEM_CREATED_SELF_MULTIPLE" }
function U.ResetMsgFormats() formatPatterns = {}; standingWords = nil end

-- A standing as the client says it ("Freundlich", "Honorée") back to the English one the
-- addon keys on ("Friendly", "Honored"), from FACTION_STANDING_LABEL1..8 and their _FEMALE forms.
local STANDING_EN = { "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }
function U.Standing(word)
  if type(word) ~= "string" then return nil end
  if not standingWords then
    standingWords = {}
    for i, en in ipairs(STANDING_EN) do
      standingWords[en] = en
      for _, g in ipairs({ "FACTION_STANDING_LABEL" .. i, "FACTION_STANDING_LABEL" .. i .. "_FEMALE" }) do
        if type(_G[g]) == "string" then standingWords[_G[g]] = en end
      end
    end
  end
  return standingWords[word] or word
end

-- The combat log's current event: C_CombatLog.GetCurrentEventInfo where the client has it
-- (Classic Era's API lists only that), else the old global. Looked up at each call.
function U.CombatLogFn()
  local c = _G.C_CombatLog
  return (type(c) == "table" and type(c.GetCurrentEventInfo) == "function" and c.GetCurrentEventInfo) or _G.CombatLogGetCurrentEventInfo
end

-- Does the player know this spell? C_SpellBook.IsSpellKnown where the client has it (Classic
-- Era's API lists only that), else IsPlayerSpell or IsSpellKnown. Looked up at each call.
function U.SpellKnownFn()
  local b = _G.C_SpellBook
  return (type(b) == "table" and type(b.IsSpellKnown) == "function" and b.IsSpellKnown) or _G.IsPlayerSpell or _G.IsSpellKnown
end

-- A quest's title by its ID: C_QuestLog.GetTitleForQuestID, or Classic Era's C_QuestLog.GetQuestInfo.
function U.QuestTitle(id)
  local QL = _G.C_QuestLog
  if type(QL) ~= "table" or id == nil then return nil end
  local fn = QL.GetTitleForQuestID or QL.GetQuestInfo
  local t = type(fn) == "function" and U.Call(fn, id) or nil
  return type(t) == "string" and U.Plain(t) or nil
end
-- Every quest ID the character has completed, as a list: C_QuestLog.GetAllCompletedQuestIDs,
-- or Classic Era's GetQuestsCompleted() (a set keyed by ID).
function U.CompletedQuestIDs()
  local QL = _G.C_QuestLog
  local ids = type(QL) == "table" and type(QL.GetAllCompletedQuestIDs) == "function" and U.Call(QL.GetAllCompletedQuestIDs) or nil
  if type(ids) == "table" then return ids end
  local set = type(_G.GetQuestsCompleted) == "function" and U.Call(_G.GetQuestsCompleted) or nil
  if type(set) ~= "table" then return nil end
  local out = {}
  for id, done in pairs(set) do if done and type(id) == "number" then out[#out + 1] = id end end
  table.sort(out)
  return out
end

-- Strips colour codes, textures and links.
function U.Plain(s)
  if type(s) ~= "string" then return nil end
  s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("|A.-|a", "")
  s = s:gsub("|H.-|h(.-)|h", "%1"):gsub("|n", " ")
  -- A pipe left on its own would start an escape code in the game's text ("a|cool" reads |c as a colour):
  -- keep an escaped one (||), turn a stray one into a space.
  s = s:gsub("||", "\1"):gsub("|", " "):gsub("\1", "||")
  s = s:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
  if s == "" then return nil end
  return s
end

function U.Clamp(v, lo, hi)
  if v < lo then return lo elseif v > hi then return hi end
  return v
end

-- A small stable string hash (djb2), so wording picks don't flicker between updates.
function U.Hash(s)
  local h = 5381
  s = tostring(s)
  for i = 1, #s do h = (h * 33 + s:byte(i)) % 4294967296 end
  return h
end

-- Picks one entry of a list, stably for the same seed.
function U.Pick(list, seed)
  if type(list) ~= "table" or #list == 0 then return list end
  return list[(U.Hash(seed) % #list) + 1]
end

-- "a", "a and b", "a, b and c"
function U.Join(list)
  local n = #list
  if n == 0 then return "" end
  if n == 1 then return list[1] end
  return table.concat(list, ", ", 1, n - 1) .. " and " .. list[n]
end

-- "Full of Winter Veil cheer" -> "full of Winter Veil cheer": only the first letter, so
-- names further on keep their capitals.
function U.LowerFirst(s)
  if type(s) ~= "string" then return s end
  return (s:gsub("^%u", string.lower))
end

-- "a" or "an" before a word, by its sound: "an Unholy", "a Unicorn", "an hour", "a one-handed", "a Uther's".
-- Colour codes and an opening quote are looked past.
local A_BEFORE = { "^unicorn", "^uniform", "^union", "^unique", "^unit", "^univers", "^use", "^usu", "^uti", "^ura", "^ure", "^uther", "^eu", "^ewe", "^one[%s%-']", "^one$", "^ones$", "^once" }
local AN_BEFORE = { "^hour", "^honou?r", "^honest", "^heir" }
function U.An(word)
  if type(word) ~= "string" then return "a" end
  local raw = word:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("^[\"'%[%(]+", "")
  -- An acronym said letter by letter goes by its first letter's name: "an RPG", "an NPC", "a GM", "a UI".
  local acro = raw:match("^(%u%u%u?%u?)%f[^%a]")
  if acro then return acro:sub(1, 1):find("[AEFHILMNORSX]") and "an" or "a" end
  local w = raw:lower()
  for _, p in ipairs(A_BEFORE) do if w:find(p) then return "a" end end
  for _, p in ipairs(AN_BEFORE) do if w:find(p) then return "an" end end
  if w:find("^[aeiou8]") then return "an" end
  return "a"
end
function U.Article(word)
  if type(word) ~= "string" then return word end
  return U.An(word) .. " " .. word
end

-- A pet's family as the game names it, kept only when it's one Auto TRP knows in English (W.BESTIARY.FAMILY):
-- on another game language the game gives its own word ("Katze"), which would sit oddly in English prose, so the
-- caller falls back to "beast" or "demon".
function U.PetFamily(raw)
  if type(raw) ~= "string" then return nil end
  local fams = ns.Words and ns.Words.BESTIARY and ns.Words.BESTIARY.FAMILY
  if not fams then return raw end
  for name in pairs(fams) do if name:lower() == raw:lower() then return name end end
  return nil
end

-- A craft as the game names it, kept only when it's one Auto TRP knows in English (W.LIFE.MADE, W.CRAFT,
-- W.GOAL_PROFS): on another game language the game gives its own word ("Kochkunst"), which would sit oddly in
-- English prose, so the caller leaves the craft unnamed.
function U.CraftName(raw)
  if type(raw) ~= "string" then return nil end
  local W = ns.Words
  if not W then return raw end
  for _, t in ipairs({ W.LIFE and W.LIFE.MADE, W.CRAFT, W.GOAL_PROFS }) do
    if type(t) == "table" then for name in pairs(t) do if name:lower() == raw:lower() then return name end end end
  end
  return nil
end

function U.Cap(s)
  if type(s) ~= "string" then return s end
  return (s:gsub("^%l", string.upper))
end

-- "scarlet_crusade" -> "Scarlet Crusade"
function U.Humanize(id)
  if type(id) ~= "string" then return nil end
  local s = id:gsub("_", " ")
  return (s:gsub("(%a)([%w']*)", function(a, b) return a:upper() .. b end))
end

-- "The Deadmines" reads "the Deadmines" mid-sentence.
-- Lands whose names take "the" mid-sentence though the game leaves it off: "in the
-- Wetlands", never "in Wetlands".
U.TAKES_THE = { ["Wetlands"] = true, ["Eastern Plaguelands"] = true, ["Western Plaguelands"] = true, ["Badlands"] = true,
  ["Blasted Lands"] = true, ["Burning Steppes"] = true, ["Searing Gorge"] = true, ["Swamp of Sorrows"] = true }
function U.Mid(name)
  if type(name) ~= "string" then return name end
  if U.TAKES_THE[name] then return "the " .. name end
  return (name:gsub("^The ", "the "))
end

function U.Count(t)
  local n = 0
  if type(t) == "table" then for _ in pairs(t) do n = n + 1 end end
  return n
end

-- Text without the quote marks it may already carry, so quoting it again doesn't double them
-- (""Never again."" reads "Never again."). Straight and curly quotes, only when they wrap the whole text.
function U.Unquote(s)
  if type(s) ~= "string" then return s end
  local inner = s:match('^%s*"(.*)"%s*$') or s:match("^%s*\226\128\156(.*)\226\128\157%s*$")
  -- Not when the marks belong to two separate quotes ('"Yes" and "no"').
  if inner and (inner:find('"', 1, true) or inner:find("\226\128\156", 1, true) or inner:find("\226\128\157", 1, true)) then
    return s
  end
  return inner or s
end

-- At most n characters, the "..." included, cut at a word where there is one.
function U.Truncate(s, n)
  if type(s) ~= "string" or #s <= n then return s end
  -- Cut on a character boundary: never between the bytes of an accented letter (é is two bytes).
  local k = math.max(1, n - 3)
  while k > 1 do
    local b = s:byte(k + 1)
    if not b or b < 128 or b > 191 then break end
    k = k - 1
  end
  local cut = s:sub(1, k)
  cut = cut:gsub("%s+%S*$", "")
  -- No comma, dash or stray space left hanging before the dots ("cloth,..." reads "cloth...").
  local trimmed = cut:gsub("[%s,;:%-]+$", "")
  if trimmed ~= "" then cut = trimmed end
  return cut .. "..."
end

function U.Plural(n, one, many)
  return n == 1 and one or (many or (one .. "s"))
end

-- Small numbers in words read better in prose.
local NUMBERS = { "once", "twice", "three times", "four times", "five times" }
function U.Times(n)
  return NUMBERS[n] or (U.Number(n) .. " times")
end

local COUNT_WORDS = { "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve",
  "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen" }
local TENS = { [2] = "twenty", [3] = "thirty", [4] = "forty", [5] = "fifty", [6] = "sixty", [7] = "seventy", [8] = "eighty", [9] = "ninety" }
-- Numbers under a hundred in words ("thirty-nine"); bigger ones as figures ("1,240").
function U.Number(n)
  if type(n) ~= "number" then return tostring(n) end
  if COUNT_WORDS[n] then return COUNT_WORDS[n] end
  if n >= 20 and n < 100 and n % 1 == 0 then
    local t, o = math.floor(n / 10), n % 10
    return TENS[t] .. (o > 0 and ("-" .. COUNT_WORDS[o]) or "")
  end
  local s = tostring(math.floor(n))
  while true do
    local k
    s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2")
    if k == 0 then break end
  end
  return s
end

-- "more than a hundred", "well over a thousand": a count as a person would say it.
function U.Roughly(n)
  if n >= 2000 then return "thousands of" end
  if n > 1000 then return "well over a thousand" end
  if n == 1000 then return "a thousand" end
  if n >= 200 then return "hundreds of" end
  if n > 100 then return "more than a hundred" end
  if n == 100 then return "a hundred" end
  return U.Number(n)
end

U.Unsecret = unsecret

-- Every game API read goes through here, so no secret value ever reaches add-on logic.
function U.Call(fn, ...)
  if type(fn) ~= "function" then return nil end
  -- Up to eleven returns (the quest log and skill lines need that many).
  local ok, a, b, c, d, e, f, g, h, i, j, k = pcall(fn, ...)
  if ok then
    local S = U.Unsecret
    return S(a), S(b), S(c), S(d), S(e), S(f), S(g), S(h), S(i), S(j), S(k)
  end
  return nil
end

-- Another player, or something another player controls (a hunter's pet, a warlock's demon,
-- whose names their owners chose): never named in what Auto TRP writes or keeps.
function U.PlayerOwned(unit)
  return (U.Call(UnitIsPlayer, unit) or U.Call(UnitPlayerControlled, unit)) and true or false
end

-- U.Call for an API that returns many values (the combat log, GetItemInfo): every value, unsecreted.
local function passAll(ok, ...)
  if not ok then return nil end
  if type(_G.issecretvalue) ~= "function" then return ... end
  return scrub(...)
end
function U.CallAll(fn, ...)
  if type(fn) ~= "function" then return nil end
  return passAll(pcall(fn, ...))
end

-- Whether this client has an icon by that name (Interface\Icons\<name>), so a profile never
-- shows a question mark. A client that can't be asked: strict says no, otherwise yes.
function U.IconKnown(name, strict)
  if type(name) ~= "string" or name == "" then return false end
  local f = _G.GetFileIDFromPath
  if type(f) ~= "function" then return not strict end
  local ok, id = pcall(f, "Interface\\Icons\\" .. name)
  return ok and type(id) == "number" and id > 0
end

-- The player's pronouns for prose. Total RP 3's own pronoun field wins when it is set;
-- otherwise they/them, never a guess from the character's model.
function U.Pronouns()
  local p = ns.TRP and ns.TRP.CustomPronouns and ns.TRP.CustomPronouns()
  if type(p) == "string" then
    local l = p:lower()
    -- A whole word, so "her/hers" reads as she and "hey" or "hero" as nothing.
    if l:find("^she%f[%A]") or l:find("^her%f[%A]") then return { sub = "she", obj = "her", pos = "her", be = "is", has = "has", does = "does", s = "s" } end
    if l:find("^he%f[%A]") or l:find("^him%f[%A]") then return { sub = "he", obj = "him", pos = "his", be = "is", has = "has", does = "does", s = "s" } end
  end
  return { sub = "they", obj = "them", pos = "their", be = "are", has = "have", does = "do", s = "" }
end

-- Gear and companions a line may name: {head} {shoulders} {chest} {cloak} {tabard}
-- {mainhand} {offhand} {ranged} {shield} {pet}, and {pouch} (a coin pouch, when they carry coin). They are filled with the real item's or
-- pet's name, and a line that names something the character doesn't have returns nil, so
-- the profile never mentions a hat that isn't on their head.
local GEAR_TAGS = { head = 1, shoulders = 3, chest = 5, cloak = 15, tabard = 19, mainhand = 16, offhand = 17, ranged = 18 }
function U.Backed(text, world)
  if type(text) ~= "string" or not text:find("{%l+}") then return text end
  local g = world and world.gear or {}
  local names = g.names or {}
  local missing = false
  local out = text:gsub("{(%l+)}", function(k)
    local v
    if GEAR_TAGS[k] then v = names[GEAR_TAGS[k]]
    elseif k == "shield" then v = g.offType == "Shields" and names[17] or nil
    elseif k == "pet" then v = world and world.pet
    elseif k == "pouch" then v = world and type(world.money) == "number" and world.money > 0 and "coin pouch" or nil
    else return nil end
    if not v then missing = true; return "" end
    return v
  end)
  if missing then return nil end
  return out
end

-- Only the lines in a list that the game backs up, filled in.
function U.BackedList(list, world)
  local out = {}
  for _, t in ipairs(type(list) == "table" and list or {}) do
    local b = U.Backed(t, world)
    if b then out[#out + 1] = b end
  end
  return out
end

-- Fills {they} {them} {their} {themselves} {they've} {they're} {they'd} in word lists, and the
-- verbs that agree with them: {are} {have} {does} and the endings {s} {es} {ies}.
function U.Pron(text)
  if type(text) ~= "string" or not text:find("{") then return text end
  local p = U.Pronouns()
  local reflexive = p.sub == "they" and "themselves" or (p.obj .. "self")
  local map = {
    they = p.sub, them = p.obj, their = p.pos, themselves = reflexive,
    ["they've"] = p.sub == "they" and "they've" or (p.sub .. "'s"),
    ["they're"] = p.sub == "they" and "they're" or (p.sub .. "'s"),
    ["they'd"] = p.sub .. "'d",
    are = p.be, have = p.has, does = p.does,
    -- Verb endings after {they}: "{they} walk{s}" reads "they walk" or "she walks".
    s = p.s, es = p.s == "s" and "es" or "",
    ies = p.s == "s" and "ies" or "y",
  }
  return (text:gsub("{([%a']+)}", function(k) return map[k] or ("{" .. k .. "}") end))
end
