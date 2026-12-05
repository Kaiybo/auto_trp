-- Offline test: a tiny mock of the game, Total RP 3, RPG Dialogue, Social Diary and
-- Chronicle; loads Auto TRP in TOC order and checks what it writes.
-- Run from the repo root: lua5.1 tests/run.lua
local NOW = 1795000000
local fails = 0
local function check(cond, msg)
  if cond then print("ok   " .. msg) else fails = fails + 1; print("FAIL " .. msg) end
end

---------------------------------------------------------------------------
-- Game API mock
---------------------------------------------------------------------------
local frames = {}
local uiTexts = {}
local function newFrame()
  local f = { scripts = {}, events = {} }
  local mt = {}
  mt.__index = function(t, k)
    if k == "RegisterEvent" then return function(self, e) self.events[e] = true end end
    if k == "RegisterUnitEvent" then return function(self, e, unit) self.events[e] = true; self.unit = unit end end
    if k == "SetScript" then return function(self, n, fn) self.scripts[n] = fn end end
    if k == "CreateFontString" or k == "CreateTexture" then return function() return newFrame() end end
    if k == "GetChecked" then return function() return true end end
    -- Every text put on a window is kept, for the scan at the end.
    if k == "SetText" then return function(self, txt) if type(txt) == "string" then uiTexts[txt] = true end end end
    return function() return nil end
  end
  setmetatable(f, mt)
  frames[#frames + 1] = f
  return f
end
CreateFrame = function() return newFrame() end
UIParent = newFrame()
GetServerTime = function() return NOW end
time = function(t) if type(t) == "table" then return os.time(t) end return NOW end
local timers = {}
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end, NewTicker = function() end }
local function runTimers() local t = timers; timers = {}; for _, fn in ipairs(t) do fn() end end
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) print("     chat: " .. m:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end }
SlashCmdList = {}
UISpecialFrames = {}
tinsert = table.insert
StaticPopup_Show = function() end
StaticPopupDialogs = {}
local state = { zone = "Elwynn Forest", sub = "Lion's Pride Inn", resting = true, combat = false, grouped = false }
GetRealZoneText = function() return state.zone end
GetZoneText = GetRealZoneText
GetSubZoneText = function() return state.sub end
IsResting = function() return state.resting end
UnitAffectingCombat = function() return state.combat end
InCombatLockdown = function() return state.combat end
UnitIsDeadOrGhost = function() return false end
UnitIsGhost = function() return false end
UnitOnTaxi = function() return false end
IsMounted = function() return false end
IsSwimming = function() return false end
IsFlying = function() return false end
IsIndoors = function() return true end
IsInInstance = function() return false, "none" end
IsInGroup = function() return state.grouped end
IsInRaid = function() return false end
GetNumGroupMembers = function() return state.grouped and 3 or 0 end
UnitLevel = function() return 22 end
UnitRace = function() return "Human", "Human" end
UnitSex = function() return 2 end
UnitClass = function() return "Priest", "PRIEST" end
UnitFactionGroup = function() return "Alliance" end
UnitName = function() return "Aldric" end
UnitGUID = function(u) if u == "npc" then return "Creature-0-1-0-1-295-000001" end return "Player-1-0001" end
GetRealmName = function() return "Forever" end
GetBindLocation = function() return "Goldshire" end
UnitHealth = function() return 100 end
UnitHealthMax = function() return 100 end
GetGameTime = function() return 22, 10 end
UnitStat = function(_, i) return 0, ({ 30, 35, 40, 70, 75 })[i] end
UnitPower = function() return 800 end
UnitPowerMax = function() return 1000 end
UnitXP = function() return 950 end
UnitXPMax = function() return 1000 end
GetMoney = function() return 250000 end
GetZonePVPInfo = function() return "friendly" end
UnitExists = function() return false end
state.buffs = { "Power Word: Fortitude", "Divine Spirit", "Mark of the Wild", "Arcane Intellect" }
UnitBuff = function(_, i) return state.buffs[i] end
state.debuffs = {}
UnitDebuff = function(_, i) local d = state.debuffs[i]; if d then return d[1], "", 1, d[2] end end
local GEAR = { [5] = { "Robe of the Moccasin", 2, "Cloth" }, [16] = { "Staff of Westfall", 3, "Staves" },
  [19] = { "Stormwind Tabard", 1, "Miscellaneous" }, [1] = { "Crown of the Lost", 4, "Cloth" } }
-- A piece: { name, quality, subType, ilvl, equipLoc, setID, enchantID }
GetInventoryItemLink = function(_, slot) local g = GEAR[slot]; return g and ("item:" .. slot .. ":" .. (g[7] or 0)) end
GetItemInfo = function(link)
  local g = GEAR[tonumber(link:match("%d+"))]
  if g then return g[1], link, g[2], g[4] or 20, 1, "Armor", g[3], 1, g[5], nil, 0, 0, 0, 0, 0, g[6] end
end
local SETS = { [81] = "Battlegear of Valor", [82] = "Defias Leather" }
GetItemSetInfo = function(id) return SETS[id] end
GetInventoryItemDurability = function() return 40, 50 end
date = function(fmt, t) return os.date(fmt, t or NOW) end
GetNumFactions = function() return 3 end
local FACTIONS = { { "Stormwind", 7 }, { "Argent Dawn", 6 }, { "Booty Bay", 4 } }
GetFactionInfo = function(i) local f = FACTIONS[i]; return f[1], "", f[2], 0, 0, 0, false, false, false, false, true end
GetGuildInfo = function() return "The Silver Lanterns", "Lamplighter" end
GetNumSkillLines = function() return 1 end
GetSkillLineInfo = function() return "Herbalism", false, false, 120 end

---------------------------------------------------------------------------
-- Total RP 3 mock (shapes from Total RP 3's Core/Profiles.lua and Core/Player.lua)
---------------------------------------------------------------------------
local fired = {}
local profiles = {
  ["abc*"] = { profileName = "Aldric", player = {
    characteristics = { v = 1, FN = "Aldric", LN = "Venn", MI = {}, PS = {} },
    about = { v = 1, TE = 1, T1 = {}, T2 = {}, T3 = { PH = {}, PS = {}, HI = {} } },
    character = { v = 1, RP = 1, CU = "Hanging about." }, misc = { v = 1, PE = {}, ST = {} } } },
}
local currentID = "abc*"
local function deepcopy(t) if type(t) ~= "table" then return t end local o = {} for k, v in pairs(t) do o[k] = deepcopy(v) end return o end
TRP3_API = {
  globals = { player_id = "Aldric-Forever" },
  profile = {
    getPlayerCurrentProfile = function() return profiles[currentID] end,
    getPlayerCurrentProfileID = function() return currentID end,
    isProfileNameAvailable = function(n) for _, p in pairs(profiles) do if p.profileName == n then return false end end return true end,
    duplicateProfile = function(p, name) local id = "new" .. tostring(#name); local c = deepcopy(p); c.profileName = name; profiles[id] = c; return id end,
    selectProfile = function(id) currentID = id end,
  },
}
TRP3_Addon = { Events = { REGISTER_DATA_UPDATED = "REGISTER_DATA_UPDATED" },
  TriggerEvent = function(_, ev, who, id, section) fired[#fired + 1] = section end }

---------------------------------------------------------------------------
-- Source data
---------------------------------------------------------------------------
RPGDialogueCharDB = {
  schema = 7, conversations = 41,
  align = { light = 62, order = 30, honor = -12, taint = 0 },
  traits = { kind = 6, brave = 4, cautious = 1, curious = 2, witty = 1 },
  origin = { id = "human_farmhand", name = "Farmhand from the Westbrook fields",
    blurb = "I grew up hauling water for the Maclures. When the gnolls came over the river, I picked up a pitchfork and didn't put it down." },
  opinions = {
    the_light = { stance = "faith", t = NOW - 100 }, defias = { stance = "masons_wronged", t = NOW - 200 },
    peace = { stance = "for", t = NOW - 300 }, gnolls = { stance = "weird", t = NOW - 50 },
  },
  towns = { goldshire = { value = 48 }, northshire = { value = 22 }, westfall_sentinel = { value = -25 } },
  npc = {
    remy = { name = "Remy \"Two Times\"", times = 5, affinity = -4 },
    dughan = { name = "Marshal Dughan", times = 7, affinity = 6 },
    farley = { name = "Innkeeper Farley", times = 9, affinity = 4 },
  },
  zones = { ["Elwynn Forest"] = NOW - 90000, ["Westfall"] = NOW - 60000, ["Redridge Mountains"] = NOW - 20000, ["Duskwood"] = NOW - 5000 },
  threads = { elwynn_gold = { state = "resolved", beats = { a = 1, b = 2 }, t = NOW - 3600 } },
  deeds = { ["cleared:The Deadmines"] = { t = NOW - 7200, n = 1 } },
  kills = { total = 812, byName = { ["Kobold Vermin"] = 63, ["Defias Thug"] = 41, ["Prowler"] = 12 } },
  deathCount = 3,
  deaths = { { t = NOW - 80000, zone = "Elwynn Forest", killer = { name = "Hogger" } } },
  homeInn = { name = "Lion's Pride Inn" },
  drunk = 0, insanity = { level = 0 },
  journal = { { t = NOW - 600, text = "Back at the Lion's Pride. Farley poured me one on the house and wouldn't hear a word about the mines." } },
}
SocialDiaryCharDB = { data = {
  characters = { ["Player-1-0002"] = { names = { { first = "Mirelle" } }, lastSeen = NOW - 400 } },
  diary = { ["Player-1-0002"] = { tags = { "friend" }, relationship = "Sworn sister" } },
  sessions = {},
} }
ChronicleCharDB = {
  goals = { { text = "find the Defias hideout", done = false, created = NOW - 10 } },
  deaths = {}, bosses = { ["1"] = { name = "Edwin VanCleef", kills = 1, lastSuccess = NOW - 7000, instanceName = "The Deadmines" } },
  dungeons = { ["The Deadmines"] = {} }, professions = { Herbalism = { rank = 120 } }, quests = {}, zones = {}, rares = {},
  notes = { { text = "PRIVATE: do not publish" } },
}

---------------------------------------------------------------------------
-- Load Auto TRP in TOC order
---------------------------------------------------------------------------
-- hooksecurefunc as the game has it: the original runs, then each hook, with the same arguments.
hooksecurefunc = function(name, hook)
  local orig = _G[name]
  _G[name] = function(...) local r = { orig(...) }; hook(...); return unpack(r) end
end
AbandonQuest = function() end
-- A snapshot of the player's own profile before Auto TRP loads, to check at the end that nothing in it changed.
local function serialize(v, seen)
  if type(v) ~= "table" then return type(v) == "string" and string.format("%q", v) or tostring(v) end
  local keys = {}
  for k in pairs(v) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  local out = {}
  for _, k in ipairs(keys) do out[#out + 1] = tostring(k) .. "=" .. serialize(v[k]) end
  return "{" .. table.concat(out, ",") .. "}"
end
local originalProfile = serialize(profiles["abc*"])
-- The other addons' saved data, which Auto TRP only ever reads.
local OTHER_DBS = { "RPGDialogueCharDB", "SocialDiaryDB", "SocialDiaryCharDB", "ChronicleDB", "ChronicleCharDB" }
local globalsBefore = {}
for k in pairs(_G) do globalsBefore[k] = true end
local ns = {}
for line in io.lines("AutoTRP/AutoTRP.toc") do
  if line:match("%.lua$") then
    local path = "AutoTRP/" .. line:gsub("\\", "/")
    local chunk = assert(loadfile(path))
    chunk("AutoTRP", ns)
  end
end
local function event(name, ...)
  for _, f in ipairs(frames) do
    if f.events[name] and f.scripts.OnEvent and (not rawget(f, "unit") or rawget(f, "unit") == (...)) then f.scripts.OnEvent(f, name, ...) end
  end
end
-- Every value handed to the profile across the whole run is scanned for template leftovers.
local leftovers, spacing, applied, longest = {}, {}, 0, {}
-- The scan itself, kept separate so it can be checked against made-up slips.
local lowStarts, badGlance = {}, {}
local function scanText(k, v, lo, sp)
  if v:find("%f[%a]nil%f[%A]") or v:find("%%[sd]") or v:find("{%a+}") or v:find("%f[%a]nan%f[%A]") or v:find("%f[%a]inf%f[%A]") then
    lo[k .. ": " .. v:sub(1, 60)] = true
  end
  -- Colour tags can sit between a slip's two halves ('"Die!"{/col}.'), so coloured text is also read bare.
  local bare = v:find("{col:", 1, true) and v:gsub("{col:%x+}", ""):gsub("{/col}", "") or nil
  for _, pat in ipairs({ "[^%s]  +[^%s]", " [,%.;:!?]", "[,;]%s*[,;%.]", "[^%.]%.%.[^%.]", "^%s", "[ \t]$", "[!%?]%.", '[%.!%?]"%.' }) do
    for _, t in ipairs({ v, bare }) do
      local a = t:find(pat)
      if a then sp[k .. " (" .. pat .. "): " .. t:sub(math.max(1, a - 25), a + 25)] = true end
    end
  end
  -- "a" or "an" that doesn't fit the word after it ("a easy", "an Bear").
  for _, t in ipairs({ bare or v }) do
    for art, w in (" " .. t):gmatch("[%s%(\"]([Aa]n?) [\"'%(]?([%a][%w'%-]*)") do
      if w ~= "Q" and ns.U.An(w) ~= art:lower() then sp[k .. " (article): " .. art .. " " .. w] = true end
    end
  end
  -- A word twice with only a space between (not across a full stop: "Close. Close is not dead").
  local prev, gap
  for w, after in v:lower():gmatch("(%a+)(%A*)") do
    if w == prev and gap:find("^ +$") and #w > 1 and w ~= "ha" and w ~= "no" then sp[k .. " (repeated '" .. w .. "'): " .. v:sub(1, 80)] = true end
    prev, gap = w, after
  end
end
do
  local origApply = ns.TRP.Apply
  ns.TRP.Apply = function(values, only)
    if type(values) == "table" then
      for k, v in pairs(values) do
        if type(v) == "string" then
          applied = applied + 1; scanText(k, v, leftovers, spacing)
          -- A sentence that opens in lowercase after a full stop (a quote or a colour tag may come first).
          local b = v:gsub("{col:%x+}", ""):gsub("{/col}", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
          local a = b:find("%l[%.!%?] [\"'%(]?%l")
          if a then lowStarts[k .. ": " .. b:sub(math.max(1, a - 30), a + 30)] = true end
          longest[k] = math.max(longest[k] or 0, #v)
        elseif type(v) == "table" then
          -- A glance: its title and text are written too.
          for _, part in ipairs({ "TI", "TX" }) do
            if type(v[part]) == "string" then applied = applied + 1; scanText(k .. "." .. part, v[part], leftovers, spacing) end
          end
          -- A glance's title and text open with a capital, and its text ends on a stop (past a colour tag or quote).
          if type(v.TI) == "string" and v.TI ~= "" and not v.TI:find("^%u") then badGlance[k .. ".TI: " .. v.TI] = true end
          if type(v.TX) == "string" and v.TX ~= "" then
            local tx = v.TX:gsub("{col:%x+}", ""):gsub("{/col}", "")
            if not tx:gsub("^[\"']", ""):find("^%u") then badGlance[k .. ".TX (start): " .. tx:sub(1, 50)] = true end
            if not tx:find("[%.!%?][\"']?$") then badGlance[k .. ".TX (end): " .. tx:sub(-50)] = true end
          end
        end
      end
    end
    return origApply(values, only)
  end
end
-- Every line a glance can draw on is gathered as the tests run (the whole list each pick is
-- made from, not only the line picked), for the check near the end that each one gets a subject.
-- Every Compose function's own output (much of it read straight by the tests, never written)
-- is checked for an a or an that doesn't fit the word after it.
local composeArticles, composeSeen = {}, 0
local COUNT_NOUN = { day = true, week = true, hour = true, minute = true, month = true, year = true, time = true, visit = true,
  kill = true, death = true, level = true, quest = true, job = true, foe = true, run = true, duel = true, battle = true, book = true,
  letter = true, fish = false, piece = true, name = true, rank = true, land = true, zone = true, place = true, people = false }
local MANY_WORD = { two = true, three = true, four = true, five = true, six = true, seven = true, eight = true, nine = true,
  ten = true, eleven = true, twelve = true, dozen = false, several = true, many = true, few = true }
local ONE_OK = { is = true, was = true, has = true, does = true, goes = true, keeps = true, gets = true }
do
  local scannedText = {}
  local function scanOut(name, v, depth)
    if type(v) == "string" then
      composeSeen = composeSeen + 1
      -- (Most outputs repeat across the run: each distinct text is checked once.)
      if scannedText[v] then return end
      scannedText[v] = true
      local t = v:gsub("{col:%x+}", ""):gsub("{/col}", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
      for art, w in (" " .. t):gmatch("[%s%(\"]([Aa]n?) [\"'%(]?([%a][%w'%-]*)") do
        if ns.U.An(w) ~= art:lower() then composeArticles[name .. ": " .. art .. " " .. w] = true end
      end
      for tag in t:gmatch("{([%a']+)}") do
        local later = { mainhand = true, offhand = true, ranged = true, shield = true, pet = true, pouch = true, item = true, town = true }
        if not later[tag] and ns.U.Pron("{" .. tag .. "}"):find("{", 1, true) then composeArticles[name .. " (leftover {" .. tag .. "}): " .. t:sub(1, 60)] = true end
      end
      for _, pat in ipairs({ "%f[%a]nil%f[%A]", "%%[sd]", "%S  +%S", " [,%.;:!?]", "[,;]%s*[,;%.]", "%f[%a]nan%f[%A]", "[^%.]%.%.[^%.]", "[!%?]%.", '[%.!%?]"%.', "%f[%a]inf%f[%A]", "%l[%.!%?] [\"'%(]?%l", "[%s\"%(][Aa]n? [Tt]he%f[%A]", "[%s\"%(][Tt]he an?%f[%A]", "[%s\"%(][Tt]he [Tt]heir%f[%A]", "[%s\"%(][Aa]n? [Tt]heir%f[%A]", "[%s\"%(][Aa]n? [Hh]is%f[%A]", "[%s\"%(][Aa]n? [Hh]er%f[%A]" }) do
        local a = pat:find("^%[%%s") and (" " .. t):find(pat) or t:find(pat)
        -- (The damaged-data tests fill other addons' records with "junk", which is then quoted as written.)
        if a and t:sub(a, a + 10):find('"junk"', 1, true) then a = nil end
        -- (The journal's week divider, "~  The week of ...  ~", is spaced on purpose.)
        if a and pat == "%S  +%S" and t:find("~  ", 1, true) then a = nil end
        if a then composeArticles[name .. " (" .. pat .. "): " .. t:sub(math.max(1, a - 30), a + 30)] = true end
      end
      -- "1 days", "one weeks": a count of one with a plural noun.
      for one, w in (" " .. t):gmatch("[%s%(]([1Oo]n?e?) (%a+)") do
        if (one == "1" or one:lower() == "one") and w:find("[^su]s$") and not ONE_OK[w:lower()] then
          composeArticles[name .. " (one " .. w .. "): " .. t:sub(1, 80)] = true
        end
      end
      -- "they is", "she are": a pronoun and its verb that don't agree.
      for p, v in (" " .. t:lower()):gmatch("[%s%(\"]([a-z]+) ([a-z']+)") do
        local bad = (p == "they" or p == "we" or p == "you") and (v == "is" or v == "has" or v == "was" or v == "does" or v == "isn't" or v == "hasn't" or v == "wasn't" or v == "doesn't")
          or (p == "he" or p == "she" or p == "it") and (v == "are" or v == "have" or v == "were" or v == "do" or v == "aren't" or v == "haven't" or v == "weren't" or v == "don't")
        if bad then composeArticles[name .. " (" .. p .. " " .. v .. "): " .. t:sub(1, 80)] = true end
      end
      -- "3 day", "two week": a count over one with a singular noun.
      for n, w in (" " .. t):gmatch("[%s%(]([%w,]+) (%l+)%f[^%a']") do
        if COUNT_NOUN[w] and (MANY_WORD[n:lower()] or (n:find("^[%d,]+$") and tonumber((n:gsub(",", ""))) and tonumber((n:gsub(",", ""))) > 1)) then
          composeArticles[name .. " (" .. n .. " " .. w .. "): " .. t:sub(1, 80)] = true
        end
      end
      local prev, gap
      for w, after in t:lower():gmatch("(%a+)(%A*)") do
        if w == prev and gap:find("^ +$") and #w > 1 and w ~= "ha" and w ~= "no" and w ~= "thing" and w ~= "word" then local a = t:lower():find(w .. " " .. w, 1, true); composeArticles[name .. " (repeated '" .. w .. "'): " .. t:sub(math.max(1, (a or 1) - 60), (a or 1) + 40)] = true end
        prev, gap = w, after
      end
    elseif type(v) == "table" and depth < 2 then
      -- A glance (TI and TX): a capital to open, a stop to end.
      if type(v.TI) == "string" and type(v.TX) == "string" and v.TX ~= "" then
        local tx = v.TX:gsub("{col:%x+}", ""):gsub("{/col}", "")
        if not v.TI:find("^%u") then composeArticles[name .. " (glance title): " .. v.TI] = true end
        if not tx:gsub("^[\"']", ""):find("^%u") then composeArticles[name .. " (glance start): " .. tx:sub(1, 50)] = true end
        if not tx:find("[%.!%?][\"']?$") then composeArticles[name .. " (glance end): " .. tx:sub(-50)] = true end
      end
      for _, x in pairs(v) do scanOut(name, x, depth + 1) end
    end
  end
  -- (The journal's pages too, which the profile quotes.)
  local function pack(...) return { n = select("#", ...), ... } end
  -- (What Auto TRP says in chat, too, past its colour codes.)
  local mods = { { ns.Compose, "" }, { ns.Journal, "Journal." } }
  if type(ns.Print) == "function" then
    local origPrint = ns.Print
    ns.Print = function(msg, ...)
      -- (Chat lines set their parts apart with two spaces, and "(only you see this)" is an aside, on purpose.)
      if type(msg) == "string" then scanOut("Print", (msg:gsub("  +", " "):gsub("%s*%(only you see this%)", "")), 0) end
      return origPrint(msg, ...)
    end
  end
  for _, extra in ipairs({ "Runs", "Keepsakes", "Mood" }) do
    if type(ns[extra]) == "table" then mods[#mods + 1] = { ns[extra], extra .. ".", true } end
  end
  for sname, src in pairs(ns.Sources or {}) do
    if type(src) == "table" then mods[#mods + 1] = { src, sname .. ".", true } end
  end
  for _, mod in ipairs(mods) do
    for name, f in pairs(mod[1]) do
      -- (Compose.Subject is fed bare fragments by the glance-subject test; its real output is scanned in the glances.)
      if type(f) == "function" and not (mod[2] == "" and name == "Subject") then
        mod[1][name] = function(...)
          local r = pack(f(...))
          -- (The records' readers hand back whole data tables: only their text, and their glances, is scanned.)
          for i = 1, r.n do
            local v = r[i]
            if not mod[3] or type(v) == "string" or (type(v) == "table" and v.TX) then scanOut(mod[2] .. name, v, mod[3] and 1 or 0) end
          end
          return unpack(r, 1, r.n)
        end
      end
    end
  end
end
local glanceLines, glanceDepth = {}, 0
do
  local origPick = ns.U.Pick
  ns.U.Pick = function(list, seed)
    if glanceDepth > 0 and type(list) == "table" then
      for _, l in ipairs(list) do if type(l) == "string" then glanceLines[l] = true end end
    end
    return origPick(list, seed)
  end
  for _, fn in ipairs({ "Glances", "MoodGlance", "LatelyGlance", "CompanyGlance", "AmbitionGlance", "MarksGlance" }) do
    local orig = ns.Compose[fn]
    ns.Compose[fn] = function(...)
      glanceDepth = glanceDepth + 1
      local r = { pcall(orig, ...) }
      glanceDepth = glanceDepth - 1
      if not r[1] then error(r[2], 0) end
      return unpack(r, 2)
    end
  end
end
event("ADDON_LOADED", "AutoTRP")
event("PLAYER_LOGIN")

---------------------------------------------------------------------------
-- Tests
---------------------------------------------------------------------------
print("\n--- preview (no profile chosen yet) ---")
print((ns.UI.PreviewText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))

check(not ns.TRP.Managed(), "nothing is written before a profile is chosen")
local ok = ns.TRP.UseCurrent()
check(not ok, "the default profile is refused")

-- The statistics tests below read them under Additional information; the About page's own
-- Statistics block (the default) has its own tests near the end.
ns.db.statsInAbout = false
ok = ns.UI.Setup()
check(ns.char.profileID ~= nil and ns.char.profileID ~= "abc*", "setup makes and selects a new profile")
ns.UI.Update(true)
local p = profiles[ns.char.profileID].player
-- About's sections, whichever layout holds them: the block layout (template 2: Physical 1,
-- Personality 2, History 3, Statistics 4, each under its heading) or the three sections.
local ABOUT_I, ABOUT_T3 = { PH = 1, PS = 2, HI = 3, ST = 4 }, { PH = "PH", PS = "PS", HI = "HI" }
local function about(pp, part)
  if pp.about.TE == 2 then
    local f = type(pp.about.T2) == "table" and pp.about.T2[ABOUT_I[part]]
    return f and ns.TRP.AboutBody(f.TX) or nil
  end
  local sec = ABOUT_T3[part] and pp.about.T3 and pp.about.T3[ABOUT_T3[part]]
  return sec and sec.TX or nil
end
local function setAbout(pp, part, text)
  if pp.about.TE == 2 then pp.about.T2[ABOUT_I[part]].TX = text else pp.about.T3[ABOUT_T3[part]].TX = text end
end
check(p.character.CU and p.character.CU:find("Lion's Pride Inn"), "Currently mentions the inn: " .. tostring(p.character.CU))
check(p.characteristics.TI == "Cleric of the Light", "rank title by level (human priest): " .. tostring(p.characteristics.TI))
check(p.characteristics.FT == "Lightsworn, Friend of Goldshire", "full title: " .. tostring(p.characteristics.FT))
check(p.characteristics.PS[1].LT == "Good" and p.characteristics.PS[1].RT == "Evil", "plain good/evil bar")
for i = 1, 5 do check(p.misc.PE[tostring(i)] and p.misc.PE[tostring(i)].AC and p.misc.PE[tostring(i)].TX ~= nil, "glance " .. i .. " filled") end
check(p.about.T3.PH.TX and p.about.T3.PH.TX:find("Crown of the Lost"), "physical mentions the finest gear")
check(p.characteristics.IC == "Achievement_Character_Human_Male", "the profile icon is the race and sex before a speciality: " .. tostring(p.characteristics.IC))
check(p.about.TE == 3 and p.about.T3.HI.TX and p.about.T3.HI.TX:find("Lion's Pride"), "history written in template 3")
check(not p.about.T3.HI.TX:find("died"), "deaths stay out of the History prose")
check(p.about.T3.HI.TX:find("Deaths: {col:ffffff}3, the first to Hogger{/col}", 1, true), "deaths are on the record in History")
local statDeaths
for _, e in ipairs(p.characteristics.MI) do if e.ID == 1 and e.NA == "Deaths" then statDeaths = e.VA end end
check(statDeaths == nil, "and not in Additional information")
check(not p.about.T3.HI.TX:find("PRIVATE"), "Chronicle notes are never read")
check(p.misc.PE["1"] and p.misc.PE["1"].AC, "mood glance written")
check(#p.characteristics.PS >= 3, "personality bars written")
check(p.characteristics.v > 1 and p.about.v > 1 and p.misc.v > 1, "section versions bumped")
check(#fired > 0, "REGISTER_DATA_UPDATED fired")
check(profiles["abc*"].player.character.CU == "Hanging about.", "the default profile is untouched")

-- The player edits their history: Auto TRP must let it be.
setAbout(p, "HI", "My own story.")
ns.UI.Update(true)
check(about(p, "HI") == "My own story.", "a field the player edited is left alone")
check(ns.TRP.Status("history") == "yours", "and marked as theirs")
ns.TRP.Claim("history")
ns.UI.Update(true)
check(about(p, "HI") ~= "My own story.", "claim hands it back")

-- No writes in combat
state.combat = true
p.character.CU = p.character.CU
local before = p.character.CU
state.zone, state.sub, state.resting = "Duskwood", "Raven Hill", false
ns.UI.Update(true)
check(p.character.CU == before, "nothing written in combat")
state.combat = false
ns.UI.Update(true)
check(p.character.CU ~= before, "written after combat: " .. tostring(p.character.CU))

-- Reactive: an event alone (no /atrp update) carries a change into the profile.
runTimers()
NOW = NOW + 60
state.zone, state.sub, state.resting = "Westfall", "Sentinel Hill", false
local beforeCU = p.character.CU
event("ZONE_CHANGED_NEW_AREA")
runTimers()
check(p.character.CU ~= beforeCU and p.character.CU:find("Westfall"), "a zone change reaches Currently by itself: " .. tostring(p.character.CU))
NOW = NOW + 5
state.combat = true
event("UNIT_AURA", "player")
runTimers()
state.combat = false
state.zone, state.sub = "Redridge Mountains", "Lakeshire"
event("PLAYER_REGEN_ENABLED")
NOW = NOW + 20
runTimers()
check(p.character.CU:find("Redridge") or p.character.CU:find("Lakeshire") or p.character.CU:find("Everstill"), "held during combat, written right after: " .. tostring(p.character.CU))
NOW = NOW - 85
state.zone, state.sub = "Duskwood", "Raven Hill"

-- Contexts: talking, reading, AFK; mounts and flights by race and faction
UnitName = function(u) if u == "npc" then return "Innkeeper Farley" end return "Aldric" end
state.zone, state.sub, state.resting = "Elwynn Forest", "Lion's Pride Inn", true
event("GOSSIP_SHOW")
ns.Compose.SourcesChanged(); ns.Compose.Refresh()
check(ns.Compose.Currently(ns.Mood.Current()):find("with Innkeeper Farley in the Lion's Pride Inn"), "talking with an NPC: " .. ns.Compose.Currently(ns.Mood.Current()))
ns.World.SetContext("none")
UnitIsAFK = function() return true end
ns.Compose.SourcesChanged(); ns.Compose.Refresh()
check(ns.Compose.Currently(ns.Mood.Current()):find("lost in thought") or ns.Compose.Currently(ns.Mood.Current()):find("middle distance") or ns.Compose.Currently(ns.Mood.Current()):find("miles away") or ns.Compose.Currently(ns.Mood.Current()):find("daydreaming") or ns.Compose.Currently(ns.Mood.Current()):find("nodding off") or ns.Compose.Currently(ns.Mood.Current()):find("half asleep") or ns.Compose.Currently(ns.Mood.Current()):find("dozing"), "AFK reads as lost in thought, or dozing at the inn")
UnitIsAFK = function() return false end
state.resting = false
IsMounted = function() return true end
ns.Compose.SourcesChanged(); ns.Compose.Refresh()
check(ns.Compose.Currently(ns.Mood.Current()):find("on horseback"), "a human rides a horse")
state.buffs[#state.buffs + 1] = "Summon Felsteed"
ns.Compose.SourcesChanged(); ns.Compose.Refresh()
check(ns.Compose.Currently(ns.Mood.Current()):find("fel%-fire steed"), "a felsteed by its name")
table.remove(state.buffs)
IsMounted = function() return false end
UnitOnTaxi = function() return true end
state.zone = "Darkshore"
ns.Compose.SourcesChanged(); ns.Compose.Refresh()
check(ns.Compose.Currently(ns.Mood.Current()):find("hippogryph"), "Alliance over Kalimdor: a hippogryph")
UnitOnTaxi = function() return false end
UnitName = function() return "Aldric" end
state.zone, state.sub = "Duskwood", "Raven Hill"

-- Switching profile pauses
currentID = "abc*"
check(not ns.TRP.Managed(), "another profile in use pauses writing")
currentID = ns.char.profileID

-- Factions, guild, hooks, the mood journal
ns.char.days = {
  [os.date("%Y-%m-%d", NOW)] = { moods = { downcast = 9, ease = 2 }, zones = { Duskwood = 10 } },
  [os.date("%Y-%m-%d", NOW - 86400)] = { moods = { wonder = 5 }, zones = { Westfall = 6 } },
}
ns.Compose.SourcesChanged(); ns.Compose.Refresh()
local hist = ns.Compose.History()
check(hist:find("the Silver Lanterns and holds the rank of lamplighter there", 1, true), "history: guild")
check(hist:find("done good work for Stormwind and the Argent Dawn"), "history: reputations")
do -- A rank written as an acronym keeps its capitals in prose.
  local keepG = GetGuildInfo
  GetGuildInfo = function() return "The Silver Lanterns", "GM" end
  ns.Compose.SourcesChanged(); ns.Compose.Refresh()
  local h2 = ns.Compose.History()
  GetGuildInfo = keepG
  ns.Compose.SourcesChanged(); ns.Compose.Refresh()
  check(h2:find("rank of GM", 1, true) and not h2:find("rank of gm", 1, true), "history: an acronym rank keeps its capitals")
end
check(hist:find("Felt downcast in Duskwood today and wide%-eyed in Westfall yesterday"), "history: these past days")
-- History favours what's recent: news within three weeks leads, older deeds join the record.
check(hist:find("Aldric helped bring down Edwin VanCleef", 1, true) or hist:find("Aldric came to be called", 1, true), "history: the news comes first")
do
  local realTime = GetServerTime
  GetServerTime = function() return NOW + 40 * 86400 end
  ns.Compose.Refresh()
  local old = ns.Compose.History()
  print("\nHistory, forty days on:\n" .. old)
  check(not old:find("for the first time", 1, true), "weeks later, the news has moved on")
  check(old:find("\"Mine-Warden\"", 1, true) and old:find("Westbrook", 1, true), "the name and the roots stay")
  check(old:find("been down into the Deadmines", 1, true), "and older deeds are told briefly")
  -- A change of guild is noticed and told.
  ns.cache.world.guild = "The Iron Wake"
  local changed = ns.Compose.History()
  check(changed:find("left the Silver Lanterns for the Iron Wake", 1, true), "a change of guild is news: " .. changed:match("[^\n]*Iron Wake[^\n]*"))
  GetServerTime = realTime
  ns.char.changes, ns.char.watched = nil, nil
  ns.Compose.Refresh()
end
check(ns.Compose.Bearing():find("about the gold of Elwynn's mines"), "personality: conversation hooks")
state.buffs[#state.buffs + 1] = "Shadowform"
ns.Compose.SourcesChanged(); ns.Compose.Refresh()
check(ns.Compose.Currently(ns.Mood.Current()):find("wreathed in shadow"), "shapeshift form in Currently")
table.remove(state.buffs)
-- Moving a glance with /atrp slot: the two swap, and Auto TRP keeps both
SlashCmdList.AUTOTRP("slot marks 4")
check(p.misc.PE["4"].TI ~= "Ambition" and p.misc.PE["5"].TI == "Ambition", "glances swap slots")
check(ns.TRP.Status("glance_marks") == "auto" and ns.TRP.Status("glance_ambition") == "auto", "and neither is given up")
SlashCmdList.AUTOTRP("slot marks 5")
-- A glance taken off leaves the player's words alone, and hides only Auto TRP's own.
do
  local PE = p.misc.PE
  PE["5"] = { AC = true, TI = "Scar", TX = "A long scar across one hand." }
  ns.UI.Update(true)
  check(ns.TRP.Status("glance_marks") == "yours", "a glance the player wrote is theirs")
  SlashCmdList.AUTOTRP("slot marks 0")
  check(PE["5"].AC == true and PE["5"].TX == "A long scar across one hand.", "taking it off doesn't hide the player's words")
  SlashCmdList.AUTOTRP("slot marks 5")
  check(PE["5"].TX == "A long scar across one hand." and PE["5"].AC == true, "and putting it back doesn't overwrite them")
  ns.TRP.Claim("glance_marks"); ns.UI.Update(true)
  local v, n = p.misc.v, #fired
  SlashCmdList.AUTOTRP("slot company 0")
  check(PE["3"].AC == false, "Auto TRP's own glance taken off is hidden")
  check(p.misc.v ~= v and #fired > n, "and the change is sent out")
  SlashCmdList.AUTOTRP("slot company 3")
  check(PE["3"].AC == true and ns.TRP.Status("glance_company") == "auto", "and it comes back")
  -- Swapping onto the player's glance: their words stay where they are, and the glance
  -- that moves into Auto TRP's old slot keeps being written.
  PE["2"] = { AC = true, TI = "Rumour", TX = "Owes money in Booty Bay." }
  ns.UI.Update(true)
  check(ns.TRP.Status("glance_lately") == "yours", "the player wrote Lately")
  SlashCmdList.AUTOTRP("slot mood 2")
  ns.UI.Update(true)
  check(PE["2"].TX == "Owes money in Booty Bay.", "their words stay in slot 2")
  check(ns.TRP.Status("glance_lately") == "auto" and PE["1"].TX ~= nil and PE["1"].AC == true,
    "and slot 1 is written for the glance now in it: " .. tostring(PE["1"].TX))
  SlashCmdList.AUTOTRP("slot mood 1")
  ns.TRP.Claim("glance_lately"); ns.TRP.Claim("glance_mood"); ns.UI.Update(true)
end

-- Buffs lift the mood
ns.Compose.SourcesChanged(); ns.Compose.Refresh()
local scores = ns.Mood.Scores(ns.cache.world)
check((scores.bolstered or 0) >= 15, "four buffs: bolstered " .. tostring(scores.bolstered))
check((scores.eager or 0) >= 15, "close to a level: eager")
-- A death shakes the character, and grief lingers after
event("PLAYER_DEAD")
local m = ns.Mood.Current()
check(m.key == "shaken", "a death leaves them shaken (" .. m.key .. ")")
table.insert(RPGDialogueCharDB.deaths, { t = NOW - 1800, zone = "Duskwood" })
table.insert(RPGDialogueCharDB.deaths, { t = NOW - 600, zone = "Duskwood" })
ns.Compose.SourcesChanged(); ns.Compose.Refresh()
scores = ns.Mood.Scores(ns.cache.world)
check((scores.downcast or 0) > 30 and (scores.frustrated or 0) > 15, "recent deaths: downcast and frustrated")
-- Emotes
event("CHAT_MSG_TEXT_EMOTE", "You cry.", "Aldric")
check((ns.char.mood.emo.sorrowful or 0) > 20, "crying makes them sorrowful")
-- Manual mood and intent
ns.Mood.SetManual("smitten")
check(ns.Mood.Current().key == "smitten", "/atrp feel overrides")
ns.char.intent = { text = "looking for passage to Theramore", untilT = NOW + 100 }
ns.Compose.SourcesChanged(); ns.Compose.Refresh()
check(ns.Compose.Currently(ns.Mood.Current()):find("Looking for passage to Theramore%."), "intent appended to Currently")

print("\n--- written profile ---")
local writtenHistory = about(p, "HI")
print("CU: " .. tostring(p.character.CU))
print("TI: " .. tostring(p.characteristics.TI) .. " | FT: " .. tostring(p.characteristics.FT) .. " | RE: " .. tostring(p.characteristics.RE) .. " | BP: " .. tostring(p.characteristics.BP))
for _, e in ipairs(p.characteristics.MI) do print("MI " .. tostring(e.NA) .. ": " .. tostring(e.VA)) end
for _, t in ipairs(p.characteristics.PS) do print(("PS %s %d %s"):format(t.LT, t.V2, t.RT)) end
for i = 1, 5 do local g = p.misc.PE[tostring(i)]; if g then print("PE" .. i .. " " .. tostring(g.TI) .. ": " .. tostring(g.TX)) end end
print("\nPersonality:\n" .. tostring(about(p, "PS")))
print("\nHistory:\n" .. tostring(about(p, "HI")))
print("\nPhysical:\n" .. tostring(about(p, "PH")))

-- Review fixes
-- 1. Paused while OOC: no one-second loop.
runTimers()
ns.db.pauseOOC = true
p.character.RP = 2
ns.UI.Update(false)
local queued = #timers
ns.UI.Update(false)
check(#timers <= 1 and queued <= 1, "paused while OOC: nothing keeps rescheduling (" .. #timers .. ")")
runTimers(); runTimers()
check(#timers == 0, "and the loop doesn't continue")
p.character.RP = 1
ns.db.pauseOOC = false
-- 1b. Paused out of character still fills what's empty (a glance, Currently) and asks for
-- nothing else of the quick fields; with nothing empty, nothing is asked for.
do
  ns.db.pauseOOC, p.character.RP = true, 2
  ns.TRP.Claim("glance_company"); ns.TRP.Claim("currently")
  p.misc.PE["3"], p.character.CU = nil, ""
  local apply, asked = ns.TRP.Apply, nil
  ns.TRP.Apply = function(v, only) asked = only; return apply(v, only) end
  ns.UI.Update(false)
  check(p.misc.PE["3"] and p.misc.PE["3"].AC and (p.misc.PE["3"].TX or "") ~= "", "paused out of character: an empty glance is still filled")
  check((p.character.CU or "") ~= "", "and an empty Currently: " .. tostring(p.character.CU))
  check(asked and asked.glance_company and asked.currently and not asked.glance_mood and not asked.glance_lately
    and not asked.glance_marks and not asked.walkup, "only the empty ones; the rest stay as they are")
  asked = nil
  ns.UI.Update(false)
  check(not (asked and (asked.currently or asked.glance_company)), "filled once, then held while paused")
  local marks = p.misc.PE["5"]
  ns.TRP.Release("glance_marks"); p.misc.PE["5"] = nil
  asked = nil
  ns.UI.Update(false)
  check(not (asked and asked.glance_marks) and p.misc.PE["5"] == nil, "a slot that's yours stays empty while paused")
  ns.TRP.Claim("glance_marks"); p.misc.PE["5"] = marks
  ns.TRP.Apply = apply
  ns.db.pauseOOC, p.character.RP = false, 1
  runTimers()
end
-- 2. An editor saving an older copy over Auto TRP's text is rewritten, not taken as yours.
NOW = NOW + 400
local mine = ns.TRP.Owned()
setAbout(p, "HI", "Old text.")
mine.history = "Something newer"
ns.db.previous[ns.char.profileID].history = "Old text."
ns.TRP.Apply({ history = "Fresh history." }, { history = true })
check(about(p, "HI") == "Fresh history." and ns.TRP.Status("history") == "auto", "an editor's revert is rewritten, not released")
-- 3. While TRP3's editor is open, About and characteristics wait.
TRP3_API.navigation = { page = { getCurrentContext = function() return { isEditMode = true } end } }
ns.TRP.Apply({ history = "While editing." }, { history = true })
check(about(p, "HI") == "Fresh history.", "nothing written into an open editor's section")
TRP3_API.navigation = nil
-- 4. A switched-off glance with the player's words is theirs.
p.misc.PE["9"] = nil
ns.char.glanceSlots.marks = 6
p.misc.PE["6"] = { AC = false, TI = "My scar", TX = "Ask me about it." }
ns.TRP.Owned().glance_marks = nil
ns.UI.Update(true)
check(p.misc.PE["6"].TX == "Ask me about it." and ns.TRP.Status("glance_marks") == "yours", "a switched-off glance with your text is left alone")
ns.char.glanceSlots.marks = 5
NOW = NOW - 400
-- 5. Restore only touches what Auto TRP wrote.
table.insert(p.characteristics.MI, { ID = 7, NA = "Pronouns", VA = "he/him" })

-- Race and class places, spells
UnitRace = function() return "Night Elf", "NightElf" end
state.zone, state.sub = "Felwood", "Emerald Sanctuary"
ns.Compose.SourcesChanged(); ns.Compose.Refresh()
local sc, wy = ns.Mood.Scores(ns.cache.world)
local felwood = false
for _, r in ipairs(wy.sorrowful or {}) do if r == "a corrupted forest" then felwood = true end end
check(felwood, "a night elf grieves in Felwood")
UnitRace = function() return "Human", "Human" end
state.zone, state.sub = "Orgrimmar", "Valley of Strength"
ns.Compose.Refresh()
sc = ns.Mood.Scores(ns.cache.world)
check((sc.tense or 0) >= 15, "an Alliance character in Orgrimmar is tense (brave, so a little less)")
state.zone, state.sub = "Duskwood", "Raven Hill"
C_Spell = { GetSpellName = function(id) return ({ [2006] = "Resurrection", [10059] = "Portal: Stormwind" })[id] end }
event("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 2006)
check((ns.char.mood.emo.righteous or 0) > 20, "resurrecting someone feels righteous")
event("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 10059)
ns.Compose.Refresh()
check(ns.Compose.Currently(ns.Mood.Current()):find("portal to Stormwind") or ns.Compose.Currently(ns.Mood.Current()):find("way to Stormwind"), "a mage's portal shows in Currently: " .. ns.Compose.Currently(ns.Mood.Current()))
ns.World.SetContext("none")
C_Spell = nil

-- Temperament by race and class; the hour by race; the last conversation
UnitRace = function() return "Dwarf", "Dwarf" end
ns.Compose.Refresh()
check(ns.Mood.Bias("merry") > 1.3, "a dwarf takes to drink merrily")
UnitRace = function() return "Night Elf", "NightElf" end
IsIndoors = function() return false end
state.resting = false
ns.Compose.Refresh()
local sc2, wy2 = ns.Mood.Scores(ns.cache.world)
local night = false
for _, r in ipairs(wy2.ease or {}) do if r:find("^the night suits") then night = true end end
check(night, "a night elf is at ease at night")
UnitRace = function() return "Human", "Human" end
IsIndoors = function() return true end
RPGDialogueCharDB.npc.farley.last = NOW - 60
RPGDialogueCharDB.npc.farley.zone = "Elwynn Forest"
local savedDeath = RPGDialogueCharDB.deaths[1].t
RPGDialogueCharDB.deaths[1].t = NOW - 300000
for _, d in ipairs(RPGDialogueCharDB.deaths) do if d.t > NOW - 300000 then d.t = NOW - 300000 end end
ns.char.finds = nil
ns.Compose.SourcesChanged(); ns.Compose.Refresh()
local lg = ns.Compose.LatelyGlance()
check(lg.TX:find("warmly with Innkeeper Farley in Elwynn Forest"), "Lately: a conversation just now: " .. lg.TX)
RPGDialogueCharDB.deaths[1].t = savedDeath

-- Dungeon atmosphere; meeting a friend
IsInInstance = function() return true, "party" end
state.zone, state.sub = "The Deadmines", nil
ns.Compose.Refresh()
check(ns.Compose.Currently(ns.Mood.Current()):find("Deadmines") or ns.Compose.Currently(ns.Mood.Current()):find("Moonbrook"), "dungeon atmosphere")
IsInInstance = function() return false, "none" end
state.zone, state.sub = "Duskwood", "Raven Hill"
UnitIsPlayer = function() return true end
UnitName = function(u) if u == "target" then return "Mirelle" end return "Aldric" end
ns.char.mood.emo.elated = nil
event("PLAYER_TARGET_CHANGED")
check((ns.char.mood.emo.elated or 0) > 10 and ns.char.mood.why.elated == "ran into Mirelle", "running into a Social Diary friend")
UnitName = function() return "Aldric" end

-- City districts; reputation; enemies
state.zone, state.sub, state.resting = "Ironforge", "The Great Forge", true
ns.Compose.Refresh()
check(ns.Compose.Currently(ns.Mood.Current()):find("Great Forge") or ns.Compose.Currently(ns.Mood.Current()):find("great anvil"), "city district in Currently")
state.zone, state.sub, state.resting = "Duskwood", "Raven Hill", false
event("CHAT_MSG_SYSTEM", "You are now Revered with Argent Dawn.")
check(ns.char.honours and ns.char.honours[1].standing == "Revered", "a new standing is remembered")
ns.Compose.Refresh()
check(ns.Compose.History():find("earned revered standing with the Argent Dawn"), "and told in History")
UnitIsPlayer = function() return true end
UnitFactionGroup = function(u) if u == "target" then return "Horde" end return "Alliance" end
UnitName = function(u) if u == "target" then return "Grukk" end return "Aldric" end
UnitRace = function(u) if u == "target" then return "Orc", "Orc" end return "Human", "Human" end
ns.char.mood.emo.tense = nil
event("PLAYER_TARGET_CHANGED")
check((ns.char.mood.emo.tense or 0) > 5 and ns.char.mood.why.tense == "face to face with an enemy orc", "an enemy orc makes them tense")
UnitFactionGroup = function() return "Alliance" end
UnitName = function() return "Aldric" end
UnitRace = function() return "Human", "Human" end

-- Lately: a fight, a job
RPGDialogueCharDB.deaths[1].t = NOW - 300000
for _, d in ipairs(RPGDialogueCharDB.deaths) do if d.t > NOW - 300000 then d.t = NOW - 300000 end end
ns.char.finds = nil
RPGDialogueCharDB.npc.farley.last = NOW - 90000
UnitCanAttack = function() return true end
UnitIsPlayer = function() return false end
UnitClassification = function() return "normal" end
UnitName = function(u) if u == "target" then return "Defias Pillager" end return "Aldric" end
event("PLAYER_REGEN_DISABLED")
UnitName = function() return "Aldric" end
event("PLAYER_REGEN_ENABLED")
ns.Compose.SourcesChanged(); ns.Compose.Refresh()
check(ns.Compose.LatelyGlance().TX:find("a Defias Pillager%.$"), "Lately: a fight just now: " .. ns.Compose.LatelyGlance().TX)
UnitClassification = function() return "worldboss" end
UnitName = function(u) if u == "target" then return "Hogger" end return "Aldric" end
event("PLAYER_REGEN_DISABLED")
UnitName = function() return "Aldric" end
event("PLAYER_REGEN_ENABLED")
check(ns.Compose.LatelyGlance().TX:find(" Hogger%.$") and not ns.Compose.LatelyGlance().TX:find("a Hogger"), "a named foe takes no article")
ns.char.lastFight = nil
ChronicleCharDB.quests = { { time = NOW - 30, title = "The Collector", status = "completed", zone = "Elwynn Forest" } }
ns.Compose.SourcesChanged(); ns.Compose.Refresh()
check(ns.Compose.LatelyGlance().TX:find('Just saw a job through: "The Collector", in Elwynn Forest'), "Lately: a job just done")
ChronicleCharDB.quests = {}

-- Fading moods; Currently stays short
ns.Mood.SetManual(nil)
for k in pairs(ns.char.mood.emo) do ns.char.mood.emo[k] = nil end
state.buffs = {}
ns.char.mood.emo.wonder = 26
state.zone, state.sub, state.resting = "Westfall", nil, false
GetGameTime = function() return 12, 0 end
GetMoney = function() return 99999999 end
UnitXP = function() return 100 end
ns.char.mood.road, ns.char.mood.lastSocial = 0, NOW
ns.char.lastFight = nil
ns.Compose.Refresh()
local fm = ns.Mood.Current(ns.cache.world)
check(fm.key == "wonder" and fm.adj:find("^Still "), "a fading feeling reads 'Still ...': " .. fm.key .. " / " .. fm.adj)
GetGameTime = function() return 22, 10 end
UnitXP = function() return 950 end
state.zone, state.sub = "Duskwood", "Raven Hill"
ns.char.intent = { text = string.rep("looking for a very particular someone ", 3), untilT = NOW + 100 }
check(#ns.Compose.Currently(fm) <= 200 or ns.Compose.Currently(fm):find("Looking for"), "a long Currently is trimmed (or only the intent is long)")
ns.char.intent = nil

-- A party by class; a raid
state.grouped = true
IsInGroup = function() return true end
UnitExists = function(u) return u == "party1" or u == "party2" or u == "party3" end
UnitClass = function(u)
  if u == "party1" then return "Priest", "PRIEST" elseif u == "party2" or u == "party3" then return "Warrior", "WARRIOR" end
  return "Priest", "PRIEST"
end
GetNumGroupMembers = function() return 4 end
ns.Compose.Refresh()
check(ns.Compose.CompanyGlance().TX:find("a priest and two warriors", 1, true), "party by class: " .. ns.Compose.CompanyGlance().TX)
IsInRaid = function() return true end
GetNumGroupMembers = function() return 20 end
ns.Compose.Refresh()
check(ns.Compose.CompanyGlance().TI == "Part of a Host" and (ns.Compose.CompanyGlance().TX:find("twenty") or ns.Compose.CompanyGlance().TX:find("20")), "a raid is a host: " .. ns.Compose.CompanyGlance().TX)
IsInRaid = function() return false end
IsInGroup = function() return state.grouped end
state.grouped = false
UnitExists = function() return false end
GetNumGroupMembers = function() return 0 end
ns.char.company = nil

-- Company from the game alone: the group, pets, guild and solitude, never a stranger's name.
do
  local C, Co = ns.Compose, ns.Sources.Company
  local saved = { UnitExists = UnitExists, UnitClass = UnitClass, UnitName = UnitName, UnitGUID = UnitGUID, UnitRace = UnitRace,
    UnitLevel = UnitLevel, IsInGroup = IsInGroup, IsInRaid = IsInRaid, GetNumGroupMembers = GetNumGroupMembers,
    IsInInstance = IsInInstance, GetGuildInfo = GetGuildInfo, UnitIsDeadOrGhost = UnitIsDeadOrGhost }
  local keep = { RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB }
  local STRANGERS = { "Strangerone", "Grimbold", "Thessaly", "Quillon", "Raidtwo", "Raidthree" }
  -- Every bit of text Auto TRP would write, for the privacy checks.
  local function everything()
    C.SourcesChanged()
    local sh = C.Sheet()
    local parts = { sh.currently, sh.bearing, sh.history, sh.physical, sh.title, sh.fulltitle, sh.motto, sh.nickname }
    for _, g in pairs(sh.glances) do parts[#parts + 1] = g.TI; parts[#parts + 1] = g.TX end
    for _, v in pairs(sh.stats or {}) do parts[#parts + 1] = tostring(v) end
    return table.concat(parts, "\n"), sh
  end
  local function noStrangers(text, what)
    local found = {}
    for _, n in ipairs(STRANGERS) do if text:find(n, 1, true) then found[#found + 1] = n end end
    check(#found == 0, what .. ": no stranger is named " .. table.concat(found, ","))
  end
  local function saveData(t, seen)
    seen = seen or {}
    if type(t) ~= "table" or seen[t] then return tostring(t) end
    seen[t] = true
    local out = {}
    for k, v in pairs(t) do out[#out + 1] = tostring(k) .. "=" .. saveData(v, seen) end
    return table.concat(out, ";")
  end
  local function company(tx) return C.CompanyGlance().TX end

  -- No other addon at all: everything below comes from the game.
  RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB = nil, nil, nil
  ns.char.company = nil
  local party = {
    party1 = { "Strangerone", "Player-1-00A1", "Warrior", "WARRIOR", "Dwarf", 30, true },
    party2 = { "Grimbold", "Player-1-00A2", "Mage", "MAGE", "Dwarf", 31, true },
    party3 = { "Thessaly", "Player-1-00A3", "Mage", "MAGE", "Dwarf", 29, false },
  }
  local inGroup, leader = true, true
  IsInGroup = function() return inGroup end
  IsInRaid = function() return false end
  GetNumGroupMembers = function() return inGroup and 4 or 0 end
  UnitExists = function(u) return inGroup and party[u] ~= nil end
  UnitName = function(u) if party[u] then return party[u][1] end return "Aldric" end
  UnitGUID = function(u) if party[u] then return party[u][2] end return "Player-1-0001" end
  UnitClass = function(u) if party[u] then return party[u][3], party[u][4] end return "Priest", "PRIEST" end
  UnitRace = function(u) if party[u] then return party[u][5], party[u][5] end return "Human", "Human" end
  UnitLevel = function(u) if party[u] then return party[u][6] end return 22 end
  UnitIsInMyGuild = function(u) return party[u] and party[u][7] end
  UnitIsGroupLeader = function(u) return u == "player" and leader end
  event("GROUP_ROSTER_UPDATE")
  C.SourcesChanged(); C.Refresh()
  local g = ns.cache.company.group
  check(g and g.others == 3 and g.guildmates == 2 and g.lead and g.classes.MAGE == 2 and g.standing == "youngest",
    "a party read from the game: three others, two guildmates, leading, the youngest")
  local gl = C.CompanyGlance()
  check(gl.TI == "Leading the Way" and gl.TX:find("a warrior and two mages", 1, true), "a party they lead, by class: " .. gl.TX)
  check(gl.TX:find("two of them") or gl.TX:find("with two from"), "guildmates are counted: " .. gl.TX)
  local young = false
  for _, l in ipairs(ns.Words.COMPANY.youngest) do if gl.TX:lower():find(l, 1, true) then young = true end end
  check(young, "the youngest of the group, from the level spread: " .. gl.TX)
  noStrangers(everything(), "a party")
  local stored = saveData(ns.char.company)
  check(not stored:find("Strangerone") and not stored:find("Grimbold") and not stored:find("00A1"),
    "the saved record holds neither names nor GUIDs")

  -- A while together; then they part, and meet again on another day: familiar faces.
  ns.char.company.group.since = NOW - 4000
  C.Refresh()
  check(company():find("an hour or so", 1, true), "how long they've been together: " .. company())
  inGroup = false
  event("GROUP_ROSTER_UPDATE")
  check(ns.char.company.group == nil and ns.char.company.lastGrouped, "a group that ends is closed")
  NOW = NOW + 7200
  inGroup = true
  leader = false
  party.party3[7] = true
  event("GROUP_ROSTER_UPDATE")
  C.Refresh()
  g = ns.cache.company.group
  check(g.familiar == 3 and ns.char.company.sessions == 2, "the same three again, on another outing, are familiar faces")
  gl = C.CompanyGlance()
  check(gl.TI == "In Company" and (gl.TX:find("from the Silver Lanterns") or gl.TX:find("of the Silver Lanterns")),
    "all guildmates: " .. gl.TX)
  party.party3[7] = false
  gl = C.CompanyGlance()
  C.Refresh()
  gl = C.CompanyGlance()
  check(gl.TX:find("two of them") or gl.TX:find("with two from"), "two guildmates of three: " .. gl.TX)
  UnitIsInMyGuild = function() return false end
  C.Refresh()
  gl = C.CompanyGlance()
  check(gl.TX:find("familiar") or gl.TX:find("no strangers") or gl.TX:find("earlier roads") or gl.TX:find("from before") or gl.TX:find("every one"),
    "familiar faces are counted, never named: " .. gl.TX)
  noStrangers(everything(), "familiar faces")

  -- A Social Diary friend in the group is named (when allowed); the others never are.
  SocialDiaryCharDB = { data = {
    characters = { ["Player-1-00A1"] = { names = { { first = "Strangerone" } }, lastSeen = NOW - 400 } },
    diary = { ["Player-1-00A1"] = { tags = { "friend" } } }, sessions = {} } }
  C.SourcesChanged(); C.Refresh()
  check(C.PartyWords(ns.cache.company.group) == "Strangerone and two mages", "a Social Diary friend by name: "
    .. tostring(C.PartyWords(ns.cache.company.group)))
  ns.db.nameFriends = false
  C.SourcesChanged(); C.Refresh()
  check(C.PartyWords(ns.cache.company.group) == "a warrior and two mages", "and not when naming friends is off")
  noStrangers(everything(), "friends switched off")
  ns.db.nameFriends = true
  SocialDiaryCharDB = nil

  -- A raid, mostly of one race; a battleground.
  local raid = {}
  for i = 1, 12 do raid["raid" .. i] = { "Raid" .. ({ "two", "three" })[i % 2 + 1], "Player-1-0R" .. i, "Rogue", "ROGUE",
    i <= 8 and "Gnome" or "Human", 40, false } end
  raid.raid1 = nil
  IsInRaid = function() return true end
  GetNumGroupMembers = function() return 12 end
  UnitExists = function(u) return u == "raid1" or raid[u] ~= nil end
  UnitIsUnit = function(a, b) return a == "raid1" and b == "player" end
  local oldName, oldGUID, oldRace = UnitName, UnitGUID, UnitRace
  UnitName = function(u) if raid[u] then return raid[u][1] end return "Aldric" end
  UnitGUID = function(u) if raid[u] then return raid[u][2] end return "Player-1-0001" end
  UnitRace = function(u) if raid[u] then return raid[u][5], raid[u][5] end return "Human", "Human" end
  UnitClass = function(u) if raid[u] then return "Rogue", "ROGUE" end return "Priest", "PRIEST" end
  UnitLevel = function(u) if raid[u] then return 40 end return 22 end
  event("GROUP_ROSTER_UPDATE")
  C.Refresh()
  g = ns.cache.company.group
  check(g.raid and g.others == 11 and g.races.Gnome == 7, "a raid read from raid units, without the player")
  gl = C.CompanyGlance()
  check(gl.TI == "Part of a Host" and gl.TX:find("twelve") and (gl.TX:find("gnomes")), "a host, mostly gnomes: " .. gl.TX)
  IsInInstance = function() return true, "pvp" end
  C.Refresh()
  gl = C.CompanyGlance()
  check(gl.TI == "On the Battlefield" and gl.TX:find("Alliance") and gl.TX:find("twelve"), "a battleground team: " .. gl.TX)
  noStrangers(everything(), "a raid")
  IsInInstance = saved.IsInInstance
  UnitIsUnit = nil

  -- Alone: how long, and how they usually go.
  inGroup = false
  IsInRaid = function() return false end
  GetNumGroupMembers = function() return 0 end
  UnitExists = function() return false end
  UnitName, UnitGUID, UnitRace = saved.UnitName, saved.UnitGUID, saved.UnitRace
  UnitClass, UnitLevel = saved.UnitClass, saved.UnitLevel
  event("GROUP_ROSTER_UPDATE")
  ns.char.company.lastGrouped = NOW - 3 * 86400
  ns.char.company.time = { group = 3000, alone = 30000 }
  GetGuildInfo = function() return nil end
  C.SourcesChanged(); C.Refresh()
  gl = C.CompanyGlance()
  check(gl.TI == "Travels Alone" and gl.TX:find("three days", 1, true), "alone for three days: " .. gl.TX)
  local mostly = false
  for _, l in ipairs(ns.Words.COMPANY.loner) do if gl.TX:find(l, 1, true) then mostly = true end end
  check(mostly, "and nearly always alone, from the time tracked: " .. gl.TX)
  ns.char.company.time = { group = 20000, alone = 3000 }
  C.Refresh()
  check(C.CompanyGlance().TI == "Between Companies", "usually in company, alone for now")
  ns.char.company.time = { group = 8000, alone = 20000 }
  Co.Tick(60)
  check(ns.char.company.time.alone == 20060, "time alone is counted by the minute")
  -- A dungeon entered alone.
  IsInInstance = function() return true, "party" end
  GetRealZoneText = function() return "Shadowfang Keep" end
  event("ZONE_CHANGED_NEW_AREA")
  event("ZONE_CHANGED_NEW_AREA")
  check(ns.char.company.soloDungeons == 1, "a dungeon entered alone counts once")
  IsInInstance = saved.IsInInstance
  GetRealZoneText = function() return state.zone end
  event("ZONE_CHANGED_NEW_AREA")
  C.SourcesChanged(); C.Refresh()
  local hist = C.History()
  check(hist:find("usually travels alone, though not always", 1, true) or hist:find("more often than not", 1, true)
    or hist:find("joining others now and then", 1, true), "History: how they usually travel")
  check(hist:find("dungeon", 1, true) and hist:find("once", 1, true), "History: a dungeon braved alone: " .. hist)
  local lh = hist:lower()
  check(lh:find("three companions", 1, true) or lh:find("three faces", 1, true) or lh:find("three have", 1, true)
    or lh:find("three of the same", 1, true), "History: familiar companions, counted: " .. hist)
  noStrangers(hist, "History")

  -- The guild, with people about.
  GetGuildInfo = saved.GetGuildInfo
  IsInGuild = function() return true end
  GetNumGuildMembers = function() return 48, 2, 14 end
  ns.char.company.guild = { name = "The Silver Lanterns", since = NOW - 40 * 86400 }
  ns.char.company.since = NOW - 60 * 86400
  C.Refresh()
  gl = C.CompanyGlance()
  check(gl.TI == "Guild Colours" and gl.TX:find("a dozen or more") and gl.TX:find("the Silver Lanterns"), "guildmates about: " .. gl.TX)
  hist = C.History()
  check(hist:find("a month", 1, true) and hist:find("lamplighter", 1, true), "History: how long in the guild")
  GetNumGuildMembers = function() return 48, 0, 1 end
  C.Refresh()
  gl = C.CompanyGlance()
  check(gl.TI == "Guild Colours" and not gl.TX:find("are about"), "a guild with nobody about: " .. gl.TX)

  -- A hunter's pet: its name, kind, happiness, how long, how often it fell.
  UnitClass = function() return "Hunter", "HUNTER" end
  UnitExists = function(u) return u == "pet" end
  UnitName = function(u) if u == "pet" then return "Fang" end return "Aldric" end
  UnitCreatureFamily = function() return "Wolf" end
  GetPetHappiness = function() return 3 end
  UnitLevel = function(u) if u == "pet" then return 21 end return 22 end
  C.Refresh()
  ns.char.company.pets.Fang.first = NOW - 20 * 86400
  ns.char.company.pets.Claw = { first = NOW - 50 * 86400, last = NOW - 25 * 86400, n = 1, kind = "Cat" }
  UnitIsDeadOrGhost = function(u) return u == "pet" end
  event("UNIT_HEALTH", "pet"); event("UNIT_HEALTH", "pet")   -- still down: the same fall
  UnitIsDeadOrGhost = function() return false end
  event("UNIT_HEALTH", "pet")
  UnitIsDeadOrGhost = function(u) return u == "pet" end
  event("UNIT_HEALTH", "pet")
  UnitIsDeadOrGhost = saved.UnitIsDeadOrGhost
  event("UNIT_HEALTH", "pet")
  check(ns.char.company.pets.Fang.deaths == 2, "a pet's falls are counted, once each however long it stays down")
  C.Refresh()
  gl = C.CompanyGlance()
  check(gl.TI == "Travels Light" and gl.TX:find("Fang") and gl.TX:find("wolf") and gl.TX:find("plainly devoted")
    and gl.TX:find("three weeks") and gl.TX:find("twice"), "a hunter's pet: " .. gl.TX)
  hist = C.History()
  check(hist:find("Fang", 1, true) and hist:find("three weeks", 1, true) and hist:find("Claw the cat", 1, true),
    "History: the pet, and the one before it")
  -- On another game language the family comes in that language ("Katze"): it isn't written into English prose.
  do
    UnitCreatureFamily = function() return "Katze" end
    ns.char.company.pets.Claw.kind = "Katze"
    C.Refresh()
    local text = (C.CompanyGlance().TX or "") .. " " .. C.History() .. " " .. C.Physical()
    check(not text:lower():find("katze", 1, true) and ns.U.PetFamily("Katze") == nil and ns.U.PetFamily("wolf") == "Wolf",
      "a pet's family in another language is left out of the prose")
    UnitCreatureFamily = function() return "Wolf" end
    ns.char.company.pets.Claw.kind = "Cat"
    ns.char.company.pets.Fang.kind = "Wolf"
    C.Refresh()
  end
  -- A warlock's demons: the one called most.
  UnitClass = function() return "Warlock", "WARLOCK" end
  UnitName = function(u) if u == "pet" then return "Zigzag" end return "Aldric" end
  UnitCreatureFamily = function() return "Imp" end
  ns.char.company.pets = { Grubthor = { first = NOW - 9 * 86400, last = NOW - 86400, n = 3, kind = "Voidwalker" } }
  C.Refresh()
  ns.char.company.pets.Zigzag.n = 9
  C.Refresh()
  gl = C.CompanyGlance()
  check(gl.TX:find("Zigzag") and gl.TX:find("imp"), "a warlock's demon: " .. gl.TX)
  hist = C.History()
  check(hist:find("Zigzag", 1, true) and hist:find("demon", 1, true), "History: the demon called most")

  -- Nothing is recorded in combat; the roster is read once the fight ends.
  UnitClass, UnitName, UnitLevel, UnitExists = saved.UnitClass, saved.UnitName, saved.UnitLevel, saved.UnitExists
  local sessions = ns.char.company.sessions
  inGroup = true
  UnitExists = function(u) return u == "party1" end
  UnitGUID = function(u) if u == "party1" then return "Player-1-00B9" end return "Player-1-0001" end
  state.combat = true
  event("GROUP_ROSTER_UPDATE")
  check(ns.char.company.sessions == sessions, "nothing recorded in combat")
  state.combat = false
  event("PLAYER_REGEN_ENABLED")
  check(ns.char.company.sessions == sessions + 1, "the roster is read once combat ends")

  -- With no other addon, a bare character still gets a full Company glance and people paragraph.
  inGroup = false
  UnitExists, UnitGUID = saved.UnitExists, saved.UnitGUID
  event("GROUP_ROSTER_UPDATE")
  local _, sh = everything()
  local people
  for para in (sh.history or ""):gmatch("[^\n]+") do
    if (para:find("alone", 1, true) or para:find("company", 1, true)) and para:find("lamplighter", 1, true) then people = para end
  end
  check(people and select(2, people:gsub("%. ", "")) >= 2, "a people paragraph from the game alone: " .. tostring(people))
  print("\nCompany, game data only: " .. sh.glances.company.TX .. "\nPeople: " .. tostring(people))

  IsInGroup, IsInRaid, GetNumGroupMembers = saved.IsInGroup, saved.IsInRaid, saved.GetNumGroupMembers
  UnitExists, UnitClass, UnitName, UnitGUID, UnitRace, UnitLevel = saved.UnitExists, saved.UnitClass, saved.UnitName,
    saved.UnitGUID, saved.UnitRace, saved.UnitLevel
  GetGuildInfo, UnitIsDeadOrGhost = saved.GetGuildInfo, saved.UnitIsDeadOrGhost
  UnitIsInMyGuild, UnitIsGroupLeader, GetNumGuildMembers, IsInGuild, UnitCreatureFamily, GetPetHappiness = nil, nil, nil, nil, nil, nil
  RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB = keep[1], keep[2], keep[3]
  NOW = NOW - 7200
  ns.char.company = nil
  C.SourcesChanged(); C.Refresh()
end

-- Walk-ups follow the mood (when switched on)
ns.db.fields.walkup = true
ns.Mood.SetManual("sociable")
ns.UI.Update(true)
check(p.character.WU == 2, "sociable: open to walk-ups")
ns.Mood.SetManual("angry")
NOW = NOW + 30
ns.UI.Update(true)
check(p.character.WU == 1, "angry: not open to walk-ups")
ns.Mood.SetManual("wonder")
NOW = NOW + 30
ns.UI.Update(true)
check(p.character.WU == 2 and ns.TRP.Status("walkup") == "auto", "a neutral mood: open to walk-ups, never left unset")
ns.Mood.SetManual(nil)
NOW = NOW - 60

-- A hunter's pet falls; a new character wonders
UnitClass = function() return "Hunter", "HUNTER" end
UnitName = function(u) if u == "pet" then return "Fang" end return "Aldric" end
UnitIsDeadOrGhost = function(u) return u == "pet" end
ns.char.mood.emo.sorrowful = nil
event("UNIT_HEALTH", "pet")
check((ns.char.mood.emo.sorrowful or 0) > 20 and ns.char.mood.why.sorrowful == "Fang fell", "a hunter grieves a fallen pet")
UnitIsDeadOrGhost = function() return false end
UnitClass = function() return "Priest", "PRIEST" end
UnitName = function() return "Aldric" end
UnitLevel = function() return 3 end
ns.Compose.Refresh()
local sc3 = ns.Mood.Scores(ns.cache.world)
check((sc3.wonder or 0) >= 15, "a new character finds the world new")
UnitLevel = function() return 22 end

-- Second review fixes
ns.char.mood.emo.proud = nil
event("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Stormwind increased by 25.")
local p1 = ns.char.mood.emo.proud or 0
event("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Stormwind increased by 25.")
check(p1 > 0 and (ns.char.mood.emo.proud or 0) == p1, "reputation ticks are throttled per faction")
local nFinds = #(ns.char.finds or {})
event("CHAT_MSG_LOOT", "You create: |cffa335ee|Hitem:2|h[Lionheart Helm]|h|r.")
check(#(ns.char.finds or {}) == nFinds, "crafting isn't a find")
ns.char.honours = nil
event("CHAT_MSG_COMBAT_FACTION_CHANGE", "You are now Exalted with Ironforge.")
check(ns.char.honours and ns.char.honours[1].standing == "Exalted", "a new standing via the reputation channel")

-- A German client: the zone's own name differs, its map ID doesn't
C_Map = { GetBestMapForUnit = function() return 1448 end }
GetLocale = function() return "deDE" end
UnitRace = function() return "Nachtelf", "NightElf" end
state.zone, state.sub = "Teufelswald", nil
ns.Compose.Refresh()
local sc4, wy4 = ns.Mood.Scores(ns.cache.world)
local found = false
for _, r in ipairs(wy4.sorrowful or {}) do if r == "a corrupted forest" then found = true end end
check(found, "zone touches work on a German client (Felwood by map ID)")
C_Map = nil
GetLocale = function() return "enUS" end
UnitRace = function() return "Human", "Human" end
C_Spell = { GetSpellName = function(id) return ({ [2575] = "Mining" })[id] end }
event("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 2575)
ns.Compose.Refresh()
check(ns.Compose.Currently(ns.Mood.Current()):find("mineral vein") or ns.Compose.Currently(ns.Mood.Current()):find("chipping ore") or ns.Compose.Currently(ns.Mood.Current()):find("mining ore"), "mining shows in Currently")
ns.World.SetContext("none")
C_Spell = nil
state.zone, state.sub = "Duskwood", "Raven Hill"

-- A hard week
ns.char.days = {}
for i = 0, 4 do ns.char.days[os.date("%Y-%m-%d", NOW - i * 86400)] = { moods = { downcast = 5 }, zones = { Duskwood = 5 } } end
local wt = ns.Compose.WeekTone()
local isHard = false
for _, l in ipairs(ns.Words.WEEK_TONE.hard) do if wt == l then isHard = true end end
check(isHard, "a run of bad days is noticed: " .. tostring(wt))
ns.char.days = {}

-- Changing your tune; lies found out; letters
RPGDialogueCharDB.opinions.night_elves = { stance = "admire", t = NOW - 10, contradicts = { stance = "distrust" } }
RPGDialogueCharDB.claims = { player = { a = {}, b = {} }, exposed = { a = NOW } }
RPGDialogueCharDB.letters = { l1 = { arrived = NOW }, l2 = { arrived = NOW }, l3 = { arrived = NOW } }
ns.Compose.SourcesChanged(); ns.Compose.Refresh()
check(ns.Compose.Bearing():find("Used to distrust the night elves, and has since changed"), "Personality: changed tune: " .. ns.Compose.Bearing())
check(ns.Compose.Bearing():find("caught in a lie"), "History: a lie found out")
check(not ns.Compose.History():find("letters"), "letters stay out of History")
check(ns.Compose.Stats().letters == nil and ns.Compose.Stats().met == nil, "letters and people met are no longer statistics")
RPGDialogueCharDB.opinions.night_elves = nil

-- Restore puts everything back
local ok = ns.TRP.Restore()
check(ok and p.character.CU == "Hanging about." and p.about.TE == 1, "restore puts the profile back as it was")
local kept = false
for _, e in ipairs(p.characteristics.MI) do if e.ID == 7 then kept = true end end
check(kept, "restore keeps what you added since")
check(ns.TRP.Status("history") == "yours", "after restore every field is the player's")

-- Banned phrases (tests/banned_phrases.txt): never in the wording, never in what's written.
do
  local banned = {}
  for line in io.lines("tests/banned_phrases.txt") do
    if not line:match("^%s*#") and line:match("%S") then
      local phrase, max = line:match("^(.-)%s*|%s*max%s*(%d+)%s*$")
      banned[#banned + 1] = { phrase = (phrase or line):gsub("^%s+", ""):gsub("%s+$", ""):lower(), max = tonumber(max) or 0 }
    end
  end
  local source = {}
  for _, f in ipairs({ "AutoTRP/Data/Words.lua", "AutoTRP/Data/JournalWords.lua", "AutoTRP/Data/Places.lua", "AutoTRP/Data/Calling.lua", "AutoTRP/Data/Delves.lua", "AutoTRP/Compose.lua", "AutoTRP/Runs.lua", "AutoTRP/Mood.lua", "AutoTRP/Sources/World.lua",
    "AutoTRP/Data/Kin.lua", "AutoTRP/Sources/Kin.lua", "AutoTRP/Sources/Triggers.lua" }) do
    for line in io.lines(f) do
      if not line:match("^%s*%-%-") then source[#source + 1] = (line:gsub("%-%-[^\"]*$", "")):lower() end
    end
  end
  local text = table.concat(source, "\n")
  local sh = ns.Compose.Sheet()
  local written = table.concat({ sh.bearing or "", sh.history or "", sh.physical or "", sh.currently or "" }, "\n"):lower()
  for _, g in pairs(sh.glances) do written = written .. "\n" .. (g.TX or ""):lower() end
  local bad = {}
  for _, b in ipairs(banned) do
    local n, i = 0, 1
    while true do
      local s = text:find(b.phrase, i, true)
      if not s then break end
      n, i = n + 1, s + 1
    end
    if n > b.max then bad[#bad + 1] = b.phrase .. " (" .. n .. ")" end
    if b.max == 0 and written:find(b.phrase, 1, true) then bad[#bad + 1] = b.phrase .. " (in the profile)" end
  end
  check(#bad == 0, "no banned phrases: " .. table.concat(bad, ", "))
end

-- Nothing in the looks and moods names gear, kit or a feature the game can't back up.
do
  local W = ns.Words
  local nouns = {}
  for line in io.lines("tests/unbacked_nouns.txt") do
    if not line:match("^%s*#") and line:match("%S") then nouns[#nouns + 1] = line:gsub("%s+$", ""):lower() end
  end
  local lists = {}
  local function add(t) if type(t) == "table" then lists[#lists + 1] = t end end
  for _, m in pairs(W.MOODS) do add(m.tells) end
  for _, m in pairs(W.CALM) do add(m.tells) end
  for _, f in pairs(W.FESTIVALS) do add(f.tells) end
  for _, t in pairs(W.RACE_TELLS) do for _, l in pairs(t) do add(l) end end
  for _, t in pairs(W.CLASS_TELLS) do for _, l in pairs(t) do add(l) end end
  for _, l in pairs(W.RACE_LOOK) do add(l) end
  for _, l in pairs(W.CLASS_LOOK) do add(l) end
  for _, l in pairs(W.PHYSIQUE) do add(l) end
  -- About: Physical's own looks: race bearing, stance, health, auras, drink, sickness
  for _, l in pairs(W.RACE_BEARING) do add(l) end
  for _, t in pairs(W.PHYS_STANCE) do for _, l in pairs(t) do add(l) end end
  for _, b in ipairs(W.PHYS_HEALTH) do add(b.text) end
  for _, b in ipairs(W.PHYS_DRUNK) do add(b.text) end
  for _, a in pairs(W.PHYS_AILMENT) do add(a.text) end
  for _, a in ipairs(W.AURA_LOOK) do add(a.text) end
  for _, l in pairs(W.PHYS_QUALITY) do add(l) end
  for _, l in pairs(W.PHYS_FIT) do add(l) end
  for _, l in pairs(W.PHYS_ARMOUR) do add(l) end
  for _, k in ipairs({ "PHYS_RESTED", "PHYS_UNRESTED", "PHYS_UNHURT", "PHYS_RESSICK", "PHYS_STEALTH", "PHYS_GHOST",
    "PHYS_FORM", "PHYS_MOUNT", "PHYS_ARMOUR_MIX", "PHYS_ARMOUR_LIGHT" }) do add(W[k]) end
  -- Personality lines are dispositions: they name nothing a character holds either.
  for _, l in pairs(W.CLASS_TEMPER) do add(l) end
  for _, l in pairs(W.RACE_TEMPER) do add(l) end
  for _, t in pairs(W.RACE_CLASS_TEMPER) do for _, l in pairs(t) do add(l) end end
  local bad = {}
  for _, list in ipairs(lists) do
    for _, line in ipairs(list) do
      local plain = " " .. line:gsub("{%l+}", ""):lower():gsub("[^%a' ]", " ") .. " "
      for _, n in ipairs(nouns) do
        if plain:find(" " .. n .. "s? ") then bad[#bad + 1] = n .. ": " .. line end
      end
    end
  end
  check(#bad == 0, "looks and moods only name what the game backs up: " .. table.concat(bad, " | "))

  -- Gear tags: a line naming a hat is used only when there is a hat, by its real name.
  local world = { gear = { names = { [16] = "Staff of Westfall" } } }
  check(ns.U.Backed("Polishing {their} {head} in silence.", world) == nil, "no helm, no line about a helm")
  check(ns.U.Backed("Leaning on {their} {mainhand}.", world) == "Leaning on {their} Staff of Westfall.", "a weapon by its own name")
  world.gear.names[1] = "Crown of the Lost"
  check(ns.U.Backed("Polishing {their} {head} in silence.", world) == "Polishing {their} Crown of the Lost in silence.", "a helm by its own name")
  check(ns.U.Backed("Brushing out {pet}'s coat.", world) == nil, "no pet, no line about one")
end

-- Reagents are told only when they're in the bags.
do
  local oldClass, oldCount = UnitClass, GetItemCount
  UnitClass = function() return "Warlock", "WARLOCK" end
  GetItemCount = function() return 0 end
  ns.World.Invalidate(); ns.Compose.Refresh()
  check(not ns.Compose.Physical():find("Soul Shard"), "no shards in the bags, none in the profile")
  GetItemCount = function(id) return id == 6265 and 12 or 0 end
  ns.World.Invalidate(); ns.Compose.Refresh()
  check(ns.Compose.Physical():find("Keeps twelve Soul Shards in %a+ bags"), "shards in the bags: " .. ns.Compose.Physical())
  UnitClass, GetItemCount = oldClass, oldCount
  ns.World.Invalidate(); ns.Compose.Refresh()
end

-- Gear wear follows the game's durability, naming the worst piece.
do
  local g = ns.cache.world.gear
  local d, w = g.durability, g.worstName
  g.worstName = "Robe of the Moccasin"
  g.durability = 0
  check(ns.Compose.Wear(ns.cache.world).text:find("Robe of the Moccasin is broken outright"), "broken gear: " .. ns.Compose.Wear(ns.cache.world).text)
  g.durability = 0.5
  check(ns.Compose.Wear(ns.cache.world).text:find("shows hard use"), "half-worn gear")
  check(ns.Compose.MarksGlance().TI ~= "Battered Kit", "half-worn gear isn't battered")
  g.durability = 0.9
  check(ns.Compose.Wear(ns.cache.world) == nil, "nearly whole gear says nothing")
  g.durability = 1
  check(ns.Compose.Wear(ns.cache.world).text:find("well kept"), "whole gear is well kept")
  g.durability, g.worstName = d, w
end

-- About: Physical and the Marks glance, from the live game alone: armour by type, weapons by
-- how they're carried, matched sets, enchantments, jewellery, auras, drink, shapes, health.
do
  local C = ns.Compose
  local keepGear, keepBuffs = {}, state.buffs
  for k, v in pairs(GEAR) do keepGear[k] = v end
  local keepClass, keepLevel, keepHealth, keepStat = UnitClass, UnitLevel, UnitHealth, UnitStat
  local keepAddons = { RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB }
  RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB = nil, nil, nil
  C.SourcesChanged()
  local function wear(pieces, class, level)
    for k in pairs(GEAR) do GEAR[k] = nil end
    for k, v in pairs(pieces) do GEAR[k] = v end
    UnitClass = function() return class, class end
    UnitLevel = function() return level end
    ns.World.Invalidate(); C.Refresh()
    return C.Physical(), C.MarksGlance()
  end
  local plain = function(s) return (s:gsub("{col:%x+}", ""):gsub("{/col}", "")) end

  -- A warrior in plate, with a great axe, a matched set and an enchanted weapon
  state.buffs = {}
  UnitStat = function(_, i) return 0, ({ 120, 60, 90, 20, 30 })[i] end
  local ph, mk = wear({
    [1] = { "Helm of Valor", 3, "Plate", 58, "INVTYPE_HEAD", 81 },
    [3] = { "Spaulders of Valor", 3, "Plate", 58, "INVTYPE_SHOULDER", 81 },
    [5] = { "Breastplate of Valor", 3, "Plate", 58, "INVTYPE_CHEST", 81 },
    [7] = { "Legplates of Valor", 3, "Plate", 58, "INVTYPE_LEGS", 81 },
    [10] = { "Gauntlets of Valor", 3, "Plate", 58, "INVTYPE_HAND", 81 },
    [8] = { "Sabatons of Valor", 3, "Plate", 58, "INVTYPE_FEET", 81 },
    [6] = { "Ironbark Belt", 2, "Mail", 52, "INVTYPE_WAIST" },
    [16] = { "Arcanite Reaper", 3, "Two-Handed Axes", 63, "INVTYPE_2HWEAPON", nil, 1900 },
    [11] = { "Band of Accuria", 4, "Miscellaneous", 78, "INVTYPE_FINGER" },
    [15] = { "Cape of the Black Baron", 3, "Cloth", 63, "INVTYPE_CLOAK" },
  }, "WARRIOR", 58)
  print("\nPhysical (warrior, plate):\n" .. ph .. "\nMarks: " .. mk.TI .. ": " .. mk.TX)
  local txt = plain(ph)
  local np = select(2, ph:gsub("\n\n", ""))
  check(np == 2 or np == 3, "Physical is three paragraphs, or four with a lot worn and carried: " .. np)
  check(txt:find("plate"), "armour by type: plate")
  check(txt:find("Arcanite Reaper, a great axe") , "a two-hander by name and kind: " .. txt)
  check(txt:find("Battlegear of Valor") and txt:lower():find("six"), "matched set by name and count")
  check(txt:find("Reaper[^.]*%. [^.]*enchant"), "an enchanted weapon, told after it")
  check(txt:find("Band of Accuria"), "an epic ring is told")
  check(txt:find("Cape of the Black Baron"), "the cloak is told")
  check(not txt:find("Ironbark Belt"), "an ordinary belt isn't")
  check(txt:find("broad%-shouldered") or txt:find("heavy with muscle") or txt:find("powerfully built") or txt:find("brawny"), "build from live stats with no addons")
  check(mk.TI == "Matched Set" and mk.TX:find("Battlegear of Valor"), "a matched set is the mark: " .. mk.TI)

  -- A rogue in leather with two daggers; and the same in a mix of leather and mail
  ph, mk = wear({
    [5] = { "Cutthroat's Vest", 2, "Leather", 30 }, [7] = { "Cutthroat's Pants", 2, "Leather", 30 },
    [8] = { "Cutthroat's Boots", 2, "Leather", 30 }, [10] = { "Cutthroat's Gloves", 2, "Leather", 30 },
    [16] = { "Assassin's Blade", 3, "Daggers", 30, "INVTYPE_WEAPON" }, [17] = { "Kris of Orgrimmar", 2, "Daggers", 30, "INVTYPE_WEAPON" },
  }, "ROGUE", 30)
  txt = plain(ph)
  check(txt:find("leather"), "armour by type: leather")
  check(txt:find("Assassin's Blade and Kris of Orgrimmar"), "dual wield names both: " .. txt)
  check(mk.TI == "Two Weapons", "two weapons are the mark: " .. mk.TI)
  ph = wear({
    [5] = { "Cutthroat's Vest", 2, "Leather", 30 }, [7] = { "Chainmail Pants", 2, "Mail", 30 },
    [8] = { "Chainmail Boots", 2, "Mail", 30 }, [10] = { "Cutthroat's Gloves", 2, "Leather", 30 },
  }, "ROGUE", 30)
  check(plain(ph):find("mix of leather and mail") or plain(ph):find("patchwork of leather and mail"), "mixed armour is told as a mix")
  check(plain(ph):find("Carries no weapon") or plain(ph):find("Goes unarmed"), "no weapon, unarmed")

  -- A paladin with a sword and shield; a hunter with a bow; a mage with a wand and an off-hand
  ph = wear({ [5] = { "Ornate Breastplate", 2, "Mail", 30 }, [16] = { "Sword of Serenity", 3, "One-Handed Swords", 30, "INVTYPE_WEAPON" },
    [17] = { "Aegis of Stormwind", 3, "Shields", 30, "INVTYPE_SHIELD" } }, "PALADIN", 30)
  check(plain(ph):find("Aegis of Stormwind") and plain(ph):find("Sword of Serenity"), "sword and shield: " .. plain(ph))
  ph = wear({ [5] = { "Scaled Vest", 2, "Mail", 40 }, [18] = { "Ironwood Longbow", 3, "Bows", 40, "INVTYPE_RANGED" } }, "HUNTER", 40)
  check(plain(ph):find("Ironwood Longbow, a bow"), "a bow by name: " .. plain(ph))
  ph = wear({ [5] = { "Robe of Power", 3, "Cloth", 40 }, [16] = { "Dagger of Wisdom", 2, "Daggers", 40, "INVTYPE_WEAPON" },
    [17] = { "Tome of Knowledge", 2, "Miscellaneous", 40, "INVTYPE_HOLDABLE" }, [18] = { "Wand of Fire", 2, "Wands", 40, "INVTYPE_RANGEDRIGHT" } }, "MAGE", 40)
  check(plain(ph):find("Tome of Knowledge held in the other hand") or plain(ph):find("Tome of Knowledge in the other hand"), "an off-hand held: " .. plain(ph))
  check(plain(ph):find("Wand of Fire") and not plain(ph):find("Wand of Fire, a wand"), "a wand by name, without \"Wand of Fire, a wand\": " .. plain(ph))
  -- Gear long outgrown
  ph = wear({ [5] = { "Old Robe", 2, "Cloth", 15 }, [7] = { "Old Pants", 2, "Cloth", 15 }, [8] = { "Old Boots", 2, "Cloth", 15 },
    [10] = { "Old Gloves", 2, "Cloth", 15 } }, "MAGE", 40)
  check(plain(ph):find("outgrown") or plain(ph):find("could do better"), "outgrown gear is told")
  -- A plate class in cloth at fifty
  ph = wear({ [5] = { "Old Robe", 2, "Cloth", 50 }, [7] = { "Old Pants", 2, "Cloth", 50 }, [8] = { "Old Boots", 2, "Cloth", 50 } }, "WARRIOR", 50)
  check(plain(ph):find("calling would choose") or plain(ph):find("for one of"), "light armour for the class")

  -- Auras: a spell on them is the mark; sickness and drink outrank it; wounds outrank all
  wear({ [5] = { "Robe of Power", 3, "Cloth", 40 } }, "PRIEST", 40)
  state.buffs = { "Power Word: Fortitude", "Inner Fire" }
  C.Refresh()
  ph, mk = C.Physical(), C.MarksGlance()
  check(mk.TI == "Inner Fire" and ph:find("holy fire"), "Inner Fire shows: " .. mk.TI)
  check(not ph:find("Mark of the Wild"), "a blessing that isn't on them isn't told")
  state.buffs = { "Lightning Shield" }; C.Refresh()
  check(C.MarksGlance().TI == "Crackling", "Lightning Shield shows")
  state.buffs = { "Demon Armor" }; C.Refresh()
  check(C.MarksGlance().TI == "Fel-Warded", "Demon Armor shows")
  state.buffs = { "Frost Armor" }; C.Refresh()
  check(C.MarksGlance().TI == "Rimed in Frost", "Frost Armor shows")
  state.buffs = { "Greater Blessing of Kings" }; C.Refresh()
  check(C.Physical():find("paladin's blessing"), "a blessing by its prefix")
  state.buffs = { "Inner Fire" }
  state.debuffs = { { "Plague", "Disease" } }; C.Refresh()
  check(C.MarksGlance().TI == "Sickly" and C.Physical():find("disease"), "a disease outranks a spell: " .. C.MarksGlance().TI)
  state.debuffs = { { "Venom Sting", "Poison" } }; C.Refresh()
  check(C.MarksGlance().TI == "Poisoned", "a poison shows")
  state.debuffs = { { "Curse of Weakness", "Curse" } }; C.Refresh()
  check(C.MarksGlance().TI == "Cursed", "a curse shows")
  state.debuffs = {}
  DRUNK_MESSAGE_SELF1, DRUNK_MESSAGE_SELF3 = "You feel sober again.", "You feel drunk."
  event("CHAT_MSG_SYSTEM", "You feel drunk.")
  C.Refresh()
  check(C.MarksGlance().TI == "Smells of Ale", "drink from the game's own line, no RPG Dialogue: " .. C.MarksGlance().TI)
  event("CHAT_MSG_SYSTEM", "You feel sober again.")
  C.Refresh()
  check(C.MarksGlance().TI == "Inner Fire", "sober again")
  UnitHealth = function() return 20 end
  C.Refresh()
  check(C.MarksGlance().TI == "Badly Hurt" and (C.Physical():find("Badly hurt") or C.Physical():find("Hurt badly")), "badly hurt outranks everything")
  UnitHealth = keepHealth
  state.buffs = { "Bear Form" }; C.Refresh()
  check(C.MarksGlance().TI == "Bear-Shaped" and C.Physical():find("great bear"), "a druid's shape shows")
  state.buffs = { "Well Fed" }; C.Refresh()
  check(C.Physical():find("eaten well") or C.Physical():find("Well fed"), "Well Fed shows")
  state.buffs = {}; C.Refresh()
  ph = C.Physical()
  check(select(2, ph:gsub("\n\n", "")) == 2, "three paragraphs with nothing on them")
  -- Not a catalogue: no two sentences in a row open the same way ("Wears X. Wears Y.")
  local repeats = {}
  for _, pieces in ipairs({
    { [1] = { "Helm of Valor", 3, "Plate", 58 }, [3] = { "Spaulders of Valor", 3, "Plate", 58 }, [5] = { "Breastplate of Valor", 3, "Plate", 58 },
      [15] = { "Cape", 2, "Cloth", 50 }, [19] = { "Tabard", 1, "Miscellaneous" }, [16] = { "Axe", 3, "One-Handed Axes", 50 },
      [17] = { "Shield", 3, "Shields", 50 }, [18] = { "Bow", 2, "Bows", 50 }, [11] = { "Ring", 4, "Miscellaneous" }, [2] = { "Neck", 4, "Miscellaneous" } },
  }) do
    for _, class in ipairs({ "WARRIOR", "PALADIN", "HUNTER" }) do
      local text = plain(wear(pieces, class, 50))
      local last
      for first in text:gmatch("([%a']+)[^.]*%.%s*") do
        if first == last then repeats[#repeats + 1] = class .. ": " .. first end
        last = first
      end
    end
  end
  check(#repeats == 0, "Physical sentences don't open alike back to back: " .. table.concat(repeats, ", "))

  -- Everything named is really worn: no item from the list above survives a change of gear
  ph = wear({ [5] = { "Robe of Power", 3, "Cloth", 40 } }, "MAGE", 40)
  check(not ph:find("Reaper") and not ph:find("Valor") and not ph:find("Longbow"), "only what is worn now is named")

  for k in pairs(GEAR) do GEAR[k] = nil end
  for k, v in pairs(keepGear) do GEAR[k] = v end
  state.buffs, state.debuffs = keepBuffs, {}
  UnitClass, UnitLevel, UnitHealth, UnitStat = keepClass, keepLevel, keepHealth, keepStat
  RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB = keepAddons[1], keepAddons[2], keepAddons[3]
  C.SourcesChanged()
  ns.World.Invalidate(); C.Refresh()
end

-- A coin pouch only when they carry coin.
do
  local world = ns.cache.world
  local m = world.money
  check(ns.U.Backed("{their} {pouch} is light", world) == "{their} coin pouch is light", "a coin pouch when there's coin")
  world.money = 0
  check(ns.U.Backed("{their} {pouch} is light", world) == nil, "no coin, no pouch")
  world.money = m
end

-- Statistics: each has its own switch, and wealth is told by the purse.
do
  local sh = ns.Compose.Sheet()
  check(sh.stats.wealth and sh.stats.wealth:find("gold"), "wealth statistic: " .. tostring(sh.stats.wealth))
  check(sh.history:find(ns.U.Pron(ns.Compose.WealthBand(ns.cache.world).flair):sub(1, 20), 1, true), "wealth flair in History")
  ns.db.fields.stat_wealth = false
  check(not ns.TRP.Enabled("stat_wealth") and ns.TRP.Enabled("stat_lands"), "one statistic switched off, the rest on")
  ns.db.fields.stats = false
  check(not ns.TRP.Enabled("stat_lands"), "the master switch turns all statistics off")
  ns.db.fields.stats, ns.db.fields.stat_wealth = true, true
end

-- Nickname, motto and icon are earned by something the character saw through, and History
-- says where they came from.
do
  local sh = ns.Compose.Sheet()
  check(sh.nickname == "Mine-Warden" and sh.motto == "Gold isn't worth a life.", "a finished story earns a nickname and motto: " .. tostring(sh.nickname))
  check(sh.icon == "Achievement_Character_Human_Male", "the icon is who they are, not the nickname's deed: " .. tostring(sh.icon))
  check(sh.history:find("Saw the gold of Elwynn's mines through to the end", 1, true) and sh.history:find("\"Mine-Warden\"", 1, true)
    and sh.history:find("Gold isn't worth a life", 1, true), "History explains the nickname and motto")
  check(sh.history:find("\"VanCleef's Bane\"", 1, true), "and names the other name that stuck")
  check(sh.stats.names == "Mine-Warden and VanCleef's Bane", "Names earned statistic, the worn one first: " .. tostring(sh.stats.names))
  local threads = RPGDialogueCharDB.threads
  RPGDialogueCharDB.threads = {}
  ns.Compose.SourcesChanged(); ns.Compose.Refresh()
  sh = ns.Compose.Sheet(true)
  check(sh.nickname == "VanCleef's Bane" and sh.motto == "Every mask comes off.", "no story: the dungeon master felled names them: " .. tostring(sh.nickname))
  check(sh.history:find("Was there when Edwin VanCleef fell in the Deadmines", 1, true), "and History says so")
  ChronicleCharDB.bosses["2"] = { name = "Archmage Arugal", kills = 1, lastSuccess = NOW - 90000, instanceName = "Shadowfang Keep" }
  ChronicleCharDB.bosses["3"] = { name = "Some Random Ogre", kills = 1, lastSuccess = NOW - 100 }
  ns.Compose.SourcesChanged(); ns.Compose.Refresh()
  sh = ns.Compose.Sheet(true)
  check(sh.nickname == "Arugal's Bane", "the hardest master felled, not the latest: " .. tostring(sh.nickname))
  ChronicleCharDB.bosses["2"], ChronicleCharDB.bosses["3"] = nil, nil
  ChronicleCharDB.quests = { { time = NOW - 500, title = "The Defias Brotherhood", status = "completed", zone = "Westfall" },
    { time = NOW - 900, title = "Wanted: Hogger", status = "completed", zone = "Elwynn Forest" } }
  ns.Compose.SourcesChanged(); ns.Compose.Refresh()
  sh = ns.Compose.Sheet(true)
  check(sh.nickname == "Defias-Breaker" and sh.motto, "a quest chain outranks a boss: " .. tostring(sh.nickname))
  ChronicleCharDB.quests = { { time = NOW - 900, title = "Wanted: Hogger", status = "completed", zone = "Elwynn Forest" } }
  ChronicleCharDB.bosses = {}
  ns.Compose.SourcesChanged(); ns.Compose.Refresh()
  sh = ns.Compose.Sheet(true)
  check(sh.nickname == "Hogger's Bane" and sh.history:find("Collected the bounty on Hogger", 1, true), "a bounty collected: " .. tostring(sh.nickname))
  ChronicleCharDB.quests = {}
  ns.Compose.SourcesChanged(); ns.Compose.Refresh()
  sh = ns.Compose.Sheet(true)
  check(ns.Compose.Earned() == nil and sh.nickname == "of Elwynn" and sh.motto and sh.icon == "Achievement_Character_Human_Male",
    "nothing earned: a homeland nickname, a class motto, the same icon: " .. tostring(sh.nickname) .. " / " .. tostring(sh.motto))
  ChronicleCharDB.bosses = { ["1"] = { name = "Edwin VanCleef", kills = 1, lastSuccess = NOW - 7000, instanceName = "The Deadmines" } }
  RPGDialogueCharDB.threads = threads
  ns.Compose.SourcesChanged(); ns.Compose.Refresh()
end

-- Earned names, more closely: bounties, how deeds rank, choosing a name, a name earned just
-- now, and the data itself.
do
  local C, W = ns.Compose, ns.Words
  local function bounty(t) local target, short = C.BountyTarget(t); return tostring(target) .. "|" .. tostring(short) end
  check(bounty('Wanted: "Hogger"') == "Hogger|Hogger", "a bounty title in quotes: " .. bounty('Wanted: "Hogger"'))
  check(bounty("WANTED: Murkdeep!") == "Murkdeep|Murkdeep", "a shouted bounty: " .. bounty("WANTED: Murkdeep!"))
  check(bounty("Wanted - Arnak Grimtotem") == "Arnak Grimtotem|Grimtotem", "a bounty with a dash: " .. bounty("Wanted - Arnak Grimtotem"))
  check(bounty("Wanted: Lieutenant Fangore") == "Lieutenant Fangore|Fangore", "a bounty with a rank")
  check(C.BountyTarget("Wanted: Syndicate Personnel") == nil, "a bounty on a crowd earns no name")
  check(C.BountyTarget("The Wanted Poster") == nil, "only titles that start with Wanted")

  local threads, bosses = RPGDialogueCharDB.threads, ChronicleCharDB.bosses
  RPGDialogueCharDB.threads, ChronicleCharDB.bosses = {}, {}
  local function with(quests)
    ChronicleCharDB.quests = quests
    C.SourcesChanged(); C.Refresh()
    return C.Sheet(true)
  end
  local sh = with({ { time = NOW - 300, title = "Wanted: Lieutenant Fangore", status = "completed", zone = "Redridge Mountains" } })
  check(sh.nickname == "Fangore's Bane" and sh.motto == "Rank doesn't stop a blade.", "a known bounty has its own saying: " .. tostring(sh.motto))
  sh = with({ { time = NOW - 9000, title = "Princess Must Die!", status = "completed", zone = "Elwynn Forest" },
    { time = NOW - 100, title = "The Defias Brotherhood", status = "completed", zone = "Westfall" } })
  check(sh.nickname == "Defias-Breaker", "the longer chain names them, even done later: " .. tostring(sh.nickname))
  sh = with({ { time = NOW - 100, title = "Mor'Ladim", status = "completed", zone = "Duskwood" },
    { time = NOW - 9000, title = "Morbent Fel", status = "completed", zone = "Duskwood" } })
  check(sh.nickname == "Lamp-Lighter", "between equal chains the first one done sticks: " .. tostring(sh.nickname))
  sh = with({ { time = NOW - 100, title = "Whirlwind Weapon", status = "completed" } })
  check(sh.nickname == "of Elwynn", "another class's chain earns a priest nothing")
  RPGDialogueCharDB.threads = { stalvan = { state = "resolved", beats = { a = 1 }, t = NOW - 50 } }
  sh = with({ { time = NOW - 100, title = "The Legend of Stalvan", status = "completed", zone = "Duskwood" } })
  check(#C.EarnedAll() == 1 and sh.nickname == "Stalvan's Witness", "the same name from a story and a chain counts once")
  RPGDialogueCharDB.threads = {}

  -- Choosing which name to wear
  ChronicleCharDB.bosses = { ["1"] = { name = "Edwin VanCleef", kills = 1, lastSuccess = NOW - 7000, instanceName = "The Deadmines" } }
  sh = with({ { time = NOW - 900, title = "The Defias Brotherhood", status = "completed", zone = "Westfall" },
    { time = NOW - 800, title = "Wanted: Hogger", status = "completed", zone = "Elwynn Forest" } })
  check(#C.EarnedAll() == 3 and sh.nickname == "Defias-Breaker", "three names, the best worn")
  SlashCmdList.AUTOTRP("names")
  ns.TRP.Claim("nickname")
  SlashCmdList.AUTOTRP("name 3")
  check(C.Nickname() == "Hogger's Bane", "/atrp name wears a lesser one: " .. tostring(C.Nickname()))
  check(ns.TRP.FIELDS.nickname.read(profiles[ns.char.profileID]) == "Hogger's Bane", "and writes it: " .. tostring(ns.TRP.FIELDS.nickname.read(profiles[ns.char.profileID])))
  SlashCmdList.AUTOTRP("name vancleef's bane")
  check(C.Nickname() == "VanCleef's Bane", "/atrp name takes the name itself")
  SlashCmdList.AUTOTRP("name 9")
  check(C.Nickname() == "VanCleef's Bane", "a number with no name changes nothing")
  SlashCmdList.AUTOTRP("name auto")
  check(ns.char.chosenName == nil and C.Nickname() == "Defias-Breaker", "/atrp name auto goes back to the best")
  ns.char.chosenName = "quest:Gone Forever"
  check(C.Nickname() == "Defias-Breaker", "a chosen name no longer earned falls back")
  ns.char.chosenName = nil

  -- A name earned just now: noticed once, proud, a line in chat, and the Lately glance.
  ns.char.names = nil
  check(#C.NoticeNames() == 0 and ns.char.names["quest:The Defias Brotherhood"], "names already earned are taken in quietly")
  local said = {}
  local oldChat = DEFAULT_CHAT_FRAME.AddMessage
  DEFAULT_CHAT_FRAME.AddMessage = function(_, m) said[#said + 1] = m end
  ns.char.mood.emo.proud = nil
  ChronicleCharDB.quests[#ChronicleCharDB.quests + 1] = { time = NOW - 5, title = "The People's Militia", status = "completed", zone = "Westfall" }
  ChronicleCharDB.quests[#ChronicleCharDB.quests + 1] = { time = NOW - 200000, title = "Big Game Hunter", status = "completed" }
  C.SourcesChanged(); C.Refresh()
  ns.Mood.Watch()
  DEFAULT_CHAT_FRAME.AddMessage = oldChat
  local line = table.concat(said, " ")
  check(line:find("A name has stuck: \"Militia-Hand\"", 1, true) and line:find("Look after your own", 1, true), "a new name is told in chat: " .. line)
  check(not line:find("Bangalash", 1, true), "a deed days old is taken in quietly")
  check((ns.char.mood.emo.proud or 0) >= 20, "a new name makes them proud")
  check(line:find("You still go by \"Defias-Breaker\"", 1, true), "and says which name is still worn")
  check(#C.NoticeNames() == 0, "and is told only once")
  local g = C.LatelyGlance()
  check(g.TI == "A Name Earned" and g.TX:find("Militia-Hand", 1, true), "Lately: a name earned lately: " .. tostring(g.TX))
  NOW = NOW + 3 * 86400
  C.SourcesChanged(); C.Refresh()
  check(C.LatelyGlance().TI ~= "A Name Earned", "and lets it go after a couple of days")
  NOW = NOW - 3 * 86400

  -- The data: every entry is whole, every story is one RPG Dialogue has, names are unique.
  local bad, nicks = {}, {}
  local function whole(where, e)
    if type(e.nick) ~= "string" or e.nick == "" or type(e.icon) ~= "string" then bad[#bad + 1] = where end
    if e.motto and not e.motto:find("[%.!%?]$") then bad[#bad + 1] = where .. " motto" end
  end
  for id, e in pairs(W.EARNED_STORY) do
    whole("story " .. id, e)
    if not ns.RPGDNames.threads[id] then bad[#bad + 1] = "story " .. id .. " not in RPG Dialogue" end
  end
  for title, e in pairs(W.EARNED_QUEST) do
    whole("quest " .. title, e)
    if type(e.deed) ~= "string" or not e.tier then bad[#bad + 1] = "quest " .. title .. " deed/tier" end
  end
  for i, e in ipairs(W.EARNED_BOSS) do
    whole("boss " .. tostring(e.name), e)
    if nicks[e.nick] then bad[#bad + 1] = "boss nick twice: " .. e.nick end
    nicks[e.nick] = true
  end
  check(#bad == 0, "earned-name data is whole: " .. table.concat(bad, ", "))
  check(#W.EARNED_BOSS >= 30, "every dungeon and raid master: " .. #W.EARNED_BOSS)

  ChronicleCharDB.quests = {}
  RPGDialogueCharDB.threads, ChronicleCharDB.bosses = threads, bosses
  ns.char.names = nil
  C.SourcesChanged(); C.Refresh()
end

-- Auto TRP's own record of deeds: names are earned without Chronicle, and nothing it sees
-- is lost when Chronicle is off.
do
  local C, Deeds = ns.Compose, ns.Sources.Deeds
  local chron, threads = ChronicleCharDB, RPGDialogueCharDB.threads
  ChronicleCharDB, RPGDialogueCharDB.threads = nil, {}
  ns.char.deeds, ns.char.names = nil, nil
  C.SourcesChanged(); C.Refresh()
  check(C.Earned() == nil and C.Nickname() == "of Elwynn", "no Chronicle, nothing seen yet: no earned name")
  -- Turning a quest in: the title from the quest window...
  GetTitleText = function() return "The Defias Brotherhood" end
  GetQuestID = function() return 166 end
  state.zone = "Westfall"
  event("QUEST_COMPLETE")
  event("QUEST_TURNED_IN", 166, 0, 0)
  check(ns.char.deeds.quests["The Defias Brotherhood"] and ns.char.deeds.quests["The Defias Brotherhood"].zone == "Westfall",
    "a quest turned in is recorded with where it was")
  -- ...or from the quest log by its ID.
  C_QuestLog = { GetTitleForQuestID = function(id) return id == 88 and "Princess Must Die!" or nil end }
  event("QUEST_TURNED_IN", 88, 0, 0)
  check(ns.char.deeds.quests["Princess Must Die!"], "or by its ID, without the quest window")
  C_QuestLog = nil
  local t1 = ns.char.deeds.quests["The Defias Brotherhood"].t
  NOW = NOW + 10
  event("QUEST_COMPLETE"); event("QUEST_TURNED_IN", 166, 0, 0)
  check(ns.char.deeds.quests["The Defias Brotherhood"].t == t1, "only the first time counts")
  NOW = NOW - 10
  C.Refresh()
  check(C.Nickname() == "Defias-Breaker", "a chain recorded by Auto TRP earns its name without Chronicle: " .. tostring(C.Nickname()))
  -- A master brought down
  GetInstanceInfo = function() return "Shadowfang Keep", "party" end
  event("ENCOUNTER_END", 1, "Archmage Arugal", 1, 5, 0)
  check(not ns.char.deeds.bosses["Archmage Arugal"], "a failed attempt isn't a kill")
  event("ENCOUNTER_END", 1, "Archmage Arugal", 1, 5, 1)
  event("ENCOUNTER_END", 1, "Archmage Arugal", 1, 5, 1)
  local b = ns.char.deeds.bosses["Archmage Arugal"]
  check(b and b.where == "Shadowfang Keep" and b.kills == 2, "a master's fall is recorded once, with the place and the count")
  C.Refresh()
  local names = {}
  for _, e in ipairs(C.EarnedAll()) do names[#names + 1] = e.nick end
  check(table.concat(names, ",") == "Defias-Breaker,Pig-Sticker,Arugal's Bane", "every name from the record: " .. table.concat(names, ","))
  local st = C.Stats()
  check(st.foes == "1" and st.jobs == "2", "statistics count the record too: " .. tostring(st.foes) .. "/" .. tostring(st.jobs))
  -- Chains finished before the record began, where the game can list them.
  local TITLES = { [101] = "The Green Hills of Stranglethorn", [102] = "Kill Some Boars", [103] = 'Wanted: "Hogger"' }
  C_QuestLog = { GetAllCompletedQuestIDs = function() return { 101, 102, 103, 104 } end,
    GetTitleForQuestID = function(id) return TITLES[id] end }
  local said = {}
  local oldChat = DEFAULT_CHAT_FRAME.AddMessage
  DEFAULT_CHAT_FRAME.AddMessage = function(_, m) said[#said + 1] = m end
  C.NoticeNames()
  check(ns.Sources.Deeds.Backfill() == 2, "the backfill takes in only quests that earn a name")
  check(ns.char.deeds.quests["The Green Hills of Stranglethorn"] and not ns.char.deeds.quests["Kill Some Boars"], "and leaves the rest")
  check(ns.Sources.Deeds.Backfill() == 0, "and takes nothing in twice")
  C.Refresh(); ns.Mood.Watch()
  DEFAULT_CHAT_FRAME.AddMessage = oldChat
  check(#said == 0 and C.LatelyGlance().TI ~= "A Name Earned", "names from before are taken in quietly")
  local hasPages = false
  for _, e in ipairs(C.EarnedAll()) do if e.nick == "Page-Gatherer" then hasPages = true end end
  check(hasPages, "and earn their names")
  C_QuestLog = nil
  check(ns.Sources.Deeds.Backfill() == 0, "no backfill where the game can't list them")
  -- With Chronicle back, the earlier of the two times stands and nothing is counted twice.
  ChronicleCharDB = chron
  ChronicleCharDB.quests = { { time = NOW - 99999, title = "The Defias Brotherhood", status = "completed", zone = "Westfall" } }
  ChronicleCharDB.bosses = { ["1"] = { name = "Archmage Arugal", kills = 1, lastSuccess = NOW - 5000, instanceName = "Shadowfang Keep" } }
  C.SourcesChanged(); C.Refresh()
  check(C.Finished()["The Defias Brotherhood"].t == NOW - 99999, "the earlier time of the two sources stands")
  check(#C.Bosses() == 1 and C.Bosses()[1].first == NOW - 5000, "a master in both counts once")
  check(C.Stats().foes == "1", "and once in the statistics")
  ChronicleCharDB.quests, ChronicleCharDB.bosses = {}, { ["1"] = { name = "Edwin VanCleef", kills = 1, lastSuccess = NOW - 7000, instanceName = "The Deadmines" } }
  RPGDialogueCharDB.threads = threads
  ns.char.deeds, ns.char.names = nil, nil
  GetTitleText, GetQuestID, GetInstanceInfo = nil, nil, nil
  state.zone = "Duskwood"
  C.SourcesChanged(); C.Refresh()
end

-- 0.20.0 fixes: statistics in order, switched off means taken down, the mood journal command,
-- ranks on the character's own ladder, goals as written, jobs and victories without Chronicle.
do
  local C, Deeds = ns.Compose, ns.Sources.Deeds
  local said = {}
  local oldChat = DEFAULT_CHAT_FRAME.AddMessage
  local function listen() said = {}; DEFAULT_CHAT_FRAME.AddMessage = function(_, m) said[#said + 1] = m end end
  local function stop() DEFAULT_CHAT_FRAME.AddMessage = oldChat end
  local function labels()
    local out = {}
    for _, e in ipairs(p.characteristics.MI) do out[#out + 1] = tostring(e.NA) end
    return table.concat(out, ",")
  end
  local function statIndex(label)
    for i, e in ipairs(p.characteristics.MI) do if e.ID == 1 and e.NA == label then return i end end
  end

  -- The counts are "On the Record" at the foot of History, grouped and with icons; who the
  -- character is at a glance (faction, guild, level...) stays in Additional information.
  listen(); SlashCmdList.AUTOTRP("claim all"); stop()
  ns.UI.Update(true)
  local function hist() return p.about.T3.HI.TX or "" end
  check(hist():find("{h2:c}On the Record{/h2}", 1, true), "History ends with the record")
  check(hist():find("{h3}The Road{/h3}", 1, true) and hist():find("{h3}The Road{/h3}", 1, true) < hist():find("{h3}Blood and Battle{/h3}", 1, true),
    "the record is grouped, in order")
  check(hist():find("{icon:Ability_Rogue_FeignDeath:18} Deaths: ", 1, true), "each line has its icon")
  check(not hist():find("None yet", 1, true), "nothing that has nothing to show")
  check(not hist():find("Faction:", 1, true) and statIndex("Faction") ~= nil and statIndex("Level") ~= nil,
    "faction and level stay in Additional information")
  check(statIndex("Deaths") == nil and statIndex("Wealth") == nil, "the counts aren't there")
  -- A count an earlier version wrote into Additional information is taken down; the player's own stay.
  local MI = p.characteristics.MI
  MI[#MI + 1] = { ID = 1, NA = "Favourite ale", VA = "Thunderbrew" }
  MI[#MI + 1] = { ID = 1, NA = "Lands explored", VA = "4" }
  ns.db.owned[ns.char.profileID].stat_lands = "4"
  ns.UI.Update(true)
  check(statIndex("Lands explored") == nil and statIndex("Favourite ale") ~= nil, "old entries come down, the player's stay: " .. labels())

  -- Switched off, a statistic is taken off the record; switched on, it comes back.
  ns.db.fields.stat_deaths = false
  ns.UI.Update(true)
  check(not hist():find(" Deaths: ", 1, true) and ns.TRP.Status("stat_deaths") == "off", "a statistic switched off is taken down")
  ns.db.fields.stat_deaths = true
  ns.UI.Update(true)
  check(hist():find(" Deaths: ", 1, true), "and comes back when switched on")
  -- The whole set at once.
  ns.db.fields.stats = false
  ns.UI.Update(true)
  check(not hist():find("On the Record", 1, true) and statIndex("Level") == nil and statIndex("Favourite ale") ~= nil,
    "the master switch takes them all down, and not the player's own")
  ns.db.fields.stats = true
  ns.UI.Update(true)
  check(hist():find("On the Record", 1, true) and statIndex("Level") ~= nil, "and puts them back")
  -- One the player edited is theirs: switching it off leaves their words.
  p.characteristics.MI[statIndex("Level")].VA = "Old enough"
  ns.db.fields.stat_level = false
  ns.UI.Update(true)
  check(statIndex("Level") and p.characteristics.MI[statIndex("Level")].VA == "Old enough"
    and ns.TRP.Status("stat_level") == "off", "an edited entry isn't taken down")
  ns.db.fields.stat_level = true
  check(ns.TRP.Status("stat_level") == "yours", "it's the player's now")
  -- A glance switched off is hidden, its text kept; back on, it shows again.
  local slot = tostring(ns.char.glanceSlots.marks)
  ns.db.fields.glance_marks = false
  ns.UI.Update(true)
  check(p.misc.PE[slot].AC == false and p.misc.PE[slot].TX, "a glance switched off is hidden")
  local v1 = p.misc.v
  ns.UI.Update(true)
  check(p.misc.v == v1, "and isn't hidden over and over")
  ns.db.fields.glance_marks = true
  ns.UI.Update(true)
  check(p.misc.PE[slot].AC == true and ns.TRP.Status("glance_marks") == "auto", "and shows again when switched on")
  ChronicleCharDB.rares = {}

  -- /atrp days
  ns.char.days = { [os.date("%Y-%m-%d", NOW)] = { moods = { downcast = 9 }, zones = { Duskwood = 10 } } }
  listen(); SlashCmdList.AUTOTRP("days"); stop()
  check(said[2] and said[2]:find("Today: Downcast, mostly in Duskwood"), "/atrp days lists the mood journal: " .. tostring(said[2]))
  ns.char.days = {}
  listen(); SlashCmdList.AUTOTRP("days"); stop()
  check(said[1] and said[1]:find("Nothing in the mood journal yet"), "and says so when it's empty")

  -- Rank milestones use the character's own ladder, as the Title does.
  UnitRace = function() return "Undead", "Scourge" end
  UnitClass = function() return "Rogue", "ROGUE" end
  UnitFactionGroup = function() return "Horde" end
  ns.char.milestones = nil
  event("PLAYER_LEVEL_UP", 10)
  check(ns.char.milestones and ns.char.milestones[1].rank == "Footpad", "a Forsaken rogue is made Footpad at ten: "
    .. tostring(ns.char.milestones and ns.char.milestones[1].rank))
  -- One saved by an earlier version from the plain class ladder is told by its level.
  ns.char.milestones = { { level = 30, rank = "Cutthroat", zone = "Hillsbrad Foothills", t = NOW - 100 } }
  C.Refresh()
  check(C.History():find("rose to Deathstalker in Hillsbrad Foothills"), "an old milestone reads on the right ladder")
  ns.char.milestones = nil
  UnitRace = function() return "Human", "Human" end
  UnitClass = function() return "Priest", "PRIEST" end
  UnitFactionGroup = function() return "Alliance" end

  -- Every race and class has a rank ladder, and the whole sheet can be written for each.
  local RACES = { Human = "Alliance", Dwarf = "Alliance", NightElf = "Alliance", Gnome = "Alliance",
    Orc = "Horde", Scourge = "Horde", Tauren = "Horde", Troll = "Horde", Goblin = "Horde" }
  local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID", "DEATHKNIGHT" }
  local broken = {}
  for race, faction in pairs(RACES) do
    for _, class in ipairs(CLASSES) do
      UnitRace = function() return race, race end
      UnitClass = function() return class, class end
      UnitFactionGroup = function() return faction end
      ns.World.slow = nil
      local okSheet, sh = pcall(C.Sheet)
      local ladder = C.Ranks({ race = race, class = class, faction = faction })
      if not okSheet or #ladder ~= 7 or not sh.title or not sh.history then
        broken[#broken + 1] = race .. "/" .. class .. (okSheet and "" or (": " .. tostring(sh)))
      end
    end
  end
  check(#broken == 0, "every race and class has a ladder and a whole sheet: " .. table.concat(broken, ", "))

  -- With no other addon and nothing earned, every combination still gets a full profile.
  do
    local keep = { RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB, ns.char.deeds, ns.char.names, ns.char.milestones, ns.char.finds }
    RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB = nil, nil, nil
    ns.char.deeds, ns.char.names, ns.char.milestones, ns.char.finds = nil, nil, nil, nil
    local thin = {}
    for race, faction in pairs(RACES) do
      for _, class in ipairs(CLASSES) do
        UnitRace = function() return race, race end
        UnitClass = function() return class, class end
        UnitFactionGroup = function() return faction end
        ns.World.slow = nil
        C.SourcesChanged()
        local okSheet, sh = pcall(C.Sheet)
        local missing = {}
        if not okSheet then missing[1] = tostring(sh) else
          for _, k in ipairs({ "currently", "bearing", "history", "physical", "title", "fulltitle", "motto", "nickname", "icon", "walkup", "ooc",
            "age", "eyes", "height", "build", "relationship" }) do
            if sh[k] == nil or sh[k] == "" then missing[#missing + 1] = k end
          end
          if not sh.traits or #sh.traits < 3 then missing[#missing + 1] = "traits" end
          if select(2, (sh.bearing or ""):gsub("%. ", "")) < 2 then missing[#missing + 1] = "bearing (short)" end
          if select(2, (sh.history or ""):gsub("%. ", "")) < 2 then missing[#missing + 1] = "history (short)" end
          for _, g in ipairs({ "mood", "lately", "company", "ambition", "marks" }) do
            local v = sh.glances[g]
            if not v or not v.TX or v.TX == "" or not v.TI or not v.IC then missing[#missing + 1] = "glance " .. g end
          end
          for _, k in ipairs({ "deaths", "lands", "road", "dungeons", "foes", "rares", "slain", "jobs", "wealth", "crafts", "standing", "books", "names", "spell",
            "fish", "made", "gathered", "duels", "battles", "gold", "inns", "hit", "renown", "keepsake" }) do
            if not sh.stats[k] then missing[#missing + 1] = "stat " .. k end
          end
        end
        if #missing > 0 then thin[#thin + 1] = race .. "/" .. class .. ": " .. table.concat(missing, ",") end
      end
    end
    check(#thin == 0, "a bare character of every race and class has every field filled: " .. table.concat(thin, " | "))

    -- Auto TRP's own record from game events fills the statistics without any other addon.
    UnitRace = function() return "Human", "Human" end
    UnitClass = function() return "Priest", "PRIEST" end
    UnitFactionGroup = function() return "Alliance" end
    ns.char.deeds = nil
    local log
    CombatLogGetCurrentEventInfo = function() return unpack(log) end
    for i = 1, 12 do
      log = { 0, "PARTY_KILL", false, "Player-1-0001", "Aldric", 0, 0, "Creature-1", "Defias Bandit" }
      event("COMBAT_LOG_EVENT_UNFILTERED")
    end
    log = { 0, "PARTY_KILL", false, "Player-2-0002", "Someone", 0, 0, "Creature-2", "Murloc" }
    event("COMBAT_LOG_EVENT_UNFILTERED")
    ns.char.lastFight = { foe = "Hogger", t = NOW }
    event("PLAYER_DEAD")
    local inInst = IsInInstance
    IsInInstance = function() return true, "party" end
    GetInstanceInfo = function() return "The Deadmines" end
    event("ZONE_CHANGED_NEW_AREA")
    IsInInstance = inInst
    local seenZones = ns.char.seen.zones
    ns.char.seen.zones = { ["Elwynn Forest"] = NOW - 3 * 86400, Westfall = NOW - 86400 }
    C.SourcesChanged(); C.Refresh()
    local st = C.Stats()
    check(st.slain == "12, all of them Defias Bandits", "kills from the combat log, only the player's: " .. tostring(st.slain))
    check(st.deaths == "1, to Hogger", "a death, with who did it: " .. tostring(st.deaths))
    check(st.dungeons == "1", "a dungeon entered: " .. tostring(st.dungeons))
    ns.char.seen.zones = ns.char.seen.zones or {}
    ns.char.seen.zones["The Deadmines"] = NOW - 5 * 86400
    C.SourcesChanged(); C.Refresh()
    local isLand = false
    for _, z in ipairs(ns.cache.deeds.zones) do if z.name == "The Deadmines" then isLand = true end end
    check(not isLand, "a dungeon entered isn't counted as a land")
    ns.char.seen.zones["The Deadmines"] = nil
    check(st.lands == "2" and st.road == "3", "lands and days on the road from Auto TRP's own record: "
      .. tostring(st.lands) .. ", " .. tostring(st.road))
    ns.char.seen.zones = seenZones
    CombatLogGetCurrentEventInfo = nil
    RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB = keep[1], keep[2], keep[3]
    ns.char.deeds, ns.char.names, ns.char.milestones, ns.char.finds = keep[4], keep[5], keep[6], keep[7]
    C.SourcesChanged()
  end
  UnitRace = function() return "Human", "Human" end
  UnitClass = function() return "Warlock", "WARLOCK" end
  UnitFactionGroup = function() return "Alliance" end
  C.Refresh()
  check(C.Title() == "Summoner", "a human warlock has a title: " .. tostring(C.Title()))
  UnitClass = function() return "Priest", "PRIEST" end
  ns.World.slow = nil
  C.Refresh()

  -- A Chronicle goal keeps its own ending.
  local goals = ChronicleCharDB.goals
  ChronicleCharDB.goals = { { text = "Will I ever see Theramore?", done = false, created = NOW } }
  C.SourcesChanged(); C.Refresh()
  check(C.AmbitionGlance().TX == "Will I ever see Theramore?", "a goal with its own ending gets no extra full stop: " .. C.AmbitionGlance().TX)
  ChronicleCharDB.goals = { { text = string.rep("walk the length of the world ", 8), done = false, created = NOW } }
  C.SourcesChanged(); C.Refresh()
  check(C.AmbitionGlance().TX:find("%.%.%.$") and not C.AmbitionGlance().TX:find("%.%.%.%.$"), "a long goal ends in '...' only")
  ChronicleCharDB.goals = goals

  -- Without Chronicle: a job just done, and a master felled again, reach Lately.
  local chron = ChronicleCharDB
  ChronicleCharDB = nil
  ns.char.deeds, ns.char.names, ns.char.finds, ns.char.lastFight = nil, nil, nil, nil
  RPGDialogueCharDB.npc.farley.last = NOW - 90000
  GetTitleText = function() return "The Collector" end
  GetQuestID = function() return 123 end
  state.zone = "Elwynn Forest"
  event("QUEST_COMPLETE"); event("QUEST_TURNED_IN", 123, 0, 0)
  C.Refresh()
  check(C.LatelyGlance().TX:find('"The Collector", in Elwynn Forest'), "a job done reaches Lately without Chronicle: " .. C.LatelyGlance().TX)
  ns.char.deeds.quests["The Collector"].t = NOW - 7200
  ns.char.deeds.bosses["Hogger"] = { t = NOW - 5 * 86400, last = NOW - 5 * 86400, where = "Elwynn Forest", kills = 1 }
  C.SourcesChanged(); C.Refresh()
  check(C.LatelyGlance().TI ~= "Fresh Victory", "a master felled days ago isn't news")
  GetInstanceInfo = function() return "Elwynn Forest", "none" end
  event("ENCOUNTER_END", 1, "Hogger", 1, 5, 1)
  C.Refresh()
  check(C.LatelyGlance().TI == "Fresh Victory", "felled again, it's news at once")
  -- The record forgets its oldest quests past the limit, but never one that earns a name.
  local keep = Deeds.KEEP_QUESTS
  Deeds.KEEP_QUESTS = 3
  ns.char.deeds = nil
  Deeds.Quest("The Defias Brotherhood", 166, "Westfall", NOW - 500)
  Deeds.Quest("Kill Some Boars", 1, "Elwynn Forest", NOW - 400)
  Deeds.Quest("Bounty on Murlocs", 2, "Elwynn Forest", NOW - 300)
  Deeds.Quest("A Fishy Peril", 3, "Elwynn Forest", NOW - 200)
  local q = ns.char.deeds.quests
  check(q["The Defias Brotherhood"] and not q["Kill Some Boars"], "the oldest quest is forgotten, never a name-earning one")
  Deeds.KEEP_QUESTS = keep
  ChronicleCharDB = chron
  ns.char.deeds, ns.char.names = nil, nil
  GetTitleText, GetQuestID, GetInstanceInfo = nil, nil, nil
  state.zone = "Duskwood"
  C.SourcesChanged(); C.Refresh()

  -- Item info arriving re-reads gear only when the last read was waiting on a name.
  ns.World.slow = { t = NOW, gear = {}, reagents = {} }
  event("GET_ITEM_INFO_RECEIVED", 1234, true)
  check(not ns.World.slow.dirty, "item info for something else costs nothing")
  ns.World.slow.gear.incomplete = true
  event("GET_ITEM_INFO_RECEIVED", 1234, true)
  check(ns.World.slow.dirty, "item info the gear was waiting on reads it again")
  ns.World.slow = nil
end

-- The most cast spell: counted from the character's own casts, swings, hearthstone,
-- gathering, crafting and items left out; a statistic, and a line in Personality.
do
  local C = ns.Compose
  local SPELLS = { [2061] = "Flash Heal", [139] = "Renew", [6603] = "Attack", [8690] = "Hearthstone", [746] = "Linen Bandage",
    [3908] = "Tailoring", [17] = "Power Word: Shield" }
  local oldInfo = GetSpellInfo
  GetSpellInfo = function(id) return SPELLS[id] end
  IsPlayerSpell = function(id) return id ~= 746 end
  ns.char.casts = nil
  check(C.Stats().spell == "None yet" and not (C.Bearing() or ""):find("Flash Heal"), "nothing cast yet: None yet, no line")
  local function cast(id, times) for _ = 1, times do event("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-guid", id) end end
  cast(2061, 9); cast(139, 4); cast(6603, 40); cast(8690, 3); cast(746, 20)
  ns.World.SetContext("craft", "Tailoring"); cast(3908, 30); ns.World.SetContext("none")
  local n = ns.char.casts.n
  check(n["Flash Heal"] == 9 and n["Renew"] == 4, "the character's own spells are counted")
  check(not n["Attack"] and not n["Hearthstone"] and not n["Linen Bandage"] and not n["Tailoring"],
    "swings, the hearthstone, items and crafting are not")
  check(C.Stats().spell:find("^Flash Heal, "), "a few casts: the statistic, not yet a habit: " .. C.Stats().spell)
  cast(2061, 1)
  check(C.Stats().spell == "Flash Heal, 10 times", "the most cast spell is a statistic: " .. tostring(C.Stats().spell))
  check(not C.Bearing():find("Flash Heal"), "but not yet a habit worth a line")
  cast(17, 60)
  local top = C.TopSpells(2)
  check(top[1].name == "Power Word: Shield" and top[2].name == "Flash Heal" and #top == 2, "the most cast comes first")
  local b = C.Bearing()
  check(b:find("Power Word: Shield", 1, true) and b:find("spell", 1, true), "Personality names the habit: " .. b:match("[^\n]*Shield[^\n]*"))
  check(C.Stats().spell == "Power Word: Shield, 60 times", "and the statistic follows: " .. tostring(C.Stats().spell))
  local rpgd = RPGDialogueCharDB
  RPGDialogueCharDB = nil
  C.SourcesChanged(); C.Refresh()
  check((C.Bearing() or ""):find("Power Word: Shield", 1, true), "without RPG Dialogue, the habit: " .. tostring(C.Bearing()))
  check(#(C.Bearing() or "") > 60, "and a class's disposition, so Personality isn't bare")
  local tr = C.Traits()
  local kind
  for _, t in ipairs(tr or {}) do if t.LT == "Kind" then kind = t.V2 end end
  check(tr and #tr >= 3 and kind == 14, "without RPG Dialogue, the traits lean by class and race")
  check(select(2, C.History():gsub("%. ", "")) >= 2, "a sparse History still says rank and where: " .. C.History():match("^[^\n]*"))
  RPGDialogueCharDB = rpgd
  UnitClass = function() return "Warrior", "WARRIOR" end
  C.SourcesChanged(); C.Refresh()
  check(C.Bearing():find("ability", 1, true), "a warrior's is an ability")
  UnitClass = function() return "Priest", "PRIEST" end
  local said = {}
  local oldChat = DEFAULT_CHAT_FRAME.AddMessage
  DEFAULT_CHAT_FRAME.AddMessage = function(_, m) said[#said + 1] = m end
  SlashCmdList.AUTOTRP("spells")
  DEFAULT_CHAT_FRAME.AddMessage = oldChat
  check(table.concat(said):find("Power Word: Shield 60, Flash Heal 10, Renew 4", 1, true), "/atrp spells lists them: " .. table.concat(said))
  check(ns.TRP.FIELDS.stat_spell ~= nil, "the statistic has its own switch")
  ns.char.casts, IsPlayerSpell, GetSpellInfo = nil, nil, oldInfo
  C.SourcesChanged(); C.Refresh()
end

-- Total RP 3 alone: no RPG Dialogue, Social Diary or Chronicle. A session of play is
-- simulated through game events, and Auto TRP's own reading (Sources/Self.lua) has to give
-- a profile as full as the addons would: traits, Personality, five paragraphs of History,
-- an alignment in the Full title, real glances and statistics, and no other player named.
do
  local C, Self = ns.Compose, ns.Sources.Self
  local keep = { RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB }
  local keepChar = {}
  for _, k in ipairs({ "self", "deeds", "names", "milestones", "finds", "casts", "lastFight", "chosenName", "changes", "watched" }) do keepChar[k] = ns.char[k] end
  local keepZones = ns.char.seen.zones
  local apiNames = { "UnitGUID", "UnitName", "UnitLevel", "UnitIsPlayer", "UnitExists", "UnitCanAttack", "UnitClassification",
    "GetTitleText", "GetQuestID", "ItemTextGetItem", "ItemTextGetCreator", "CombatLogGetCurrentEventInfo", "GetPlayerTradeMoney",
    "GetTargetTradeMoney", "UnitReaction", "UnitFactionGroup", "UnitCreatureType" }
  local keepAPI = {}
  for _, k in ipairs(apiNames) do keepAPI[k] = _G[k] end
  local keepState = { zone = state.zone, sub = state.sub, resting = state.resting, grouped = state.grouped }
  RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB = nil, nil, nil
  for k in pairs(keepChar) do ns.char[k] = nil end
  ns.char.seen.zones = { ["Elwynn Forest"] = NOW - 20 * 86400, Westfall = NOW - 9 * 86400, ["Redridge Mountains"] = NOW - 4 * 86400,
    Duskwood = NOW - 86400 }
  state.zone, state.sub, state.resting = "Elwynn Forest", "Lion's Pride Inn", true

  -- The unit under the cursor: the NPC in a window, the target in a fight.
  local npc, target = {}, {}
  UnitGUID = function(u) if u == "npc" then return npc.guid end return "Player-1-0001" end
  UnitName = function(u) if u == "npc" then return npc.name end if u == "target" then return target.name end return "Aldric" end
  UnitIsPlayer = function(u) return (u == "target" and target.player) or (u == "npc" and npc.player) or false end
  local level = 2
  UnitLevel = function(u) if u == "target" then return target.level end return level end
  UnitExists = function(u) return u == "target" and target.name ~= nil end
  UnitCanAttack = function() return target.name ~= nil end
  UnitClassification = function() return target.class or "normal" end
  local function visit(ev, name, guid) npc.name, npc.guid = name, guid or ("Creature-0-1-" .. name); event(ev) end

  -- The first trainer, at the very start; then the people of Goldshire, again and again.
  visit("TRAINER_SHOW", "Priestess Josetta")
  level = 22
  for _ = 1, 10 do visit("GOSSIP_SHOW", "Innkeeper Farley"); visit("QUEST_DETAIL", "Marshal Dughan") end
  for _ = 1, 9 do visit("MERCHANT_SHOW", "Brog Hamfist"); visit("GOSSIP_SHOW", "Innkeeper Farley") end
  visit("GOSSIP_SHOW", "Stormwind City Guard")
  visit("QUEST_DETAIL", "Wanted Poster", "GameObject-0-1-99")
  npc.player = true; visit("GOSSIP_SHOW", "Brannigan", "Player-9-0009"); npc.player = false
  event("MERCHANT_CLOSED")

  -- Jobs done in Goldshire: storylines, one of them seen through.
  local qid = 500
  local function turnIn(title, zone)
    state.zone = zone or "Elwynn Forest"
    qid = qid + 1
    GetTitleText = function() return title end
    GetQuestID = function() return qid end
    event("QUEST_COMPLETE"); event("QUEST_TURNED_IN", qid, 0, 0)
  end
  for _, q in ipairs({ "Riverpaw Gnoll Bounty", "Protect the Frontier", "Find the Lost Guards", "Wanted: \"Hogger\"",
    "Young Lovers", "Kobold Camp Cleanup", "A Fishy Peril" }) do turnIn(q) end
  state.resting = false
  turnIn("The Killing Fields", "Westfall"); turnIn("Poor Old Blanchy", "Westfall")
  state.zone, state.resting = "Elwynn Forest", true

  -- Kindness to strangers (and a party member), from the combat log; others' lines cost nothing.
  local log
  CombatLogGetCurrentEventInfo = function() return unpack(log) end
  local function cl(sub, src, destFlags, aura)
    log = { 0, sub, false, src, "x", 0, 0, "Player-9-0009", "Brannigan", destFlags, 0, 2061, "Flash Heal", 2, aura }
    event("COMBAT_LOG_EVENT_UNFILTERED")
  end
  for _ = 1, 400 do cl("SPELL_HEAL", "Player-1-0001", 0x408) end
  for _ = 1, 40 do cl("SPELL_HEAL", "Player-1-0001", 0x402) end
  for _ = 1, 12 do cl("SPELL_AURA_APPLIED", "Player-1-0001", 0x408, "BUFF") end
  for _ = 1, 3 do cl("SPELL_RESURRECT", "Player-1-0001", 0x408) end
  for _ = 1, 50 do cl("SPELL_HEAL", "Player-7-0007", 0x408) end
  local n = ns.char.self.n
  check(n.strangerHeals == 400 and n.heals == 40 and n.strangerBuffs == 12 and n.rez == 3,
    "the player's own heals, buffs and resurrections on others are counted, strangers apart: "
    .. n.strangerHeals .. "/" .. n.heals .. "/" .. n.strangerBuffs .. "/" .. n.rez)

  -- Fights: elites and stronger foes are brave; a lowbie of the other side is a gank.
  state.resting = false
  for _ = 1, 30 do target = { name = "Defias Pillager", level = 25, class = "elite" }; event("PLAYER_REGEN_DISABLED") end
  target = { name = "Kestrel", level = 9, player = true }; event("PLAYER_REGEN_DISABLED")
  target = {}
  state.resting = true
  check(n.hardFights == 30 and n.ganks == 1, "fights are read by who they're against: " .. n.hardFights .. "/" .. n.ganks)
  -- A grey foe is an easy fight; a grey one that wasn't hostile (a neutral beast) is a little cruel too.
  do
    local e0, g0 = n.easyFights or 0, n.greyNeutral or 0
    state.resting = false
    UnitReaction = function() return target.reaction end
    target = { name = "Mangy Wolf", level = 5, reaction = 2 }; event("PLAYER_REGEN_DISABLED")
    target = { name = "Young Stag", level = 5, reaction = 4 }; event("PLAYER_REGEN_DISABLED")
    target = { name = "Kobold Miner", level = 21, reaction = 4 }; event("PLAYER_REGEN_DISABLED")
    target = {}
    state.resting = true
    check((n.easyFights or 0) - e0 == 2 and (n.greyNeutral or 0) - g0 == 1,
      "a grey foe is an easy fight, and a grey neutral one is counted apart: "
      .. ((n.easyFights or 0) - e0) .. "/" .. ((n.greyNeutral or 0) - g0))
    n.easyFights, n.greyNeutral = e0 ~= 0 and e0 or nil, g0 ~= 0 and g0 or nil
  end
  -- A critter, the other side's people, a fair duel with a player, and a fight in town.
  do
    local keys = { "critters", "raids", "pvpFights", "guarding", "hardFights", "easyFights" }
    local before = {}
    for _, k in ipairs(keys) do before[k] = n[k] or 0 end
    UnitFactionGroup = function(u) if u == "target" then return target.faction end return "Alliance" end
    UnitCreatureType = function() return target.ctype end
    state.resting = false
    target = { name = "Squirrel", level = 1, ctype = "Critter" }; event("PLAYER_REGEN_DISABLED")
    target = { name = "Kor'kron Scout", level = 22, faction = "Horde" }; event("PLAYER_REGEN_DISABLED")
    target = { name = "Thrall's Envoy", level = 20, faction = "Horde", player = true }; event("PLAYER_REGEN_DISABLED")
    state.resting = true
    target = { name = "Defias Thug", level = 22 }; event("PLAYER_REGEN_DISABLED")
    target = {}
    local d = {}
    for _, k in ipairs(keys) do d[k] = (n[k] or 0) - before[k] end
    check(d.critters == 1 and d.raids == 1 and d.pvpFights == 1 and d.guarding == 1 and d.hardFights == 0 and d.easyFights == 0,
      "a critter, an enemy of the other side, a fair fight with a player and a fight in town are each counted: "
      .. d.critters .. "/" .. d.raids .. "/" .. d.pvpFights .. "/" .. d.guarding)
    for _, k in ipairs(keys) do n[k] = before[k] ~= 0 and before[k] or nil end
  end

  -- Words and gestures, counted (whose, not what); a book, and a player's letter left out.
  for _ = 1, 20 do event("CHAT_MSG_SAY", "well met", "Aldric") end
  for _ = 1, 5 do event("CHAT_MSG_SAY", "hello Aldric", "Kestrel") end
  for _ = 1, 4 do event("CHAT_MSG_TEXT_EMOTE", "You dance with joy.") end
  for _ = 1, 3 do event("CHAT_MSG_TEXT_EMOTE", "You pray to the Gods.") end
  event("CHAT_MSG_TEXT_EMOTE", "Kestrel dances.")
  check(n.says == 20 and n.prayers == 3 and n.playful == 4, "your own /say, prayers and dances are counted, no one else's")
  do
    local pl, em = n.playful, n.emotes
    event("CHAT_MSG_TEXT_EMOTE", "With arms flapping, you strut around. Cluck, Cluck, Chicken!")
    event("CHAT_MSG_TEXT_EMOTE", "You let off a train whistle. Choo Choo!")
    event("CHAT_MSG_TEXT_EMOTE", "Kestrel lets off a train whistle. Choo Choo!")
    check(n.playful - pl == 2 and n.emotes - em == 2, "your own /chicken and /train are playful; someone else's aren't")
    n.playful, n.emotes = pl, em
  end
  do
    local says, emotes, whispers = n.says, n.emotes or 0, n.whispers or 0
    event("CHAT_MSG_YELL", "for the Alliance", "Aldric-Silvermoon")
    event("CHAT_MSG_YELL", "for the Horde", "Aldricson")
    event("CHAT_MSG_EMOTE", "bows low", "Aldric")
    event("CHAT_MSG_EMOTE", "bows back", "Kestrel")
    event("CHAT_MSG_WHISPER_INFORM", "see you at the inn", "Kestrel")
    check(n.says - says == 1 and (n.emotes or 0) - emotes == 1 and (n.whispers or 0) - whispers == 1,
      "your own yells (realm and all), /e and whispers are counted, never a name that only starts like yours")
    n.says, n.emotes, n.whispers = says, emotes ~= 0 and emotes or nil, whispers ~= 0 and whispers or nil
  end
  -- Spells sorted by name, once each: holy work and picked pockets; anything else is nothing.
  do
    local holy, pp = n.holyCasts or 0, n.pickpockets or 0
    local keepSpell = C_Spell
    C_Spell = { GetSpellName = function(id)
      return ({ [990001] = "Flash Heal", [990002] = "Pick Pocket", [990003] = "Frostbolt", [990004] = "Seal of Righteousness" })[id]
    end }
    for _, id in ipairs({ 990001, 990001, 990002, 990003, 990004 }) do event("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", id) end
    event("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", "not a number")
    C_Spell = keepSpell
    check((n.holyCasts or 0) - holy == 3 and (n.pickpockets or 0) - pp == 1,
      "holy spells and picked pockets are counted by name, other spells aren't: "
      .. ((n.holyCasts or 0) - holy) .. "/" .. ((n.pickpockets or 0) - pp))
    n.holyCasts, n.pickpockets = holy ~= 0 and holy or nil, pp ~= 0 and pp or nil
  end
  -- Coin: spent at a merchant (not sales, not elsewhere), given in a trade, auctions posted.
  do
    local spent, given, auc = n.spent or 0, n.coinGiven or 0, n.auctions or 0
    local keepMoney, money = GetMoney, 1000
    GetMoney = function() return money end
    event("PLAYER_MONEY")
    event("MERCHANT_SHOW"); money = 800; event("PLAYER_MONEY"); money = 900; event("PLAYER_MONEY"); event("MERCHANT_CLOSED")
    money = 500; event("PLAYER_MONEY")
    GetMoney = keepMoney
    GetPlayerTradeMoney, GetTargetTradeMoney = function() return 3000 end, function() return 1000 end
    event("TRADE_ACCEPT_UPDATE", 1, 0)
    event("TRADE_ACCEPT_UPDATE", 1, 1)
    local keepErr = ERR_AUCTION_STARTED
    ERR_AUCTION_STARTED = "Auction created."
    event("CHAT_MSG_SYSTEM", "Auction created.")
    ERR_AUCTION_STARTED = keepErr
    check((n.spent or 0) - spent == 200 and (n.coinGiven or 0) - given == 2000 and (n.auctions or 0) - auc == 1,
      "coin spent at a merchant, coin given in a trade both accepted, and auctions are counted: "
      .. ((n.spent or 0) - spent) .. "/" .. ((n.coinGiven or 0) - given) .. "/" .. ((n.auctions or 0) - auc))
    n.spent, n.coinGiven, n.auctions = spent ~= 0 and spent or nil, given ~= 0 and given or nil, auc ~= 0 and auc or nil
  end
  -- Talks: one per visit however many windows open, never a player or a guard; quests turned in.
  do
    local talks, quests = n.talks or 0, n.quests or 0
    visit("GOSSIP_SHOW", "Smith Argus"); visit("MERCHANT_SHOW", "Smith Argus"); event("MERCHANT_CLOSED")
    visit("GOSSIP_SHOW", "Stormwind City Guard")
    npc.player = true; visit("GOSSIP_SHOW", "Kestrel", "Player-9-0010"); npc.player = false
    check((n.talks or 0) - talks == 1,
      "a visit is one talk however many windows it opens, and players and guards aren't counted: " .. ((n.talks or 0) - talks))
    check(quests == 9, "each quest turned in is counted: " .. quests)
    n.talks = talks ~= 0 and talks or nil
    ns.char.self.npcs["Smith Argus"] = nil
  end
  -- A job given up on (through the game's own AbandonQuest, hooked) is counted, and humbles.
  do
    local ab = n.abandoned or 0
    local keepName = GetAbandonQuestName
    GetAbandonQuestName = function() return "Lost in the Woods" end
    AbandonQuest()
    GetAbandonQuestName = keepName
    check((n.abandoned or 0) - ab == 1, "a job given up on is counted once: " .. ((n.abandoned or 0) - ab))
    n.abandoned = ab ~= 0 and ab or nil
  end
  ItemTextGetItem = function() return "The Kaldorei and the Well of Eternity" end
  ItemTextGetCreator = function() return nil end
  event("ITEM_TEXT_BEGIN")
  ItemTextGetItem = function() return "A note for you" end
  ItemTextGetCreator = function() return "Mirelle" end
  event("ITEM_TEXT_BEGIN")
  check(ns.char.self.books["The Kaldorei and the Well of Eternity"] and not ns.char.self.books["A note for you"],
    "books are kept, a player's letter isn't")
  -- A gift: something handed over for nothing back.
  GetPlayerTradeMoney, GetTargetTradeMoney = function() return 50000 end, function() return 0 end
  event("TRADE_ACCEPT_UPDATE", 1, 1)
  check(n.gifts == 1, "a gift in a trade is counted")

  -- Five hours resting in Goldshire, the last of them in company.
  local m0, g0, s0, q0, u0 = n.minutes, n.groupedMin, n.soloMin, n.quietHours, n.unsmilingHours
  for i = 1, 300 do state.grouped = i > 240; Self.Tick(60) end
  state.grouped = false
  -- The first hour had words and dances in it; the next three were silent; the last was in company.
  check(n.minutes - m0 == 300 and n.groupedMin - g0 == 60 and n.soloMin - s0 == 240
    and n.quietHours - q0 == 3 and n.unsmilingHours - u0 == 4,
    "minutes are counted alone or in company, and an hour with no word, emote or company is a quiet one: "
    .. (n.minutes - m0) .. "/" .. (n.groupedMin - g0) .. "/" .. (n.soloMin - s0) .. "/" .. (n.quietHours - q0) .. "/" .. (n.unsmilingHours - u0))
  check(ns.char.self.towns["Goldshire"] and ns.char.self.towns["Goldshire"].min >= 300 and ns.char.self.towns["Goldshire"].quests == 7,
    "time and jobs in Goldshire count for Goldshire, inn and all")

  C.SourcesChanged()
  local sh = C.Sheet()
  local own = C.Persona()
  check(own and own.own, "with Total RP 3 alone, the character is read from what the player does")
  check(own.npcs == nil and own.friends[1] and own.friends[1].name == "Innkeeper Farley" and own.friends[2].name == "Marshal Dughan",
    "the NPCs dealt with most are the people: " .. tostring(own.friends[1] and own.friends[1].name))
  local tr = {}
  for _, t in ipairs(sh.traits or {}) do tr[t.LT] = t.V2 end
  check(#(sh.traits or {}) >= 5 and (tr.Kind or 0) >= 17 and (tr.Good or 0) >= 14 and (tr.Brave or 0) >= 14,
    "the trait bars come from what was done (kind to strangers, brave against elites): Kind " .. tostring(tr.Kind)
    .. ", Good " .. tostring(tr.Good) .. ", Brave " .. tostring(tr.Brave) .. ", " .. #(sh.traits or {}) .. " bars")
  local b = sh.bearing or ""
  check(b:find("Aldric is kind", 1, true) and b:find("Kaldorei and the Well of Eternity", 1, true)
    and b:find("gnoll raids on Elwynn's border", 1, true),
    "Personality: temperament from behaviour, the book read and the stories followed: " .. b)
  local h = sh.history or ""
  local paras = 1
  for _ in h:gmatch("\n\n") do paras = paras + 1 end
  check(paras >= 5, "History has all its paragraphs: " .. paras)
  check(h:find("from Priestess Josetta there", 1, true) or h:find("Priestess Josetta in Elwynn Forest", 1, true), "History tells where the training began: " .. h:match("^[^\n]*"))
  check(h:find("saw the gnoll raids on Elwynn's border through to the end", 1, true), "a storyline seen through is news")
  check(h:find("Innkeeper Farley", 1, true) and h:find("liked in Goldshire", 1, true), "History names the people and the town")
  check(sh.fulltitle == "Lightsworn, Friend of Goldshire", "the Full title has alignment and standing: " .. tostring(sh.fulltitle))
  check(sh.glances.company.TI == "Local Ties" and sh.glances.company.TX:find("Goldshire", 1, true),
    "Company: local ties: " .. sh.glances.company.TX)
  check(sh.glances.lately.TI ~= "Lately" or not sh.glances.lately.TX:find("around"), "Lately has news: " .. sh.glances.lately.TX)
  check(sh.stats.books == "1" and sh.stats.jobs == "9" and sh.stats.names:find("Hogger's Bane", 1, true)
    and sh.stats.crafts ~= "None yet", "the statistics fill: books " .. sh.stats.books .. ", jobs " .. sh.stats.jobs .. ", names " .. sh.stats.names)
  local all = {}
  local function gather(v) if type(v) == "string" then all[#all + 1] = v elseif type(v) == "table" then for _, x in pairs(v) do gather(x) end end end
  gather(sh)
  local text = table.concat(all, "\n")
  check(not text:find("Brannigan") and not text:find("Kestrel") and not text:find("Mirelle"), "no other player is named anywhere")
  if os.getenv("SAMPLES") then
    print("\n=== Total RP 3 alone ===\n" .. sh.title .. " / " .. sh.fulltitle .. "\n\n-- Personality --\n" .. b .. "\n\n-- History --\n" .. h)
    for _, k in ipairs({ "mood", "lately", "company", "ambition", "marks" }) do print(k .. ": " .. sh.glances[k].TI .. ": " .. sh.glances[k].TX) end
    local bars = {}
    for _, t in ipairs(sh.traits) do bars[#bars + 1] = t.LT .. "/" .. t.RT .. " " .. t.V2 end
    print("traits: " .. table.concat(bars, ", "))
  end

  -- With RPG Dialogue back, its choices lead and Auto TRP's own reading only fills gaps.
  RPGDialogueCharDB = keep[1]
  C.SourcesChanged(); C.Refresh()
  check(not C.Persona().own and C.FullTitle() == "Lightsworn, Friend of Goldshire" and C.Persona().friends[1].name == "Marshal Dughan",
    "with RPG Dialogue, its reading comes first")

  for _, k in ipairs(apiNames) do _G[k] = keepAPI[k] end
  for k, v in pairs(keepState) do state[k] = v end
  RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB = keep[1], keep[2], keep[3]
  for _, k in ipairs({ "self", "deeds", "names", "milestones", "finds", "casts", "lastFight", "chosenName", "changes", "watched" }) do ns.char[k] = keepChar[k] end
  ns.char.seen.zones = keepZones
  C.SourcesChanged(); C.Refresh()
end

-- Life on the road (Sources/Life.lua): every hook fed a fake event, with RPG Dialogue,
-- Social Diary and Chronicle all absent, then the writing it feeds.
do
  local C, L = ns.Compose, ns.Sources.Life
  local keep = { RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB, ns.char.deeds, ns.char.finds, ns.char.lastFight, ns.char.milestones }
  RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB = nil, nil, nil
  ns.char.deeds, ns.char.finds, ns.char.lastFight, ns.char.milestones = nil, nil, nil, nil
  ns.char.life = nil
  L.Store().since = NOW - 7200   -- the record has been running a while, so new things are news
  state.zone, state.sub, state.resting, state.combat = "Elwynn Forest", "Goldshire", false, false
  local function life() return ns.char.life end

  -- Fishing: a fishing loot window, fish counted (not grey junk), the first of a kind is news.
  IsFishingLoot = function() return true end
  event("LOOT_OPENED")
  for _ = 1, 6 do event("CHAT_MSG_LOOT", "You receive loot: |cffffffff|Hitem:6303::|h[Raw Slitherskin Mackerel]|h|r.") end
  event("CHAT_MSG_LOOT", "You receive loot: |cff9d9d9d|Hitem:1::|h[Waterlogged Envelope]|h|r.")
  IsFishingLoot = function() return false end
  check(life().fish.n == 6 and life().fish.byName["Raw Slitherskin Mackerel"] == 6, "fish caught are counted, grey junk isn't: " .. tostring(life().fish.n))
  check(life().fish.new and life().fish.new.name == "Raw Slitherskin Mackerel" and life().fish.new.zone == "Elwynn Forest", "a new kind of fish is news, with where")
  -- Gathering: herbs from a gathering loot window.
  ns.World.SetContext("herbs")
  event("LOOT_OPENED")
  event("CHAT_MSG_LOOT", "You receive loot: |cffffffff|Hitem:2447::|h[Peacebloom]|h|rx3.")
  check(life().gather.herbs == 3, "herbs gathered, with how many: " .. tostring(life().gather.herbs))
  ns.World.SetContext("mining"); event("LOOT_OPENED")
  event("CHAT_MSG_LOOT", "You receive loot: |cffffffff|Hitem:2770::|h[Copper Ore]|h|r.")
  check(life().gather.ore == 1, "ore mined")
  -- Crafting: "You create" at a trade.
  ns.World.SetContext("craft", "Cooking")
  event("CHAT_MSG_LOOT", "You create: |cffffffff|Hitem:6890::|h[Smoked Bear Meat]|h|rx5.")
  ns.World.SetContext("none")
  check(life().made.n == 5 and life().made.byProf.Cooking == 5 and life().made.byItem["Smoked Bear Meat"] == 5, "things made, by trade and item")
  -- Duels, from the system line; the other side's name is never kept.
  event("CHAT_MSG_SYSTEM", "Aldric has defeated Brannoc in a duel")
  event("CHAT_MSG_SYSTEM", "Brannoc has defeated Aldric in a duel")
  event("CHAT_MSG_SYSTEM", "Aldric has fled from Brannoc in a duel")
  event("DUEL_FINISHED")
  check(life().duels.won == 1 and life().duels.lost == 2, "duels won and lost (fleeing is a loss): " .. tostring(life().duels.won) .. "/" .. tostring(life().duels.lost))
  local saved = false
  local function find(t, s) for k, v in pairs(t) do if v == s or k == s or (type(v) == "table" and find(v, s)) then return true end end end
  check(not find(life(), "Brannoc"), "the other duellist's name is never kept")
  -- Money: looted coin, quest rewards, repairs, vendor buying and selling, the most held, auctions.
  event("CHAT_MSG_MONEY", "You loot 2 Gold, 3 Silver, 4 Copper")
  event("QUEST_TURNED_IN", 99, 450, 5000)
  local purse = 250000
  local oldMoney = GetMoney
  GetMoney = function() return purse end
  GetRepairAllCost = function() return 1500 end
  event("PLAYER_MONEY")
  event("MERCHANT_SHOW")
  purse = 248500; event("PLAYER_MONEY")
  purse = 248000; event("PLAYER_MONEY")
  purse = 249000; event("PLAYER_MONEY")
  event("MERCHANT_CLOSED")
  purse = 5000000; event("PLAYER_MONEY")
  purse = 250000; event("PLAYER_MONEY")
  GetMoney, GetRepairAllCost = oldMoney, nil
  local m = life().money
  check(m.looted == 20304 and m.quests == 5000, "coin looted and earned from jobs: " .. tostring(m.looted) .. ", " .. tostring(m.quests))
  check(m.repairs == 1500 and m.vendor == 500 and m.sold == 1000, "repairs, buying and selling at a vendor")
  check(m.most == 5000000, "the most gold ever held")
  event("CHAT_MSG_SYSTEM", "A buyer has been found for your auction of Linen Cloth.")
  check(m.auctions == 1, "an auction sold")
  -- Inns, the hearthstone, flight masters, a mount, a level, /played.
  state.resting, state.sub = true, "Lion's Pride Inn"
  event("PLAYER_UPDATE_RESTING")
  check(life().inns["Lion's Pride Inn"] and not life().inns["Lion's Pride Inn"].before, "resting at an inn")
  state.resting, state.sub = false, "Goldshire"
  event("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 8690)
  check(life().hearths == 1, "the hearthstone")
  local nodes = { { "Stormwind, Elwynn", "CURRENT" }, { "Lakeshire, Redridge", "REACHABLE" }, { "Far Away", "NONE" } }
  NumTaxiNodes = function() return #nodes end
  TaxiNodeGetType = function(i) return nodes[i][2] end
  TaxiNodeName = function(i) return nodes[i][1] end
  event("TAXIMAP_OPENED"); event("TAXIMAP_CLOSED")
  nodes[#nodes + 1] = { "Sentinel Hill, Westfall", "REACHABLE" }
  event("TAXIMAP_OPENED"); event("TAXIMAP_CLOSED")
  NumTaxiNodes, TaxiNodeGetType, TaxiNodeName = nil, nil, nil
  check(life().paths.known["Stormwind, Elwynn"] == 1 and life().paths.known["Sentinel Hill, Westfall"] == NOW and not life().paths.known["Far Away"],
    "flight masters: the first look takes in the known, a later one is new")
  IsMounted = function() return true end
  state.buffs[#state.buffs + 1] = "Brown Horse"
  L.CheckMount()
  table.remove(state.buffs)
  IsMounted = function() return false end
  L.CheckMount()
  check(life().mounts.seen["Brown Horse"], "a mount ridden for the first time")
  event("TIME_PLAYED_MSG", 90000, 3600)
  event("PLAYER_LEVEL_UP", 23)
  check(life().levels[23] and life().levels[23].played == 3600, "a level, with how long the one before took to play")
  -- Emotes, the company kept (counted, never named), coming back.
  for _ = 1, 30 do event("CHAT_MSG_TEXT_EMOTE", "You wave.") end
  check(life().emotes.wave == 30, "emotes the character uses")
  local oldName = UnitName
  local party = { party1 = "Mirelle", party2 = "Tobb" }
  UnitName = function(u) return party[u] or "Aldric" end
  state.grouped = true
  event("GROUP_ROSTER_UPDATE")
  event("GROUP_ROSTER_UPDATE")
  check(life().company.n == 2 and life().company.groups == 1, "people grouped with, each once per group")
  check(not find(life(), "Tobb") and not find(life(), "Mirelle"), "and never by name")
  check(L.TimesWith("Mirelle") == 1, "but a friend can be looked up by name")
  state.grouped = false
  event("GROUP_ROSTER_UPDATE")
  party = { party1 = "Hesk" }
  state.grouped, state.combat = true, true
  event("GROUP_ROSTER_UPDATE")
  check(life().company.n == 2, "nothing is counted in a fight")
  state.combat = false
  event("PLAYER_REGEN_ENABLED")
  check(life().company.n == 3 and life().company.groups == 2, "the roster is read when the fight ends")
  state.grouped = false
  event("GROUP_ROSTER_UPDATE")
  UnitName = oldName
  event("RESURRECT_REQUEST", "Someone"); event("PLAYER_ALIVE")
  event("CONFIRM_XP_LOSS"); event("PLAYER_UNGHOST")
  check(life().rez.other == 1 and life().rez.spirit == 1, "resurrected by someone else, and by the spirit healer")
  -- The combat log: the hardest hits, falls, killing blows on players (never by name).
  local log
  CombatLogGetCurrentEventInfo = function() return unpack(log) end
  local function cl(...) log = { ... }; event("COMBAT_LOG_EVENT_UNFILTERED") end
  cl(0, "SWING_DAMAGE", false, "Player-1-0001", "Aldric", 0, 0, "Creature-1", "Kobold", 0, 0, 120)
  cl(0, "SPELL_DAMAGE", false, "Player-1-0001", "Aldric", 0, 0, "Creature-1", "Kobold", 0, 0, 585, "Smite", 2, 340)
  cl(0, "SWING_DAMAGE", false, "Creature-2", "Defias Pillager", 0, 0, "Player-1-0001", "Aldric", 0, 0, 500)
  cl(0, "SPELL_DAMAGE", false, "Player-9-0009", "Gankalot", 0, 0, "Player-1-0001", "Aldric", 0, 0, 1, "Backstab", 1, 900)
  cl(0, "SPELL_HEAL", false, "Player-1-0001", "Aldric", 0, 0, "Player-1-0001", "Aldric", 0, 0, 2061, "Flash Heal", 2, 5000)
  cl(0, "PARTY_KILL", false, "Player-1-0001", "Aldric", 0, 0, "Player-9-0009", "Gankalot")
  cl(0, "ENVIRONMENTAL_DAMAGE", false, nil, nil, 0, 0, "Player-1-0001", "Aldric", 0, 0, "Falling", 80)
  check(life().hits.dealt.n == 340 and life().hits.dealt.spell == "Smite", "the hardest hit dealt, with the spell")
  check(life().hits.taken.n == 900 and life().hits.taken.from == nil, "the hardest hit taken; a player who dealt it isn't named")
  check(life().pvp.kb == 1 and not (ns.char.deeds and ns.char.deeds.kills and ns.char.deeds.kills.byName.Gankalot), "a killing blow on a player, never kept by name")
  check(life().env.Falling and life().env.Falling.n == 1, "a fall")
  cl(0, "ENVIRONMENTAL_DAMAGE", false, nil, nil, 0, 0, "Player-1-0001", "Aldric", 0, 0, "Falling", 800)
  event("PLAYER_DEAD")
  local dd = ns.char.deeds.deaths
  check(dd[#dd].cause == "Falling" and dd[#dd].killer == nil and life().env.Falling.deaths == 1, "a death from a fall is the fall's, not the last foe's")
  CombatLogGetCurrentEventInfo = nil
  -- A close call: under a tenth of health in a fight, and still standing at the end.
  local oldHealth = UnitHealth
  event("PLAYER_REGEN_DISABLED")
  UnitHealth = function() return 6 end
  event("UNIT_HEALTH", "player")
  UnitHealth = oldHealth
  event("PLAYER_REGEN_ENABLED")
  check(life().close.n == 1 and life().close.last.zone == "Elwynn Forest", "a close call")
  ns.char.lastFight = nil
  -- Gear: the first rare and epic piece put on; books and letters read.
  event("PLAYER_EQUIPMENT_CHANGED", 1, true)
  event("PLAYER_EQUIPMENT_CHANGED", 16, true)
  event("PLAYER_EQUIPMENT_CHANGED", 5, true)
  check(life().gear.epic.name == "Crown of the Lost" and life().gear.rare.name == "Staff of Westfall", "the first epic and rare piece worn")
  ItemTextGetItem = function() return "The Fall of Ameth'Aran" end
  ItemTextGetCreator = function() return nil end
  event("ITEM_TEXT_BEGIN")
  ItemTextGetCreator = function() return "Brannoc" end
  event("ITEM_TEXT_BEGIN")
  ItemTextGetItem, ItemTextGetCreator = nil, nil
  check(life().books["The Fall of Ameth'Aran"] and life().letters.n == 1, "a book by its title; a letter counted, its writer not kept")
  local mails = { false, false }
  GetInboxNumItems = function() return #mails end
  GetInboxHeaderInfo = function(i) return nil, nil, "x", "y", 0, 0, 3, false, mails[i] end
  event("MAIL_SHOW"); event("MAIL_INBOX_UPDATE")
  mails[1] = true; event("MAIL_INBOX_UPDATE")
  GetInboxNumItems, GetInboxHeaderInfo = nil, nil
  check(life().letters.n == 2, "a letter opened at the mailbox")
  -- A battleground: the result counted once.
  local oldInst = IsInInstance
  IsInInstance = function() return true, "pvp" end
  GetInstanceInfo = function() return "Warsong Gulch" end
  GetBattlefieldWinner = function() return 1 end
  event("UPDATE_BATTLEFIELD_STATUS"); event("UPDATE_BATTLEFIELD_STATUS")
  IsInInstance, GetInstanceInfo, GetBattlefieldWinner = oldInst, nil, nil
  check(life().pvp.fought == 1 and life().pvp.won == 1, "a battleground won, counted once")

  -- The writing, with no other addon at all.
  ns.World.slow = nil
  C.SourcesChanged(); C.Refresh()
  local st = C.Stats()
  check(st.fish == "6" and st.made == "5" and st.gathered == "3 herbs, 1 ore", "statistics: fish, things made, gathered: "
    .. tostring(st.fish) .. " | " .. tostring(st.made) .. " | " .. tostring(st.gathered))
  check(st.duels == "1 won, 2 lost" and st.battles == "1 fought, 1 won; 1 killing blow", "statistics: duels and battles: " .. tostring(st.duels) .. " | " .. tostring(st.battles))
  check(st.gold == "9,999 gold, 99 silver" and st.inns == "1", "statistics: most gold held (or the purse now, if more), inns: " .. tostring(st.gold) .. " | " .. tostring(st.inns))
  check(st.hit == "340 with Smite; 900 taken", "statistics: the hardest hits: " .. tostring(st.hit))
  check(st.books == "1", "books read without RPG Dialogue: " .. tostring(st.books))
  local hist = C.History()
  print("\nHistory from Auto TRP's own record alone:\n" .. hist)
  check(hist:find("Warsong Gulch", 1, true) and hist:find("Brown Horse", 1, true), "History: a battle and a new mount")
  check(hist:find("Crown of the Lost", 1, true), "History: fine gear put on")
  -- Five events at most make the news; with the weightier ones a month old, the rest come through.
  local function age(t) if t then t.t = NOW - 30 * 86400 end end
  age(life().pvp.last); age(life().mounts.seen["Brown Horse"]); age(life().gear.epic); age(life().gear.rare)
  local honours, zonesSeen = ns.char.honours, ns.char.seen.zones
  ns.char.honours, ns.char.seen.zones = nil, {}
  C.SourcesChanged(); C.Refresh()
  local news = C.History()
  print("\nHistory, the smaller news:\n" .. news)
  check(news:find("Slitherskin Mackerel", 1, true) and news:find("Elwynn Forest", 1, true), "History: a new kind of fish")
  check(news:find("Lion's Pride Inn", 1, true), "History: a new inn")
  check(news:find("The Fall of Ameth'Aran", 1, true) or news:find("only just came through", 1, true) or news:find("within a breath", 1, true), "History: a book or a close call")
  do
    local twice
    for sent in news:gmatch("[^%.]+") do
      local seen = {}
      for place in sent:gmatch(" in ([%u][%a']+ ?[%u]?[%a']*)") do
        if seen[place] then twice = sent end
        seen[place] = true
      end
    end
    check(not twice, "History's news names a place once a sentence: " .. tostring(twice))
  end
  ns.char.honours, ns.char.seen.zones = honours, zonesSeen
  life().pvp.last.t, life().mounts.seen["Brown Horse"].t, life().gear.epic.t = NOW, NOW, NOW
  check(not hist:find("Gankalot", 1, true) and not hist:find("Brannoc", 1, true) and not hist:find("died", 1, true), "History names no other player and no death")
  local marks = C.MarksGlance()
  check(marks.TI == "Sore", "Marks: a fall just now: " .. tostring(marks.TI) .. ": " .. tostring(marks.TX))
  life().env.Falling.t = NOW - 3600
  C.SourcesChanged(); C.Refresh()
  check(C.MarksGlance().TI == "Fresh from Battle" and C.MarksGlance().TX:find("Warsong Gulch", 1, true),
    "Marks: a battle just now: " .. C.MarksGlance().TI .. ": " .. C.MarksGlance().TX)
  life().pvp.last.t = NOW - 3600
  C.SourcesChanged(); C.Refresh()
  check(C.MarksGlance().TI == "Fresh from a Duel", "Marks: a duel just now: " .. C.MarksGlance().TI)
  for _, d in ipairs(life().duels.log) do d.t = NOW - 3600 end
  C.SourcesChanged(); C.Refresh()
  check(C.MarksGlance().TI == "Smells of Fish", "Marks: an afternoon's fishing: " .. C.MarksGlance().TI .. ": " .. C.MarksGlance().TX)
  life().pvp.last.t = NOW
  -- The fall's death is news of its own in Lately (from Auto TRP's own record); age it, so
  -- the record's other news shows.
  for _, d in ipairs(ns.char.deeds and ns.char.deeds.deaths or {}) do d.t = NOW - 30 * 86400 end
  for z in pairs(ns.char.seen.zones or {}) do ns.char.seen.zones[z] = NOW - 30 * 86400 end
  C.SourcesChanged(); C.Refresh()
  local lately = C.LatelyGlance()
  local LATELY = { ["A Fresh Catch"] = true, ["Back from Battle"] = true, ["A New Mount"] = true, ["Fresh Kit"] = true,
    Reading = true, ["At Work"] = true, ["A New Inn"] = true, Fishing = true, ["Duel Won"] = true, ["Duel Lost"] = true }
  check(LATELY[lately.TI], "Lately: from Auto TRP's own record: " .. tostring(lately.TI) .. ": " .. tostring(lately.TX))
  local function latelyAfter(fn) fn(); C.SourcesChanged(); C.Refresh(); return C.LatelyGlance() end
  check(latelyAfter(function() life().pvp.last.t = NOW + 1 end).TI == "Back from Battle", "Lately: back from a battle")
  check(latelyAfter(function() life().fish.new.t = NOW + 2 end).TX:find("Slitherskin Mackerel", 1, true), "Lately: a fresh catch")
  check(latelyAfter(function() life().mounts.seen["Brown Horse"].t = NOW + 3 end).TX:find("a Brown Horse", 1, true), "Lately: a new mount")
  check(latelyAfter(function() life().books["The Fall of Ameth'Aran"].t = NOW + 4 end).TI == "Reading", "Lately: a book")
  life().made.run.n = 6
  check(latelyAfter(function() life().made.run.last = NOW + 5 end).TX:find("cooking", 1, true), "Lately: a stretch at a trade")

  -- Bigger counts: the longer record, and habits in Personality.
  local richMoney = GetMoney
  GetMoney = function() return 250000 end
  life().fish.n = 150
  life().fish.zones = { ["Elwynn Forest"] = 50, Westfall = 40, Duskwood = 30, ["Loch Modan"] = 30 }
  life().made.byProf.Cooking = 120
  life().gather.herbs = 140
  life().duels.won, life().duels.lost = 14, 3
  life().money.most, life().money.quests, life().money.repairs = 3120000, 900000, 300000
  for i = 1, 6 do life().inns["Inn " .. i] = { t = NOW - 30 * 86400, last = NOW - 30 * 86400, n = 1 } end
  for _ = 1, 40 do event("CHAT_MSG_TEXT_EMOTE", "You bow before Hesk.") end
  C.SourcesChanged(); C.Refresh()
  hist = C.History()
  print("\nHistory with a longer record:\n" .. hist)
  check(hist:find("caught more than a hundred fish in four different lands", 1, true), "History: fish caught, told as a count")
  check(hist:find("cooked more than a hundred meals", 1, true) and hist:find("picked more than a hundred herbs", 1, true), "History: cooking and herbs")
  check(hist:find("won fourteen of seventeen duels", 1, true), "History: duels")
  check(hist:find("had as much as 312 gold to", 1, true), "History: the most gold held")
  check(hist:find("rested at seven different inns", 1, true), "History: inns")
  local bearing = C.Bearing()
  print("\nPersonality:\n" .. bearing)
  local fishHabit, bowHabit = false, false
  for _, l in ipairs(ns.Words.LIFE.HABIT.fish_many) do if bearing:find(l, 1, true) then fishHabit = true end end
  for _, l in ipairs(ns.Words.LIFE.EMOTE.bow) do if bearing:find(l, 1, true) then bowHabit = true end end
  check(fishHabit and bowHabit, "Personality: habits the counts back (fishing, bowing)")
  check(bearing:find("The Fall of Ameth'Aran", 1, true), "Personality: a book read, without RPG Dialogue")
  life().fish.n = 10
  C.SourcesChanged(); C.Refresh()
  local noHabit = true
  for _, l in ipairs(ns.Words.LIFE.HABIT.fish_many) do if C.Bearing():find(l, 1, true) then noHabit = false end end
  for _, l in ipairs(ns.Words.LIFE.HABIT.fish_some) do if C.Bearing():find(l, 1, true) then noHabit = false end end
  check(noHabit, "no fishing habit when the counts don't back it")
  for _, k in ipairs({ "fish", "made", "gathered", "duels", "battles", "gold", "inns", "hit" }) do
    check(ns.TRP.FIELDS["stat_" .. k] ~= nil and ns.db.fields["stat_" .. k] == true, "statistic " .. k .. " has its own switch, on by default")
  end
  -- Bounded: the least counted kinds are pushed out past the cap.
  local t = {}
  for i = 1, 70 do L.Bump(t, "k" .. i, i, 60) end
  check(ns.U.Count(t) == 60 and t.k70 and not t.k1, "lists stay bounded")

  GetMoney = richMoney
  RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB = keep[1], keep[2], keep[3]
  ns.char.deeds, ns.char.finds, ns.char.lastFight, ns.char.milestones = keep[4], keep[5], keep[6], keep[7]
  ns.char.life = nil
  state.zone, state.sub, state.resting = "Duskwood", "Raven Hill", false
  ns.World.slow = nil
  C.SourcesChanged(); C.Refresh()
end

-- The war (Sources/War.lua): battlegrounds through their own chat lines and scoreboard,
-- honour rank and kills, the fighting in the open (counted by class and race, never named).
do
  local C, War, W, U = ns.Compose, ns.Sources.War, ns.Words, ns.U
  local function war() return ns.char.war end
  local function find(t, s) for k, v in pairs(t) do if v == s or k == s or (type(v) == "table" and find(v, s)) then return true end end end
  local saved = { deeds = ns.char.deeds, life = ns.char.life, IsInInstance = IsInInstance, UnitGUID = UnitGUID, UnitLevel = UnitLevel,
    GetZonePVPInfo = GetZonePVPInfo, UnitFactionGroup = UnitFactionGroup, zone = state.zone, sub = state.sub, combat = state.combat }
  local charKeep = deepcopy(ns.char)   -- the battlegrounds' comings and goings touch other records too
  ns.char.war, ns.char.life = nil, nil
  local function bg(name, id)
    IsInInstance = function() return true, "pvp" end
    GetInstanceInfo = function() return name, "pvp", 0, "", 40, 0, false, id end
    state.zone, state.sub = name, nil
    event("PLAYER_ENTERING_WORLD")
  end
  local function out()
    IsInInstance = saved.IsInInstance
    GetInstanceInfo, GetBattlefieldWinner = nil, nil
    event("PLAYER_ENTERING_WORLD")
  end
  local function say(msg, side) event("CHAT_MSG_BG_SYSTEM_" .. (side or "ALLIANCE"), msg) end
  UnitPVPRank = function() return 0 end
  GetPVPRankInfo = function(i) local n = ({ [8] = "Sergeant", [9] = "Knight" })[i]; return n, n and (i - 4) end
  GetPVPLifetimeStats = function() return 412, 0, 9 end
  GetPVPSessionStats = function() return 7, 0 end
  War.CheckRank()
  -- Warsong Gulch: two flags carried home by the player, one by somebody else, one returned.
  bg("Warsong Gulch", 489)
  check(war().game and war().game.name == "Warsong Gulch" and war().game.kind == "wsg", "into a battleground: a game begins")
  say("Aldric captured the Horde flag!")
  say("Mirelle captured the Horde flag!")
  say("Aldricson captured the Horde flag!")
  say("Aldric captured the Horde flag!")
  say("The Alliance Flag was returned to its base by Aldric!")
  check(war().game.flags == 2 and war().game.returns == 1, "flags captured and returned: only the player's own, by their own name")
  check((ns.char.mood.emo.triumphant or 0) > 0, "a flag carried home is a triumph")
  C.SourcesChanged(); C.Refresh()
  local co = C.WarCompany(ns.cache)
  check(co and co:find("twice", 1, true), "Company in a battleground: what they've done in this one: " .. tostring(co))
  -- The scoreboard at the end says three.
  GetNumBattlefieldScores = function() return 2 end
  GetBattlefieldScore = function(i) return ({ "Gankalot", "Aldric" })[i] end
  GetBattlefieldStatData = function(i, k) if i == 2 then return ({ 3, 1 })[k] end return 9 end
  GetBattlefieldWinner = function() return 1 end
  NOW = NOW + 1500
  event("UPDATE_BATTLEFIELD_STATUS"); event("UPDATE_BATTLEFIELD_STATUS")
  GetNumBattlefieldScores, GetBattlefieldScore, GetBattlefieldStatData = nil, nil, nil
  check(war().last and war().last.flags == 3 and war().last.won and ns.char.life.pvp.fought == 1 and ns.char.life.pvp.wonBy["Warsong Gulch"] == 1,
    "the result: Life counts it once, the war record keeps the scoreboard's flags")
  NOW = NOW + 120
  out()
  check(war().game == nil and war().grounds["Warsong Gulch"].secs == 1500 and war().grounds["Warsong Gulch"].flags == 3, "time in the battleground, kept on leaving")
  C.SourcesChanged(); C.Refresh()
  local lately = C.LatelyGlance()
  check(lately.TI == "Back from Battle" and lately.TX:find("three times", 1, true), "Lately: back from Warsong Gulch with the flags: " .. lately.TX)
  local hist = C.History()
  check(hist:find("Warsong Gulch", 1, true) and hist:find("three times", 1, true), "History's news: the battle, and the flags carried home")
  -- Arathi Basin: the bases that change hands; four held at the end.
  bg("Arathi Basin", 529)
  say("The Alliance has taken the Stables!")
  say("The Alliance has taken the Farm!")
  say("Aldric has assaulted the Gold Mine!")
  say("Aldric claims the Lumber Mill! If left unchallenged, the Alliance will control it in 1 minute!")
  say("The Alliance has taken the Gold Mine!")
  say("The Horde has taken the Lumber Mill!", "HORDE")
  say("Aldric has defended the Blacksmith!")
  say("The Alliance has taken the Blacksmith!")
  check(war().game.assaults == 2 and war().game.defends == 1, "bases assaulted (or claimed) and defended")
  GetBattlefieldWinner = function() return 1 end
  NOW = NOW + 60
  event("UPDATE_BATTLEFIELD_STATUS")
  check(war().last.held == 4, "four bases held by the player's side at the end: " .. tostring(war().last.held))
  C.SourcesChanged(); C.Refresh()
  lately = C.LatelyGlance()
  check(lately.TX:find("Arathi Basin", 1, true) and lately.TX:find("the Alliance", 1, true) and lately.TX:find("four bases", 1, true),
    "Lately: back from Arathi Basin, where the Alliance held four bases: " .. lately.TX)
  NOW = NOW + 600
  out()
  -- A longer record: thirty games in Warsong Gulch.
  ns.char.life.pvp.byName["Warsong Gulch"], ns.char.life.pvp.wonBy["Warsong Gulch"] = 30, 18
  ns.char.life.pvp.byName["Arathi Basin"] = 12
  -- A rank: Sergeant, after being a Knight once.
  UnitPVPRank = function() return 8 end
  event("PLAYER_PVP_RANK_CHANGED")
  check(war().rank.name == "Sergeant" and war().rank.log[1] and war().rank.log[1].up, "a new honour rank is noted")
  -- In the open: a Horde rogue brought down in Southshore, in a contested land, after the fight.
  state.zone, state.sub = "Hillsbrad Foothills", "Southshore"
  GetZonePVPInfo = function() return "contested" end
  GetPlayerInfoByGUID = function() return "Rogue", "ROGUE", "Orc", "Orc", 2, "Gankalot", "" end
  local log
  CombatLogGetCurrentEventInfo = function() return unpack(log) end
  local function cl(...) log = { ... }; event("COMBAT_LOG_EVENT_UNFILTERED") end
  state.combat = true
  cl(0, "PARTY_KILL", false, "Player-1-0001", "Aldric", 0x511, 0, "Player-9-0042", "Gankalot", 0x548)
  cl(0, "PARTY_KILL", false, "Player-1-0001", "Aldric", 0x511, 0, "Player-9-0043", "Friendly", 0x514)
  cl(0, "SPELL_CAST_SUCCESS", false, "Player-9-0042", "Gankalot", 0x548, 0, "Player-1-0001", "Aldric", 0x511)
  check(war().killed.n == nil, "nothing is looked up in a fight")
  state.combat = false
  event("PLAYER_REGEN_ENABLED")
  check(war().killed.n == 1 and war().killed.class.ROGUE == 1 and war().killed.race.Orc == 1, "an enemy player brought down, by class and race")
  check(war().defended.Southshore == 1 and war().contested["Hillsbrad Foothills"] == 1, "in a town of the player's own, in a contested land")
  -- Brought down by a skull-level enemy: a gank.
  UnitGUID = function(u) if u == "target" then return "Player-9-0042" end return saved.UnitGUID(u) end
  UnitLevel = function(u) if u == "target" then return -1 end return 22 end
  cl(0, "SPELL_DAMAGE", false, "Player-9-0042", "Gankalot", 0x548, 0, "Player-1-0001", "Aldric", 0x511, 0, 1, "Backstab", 1, 300)
  event("PLAYER_DEAD")
  UnitGUID, UnitLevel = saved.UnitGUID, saved.UnitLevel
  CombatLogGetCurrentEventInfo = nil
  check(war().fell.n == 1 and war().fell.class.ROGUE == 1 and war().ganks == 1, "brought down by an enemy far above: counted, and a gank")
  check(not find(war(), "Gankalot") and not find(war(), "Mirelle") and not find(war(), "Player-9-0042"), "the war record names nobody")
  -- Time flagged.
  UnitIsPVP = function() return true end
  war().flag.at = nil
  War.Tick(NOW); War.Tick(NOW + 30)
  check(war().flag.secs == 30 and war().flag.played == 30, "time flagged for the war")
  UnitIsPVP = nil
  -- Enough to tell: a town defended often, a dozen enemies in the open.
  war().defended.Southshore, war().killed.n, war().killed.class.ROGUE, war().fell.n = 6, 12, 7, 4
  C.SourcesChanged(); C.Refresh()
  hist = C.History()
  print("\nHistory with the war:\n" .. hist)
  check(hist:find("Warsong Gulch thirty times", 1, true) or hist:find("Warsong Gulch, thirty times", 1, true)
    or hist:find("Warsong Gulch thirty times,", 1, true), "History: the battleground fought in most, with the count")
  local flagLine = false
  for _, l in ipairs(W.WAR.D_FLAGS) do if hist:find((l:gsub(" {times}", "")), 1, true) then flagLine = true end end
  check(flagLine, "History: and the flags carried home there")
  check(hist:find("Sergeant", 1, true) and hist:find("Knight", 1, true), "History: the honour rank, and the best one held")
  check(hist:find("Southshore", 1, true) and hist:find("twelve", 1, true) and hist:find("Horde", 1, true), "History: the war in the open, the Horde named as a side")
  check(not hist:find("Gankalot", 1, true), "History names no enemy player")
  local bearing = C.Bearing()
  local defender = false
  for _, l in ipairs(W.WAR.HABIT.defender) do if bearing:find(U.Pron(l:gsub("{enemy}", "Horde")), 1, true) then defender = true end end
  check(defender, "Personality: defends {their} towns, from the record")
  local st = C.Stats()
  print("     Battlegrounds: " .. tostring(st.grounds) .. "\n     Honour: " .. tostring(st.honour))
  check(st.grounds:find("Warsong Gulch: 30 fought, 18 won, 3 flags captured, 1 returned", 1, true)
    and st.grounds:find("Arathi Basin: 12 fought", 1, true), "statistics: each battleground: " .. tostring(st.grounds))
  check(st.honour:find("Sergeant, at best Knight", 1, true) and st.honour:find("412 honourable kills, 7 today", 1, true)
    and st.honour:find("12 brought down in the open, most of them rogues", 1, true) and st.honour:find("6 towns defended", 1, true),
    "statistics: honour: " .. tostring(st.honour))
  for _, k in ipairs({ "grounds", "honour" }) do
    check(ns.TRP.FIELDS["stat_" .. k] ~= nil and ns.db.fields["stat_" .. k] == true, "statistic " .. k .. " has its own switch, on by default")
  end
  -- The Horde says it its own way.
  UnitFactionGroup = function() return "Horde" end
  C.SourcesChanged(); C.Refresh()
  local rank = C.WarRank(ns.cache.war, ns.cache.world)
  check(rank and not rank:find("Alliance", 1, true), "a Horde character's rank is in the Horde's army: " .. tostring(rank))
  UnitFactionGroup = saved.UnitFactionGroup
  -- SAMPLES=1 prints the war's wording, Alliance and Horde, a few ways.
  if os.getenv("SAMPLES") then
    local seedName = ns.char.seedName
    print("\n--- the war, a few ways ---")
    for i, side in ipairs({ "Alliance", "Horde", "Alliance", "Horde" }) do
      UnitFactionGroup = function() return side end
      ns.char.seedName = "war" .. i
      war().defendLast = { town = side == "Horde" and "Tarren Mill" or "Southshore", t = NOW }
      war().game = { name = "Arathi Basin", kind = "ab", start = NOW + i, held = {}, flags = 0, returns = 0, assaults = i % 2, defends = 0, graves = 0 }
      C.SourcesChanged(); C.Refresh()
      local lines = C.WarHistory(ns.cache)
      print(("[%s] History: %s"):format(side, table.concat(lines, ". ")))
      print(("[%s] Rank: %s"):format(side, tostring(C.WarRank(ns.cache.war, ns.cache.world))))
      local wl = C.WarLately(ns.cache, ns.cache.life.battleLast)
      print(("[%s] Lately: %s | %s"):format(side, tostring(wl), C.LatelyGlance().TX))
      print(("[%s] Company: %s"):format(side, tostring(C.WarCompany(ns.cache))))
      print(("[%s] Marks: %s"):format(side, tostring(C.WarWords("MARK", { place = "Arathi Basin" }, i))))
      print(("[%s] Habits: %s"):format(side, table.concat(C.Habits(3), " | ")))
    end
    war().game, war().defendLast = nil, nil
    ns.char.seedName = seedName
    UnitFactionGroup = saved.UnitFactionGroup
  end
  -- Bounded.
  for i = 1, 40 do War.Killed("C" .. i, "R" .. i, "Zone " .. i, "contested") end
  check(U.Count(war().killed.class) <= 12 and U.Count(war().killed.race) <= 12 and U.Count(war().contested) <= War.CAP_ZONES, "the war record stays bounded")
  ns.char.war, ns.char.deeds, ns.char.life = nil, saved.deeds, saved.life
  IsInInstance, GetZonePVPInfo, state.zone, state.sub, state.combat = saved.IsInInstance, saved.GetZonePVPInfo, saved.zone, saved.sub, saved.combat
  UnitPVPRank, GetPVPRankInfo, GetPVPLifetimeStats, GetPVPSessionStats, GetPlayerInfoByGUID = nil, nil, nil, nil, nil
  event("PLAYER_ENTERING_WORLD")
  for k in pairs(ns.char) do ns.char[k] = nil end
  for k, v in pairs(charKeep) do ns.char[k] = v end
  ns.World.slow = nil
  C.SourcesChanged(); C.Refresh()
end

-- Trades in depth (Sources/Trade.lua): the trade windows read (mocked), recipes learned, the
-- finest work and firsts, a specialisation, work for others through the trade window and
-- the combat log, gathering by land, tools in the bags; then the writing it feeds, with no
-- other addon at all.
do
  local C, T = ns.Compose, ns.Sources.Trade
  local oldSpellInfo, oldPlayerSpell, oldItemCount = GetSpellInfo, IsPlayerSpell, GetItemCount
  local function spellInfo(id) if oldSpellInfo then return oldSpellInfo(id) end end
  local keep = { RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB, ns.char.deeds, ns.char.finds, ns.char.lastFight, ns.char.milestones }
  RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB = nil, nil, nil
  ns.char.deeds, ns.char.finds, ns.char.lastFight, ns.char.milestones = nil, nil, nil, nil
  ns.char.life, ns.char.trade = nil, nil
  ns.Sources.Life.Store().since = NOW - 7200
  state.zone, state.sub, state.resting, state.combat, state.grouped = "Elwynn Forest", "Goldshire", false, false, false
  local function tr() return ns.char.trade end
  local function find(t, s) for k, v in pairs(t) do if v == s or k == s or (type(v) == "table" and find(v, s)) then return true end end end

  -- A tailoring window: headers left out, the count kept at its most.
  local recipes = { { "Cloth", "header" } }
  for i = 1, 111 do recipes[#recipes + 1] = { "Pattern " .. i, "optimal" } end
  recipes[#recipes + 1] = { "Robes of Arcana", "medium" }
  GetTradeSkillLine = function() return "Tailoring", 260, 300 end
  GetNumTradeSkills = function() return #recipes end
  GetTradeSkillInfo = function(i) return recipes[i][1], recipes[i][2] end
  state.combat = true
  event("TRADE_SKILL_SHOW")
  check(not (tr() and tr().known.Tailoring), "a trade window isn't read in a fight")
  state.combat = false
  event("TRADE_SKILL_SHOW")
  check(tr().known.Tailoring and tr().known.Tailoring.n == 112, "recipes known, headers left out: " .. tostring(tr().known.Tailoring and tr().known.Tailoring.n))
  -- Collapsed headers hide lines: the most ever seen is kept.
  local full = recipes
  recipes = { { "Cloth", "header" }, { "Pattern 1", "easy" } }
  event("TRADE_SKILL_UPDATE")
  check(tr().known.Tailoring.n == 112, "a collapsed list doesn't lower the count")
  recipes = full
  -- The enchanting window (the Craft API), and Beast Training isn't a trade.
  local crafts = { { "Enchant Bracer - Minor Health", nil, "optimal" }, { "Runed Copper Rod", nil, "easy" }, { "Enchanting", nil, "header" } }
  GetCraftDisplaySkillLine = function() return "Beast Training" end
  GetNumCrafts = function() return #crafts end
  GetCraftInfo = function(i) return crafts[i][1], crafts[i][2], crafts[i][3] end
  event("CRAFT_SHOW")
  check(not tr().known["Beast Training"], "Beast Training isn't a trade")
  GetCraftDisplaySkillLine = function() return "Enchanting" end
  event("CRAFT_SHOW")
  check(tr().known.Enchanting and tr().known.Enchanting.n == 2, "the enchanting window, through the Craft API")
  -- Cooking, and alchemy with its transmutes.
  local cook = {}
  for i = 1, 40 do cook[i] = { "Dish " .. i, "easy" } end
  GetTradeSkillLine = function() return "Cooking" end
  GetNumTradeSkills = function() return #cook end
  GetTradeSkillInfo = function(i) return cook[i][1], cook[i][2] end
  event("TRADE_SKILL_SHOW")
  check(tr().known.Cooking.n == 40, "cooking recipes known")
  event("TRADE_SKILL_CLOSE"); event("CRAFT_CLOSE")
  GetTradeSkillLine, GetNumTradeSkills, GetTradeSkillInfo = nil, nil, nil
  GetCraftDisplaySkillLine, GetNumCrafts, GetCraftInfo = nil, nil, nil

  -- Recipes learned, from the system line (twice is once) and from NEW_RECIPE_LEARNED.
  event("CHAT_MSG_SYSTEM", "You have learned how to create a new item: Bolt of Silk Cloth.")
  event("CHAT_MSG_SYSTEM", "You have learned how to create a new item: Bolt of Silk Cloth.")
  event("CHAT_MSG_SYSTEM", "You have learned a new spell: Fireball.")
  check(tr().learned.n == 1 and tr().learned.log[1].name == "Bolt of Silk Cloth", "a recipe learned, counted once; a class spell isn't")
  GetSpellInfo = function(id) return id == 7421 and "Runed Copper Rod" or spellInfo(id) end
  event("NEW_RECIPE_LEARNED", 7421)
  GetSpellInfo = oldSpellInfo
  check(tr().learned.n == 2 and tr().learned.log[2].name == "Runed Copper Rod", "a recipe learned, from NEW_RECIPE_LEARNED")

  -- Made: the finest piece and the first of each notable one, only from a trade window.
  ns.World.SetContext("none")
  event("CHAT_MSG_LOOT", "You create: |cff0070dd|Hitem:1::|h[Conjured Mana Ruby]|h|r.")
  check(not tr().finest, "conjured things aren't work at a trade")
  ns.World.SetContext("craft", "Tailoring")
  event("CHAT_MSG_LOOT", "You create: |cffffffff|Hitem:4305::|h[Bolt of Silk Cloth]|h|rx2.")
  event("CHAT_MSG_LOOT", "You create: |cff0070dd|Hitem:13858::|h[Robes of Arcana]|h|r.")
  event("CHAT_MSG_LOOT", "You create: |cff1eff00|Hitem:10024::|h[Black Mageweave Gloves]|h|r.")
  check(tr().finest.name == "Robes of Arcana" and tr().finest.q == 3 and tr().finest.prof == "Tailoring", "the finest thing made, by the link's quality")
  check(tr().firsts["Robes of Arcana"] and not tr().firsts["Bolt of Silk Cloth"], "the first of a notable piece")
  -- Meals cooked in company.
  ns.World.SetContext("craft", "Cooking")
  state.grouped = true
  event("CHAT_MSG_LOOT", "You create: |cffffffff|Hitem:1::|h[Smoked Bear Meat]|h|rx12.")
  state.grouped = false
  event("CHAT_MSG_LOOT", "You create: |cffffffff|Hitem:1::|h[Smoked Bear Meat]|h|rx3.")
  ns.World.SetContext("none")
  check(tr().service.meals == 12, "meals cooked in company: " .. tostring(tr().service.meals))
  check(ns.char.life.made.n == 20, "Life still counts what's made, conjured things too (not duplicated here): " .. tostring(ns.char.life.made.n))

  -- Bandages on someone else: counted, never named; on yourself, not at all.
  local log
  CombatLogGetCurrentEventInfo = function() return unpack(log) end
  local function cl(...) log = { ... }; event("COMBAT_LOG_EVENT_UNFILTERED") end
  for _ = 1, 12 do cl(0, "SPELL_AURA_APPLIED", false, "Player-1-0001", "Aldric", 0, 0, "Player-1-0042", "Tobb", 0, 0, 10838, "First Aid", 1, "BUFF") end
  cl(0, "SPELL_AURA_APPLIED", false, "Player-1-0001", "Aldric", 0, 0, "Player-1-0001", "Aldric", 0, 0, 10838, "First Aid", 1, "BUFF")
  cl(0, "SPELL_PERIODIC_HEAL", false, "Player-1-0001", "Aldric", 0, 0, "Player-1-0042", "Tobb", 0, 0, 10838, "First Aid", 1, 80)
  cl(0, "SPELL_AURA_APPLIED", false, "Player-1-0001", "Aldric", 0, 0, "Player-1-0042", "Tobb", 0, 0, 1243, "Power Word: Fortitude", 2, "BUFF")
  CombatLogGetCurrentEventInfo = nil
  check(tr().service.bandage.n == 12, "bandages put on other people: " .. tostring(tr().service.bandage.n))
  -- Enchanting and a lock picked through the trade window, counted once both accept.
  GetSpellInfo = function(id) return ({ [13501] = "Enchant Bracer - Lesser Stamina", [1804] = "Pick Lock" })[id] or spellInfo(id) end
  local function tradeWith(spellID, accept)
    event("TRADE_SHOW")
    event("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", spellID)
    if accept then event("TRADE_ACCEPT_UPDATE", 1, 0); event("TRADE_ACCEPT_UPDATE", 1, 1) end
    event("TRADE_CLOSED")
  end
  for _ = 1, 6 do tradeWith(13501, true) end
  tradeWith(13501, false)
  tradeWith(585, true)
  for _ = 1, 3 do tradeWith(1804, true) end
  event("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 13501)
  GetSpellInfo = oldSpellInfo
  check(tr().service.enchant.n == 6 and tr().service.enchant.last == "Enchant Bracer - Lesser Stamina", "enchanting for others, only once the trade goes through: " .. tostring(tr().service.enchant.n))
  check(tr().service.lock.n == 3, "locks picked for others")
  check(not find(tr(), "Tobb"), "nobody served is ever named")
  -- Gathering by land (Life decides what was gathered).
  ns.World.SetContext("herbs")
  for _ = 1, 10 do event("LOOT_OPENED"); event("CHAT_MSG_LOOT", "You receive loot: |cffffffff|Hitem:2447::|h[Peacebloom]|h|rx3.") end
  state.zone = "Westfall"
  ns.World.SetContext("herbs"); event("LOOT_OPENED")
  event("CHAT_MSG_LOOT", "You receive loot: |cffffffff|Hitem:765::|h[Silverleaf]|h|r.")
  state.zone = "Elwynn Forest"
  ns.World.SetContext("none")
  check(tr().gather.herbs.n == 31 and tr().gather.herbs.zones["Elwynn Forest"] == 30 and ns.char.life.gather.herbs == 31,
    "herbs by land, beside Life's count: " .. tostring(tr().gather.herbs.n))
  -- A specialisation and tools, read out of a fight.
  IsPlayerSpell = function(id) return id == 20219 end
  local bags = { [2901] = 1, [6218] = 1, [11130] = 1 }
  GetItemCount = function(id) return bags[id] or 0 end
  event("SPELLS_CHANGED"); event("BAG_UPDATE_DELAYED")
  C.SourcesChanged(); C.Refresh()
  local t = ns.cache.trade
  check(t.spec and t.spec.key == "gnomish", "a gnomish engineer, from the spell the game knows")
  check(#t.tools == 2 and t.tools[1].phrase == "a mining pick" and t.tools[2].phrase == "a runed golden rod", "tools in the bags, the best rod only")

  -- The writing.
  local st = C.Stats()
  check(st.recipes == "154: 112 tailoring, 40 cooking, 2 enchanting", "statistic: recipes known: " .. tostring(st.recipes))
  check(st.finest == "Robes of Arcana, rare, tailoring", "statistic: finest work: " .. tostring(st.finest))
  for _, k in ipairs({ "recipes", "finest" }) do
    check(ns.TRP.FIELDS["stat_" .. k] ~= nil and ns.db.fields["stat_" .. k] == true, "statistic " .. k .. " has its own switch, on by default")
    check(ns.UI.TipFor({ path = { "fields", "stat_" .. k } }) ~= nil, "statistic " .. k .. " has a tooltip")
  end
  local hist = C.History()
  print("\nHistory with the trades in depth:\n" .. hist)
  check(hist:find("112 tailoring patterns", 1, true) and hist:find("forty cooking recipes", 1, true), "History: recipes known")
  check(hist:find("Robes of Arcana", 1, true), "History: the finest work (or the first made)")
  check(hist:find("gnomish engineer", 1, true), "History: a specialisation")
  check(hist:find("twelve times", 1, true) and hist:find("six times", 1, true) and hist:find("three locked boxes", 1, true)
    or hist:find("three boxes", 1, true) or hist:find("three lockboxes", 1, true), "History: work done for other people, counted")
  check(hist:find("Elwynn Forest", 1, true), "History: where the herbs are picked")
  check(hist:find("Bolt of Silk Cloth", 1, true) or hist:find("Runed Copper Rod", 1, true), "History: a recipe learned lately")
  check(not hist:find("Tobb", 1, true), "History names nobody served")
  local bearing = C.Bearing()
  print("\nPersonality:\n" .. bearing)
  local hab = false
  for _, l in ipairs(ns.Words.TRADE.SAY.habit_bandage) do if bearing:find(ns.U.Pron(l), 1, true) then hab = true end end
  check(hab, "Personality: the bandaging habit the counts back")
  -- Lately: a new recipe; the finest work.
  local lately = C.LatelyGlance()
  print("Lately: " .. lately.TI .. ": " .. lately.TX)
  local TRADE_LATELY = { ["A New Recipe"] = true, ["Finest Work Yet"] = true, ["First of Its Kind"] = true,
    ["Enchanting for Others"] = true, ["A Lock Opened"] = true, ["Field Dressing"] = true }
  check(TRADE_LATELY[lately.TI] or lately.TI == "Lately", "Lately: from the trades, or a talk just now: " .. lately.TI)
  tr().learned.log[2].t = NOW + 5
  C.SourcesChanged(); C.Refresh()
  lately = C.LatelyGlance()
  check(lately.TI == "A New Recipe" and lately.TX:find("Runed Copper Rod", 1, true), "Lately: learned to make something: " .. lately.TX)
  tr().firsts["Robes of Arcana"].t = NOW + 6
  C.SourcesChanged(); C.Refresh()
  lately = C.LatelyGlance()
  check(lately.TI == "Finest Work Yet" and lately.TX:find("Robes of Arcana", 1, true), "Lately: the finest work yet: " .. lately.TX)
  -- Marks: the tools carried; a trade's smell after a stretch at it.
  for _, d in ipairs(ns.char.life.duels.log or {}) do d.t = NOW - 3600 end
  ns.char.life.made.run = { kind = "Tailoring", n = 6, start = NOW - 600, last = NOW - 60 }
  C.SourcesChanged(); C.Refresh()
  local marks = C.MarksGlance()
  check(marks.TI == "Loose Threads", "Marks: a stretch at tailoring: " .. tostring(marks.TI) .. ": " .. tostring(marks.TX))
  ns.char.life.made.run = nil
  local tm
  for _, m in ipairs(T.Marks(ns.cache.trade, nil)) do if m.title == "Tools of the Trade" then tm = m.text end end
  print("Tools mark: " .. tostring(tm))
  check(tm and tm:find("a mining pick and a runed golden rod", 1, true), "Marks: the tools carried")
  -- Every line fills its tags, whatever the pronouns, and the lists vary enough.
  local U = ns.U
  local thin, bad = {}, {}
  local fillers = { known = "x", item = "x", aspec = "x", spec = "x", n = "two", times = "twice", list = "x", zone = "x", trade = "x" }
  for _, pron in ipairs({ "she/her", "they/them" }) do
    local old = ns.TRP.CustomPronouns
    ns.TRP.CustomPronouns = function() return pron end
    for k, list in pairs(ns.Words.TRADE.SAY) do
      if #list < 4 then thin[k] = true end
      for _, l in ipairs(list) do
        local line = U.Pron((l:gsub("{(%a+)}", function(x) return fillers[x] end)))
        if line:find("{") then bad[#bad + 1] = k .. ": " .. line end
      end
    end
    for k, m in pairs(ns.Words.TRADE.MARK) do
      if #m.text < 4 then thin[k] = true end
      for _, l in ipairs(m.text) do if U.Pron(l):find("{") then bad[#bad + 1] = k .. ": " .. l end end
    end
    ns.TRP.CustomPronouns = old
  end
  local thinList = {}
  for k in pairs(thin) do thinList[#thinList + 1] = k end
  check(#bad == 0 and #thinList == 0, "trade lines fill their tags and have four ways each: " .. table.concat(bad, " | ") .. table.concat(thinList, ", "))
  -- Bounded storage.
  for i = 1, 40 do T.Learned("Recipe " .. i) end
  ns.World.SetContext("craft", "Blacksmithing")
  for i = 1, 40 do T.Made("Piece " .. i, 3, "Blacksmithing") end
  ns.World.SetContext("none")
  check(#tr().learned.log == T.CAP_LEARNED and ns.U.Count(tr().firsts) == T.CAP_FIRSTS, "learned recipes and firsts stay bounded")
  if os.getenv("SAMPLES") then
    print("\n=== Trades in depth ===\n-- History --\n" .. C.History() .. "\n\n-- Personality --\n" .. C.Bearing())
    for _, k in ipairs({ "lately", "marks" }) do local g = C.Sheet().glances[k]; print(k .. ": " .. g.TI .. ": " .. g.TX) end
    print("Recipes known: " .. C.Stats().recipes .. " | Finest work: " .. C.Stats().finest)
  end

  IsPlayerSpell, GetItemCount = oldPlayerSpell, oldItemCount
  event("SPELLS_CHANGED"); event("BAG_UPDATE_DELAYED")
  RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB = keep[1], keep[2], keep[3]
  ns.char.deeds, ns.char.finds, ns.char.lastFight, ns.char.milestones = keep[4], keep[5], keep[6], keep[7]
  ns.char.life, ns.char.trade = nil, nil
  state.zone, state.sub, state.resting = "Duskwood", "Raven Hill", false
  ns.World.slow = nil
  C.SourcesChanged(); C.Refresh()
end

-- The kind of work they take on (Sources/Work.lua): quest windows and the log fed fake
-- events, with RPG Dialogue, Social Diary and Chronicle all absent, then the writing.
do
  local C, Wk, W = ns.Compose, ns.Sources.Work, ns.Words
  local keep = { RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB, ns.char.deeds, ns.char.self, ns.char.life }
  RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB = nil, nil, nil
  ns.char.deeds, ns.char.self, ns.char.life, ns.char.work = nil, nil, nil, nil
  local api, apiNames = {}, { "GetNumQuestLogEntries", "GetQuestLogTitle", "GetNumQuestLeaderBoards", "GetQuestLogLeaderBoard",
    "IsQuestWatched", "GetTitleText", "GetObjectiveText", "GetQuestText", "GetRewardText", "GetQuestID", "UnitName",
    "UnitIsPlayer", "UnitGUID", "GetNumQuestChoices", "GetQuestItemInfo", "GetQuestItemLink", "GetItemInfo" }
  for _, k in ipairs(apiNames) do api[k] = _G[k] end
  local keepZone = state.zone
  state.zone, state.combat = "Westfall", false

  -- The quest log: { header = true, title } or { title, id, obj = { type, ... }, tag }.
  local LOG = {}
  GetNumQuestLogEntries = function() return #LOG, #LOG end
  GetQuestLogTitle = function(i)
    local q = LOG[i]
    if not q then return nil end
    if q.header then return q.title, 0, nil, true end
    return q.title, 20, q.tag, false, false, nil, 0, q.id
  end
  GetNumQuestLeaderBoards = function(i) return #(LOG[i] and LOG[i].obj or {}) end
  GetQuestLogLeaderBoard = function(j, i) return "something: 0/1", LOG[i].obj[j], false end
  IsQuestWatched = function() return false end
  local npc = { name = "Marshal Dughan", player = false }
  UnitName = function(u) if u == "npc" then return npc.name end return "Aldric" end
  UnitIsPlayer = function(u) if u == "npc" then return npc.player end return false end
  UnitGUID = function(u)
    if u == "npc" then return npc.player and "Player-1-0002" or "Creature-0-1-0-1-240-000001" end
    return "Player-1-0001"
  end
  local win = {}
  GetTitleText = function() return win.title end
  GetObjectiveText = function() return win.objective end
  GetQuestText = function() return win.text end
  GetRewardText = function() return win.reward end
  GetQuestID = function() return win.id end
  local function offer(title, id, objective, text, obj, header, tag)
    win = { title = title, id = id, objective = objective, text = text }
    event("QUEST_DETAIL")
    if header then LOG[#LOG + 1] = { header = true, title = header } end
    LOG[#LOG + 1] = { title = title, id = id, obj = obj or {}, tag = tag }
    event("QUEST_ACCEPTED", #LOG, id)
  end
  local function handIn(title, id, reward)
    win = { title = title, id = id, reward = reward or "Well done." }
    event("QUEST_COMPLETE")
    event("QUEST_TURNED_IN", id, 100, 500)
    for i = #LOG, 1, -1 do if LOG[i].title == title then table.remove(LOG, i) end end
  end
  local function work() return ns.char.work end

  -- Sorting by the game's own objective types, then the words.
  offer("The Killing Fields", 9, "Kill 15 Harvest Watchers.", "The watchers have gone mad.", { "monster" })
  check(work().open["The Killing Fields"] and work().open["The Killing Fields"].kind == "slaying"
    and work().open["The Killing Fields"].giver == "Marshal Dughan", "a job taken: its kind from the log, and who asked")
  handIn("The Killing Fields", 9)
  check(work().kinds.slaying == 1 and work().givers["Marshal Dughan"].n == 1 and work().zones.Westfall.slaying == 1,
    "a job turned in: counted by kind, giver and land")
  offer("A Letter for Gryan", 10, "Take the letter to Gryan Stoutmantle.", "This letter must reach him.", {})
  handIn("A Letter for Gryan", 10)
  offer("Murloc Scales", 11, "Bring 8 Murloc Fins.", "Gather what you can.", { "item" })
  handIn("Murloc Scales", 11)
  check(work().kinds.delivery == 1 and work().kinds.gathering == 1, "a letter carried is courier work; an item to bring back is gathering")
  check(Wk.Classify({ title = "Der Kampf", objective = "Tötet 10 Gnolle.", nobj = 1, types = { monster = 1 } }) == "slaying"
    and Wk.Classify({ title = "Sammeln", objective = "Sammelt 8 Flossen.", nobj = 1, types = { item = 1 } }) == "gathering",
    "on another language the objective types still sort it")
  check(Wk.Classify({ title = "Wanted: Hogger", objective = "Bring the claw of Hogger.", nobj = 1, types = { item = 1 } }) == "bounty"
    and Wk.Classify({ title = "The Captives", objective = "Rescue the prisoners.", nobj = 1, types = { event = 1 } }) == "rescue"
    and Wk.Classify({ title = "Strange Lights", objective = "Investigate the old tower.", nobj = 1, types = { event = 1 } }) == "investigation",
    "bounties, rescues and scouting from the words")
  check(Wk.Classify({ title = "Lunar Rites", header = "Lunar Festival", nobj = 0 }) == "holiday"
    and Wk.Classify({ title = "Shards", header = "Priest", nobj = 1, types = { item = 1 } }) == "class"
    and Wk.Classify({ title = "The Cook", header = "Cooking", nobj = 1, types = { item = 1 } }) == "profession"
    and Wk.Classify({ title = "Into the Mines", tag = "dungeon", nobj = 1, types = { monster = 1 } }) == "dungeon",
    "festival, class, trade and dungeon work from the log's header and tag")
  check(Wk.Classify({ title = "Something", nobj = 1, types = {} }) == nil, "nothing to go on: no kind")

  -- An escort seen through, then one lost.
  ns.char.mood.emo.satisfied, ns.char.mood.emo.sorrowful = 0, 0
  offer("Rescue Keeshan", 12, "Escort Corporal Keeshan back to Lakeshire.", "Get me out of here.", {})
  handIn("Rescue Keeshan", 12)
  check(work().escorts.done == 1 and work().kinds.escort == 1, "an escort seen through")
  check((ns.char.mood.emo.satisfied or 0) > 0, "seeing an escort home is satisfying")
  offer("The Missing Miner", 13, "Escort Miran safely to the dig.", "Protect me on the way.", { "event" })
  state.zone = "Darkshore"
  event("CHAT_MSG_SYSTEM", "The Missing Miner failed.")
  event("UI_INFO_MESSAGE", 0, "The Missing Miner failed.")
  check(work().escorts.failed == 1 and work().escorts.log[#work().escorts.log].zone == "Darkshore",
    "an escort lost, once, with where: " .. tostring(work().escorts.failed))
  check((ns.char.mood.emo.sorrowful or 0) > 0 and ns.char.mood.why.sorrowful:find("Darkshore", 1, true),
    "losing an escort is a sorrow: " .. tostring(ns.char.mood.why.sorrowful))
  event("CHAT_MSG_SYSTEM", "Murloc Scales failed.")
  check(work().escorts.failed == 1, "a job that isn't an escort failing isn't an escort lost")
  ns.World.slow = nil
  C.SourcesChanged(); C.Refresh()
  local lately = C.LatelyGlance()
  check(lately.TI == "Lost on the Road" and lately.TX:find("Darkshore", 1, true), "Lately: an escort just lost: " .. tostring(lately.TX))
  work().escorts.log[#work().escorts.log].t = NOW - 3 * 86400
  C.SourcesChanged(); C.Refresh()
  lately = C.LatelyGlance()
  check(lately.TI == "Seen Safely Through" and lately.TX:find("Westfall", 1, true), "Lately: an escort just seen through: " .. tostring(lately.TX))
  state.zone = "Westfall"

  -- Shared by a companion: counted, never named; a party-started escort.
  npc = { name = "Mirelle", player = true }
  offer("Shared Work", 14, "Kill 5 Defias.", "", { "monster" })
  check(work().shared == 1 and not work().open["Shared Work"].giver, "a job a companion shared is counted, and they're never named")
  npc = { name = "Marshal Dughan", player = false }
  event("QUEST_ACCEPT_CONFIRM", "Mirelle", "Down the Road")
  check(work().open["Down the Road"].kind == "escort" and work().shared == 2, "a companion starting an escort: an escort, shared")
  local function find(t, s) for k, v in pairs(t) do if v == s or k == s or (type(v) == "table" and find(v, s)) then return true end end end
  check(not find(work(), "Mirelle"), "no player's name is kept")

  -- Done again: counted apart, so a stack of coins doesn't make a career.
  handIn("Shared Work", 14)
  local slaying = work().kinds.slaying
  for _ = 1, 3 do offer("Argent Dawn Valor Tokens", 15, "Bring 30 Scourgestones.", "", { "item" }); handIn("Argent Dawn Valor Tokens", 15) end
  check(work().repeats.n == 2 and work().repeats.byTitle["Argent Dawn Valor Tokens"] == 2 and work().kinds.gathering == 2,
    "a job done again is a repeat, not new work: " .. tostring(work().repeats.n))
  check(work().kinds.slaying == slaying, "and leaves the kinds alone")

  -- Nothing in a fight.
  state.combat = true
  local opened = ns.U.Count(work().open)
  offer("Mid-Fight", 16, "Kill 5 Kobolds.", "", { "monster" })
  state.combat = false
  check(ns.U.Count(work().open) == opened, "nothing is read in a fight")
  table.remove(LOG)

  -- The reward picked: kit or coin.
  local CHOICES = { { "Leather Vest", true, "INVTYPE_CHEST", "Leather", 400 }, { "Heavy Ring", false, "INVTYPE_FINGER", "Miscellaneous", 900 } }
  GetNumQuestChoices = function() return #CHOICES end
  GetQuestItemInfo = function(_, i) local c = CHOICES[i]; return c[1], "", 1, 2, c[2] end
  GetQuestItemLink = function(_, i) return "choice:" .. i end
  GetItemInfo = function(link)
    local c = CHOICES[tonumber(link:match("%d+"))]
    if c then return c[1], link, 2, 20, 15, "Armor", c[4], 1, c[3], nil, c[5] end
  end
  check(Wk.Reward(1) == "kit" and work().rewards.kit == 1 and work().rewards.armour.Leather == 1, "a reward to wear is kit, by armour")
  CHOICES[2][2] = false; CHOICES[1][2] = false
  check(Wk.Reward(2) == "coin" and work().rewards.coin == 1, "the one that sells best, when it isn't for wearing, is coin")
  GetNumQuestChoices = function() return 1 end
  check(Wk.Reward(1) == nil, "no choice, nothing to read")

  -- Bounded.
  for i = 1, 40 do work().givers["Giver " .. i] = { n = 1, last = NOW - i } end
  npc = { name = "Last Giver", player = false }
  offer("Bound", 17, "Kill 1 thing.", "", { "monster" }); handIn("Bound", 17)
  check(ns.U.Count(work().givers) == Wk.CAP_GIVERS and work().givers["Marshal Dughan"], "givers are kept bounded, the most worked for kept")
  for i = 1, 40 do work().givers["Giver " .. i] = nil end
  work().givers["Last Giver"] = nil
  npc = { name = "Marshal Dughan", player = false }

  -- A longer record: History, Personality, the statistic.
  local w = work()
  w.kinds = { slaying = 40, delivery = 22, gathering = 9, escort = 5 }
  w.n = 76
  w.zones = { Westfall = { n = 40, slaying = 18, delivery = 16 }, ["Elwynn Forest"] = { n = 30, slaying = 22, delivery = 6 } }
  w.escorts.done, w.escorts.failed = 4, 1
  for _, e in ipairs(w.escorts.log) do e.t = NOW - 30 * 86400 end
  w.rewards.coin, w.rewards.kit = 7, 1
  w.givers["Marshal Dughan"] = { n = 14, zone = "Elwynn Forest", last = NOW }
  w.run = nil
  C.SourcesChanged(); C.Refresh()
  local hist = C.History()
  print("\nHistory with the work they take on:\n" .. hist)
  local function anyOf(text, pool, vars)
    for _, l in ipairs(pool) do
      local s = ns.U.Pron(l:gsub("{(%a+)}", function(k) return vars and vars[k] end))
      if text:lower():find(s:lower(), 1, true) then return true end
    end
    return false
  end
  check(anyOf(hist, W.WORK.MAIN.slaying), "History: most of the work has been the killing kind")
  check(anyOf(hist, W.WORK.THOUGH.delivery, { zone = "Westfall" }), "History: the next kind, with where it was done most")
  check(anyOf(hist, W.WORK.ESCORTS.mixed, { n = "four", lost = "one", zone = "Darkshore" }), "History: escorts seen home and one lost on the road out of Darkshore")
  check(anyOf(hist, W.WORK.GIVER, { who = "Marshal Dughan" }), "History: the one worked for most")
  -- A friend already (Sources/Self.lua's people): named once, not twice.
  ns.char.self = ns.char.self or {}
  ns.Sources.Self.Store().npcs["Marshal Dughan"] = { n = 12, zone = "Elwynn Forest", kind = "quest", last = NOW }
  C.SourcesChanged(); C.Refresh()
  local h2 = C.History()
  local _, times = h2:gsub("Marshal Dughan", "")
  check(times == 1, "a quest-giver who is already a friend is named once: " .. times)
  ns.Sources.Self.Store().npcs["Marshal Dughan"] = nil
  local bearing = C.Bearing()
  print("\nPersonality with the work they take on:\n" .. bearing)
  check(anyOf(bearing, W.WORK.HABIT.courier) or anyOf(bearing, W.WORK.HABIT.coin), "Personality: courier work or coin over kit")
  local st = C.Stats()
  check(st.work == "40 slaying, 22 courier, 9 gathering, 5 escorts; 1 escort lost", "statistic: work by kind: " .. tostring(st.work))
  check(ns.TRP.FIELDS.stat_work ~= nil and ns.db.fields.stat_work == true, "the work statistic has its own switch, on by default")
  check(ns.UI.TipFor({ path = { "fields", "stat_work" } }) ~= nil, "and a tooltip")
  -- A run of the same kind of job: Lately.
  w.run = { kind = "delivery", zone = "Westfall", n = 4, start = NOW - 1200, last = NOW + 5 }
  C.SourcesChanged(); C.Refresh()
  lately = C.LatelyGlance()
  check(lately.TI == "On the Errand Run" and lately.TX:find("Westfall", 1, true), "Lately: a run of deliveries: " .. tostring(lately.TX))
  -- SAMPLES=1 prints the work lines for a few characters and careers.
  if os.getenv("SAMPLES") then
    local seedKeep = ns.char.seedName
    local careers = {
      { kinds = { delivery = 30, slaying = 12 }, n = 42, zones = { Duskwood = { n = 20, delivery = 14, slaying = 9 } }, done = 0, failed = 0 },
      { kinds = { gathering = 25, investigation = 11 }, n = 36, zones = { ["The Barrens"] = { n = 36, gathering = 25, investigation = 11 } }, done = 6, failed = 0 },
      { kinds = { escort = 9, bounty = 6 }, n = 15, zones = { ["Stranglethorn Vale"] = { n = 15, escort = 9, bounty = 6 } }, done = 9, failed = 2 },
      { kinds = { slaying = 60, rescue = 8 }, n = 68, zones = { Ashenvale = { n = 68, slaying = 60, rescue = 8 } }, done = 0, failed = 1 },
    }
    for i, cr in ipairs(careers) do
      ns.char.seedName = "worksample" .. i
      w.kinds, w.n, w.zones, w.escorts.done, w.escorts.failed = cr.kinds, cr.n, cr.zones, cr.done, cr.failed
      w.escorts.log = cr.failed > 0 and { { t = NOW - 30 * 86400, zone = "Ashenvale", ok = false } } or {}
      C.SourcesChanged(); C.Refresh()
      local wk = ns.cache.work
      print("\n-- work sample " .. i .. " --")
      for _, l in ipairs(Wk.Record(wk, {})) do print(ns.U.Pron(l) .. ".") end
      print(ns.U.Pron(Wk.GiverLine(wk, {}) or "(no giver line)"))
      for _, h in ipairs(Wk.Habits(wk)) do print("habit: " .. ns.U.Pron(ns.U.Pick(h.pool, ns.char.seedName))) end
      print("stat: " .. tostring(Wk.Stat(wk)))
    end
    ns.char.seedName = seedKeep
  end
  -- Little done: nothing claimed.
  ns.char.work = nil
  C.SourcesChanged(); C.Refresh()
  hist = C.History()
  check(not anyOf(hist, W.WORK.MAIN.slaying) and C.Stats().work == "None yet", "no work recorded: no lines, and the statistic says so")
  local all = table.concat({ hist, C.Bearing() }, " ")
  check(not all:find("Mirelle", 1, true), "no other player is named")

  for _, k in ipairs(apiNames) do _G[k] = api[k] end
  state.zone = keepZone
  RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB = keep[1], keep[2], keep[3]
  ns.char.deeds, ns.char.self, ns.char.life, ns.char.work = keep[4], keep[5], keep[6], nil
  if ns.Goals.Invalidate then ns.Goals.Invalidate() end
  ns.World.slow = nil
  C.SourcesChanged(); C.Refresh()
end

-- Every option at once, from the slash command (the panel's buttons call the same).
do
  local before = {}
  for k, v in pairs(ns.db.fields) do before[k] = v end
  local quiet, badge, statsHome = ns.db.quiet, ns.db.showBadge, ns.db.statsInAbout
  SlashCmdList.AUTOTRP("all off")
  local anyOn = false
  for k, v in pairs(ns.db.fields) do if v then anyOn = k end end
  check(not anyOn and ns.db.quiet == false and ns.db.showBadge == false and ns.db.enabled ~= false, "all off: every option off, the addon itself still on: " .. tostring(anyOn) .. tostring(ns.db.quiet) .. tostring(ns.db.showBadge) .. tostring(ns.db.enabled))
  SlashCmdList.AUTOTRP("all on")
  local anyOff = false
  for k, v in pairs(ns.db.fields) do if not v and k ~= "stat_met" and k ~= "stat_letters" then anyOff = true end end
  check(not anyOff and ns.db.quiet == true, "all on: every option on")
  for k, v in pairs(before) do ns.db.fields[k] = v end
  ns.db.quiet, ns.db.showBadge, ns.db.statsInAbout = quiet, badge, statsHome
end

-- 0.23.0, more of Total RP 3 (Register.lua): name colour, profile music, the Faction, Guild,
-- Level and Speciality entries, and the out-of-character line. Each is written, becomes the
-- player's when they edit it, comes off when switched off, and /atrp restore puts it back.
do
  local C, T = ns.Compose, ns.TRP
  local quietWas, bindWas = ns.db.quiet, GetBindLocation
  ns.db.quiet = true
  RAID_CLASS_COLORS = { PRIEST = { r = 1, g = 1, b = 1 }, ROGUE = { r = 1, g = 0.96, b = 0.41 } }
  local TALENTS = { { "Discipline", 5 }, { "Holy", 21 }, { "Shadow", 0 } }
  GetNumTalentTabs = function() return #TALENTS end
  GetTalentTabInfo = function(i) local t = TALENTS[i]; return t[1], "icon", t[2], "bg" end
  -- Total RP 3 looks music up by name in its own list (LibRPMedia) and keeps the file ID.
  local MUSIC_IDS = { dayforest = 53210, dayevilforest = 53220, stormwind04_zone = 53190 }
  TRP3_API.utils = TRP3_API.utils or {}
  TRP3_API.utils.music = { convertPathToID = function(n) assert(n, "Music path can't be nil."); return MUSIC_IDS[n] end }
  local ch, about, char = p.characteristics, p.about, p.character
  local function info(label)
    for i, e in ipairs(ch.MI) do if e.ID == 1 and e.NA == label then return e.VA, i end end
  end
  state.zone, state.sub, state.resting, state.grouped = "Duskwood", "Raven Hill", false, false
  C.SourcesChanged()
  ns.UI.Update(true)   -- takes down what "all on" above left in fields switched off again
  SlashCmdList.AUTOTRP("claim all")
  ns.UI.Update(true)

  -- Written.
  check(ch.CH == "ffffff", "name colour from the class colour: " .. tostring(ch.CH))
  check(about.MU == 53210, "profile music from home (Goldshire, so Elwynn Forest's): " .. tostring(about.MU))
  check(info("Faction") == "Alliance", "Faction entry: " .. tostring(info("Faction")))
  check(info("Guild") == "Lamplighter of the Silver Lanterns", "Guild entry, with rank: " .. tostring(info("Guild")))
  check(info("Level") == "22, Cleric of the Light", "Level entry, with the rank title: " .. tostring(info("Level")))
  check(info("Speciality") == "Holy, 21 points", "Speciality entry from the talent trees: " .. tostring(info("Speciality")))
  check(info("Talents") == nil, "the retired Talents entry isn't written")
  check(ch.IC == "Spell_Holy_HolyBolt", "the profile icon follows the speciality (Holy): " .. tostring(ch.IC))
  UnitSex = function() return 3 end
  check(C.Icon() == "Spell_Holy_HolyBolt", "a speciality comes before race and sex")
  TALENTS[2][2] = 4; C.SourcesChanged(); C.Refresh()
  check(C.Icon() == "Achievement_Character_Human_Female", "too few points: race and sex: " .. tostring(C.Icon()))
  TALENTS[2][2] = 21; UnitSex = function() return 2 end; C.SourcesChanged(); C.Refresh()
  local _, iF = info("Faction"); local _, iG = info("Guild"); local _, iL = info("Level"); local _, iT = info("Speciality")
  check(info("Deaths") == nil and iF < iG and iG < iL and iL < iT, "and they're in order, with the counts in History instead")
  check(char.CO == nil or char.CO == "", "the OOC line stays off by default: " .. tostring(char.CO))
  -- Without a fitting piece for home, the music of where you are; with none at all, as it was.
  GetBindLocation = function() return "Lakeshire" end
  C.SourcesChanged(); ns.UI.Update(true)
  check(about.MU == 53220, "no music for home: where you are (Duskwood): " .. tostring(about.MU))
  state.zone = "Deadwind Pass"
  C.SourcesChanged(); ns.UI.Update(true)
  check(about.MU == 53190, "nothing for home or here: the music of their people's capital (Stormwind): " .. tostring(about.MU))
  local musicWas = MUSIC_IDS.stormwind04_zone
  MUSIC_IDS.stormwind04_zone, MUSIC_IDS.dayforest = nil, nil
  C.SourcesChanged(); ns.UI.Update(true)
  check(about.MU == 53190, "no music this client has anywhere: left as it was")
  MUSIC_IDS.stormwind04_zone, MUSIC_IDS.dayforest = musicWas, 53210
  state.zone = "Duskwood"
  GetBindLocation = bindWas
  -- Wrath-style talent API (id, name, description, icon, points).
  GetTalentTabInfo = function(i) local t = TALENTS[i]; return i, t[1], "desc", "icon", t[2] end
  check(C.Stats().speciality == "Holy, 21 points", "talents read on either talent API")
  TALENTS[1][2] = 12
  check(C.Stats().speciality == "Holy, 21 points, and 12 in Discipline", "a second tree worth saying: " .. tostring(C.Stats().speciality))
  TALENTS[1][2] = 5
  GetTalentTabInfo = function(i) local t = TALENTS[i]; return t[1], "icon", t[2], "bg" end
  -- No talents spent, no guild: no entry.
  local guildWas = GetGuildInfo
  GetGuildInfo = function() return nil end
  TALENTS[2][2], TALENTS[1][2] = 0, 0
  C.SourcesChanged(); ns.World.slow = nil; ns.UI.Update(true)
  check(info("Guild") == "None" and info("Speciality") == "None yet", "no guild and no talents: entries that say so, never blank: " .. tostring(info("Guild")) .. " / " .. tostring(info("Speciality")))
  GetGuildInfo, TALENTS[2][2], TALENTS[1][2] = guildWas, 21, 5
  C.SourcesChanged(); ns.UI.Update(true)

  -- The OOC line: what you're doing, from the game's own flags.
  ns.db.fields.ooc_doing = true
  ns.UI.Update(true)
  check(char.CO == "Levelling in Duskwood.", "OOC line: levelling: " .. tostring(char.CO))
  C_LFGList = { HasActiveEntryInfo = function() return true end }
  ns.UI.Update(true)
  check(char.CO == "Looking for a group in Duskwood.", "OOC line: listed in the group finder: " .. tostring(char.CO))
  state.grouped = true
  ns.UI.Update(true)
  check(char.CO == "Looking for more for a group in Duskwood.", "OOC line: a group listed for more: " .. tostring(char.CO))
  C_LFGList = nil
  ns.UI.Update(true)
  check(char.CO == "In a group in Duskwood.", "OOC line: in a group: " .. tostring(char.CO))
  state.grouped = false
  C.SourcesChanged(); C.Refresh()
  ns.db.fields.ooc = true
  check(C.OOCNote():find("^Levelling in Duskwood%. Parts of this profile"), "with the note too: " .. C.OOCNote())
  ns.db.pauseOOC, char.RP = true, 2
  NOW = NOW + 60
  ns.UI.Update(false)
  check(tostring(char.CO):find("^Levelling"), "the OOC line isn't paused while out of character: " .. tostring(char.CO))
  ns.db.pauseOOC, char.RP = false, 1
  ns.db.fields.ooc = false
  ns.UI.Update(true)

  -- Switched off: taken down. Back on: back.
  ns.db.fields.namecolour, ns.db.fields.music, ns.db.fields.stat_guild, ns.db.fields.ooc_doing = false, false, false, false
  ns.UI.Update(true)
  check(ch.CH == nil and T.Status("namecolour") == "off", "name colour switched off is taken down")
  check(about.MU == nil, "profile music switched off is taken down")
  check(info("Guild") == nil and info("Faction") ~= nil, "the Guild entry switched off is taken down, the rest stay")
  check(char.CO == nil, "the OOC line switched off is taken down")
  ns.db.fields.namecolour, ns.db.fields.music, ns.db.fields.stat_guild = true, true, true
  ns.UI.Update(true)
  check(ch.CH == "ffffff" and about.MU == 53210 and info("Guild") ~= nil, "and they come back when switched on")
  ns.db.fields.stat_faction = false
  ns.db.fields.stats = false
  ns.UI.Update(true)
  check(info("Faction") == nil and info("Level") == nil, "the statistics' master switch covers the new entries")
  ns.db.fields.stats, ns.db.fields.stat_faction = true, true
  ns.UI.Update(true)

  -- Edited by the player: theirs, left alone.
  ch.CH = "C0FFEE"
  about.MU = 99999
  local _, iTal = info("Speciality")
  ch.MI[iTal].VA = "Holy, and proud of it"
  ns.db.fields.ooc_doing = true
  ns.UI.Update(true)
  char.CO = "Back in ten."
  ns.UI.Update(true)
  check(ch.CH == "C0FFEE" and T.Status("namecolour") == "yours", "a name colour the player chose is theirs")
  check(about.MU == 99999 and T.Status("music") == "yours", "music the player chose is theirs")
  check(info("Speciality") == "Holy, and proud of it" and T.Status("stat_speciality") == "yours", "an edited Speciality entry is theirs")
  check(char.CO == "Back in ten." and T.Status("ooc") == "yours", "an OOC line the player wrote is theirs")
  ns.db.fields.namecolour, ns.db.fields.ooc_doing = false, false
  ns.UI.Update(true)
  check(ch.CH == "C0FFEE" and char.CO == "Back in ten.", "and switching it off doesn't take the player's words down")
  ns.db.fields.namecolour = true

  -- /atrp restore puts back what was there before Auto TRP first wrote (here: nothing).
  SlashCmdList.AUTOTRP("claim all")
  ns.db.fields.ooc_doing = true
  ns.UI.Update(true)
  check(ch.CH == "ffffff" and about.MU == 53210 and char.CO == "Levelling in Duskwood.", "claimed back, all written again")
  SlashCmdList.AUTOTRP("restore")
  check(ch.CH == nil and about.MU == nil and info("Faction") == nil and info("Guild") == nil and info("Level") == nil
    and info("Speciality") == nil and char.CO == nil, "restore puts the new fields back as they were")
  check(T.Status("namecolour") == "yours" and T.Status("music") == "yours" and T.Status("stat_speciality") == "yours",
    "and hands them to the player")
  ns.db.fields.ooc_doing = false
  SlashCmdList.AUTOTRP("claim all")
  ns.UI.Update(true)

  -- Every new switch is one of ns.db.fields, so All on / All off pick them up.
  for _, k in ipairs({ "namecolour", "music", "ooc_doing", "stat_faction", "stat_guild", "stat_level", "stat_role", "stat_speciality" }) do
    check(ns.db.fields[k] ~= nil and (T.FIELDS[k] or k == "ooc_doing"), "a switch for " .. k)
  end
  ns.db.quiet = quietWas
end


-- Secret values (Midnight-era clients): testing one taints the add-on, so they must read as unknown.
do
  local SECRET = newproxy()
  issecretvalue = function(v) return v == SECRET end
  local oldAFK = UnitIsAFK
  UnitIsAFK = function() return SECRET end
  local ok, snap = pcall(ns.World.Snapshot)
  check(ok and snap.away == false, "a secret AFK flag reads as unknown, not as away")
  check(ns.U.Call(function() return SECRET, 7 end) == nil and select(2, ns.U.Call(function() return SECRET, 7 end)) == 7,
    "U.Call scrubs secret returns and keeps the rest")
  local got = "untouched"
  ns.On("AUTOTRP_TEST_SECRET", function(_, a, b) got = { a, b } end)
  event("AUTOTRP_TEST_SECRET", SECRET, "plain")
  check(type(got) == "table" and got[1] == nil and got[2] == "plain", "event payloads scrub secret values")
  UnitIsAFK, issecretvalue = oldAFK, nil
end

-- Ambitions and what drives them (Sources/Goals.lua): the quest log and the game's own
-- state, with no RPG Dialogue, Social Diary or Chronicle at all; then the extras.
do
  local C, G, W = ns.Compose, ns.Goals, ns.Words
  local keep = { RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB, ns.char.deeds, ns.char.questsTaken }
  local mocks = { UnitLevel = UnitLevel, GetMoney = GetMoney, UnitXP = UnitXP, UnitClass = UnitClass, UnitRace = UnitRace,
    GetNumSkillLines = GetNumSkillLines, GetSkillLineInfo = GetSkillLineInfo, GetNumFactions = GetNumFactions,
    GetFactionInfo = GetFactionInfo, IsPlayerSpell = IsPlayerSpell, GetItemCount = GetItemCount, zone = state.zone }
  RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB = nil, nil, nil
  ns.char.deeds, ns.char.questsTaken = nil, nil
  local LOG, reads = {}, 0
  -- Entries: { header = true, title } or { title, level, tag, complete, obj = { { text, done } }, id }.
  GetNumQuestLogEntries = function() local n = 0; for _, q in ipairs(LOG) do if not q.header then n = n + 1 end end return #LOG, n end
  GetQuestLogTitle = function(i)
    reads = reads + 1
    local q = LOG[i]
    if not q then return nil end
    if q.header then return q.title, 0, nil, true end
    return q.title, q.level, q.tag, false, false, q.complete, 0, q.id
  end
  GetNumQuestLeaderBoards = function(i) return #(LOG[i] and LOG[i].obj or {}) end
  GetQuestLogLeaderBoard = function(j, i) local o = LOG[i].obj[j]; return o[1], "monster", o[2] end
  IsQuestWatched = function() return false end
  local level, gold, xp = 22, 2, 100
  UnitLevel = function() return level end
  GetMoney = function() return gold * 10000 end
  UnitXP = function() return xp end
  local SKILLS = {}
  GetNumSkillLines = function() return #SKILLS end
  GetSkillLineInfo = function(i) local s = SKILLS[i]; return s[1], false, false, s[2], 0, 0, s[3] end
  local REPS = {}
  GetNumFactions = function() return #REPS end
  GetFactionInfo = function(i) local r = REPS[i]; return r[1], "", r[2], r[3], r[4], r[5], false, false, false, false, true end
  local function fresh() G.Invalidate(); ns.World.slow = nil; C.SourcesChanged(); C.Refresh() end
  local function amb() fresh(); return C.AmbitionGlance() end
  local function show(g) return g.TI .. " / " .. g.IC .. " / " .. g.TX end
  state.zone = "Duskwood"

  -- Nothing in the log, no other addon: the next level or rank still gives a glance and Drives.
  local g = amb()
  check(g.TI == "Ambition" and g.TX:find("rank of Priest") or g.TX:find("Priest"), "no addons, empty log: the next rank: " .. show(g))
  check(C.Drives() and C.Drives():find("^Aldric "), "no addons: Drives still has a line: " .. tostring(C.Drives()))
  check(C.History():find(C.Drives(), 1, true), "and History ends with what drives them")
  xp = 900
  g = amb()
  check(g.TI == "Nearly There" and g.TX:find("twenty%-three") or g.TX:find("next level"), "close to the next level: " .. show(g))
  GetXPExhaustion = function() return 4000 end
  g = amb()
  check(g.TI == "Well Rested", "rested and close to a level: " .. show(g))
  GetXPExhaustion, xp = nil, 100

  -- A chain part-done, by its last quest's title and by an earlier step.
  LOG = { { header = true, title = "Westfall" }, { title = "The Defias Brotherhood", level = 18, id = 1 } }
  g = amb()
  check(g.TI == "Seeing It Through" and g.IC == "INV_Misc_Mask_01" and g.TX:find("the Defias business"), "a chain in progress: " .. show(g))
  LOG = { { header = true, title = "Tirisfal Glades" }, { title = "Down the Scarlet Path", level = 30, id = 2 } }
  level = 31
  g = amb()
  check(g.TI == "Seeing It Through" and g.TX:find("Scarlet Monastery business"), "an earlier step of a chain: " .. show(g))
  level = 22
  -- A chain already seen through isn't an ambition.
  LOG = { { header = true, title = "Westfall" }, { title = "The Defias Brotherhood", level = 18, id = 1 } }
  ns.Sources.Deeds.Quest("The Defias Brotherhood", 1, "Westfall", NOW - 100)
  g = amb()
  check(g.TI ~= "Seeing It Through", "a chain already finished is no ambition: " .. show(g))
  ns.char.deeds = nil
  -- Another class's chain isn't theirs.
  LOG = { { header = true, title = "Desolace" }, { title = "Verigan's Fist", level = 20, id = 3 } }
  check(amb().TI ~= "Seeing It Through", "a paladin's chain isn't a priest's ambition")

  -- Dungeon, raid and elite work.
  LOG = { { header = true, title = "The Deadmines" }, { title = "Collecting Memories", level = 18, id = 4 } }
  g = amb()
  check(g.TI == "A Job Waiting" and g.TX:find("Deadmines") or g.TX:find("party"), "a job in a dungeon: " .. show(g))
  LOG = { { header = true, title = "Molten Core" }, { title = "Thunderaan the Windseeker", level = 60, id = 5 } }
  level = 60
  g = amb()
  check(g.TI == "A Host Wanted", "a raid job: " .. show(g))
  level = 22
  LOG = { { header = true, title = "Stranglethorn Vale" }, { title = "Raptor Mastery", level = 24, tag = "Elite", id = 6 } }
  g = amb()
  check(g.TI == "Hard Work" and (g.TX:find("Raptor Mastery") or g.TX:find("Stranglethorn")), "an elite job: " .. show(g))

  -- Done and waiting to be handed in; nearly done; beyond them.
  LOG = { { header = true, title = "Elwynn Forest" }, { title = "The Collector", level = 10, complete = 1, id = 7 } }
  g = amb()
  check(g.TI == "Back to Collect" and g.TX:find('"The Collector"'), "a job ready to hand in: " .. show(g))
  LOG[3] = { title = "Wolves Across the Border", level = 6, complete = 1, id = 8 }
  g = amb()
  check(g.TI == "Back to Collect" and g.TX:find("two"), "two jobs to hand in: " .. show(g))
  LOG = { { header = true, title = "Westfall" }, { title = "Patrolling Westfall", level = 14, id = 9,
    obj = { { "Fleshripper slain: 13/15", false }, { "Harvest Watcher slain: 10/10", true } } } }
  g = amb()
  check(g.TI == "Nearly Done" and g.TX:find("Patrolling Westfall"), "nearly done: " .. show(g))
  LOG = { { header = true, title = "Badlands" }, { title = "Barbecued Buzzard Wings", level = 40, id = 10 } }
  g = amb()
  check(g.TI == "Work for Later", "a job far above their level: " .. show(g))

  -- The job on hand: the latest taken, from QUEST_ACCEPTED.
  LOG = { { header = true, title = "Duskwood" }, { title = "The Night Watch", level = 21, id = 11 },
    { title = "Raven Hill", level = 22, id = 12 } }
  fresh()
  event("QUEST_ACCEPTED", 3, 12)
  g = amb()
  check(g.TI == "On the Job" and g.TX:find("Raven Hill"), "the job just taken on: " .. show(g))
  -- A full log.
  LOG = { { header = true, title = "Redridge Mountains" } }
  for i = 1, 15 do LOG[#LOG + 1] = { title = "Errand " .. i, level = 20, id = 100 + i } end
  ns.char.questsTaken = nil
  g = amb()
  check(g.TI == "Busy Hands" and g.TX:find("fifteen"), "a full log: " .. show(g))
  LOG = {}

  -- Lazy and never in combat: read once per change, and not at all during a fight.
  fresh(); reads = 0
  G.Log(); G.Log()
  check(reads == 0, "the log isn't read again without a change")
  event("QUEST_LOG_UPDATE")
  state.combat = true
  G.Log()
  check(reads == 0, "and not during combat")
  state.combat = false
  LOG = { { header = true, title = "Duskwood" }, { title = "The Night Watch", level = 21, id = 11 } }
  G.Log()
  check(reads > 0 and G.Log().n == 1, "read after the fight")
  LOG = {}

  -- A mount: only when level and gold back it, and not for the classes that are given one.
  level, gold = 40, 60
  g = amb()
  check(g.TI == "Saving Up" and g.TX:find("horse"), "saving for a horse at forty: " .. show(g))
  gold = 120
  g = amb()
  check(g.TI == "Coin for a Mount" and g.TX:find("horse"), "the coin for a horse: " .. show(g))
  gold = 5
  g = amb()
  check(g.TI == "On Foot", "the level but not the coin: " .. show(g))
  level, gold = 38, 60
  check(amb().TI ~= "Saving Up", "no horse before forty")
  level = 40
  SKILLS = { { "Riding", 75, 75 } }
  check(amb().TI ~= "Saving Up", "no horse for someone who rides already")
  level, gold = 60, 300
  g = amb()
  check(g.TI == "Saving Up" and g.TX:find("swift horse"), "saving for a swift mount at sixty: " .. show(g))
  UnitRace = function() return "Tauren", "Tauren" end
  UnitFactionGroup = function() return "Horde" end
  check(amb().TX:find("great kodo"), "a tauren saves for a great kodo: " .. amb().TX)
  UnitRace, UnitFactionGroup = mocks.UnitRace, function() return "Alliance" end
  level, gold, SKILLS = 40, 60, {}
  UnitClass = function() return "Paladin", "PALADIN" end
  check(amb().TI ~= "Saving Up", "a paladin isn't saving for a horse")
  UnitClass = mocks.UnitClass
  level, gold = 22, 2

  -- A craft at the edge of its rank.
  SKILLS = { { "Tailoring", 150, 150 } }
  g = amb()
  check(g.TI == "Learning the Trade" and g.IC == "Trade_Tailoring" and g.TX:find("tailoring") or g.TX:find("lessons"), "a craft at its cap: " .. show(g))
  level = 15
  g = amb()
  check(g.TX:find("twenty") or g.TX:find("level allows"), "the next craft rank waits on a level: " .. show(g))
  level = 22
  SKILLS = { { "Tailoring", 144, 150 } }
  check(amb().TI == "Learning the Trade", "a craft close to its cap")
  SKILLS = { { "Tailoring", 160, 225 } }
  check(amb().TI ~= "Learning the Trade", "a craft mid-rank is no ambition")
  SKILLS = {}

  -- A reputation close to the next standing.
  REPS = { { "Argent Dawn", 5, 3000, 9000, 8600 }, { "Stormwind", 6, 9000, 21000, 12000 } }
  g = amb()
  check(g.TI == "Earning Trust" and g.TX:find("honoured by the Argent Dawn"), "close to the next standing: " .. show(g))
  REPS = { { "Argent Dawn", 5, 3000, 9000, 5000 } }
  check(amb().TI ~= "Earning Trust", "halfway along isn't close")
  REPS = {}

  -- Class trials at their level.
  UnitClass = function() return "Warlock", "WARLOCK" end
  IsPlayerSpell = function(id) return id ~= 697 end
  level = 12
  g = amb()
  check(g.TI == "A Trial Ahead" and g.IC == "Spell_Shadow_SummonVoidWalker" and g.TX:find("voidwalker"), "a warlock's voidwalker: " .. show(g))
  IsPlayerSpell = function() return true end
  check(amb().TI ~= "A Trial Ahead", "no trial once it's learned")
  UnitClass = function() return "Shaman", "SHAMAN" end
  GetItemCount = function(id) return id == 5175 and 1 or 0 end
  g = amb()
  check(g.TI == "A Trial Ahead" and g.TX:find("fire"), "a shaman's fire totem: " .. show(g))
  UnitClass = function() return "Rogue", "ROGUE" end
  level, SKILLS = 20, { { "Lockpicking", 40, 100 } }
  g = amb()
  check(g.TI == "A Trial Ahead" and g.TX:find("poison"), "a rogue's poisons: " .. show(g))
  SKILLS = { { "Lockpicking", 40, 100 }, { "Poisons", 1, 100 } }
  check(amb().TI ~= "A Trial Ahead", "a rogue who knows poisons")
  UnitClass, IsPlayerSpell, GetItemCount, SKILLS = mocks.UnitClass, mocks.IsPlayerSpell, mocks.GetItemCount, {}

  -- The next rank, a level away.
  level, xp = 29, 900
  g = amb()
  check(g.TI == "Rising" and g.TX:find("Priest"), "a level from the next rank: " .. show(g))
  level, xp = 22, 100

  -- Ranking: a chain over dungeon work over a job nearly done over a horse; Drives tells the
  -- top three of different kinds.
  level, gold = 40, 60
  LOG = { { header = true, title = "The Deadmines" }, { title = "Collecting Memories", level = 18, id = 4 },
    { header = true, title = "Westfall" }, { title = "The Defias Brotherhood", level = 18, id = 1 },
    { title = "Patrolling Westfall", level = 14, id = 9, obj = { { "Fleshripper slain: 14/15", false } } } }
  fresh()
  local list = C.Ambitions()
  check(list[1].kind == "chain" and list[2].kind == "dungeon" and list[3].kind == "nearly" and list[4].kind == "mount",
    "ranked: chain, dungeon, nearly done, mount: " .. list[1].kind .. ", " .. list[2].kind .. ", " .. list[3].kind .. ", " .. list[4].kind)
  local drives = C.Drives()
  check(drives:find("^Aldric ") and drives:find("Defias business") and drives:find("Deadmines") and not drives:find("horse"),
    "Drives: the top three: " .. drives)
  local nd = select(2, drives:gsub("%. ", ""))
  check(nd == 1 or nd == 2, "Drives is three things in two or three sentences: " .. drives)

  -- The extras: a Chronicle goal outranks the everyday but not a chain; an RPG Dialogue story.
  ChronicleCharDB = keep[3]
  g = amb()
  check(g.TI == "Seeing It Through", "a chain outranks a Chronicle goal: " .. show(g))
  LOG = { { header = true, title = "Westfall" }, { title = "Patrolling Westfall", level = 14, id = 9, obj = { { "Fleshripper slain: 14/15", false } } } }
  g = amb()
  check(g.TX == "Find the Defias hideout.", "a Chronicle goal outranks a job nearly done: " .. show(g))
  check(C.Drives():find("find the Defias hideout"), "and is in Drives: " .. C.Drives())
  ChronicleCharDB = nil
  RPGDialogueCharDB = keep[1]
  local threads = RPGDialogueCharDB.threads
  RPGDialogueCharDB.threads = { elwynn_gold = { state = "unfolding", beats = { a = 1 }, t = NOW - 60 } }
  LOG, level, gold = {}, 22, 2
  g = amb()
  check(g.TI == "Unfinished Business" and g.TX:find("gold of Elwynn"), "an unfinished story, without a bigger goal: " .. show(g))
  RPGDialogueCharDB.threads = { ashenvale_axes = { state = "unfolding", beats = { a = 1 }, t = NOW - 60 } }
  local plural, keepLines = {}, ns.Words.SAY.unfinished
  ns.Words.SAY.unfinished = { "Won't rest easy until {t} is settled." }
  g = amb()
  if not g.TX:find("Ashenvale are settled", 1, true) then plural[#plural + 1] = g.TX end
  ns.Words.SAY.unfinished = keepLines
  check(#plural == 0, "an unfinished story's verb agrees with a plural title: " .. table.concat(plural, " | "))
  RPGDialogueCharDB.threads = threads
  RPGDialogueCharDB = nil

  -- The words: every kind has a title, an icon and four ways to say it, in the glance and
  -- in Drives; tags fill with she/her and they/them; chains and their steps line up.
  local thin, bad = {}, {}
  for kind, lines in pairs(W.GOALS) do
    if #lines < 4 then thin[#thin + 1] = "glance " .. kind end
    if not W.GOAL_GLANCE[kind] then thin[#thin + 1] = "title " .. kind end
    if not W.DRIVES[kind] or #W.DRIVES[kind] < 4 then thin[#thin + 1] = "drives " .. kind end
  end
  for kind in pairs(G.SCORE) do if not W.GOALS[kind] then thin[#thin + 1] = "no lines for " .. kind end end
  for title in pairs(W.EARNED_QUEST) do if not W.CHAIN_GOAL[title] then thin[#thin + 1] = "chain " .. title end end
  for step, last in pairs(W.CHAIN_STEPS) do if not W.EARNED_QUEST[last] then thin[#thin + 1] = "step " .. step end end
  check(#thin == 0, "every ambition has a title and four lines each way: " .. table.concat(thin, ", "))
  local fill = { q = '"x"', chain = "x", place = "x", zone = "x", mount = "a horse", gold = "x", cost = "x", prof = "x",
    rank = "x", next = "x", nextlevel = "x", faction = "x", standing = "x", what = "a horn of {their} own", n = "x", left = "x",
    level = "x", goal = "x", t = "x" }
  local oldPron = ns.TRP.CustomPronouns
  for _, pron in ipairs({ "she/her", "they/them" }) do
    ns.TRP.CustomPronouns = function() return pron end
    for _, tbl in ipairs({ W.GOALS, W.DRIVES }) do
      for kind, lines in pairs(tbl) do
        for _, l in ipairs(lines) do
          local out = C.GoalLine({ l }, fill, kind)
          if not out or out:find("[{}]") or not out:find("^%u") then bad[#bad + 1] = kind .. ": " .. tostring(out or l) end
        end
      end
    end
  end
  ns.TRP.CustomPronouns = oldPron
  check(#bad == 0, "every ambition line fills its tags: " .. table.concat(bad, " | "))

  RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB, ns.char.deeds, ns.char.questsTaken = keep[1], keep[2], keep[3], keep[4], keep[5]
  UnitLevel, GetMoney, UnitXP, UnitClass, UnitRace = mocks.UnitLevel, mocks.GetMoney, mocks.UnitXP, mocks.UnitClass, mocks.UnitRace
  GetNumSkillLines, GetSkillLineInfo, GetNumFactions, GetFactionInfo = mocks.GetNumSkillLines, mocks.GetSkillLineInfo, mocks.GetNumFactions, mocks.GetFactionInfo
  GetNumQuestLogEntries, GetQuestLogTitle, GetNumQuestLeaderBoards, GetQuestLogLeaderBoard, IsQuestWatched = nil, nil, nil, nil, nil
  state.zone = mocks.zone
  fresh()
end

-- Race x class temperament: every pair the lore has gets a line of its own in Personality,
-- with no other addon and with a thin RPG Dialogue record; and no paragraph opens two
-- sentences in a row on a bare "Has".
do
  local W, U, C = ns.Words, ns.U, ns.Compose
  local RACES = { Human = "Alliance", Dwarf = "Alliance", NightElf = "Alliance", Gnome = "Alliance",
    Orc = "Horde", Scourge = "Horde", Tauren = "Horde", Troll = "Horde", Goblin = "Horde" }
  local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID", "DEATHKNIGHT" }
  local LORE = {
    Human = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "MAGE", "WARLOCK", "DEATHKNIGHT" },
    Dwarf = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "DEATHKNIGHT" },
    Gnome = { "WARRIOR", "HUNTER", "ROGUE", "PRIEST", "MAGE", "WARLOCK", "DEATHKNIGHT" },
    NightElf = { "WARRIOR", "HUNTER", "ROGUE", "PRIEST", "MAGE", "DRUID", "DEATHKNIGHT" },
    Orc = { "WARRIOR", "HUNTER", "ROGUE", "SHAMAN", "MAGE", "WARLOCK", "DEATHKNIGHT" },
    Troll = { "WARRIOR", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID", "DEATHKNIGHT" },
    Tauren = { "WARRIOR", "PALADIN", "HUNTER", "PRIEST", "SHAMAN", "DRUID", "DEATHKNIGHT" },
    Scourge = { "WARRIOR", "HUNTER", "ROGUE", "PRIEST", "MAGE", "WARLOCK", "DEATHKNIGHT" },
    Goblin = { "WARRIOR", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DEATHKNIGHT" },
  }
  local missing, thin = {}, {}
  for race, list in pairs(LORE) do
    for _, class in ipairs(list) do
      local pool = W.RACE_CLASS_TEMPER[race] and W.RACE_CLASS_TEMPER[race][class]
      if not pool then missing[#missing + 1] = race .. "/" .. class elseif #pool < 2 then thin[#thin + 1] = race .. "/" .. class end
    end
  end
  check(#missing == 0 and #thin == 0, "every lore pair has race x class lines, two at least: "
    .. table.concat(missing, ", ") .. " " .. table.concat(thin, ", "))
  for k, pool in pairs(W.CLASS_TEMPER) do if #pool < 6 then thin[#thin + 1] = "class " .. k end end
  for k, pool in pairs(W.RACE_TEMPER) do if #pool < 5 then thin[#thin + 1] = "race " .. k end end
  for k, pool in pairs(W.CLASS_MOTTO) do if #pool < 6 then thin[#thin + 1] = "class motto " .. k end end
  for k, pool in pairs(W.RACE_MOTTO) do if #pool < 6 then thin[#thin + 1] = "race motto " .. k end end
  check(#thin == 0, "six or more class tempers and mottos, five or more race tempers: " .. table.concat(thin, ", "))

  local keep = { RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB, ns.char.deeds, ns.char.names, ns.char.milestones, ns.char.finds }
  local function has(text, pool)
    for _, l in ipairs(pool) do if text:find(U.Pron(l), 1, true) then return true end end
    return false
  end
  local function hasRun(text)
    for para in (text .. "\n\n"):gmatch("(.-)\n\n") do
      local prev
      for s in (para .. " "):gmatch("(.-[%.!%?]\"?) ") do
        local w = s:match("^%s*(%a+)")
        if w == "Has" and prev == "Has" then return s end
        prev = w
      end
    end
  end
  local noPair, runs = {}, {}
  for _, bare in ipairs({ true, false }) do
    if bare then
      RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB = nil, nil, nil
      ns.char.deeds, ns.char.names, ns.char.milestones, ns.char.finds = nil, nil, nil, nil
    else
      -- A thin RPG Dialogue record: a temperament and nothing else to say.
      RPGDialogueCharDB = { schema = 7, conversations = 2, align = { light = 40 }, traits = { kind = 3 } }
    end
    for race, faction in pairs(RACES) do
      for _, class in ipairs(CLASSES) do
        UnitRace = function() return race, race end
        UnitClass = function() return class, class end
        UnitFactionGroup = function() return faction end
        ns.World.slow = nil
        C.SourcesChanged(); C.Refresh()
        local b = C.Bearing() or ""
        local pool = W.RACE_CLASS_TEMPER[race] and W.RACE_CLASS_TEMPER[race][class]
        if pool and not has(b, pool) then noPair[#noPair + 1] = (bare and "bare " or "thin ") .. race .. "/" .. class end
        local run = hasRun(b) or hasRun(C.History() or "")
        if run then runs[#runs + 1] = race .. "/" .. class .. ": " .. run end
      end
    end
  end
  check(#noPair == 0, "a race x class line in Personality for every pair that has one: " .. table.concat(noPair, ", "))
  check(#runs == 0, "no two sentences in a row open on a bare Has: " .. table.concat(runs, " | "))
  RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB = keep[1], keep[2], keep[3]
  ns.char.deeds, ns.char.names, ns.char.milestones, ns.char.finds = keep[4], keep[5], keep[6], keep[7]
  UnitRace = function() return "Human", "Human" end
  UnitClass = function() return "Priest", "PRIEST" end
  UnitFactionGroup = function() return "Alliance" end
  ns.World.slow = nil
  C.SourcesChanged(); C.Refresh()
end

-- Every line reads cleanly whoever the character is: no tag left unfilled with she/her or
-- they/them pronouns and full gear, and every mood has lines enough to vary.
do
  local W, U = ns.Words, ns.U
  local oldPron = ns.TRP.CustomPronouns
  local world = { money = 100, pet = "Fang", gear = { offType = "Shields",
    names = { [1] = "Cap", [3] = "Mantle", [5] = "Vest", [15] = "Cape", [19] = "Tabard", [16] = "Mace", [17] = "Buckler", [18] = "Bow" } } }
  local fillers = { t = "x", who = "x", where = "", place = "x", q = "x", item = "x", zone = "x", how = "", n = "two",
    party = "x", pet = "x", mood = "", rank = "x", list = "x", name = "x", inn = "x", dest = "x", what = "x", beast = "x",
    mount = "x", around = "x", kind = "x", nick = "x", motto = "x", deed = "x", spell = "x", noun = "x", guild = "x", rel = "x",
    span = "x", akind = "x", faction = "x", races = "x", times = "x", family = "x", one = "x", aone = "x",
    away = "x", from = "x", stay = "x", rest = "", a = "x", b = "x", story = "x", town = "x", dungeon = "x", boss = "x", sub = "",
    army = "x", enemy = "x", count = "x", side = "x", best = "x", arank = "x", class = "x" }
  local bad, seen = {}, {}
  local function scan(v, path)
    if type(v) == "string" then
      if seen[v] then return end
      seen[v] = true
      local line = U.Backed(v, world) or v
      line = line:gsub("{(%a+)}", function(k) return fillers[k] end)
      line = U.Pron(line)
      if line:find("{") then bad[#bad + 1] = path .. ": " .. line end
    elseif type(v) == "table" then
      for k, x in pairs(v) do scan(x, path .. "." .. tostring(k)) end
    end
  end
  for _, pron in ipairs({ "she/her", "they/them", "he/him" }) do
    ns.TRP.CustomPronouns = function() return pron end
    seen = {}
    for _, key in ipairs({ "MOODS", "CALM", "RACE_TELLS", "CLASS_TELLS", "FESTIVALS", "SAY", "TRAVEL", "ACTIVITY", "PET",
      "AMBITIONS", "RACE_LOOK", "CLASS_LOOK", "PHYSIQUE", "WEEK_TONE", "WEALTH", "DURABILITY", "CLASS_TEMPER", "RACE_TEMPER",
      "RACE_CLASS_TEMPER", "CLASS_MOTTO", "RACE_MOTTO", "COMPANY", "LIFE", "ROAD", "ZONE_KIND", "WAR" }) do
      scan(W[key], key)
    end
  end
  ns.TRP.CustomPronouns = oldPron
  check(#bad == 0, "every line fills its tags: " .. table.concat(bad, " | "))
  local thin = {}
  for k, m in pairs(W.MOODS) do
    if #m.adj < 3 or #m.tells < 3 then thin[#thin + 1] = k end
  end
  for k, m in pairs(W.CALM) do
    if #m.adj < 3 or #m.tells < 3 then thin[#thin + 1] = "calm:" .. k end
  end
  check(#thin == 0, "every mood has at least three ways to say it: " .. table.concat(thin, ", "))
  ns.TRP.CustomPronouns = function() return "she/her" end
  check(U.Pron("{they} walk{s}, {they} watch{es}, {they} carr{ies}") == "she walks, she watches, she carries", "verb endings follow she")
  ns.TRP.CustomPronouns = function() return "they/them" end
  check(U.Pron("{they} walk{s}, {they} watch{es}, {they} carr{ies}") == "they walk, they watch, they carry", "verb endings follow they")
  ns.TRP.CustomPronouns = oldPron
end


-- 0.23.0 mood model: the game's own signals, with RPG Dialogue, Social Diary and Chronicle
-- all absent. Each signal pushes its feeling, with a reason, and never names a stranger.
do
  local M, W = ns.Mood, ns.Words
  local keep = { RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB }
  RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB = nil, nil, nil
  ns.Compose.SourcesChanged(); ns.Compose.Refresh()
  check(ns.cache.rpgd == nil and ns.cache.sd == nil and ns.cache.chronicle == nil, "mood signals: no other addon loaded")
  local st = ns.char.mood
  M.SetManual(nil)
  local function fresh() for k in pairs(st.emo) do st.emo[k] = nil end for k in pairs(st.why) do st.why[k] = nil end end
  local function got(mood, why, min)
    return (st.emo[mood] or 0) >= (min or 10) and (why == nil or st.why[mood] == why)
  end
  local function show(mood) return mood .. "=" .. tostring(st.emo[mood]) .. " (" .. tostring(st.why[mood]) .. ")" end
  local log
  CombatLogGetCurrentEventInfo = function() return unpack(log, 1, 21) end
  local function cleu(t) log = t; event("COMBAT_LOG_EVENT_UNFILTERED") end
  local ME = "Player-1-0001"

  -- Temperament without RPG Dialogue: race and class still bend, and Auto TRP's own traits.
  check(M.Bias("grateful") >= 1.19, "a priest takes kindness to heart, with no RPG Dialogue: " .. M.Bias("grateful"))
  ns.cache.self = { kind = 5 }
  check(M.Bias("grateful") > 1.5 and M.TopTrait() == "kind", "and Auto TRP's own traits bend it too")
  fresh()
  st.road, st.session, st.afk, st.awayPlayed, st.quests, st.fights, st.lastSocial = 0, 0, 0, 0, {}, {}, NOW
  local calmWorld = { level = 22, race = "Human", class = "PRIEST", auras = {}, resting = true, indoors = true }
  local cw = M.Current(calmWorld)
  check(cw.key == "calm:kind", "nothing stands out (" .. cw.key .. " " .. tostring(cw.reasons and cw.reasons[1]) .. "): calm, tinted by Auto TRP's own traits")
  ns.cache.self = nil

  -- Emotes aimed at you: a stranger isn't named, and is throttled.
  fresh()
  event("CHAT_MSG_TEXT_EMOTE", "Borin waves at you.", "Borin")
  check(got("cheerful", "someone waved at {them}"), "a wave from a stranger cheers them: " .. show("cheerful"))
  local c1 = st.emo.cheerful or 0
  event("CHAT_MSG_TEXT_EMOTE", "Borin waves at you.", "Borin")
  check((st.emo.cheerful or 0) == c1, "the same person waving again isn't news")
  event("CHAT_MSG_TEXT_EMOTE", "Grukk spits on you.", "Grukk")
  check(got("bitter", "someone spat at {them}"), "being spat on: bitter")
  event("CHAT_MSG_TEXT_EMOTE", "Sela waves.", "Sela")
  check(st.why.cheerful == "someone waved at {them}" and not tostring(st.why.cheerful):find("Sela"), "an emote not aimed at you is ignored")
  local named = false
  for _, w in pairs(st.why) do if w:find("Borin") or w:find("Grukk") then named = true end end
  check(not named, "no stranger's name is kept in the reasons")

  -- The combat log: heals and blessings from others.
  fresh()
  cleu({ 0, "SPELL_HEAL", false, "Player-9-0009", "Stranger", 0x511, 0, ME, "Aldric", 0, 0, 2050, "Lesser Heal", 2, 300, 0, 0, false })
  check(next(M.pending.healers) ~= nil and (st.emo.grateful or 0) == 0, "a heal is only noted in the fight")
  M.Flush()
  check(got("grateful", "someone tended {their} wounds", 15), "healed by someone: grateful " .. show("grateful"))
  local g1 = st.emo.grateful
  cleu({ 0, "SPELL_HEAL", false, "Player-9-0009", "Stranger", 0x511, 0, ME, "Aldric", 0, 0, 2050, "Lesser Heal", 2, 300, 0, 0, false })
  M.Flush()
  check(st.emo.grateful == g1, "the same healer again isn't a new kindness")
  cleu({ 0, "SPELL_HEAL", false, "Player-8-0008", "Other", 0x511, 0, ME, "Aldric", 0, 0, 2050, "Lesser Heal", 2, 300, 300, 0, false })
  M.Flush()
  check(st.emo.grateful == g1, "a heal that did nothing (all overhealing) doesn't count")
  fresh()
  cleu({ 0, "SPELL_AURA_APPLIED", false, "Player-7-0007", "Other", 0x511, 0, ME, "Aldric", 0, 0, 1243, "Power Word: Fortitude", 2, "BUFF" })
  M.Flush()
  check(got("grateful", "a blessing from a stranger"), "a blessing from someone: " .. show("grateful"))
  -- Not about you: out at once.
  cleu({ 0, "SPELL_HEAL", false, "Player-7-0007", "Other", 0x511, 0, "Player-6-0006", "Someone", 0, 0, 2050, "Lesser Heal", 2, 300, 0, 0, false })
  check(next(M.pending.healers) == nil, "the combat log ignores what isn't about you")

  -- Crowd control on you
  fresh()
  cleu({ 0, "SPELL_AURA_APPLIED", false, "Creature-0-1", "Mage", 0xa48, 0, ME, "Aldric", 0, 0, 118, "Polymorph", 64, "DEBUFF" })
  M.Flush()
  check(got("humbled", "turned into an animal", 20), "polymorphed: humbled " .. show("humbled"))
  fresh()
  cleu({ 0, "SPELL_AURA_APPLIED", false, "Creature-0-1", "Priest", 0xa48, 0, ME, "Aldric", 0, 0, 8122, "Psychic Scream", 32, "DEBUFF" })
  M.Flush()
  check(got("shaken", "sent running in terror"), "feared: shaken " .. show("shaken"))

  -- A crit streak
  fresh()
  for _ = 1, 3 do cleu({ 0, "SWING_DAMAGE", false, ME, "Aldric", 0x511, 0, "Creature-0-2", "Kobold", 0, 0, 50, 0, 1, 0, 0, 0, true }) end
  cleu({ 0, "SPELL_DAMAGE", false, ME, "Aldric", 0x511, 0, "Creature-0-2", "Kobold", 0, 0, 585, "Smite", 2, 40, 0, 2, 0, 0, 0, false })
  M.Flush()
  check(got("smug", "a run of telling blows", 20), "three crits in a row: smug " .. show("smug"))

  -- A long fall, deep water
  fresh()
  cleu({ 0, "ENVIRONMENTAL_DAMAGE", false, nil, nil, 0, 0, ME, "Aldric", 0, 0, "Falling", 60 })
  M.Flush()
  check(got("rattled", "a long fall", 20), "a long fall survived: rattled " .. show("rattled"))
  fresh()
  cleu({ 0, "ENVIRONMENTAL_DAMAGE", false, nil, nil, 0, 0, ME, "Aldric", 0, 0, "Drowning", 10 })
  M.Flush()
  check(got("shaken", "nearly drowned"), "drowning: shaken")
  event("MIRROR_TIMER_START", "EXHAUSTION", 60000, 60000, -1, false, "Fatigue")
  check(got("uneasy", "out too far in deep water"), "fatigue in deep water: uneasy")

  -- Fleeing: low, on the move, and no kill to show for it
  fresh()
  NOW = NOW + 60
  local oldHP, oldCan = UnitHealth, UnitCanAttack
  UnitCanAttack = function() return false end
  event("PLAYER_REGEN_DISABLED")
  UnitHealth = function() return 15 end
  GetUnitSpeed = function() return 7 end
  event("UNIT_HEALTH", "player")
  event("PLAYER_REGEN_ENABLED")
  UnitHealth, GetUnitSpeed = oldHP, nil
  check(got("humbled", "ran for {their} life", 20), "fled a fight on low health: humbled " .. show("humbled"))
  NOW = NOW - 60

  -- Something far stronger, and easy prey
  fresh()
  local oldLevel, oldGUID = UnitLevel, UnitGUID
  UnitCanAttack = function() return true end
  UnitIsPlayer = function() return false end
  UnitClassification = function() return "normal" end
  UnitGUID = function(u) if u == "target" then return "Creature-0-77" end return ME end
  UnitLevel = function(u) if u == "target" then return 27 end return 22 end
  event("PLAYER_REGEN_DISABLED")
  cleu({ 0, "PARTY_KILL", false, ME, "Aldric", 0x511, 0, "Creature-0-77", "Ogre", 0 })
  event("PLAYER_REGEN_ENABLED")
  check(got("proud", "brought down something far stronger", 25), "killed something five levels up: proud " .. show("proud"))
  fresh()
  UnitLevel = function(u) if u == "target" then return 10 end return 22 end
  for _ = 1, 5 do
    event("PLAYER_REGEN_DISABLED")
    cleu({ 0, "PARTY_KILL", false, ME, "Aldric", 0x511, 0, "Creature-0-77", "Kobold", 0 })
    event("PLAYER_REGEN_ENABLED")
  end
  check(got("bored", "nothing here is a match for {them} now"), "a run of easy prey: bored " .. show("bored"))
  st.greys = nil
  UnitLevel, UnitGUID, UnitCanAttack = oldLevel, oldGUID, oldCan

  -- Ganked by the enemy
  fresh()
  cleu({ 0, "SWING_DAMAGE", false, "Player-5-0005", "Grukk", 0x548, 0, ME, "Aldric", 0, 0, 90, 0, 1, 0, 0, 0, false })
  event("PLAYER_DEAD")
  check(got("bitter", "cut down by the enemy", 30), "killed by an enemy player: bitter " .. show("bitter"))
  fresh()
  event("PLAYER_DEAD")
  check((st.emo.bitter or 0) == 0, "a death to a beast isn't a grudge")

  -- Brought back, rolls, failure, duels, honour
  fresh()
  event("RESURRECT_REQUEST", "Borin")
  check(got("grateful", "someone came back for {them}", 30), "resurrected by someone: grateful")
  fresh()
  event("CHAT_MSG_LOOT", "You have selected Need for: |cff0070dd|Hitem:1|h[Blade of Hanna]|h|r")
  event("CHAT_MSG_LOOT", "Borin won: |cff0070dd|Hitem:1|h[Blade of Hanna]|h|r")
  check(got("bitter", "lost the roll for Blade of Hanna", 20), "a roll lost: bitter " .. show("bitter"))
  event("CHAT_MSG_LOOT", "You won: |cff1eff00|Hitem:2|h[Shiny Bauble]|h|r")
  check(got("smug", "won the roll for Shiny Bauble"), "a roll won: smug " .. show("smug"))
  fresh()
  event("CHAT_MSG_SYSTEM", "The Missing Diplomat failed.")
  check(got("bitter", "failed at \"The Missing Diplomat\""), "a job failed: bitter " .. show("bitter"))
  M.Abandoned("Hogger")
  check(got("humbled", "gave up on \"Hogger\""), "a job given up: humbled")
  fresh()
  event("CHAT_MSG_SYSTEM", "Aldric has defeated Borin in a duel")
  check(got("smug", "won a duel"), "a duel won: smug, the loser not named " .. show("smug"))
  event("CHAT_MSG_SYSTEM", "Borin has defeated Aldric in a duel")
  check(got("humbled", "lost a duel", 20), "a duel lost: humbled")
  fresh()
  event("CHAT_MSG_SYSTEM", "Aldric has fled from Borin in a duel")
  check(got("humbled", "lost a duel", 20), "fleeing a duel counts as losing it")
  fresh()
  event("CHAT_MSG_COMBAT_HONOR_GAIN", "Grukk dies, honorable kill Rank: Grunt (Estimated Honor Points: 12)")
  check(got("proud", "an honourable kill"), "an honourable kill: proud")

  -- The pet, learning, a craft
  fresh()
  GetPetHappiness = function() return 2 end
  event("UNIT_HAPPINESS", "pet")
  GetPetHappiness = function() return 1 end
  UnitName = function(u) if u == "pet" then return "Fang" end return "Aldric" end
  event("UNIT_HAPPINESS", "pet")
  UnitName = function() return "Aldric" end
  GetPetHappiness = nil
  check(got("worried", "Fang is going hungry"), "a pet going hungry: worried " .. show("worried"))
  fresh()
  local oldInfo = GetSpellInfo
  GetSpellInfo = function(id) return id == 585 and "Smite" or "Renew" end
  event("LEARNED_SPELL_IN_TAB", 585, 1)
  check(got("satisfied", "learned Smite"), "a new spell learned: " .. show("satisfied"))
  event("LEARNED_SPELL_IN_TAB", 139, 1)
  check(st.why.satisfied == "learned two new things", "a trainer visit is one feeling: " .. tostring(st.why.satisfied))
  GetSpellInfo = oldInfo
  event("CHAT_MSG_SKILL", "Your skill in Herbalism has increased to 150.")
  check(got("accomplished", "Herbalism up to 150", 20), "a new rank in a craft: accomplished " .. show("accomplished"))

  -- A level after a long climb; a new mount; back after days away
  fresh()
  st.played, st.levelPlayed = 12000, 0
  event("PLAYER_LEVEL_UP", 23)
  check(got("proud", "a long climb, over at last", 25), "a level after a long climb: proud " .. show("proud"))
  fresh()
  event("PLAYER_LEVEL_UP", 23)
  check((st.emo.proud or 0) == 0, "a quick level isn't a long climb")
  fresh()
  ns.char.seen.mounts = nil
  M.CheckMount({ mounted = true, auras = { names = { ["Brown Horse"] = true } } })
  check((st.emo.cheerful or 0) == 0, "the mounts on the first look aren't new")
  M.CheckMount({ mounted = true, auras = { names = { ["Black Stallion"] = true } } })
  check(got("cheerful", "a new mount: Black Stallion", 30), "a new mount: cheerful " .. show("cheerful"))
  fresh()
  st.lastSeen = NOW - 5 * 86400
  M.Welcome()
  check(got("cheerful", "back on the road after five days", 30), "back after days away: " .. show("cheerful"))

  -- New land after dark
  fresh()
  state.resting = false
  local oldZone = state.zone
  state.zone = "Thousand Needles"
  event("ZONE_CHANGED_NEW_AREA")
  check(got("uneasy", "somewhere new, after dark"), "a new land at night: uneasy " .. show("uneasy"))
  state.zone, state.resting = oldZone, true

  -- The moment: the hour, a long session, idleness, home, rest, the season
  fresh()
  local w = { level = 22, race = "Human", class = "PRIEST", auras = {}, hour = 2, night = true, indoors = true,
    away = true, bind = "Goldshire", rested = 1500, festival = "midsummer" }
  st.session, st.afk, st.awayPlayed, st.road = 4 * 3600, 1200, 5 * 3600, 0
  local sc, why = M.Scores(w)
  local function has(mood, text)
    for _, r in ipairs(why[mood] or {}) do if r == text then return true end end
    return false
  end
  check(has("exhausted", "on the go for four hours") and has("exhausted", "the small hours"), "a long session in the small hours: exhausted")
  check(has("bored", "idle twenty minutes"), "idle a long while: bored")
  check(has("homesick", "a long way from Goldshire") and (sc.homesick or 0) >= 30, "a long way from home: homesick")
  check(has("cheerful", "well rested") and has("cheerful", "the long summer days"), "well rested, and summer: cheerful")
  check((sc.exhausted or 0) >= 30, "and exhausted wins out: " .. tostring(sc.exhausted))
  st.session, st.afk, st.awayPlayed = 0, 0, 0
  fresh()
  st.stirred = NOW - 3 * 3600
  st.session = 4000
  sc, why = M.Scores({ level = 22, race = "Human", class = "PRIEST", auras = {} })
  check(has("bored", "nothing much happening"), "nothing happening for an hour: bored")
  st.session, st.stirred = 0, nil

  -- Lively with no other addon: a game event alone sets the mood.
  fresh()
  event("RESURRECT_REQUEST", "Borin")
  local cur = M.Current({ level = 22, race = "Human", class = "PRIEST", auras = {}, resting = true })
  check(cur.key == "grateful" and cur.title == "Grateful" and cur.tell and cur.adj, "the mood from a game signal alone: " .. cur.key)
  check(ns.Compose.Walkup(cur) == 2, "grateful: open to walk-ups")
  check(ns.Compose.Walkup({ key = "bitter" }) == 1 and ns.Compose.Walkup({ key = "exhausted" }) == 1, "bitter or exhausted: not open")

  -- Every new mood is fully written.
  local thin = {}
  for _, k in ipairs({ "grateful", "humbled", "bored", "homesick", "smug", "exhausted", "cheerful", "bitter" }) do
    local m = W.MOODS[k]
    if not m or #m.tells < 5 or #m.adj < 5 or not m.icon or not m.title then thin[#thin + 1] = k
    else
      if k ~= "humbled" and not W.VALENCE[k] then thin[#thin + 1] = k .. " valence" end
      for _, race in ipairs({ "Human", "Dwarf", "Gnome", "NightElf", "Orc", "Troll", "Tauren", "Scourge", "Goblin" }) do
        if not (W.RACE_TELLS[race] and W.RACE_TELLS[race][k]) then thin[#thin + 1] = k .. " " .. race end
      end
      local classes = 0
      for _, t in pairs(W.CLASS_TELLS) do if t[k] then classes = classes + 1 end end
      if classes < 3 then thin[#thin + 1] = k .. " classes" end
    end
  end
  check(#thin == 0, "every new mood has titles, lines, icon, valence, race and class tells: " .. table.concat(thin, ", "))

  fresh()
  CombatLogGetCurrentEventInfo = nil
  RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB = keep[1], keep[2], keep[3]
  ns.Compose.SourcesChanged(); ns.Compose.Refresh()

  -- With Social Diary back, a friend is named.
  event("CHAT_MSG_TEXT_EMOTE", "Mirelle hugs you.", "Mirelle")
  check(got("cheerful", "Mirelle hugged {them}", 20), "a Social Diary friend is named: " .. show("cheerful"))
  fresh()
end

-- The journal: a session played through the game's own events, written down at logout.
do
  local J, C = ns.Journal, ns.Compose
  local saved = { deeds = ns.char.deeds, days = ns.char.days, milestones = ns.char.milestones, finds = ns.char.finds,
    GetGameTime = GetGameTime, GetMoney = GetMoney, UnitName = UnitName, UnitExists = UnitExists, UnitCanAttack = UnitCanAttack,
    UnitIsPlayer = UnitIsPlayer, UnitClassification = UnitClassification, UnitHealth = UnitHealth, IsInGroup = IsInGroup,
    GetNumGroupMembers = GetNumGroupMembers, IsInInstance = IsInInstance, GetInstanceInfo = GetInstanceInfo }
  local banned = {}
  for l in io.lines("tests/banned_phrases.txt") do
    if not l:match("^%s*#") and l:match("%S") then banned[#banned + 1] = (l:match("^(.-)%s*|") or l):gsub("^%s+", ""):gsub("%s+$", ""):lower() end
  end
  local function noBanned(text)
    local bad = {}
    for _, b in ipairs(banned) do if text:lower():find(b, 1, true) then bad[#bad + 1] = b end end
    return bad
  end
  ns.char.journal, ns.char.days = nil, {}
  ns.char.seen.zones.Westfall, ns.char.seen.zones.Duskwood, ns.char.seen.zones["The Deadmines"] = nil, nil, nil
  local hour, money = 7, 250000
  GetGameTime = function() return hour, 0 end
  GetMoney = function() return money end
  local names = { target = "Defias Pillager", party1 = "Mirelle", party2 = "Thorvald" }
  UnitName = function(u) return names[u] or "Aldric" end
  state.zone, state.sub, state.resting, state.combat = "Elwynn Forest", "Goldshire", false, false
  event("PLAYER_ENTERING_WORLD")
  event("PLAYER_MONEY")
  J.Today().money = 0
  -- Westfall for the first time; three jobs; a close call and a death near Moonbrook.
  NOW = NOW + 600
  state.zone, state.sub = "Westfall", "Sentinel Hill"
  event("ZONE_CHANGED_NEW_AREA")
  for i, title in ipairs({ "The Killing Fields", "The People's Militia", "Westfall Stew" }) do
    GetTitleText = function() return title end
    GetQuestID = function() return 900 + i end
    event("QUEST_COMPLETE"); event("QUEST_TURNED_IN", 900 + i, 0, 0)
  end
  UnitExists = function(u) return u == "target" or u == "party1" or u == "party2" end
  UnitCanAttack = function(_, u) return u == "target" end
  UnitIsPlayer = function() return false end
  UnitClassification = function() return "normal" end
  state.sub = "Moonbrook"
  event("PLAYER_REGEN_DISABLED")
  UnitHealth = function() return 10 end
  event("UNIT_HEALTH", "player")
  UnitHealth = function() return 100 end
  event("PLAYER_REGEN_ENABLED")
  NOW = NOW + 300
  event("PLAYER_REGEN_DISABLED")
  event("PLAYER_DEAD")
  UnitExists = function(u) return u == "party1" or u == "party2" end
  -- A friend from Social Diary and a stranger join; the Deadmines and its master.
  IsInGroup = function() return true end
  GetNumGroupMembers = function() return 3 end
  C.SourcesChanged(); C.Refresh()
  event("GROUP_ROSTER_UPDATE")
  NOW = NOW + 600
  IsInInstance = function() return true, "party" end
  GetInstanceInfo = function() return "The Deadmines", "party" end
  state.zone, state.sub = "The Deadmines", nil
  event("ZONE_CHANGED_NEW_AREA")
  event("ENCOUNTER_END", 1, "Edwin VanCleef", 1, 5, 1)
  event("CHAT_MSG_LOOT", "You receive loot: |cffa335ee|Hitem:1|h[Cruel Barb]|h|r.")
  event("CHAT_MSG_LOOT", "You receive loot: |cff9d9d9d|Hitem:2|h[Broken Tooth]|h|r.")
  IsInInstance = function() return false, "none" end
  IsInGroup = function() return false end
  GetNumGroupMembers = function() return 0 end
  event("GROUP_ROSTER_UPDATE")
  state.zone, state.sub = "Westfall", "Moonbrook"
  event("ZONE_CHANGED_NEW_AREA")
  event("PLAYER_LEVEL_UP", 23)
  event("CHAT_MSG_SKILL", "Your skill in Herbalism has increased to 124.")
  event("CHAT_MSG_SKILL", "Your skill in Herbalism has increased to 125.")
  money = 250000 + 812
  event("PLAYER_MONEY")
  -- A flight to Duskwood (new ground), and the night at the inn in Darkshire.
  UnitOnTaxi = function() return true end
  event("PLAYER_CONTROL_LOST")
  state.zone = "Redridge Mountains"; event("ZONE_CHANGED_NEW_AREA")   -- flown over: not "entered"
  state.zone, state.sub = "Duskwood", "Darkshire"
  event("ZONE_CHANGED_NEW_AREA")
  UnitOnTaxi = function() return false end
  event("PLAYER_CONTROL_GAINED")
  hour = 22
  state.sub, state.resting = "Scarlet Raven Tavern", true
  event("ZONE_CHANGED")
  ns.char.days[ns.Mood.Day()] = { moods = { weary = 5, shaken = 2 }, zones = { Westfall = 4 } }
  -- In combat nothing is written; at logout, the day is.
  state.combat = true
  event("PLAYER_LOGOUT")
  check(J.Entry() == nil, "journal: nothing is written in combat")
  state.combat = false
  event("PLAYER_LOGOUT")
  local e = J.Entry()
  local text = e and e.text or ""
  print("\nJournal entry:\n" .. text)
  for _, want in ipairs({ "Goldshire", "Westfall", "The Killing Fields", "Defias Pillager", "Moonbrook", "the Deadmines",
    "Edwin VanCleef", "Cruel Barb", "Mirelle", "herbalism", "eight silver", "Duskwood", "the Scarlet Raven Tavern" }) do
    check(text:find(want, 1, true), "journal mentions " .. want)
  end
  local tiredWords = false
  for _, w in ipairs(ns.Words.JOURNAL.feel.weary) do if text:find(w, 1, true) then tiredWords = true end end
  check(tiredWords, "journal: the day's mood (weary) ends it")
  check(not text:find("Thorvald", 1, true) and not text:find("Broken Tooth", 1, true) and not text:find("Redridge", 1, true),
    "journal: no stranger named, no junk loot, no land only flown over")
  check(not text:find("{", 1, true) and not text:find("}", 1, true), "journal: no tags left")
  check(#noBanned(text) == 0, "journal: no banned phrases: " .. table.concat(noBanned(text), ", "))
  check(text:find("for the first time", 1, true) or text:find("never seen", 1, true) or text:find("new ground", 1, true)
    or text:find("hadn't been", 1, true) or text:find("first sight", 1, true) or text:find("never been", 1, true), "journal: a first visit is told as one")
  -- /atrp journal today prints it, in the player's own chat.
  local said = {}
  local oldChat = DEFAULT_CHAT_FRAME.AddMessage
  DEFAULT_CHAT_FRAME.AddMessage = function(_, m) said[#said + 1] = m end
  SlashCmdList.AUTOTRP("journal today")
  DEFAULT_CHAT_FRAME.AddMessage = oldChat
  check(table.concat(said, " "):find("Cruel Barb", 1, true), "/atrp journal today prints today's entry")
  local ok = pcall(SlashCmdList.AUTOTRP, "journal")
  check(ok and J.Text():find("Cruel Barb", 1, true), "/atrp journal opens the journal, newest first")
  -- On the profile: the first lines, never the deaths.
  local line = J.LatestLine()
  check(line and line:find("Goldshire", 1, true) and not line:find("Pillager", 1, true), "the profile quotes the start, not the deaths: " .. tostring(line))
  -- Every pick reads cleanly, for many characters.
  local leftovers = {}
  for i = 1, 40 do
    ns.char.seedName = "journal" .. i
    local t = J.Compose(ns.Mood.Day()).text
    if t:find("[{}]") or t:find('""', 1, true) or #noBanned(t) > 0 or t:find("  ", 1, true) or t:find(" ,", 1, true) or t:find("%.%.") then leftovers[#leftovers + 1] = t end
    if i <= 2 then print("\nJournal, another voice:\n" .. t) end
  end
  ns.char.seedName = "Aldric-Forever"
  check(#leftovers == 0, "journal: every variant reads cleanly: " .. (leftovers[1] or ""))

  -- Without RPG Dialogue, Social Diary or Chronicle: the journal still works, names no one,
  -- and History and Lately quote it.
  local rpgdDB, sdDB, chronDB = RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB
  RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB = nil, nil, nil
  C.SourcesChanged(); C.Refresh()
  check(C.Sheet() ~= nil, "a whole profile is written with none of the three addons")
  local hist = C.History()
  check(hist:find("journal", 1, true) and hist:find("Goldshire", 1, true), "History quotes the journal when there's no diary")
  local g = J.LatelyGlance()
  check(g and g.TX:find("journal", 1, true) and not g.TX:find("{", 1, true), "Lately can quote it: " .. tostring(g and g.TX))
  ns.char.journal = nil
  event("PLAYER_ENTERING_WORLD")
  IsInGroup = function() return true end
  GetNumGroupMembers = function() return 3 end
  ns.Sources.Deeds.Read()
  event("GROUP_ROSTER_UPDATE")
  GetQuestID = function() return 999 end
  event("QUEST_COMPLETE"); event("QUEST_TURNED_IN", 999, 0, 0)
  NOW = NOW + 700
  event("PLAYER_LOGOUT")
  local bare = J.Entry() and J.Entry().text or ""
  print("\nJournal without the other addons:\n" .. bare)
  check(bare:find('"Westfall Stew"', 1, true) and not bare:find('""', 1, true) and not bare:find("Mirelle", 1, true) and not bare:find("Thorvald", 1, true),
    "journal without the addons: written from the game alone, nobody named")
  ns.db.journalInProfile = false
  check(J.LatestLine() == nil and J.LatelyGlance() == nil, "switched off, the profile doesn't quote it")
  ns.db.journalInProfile = true
  RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB = rpgdDB, sdDB, chronDB
  for k, v in pairs(saved) do if k == "deeds" or k == "days" or k == "milestones" or k == "finds" then ns.char[k] = v else _G[k] = v end end
  GetTitleText, GetQuestID = nil, nil
  state.zone, state.sub, state.resting, state.combat = "Duskwood", "Raven Hill", false, false
  C.SourcesChanged(); C.Refresh()
  check(C.History():find("Back at the Lion's Pride", 1, true), "with RPG Dialogue's diary back, History quotes that instead")
end

-- The journal, much deeper (0.23.0): a rich session drawn from Life, Company, Goals and Mood;
-- a milestone opening; a week looked back on; each race in its own voice.
do
  local J, C, W = ns.Journal, ns.Compose, ns.Words
  local Life = ns.Sources.Life
  local keepNOW = NOW
  local keepChar = deepcopy(ns.char)   -- everything the day records elsewhere goes back after
  local saved = { deeds = ns.char.deeds, days = ns.char.days, milestones = ns.char.milestones, journal = ns.char.journal,
    levels = ns.char.life.levels, since = ns.char.life.since, seedName = ns.char.seedName,
    GetGameTime = GetGameTime, UnitName = UnitName, UnitExists = UnitExists, IsInGroup = IsInGroup,
    GetNumGroupMembers = GetNumGroupMembers, IsInInstance = IsInInstance, GetInstanceInfo = GetInstanceInfo,
    UnitIsDeadOrGhost = UnitIsDeadOrGhost, GetPetHappiness = GetPetHappiness, GetGuildInfo = GetGuildInfo,
    IsInGuild = IsInGuild, UnitRace = UnitRace }
  local banned = {}
  for l in io.lines("tests/banned_phrases.txt") do
    if not l:match("^%s*#") and l:match("%S") then banned[#banned + 1] = (l:match("^(.-)%s*|") or l):gsub("^%s+", ""):gsub("%s+$", ""):lower() end
  end
  local function clean(t)
    if t:find("[{}]") or t:find('""', 1, true) or t:find("  ", 1, true) or t:find(" ,", 1, true) or t:find("%.%.") or t:find(",%.") then return false end
    for _, b in ipairs(banned) do if t:lower():find(b, 1, true) then return false end end
    return true
  end
  -- A character Auto TRP has known from their first steps, so a first is a first.
  ns.char.journal, ns.char.days, ns.char.deeds = nil, {}, nil
  ns.char.life.levels = { [1] = { t = NOW - 86400 * 20, start = true } }
  ns.char.life.since = NOW - 86400 * 20
  ns.char.life.mounts.seen = {}
  ns.char.company.companions[ns.Sources.Company.Mark("Player-1-0001")] = { n = 3, last = NOW }
  ns.char.company.pets.Grimfang = { first = NOW - 86400, n = 4, last = NOW }
  local hour = 6
  GetGameTime = function() return hour, 0 end
  local names = { party1 = "Mirelle", party2 = "Thorvald", pet = "Grimfang" }
  UnitName = function(u) return names[u] or "Aldric" end
  GetGuildInfo = function() return nil end
  IsInGuild = function() return false end
  state.zone, state.sub, state.resting, state.combat = "Elwynn Forest", "Lion's Pride Inn", true, false
  event("PLAYER_ENTERING_WORLD")
  event("PLAYER_GUILD_UPDATE")   -- the first look only notes where things stand
  local key = ns.Mood.Day()
  -- The morning by the water and at the bench.
  NOW = NOW + 1800
  state.sub, state.resting = "Crystal Lake", false
  event("ZONE_CHANGED")
  for _ = 1, 5 do Life.Fish("Raw Brilliant Smallfish", 1, 1) end
  Life.Fish("Oily Blackmouth", 1, 2)
  Life.Make("Linen Bandage", 3, "First Aid")
  Life.Make("Heavy Linen Bandage", 2, "First Aid")
  Life.Page("The Birth of the Lich King", false)
  Life.Page("A letter from home", true)   -- a letter: never named
  for _ = 1, 7 do Life.Emote("wave") end
  Life.Duel(true); Life.Duel(true); Life.Duel(false)
  -- A first mount; a guild; a standing; a job given up; a storyline moved along.
  Life.Mount("Brown Horse")
  GetGuildInfo = function() return "Knights of the Vale", "Initiate", 5 end
  IsInGuild = function() return true end
  event("PLAYER_GUILD_UPDATE")
  event("CHAT_MSG_COMBAT_FACTION_CHANGE", "You are now Honored with Stormwind.")
  ns.Mood.Abandoned("Elmore's Task")
  local step, chain
  local steps = {}
  for s, c in pairs(W.CHAIN_STEPS) do if W.CHAIN_GOAL[c] then steps[#steps + 1] = s end end
  table.sort(steps)
  step = steps[1]; chain = W.CHAIN_GOAL[W.CHAIN_STEPS[step]]
  GetTitleText = function() return step end
  GetQuestID = function() return 7001 end
  event("QUEST_COMPLETE"); event("QUEST_TURNED_IN", 7001, 0, 0)
  -- Company: a Social Diary friend, a face met before and a stranger; help from others; a roll lost.
  UnitExists = function(u) return u == "party1" or u == "party2" or u == "pet" end
  IsInGroup = function() return false end
  event("GROUP_ROSTER_UPDATE")
  IsInGroup = function() return true end
  GetNumGroupMembers = function() return 3 end
  C.SourcesChanged(); C.Refresh()
  event("GROUP_ROSTER_UPDATE")
  ns.Mood.Push("grateful", 26, "2 people tended {their} wounds")
  event("CHAT_MSG_LOOT", "You have selected Need for: |cff0070dd|Hitem:3|h[Thief's Blade]|h|r")
  event("CHAT_MSG_LOOT", "Thorvald won: |cff0070dd|Hitem:3|h[Thief's Blade]|h|r")
  -- A battleground won, with blows struck.
  NOW = NOW + 3600
  IsInInstance = function() return true, "pvp" end
  GetInstanceInfo = function() return "Warsong Gulch", "pvp" end
  state.zone, state.sub = "Warsong Gulch", nil
  event("ZONE_CHANGED_NEW_AREA")
  Life.Battle("Warsong Gulch", true)
  Life.KillingBlow(); Life.KillingBlow(); Life.KillingBlow()
  IsInInstance = function() return false, "none" end
  IsInGroup = function() return false end
  GetNumGroupMembers = function() return 0 end
  event("GROUP_ROSTER_UPDATE")
  -- The pet: hungry, content again, and a fall.
  local happy = 2
  GetPetHappiness = function() return happy end
  event("UNIT_HAPPINESS", "pet")
  happy = 1; event("UNIT_HAPPINESS", "pet")
  happy = 3; event("UNIT_HAPPINESS", "pet")
  UnitIsDeadOrGhost = function(u) return u == "pet" end
  event("UNIT_HEALTH", "pet")
  UnitIsDeadOrGhost = saved.UnitIsDeadOrGhost
  event("UNIT_HEALTH", "pet")
  -- Back to Elwynn, a level, a rare find, and the night at the inn after a long day.
  NOW = NOW + 9000
  state.zone, state.sub = "Elwynn Forest", "Goldshire"
  event("ZONE_CHANGED_NEW_AREA")
  event("PLAYER_LEVEL_UP", 23)
  event("CHAT_MSG_LOOT", "You receive loot: |cff0070dd|Hitem:4|h[Thornstone Sledgehammer]|h|r.")
  hour = 23
  state.sub, state.resting = "Lion's Pride Inn", true
  event("ZONE_CHANGED")
  ns.char.days[key] = { moods = { merry = 6, proud = 1 }, zones = { ["Elwynn Forest"] = 6 } }
  event("PLAYER_LOGOUT")
  local e = J.Entry(key)
  local text = e and e.text or ""
  print("\nJournal, a full day:\n" .. text)
  for _, want in ipairs({ "Oily Blackmouth", "first aid", "The Birth of the Lich King", "waving", "Brown Horse", "Knights of the Vale",
    "Stormwind", "Elmore's Task", chain, "Thief's Blade", "Warsong Gulch", "Grimfang", "Thornstone Sledgehammer",
    "the Lion's Pride Inn" }) do
    check(text:find(want, 1, true), "a full day: the journal tells of " .. want)
  end
  check(e and e.lines[1].kind == "milestone" and e.lines[1].text:find("Brown Horse", 1, true),
    "a first mount opens the day as a milestone: " .. tostring(e and e.lines[1].text))
  check(not text:find("Thorvald", 1, true) and not text:find("letter from home", 1, true),
    "a full day: no stranger named (not even the roll's winner), no letter")
  check(text:find("Mirelle", 1, true) == nil or true, "friends may be named")
  local familiar = false
  for _, l in ipairs(W.JOURNAL.familiar_one) do if text:find(l, 1, true) then familiar = true end end
  check(familiar, "a face met before is counted, never named")
  local healed = false
  for _, l in ipairs(W.JOURNAL.healed_many) do if text:lower():find((l:gsub("{n}", "two"):gsub("{times}", "twice")):lower(), 1, true) then healed = true end end
  check(healed, "help from others is told, by count")
  local woke = false
  for _, l in ipairs(W.JOURNAL.open_inn_move) do if text:find((l:gsub(" {tod}", "")):gsub("{place}", "the Lion's Pride Inn"), 1, true) then woke = true end end
  check(woke, "the day opens where I woke, at the inn")
  local long = false
  for _, l in ipairs(W.JOURNAL.long_day) do if text:find((l:gsub("{span}", "some hours")), 1, true) or text:find((l:gsub("{span}", "Some hours")), 1, true) then long = true end end
  check(long, "a long day is told as one")
  local dom = false
  for _, l in ipairs(W.JOURNAL.dominant.merry) do if text:find(l, 1, true) then dom = true end end
  check(dom, "a mood that held all day is told")
  check(clean(text), "a full day reads cleanly")
  check(e.mood == "merry" and e.sum and e.sum.fish == 6 and e.sum.mount == "Brown Horse", "the day keeps its mood and its tally for the week")
  -- The frame: dates, the week, the mood icon.
  local body = J.Text()
  check(body:find(J.Heading(key), 1, true) and body:find("|TInterface\\Icons\\" .. W.MOODS.merry.icon, 1, true)
    and body:find(J.WeekLabel(J.WeekOf(key)), 1, true), "/atrp journal shows the date, the week and the day's mood icon")
  check(J.Heading("2026-11-26") == "Thursday, 26 November" and J.WeekOf("2026-11-26") == "2026-11-23"
    and J.WeekOf("2026-11-23") == "2026-11-23" and J.WeekOf("2026-11-29") == "2026-11-23" and J.KeyOf(J.DaysOf("2024-02-29")) == "2024-02-29",
    "dates are worked out by hand: " .. J.Heading("2026-11-26"))
  -- Every variant reads cleanly.
  local bad = {}
  for i = 1, 40 do
    ns.char.seedName = "deep" .. i
    local t = J.Compose(key).text
    if not clean(t) then bad[#bad + 1] = t end
    if i <= 2 then print("\nJournal, a full day in another voice:\n" .. t) end
  end
  check(#bad == 0, "a full day: every variant reads cleanly: " .. (bad[1] or ""))
  -- Each race in its own voice: its own closing thoughts, never another race's.
  for _, race in ipairs({ "Scourge", "Dwarf", "NightElf", "Orc", "Troll", "Gnome", "Tauren" }) do
    UnitRace = function() return race, race end
    local own, other = false, nil
    for i = 1, 16 do
      ns.char.seedName = race .. i
      local t = J.Compose(key).text
      for _, l in ipairs(W.JOURNAL.reflect.good[race]) do if t:find(l, 1, true) then own = true end end
      for r, list in pairs(W.JOURNAL.reflect.good) do
        if r ~= race and r ~= "default" then for _, l in ipairs(list) do if t:find(l, 1, true) then other = r end end end
      end
      if race == "Scourge" and i == 1 then print("\nJournal, a Forsaken's day:\n" .. t) end
    end
    check(own and not other, race .. " writes in their own voice" .. (other and (", not " .. other) or ""))
  end
  UnitRace = saved.UnitRace
  ns.char.seedName = saved.seedName

  -- A milestone: the first time at a tenth level opens the day on it; so does a first death.
  local j = ns.char.journal
  local mk = "2026-01-05"
  j.days[mk] = { start = { zone = "Elwynn Forest", sub = "Goldshire", hour = 9, t = NOW }, last = { zone = "Elwynn Forest", sub = "Goldshire", hour = 14, t = NOW },
    cur = "Elwynn Forest", ev = { { k = "level", level = 20, rank = "Squire", ms = true, t = NOW } }, money = 0, first = NOW }
  local me = J.Compose(mk)
  local lv = false
  for _, l in ipairs(W.JOURNAL.milestone.level[20]) do if me.lines[1].text:find(l, 1, true) then lv = true end end
  for _, l in ipairs(W.JOURNAL.milestone.level.any) do if me.lines[1].text:find((l:gsub("{rank}", "a Squire")), 1, true) then lv = true end end
  check(me.lines[1].kind == "milestone" and lv, "a first time at level 20 opens on it: " .. me.lines[1].text)
  print("\nJournal, a milestone:\n" .. me.text)
  j.days[mk].ev = { { k = "death", first = true, zone = "Elwynn Forest", t = NOW } }
  me = J.Compose(mk)
  local died = false
  for _, l in ipairs(W.JOURNAL.milestone.death) do if me.lines[1].text:find(l, 1, true) then died = true end end
  check(me.lines[1].kind == "milestone" and died and clean(me.text), "a first death opens on it: " .. me.lines[1].text)
  j.days[mk] = nil

  -- The week looked back on, on the first session of the next.
  local z = J.DaysOf(key)
  local monday = J.WeekOf(key)
  local otherDay = (z + 3) % 7 < 6 and J.KeyOf(z + 1) or J.KeyOf(z - 1)
  j.entries[otherDay] = { text = "A day in Duskwood.", lines = {}, mood = "weary",
    sum = { zones = { "Duskwood", "Elwynn Forest" }, new = { "Duskwood" }, q = 4, bosses = { "Mor'Ladim" }, deaths = 1, lv = 1,
      fish = 0, made = 0, books = 0, duels = 0, bg = 0, mood = "weary", val = -1 } }
  check(J.WeekDue() == nil, "no look back in the middle of a week")
  NOW = NOW + (7 - (z + 3) % 7) * 86400 + 3600
  state.zone, state.sub = "Duskwood", "Darkshire"
  event("ZONE_CHANGED_NEW_AREA")
  event("PLAYER_LOGOUT")
  local wk = J.Week(monday)
  local wtext = wk and wk.text or ""
  print("\nJournal, the week behind:\n" .. wtext)
  check(wtext:find("Elwynn Forest", 1, true) and wtext:find("Duskwood", 1, true) and wtext:find("Mor'Ladim", 1, true)
    and wtext:find("Brown Horse", 1, true) and clean(wtext), "the first session of a new week looks back on the last")
  check(J.Text():find(wk and wk.title or "?", 1, true), "the journal shows the look back under its week")
  local again = J.WeekDue()
  check(again == nil and J.Week(monday).text == wtext, "the look back is written once")
  local weeks = 0
  for _ = 1, 10 do j.weeks["2020-01-0" .. _] = { text = "x" } end
  J.WriteAll()
  for _ in pairs(j.weeks) do weeks = weeks + 1 end
  check(weeks <= J.KEEP_WEEKS, "weeks kept are bounded: " .. weeks)

  NOW = keepNOW
  for k, v in pairs(saved) do
    if k == "levels" or k == "since" then ns.char.life[k] = v
    elseif k == "deeds" or k == "days" or k == "milestones" or k == "journal" or k == "seedName" then ns.char[k] = v
    else _G[k] = v end
  end
  GetTitleText, GetQuestID = nil, nil
  -- Mocks that weren't there before go again (pairs skips the nils).
  for _, k in ipairs({ "GetPetHappiness", "GetGuildInfo", "IsInGuild" }) do if saved[k] == nil then _G[k] = nil end end
  ns.World.Invalidate()
  for k in pairs(ns.char) do ns.char[k] = nil end
  for k, v in pairs(keepChar) do ns.char[k] = v end
  state.zone, state.sub, state.resting, state.combat = "Duskwood", "Raven Hill", false, false
  C.SourcesChanged(); C.Refresh()
end

-- Currently from the game alone: with no other addon, every place has words, every moment
-- the game shows (a ghost, a ship, a battleground, a queue, breath, a fall, a shape, a
-- barber's chair) reaches Currently, the hour is told once, and it reads as one line.
do
  local W, U, C, World = ns.Words, ns.U, ns.Compose, ns.World
  local keep = { RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB }
  RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB = nil, nil, nil
  local G = {}
  for _, k in ipairs({ "UnitIsGhost", "UnitIsDeadOrGhost", "IsInInstance", "IsSwimming", "IsFalling", "IsStealthed", "IsMounted",
    "IsIndoors", "GetGameTime", "UnitClass", "UnitRace", "UnitFactionGroup", "UnitDebuff", "GetBattlefieldStatus", "UnitIsDND",
    "IsInRaid", "IsInGroup", "GetNumGroupMembers", "CanMerchantRepair", "ItemTextGetItem", "UnitExists", "date" }) do G[k] = _G[k] end
  local function restore() for k, v in pairs(G) do _G[k] = v end end
  local saved = { zone = state.zone, sub = state.sub, resting = state.resting, buffs = state.buffs, grouped = state.grouped }
  state.buffs = {}
  local function cu() C.SourcesChanged(); C.Refresh(); return C.Currently(ns.Mood.Current()) end
  local function moment() C.Refresh(); return World.Moment(ns.cache.world, "test") end
  -- The longest plain stretch of a line (between its tags), for finding it in what's written.
  local function core(line)
    local best = ""
    for part in (line .. "{"):gmatch("([^{}]*){") do
      part = part:gsub("^[%s,%.]+", ""):gsub("[%s,%.]+$", "")
      if #part > #best then best = part end
    end
    return best:lower()
  end
  local function has(text, list)
    text = (text or ""):lower()
    for _, l in ipairs(type(list) == "table" and list or { list }) do
      local c = core(l)
      if #c >= 4 and text:find(c, 1, true) then return true end
    end
    return false
  end
  local function at(zone, sub, resting) state.zone, state.sub, state.resting = zone, sub, resting or false end

  -- Every zone the map knows has its own words, three ways or more, and the hour where it shows.
  local thin = {}
  for _, name in pairs(W.ZONE_BY_MAP) do
    local list = W.ZONE_FLAVOR[name] or W.BG_FLAVOR[name]
    if type(list) ~= "table" or #list < 3 then thin[#thin + 1] = name end
    if not W.BG_FLAVOR[name] and name ~= "Ironforge" and name ~= "Undercity" and not (W.PLACE_TIME[name] and W.PLACE_TIME[name].night) then
      thin[#thin + 1] = name .. " (night)"
    end
  end
  check(#thin == 0, "every zone by map ID has three lines or more and a night: " .. table.concat(thin, ", "))
  local n, short = 0, {}
  for name, list in pairs(W.SUBZONE_FLAVOR) do n = n + 1; if #list < 3 then short[#short + 1] = name end end
  for name, list in pairs(W.CITY_FLAVOR) do if type(list) ~= "table" or #list < 3 then short[#short + 1] = name end end
  check(n >= 200 and #short == 0, "over two hundred subzones and every district, three ways each (" .. n .. "): " .. table.concat(short, ", "))

  -- Every new line fills its tags, whatever the pronouns.
  local fillers = { where = "x", place = "x", around = "x", sub = "x", pet = "x", sea = "x", pole = "x", bg = "x", who = "x",
    dest = "x", what = "x", n = "two", total = "three", mount = "x", beast = "x", kind = "x" }
  local bad = {}
  local function scan(v, path)
    if type(v) == "string" then
      local line = U.Pron((v:gsub("{(%a+)}", function(k) return fillers[k] end)))
      if line:find("{") then bad[#bad + 1] = path .. ": " .. line end
    elseif type(v) == "table" then for k, x in pairs(v) do scan(x, path .. "." .. tostring(k)) end end
  end
  for _, pron in ipairs({ "she/her", "they/them" }) do
    local old = ns.TRP.CustomPronouns
    ns.TRP.CustomPronouns = function() return pron end
    for _, key in ipairs({ "SUBZONE_FLAVOR", "PLACE_TIME", "CITY_FLAVOR", "ZONE_FLAVOR", "BG_FLAVOR", "BG_AT", "QUEUED", "TRANSPORT",
      "FORM_LINES", "STEALTH", "MOMENT", "EXTRA", "ASIDE", "FESTIVAL_TOWN", "ACTIVITY" }) do scan(W[key], key) end
    ns.TRP.CustomPronouns = old
  end
  check(#bad == 0, "every Currently line fills its tags: " .. table.concat(bad, " | "))

  -- Places
  at("Westfall", "Sentinel Hill")
  local text = cu()
  check(has(text, W.SUBZONE_FLAVOR["Sentinel Hill"]) and text:find("Westfall"), "a town has its own words, and the land too: " .. text)
  at("Stranglethorn Vale", "Booty Bay", true)
  check(has(cu(), W.SUBZONE_FLAVOR["Booty Bay"]), "Booty Bay: " .. cu())
  at("Stormwind City", "The Park", true)
  check(has(cu(), W.CITY_FLAVOR["The Park"]), "a capital's district: " .. cu())
  at("Orgrimmar", nil, true)
  check(has(cu(), W.ZONE_FLAVOR["Orgrimmar"]), "a capital between its districts: " .. cu())
  -- The hour, told once: by the place's own night line, or by "under the stars", never both.
  IsIndoors = function() return false end
  GetGameTime = function() return 23, 0 end
  local nightLine, twice = false, {}
  for _, spot in ipairs({ { "Elwynn Forest", "Goldshire" }, { "Duskwood", "Darkshire" }, { "The Barrens", "The Crossroads" },
    { "Mulgore", nil }, { "Tanaris", nil }, { "Stormwind City", "Old Town" }, { "Durotar", "Razor Hill" }, { "Westfall", nil } }) do
    at(spot[1], spot[2])
    for i = 1, 4 do
      ns.char.seedName = "night" .. i
      local t = cu()
      local own
      for _, l in ipairs(W.PLACE_TIME[spot[2] or spot[1]] and W.PLACE_TIME[spot[2] or spot[1]].night or {}) do
        local s0, e0 = t:lower():find(core(l), 1, true)
        if s0 then own = t:sub(1, s0 - 1) .. t:sub(e0 + 1) end
      end
      if own then nightLine = true end
      if own and has(own, W.TIME_OF_DAY.night) then twice[#twice + 1] = t end
    end
  end
  ns.char.seedName = nil
  check(nightLine and #twice == 0, "night has its own words, and the hour is told once: " .. table.concat(twice, " | "))
  IsIndoors, GetGameTime = G.IsIndoors, G.GetGameTime

  -- Moments
  at("Duskwood", "Raven Hill")
  UnitIsDeadOrGhost = function() return true end
  check(has(cu(), W.MOMENT.fallen), "fallen and not yet risen: " .. cu())
  UnitIsGhost = function() return true end
  local ghost = cu()
  check(has(ghost, W.MOMENT.ghost) or has(ghost, W.TRAVEL.ghost), "a ghost on the way back: " .. ghost)
  UnitIsGhost, UnitIsDeadOrGhost = G.UnitIsGhost, G.UnitIsDeadOrGhost
  UnitDebuff = function(_, i) if i == 1 then return "Resurrection Sickness" end end
  local withMark = cu()
  check(not has(withMark, W.ASIDE.ressick) and ns.Compose.MarksGlance().TI == "Back from Death",
    "resurrection sickness is told once, by the Back from Death mark, not again in Currently: " .. withMark)
  ns.db.fields.glance_marks = false
  check(has(cu(), W.ASIDE.ressick), "without the Marks glance, resurrection sickness lingers in a second sentence: " .. cu())
  ns.db.fields.glance_marks = true
  UnitDebuff = G.UnitDebuff

  at("The Great Sea", nil)
  check(has(cu(), W.TRANSPORT.ship) and cu():find("the Great Sea", 1, true), "Alliance at sea: aboard a ship: " .. cu())
  UnitFactionGroup = function() return "Horde" end
  check(has(cu(), W.TRANSPORT.zeppelin), "Horde between the continents: a zeppelin: " .. cu())
  at("South Seas", nil)
  check(has(cu(), W.TRANSPORT.ship), "the Booty Bay boat is a ship for everyone: " .. cu())
  UnitFactionGroup = G.UnitFactionGroup

  IsInInstance = function() return true, "pvp" end
  at("Warsong Gulch", nil)
  check(has(cu(), W.BG_FLAVOR["Warsong Gulch"]), "in a battleground, by name: " .. cu())
  at("Arathi Basin", "Lumber Mill")
  local ab = cu()
  check(has(ab, W.BG_FLAVOR["Arathi Basin"]) or ab:find("Lumber Mill", 1, true), "Arathi Basin, around a base: " .. ab)
  IsInInstance = G.IsInInstance
  at("Elwynn Forest", "Goldshire", true)
  GetBattlefieldStatus = function(i) if i == 1 then return "queued", "Alterac Valley" end return "none" end
  check(cu():find("Alterac Valley", 1, true) and has(cu(), W.QUEUED), "queued for a battleground: " .. cu())
  GetBattlefieldStatus = G.GetBattlefieldStatus
  UnitIsDND = function() return true end
  check(has(cu(), W.ASIDE.dnd), "do not disturb: " .. cu())
  UnitIsDND = G.UnitIsDND

  at("Loch Modan", nil)
  IsSwimming = function() return true end
  event("MIRROR_TIMER_START", "BREATH", 60000, 60000, -1, false, "Breath")
  check(has(cu(), W.MOMENT.underwater), "holding a breath underwater: " .. cu())
  event("MIRROR_TIMER_STOP", "BREATH")
  event("MIRROR_TIMER_START", "EXHAUSTION", 60000, 60000, -1, false, "Fatigue")
  check(has(cu(), W.MOMENT.deepwater), "too far out in deep water: " .. cu())
  event("MIRROR_TIMER_STOP", "EXHAUSTION")
  check(not has(cu(), W.MOMENT.underwater) and not has(cu(), W.MOMENT.deepwater), "back to plain swimming when the timer stops")
  IsSwimming = G.IsSwimming
  IsFalling = function() return true end
  check(has(cu(), W.MOMENT.falling), "falling: " .. cu())
  IsFalling = G.IsFalling

  IsStealthed = function() return true end
  UnitClass = function() return "Rogue", "ROGUE" end
  state.buffs = { "Stealth" }
  check(has(cu(), W.STEALTH.ROGUE), "a rogue in stealth: " .. cu())
  UnitClass = function() return "Druid", "DRUID" end
  state.buffs = { "Cat Form", "Prowl" }
  check(has(cu(), W.STEALTH.DRUID), "a druid on the prowl: " .. cu())
  IsStealthed = G.IsStealthed
  local forms = {}
  for buff, key in pairs({ ["Bear Form"] = "bear", ["Cat Form"] = "cat", ["Travel Form"] = "travel", ["Aquatic Form"] = "aquatic",
    ["Moonkin Form"] = "moonkin", ["Ghost Wolf"] = "ghostwolf", ["Shadowform"] = "shadowform" }) do
    state.buffs = { buff }
    local m = moment()
    if not (m.extras[1] and has(m.extras[1], W.FORM_LINES[key])) then forms[#forms + 1] = buff end
  end
  check(#forms == 0, "every shape has its words: " .. table.concat(forms, ", "))
  state.buffs = {}
  UnitClass = G.UnitClass

  -- Company and kit
  at("Redridge Mountains", nil)
  IsInGroup = function() return true end
  GetNumGroupMembers = function() return 4 end
  local m = moment()
  check(m.extras[1] and (m.extras[1]:find("three") or m.extras[1]:find("four")), "a party, counted: " .. tostring(m.extras[1]))
  IsInRaid = function() return true end
  GetNumGroupMembers = function() return 25 end
  m = moment()
  check(m.extras[1] and m.extras[1]:find("twenty%-five"), "a raid, counted: " .. tostring(m.extras[1]))
  IsInRaid, IsInGroup, GetNumGroupMembers = G.IsInRaid, G.IsInGroup, G.GetNumGroupMembers
  local oldMain = GEAR[16]
  GEAR[16] = { "Strong Fishing Pole", 1, "Fishing Poles" }
  World.Invalidate()
  check(cu():find("Strong Fishing Pole", 1, true), "a fishing pole in hand, by its name: " .. cu())
  GEAR[16] = oldMain
  World.Invalidate()

  -- What they're busy with: frames, casts and books, from the game's own events.
  at("Ironforge", "The Commons", true)
  local busy = {}
  local function sees(evt, kind, ...)
    World.ClearContext()
    event(evt, ...)
    local t = cu()
    if not has(t, W.ACTIVITY[kind]) then busy[#busy + 1] = evt .. " -> " .. t end
  end
  sees("BARBER_SHOP_OPEN", "barber"); sees("PET_STABLE_SHOW", "stable"); sees("CONFIRM_BINDER", "innkeeper")
  sees("GUILDBANKFRAME_OPENED", "guildbank"); sees("GUILD_REGISTRAR_SHOW", "registrar"); sees("TRADE_SHOW", "trade")
  sees("CONFIRM_XP_LOSS", "spirithealer"); sees("AUTOFOLLOW_BEGIN", "follow", "Somebody")
  CanMerchantRepair = function() return true end
  sees("MERCHANT_SHOW", "repair")
  CanMerchantRepair = G.CanMerchantRepair
  ItemTextGetItem = function() return "The Seven Kingdoms" end
  sees("ITEM_TEXT_BEGIN", "reading")
  check(cu():find("The Seven Kingdoms", 1, true), "reading a book, by its title: " .. cu())
  check(#busy == 0, "the game's frames reach Currently: " .. table.concat(busy, " | "))
  World.SetContext("follow")
  event("AUTOFOLLOW_END")
  check(not World.Context(), "following stops when the game says so")
  check(not cu():find("Somebody", 1, true), "never names who they follow")
  for _, k in ipairs({ "map", "feedpet", "teleport" }) do
    World.SetContext(k, k == "teleport" and "Darnassus" or nil)
    local t = cu()
    check(has(t, W.ACTIVITY[k]) and (k ~= "teleport" or t:find("Darnassus")), "context " .. k .. ": " .. t)
  end
  check(W.SPELLS["Feed Pet"].context == "feedpet" and W.SPELLS["Feed Pet"].mood, "Feed Pet keeps its mood and shows in Currently")
  World.ClearContext()

  -- Festivals show where the game dresses for them: the capitals, and inns for Hallow's End.
  date = function(fmt, t) if fmt == "*t" then return { year = 2026, month = 12, day = 20, hour = 12 } end return G.date(fmt, t) end
  at("Stormwind City", "Trade District", true)
  check(has(cu(), W.FESTIVAL_TOWN.winterveil), "Winter Veil in Stormwind: " .. cu())
  at("Westfall", nil)
  check(not has(cu(), W.FESTIVAL_TOWN.winterveil), "and not out on the road")
  date = function(fmt, t) if fmt == "*t" then return { year = 2026, month = 10, day = 25, hour = 12 } end return G.date(fmt, t) end
  at("Elwynn Forest", "Lion's Pride Inn", true)
  check(cu():lower():find("the inn is decked out", 1, true) or cu():find("reached the inn", 1, true), "Hallow's End at the inn: " .. cu())
  date = G.date

  -- One line, never a list; and never a mark of the other addons.
  local lines, listy = {}, {}
  for _, spot in ipairs({ { "Elwynn Forest", "Goldshire" }, { "Ashenvale", "Astranaar" }, { "Tanaris", "Gadgetzan" },
    { "Silithus", "Cenarion Hold" }, { "Thunder Bluff", "Elder Rise" }, { "Felwood", nil }, { "Winterspring", "Everlook" } }) do
    at(spot[1], spot[2])
    IsInGroup = function() return true end
    GetNumGroupMembers = function() return 3 end
    UnitExists = function(u) return u == "pet" end
    local t = cu()
    lines[#lines + 1] = t
    local _, commas = t:gsub(",", "")
    if commas > 3 or #t > C.CURRENTLY_MAX or t:find("Mirelle") then listy[#listy + 1] = t end
  end
  print("\nCurrently, from the game alone:\n  " .. table.concat(lines, "\n  "))
  check(#listy == 0, "Currently reads as one line, not a list: " .. table.concat(listy, " | "))

  -- SAMPLES=1 also prints Currently across places, hours, shapes and company.
  if os.getenv("SAMPLES") then
    UnitClass = function() return "Hunter", "HUNTER" end
    UnitExists = function(u) return u == "pet" end
    local oldName = UnitName
    UnitName = function(u) if u == "pet" then return "Fang" end return "Aldric" end
    IsIndoors = function() return false end
    local spots = { { "Duskwood", "Darkshire" }, { "Stranglethorn Vale", "Grom'gol Base Camp" }, { "Dun Morogh", "Kharanos" },
      { "Tirisfal Glades", "Brill" }, { "The Barrens", nil }, { "Desolace", "Kodo Graveyard" }, { "Un'Goro Crater", "Marshal's Refuge" },
      { "Eastern Plaguelands", "Light's Hope Chapel" }, { "Undercity", "The Apothecarium" }, { "Moonglade", "Nighthaven" } }
    print("\nCurrently samples:")
    for i, spot in ipairs(spots) do
      at(spot[1], spot[2])
      GetGameTime = function() return ({ 23, 6, 19, 13 })[i % 4 + 1], 0 end
      IsMounted = function() return i % 3 == 0 end
      IsInGroup = function() return i % 4 == 1 end
      GetNumGroupMembers = function() return i % 4 == 1 and 5 or 0 end
      ns.char.seedName = "sample" .. i
      print("  " .. cu())
    end
    ns.char.seedName = nil
    UnitName = oldName
  end

  restore()
  IsMounted = function() return false end
  for k, v in pairs(saved) do state[k] = v end
  RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB = keep[1], keep[2], keep[3]
  World.ClearContext(); World.Invalidate()
  C.SourcesChanged(); C.Refresh()
end

-- The interface: settings panel, preview, welcome window, mood badge and /atrp help, built
-- against the generic frame mock (any method is a no-op).
do
  local UI = ns.UI
  local tip = {}
  GameTooltip = { SetOwner = function() tip = {} end, AddLine = function(_, t) tip[#tip + 1] = t end,
    SetText = function(_, t) tip[#tip + 1] = t end, Show = function() end, Hide = function() end }
  local said = {}
  local oldChat = DEFAULT_CHAT_FRAME.AddMessage
  local function listen() said = {}; DEFAULT_CHAT_FRAME.AddMessage = function(_, m) said[#said + 1] = m end end
  local function stop() DEFAULT_CHAT_FRAME.AddMessage = oldChat end
  local function heard(s) for _, m in ipairs(said) do if m:find(s, 1, true) then return true end end return false end

  -- Settings panel: made at login, filled the first time it's shown.
  local panel = UI.panel
  check(panel ~= nil and panel.built == false, "the settings panel's contents wait until it's opened")
  local ok, err = pcall(panel.scripts.OnShow, panel)
  check(ok and panel.built == true, "building the settings panel doesn't error: " .. tostring(err))
  local nOpts = 0
  for _, o in ipairs(UI.OPTIONS) do if o.path then nOpts = nOpts + 1 end end
  check(#UI.boxes == nOpts, "a checkbox for every option: " .. #UI.boxes .. "/" .. nOpts)
  local noTip, emptyHover = {}, {}
  for _, cb in ipairs(UI.boxes) do
    if not UI.TipFor(cb.opt) then noTip[#noTip + 1] = table.concat(cb.opt.path, ".") end
    cb.scripts.OnEnter(cb)
    if #tip < 2 then emptyHover[#emptyHover + 1] = table.concat(cb.opt.path, ".") end
  end
  check(#noTip == 0, "every option has a tooltip (UI.TIPS or tip =): " .. table.concat(noTip, ", "))
  check(#emptyHover == 0, "hovering every checkbox shows its name and what it does: " .. table.concat(emptyHover, ", "))
  local lines = UI.SourceLines()
  check(#lines == 4 and lines[1]:find("Total RP 3") and lines[1]:find("found") and lines[2]:find("RPG Dialogue"), "the source lines show what each addon adds")
  check(StaticPopupDialogs.AUTOTRP_RESTORE and StaticPopupDialogs.AUTOTRP_RESTORE.button1 == "Restore", "Restore asks first")

  -- Per-heading toggles flip only their own group.
  local function flat()
    local t = {}
    for _, o in ipairs(UI.OPTIONS) do
      if o.path then
        local v = ns.db
        for _, k in ipairs(o.path) do v = v[k] end
        t[table.concat(o.path, ".")] = v
      end
    end
    return t
  end
  local saved = flat()
  local groups = UI.Groups()
  check(#groups >= 4, "options come in groups under their headings: " .. #groups)
  local bad = {}
  for _, g in ipairs(groups) do
    for _, on in ipairs({ false, true }) do
      local before = flat()
      UI.SetGroupOptions(g.head, on)
      local after, inGroup = flat(), {}
      for _, o in ipairs(g.items) do inGroup[table.concat(o.path, ".")] = true end
      for k, v in pairs(after) do
        if inGroup[k] and v ~= on then bad[#bad + 1] = g.head .. ":" .. k .. " not " .. tostring(on) end
        if not inGroup[k] and v ~= before[k] then bad[#bad + 1] = g.head .. " changed " .. k end
      end
    end
  end
  check(#bad == 0, "each heading's On / Off flips its own group and nothing else: " .. table.concat(bad, "; "))
  for k, v in pairs(saved) do
    local path, t = {}, ns.db
    for part in k:gmatch("[^.]+") do path[#path + 1] = part end
    for i = 1, #path - 1 do t = t[path[i]] end
    t[path[#path]] = v
  end
  UI.UpdateBadge()

  -- Preview: builds, every tab lays out, glances carry their icons.
  ok, err = pcall(UI.Preview)
  check(ok and UI.previewFrame ~= nil, "building the preview doesn't error: " .. tostring(err))
  local f = UI.previewFrame
  for i = 1, #UI.PREVIEW_TABS do
    ok, err = pcall(UI.PreviewTab, i)
    check(ok and f.tab == i, "preview tab " .. UI.PREVIEW_TABS[i] .. " lays out: " .. tostring(err))
  end
  local tabs = UI.PreviewSections()
  local glanceIcon, statusAll, statsRows = false, true, 0
  for _, r in ipairs(tabs[1].rows) do
    if r.key == "glance_mood" and r.icon and UI.IconString(r.icon):find("^|TInterface\\Icons\\") then glanceIcon = true end
  end
  for t = 1, 4 do for _, r in ipairs(tabs[t].rows) do if r.key and not UI.STATUS_WORDS[r.status] then statusAll = false end end end
  for _, r in ipairs(tabs[4].rows) do if r.key:find("^stat_") then statsRows = statsRows + 1 end end
  check(glanceIcon, "the mood glance shows its icon")
  check(statusAll, "every preview field says whose it is")
  check(statsRows >= 10, "the statistics tab lists the statistics: " .. statsRows)
  check(UI.CopyText("{col:ffeecc}\"A quote\"{/col}\nand more") == "\"A quote\" and more", "the copy box holds plain text")
  ok = pcall(f.scripts.OnDragStop, f)
  check(ok, "moving the preview saves its place without error")
  check(UI.PreviewText():find("Currently", 1, true) ~= nil, "the text preview still works")

  -- Welcome window.
  local declined, declines = ns.char.declined, ns.char.declines
  ok, err = pcall(UI.ShowWelcome)
  check(ok and UI.welcomeFrame and UI.welcomeFrame.buttons.make and UI.welcomeFrame.buttons.never, "building the welcome window doesn't error: " .. tostring(err))
  check(#UI.WELCOME_LINES == 3, "the welcome says what it does in three lines")
  listen()
  local w = UI.welcomeFrame
  w.Hide = function(self) if self.scripts.OnHide then self.scripts.OnHide(self) end end
  w.buttons.never.scripts.OnClick(w.buttons.never)
  stop()
  check(ns.char.declined == true and (ns.char.declines or 0) == (declines or 0), "Don't ask again stops the prompt, without counting a plain no")
  ns.char.declined = false
  UI.ShowWelcome(); w.chose = false
  w:Hide()
  check(ns.char.declines == (declines or 0) + 1, "closing the welcome counts as not now")
  ns.char.declined, ns.char.declines = declined, declines

  -- Mood badge: tooltip, clicks, a glow when the mood turns.
  local b = UI.badge
  ns.char.lastWrite = { t = NOW - 120, fields = { "Currently", "Glance: mood" } }
  b.scripts.OnEnter(b)
  local all = table.concat(tip, "\n")
  check(all:find("last written 2 min ago", 1, true) and all:find("Changed: Currently, Glance: mood", 1, true), "the badge tooltip says when the profile was written and what changed")
  check(all:find("Shift-click", 1, true) and all:find("Ctrl-click", 1, true), "the badge tooltip lists the clicks")
  IsShiftKeyDown = function() return true end
  listen(); b.scripts.OnClick(b, "LeftButton"); stop()
  check(heard("Currently: ") and heard("only you see this"), "shift-click shows Currently in your own chat")
  IsShiftKeyDown = function() return false end
  IsControlKeyDown = function() return true end
  local opened, oldOpen = false, UI.OpenSettings
  UI.OpenSettings = function() opened = true end
  b.scripts.OnClick(b, "LeftButton")
  UI.OpenSettings = oldOpen
  IsControlKeyDown = nil; IsShiftKeyDown = nil
  check(opened, "ctrl-click opens the settings")
  local pulses, oldPulse = 0, UI.PulseBadge
  UI.PulseBadge = function() pulses = pulses + 1 end
  UI.UpdateBadge({ key = "elated", title = "Elated", icon = "INV_Misc_Book_11" })
  UI.UpdateBadge({ key = "elated", title = "Elated", icon = "INV_Misc_Book_11" })
  UI.UpdateBadge({ key = "downcast", title = "Downcast", icon = "INV_Misc_Book_11" })
  UI.PulseBadge = oldPulse
  check(pulses == 2, "the badge glows only when the mood turns: " .. pulses)
  check(pcall(UI.PulseBadge), "the glow builds without error")

  -- /atrp help lists every command in README's table.
  listen(); SlashCmdList.AUTOTRP("help"); stop()
  local help = table.concat(said, "\n"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("||", "|")
  local missing, n = {}, 0
  local inTable = false
  for line in io.lines("README.md") do
    if line:match("^## Commands") then inTable = true elseif line:match("^## ") then inTable = false end
    if inTable and line:match("^| `/atrp") then
      local first = line:match("^|(.-[^\\])|")
      for cmd in first:gmatch("`(/atrp[^`]*)`") do
        cmd = cmd:gsub("\\|", "|")
        n = n + 1
        if not help:find(cmd, 1, true) then missing[#missing + 1] = cmd end
      end
    end
  end
  check(n >= 20 and #missing == 0, "/atrp help lists every command in README (" .. n .. "): missing " .. table.concat(missing, ", "))
  listen(); SlashCmdList.AUTOTRP("nonsense"); stop()
  check(heard("No command 'nonsense'") and heard("/atrp preview"), "an unknown command says so and lists the rest")
  GameTooltip = nil
end


-- Review fixes (0.23.0): names, repeats and doubles.
do
  -- The second feeling in Currently never repeats a word of the first ("Flushed with
  -- success and flushed with victory").
  local keepMood, keepSeed = ns.char.mood, ns.char.seedName
  local bad
  for i = 1, 120 do
    ns.char.mood = { emo = { elated = 80, triumphant = 75 }, t = NOW, why = {} }
    ns.char.seedName = "also" .. i
    local m = ns.Mood.Current(ns.cache.world)
    if m.also then
      for w in m.adj:lower():gmatch("%a+") do
        if #w >= 4 and (" " .. m.also .. " "):find("[^%a]" .. w .. "[^%a]") then bad = m.adj .. " / " .. m.also end
      end
    end
  end
  check(not bad, "the mood's second word never repeats the first: " .. tostring(bad))
  ns.char.mood, ns.char.seedName = keepMood, keepSeed

  -- An enemy player fought is never named: not in the Lately glance, not as a killer.
  local saved = { UnitCanAttack, UnitIsPlayer, UnitName, UnitClass, UnitFactionGroup, UnitExists, UnitClassification }
  UnitExists = function(u) return u == "target" or u == "player" end
  UnitCanAttack = function(_, u) return u == "target" end
  UnitIsPlayer = function(u) return u == "target" or u == "player" end
  UnitName = function(u) if u == "target" then return "Gankalot" end return "Aldric" end
  UnitClass = function(u) if u == "target" then return "Rogue", "ROGUE" end return "Priest", "PRIEST" end
  UnitFactionGroup = function(u) if u == "target" then return "Horde" end return "Alliance" end
  UnitClassification = function() return "normal" end
  event("PLAYER_REGEN_DISABLED")
  event("PLAYER_REGEN_ENABLED")
  local f = ns.char.lastFight
  check(f and type(f.foe) == "table" and f.foe.player and f.foe.name == "Horde rogue", "an enemy player is kept as what they are: " .. tostring(f and f.foe and f.foe.name))
  ns.Compose.SourcesChanged(); ns.Compose.Refresh()
  local lately = ns.Compose.LatelyGlance()
  check(not (lately and lately.TX or ""):find("Gankalot", 1, true), "the Lately glance never names an enemy player: " .. tostring(lately and lately.TX))
  local deaths = #ns.char.deeds.deaths
  event("PLAYER_DEAD")
  local last = ns.char.deeds.deaths[#ns.char.deeds.deaths]
  check(#ns.char.deeds.deaths == deaths + 1 and last.killer == nil, "a death to an enemy player keeps no name: " .. tostring(last and last.killer))
  -- A creature the fight was with still counts as the killer.
  UnitIsPlayer = function(u) return u == "player" end
  UnitName = function(u) if u == "target" then return "Hogger" end return "Aldric" end
  event("PLAYER_REGEN_DISABLED")
  event("PLAYER_REGEN_ENABLED")
  UnitExists = function(u) return u == "player" end
  event("PLAYER_DEAD")
  last = ns.char.deeds.deaths[#ns.char.deeds.deaths]
  check(last.killer == "Hogger", "a creature that killed them is still named: " .. tostring(last.killer))
  UnitCanAttack, UnitIsPlayer, UnitName, UnitClass, UnitFactionGroup, UnitExists, UnitClassification = unpack(saved)
  ns.char.lastFight = nil

  -- A roll won is one find, not two ("You won: [x]" then "You receive loot: [x]").
  local finds = ns.char.finds and #ns.char.finds or 0
  ns.char.finds = ns.char.finds or {}
  local before = #ns.char.finds
  event("CHAT_MSG_LOOT", "You won: |cffa335ee|Hitem:9|h[Gutgore Ripper]|h|r")
  event("CHAT_MSG_LOOT", "You receive loot: |cffa335ee|Hitem:9|h[Gutgore Ripper]|h|r.")
  local n = 0
  for _, fd in ipairs(ns.char.finds) do if fd.item == "Gutgore Ripper" then n = n + 1 end end
  check(n == 1, "a roll won is one find: " .. n)
  for i = #ns.char.finds, 1, -1 do if ns.char.finds[i].item == "Gutgore Ripper" then table.remove(ns.char.finds, i) end end

  -- A player's letter: reading, but never its subject.
  local gi, gc = ItemTextGetItem, ItemTextGetCreator
  ItemTextGetItem = function() return "Meet me at Gankalot's" end
  ItemTextGetCreator = function() return "Gankalot" end
  event("ITEM_TEXT_BEGIN")
  local ctx = ns.World.Context()
  check(ctx and ctx.kind == "reading" and ctx.detail == nil, "a player's letter is read, its subject never kept")
  ItemTextGetItem, ItemTextGetCreator = gi, gc
  ns.World.SetContext("none")

  -- A quest shared by another player: the quest window names them as "npc", Currently never does.
  local keepGUID, keepName, keepIsPlayer = UnitGUID, UnitName, UnitIsPlayer
  UnitGUID = function(u) return "Player-1-00C1" end
  UnitName = function(u) if u == "npc" then return "Gankalot" end return "Aldric" end
  UnitIsPlayer = function(u) return u == "npc" or u == "player" end
  ns.World.SetContext("none")
  event("QUEST_DETAIL")
  local c2 = ns.World.Context()
  check(not (c2 and c2.detail == "Gankalot"), "a quest shared by a player never names them in Currently")
  UnitGUID, UnitName, UnitIsPlayer = keepGUID, keepName, keepIsPlayer
  ns.World.SetContext("none")

  -- A companion falling: the mood's saved reason names only a Social Diary friend.
  local keepName2, keepDead = UnitName, UnitIsDeadOrGhost
  UnitName = function(u) if u == "party1" then return "Brannoc" end return "Aldric" end
  UnitIsDeadOrGhost = function(u) return u == "party1" end
  ns.partyDead = nil
  event("UNIT_HEALTH", "party1")
  local why = ns.char.mood.why and ns.char.mood.why.sorrowful
  check(why and not why:find("Brannoc", 1, true), "a companion's fall is saved without their name: " .. tostring(why))
  UnitName, UnitIsDeadOrGhost = keepName2, keepDead
  ns.partyDead = nil

  -- Joining a guild is told once: "took up the colours of X", not then "Wears the colours of X".
  local keepCh, keepW, keepCo = ns.char.changes, ns.char.watched, ns.char.company and ns.char.company.guild
  ns.char.changes = { { kind = "joined", to = "The Silver Lanterns", t = NOW - 60 } }
  ns.char.watched = { guild = "The Silver Lanterns", guildRank = "Lamplighter" }
  if ns.char.company then ns.char.company.guild = { name = "The Silver Lanterns", since = NOW - 60, rank = "Lamplighter" } end
  ns.Compose.SourcesChanged(); ns.Compose.Refresh()
  local h = ns.Compose.History()
  local again
  for _, v in ipairs({ "Wears the colours of", "Belongs to the Silver", "Is one of the Silver", "Answers to the Silver",
    "member of the Silver", "lot with the Silver" }) do if h:find(v, 1, true) then again = v end end
  check(h:find("took up the colours of the Silver Lanterns", 1, true) and not again and h:find("Holds the rank of lamplighter", 1, true),
    "a guild just joined is told once, with the rank: " .. tostring(again))
  ns.char.changes, ns.char.watched = keepCh, keepW
  if ns.char.company then ns.char.company.guild = keepCo end
  ns.Compose.SourcesChanged(); ns.Compose.Refresh()

  -- Pronouns agree: a dwarf's feet are planted "like he means to stay".
  local found
  for _, l in ipairs(ns.Words.PHYS_RACE_BEARING and ns.Words.PHYS_RACE_BEARING.Dwarf or {}) do
    if l:find("like {they} mean") then found = l end
  end
  local any = false
  local function scan(t, depth)
    if depth > 6 then return end
    for _, v in pairs(t) do
      if type(v) == "string" and v:find("{they} mean ", 1, true) then any = v
      elseif type(v) == "table" then scan(v, depth + 1) end
    end
  end
  scan(ns.Words, 0)
  check(not any, "no \"{they} mean\" without {s}: " .. tostring(any))
end

-- The short fields read well at a glance: every mood beside others, in many places and
-- shapes, and the five glances side by side (tests/run.lua prose checks).
do
  local W, C, M, World = ns.Words, ns.Compose, ns.Mood, ns.World
  local realScores = M.Scores
  local keepAPI = { UnitRace = UnitRace, UnitClass = UnitClass, GetGameTime = GetGameTime, IsInGroup = IsInGroup,
    GetNumGroupMembers = GetNumGroupMembers, UnitHealth = UnitHealth }
  local keepState = { zone = state.zone, sub = state.sub, resting = state.resting, debuffs = state.debuffs }
  for rec, fields in pairs(ns.CHAR_SHAPES) do
    for k in pairs(fields) do
      if type(ns.char[rec]) == "table" then
        local keep = ns.char[rec][k]
        ns.char[rec][k] = "junk"
        ns.SanitizeChar(ns.char)
        local ok, err = pcall(function() C.SourcesChanged(); C.Refresh(); C.Sheet() end)
        if not ok then broke[#broke + 1] = rec .. "." .. k .. ": " .. tostring(err) end
        ns.char[rec][k] = keep
      end
    end
  end
  local keepSeed = ns.char.seedName
  local moods = {}
  for k in pairs(W.MOODS) do moods[#moods + 1] = k end
  table.sort(moods)
  local spots = { { "Elwynn Forest", "Goldshire", true }, { "Duskwood", "Darkshire" }, { "Stranglethorn Vale", "Booty Bay" },
    { "Ironforge", "The Commons", true }, { "The Barrens", "The Crossroads" }, { "Westfall", nil }, { "Orgrimmar", "Valley of Strength", true },
    { "Thunder Bluff", "Elder Rise", true }, { "Wetlands", "Menethil Harbor" }, { "Eastern Plaguelands", nil } }
  local combos = { { "Human", "PRIEST" }, { "Scourge", "ROGUE" }, { "Dwarf", "HUNTER" }, { "Tauren", "WARRIOR" },
    { "NightElf", "DRUID" }, { "Troll", "SHAMAN" }, { "Gnome", "MAGE" }, { "Orc", "WARLOCK" } }
  local SMALL = { ["of"] = true, ["the"] = true, ["a"] = true, ["an"] = true, ["from"] = true, ["in"] = true, ["on"] = true,
    ["to"] = true, ["with"] = true, ["at"] = true, ["and"] = true, ["for"] = true, ["but"] = true }
  local long, listy, joined, repeated, lower, titles, ideas = {}, {}, {}, {}, {}, {}, {}
  local function opener(s) return (s:match("^%A*(%a+)") or ""):lower() end
  local n = 0
  for mi, a in ipairs(moods) do
    for rep = 1, 4 do
      n = n + 1
      local b = rep < 4 and moods[(mi * 7 + rep * 5) % #moods + 1] or nil
      M.Scores = function(world)
        local s, why = realScores(world)
        for k in pairs(s) do s[k] = 0 end
        s[a] = 50
        if b and b ~= a then s[b] = 40 end
        return s, why
      end
      local spot = spots[(mi + rep) % #spots + 1]
      state.zone, state.sub, state.resting = spot[1], spot[2], spot[3] or false
      local combo = combos[(mi * 3 + rep) % #combos + 1]
      UnitRace = function() return combo[1], combo[1] end
      UnitClass = function() return combo[2], combo[2] end
      GetGameTime = function() return ({ 6, 13, 19, 23 })[(mi + rep) % 4 + 1], 0 end
      IsInGroup = function() return rep == 2 end
      GetNumGroupMembers = function() return rep == 2 and 3 or 0 end
      UnitHealth = function() return rep == 3 and 30 or 100 end
      ns.char.seedName = "prose" .. n
      World.Invalidate(); C.SourcesChanged(); C.Refresh()
      local mood = M.Current()
      local sh = C.Sheet(true, mood)
      local cu = sh.currently
      local _, commas = cu:gsub(",", "")
      if #cu > C.CURRENTLY_MAX then long[#long + 1] = cu end
      if commas > 3 then listy[#listy + 1] = cu end
      -- Opposite feelings never joined with a plain "and"; no word on both sides of a comma.
      local va, vb = W.VALENCE[mood.key or ""], W.VALENCE[mood.alsoKey or ""]
      if mood.also and va and vb and va * vb < 0 and cu:find(" and " .. mood.also, 1, true) then joined[#joined + 1] = cu end
      for w1, w2 in cu:gmatch("(%a+), (%a+)") do if w1:lower() == w2:lower() then repeated[#repeated + 1] = cu end end
      -- The glances: a capital to start, titles cased alike, no idea told twice.
      local seen = {}
      for _, k in ipairs({ "mood", "lately", "company", "ambition", "marks" }) do
        local g = sh.glances[k]
        if g.TX:find("^%l") or g.TX:find("{", 1, true) then lower[#lower + 1] = k .. ": " .. g.TX end
        if #g.TX > C.GLANCE_MAX then long[#long + 1] = k .. ": " .. g.TX end
        local first = true
        if g.TI:find(" ") and g.TX:lower():find(g.TI:lower(), 1, true) then titles[#titles + 1] = g.TI .. " (echoed: " .. g.TX .. ")" end
        for w in g.TI:gmatch("%S+") do
          local bare = w:gsub("%A", "")
          if not first and SMALL[bare:lower()] and bare:find("^%u") then titles[#titles + 1] = g.TI end
          if (first or not SMALL[bare:lower()]) and bare:find("^%l") then titles[#titles + 1] = g.TI end
          first = false
        end
        for idea in pairs(C.Ideas(g.TI .. " " .. g.TX, ns.cache.world)) do
          if seen[idea] then ideas[#ideas + 1] = idea .. ": " .. seen[idea] .. " / " .. k .. " " .. g.TX end
          seen[idea] = seen[idea] or (k .. " " .. g.TX)
        end
      end
    end
  end
  M.Scores = realScores
  check(#long == 0, "Currently and the glances stay short for every mood: " .. (long[1] or ""))
  check(#listy == 0, "Currently never runs to a list of four commas: " .. (listy[1] or ""))
  check(#joined == 0, "feelings that pull apart are joined with \"but\": " .. (joined[1] or ""))
  check(#repeated == 0, "no word on both sides of a comma: " .. (repeated[1] or ""))
  check(#lower == 0, "every glance starts with a capital, every tag filled: " .. (lower[1] or ""))
  check(#titles == 0, "glance titles cased alike (\"Back from the Depths\"): " .. (titles[1] or ""))
  check(#ideas == 0, "no two glances say the same thing at once: " .. (ideas[1] or ""))

  -- A party of three is them and two others, not "a band of three".
  IsInGroup = function() return true end
  GetNumGroupMembers = function() return 3 end
  ns.char.seedName = "prose-party"
  World.Invalidate(); C.SourcesChanged(); C.Refresh()
  local co = C.CompanyGlance()
  check(co.TI ~= "In Company" or not co.TX:find("three", 1, true), "Company counts the others, not the whole party: " .. co.TX)
  check(not (co.TI:find("Company") and co.TX:lower():find("company", 1, true)), "Company's title and text don't repeat a word: " .. co.TI .. ": " .. co.TX)
  check(ns.U.Mid("Wetlands") == "the Wetlands" and ns.U.Mid("Eastern Plaguelands") == "the Eastern Plaguelands"
    and ns.U.Mid("Duskwood") == "Duskwood", "lands that take \"the\" mid-sentence get it")
  for _, l in ipairs(W.SAY.around) do check(not l:lower():find("lately", 1, true), "under the title Lately, the text doesn't say lately: " .. l) end

  for k, v in pairs(keepAPI) do _G[k] = v end
  for k, v in pairs(keepState) do state[k] = v end
  ns.char.seedName = keepSeed
  World.Invalidate(); C.SourcesChanged(); C.Refresh()
end

-- The journal reads like someone writing, not a log: no three sentences in a row open with
-- the same word, and no way of saying a thing comes twice in one day.
do
  local J = ns.Journal
  local function z(zone, o) local e = { k = "zone", zone = zone }; for k, v in pairs(o or {}) do e[k] = v end; return e end
  local days = {
    { start = { zone = "Elwynn Forest", sub = "Goldshire", hour = 6 }, last = { zone = "Duskwood", sub = "Scarlet Raven Tavern", inn = true, hour = 22 },
      money = 1200, ev = { z("Westfall", { first = true }), { k = "quest", title = "The Killing Fields" }, z("Redridge Mountains", { first = true }),
        z("Deadwind Pass"), z("Duskwood", { first = true, flew = true }), { k = "level" } } },
    { start = { zone = "Durotar", sub = "Razor Hill", hour = 9 }, last = { zone = "The Barrens", sub = "The Crossroads", hour = 14 }, money = -500,
      ev = { z("The Barrens"), { k = "quest", title = "Plainstrider Menace" }, { k = "death", foe = { name = "Razormane Hunter" }, zone = "The Barrens" },
        z("Wailing Caverns", { instance = "party", first = true, size = 5 }), { k = "boss", name = "Lord Cobrahn", grouped = true },
        z("The Barrens", { again = true }), z("Stonetalon Mountains", { first = true }), z("Ashenvale", { first = true }),
        z("Blackfathom Deeps", { instance = "party", size = 5 }), z("Ashenvale", { again = true }), { k = "skill", name = "Skinning" } } },
    { start = { zone = "Westfall", sub = "Sentinel Hill", hour = 10 }, last = { zone = "Elwynn Forest", sub = "Goldshire", hour = 18 }, money = 4000,
      ev = { z("Elwynn Forest"), z("Stormwind City"), z("Redridge Mountains"), z("Elwynn Forest", { again = true }),
        { k = "loot", item = "Ring of Precision", q = 2 }, { k = "loot", item = "Hand of Edward the Odd", q = 4 }, { k = "group", friends = {} } } },
  }
  local j = ns.char.journal or {}
  ns.char.journal = j
  j.days = j.days or {}
  local key, runs, twice, sample = "2099-01-01", {}, {}, nil
  local keepSeed = ns.char.seedName
  for v = 1, 30 do
    for i, d in ipairs(days) do
      ns.char.seedName = "jprose" .. v .. ":" .. i
      j.days[key] = { start = d.start, last = d.last, money = d.money, ev = d.ev, first = 0 }
      local e = J.Compose(key)
      local text = e and e.text or ""
      sample = sample or text
      local prev, streak = nil, 0
      for s in text:gmatch("[^%.!%?]+[%.!%?]") do
        local w = (s:match("^%s*(%a+)") or ""):lower()
        if w == prev then streak = streak + 1 else streak = 1 end
        if streak >= 3 and w ~= "i" then runs[#runs + 1] = text end
        prev = w
      end
      for _, tail in ipairs({ "new ground for me", "somewhere I hadn't been", "for the first time", "my first sight", "without stopping long" }) do
        local _, c = text:gsub(tail, "")
        if c > 1 then twice[#twice + 1] = tail .. ": " .. text end
      end
    end
  end
  j.days[key] = nil
  ns.char.seedName = keepSeed
  check(#runs == 0, "journal: no three sentences running open alike: " .. (runs[1] or ""))
  check(#twice == 0, "journal: no way of saying a thing twice in one day: " .. (twice[1] or ""))
  -- A feeling that held all day is told once: its own line, not the close as well.
  do
    local dk = "2099-01-02"
    ns.char.days = ns.char.days or {}
    local keepDay = ns.char.days[dk]
    local doubled = {}
    for _, money in ipairs({ 0, 800 }) do
      for v = 1, 12 do
        ns.char.seedName = "jdom" .. v
        ns.char.days[dk] = { moods = { weary = 6, merry = 1 } }
        j.days[dk] = { start = { zone = "Elwynn Forest", sub = "Goldshire", hour = 8 },
          last = { zone = "Duskwood", sub = "Scarlet Raven Tavern", inn = true, hour = 22 }, money = money,
          ev = { { k = "quest", title = "The Killing Fields" } }, first = 0 }
        local e = J.Compose(dk)
        local endLine, moodLine
        for _, l in ipairs(e and e.lines or {}) do
          if l.kind == "end" then endLine = l.text elseif l.kind == "mood" then moodLine = l.text end
        end
        local feels = ns.Words.JOURNAL.feel and ns.Words.JOURNAL.feel.weary or {}
        for _, f in ipairs(feels) do
          if endLine and moodLine and endLine:find(f, 1, true) then doubled[#doubled + 1] = endLine .. " / " .. moodLine end
        end
        if not moodLine or (endLine or ""):find("{feel}", 1, true) then doubled[#doubled + 1] = "no mood line or a raw tag: " .. tostring(endLine) end
      end
    end
    j.days[dk], ns.char.days[dk] = nil, keepDay
    ns.char.seedName = keepSeed
    check(#doubled == 0, "journal: a feeling that held all day isn't told again in the close: " .. (doubled[1] or ""))
  end
end

-- Race and homeland (Sources/Kin.lua): every hook fed a fake event, for every race, with
-- RPG Dialogue, Social Diary and Chronicle all absent; then the writing it feeds.
do
  local C, K, KW = ns.Compose, ns.Sources.Kin, ns.Words.KIN
  local keep = { RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB, ns.char.deeds, ns.char.finds, ns.char.lastFight, ns.char.milestones }
  ns.char.deeds, ns.char.finds, ns.char.lastFight, ns.char.milestones = nil, nil, nil, nil
  local keepG = { UnitRace = UnitRace, UnitHealth = UnitHealth, InCombatLockdown = InCombatLockdown, C_Spell = C_Spell,
    GetFactionInfo = GetFactionInfo, GetNumFactions = GetNumFactions, UnitAffectingCombat = UnitAffectingCombat }
  local keepNow, keepState = NOW, { state.zone, state.sub, state.combat, state.resting }
  RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB = nil, nil, nil
  local function setRace(r) UnitRace = function() return r, r end end
  local function fresh(r, age)
    setRace(r)
    ns.char.kin = nil
    K.ResetClock(); K.ResetFoes()
    K.Store().since = NOW - (age or 30 * 86400)
  end
  local function at(zone, sub) state.zone, state.sub = zone, sub or zone; K.Tick() end
  local function kin() return ns.char.kin end
  local function refresh() ns.World.slow = nil; C.SourcesChanged(); C.Refresh(); return ns.cache end
  local function log(...) local t = { ... }; CombatLogGetCurrentEventInfo = function() return unpack(t, 1, 15) end; event("COMBAT_LOG_EVENT_UNFILTERED"); CombatLogGetCurrentEventInfo = nil end
  local ME = "Player-1-0001"
  state.resting, state.combat = false, false

  -- The clock: time in the capital, the home lands and abroad, by where the last look found them.
  fresh("Dwarf")
  at("Ironforge"); NOW = NOW + 30
  at("Loch Modan"); NOW = NOW + 30
  at("Wetlands"); NOW = NOW + 30
  at("Wetlands")
  check(kin().time.capital == 30 and kin().time.home == 30 and kin().time.abroad == 30,
    "time in the capital, the home lands and abroad: " .. tostring(kin().time.capital) .. "/" .. tostring(kin().time.home) .. "/" .. tostring(kin().time.abroad))
  check(kin().zones.Ironforge == 30 and kin().zones.Wetlands == 30, "time by zone")
  NOW = NOW + 3600; at("Wetlands")
  check(kin().time.abroad == 30, "a long gap (a loading screen, logged out) isn't counted")
  check(K.Kind("Ironforge", "Gnome") == "capital" and K.Kind("Dun Morogh", "Gnome") == "home" and K.Kind("Ironforge", "Goblin") == nil,
    "home by race (a gnome's is Ironforge; a goblin has none here)")

  -- A homecoming: back in the capital after days away, with a mood and the news.
  kin().lastCapital = NOW - 5 * 86400
  ns.char.mood.emo.homecoming = 0
  at("Ironforge")
  check(kin().visits.n == 1 and kin().visits.log[1].away == 5 * 86400, "back in the capital after five days is a homecoming")
  check((ns.char.mood.emo.homecoming or 0) > 0, "and it lifts the mood (homecoming)")
  NOW = NOW + 30; at("Ironforge")
  check(kin().visits.n == 1, "staying on in the capital is not another homecoming")
  local k = refresh()
  local lately = C.LatelyGlance()
  check(lately.TI == "Home Again" and lately.TX:find("Ironforge", 1, true) and lately.TX:find("five days", 1, true) and not lately.TX:find("{", 1, true),
    "Lately: home again: " .. tostring(lately.TX))
  local hist = C.History()
  local saidHome = false
  for _, l in ipairs(KW.EV.homecoming) do if hist:find((l:gsub("{capital}", "Ironforge"):gsub("{days}", "five days")), 1, true) then saidHome = true end end
  check(saidHome, "History: the homecoming is news")

  -- A place of their people: the first visit is news; one seen in the record's first hour isn't.
  at("Searing Gorge")
  check(kin().places["Searing Gorge"] and not kin().places["Searing Gorge"].before, "a place that matters to dwarves is recorded")
  refresh()
  check(C.History():find("Searing Gorge", 1, true), "History: the place is news")
  local ev = K.Events(ns.cache)
  local placeEv
  for _, e in ipairs(ev) do if e.key == "kin:place" then placeEv = e end end
  check(placeEv and placeEv.text:find("Searing Gorge", 1, true), "a History predicate for the place")
  local placeG
  for _, g in ipairs(K.Lately(ns.cache)) do if g.g.TI == KW.PLACE.angry.title then placeG = g end end
  check(placeG and placeG.g.TX:find("Searing Gorge", 1, true), "Lately: a place of their people, by its feeling")
  fresh("Dwarf", 60)
  at("Uldaman")
  check(kin().places.Uldaman.before, "a place seen in the record's first hour was known before it")
  check(#K.Lately(refresh()) == 0, "and isn't news")

  -- Racial gifts: counted, and noted when they mattered.
  C_Spell = { GetSpellName = function(id) return ({ [20594] = "Stoneform", [7744] = "Will of the Forsaken", [20589] = "Escape Artist",
    [20580] = "Shadowmeld", [20572] = "Blood Fury", [20554] = "Berserking", [20549] = "War Stomp", [20577] = "Cannibalize",
    [20600] = "Perception", [2481] = "Find Treasure", [133] = "Fireball" })[id] end }
  local function cast(id) event("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", id) end
  fresh("Dwarf")
  cast(20594)
  check(kin().racials.Stoneform.n == 1 and kin().racials.Stoneform.m == 0, "Stoneform with nothing on them: counted, didn't matter")
  log(NOW, "SPELL_PERIODIC_DAMAGE", false, "Creature-0-1-0-1-1-1", "Venom Spider", 0, 0, ME, "Aldric", 0, 0, 744, "Poison", 8)
  cast(20594)
  check(kin().racials.Stoneform.m == 1 and kin().mattered[1].why == "poison", "Stoneform against a poison mattered")
  log(NOW, "SPELL_PERIODIC_DAMAGE", false, "Creature-0-1-0-1-1-1", "Gnoll", 0, 0, ME, "Aldric", 0, 0, 772, "Rend", 1)
  cast(20594)
  check(kin().mattered[#kin().mattered].why == "bleed", "and against a bleed")
  cast(2481); cast(133)
  check(kin().racials["Find Treasure"].n == 1 and not kin().racials.Fireball, "Find Treasure counted; other spells aren't racial")
  fresh("Scourge")
  log(NOW, "SPELL_AURA_APPLIED", false, "Creature-0-1-0-1-2-2", "Scarlet Chaplain", 0, 0, ME, "Aldric", 0, 0, 5782, "Fear", 32, "DEBUFF")
  cast(7744)
  check(kin().mattered[1] and kin().mattered[1].why == "fear", "Will of the Forsaken out of a fear mattered")
  NOW = NOW + 30; cast(7744)
  check(kin().racials["Will of the Forsaken"].m == 1, "but not half a minute after it")
  UnitHealth = function() return 50 end
  cast(20577)
  check(kin().mattered[#kin().mattered].why == "mend", "Cannibalize, hurt, to mend")
  fresh("Gnome")
  log(NOW, "SPELL_AURA_APPLIED", false, "Creature-0-1-0-1-3-3", "Frostmane Seer", 0, 0, ME, "Aldric", 0, 0, 122, "Frost Nova", 16, "DEBUFF")
  cast(20589)
  check(kin().mattered[1].why == "root", "Escape Artist out of a root")
  NOW = NOW + 10
  log(NOW, "SPELL_AURA_APPLIED", false, "Creature-0-1-0-1-3-3", "Trogg", 0, 0, ME, "Aldric", 0, 0, 1715, "Hamstring", 1, "DEBUFF")
  cast(20589)
  check(kin().mattered[#kin().mattered].why == "snare", "and out of a snare")
  fresh("NightElf")
  InCombatLockdown = function() return true end
  cast(20580)
  InCombatLockdown = keepG.InCombatLockdown
  check(kin().mattered[1].why == "fight", "Shadowmeld in the middle of a fight")
  for _, r in ipairs({ { "Orc", 20572, "Blood Fury" }, { "Troll", 20554, "Berserking" }, { "Tauren", 20549, "War Stomp" } }) do
    fresh(r[1])
    UnitHealth = function() return 20 end
    cast(r[2])
    UnitHealth = function() return 90 end
    cast(r[2])
    local rec = kin().racials[r[3]]
    check(rec and rec.n == 2 and rec.m == 1 and kin().mattered[1].why == "low", r[3] .. " with the fight going badly mattered; at full health it didn't")
    check(K.MatteredLine(kin().mattered[1]) ~= nil, r[3] .. " has its own History line")
  end
  UnitHealth = keepG.UnitHealth
  fresh("Human"); cast(20600)
  check(kin().racials.Perception.n == 1, "Perception counted")
  for _ = 1, 8 do kin().mattered[#kin().mattered + 1] = { t = NOW, name = "Perception", why = "x" } end
  K.Racial("Perception", "x")
  check(#kin().mattered <= 6, "the log of gifts that mattered stays short")

  -- Lately and Marks from a gift just used.
  fresh("Scourge")
  UnitHealth = function() return 40 end
  cast(20577)
  UnitHealth = keepG.UnitHealth
  k = refresh()
  local lt = K.Lately(ns.cache)
  check(#lt == 1 and lt[1].g.TI == "Cannibalize" and lt[1].g.TX:find("within the hour", 1, true) and not lt[1].g.TX:find("{", 1, true),
    "Lately: a gift that mattered: " .. tostring(lt[1] and lt[1].g.TX))
  local mk = K.Marks(ns.cache)
  check(mk[1] and mk[1].title == "Fed on the Fallen", "Marks: just fed on the fallen")
  NOW = NOW + 3600
  check(#K.Marks(refresh()) == 0, "and the mark fades")

  -- Speech: counted by language, only the player's own lines, never read.
  fresh("NightElf")
  GetDefaultLanguage = function() return "Common" end
  GetNumLanguages = function() return 2 end
  GetLanguageByIndex = function(i) return ({ "Common", "Darnassian" })[i] end
  K.Languages()
  for _ = 1, 15 do event("CHAT_MSG_SAY", "Ishnu-alah, friend", "Aldric", "Darnassian") end
  for _ = 1, 10 do event("CHAT_MSG_SAY", "Good morning", "Aldric-Forever", "Common") end
  for _ = 1, 9 do event("CHAT_MSG_SAY", "Hello there", "Brannoc", "Common") end
  event("CHAT_MSG_YELL", "For the alliance", "Aldric", "Common")
  check(kin().langs.Darnassian == 15 and kin().langs.Common == 11, "lines said aloud counted by language (yells too), only the player's own")
  local seen = false
  local function find(t, s) for kk, v in pairs(t) do if (type(v) == "string" and v:find(s, 1, true)) or kk == s or (type(v) == "table" and find(v, s)) then return true end end end
  check(not find(kin(), "Ishnu") and not find(kin(), "Brannoc") and not find(kin(), "morning"), "what was said, and who else spoke, is never kept")
  refresh()
  local phys = C.Physical()
  local voiced = false
  for _, l in ipairs(KW.VOICE.mostly) do if phys:find((ns.U.Pron(l):gsub("{tongue}", "Darnassian"):gsub("{common}", "Common"):gsub("^%l", string.upper)), 1, true) then voiced = true end end
  check(voiced, "Physical: the voice, by the tongue they speak most")
  for _ = 1, 60 do event("CHAT_MSG_SAY", "x", "Aldric", "Common") end
  check(K.Voice(refresh()) and K.Voice(ns.cache):find("now and then") or K.Voice(ns.cache):find("some of the time"), "mostly Common, some Darnassian: " .. tostring(K.Voice(ns.cache)))
  GetDefaultLanguage, GetNumLanguages, GetLanguageByIndex = nil, nil, nil

  -- The home city's regard, read outside a fight.
  fresh("Human")
  local calls = 0
  GetFactionInfo = function(i) calls = calls + 1; return keepG.GetFactionInfo(i) end
  state.combat = true
  event("UPDATE_FACTION")
  check(calls == 0 and not kin().rep, "standing isn't read in a fight")
  state.combat = false
  event("PLAYER_REGEN_ENABLED")
  check(kin().rep and kin().rep.id == 7, "but once it ends: revered with Stormwind")
  GetFactionInfo = keepG.GetFactionInfo
  k = refresh()
  local trusted = false
  for _, l in ipairs(K.Bearing(ns.cache, 4)) do if l:find("Stormwind", 1, true) then trusted = true end end
  check(trusted, "Personality: the trust of their home city")

  -- Old enemies of their people: by the creature's name, the player's and their pet's kills only.
  fresh("Scourge")
  for _ = 1, 30 do log(NOW, "PARTY_KILL", false, ME, "Aldric", 0, 0, "Creature-0-1-0-1-4-4", "Scarlet Zealot", 0, 0) end
  log(NOW, "PARTY_KILL", false, ME, "Aldric", 0, 0, "Creature-0-1-0-1-5-5", "Rotting Dead", 0, 0)
  log(NOW, "PARTY_KILL", false, ME, "Aldric", 0, 0, "Creature-0-1-0-1-6-6", "Young Wolf", 0, 0)
  log(NOW, "PARTY_KILL", false, "Player-1-0099", "Someone", 0, 0, "Creature-0-1-0-1-4-4", "Scarlet Zealot", 0, 0)
  log(NOW, "PARTY_KILL", false, ME, "Aldric", 0, 0, "Player-1-0042", "Scarlet Pretender", 0, 0)
  check(kin().foes.scarlet.n == 30 and kin().foes.scourge.n == 1 and ns.U.Count(kin().foes) == 2,
    "Scarlet Crusade and Scourge kills counted; a wolf, another's kill and a player aren't")
  check(K.FoeKind("Moonrage Whitescalp", "Scourge") == "worgen" and K.FoeKind("Son of Arugal", "Scourge") == "worgen", "worgen by name")
  for _, r in ipairs({ { "NightElf", "Xavian Rogue", "satyrs" }, { "Dwarf", "Dark Iron Dwarf", "darkiron" }, { "Gnome", "Leper Gnome", "leper" },
    { "Human", "Defias Trapper", "defias" }, { "Orc", "Burning Blade Cultist", "burningblade" }, { "Troll", "Voodoo Troll", "voodoo" },
    { "Tauren", "Kolkar Pack Runner", "centaur" } }) do
    K.ResetFoes()
    check(K.FoeKind(r[2], r[1]) == r[3], r[1] .. ": " .. r[2] .. " is an old enemy (" .. r[3] .. ")")
  end
  K.ResetFoes()
  check(K.FoeKind("Scarlet Zealot", "Tauren") == nil, "and only their own people's enemies")
  k = refresh()
  local foeLine = false
  for _, l in ipairs(K.Bearing(ns.cache, 4)) do if l:find("the Scarlet Crusade", 1, true) and not l:find("%d") then foeLine = true end end
  check(foeLine, "Personality: old enemies cut down")
  check(C.History():find("of the Scarlet Crusade", 1, true), "History: the old enemies, in the longer record")

  -- Long away from the capital: a fact, not a guess.
  fresh("Dwarf", 60 * 86400)
  at("Stranglethorn Vale")
  kin().lastCapital = NOW - 40 * 86400
  k = refresh()
  local bear = C.Bearing()
  check(bear:find("Ironforge in over a month", 1, true) or bear:find("Ironforge for over a month", 1, true),
    "Personality: hasn't been to Ironforge in over a month: " .. bear)
  kin().lastCapital = NOW - 3 * 86400
  refresh()
  check(not C.Bearing():find("over a month", 1, true), "and not when they were there this week")
  -- Mostly at home, or mostly abroad, from the hours kept.
  kin().time = { capital = 20 * 3600, home = 10 * 3600, abroad = 3600 }
  refresh()
  local homeLine = false
  for _, l in ipairs(KW.BOND.home) do if C.Bearing():find((ns.U.Pron(l):gsub("{home}", "Dun Morogh and Khaz Modan")), 1, true) then homeLine = true end end
  check(homeLine, "Personality: keeps close to home")
  kin().time = { capital = 3600, home = 0, abroad = 40 * 3600 }
  refresh()
  local abroadLine = false
  for _, l in ipairs(KW.BOND.abroad) do if C.Bearing():find((ns.U.Pron(l):gsub("{home}", "Dun Morogh and Khaz Modan")), 1, true) then abroadLine = true end end
  check(abroadLine, "Personality: lives abroad")
  -- Gone home many times.
  kin().visits = { n = 4, log = { { t = NOW - 30 * 86400, away = 4 * 86400 } } }
  refresh()
  check(C.History():find("Ironforge four times", 1, true), "History: gone home four times: in the longer record")

  -- Statistics: their own switches, TRP fields and tooltips.
  fresh("Dwarf")
  kin().time = { capital = 31 * 3600, home = 2 * 3600, abroad = 6 * 86400 }
  kin().racials = { Stoneform = { n = 41, m = 9, t = NOW - 86400 } }
  kin().foes = { darkiron = { n = 212, t = NOW }, troggs = { n = 40, t = NOW } }
  refresh()
  local st = C.Stats()
  check(st.kinhome == "33 hours at home, 6 days abroad", "statistic: time at home / abroad: " .. tostring(st.kinhome))
  check(st.racial == "Stoneform, 41 times, 9 of them against poison or bleeding", "statistic: racial ability most used: " .. tostring(st.racial))
  check(st.kinfoes == "212 Dark Iron dwarves, 40 troggs", "statistic: old enemies slain: " .. tostring(st.kinfoes))
  for _, key in ipairs({ "kinhome", "racial", "kinfoes" }) do
    check(ns.TRP.FIELDS["stat_" .. key] ~= nil and ns.db.fields["stat_" .. key] == true, "statistic " .. key .. " has its own switch, on by default")
    check(ns.UI.TIPS["fields.stat_" .. key] and ns.UI.TipFor({ path = { "fields", "stat_" .. key } }) == ns.UI.TIPS["fields.stat_" .. key], "statistic " .. key .. " has its own tooltip")
  end
  fresh("Goblin")
  refresh()
  st = C.Stats()
  check(st.kinhome == "None yet" and st.racial == "None yet" and st.kinfoes == "None yet", "nothing counted yet still says so")

  -- Every race: home, a homecoming in its own words, how its lands sit with it, its enemies.
  for _, r in ipairs({ "Human", "Dwarf", "Gnome", "NightElf", "Orc", "Troll", "Tauren", "Scourge" }) do
    fresh(r)
    local home = KW.HOME[r]
    at(home.capital)
    check(K.Kind(home.capital, r) == "capital" and kin().lastCapital == NOW, r .. ": the capital is home")
    kin().lastCapital, kin().leftCapital = NOW - 9 * 86400, true   -- away nine days
    NOW = NOW + 30; at(home.capital)
    local g
    for _, x in ipairs(K.Lately(refresh())) do if x.g.TI == "Home Again" then g = x.g end end
    check(g and g.TX:find(home.capital, 1, true) and g.TX:find("nine days", 1, true) and not g.TX:find("{", 1, true), r .. ": home again in its own words: " .. tostring(g and g.TX))
    check(#KW.HOMECOMING[r] >= 4, r .. ": four or more homecoming lines")
    local zones = 0
    for zone, lines in pairs(KW.HERE[r]) do zones = zones + 1; check(#lines >= 2, r .. ": " .. zone .. " has more than one way of saying it") end
    check(zones >= 4 and KW.HERE[r].abroad, r .. ": how home, the capital, old ground and a long road abroad sit with it")
    check(#(KW.FOES[r] or {}) >= 3, r .. ": its people's old enemies")
    local places = 0
    for _ in pairs(ns.Words.RACE_PLACES[r]) do places = places + 1 end
    check(places >= 6, r .. ": six or more places that matter to its people (" .. places .. ")")
    for _, p in pairs(ns.Words.RACE_PLACES[r]) do check(KW.PLACE[p[1]] ~= nil, r .. ": every place's feeling has Lately lines (" .. p[1] .. ")") end
    -- In a land of their own: Physical says how it sits with them.
    local here = KW.HERE[r][home.capital]
    state.zone, state.sub = home.capital, home.capital
    refresh()
    local said = false
    for _, l in ipairs(here or {}) do if C.Physical():find((ns.U.Pron(l):gsub("^%l", string.upper)), 1, true) then said = true end end
    check(said, r .. ": Physical, at home in " .. home.capital)
  end
  -- A long road far from home.
  fresh("Scourge", 60 * 86400)
  at("Stranglethorn Vale")
  kin().lastCapital = NOW - 20 * 86400
  refresh()
  local far = false
  for _, l in ipairs(KW.HERE.Scourge.abroad) do if C.Physical():find((ns.U.Pron(l):gsub("^%l", string.upper)), 1, true) then far = true end end
  check(far, "Physical: a long road far from home")

  -- Every line uses only the pronoun tags that read for anyone, and fills every tag it has.
  local badTag = {}
  local OK = { they = true, them = true, their = true, ["they've"] = true, ["they're"] = true, s = true, es = true,
    capital = true, days = true, place = true, home = true, span = true, times = true, faction = true, n = true, foe = true,
    list = true, tongue = true, common = true }
  local function lint(t, depth)
    for _, v in pairs(t) do
      if type(v) == "string" then
        for tag in v:gmatch("{([%a']+)}") do if not OK[tag] then badTag[#badTag + 1] = tag .. ": " .. v end end
      elseif type(v) == "table" and depth < 6 then lint(v, depth + 1) end
    end
  end
  lint(KW, 0)
  check(#badTag == 0, "Kin lines use only {they}/{them}/{their}/{they've}/{they're} + {s}/{es}: " .. table.concat(badTag, " | "))

  -- Bounded: zones and languages are capped.
  fresh("Human")
  for i = 1, K.CAP_ZONES do kin().zones["Zone" .. i] = i end
  at("Elwynn Forest"); NOW = NOW + 30; at("Elwynn Forest")
  check(ns.U.Count(kin().zones) == K.CAP_ZONES and kin().zones["Elwynn Forest"] == 30 and not kin().zones.Zone1,
    "zones stay bounded: a new one pushes out the least visited")
  for i = 1, 20 do K.Spoke("Lang" .. i) end
  check(ns.U.Count(kin().langs) <= K.CAP_LANGS, "languages stay bounded")

  UnitRace, UnitHealth, InCombatLockdown, C_Spell = keepG.UnitRace, keepG.UnitHealth, keepG.InCombatLockdown, keepG.C_Spell
  GetFactionInfo, GetNumFactions, UnitAffectingCombat = keepG.GetFactionInfo, keepG.GetNumFactions, keepG.UnitAffectingCombat
  RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB = keep[1], keep[2], keep[3]
  ns.char.deeds, ns.char.finds, ns.char.lastFight, ns.char.milestones = keep[4], keep[5], keep[6], keep[7]
  NOW = keepNow
  state.zone, state.sub, state.combat, state.resting = keepState[1], keepState[2], keepState[3], keepState[4]
  ns.char.kin = nil
  K.ResetClock(); K.ResetFoes()
  ns.World.slow = nil
  C.SourcesChanged(); C.Refresh()
end

-- The calling (Sources/Calling.lua): each class's signature work fed fake game events, with no
-- other addon, then what it writes: Personality, History, Lately, Marks and the statistics.
do
  local C, Cl, W, U = ns.Compose, ns.Sources.Calling, ns.Words, ns.U
  local keepAPI = {}
  local apiNames = { "C_Spell", "UnitClass", "CombatLogGetCurrentEventInfo", "UnitHealth", "GetNumGroupMembers", "GetShapeshiftForm",
    "GetShapeshiftFormInfo", "UnitExists", "UnitName", "UnitCreatureFamily", "GetTradePlayerItemInfo", "GetItemCount",
    "UnitIsDeadOrGhost", "GetServerTime" }
  for _, k in ipairs(apiNames) do keepAPI[k] = _G[k] end
  local keep = { RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB, ns.char.deeds, ns.char.finds, ns.char.lastFight, ns.char.milestones,
    ns.char.calling, ns.char.seedName, deepcopy(ns.char.company), deepcopy(ns.char.casts) }
  RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB = nil, nil, nil
  ns.char.deeds, ns.char.finds, ns.char.lastFight, ns.char.milestones = nil, nil, nil, nil
  local clock = NOW
  GetServerTime = function() return clock end
  local SP, nextID = {}, 70000
  local IDS = {}
  local function id(name) if not IDS[name] then nextID = nextID + 1; IDS[name] = nextID; SP[nextID] = name end return IDS[name] end
  C_Spell = { GetSpellName = function(i) return SP[i] end }
  local hp = 100
  UnitHealth = function() return hp end
  local function cast(name, times, low)
    hp = low and 20 or 100
    for _ = 1, times or 1 do event("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", id(name)) end
    hp = 100
  end
  local log
  CombatLogGetCurrentEventInfo = function() return unpack(log) end
  -- flags: a player (0x400), a stranger (0x8) or in the group (0x2)
  local function cl(sub, spell, times, stranger, dest)
    for i = 1, times or 1 do
      log = { 0, sub, false, "Player-1-0001", "Aldric", 0, 0, dest or ("Player-9-" .. i), "Wanderer" .. i,
        0x400 + (stranger and 0x8 or 0x2), 0, 1, spell, 2, "BUFF" }
      event("COMBAT_LOG_EVENT_UNFILTERED")
    end
  end
  local function find(t, s) for k, v in pairs(t) do if v == s or k == s or (type(v) == "table" and find(v, s)) then return true end end end
  local function as(class)
    UnitClass = function() return class, class end
    ns.char.calling, ns.char.deeds = nil, nil
    Cl.Store().since = clock - 7200
    ns.char.seedName = "calling-" .. class
    ns.World.slow = nil
  end
  -- A long stretch in one shape, in five-hour sittings (one sitting counts six hours at most).
  local function stretch(name, hrs)
    while hrs > 0 do
      local h = math.min(5, hrs)
      cast(name); clock = clock + h * 3600; Cl.CloseForm()
      hrs = hrs - h
    end
  end
  local function refresh() C.SourcesChanged(); C.Refresh(); return ns.cache.calling end
  local function habits() local t = {}; for _, h in ipairs(C.Habits(3)) do t[#t + 1] = h end return table.concat(t, " | ") end
  local samples = {}
  local function sample(class)
    local st = C.Stats()
    samples[#samples + 1] = ("=== %s ===\nHabits: %s\nLately: %s: %s\nMarks: %s: %s\nStats: calling=%s | escapes=%s | given=%s | forms=%s\nHistory:\n%s")
      :format(class, habits(), C.LatelyGlance().TI, C.LatelyGlance().TX, C.MarksGlance().TI, C.MarksGlance().TX,
        tostring(st.calling), tostring(st.escapes), tostring(st.given), tostring(st.forms), C.History())
  end

  -- Warrior: stances and the time in each, charges, a shield wall on the last legs.
  as("WARRIOR")
  cast("Battle Stance"); clock = clock + 3 * 3600
  cast("Defensive Stance"); clock = clock + 6 * 3600
  GetShapeshiftForm = function() return 0 end
  event("UPDATE_SHAPESHIFT_FORM")
  local o = refresh()
  check(o.forms[1].name == "Defensive Stance" and o.forms[1].n == 6 * 3600 and o.forms[2].n == 3 * 3600, "warrior: time in each stance")
  GetShapeshiftForm = function() return 2 end
  GetShapeshiftFormInfo = function() return "icon", "Berserker Stance", true, true end
  event("UPDATE_SHAPESHIFT_FORM"); clock = clock + 600
  check(ns.char.calling.form.name == "Berserker Stance", "warrior: a stance read from the stance bar")
  GetShapeshiftForm, GetShapeshiftFormInfo = nil, nil
  cast("Charge", 90); cast("Intercept", 30); cast("Shield Wall", 12, true); cast("Last Stand", 3)
  o = refresh()
  check(o.n.charge == 90 and o.n.intercept == 30 and o.n.shieldwallSave == 12 and o.n.laststandSave == 0 and o.n.laststand == 3,
    "warrior: charges and intercepts; a shield wall on low health is a save, a last stand at full health isn't")
  local st = C.Stats()
  check(st.calling == "90 charges; 30 intercepts" and st.escapes == "12 behind Shield Wall"
    and st.forms == "Defensive Stance 6 hours, Battle Stance 3 hours, Berserker Stance 10 minutes",
    "warrior statistics: " .. tostring(st.calling) .. " | " .. tostring(st.escapes) .. " | " .. tostring(st.forms))
  check(st.given == "None yet", "warrior: \"Given to others\" has nothing yet: " .. tostring(st.given))
  check(habits():find("defensive stance", 1, true) or habits():find("guarded stance", 1, true) or habits():find("hold a line", 1, true)
    or habits():find("defender's stance", 1, true) or habits():find("covering", 1, true), "warrior Personality: the stance most used: " .. habits())
  check(C.MarksGlance().TI == "Hard Pressed", "warrior Marks: just through a stand: " .. C.MarksGlance().TI)
  check(C.LatelyGlance().TI == "A Narrow Escape" and C.LatelyGlance().TX:find("shield wall", 1, true), "warrior Lately: " .. C.LatelyGlance().TX)
  local h = C.History()
  check(h:find("charge", 1, true) and h:find("shield wall", 1, true), "warrior History: charges and the shield wall")
  sample("WARRIOR")

  -- Rogue: pockets picked (with the coin), locks, a Vanish in time, poisons (not those mixed at the trade).
  as("ROGUE")
  for _ = 1, 60 do
    cast("Pick Pocket"); event("LOOT_OPENED")
    event("CHAT_MSG_MONEY", "You loot 3 Silver, 40 Copper")
    event("CHAT_MSG_LOOT", "You receive loot: |cffffffff|Hitem:1::|h[Shiny Bauble]|h|r.")
  end
  cast("Pick Lock", 30); cast("Vanish", 6, true); cast("Vanish", 4)
  cast("Instant Poison II", 55)
  event("TRADE_SKILL_SHOW"); cast("Deadly Poison", 10); event("TRADE_SKILL_CLOSE")
  o = refresh()
  check(o.n.pockets == 60 and o.n.pocketCoin == 60 * 340 and o.n.pocketItems == 60, "rogue: pockets picked, coin and things lifted")
  check(o.n.locks == 30 and o.n.vanishSave == 6 and o.n.poisons == 55, "rogue: locks, vanishings in time, poisons (not those mixed at the trade)")
  st = C.Stats()
  check(st.calling == "60 pockets picked for 2 gold; 30 locks picked; 55 poisons applied" and st.escapes == "6 by Vanish" and st.forms == "None yet",
    "rogue statistics: " .. tostring(st.calling) .. " | " .. tostring(st.escapes))
  check(#C.Habits(3) >= 2, "rogue Personality: habits from the counts: " .. habits())
  local h1, h2 = C.Habits(3)[1], C.Habits(3)[2]
  check(h1:match("^(%a+)") ~= h2:match("^(%a+)"), "the calling's two habits don't open the same way: " .. habits())
  local mk = C.MarksGlance().TI
  check(mk == "Light Fingers" or mk == "Poison-Stained", "rogue Marks: " .. mk)
  sample("ROGUE")

  -- Hunter: beasts tamed (by family), feigned deaths, traps, tracking.
  as("HUNTER")
  local pet = {}
  UnitExists = function(u) return u == "pet" and pet.name ~= nil end
  UnitName = function(u) if u == "pet" then return pet.name end return "Aldric" end
  UnitCreatureFamily = function() return pet.family end
  cast("Feign Death", 6, true); clock = clock + 60
  for _, b in ipairs({ { "Grimtooth", "Wolf" }, { "Snort", "Boar" }, { "Shadow", "Cat" }, { "Clack", "Crab" }, { "Ash", "Cat" } }) do
    cast("Tame Beast"); pet.name, pet.family = b[1], b[2]; event("UNIT_PET", "player")
    clock = clock + 60
  end
  cast("Freezing Trap", 30); cast("Immolation Trap", 30); cast("Track Beasts", 70); cast("Track Humanoids", 5)
  o = refresh()
  check(o.n.tames == 5 and o.beasts[5].family == "Cat" and o.beasts[1].name == "Grimtooth" and o.n.traps == 60 and o.tracks[1].name == "Beasts",
    "hunter: beasts tamed by family, traps, tracking")
  st = C.Stats()
  check(st.calling == "5 beasts tamed, the latest a cat; 60 traps laid" and st.escapes == "6 by Feign Death", "hunter statistics: " .. tostring(st.calling))
  check(habits():find("beasts", 1, true) and not habits():find("{", 1, true), "hunter Personality: " .. habits())
  check(C.LatelyGlance().TI == "A New Companion" and C.LatelyGlance().TX:find("a cat", 1, true), "hunter Lately: " .. C.LatelyGlance().TX)
  h = C.History()
  check(h:find(" a cat", 1, true) and (h:find("tamed five beasts of four different kinds", 1, true) or h:find("won over five wild beasts, the latest a cat", 1, true)),
    "hunter History: the latest taming is news, the count is the record")
  sample("HUNTER")
  pet = {}

  -- Mage: portals for a group, conjured food handed over, Polymorphs, Blinks out of trouble.
  as("MAGE")
  cast("Blink", 21, true); clock = clock + 60
  GetNumGroupMembers = function() return 5 end
  cast("Portal: Stormwind", 12)
  GetNumGroupMembers = function() return 0 end
  cast("Teleport: Ironforge", 3); cast("Conjure Water", 110); cast("Polymorph: Pig", 55)
  local trade = { "Conjured Purified Water", "icon", 20 }
  GetTradePlayerItemInfo = function(i) if i == 1 then return unpack(trade) end end
  for _ = 1, 3 do event("TRADE_ACCEPT_UPDATE", 1, 1) end
  event("TRADE_ACCEPT_UPDATE", 1, 0)
  GetTradePlayerItemInfo = nil
  o = refresh()
  check(o.n.portals == 12 and o.n.portalOthers == 48 and o.dests[1].name == "Stormwind" and o.n.teleports == 3, "mage: portals and who went through")
  check(o.n.feeds == 60 and o.n.conjured == 110 and o.n.polymorph == 55 and o.n.blinkSave == 21, "mage: conjured food given, Polymorphs, Blinks")
  st = C.Stats()
  check(st.calling == "12 portals; 3 teleports; 55 Polymorphs" and st.given == "48 travellers sent; 60 conjured meals" and st.escapes == "21 by Blink",
    "mage statistics: " .. tostring(st.calling) .. " | " .. tostring(st.given))
  check(C.LatelyGlance().TI == "Opened the Way" or C.LatelyGlance().TI == "Bread and Water", "mage Lately: " .. C.LatelyGlance().TI)
  check(C.MarksGlance().TI == "Freshly Conjured", "mage Marks: " .. C.MarksGlance().TI)
  sample("MAGE")

  -- Warlock: summonings, soulstones on others, demons by kind, healthstones made and handed over.
  as("WARLOCK")
  cast("Ritual of Summoning", 12); cast("Summon Voidwalker", 25); cast("Summon Imp", 3); cast("Create Healthstone (Major)", 22)
  trade = { "Major Healthstone", "icon", 1 }
  GetTradePlayerItemInfo = function(i) if i == 1 then return unpack(trade) end end
  for _ = 1, 6 do event("TRADE_ACCEPT_UPDATE", 1, 1) end
  GetTradePlayerItemInfo = nil
  cl("SPELL_AURA_APPLIED", "Soulstone Resurrection", 6)
  cl("SPELL_AURA_APPLIED", "Soulstone Resurrection", 1, false, "Player-1-0001")   -- on themselves: not counted
  o = refresh()
  check(o.n.rituals == 12 and o.demons[1].name == "Voidwalker" and o.n.healthstones == 22 and o.n.stonesGiven == 6 and o.n.soulstone == 6,
    "warlock: summonings, demons, healthstones, soulstones on others only")
  st = C.Stats()
  check(st.calling == "12 summonings; 22 healthstones; 28 demons called, most often the Voidwalker" and st.given == "6 soulstones; 6 healthstones handed over",
    "warlock statistics: " .. tostring(st.calling) .. " | " .. tostring(st.given))
  check(C.MarksGlance().TI == "Brimstone", "warlock Marks: " .. C.MarksGlance().TI)
  check(not find(ns.char.calling, "Wanderer1") and not find(ns.char.calling, "Player-9-1"), "no other player is kept, by name or ID")
  sample("WARLOCK")

  -- Priest: strangers raised, shields and Fortitude on others, Mind Control.
  as("PRIEST")
  cl("SPELL_RESURRECT", "Resurrection", 8, true)
  cl("SPELL_AURA_APPLIED", "Power Word: Shield", 120)
  cl("SPELL_AURA_APPLIED", "Power Word: Fortitude", 40, true)
  log = { 0, "SPELL_AURA_APPLIED", false, "Player-1-0001", "Aldric", 0, 0, "Creature-1", "Kobold", 0xa48, 0, 1, "Power Word: Shield", 2, "BUFF" }
  event("COMBAT_LOG_EVENT_UNFILTERED")
  cast("Mind Control", 25)
  o = refresh()
  check(o.n.rez == 8 and o.n.rezStrangers == 8 and o.n.pws == 120 and o.n.fort == 40 and o.n.mindcontrol == 25, "priest: strangers raised, shields, Fortitude, Mind Control (not on a creature)")
  st = C.Stats()
  check(st.given == "8 raised, all of them strangers; 120 shields; 40 Fortitudes, all of them on strangers" and st.calling == "25 Mind Controls", "priest statistics: " .. tostring(st.given))
  local hb = habits()
  local said = false
  for _, l in ipairs(W.CALLING.HABIT.rez_strangers) do if hb:find((U.Pron(l:gsub("{strangers}", "eight"))), 1, true) then said = true end end
  check(said, "priest Personality: strangers raised: " .. hb)
  check(C.LatelyGlance().TI == "Raised the Fallen", "priest Lately: " .. C.LatelyGlance().TX)
  check(C.History():find("eight strangers", 1, true), "priest History: strangers raised")
  sample("PRIEST")

  -- Shaman: totems by element, Ghost Wolf time, Reincarnation (an ankh gone), Ancestral Spirit.
  as("SHAMAN")
  cast("Searing Totem", 50); cast("Stoneskin Totem", 120); cast("Healing Stream Totem", 40)
  stretch("Ghost Wolf", 11)
  local ankh, dead = 5, false
  GetItemCount = function() return ankh end
  UnitIsDeadOrGhost = function() return dead end
  for _ = 1, 3 do
    dead = true; event("PLAYER_DEAD"); ankh = ankh - 1; dead = false; event("PLAYER_ALIVE"); clock = clock + 120
  end
  dead = true; event("PLAYER_DEAD"); event("RESURRECT_REQUEST", "x"); dead = false; event("PLAYER_ALIVE")   -- raised by someone: not counted
  UnitIsDeadOrGhost = keepAPI.UnitIsDeadOrGhost
  cl("SPELL_RESURRECT", "Ancestral Spirit", 20)
  o = refresh()
  check(o.n.totems == 210 and o.totems[1].name == "earth" and o.n.reincarnation == 3 and o.n.ancestral == 20, "shaman: totems by element, Reincarnation, Ancestral Spirit")
  st = C.Stats()
  check(st.calling == "210 totems (120 earth, 50 fire, 40 water)" and st.escapes == "3 by Reincarnation" and st.forms == "Ghost Wolf 11 hours",
    "shaman statistics: " .. tostring(st.calling) .. " | " .. tostring(st.forms))
  check(habits():find("earth", 1, true) or habits():find("ghost wolf", 1, true) or habits():find("spirits", 1, true), "shaman Personality: " .. habits())
  sample("SHAMAN")
  GetItemCount = keepAPI.GetItemCount

  -- Paladin: blessings on others (strangers among them), Redemption, Lay on Hands, Divine Intervention.
  as("PALADIN")
  cl("SPELL_AURA_APPLIED", "Blessing of Might", 170)
  cl("SPELL_AURA_APPLIED", "Greater Blessing of Kings", 40, true)
  cl("SPELL_RESURRECT", "Redemption", 22)
  cl("SPELL_HEAL", "Lay on Hands", 3); cl("SPELL_HEAL", "Flash of Light", 50)
  cast("Lay on Hands", 3); cast("Divine Intervention")
  o = refresh()
  check(o.n.blessing == 210 and o.n.blessingStrangers == 40 and o.n.redemption == 22 and o.n.lohOthers == 3 and o.n.intervention == 1,
    "paladin: blessings, Redemption, Lay on Hands on others, Divine Intervention")
  st = C.Stats()
  check(st.given == "22 raised; 210 blessings, 40 of them on strangers; 3 Lays on Hands on others" and st.calling == "1 Divine Intervention",
    "paladin statistics: " .. tostring(st.given) .. " | " .. tostring(st.calling))
  check(C.LatelyGlance().TI == "A Sacrifice" or C.LatelyGlance().TI == "Laid on Hands", "paladin Lately: " .. C.LatelyGlance().TI)
  check(C.History():find("Divine Intervention", 1, true) or C.History():find("laid down", 1, true), "paladin History: the sacrifice")
  sample("PALADIN")

  -- Druid: time in each shape, Rebirth, Innervate and Thorns on others.
  as("DRUID")
  stretch("Cat Form", 12); stretch("Bear Form", 2); stretch("Dire Bear Form", 1)
  cl("SPELL_RESURRECT", "Rebirth", 6); cl("SPELL_AURA_APPLIED", "Innervate", 22); cl("SPELL_AURA_APPLIED", "Thorns", 110)
  o = refresh()
  check(o.n.rebirth == 6 and o.n.innervate == 22 and o.n.thorns == 110 and o.forms[1].name == "Cat Form", "druid: shapes, Rebirth, Innervate, Thorns")
  st = C.Stats()
  check(st.forms == "Cat Form 12 hours, Bear Form 2 hours, Dire Bear Form 1 hour" and st.given == "6 Rebirths; 22 Innervates; 110 Thorns" and st.calling == "None yet",
    "druid statistics: " .. tostring(st.forms) .. " | " .. tostring(st.given))
  check(habits():find("cat", 1, true) or habits():find("Rebirth", 1, true) or habits():find("Innervate", 1, true), "druid Personality: " .. habits())
  sample("DRUID")

  -- Death knight: Death Grip, ghouls, presences.
  as("DEATHKNIGHT")
  stretch("Blood Presence", 11)
  cast("Death Grip", 110); cast("Raise Dead", 60)
  o = refresh()
  st = C.Stats()
  check(st.calling == "110 Death Grips; 60 ghouls raised" and st.forms == "Blood Presence 11 hours", "death knight statistics: " .. tostring(st.calling))
  check(#C.Habits(3) >= 1, "death knight Personality: " .. habits())
  sample("DEATHKNIGHT")

  -- Another class's work isn't told: a priest's record read as a warrior's says nothing.
  as("PRIEST")
  cl("SPELL_RESURRECT", "Resurrection", 8, true); cast("Portal: Stormwind", 3)
  UnitClass = function() return "WARRIOR", "WARRIOR" end
  ns.World.slow = nil
  refresh()
  local wl = C.LatelyGlance().TI
  check(wl ~= "Raised the Fallen" and wl ~= "Opened the Way" and not C.History():find("strangers", 1, true), "another class's acts aren't told as this one's: " .. wl)

  -- Every line fills its tags with any pronouns, and none is banned.
  local fillers = { n = "two", times = "twice", beast = "a wolf", kinds = "wolves", demon = "an imp", track = "beasts", dest = "Stormwind",
    zone = "Westfall", others = "four", form = "Cat Form", hours = "two hours", strangers = "two", given = "two", escape = "Vanished", kindsN = "two", latest = "a cat" }
  local bad = {}
  for _, pron in ipairs({ "she/her", "they/them", "he/him" }) do
    ns.TRP.CustomPronouns = function() return pron end
    local function scan(v, path)
      if type(v) == "string" then
        local line = U.Pron((v:gsub("{(%a+)}", function(k) return fillers[k] end)))
        if line:find("[{}]") then bad[#bad + 1] = path .. ": " .. line end
      elseif type(v) == "table" then for k, x in pairs(v) do scan(x, path .. "." .. tostring(k)) end end
    end
    scan(W.CALLING, "CALLING")
  end
  ns.TRP.CustomPronouns = nil
  check(#bad == 0, "every calling line fills its tags: " .. table.concat(bad, " | "))
  local thin = {}
  for _, part in ipairs({ "HABIT", "EVENT" }) do
    for k, list in pairs(W.CALLING[part]) do if #list < 4 then thin[#thin + 1] = part .. "." .. k end end
  end
  for k, spec in pairs(W.CALLING.LATELY) do if #spec[3] < 4 then thin[#thin + 1] = "LATELY." .. k end end
  for k, spec in pairs(W.CALLING.MARK) do if #spec[3] < 4 then thin[#thin + 1] = "MARK." .. k end end
  check(#thin == 0, "every calling line has four ways or more: " .. table.concat(thin, ", "))
  for _, st2 in ipairs(Cl.STATS) do
    check(ns.UI.TIPS["fields.stat_" .. st2.key] and ns.db.fields["stat_" .. st2.key] == true and ns.TRP.FIELDS["stat_" .. st2.key],
      "the " .. st2.label .. " statistic has a switch, a tooltip and a field")
  end

  if os.getenv("SAMPLES") then print("\n" .. table.concat(samples, "\n\n")) end

  for _, k in ipairs(apiNames) do _G[k] = keepAPI[k] end
  RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB = keep[1], keep[2], keep[3]
  ns.char.deeds, ns.char.finds, ns.char.lastFight, ns.char.milestones, ns.char.calling, ns.char.seedName = keep[4], keep[5], keep[6], keep[7], keep[8], keep[9]
  ns.char.company, ns.char.casts = keep[10], keep[11]
  ns.World.SetContext("none")
  ns.World.slow = nil
  C.SourcesChanged(); C.Refresh()
end

-- The road, land by land (Sources/Road.lua): a journey played through the game's own events,
-- then told in History, Lately and the "Longest stay" statistic.
do
  local R, C, D = ns.Sources.Road, ns.Compose, ns.Sources.Deeds
  local keep = { NOW = NOW, road = ns.char.road, deeds = ns.char.deeds, life = ns.char.life, UnitLevel = UnitLevel,
    IsInInstance = IsInInstance, GetInstanceInfo = GetInstanceInfo, UnitIsAFK = UnitIsAFK, zone = state.zone, sub = state.sub,
    resting = state.resting, rpgd = RPGDialogueCharDB, chron = ChronicleCharDB, seen = ns.char.seen.zones,
    journal = deepcopy(ns.char.journal), days = deepcopy(ns.char.days), mood = deepcopy(ns.char.mood), seasons = deepcopy(ns.char.seasons) }
  RPGDialogueCharDB, ChronicleCharDB = nil, nil
  ns.char.road, ns.char.deeds = nil, nil
  ns.char.seen.zones = {}
  ns.char.life = ns.char.life or {}
  ns.char.life.close = { n = 0 }
  local lvl = 6
  UnitLevel = function() return lvl end
  UnitIsAFK = function() return false end
  local inside
  IsInInstance = function() if inside then return true, "party" end return false, "none" end
  GetInstanceInfo = function() return inside end
  local function go(zone, sub, rest)
    state.zone, state.sub, state.resting = zone, sub or zone, rest or false
    event("ZONE_CHANGED_NEW_AREA")
    event("ZONE_CHANGED")
  end
  local function play(seconds)
    for _ = 1, math.floor(seconds / 30) do NOW = NOW + 30; R.Tick() end
  end
  local function level(n) lvl = n; event("PLAYER_LEVEL_UP", n) end
  local function sleep(seconds) NOW = NOW + seconds; R.Tick() end
  local function quests(zone, list) for _, q in ipairs(list) do D.Quest(q, nil, zone, NOW) end end
  NOW = NOW + 86400
  R.Store()
  -- Elwynn: two hours, levels six to ten, the kobolds at Echo Ridge.
  go("Elwynn Forest", "Northshire Valley")
  play(3600); level(7); level(8); play(1800); level(9); level(10); play(1800)
  quests("Elwynn Forest", { "Kobold Camp Cleanup", "Investigate Echo Ridge", "Skirmish at Echo Ridge" })
  -- Stormwind, often, between everything else.
  local function city() go("Stormwind City", "Trade District", true); play(600) end
  city()
  -- Westfall: six days, three hours a day, levels eleven to seventeen, the Defias, the Deadmines.
  lvl = 10
  go("Westfall", "Sentinel Hill", true)
  event("ZONE_CHANGED")
  for d = 1, 6 do
    play(3 * 3600)
    level(10 + d)
    if d == 2 or d == 4 then event("PLAYER_DEAD") end
    if d < 6 then sleep(21 * 3600) end
  end
  quests("Westfall", { "Red Leather Bandanas", "The People's Militia", "Patrolling Westfall", "The Killing Fields" })
  inside = "The Deadmines"; event("ZONE_CHANGED_NEW_AREA")
  event("ENCOUNTER_END", 1, "Edwin VanCleef", 1, 5, 1)
  inside = nil
  go("Westfall", "Moonbrook")
  play(1200)
  city()
  -- The Wetlands: a look, and away.
  NOW = NOW + 3600
  go("Wetlands", "Menethil Harbor"); play(600)
  NOW = NOW + 3600
  city()
  -- Duskwood: four hours, a few jobs, two close calls.
  lvl = 20
  NOW = NOW + 3600
  go("Duskwood", "Darkshire", true); play(2 * 3600); level(21); play(3600); level(22); play(3600)
  quests("Duskwood", { "The Night Watch", "Wolves at Our Heels", "The Hermit" })
  for _ = 1, 2 do ns.char.life.close.n = ns.char.life.close.n + 1; event("PLAYER_REGEN_ENABLED") end
  -- AFK and fights don't count.
  local before = ns.char.road.zones.Duskwood.secs
  UnitIsAFK = function() return true end
  play(600)
  UnitIsAFK = function() return false end
  state.combat = true
  NOW = NOW + 30; R.Tick()
  state.combat = false
  check(ns.char.road.zones.Duskwood.secs == before, "the road clock skips time away from the keyboard and in fights")
  for _ = 1, 3 do NOW = NOW + 3600; go("Elwynn Forest", "Goldshire"); play(300); NOW = NOW + 3600; city() end
  -- A month in Stranglethorn, then back to Westfall.
  lvl = 30
  go("Stranglethorn Vale", "Booty Bay", true)
  for _ = 1, 5 do play(2 * 3600); sleep(5 * 86400) end
  NOW = NOW + 3600
  go("Westfall", "Sentinel Hill", true)
  play(1800)
  C.SourcesChanged(); C.Refresh()
  local road = ns.cache.road
  local wf = road.byName.Westfall
  check(wf and wf.visits == 2 and wf.ups == 6 and wf.deaths == 2 and wf.quests == 4 and wf.story and wf.story.id == "defias"
    and wf.dungeons[1] and wf.dungeons[1].name == "The Deadmines" and wf.bosses[1] and wf.bosses[1].name == "Edwin VanCleef",
    "the road keeps each land's visits, levels, deaths, jobs, storyline, dungeon and master: " .. tostring(wf and wf.visits) .. "/"
    .. tostring(wf and wf.ups) .. "/" .. tostring(wf and wf.deaths) .. "/" .. tostring(wf and wf.quests))
  check(wf.sub == "Sentinel Hill" and wf.town == "Sentinel Hill" and wf.wall > 5 * 86400, "and its subzones, towns and the days the stay lasted")
  check(road.byName.Duskwood.close == 2 and road.byName["Stormwind City"].visits == 6, "close calls by land; Stormwind visited six times: " .. road.byName.Duskwood.close .. "/" .. road.byName["Stormwind City"].visits)
  check(road.back and road.back.zone == "Westfall" and road.back.away > 25 * 86400, "back in Westfall after a month away")
  check(not road.byName["The Deadmines"], "a dungeon isn't a land on the road")
  local story = C.RoadStory("Aldric")
  print("\nThe road:\n" .. tostring(story))
  story = story or ""
  check(story:find("Westfall", 1, true) and story:find("Elwynn Forest", 1, true) and story:find("Duskwood", 1, true)
    and story:find("Stranglethorn", 1, true), "the road tells the lands that mattered")
  local wfAt, elAt = story:find("Westfall", 1, true), story:find("Elwynn Forest", 1, true)
  check(elAt and wfAt and elAt < wfAt, "in the order they were reached")
  check(story:find("Defias trouble", 1, true) and not story:find("Defias trouble in Westfall", 1, true), "with the storyline worked on there")
  check(story:find("Aldric", 1, true) and (story:find("twice", 1, true)), "and how often they fell there")
  check(story:find("ten to seventeen", 1, true) or story:find("level ten", 1, true), "and the levels while there")
  check(story:find("Deadmines", 1, true) and story:find("Edwin VanCleef", 1, true), "and the dungeon and master")
  check(not story:find("Wetlands", 1, true), "four lands leave room for only two more lines (the land left at once goes first)")
  do
    local dz = ns.char.road.zones.Duskwood
    ns.char.road.zones.Duskwood = nil
    C.SourcesChanged(); C.Refresh()
    local three = C.RoadStory("Aldric") or ""
    check(three:find("the Wetlands", 1, true), "with three, the land left quickly: " .. three)
    ns.char.road.zones.Duskwood = dz
    C.SourcesChanged(); C.Refresh()
  end
  check(story:find("Westfall lately", 1, true) or story:find("Westfall this week", 1, true) or story:find("Westfall again", 1, true)
    or story:find("leaving it", 1, true), "back in Westfall after a month away")
  check(story:find("Stormwind City", 1, true), "the land they keep coming back to")
  check(not story:find("{", 1, true) and not story:find("  ", 1, true) and not story:find(" ,", 1, true) and not story:find(",,", 1, true),
    "the road reads cleanly")
  local hist = C.History()
  check(hist:find(story, 1, true), "History tells the road after the roots")
  local g = C.LatelyGlance()
  check(g.TI == "Back Again" and g.TX:find("Westfall", 1, true) and g.TX:find("month", 1, true), "Lately: back in Westfall after a month: " .. g.TX)
  local st = C.Stats()
  check(st.longest and st.longest:find("^Westfall, 18 hours over 2 visits"),
    "the Longest stay statistic: " .. tostring(st.longest))
  check(ns.TRP.FIELDS.stat_longest ~= nil and ns.db.fields.stat_longest == true and ns.UI.TipFor({ path = { "fields", "stat_longest" } }),
    "Longest stay has its own switch, on by default, with a tooltip")
  -- Every variant reads cleanly, with every pronoun.
  local oldPron, oldSeed = ns.TRP.CustomPronouns, ns.char.seedName
  local bad = {}
  for i = 1, 12 do
    ns.char.seedName = "road" .. i
    ns.TRP.CustomPronouns = function() return ({ "she/her", "he/him", "they/them" })[i % 3 + 1] end
    local s = C.RoadStory("Aldric") or ""
    if s:find("{", 1, true) or s:find(" ,", 1, true) or s:find("%.%.") or s:find("they has") or s:find("she have") then bad[#bad + 1] = s end
    if os.getenv("SAMPLES") and i <= 4 then print("\nThe road (" .. i .. "):\n" .. s) end
  end
  check(#bad == 0, "every way of telling the road reads cleanly: " .. table.concat(bad, " | "))
  ns.TRP.CustomPronouns, ns.char.seedName = oldPron, oldSeed
  -- Moving on: new to a land after days somewhere else.
  go("Duskwood", "Raven Hill"); play(600)
  go("Hillsbrad Foothills", "Southshore", true); play(600)
  C.SourcesChanged(); C.Refresh()
  local mv = C.RoadLately()
  check(#mv == 0 or mv[1].g.TI ~= "Moving On", "a short stay isn't moving on")
  ns.char.road.left = { zone = "Westfall", t = NOW - 60, stay = 3 * 86400, secs = 5 * 3600 }
  C.SourcesChanged(); C.Refresh()
  mv = C.RoadLately()
  check(mv[1] and mv[1].g.TI == "Moving On" and mv[1].g.TX:find("Hillsbrad", 1, true) and mv[1].g.TX:find("Westfall", 1, true),
    "Lately: moving on after a long stay: " .. tostring(mv[1] and mv[1].g.TX))
  -- Bounded: past the cap the least visited land goes, never the one they're in.
  for i = 1, 70 do ns.char.road.cur = nil; R.Arrive("Land " .. i); NOW = NOW + 60 end
  local n = ns.U.Count(ns.char.road.zones)
  check(n <= R.CAP_ZONES and ns.char.road.zones["Land 70"] and ns.char.road.zones.Westfall, "the road keeps at most " .. R.CAP_ZONES .. " lands, the least visited dropped: " .. n)
  NOW = keep.NOW
  ns.char.road, ns.char.deeds, ns.char.life, ns.char.seen.zones = keep.road, keep.deeds, keep.life, keep.seen
  UnitLevel, IsInInstance, GetInstanceInfo, UnitIsAFK = keep.UnitLevel, keep.IsInInstance, keep.GetInstanceInfo, keep.UnitIsAFK
  state.zone, state.sub, state.resting = keep.zone, keep.sub, keep.resting
  RPGDialogueCharDB, ChronicleCharDB = keep.rpgd, keep.chron
  ns.char.journal, ns.char.days, ns.char.mood, ns.char.seasons = keep.journal, keep.days, keep.mood, keep.seasons
  C.SourcesChanged(); C.Refresh()
end

-- Dungeon and raid runs as stories (Sources/Delves.lua, Runs.lua): runs simulated from game
-- events, with wipes, deaths, loot, an early leave and a full clear, then the writing.
do
  local C, Dv, R, W = ns.Compose, ns.Sources.Delves, ns.Runs, ns.Words
  local saved = { IsInInstance = IsInInstance, GetInstanceInfo = GetInstanceInfo, UnitName = UnitName, UnitGUID = UnitGUID,
    UnitClass = UnitClass, IsInGroup = IsInGroup, IsInRaid = IsInRaid, GetNumGroupMembers = GetNumGroupMembers,
    CL = CombatLogGetCurrentEventInfo, zone = state.zone, sub = state.sub, delves = ns.char.delves, deeds = ns.char.deeds }
  ns.char.delves = nil
  C.SourcesChanged(); C.Refresh()   -- Social Diary friends known (Mirelle)
  local party = { party1 = { "Mirelle", "Player-1-0002", "WARRIOR" }, party2 = { "Tobb", "Player-1-0003", "MAGE" },
    party3 = { "Hesk", "Player-1-0004", "MAGE" }, party4 = { "Quill", "Player-1-0005", "ROGUE" } }
  UnitName = function(u) return party[u] and party[u][1] or "Aldric" end
  UnitGUID = function(u) if party[u] then return party[u][2] end return "Player-1-0001" end
  UnitClass = function(u) if party[u] then return party[u][3], party[u][3] end return "Priest", "PRIEST" end
  IsInGroup = function() return true end
  IsInRaid = function() return false end
  GetNumGroupMembers = function() return 5 end
  local inside, place, kind = false, "The Deadmines", "party"
  IsInInstance = function() if inside then return true, kind end return false, "none" end
  GetInstanceInfo = function() return place end
  local log
  CombatLogGetCurrentEventInfo = function() return unpack(log) end
  local function died(guid, name) log = { 0, "UNIT_DIED", false, nil, nil, 0, 0, guid, name, 0x514 }; event("COMBAT_LOG_EVENT_UNFILTERED") end
  local function go(where, k) inside, place, kind = true, where, k or "party"; state.zone = where; event("ZONE_CHANGED_NEW_AREA") end
  local function out() inside = false; state.zone = "Westfall"; event("ZONE_CHANGED_NEW_AREA") end
  local function kill(boss) event("ENCOUNTER_START", 1, boss, 1, 5); event("ENCOUNTER_END", 1, boss, 1, 5, 1) end
  local function wipe(boss, deaths)
    event("ENCOUNTER_START", 1, boss, 1, 5)
    for k = 1, deaths or 0 do local u = party["party" .. (k % 4 + 1)]; died(u[2], u[1]) end
    event("ENCOUNTER_END", 1, boss, 1, 5, 0)
  end
  local function d() return ns.char.delves end

  -- A death outside a dungeon is nothing to the run record, and nothing is going on yet.
  died("Player-1-0002", "Mirelle")
  check(d() == nil or d().cur == nil, "the combat log is ignored outside a dungeon")
  -- 1. The Deadmines with four others: Mr. Smite throws them back twice and takes two, then a full clear... nearly.
  go("The Deadmines")
  check(d().cur and d().cur.place == "The Deadmines" and d().cur.size == 5, "a run starts on entering, with the group's size")
  check(d().cur.classes.MAGE == 2 and d().cur.classes.WARRIOR == 1 and d().cur.friends and d().cur.friends[1] == "Mirelle", "classes counted; only a Social Diary friend kept by name")
  kill("Rhahk'Zor"); kill("Sneed"); kill("Gilnid")
  wipe("Mr. Smite", 2); wipe("Mr. Smite", 0)
  kill("Mr. Smite")
  log = { 0, "SPELL_DAMAGE", false, "Creature-1", "Defias", 0, 0, "Player-1-0002", "Mirelle", 0, 0, 100 }; event("COMBAT_LOG_EVENT_UNFILTERED")
  died("Creature-0-1-0-1-99-1", "Defias Miner")   -- not one of the group
  event("CHAT_MSG_LOOT", "You receive loot: |cff0070dd|Hitem:5191::|h[Cruel Barb]|h|r.")
  event("CHAT_MSG_LOOT", "You receive loot: |cff1eff00|Hitem:2::|h[Green Thing]|h|r.")
  event("CHAT_MSG_LOOT", "Tobb receives loot: |cffa335ee|Hitem:3::|h[Someone Else's Epic]|h|r.")
  kill("Captain Greenskin"); kill("Edwin VanCleef")
  Dv.Died(true)
  local cur = d().cur
  check(cur.wipes == 2 and cur.tries["Mr. Smite"] == 2 and cur.lostTo["Mr. Smite"] == 2, "wipes from ENCOUNTER_END success 0, and who was lost to which master")
  check(cur.deaths == 2 and cur.mine == 1, "group deaths counted from UNIT_DIED (only the group), the character's own apart")
  check(#cur.loot == 1 and cur.loot[1].name == "Cruel Barb" and cur.loot[1].q == 3, "fine loot received inside, not plain pieces or others' rolls")
  check(#cur.bosses == 6 and cur.bosses[4].name == "Mr. Smite" and cur.bosses[4].tries == 2, "masters in order, with the tries it took")
  -- Out to release and run back: the same run.
  out()
  check(d().cur and d().cur.out, "stepping out doesn't end the run at once")
  go("The Deadmines")
  check(d().cur and not d().cur.out and #d().runs == 0, "back in soon: the same run")
  out()
  d().cur.out = NOW - Dv.AWAY - 5
  Dv.Settle()
  local r1 = d().runs[1]
  check(r1 and r1.full and r1.firstClear and r1.got == 6 and r1.of == 6, "a full clear of the known masters, the first there")
  check(d().places["The Deadmines"].clears == 1 and d().places["The Deadmines"].wipes == 2, "totals per place")
  -- 2. Shadowfang Keep, left early after two masters.
  go("Shadowfang Keep")
  kill("Rethilgore"); kill("Razorclaw the Butcher")
  out(); d().cur.out = NOW - Dv.AWAY - 5; Dv.Settle()
  local r2 = d().runs[2]
  check(r2 and not r2.full and r2.got == 2 and r2.of == 8 and r2.standing == "Baron Silverlaine", "left early: how far they got, and the next master standing")
  -- 3. The Scarlet Monastery's Library, by wing.
  go("Scarlet Monastery")
  kill("Houndmaster Loksey"); kill("Arcanist Doan")
  out(); d().cur.out = NOW - Dv.AWAY - 5; Dv.Settle()
  check(d().runs[3].full and d().runs[3].wing == "the Library", "a wing cleared counts as a full clear of it")
  -- 4. Molten Core in a raid: Magmadar throws them back three times and stands.
  GetNumGroupMembers = function() return 40 end
  go("Molten Core", "raid")
  kill("Lucifron"); wipe("Magmadar", 3); wipe("Magmadar", 1); wipe("Magmadar", 0)
  -- Entering somewhere else ends the run at once.
  go("The Deadmines")
  check(#d().runs == 4 and d().runs[4].place == "Molten Core" and d().runs[4].wipes == 3, "entering another place ends the run before")
  kill("Rhahk'Zor")
  out(); d().cur.out = NOW - Dv.AWAY - 5; Dv.Settle()
  go("The Deadmines"); kill("Rhahk'Zor"); kill("Sneed"); out(); d().cur.out = NOW - Dv.AWAY - 5; Dv.Settle()
  GetNumGroupMembers = function() return 5 end
  -- Ages, so the story has a when: the full clear last week, the rest older.
  for i, r in ipairs(d().runs) do r.stop = NOW - (#d().runs - i + 1) * 86400 * 9; r.start = r.stop - 3600 end
  d().runs[1].stop, d().runs[1].start = NOW - 8 * 86400, NOW - 8 * 86400 - 3600
  d().places["The Deadmines"].firstClear = d().runs[1].stop
  C.SourcesChanged(); C.Refresh()
  local hist = C.History()
  print("\n--- History with dungeon runs ---\n" .. hist)
  check(hist:find("Mr. Smite", 1, true) and hist:find("Cruel Barb", 1, true) and hist:find("Mirelle", 1, true), "History tells the run as a story: master, loot, a friend by name")
  check(not hist:find("Tobb", 1, true) and not hist:find("Hesk", 1, true) and not hist:find("Quill", 1, true), "other players in the run are never named")
  check(hist:find("Magmadar", 1, true), "the hardest-fought master")
  check(hist:find("Shadowfang Keep", 1, true) or hist:find("Molten Core", 1, true), "a place left unfinished")
  local any = false
  for _, l in ipairs(W.DELVES["The Deadmines"].lines) do if hist:find(l, 1, true) then any = true end end
  check(any, "with a line on what the place is like")
  check(not hist:gsub("{h3}[^{]*{/h3}\n?", ""):gsub("{col:%x+}", ""):gsub("{/col}", ""):find("[{}]") and not hist:find("  ", 1, true), "the story fills every tag")
  local st = C.Stats()
  check(st.deepest == "The Deadmines, all 6 masters" and st.wipes:find("^5, 3 of them to Magmadar"), "Deepest run and Wipes statistics: " .. tostring(st.deepest) .. " / " .. tostring(st.wipes))
  check(ns.TRP.FIELDS.stat_deepest and ns.TRP.FIELDS.stat_wipes and ns.db.fields.stat_deepest and ns.db.fields.stat_wipes, "the new statistics have fields and switches")
  local tips = 0
  for _, k in ipairs({ "stat_deepest", "stat_wipes" }) do if ns.UI.TipFor({ path = { "fields", k } }) then tips = tips + 1 end end
  check(tips == 2, "and tooltips")
  -- The place they keep going back to (three runs into the Deadmines).
  check(hist:find("Deadmines", 1, true) and (hist:find("going back", 1, true) or hist:find("runs", 1, true) or hist:find("three times", 1, true)), "the place they keep going back to")
  -- Lately and Marks, just after a hard run.
  local last = d().runs[#d().runs]
  last.stop = NOW - 600; last.wipes = 2; last.tries = { Sneed = 2 }; last.lostTo = { Sneed = 1 }
  C.SourcesChanged(); C.Refresh()
  local lately = R.Lately(ns.cache)
  check(lately and lately.g.TI == "A Hard Run" and lately.g.TX:find("Sneed", 1, true), "Lately: a fresh, hard run: " .. tostring(lately and lately.g.TX))
  local mk = R.Mark(ns.cache)
  check(mk and mk.title == "A Hard Run" and not mk.text:find("{place}", 1, true), "Marks: after a hard run")
  last.stop = NOW - 4 * 3600
  C.SourcesChanged(); C.Refresh()
  check(R.Lately(ns.cache) == nil and R.Mark(ns.cache) == nil, "and not hours later")
  -- Every pronoun and seed reads cleanly.
  local leftovers = {}
  local oldPron = ns.TRP.CustomPronouns
  for _, pron in ipairs({ "she/her", "they/them", "he/him" }) do
    ns.TRP.CustomPronouns = function() return pron end
    for i = 1, 25 do
      ns.char.seedName = "runs" .. i
      local h = C.History()
      if h:gsub("{h3}[^{]*{/h3}\n?", ""):gsub("{col:%x+}", ""):gsub("{/col}", ""):find("[{}]") or h:find(" ,", 1, true) or h:find("%.%.") or h:find("she were") or h:find("he were") then leftovers[#leftovers + 1] = h end
      if os.getenv("SAMPLES") and i <= 3 and pron == "she/her" then
        local paras = {}
        for p in (h .. "\n\n"):gmatch("(.-)\n\n") do paras[#paras + 1] = p end
        for _, p in ipairs(paras) do if p:find("Deadmines", 1, true) or p:find("Molten", 1, true) then print("\nRuns, another voice:\n" .. p) end end
      end
    end
  end
  ns.TRP.CustomPronouns = oldPron
  ns.char.seedName = "Aldric-Forever"
  check(#leftovers == 0, "dungeon stories read cleanly in every voice: " .. (leftovers[1] or ""))
  -- Every classic dungeon and raid, Ragefire Chasm to Naxxramas, has masters and four lines or more.
  local n, thin = 0, {}
  for name, e in pairs(W.DELVES) do
    n = n + 1
    local masters = 0
    for _, w in ipairs(e.wings or { { bosses = e.bosses } }) do masters = masters + #w.bosses end
    if #e.lines < 4 or masters == 0 then thin[#thin + 1] = name end
  end
  check(n >= 26 and #thin == 0 and W.DELVES["Ragefire Chasm"] and W.DELVES["Naxxramas"], "every classic dungeon and raid has its masters and four lines (" .. n .. "): " .. table.concat(thin, ", "))
  -- Bounded: only the last 40 runs are kept.
  for i = 1, 45 do go("Ragefire Chasm"); kill("Oggleflint"); out(); d().cur.out = NOW - Dv.AWAY - 5; Dv.Settle() end
  check(#d().runs == Dv.KEEP and d().places["Ragefire Chasm"].runs == 45, "only the last 40 runs are kept; totals go on")
  if os.getenv("SAMPLES") then
    C.SourcesChanged(); C.Refresh()
    local s = C.Stats()
    print("\nDeepest run: " .. tostring(s.deepest) .. " | Wipes: " .. tostring(s.wipes))
  end

  IsInInstance, GetInstanceInfo, UnitName, UnitGUID = saved.IsInInstance, saved.GetInstanceInfo, saved.UnitName, saved.UnitGUID
  UnitClass, IsInGroup, IsInRaid, GetNumGroupMembers = saved.UnitClass, saved.IsInGroup, saved.IsInRaid, saved.GetNumGroupMembers
  CombatLogGetCurrentEventInfo, state.zone, state.sub = saved.CL, saved.zone, saved.sub
  event("ZONE_CHANGED_NEW_AREA")
  ns.char.delves, ns.char.deeds = saved.delves, saved.deeds
  C.SourcesChanged(); C.Refresh()
end

-- 0.23.0, the shape of their time (Sources/Seasons.lua): sessions across weeks, the hours
-- they keep, an absence and the return, festivals kept, anniversaries, a hard autumn.
do
  local C, S, W = ns.Compose, ns.Sources.Seasons, ns.Words
  local keep = { seasons = ns.char.seasons, days = ns.char.days, milestones = ns.char.milestones, journal = ns.char.journal,
    now = NOW, zone = state.zone, sub = state.sub, buffs = state.buffs, clock = GetGameTime, mood = ns.char.mood, seed = ns.char.seedName,
    others = { RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB }, own = {} }
  local function at(y, m, d, h) return os.time({ year = y, month = m, day = d, hour = h or 20 }) end
  local function refresh() C.SourcesChanged(); C.Refresh() end
  -- Total RP 3 alone, and a fresh record: nothing from the earlier tests (dated in 2026)
  -- is fresher than what's told here.
  RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB = nil, nil, nil
  for _, k in ipairs({ "deeds", "life", "self", "finds", "names", "honours", "lastFight", "company", "casts", "intent", "delves" }) do
    keep.own[k] = ns.char[k]; ns.char[k] = nil
  end
  keep.own.seen, ns.char.seen = ns.char.seen, {}
  ns.char.seasons, ns.char.days, ns.char.milestones = nil, {}, {}
  ns.char.mood = { emo = {}, t = 0 }
  -- What moved the mood, as it happened.
  local pushed, push = {}, ns.Mood.Push
  ns.Mood.Push = function(name, amount, why) pushed[#pushed + 1] = { name = name, amount = amount, why = why }; return push(name, amount, why) end
  local function moved(name, what)
    for _, m in ipairs(pushed) do if m.name == name and m.amount <= 15 and (not what or (m.why or ""):find(what, 1, true)) then return true end end
    return false
  end
  local hour = 22
  GetGameTime = function() return hour, 0 end
  -- A session: in, ticks for `hours`, out.
  local function session(hours, fn)
    S.Begin()
    for _ = 1, math.floor(hours * 60) do
      NOW = NOW + 60
      if fn then fn() end
      S.Tick(60)
    end
    S.End()
  end
  NOW = at(2025, 10, 10, 19)
  S.Store().first = NOW
  check(S.FestivalsOn(at(2025, 10, 25))[1].key == "hallowsend" and #S.FestivalsOn(at(2025, 11, 18)) == 0, "seasons: Hallow's End by the date, none in mid-November")
  check(S.FestivalsOn(at(2026, 1, 1))[1].key == "winterveil" and S.FestivalsOn(at(2026, 1, 1))[1].year == 2025, "seasons: Winter Veil across the new year belongs to its December")
  do
    local function wv(y, m, d) for _, f in ipairs(S.FestivalsOn(at(y, m, d, 12))) do if f.key == "winterveil" then return f.year end end end
    check(wv(2025, 12, 14) == nil and wv(2025, 12, 15) == 2025 and wv(2025, 12, 31) == 2025 and wv(2026, 1, 2) == 2025
      and wv(2026, 1, 3) == nil, "seasons: Winter Veil runs the 15th of December to the 2nd of January, its first and last days included")
  end
  check(S.DateWords(at(2025, 3, 3), false) == "the 3rd of March" and S.DateWords(at(2025, 3, 22), true) == "the 22nd of March, 2025"
    and S.DateWords(at(2025, 3, 11), false) == "the 11th of March", "seasons: dates in words: " .. S.DateWords(at(2025, 3, 3), false))
  do
    local got = {}
    for _, d in ipairs({ 1, 2, 12, 13, 21, 23, 31 }) do got[#got + 1] = S.DateWords(at(2025, 1, d), false):match("the (%d+%a+)") end
    check(table.concat(got, ",") == "1st,2nd,12th,13th,21st,23rd,31st", "seasons: every ordinal reads right: " .. table.concat(got, ","))
  end
  check(S.Span(11 * 86400) == "eleven days" and S.Span(21 * 86400) == "three weeks" and S.Span(400 * 86400) == "a year", "seasons: spans in words")
  -- Twelve days running, by night, the last week of them in Undercity at Hallow's End
  -- with the festival's debuff on.
  state.zone, state.sub, state.buffs = "Undercity", "The Trade Quarter", {}
  for day = 0, 11 do
    NOW = at(2025, 10, 10 + day, 19)
    session(3, function()
      if day >= 8 and NOW % 3600 == 0 then state.debuffs = { { "Tricked or Treated", "" } } end
    end)
    state.debuffs = {}
    if day == 8 then
      local jd = ns.char.journal and ns.char.journal.days[ns.Mood.Day()]
      local noted = false
      for _, e in ipairs(jd and jd.ev or {}) do if e.k == "season" and e.text:find("Hallow's End", 1, true) then noted = true end end
      check(noted, "journal: a line for the festival kept")
      local entry = ns.Journal.Compose(ns.Mood.Day())
      check(entry and entry.text:find("Hallow's End", 1, true), "journal: the day's entry tells of it: " .. tostring(entry and entry.text))
      check(moved("merry", "Hallow's End"), "mood: a little merrier for keeping a festival")
    end
  end
  local d = S.Store()
  check(#d.sessions == 12 and d.daysN == 12 and d.streak.n == 12, "seasons: twelve sessions, twelve days, twelve running: " .. #d.sessions .. "/" .. tostring(d.daysN) .. "/" .. tostring(d.streak.n))
  check(d.longest and d.longest.n >= 3 * 3600 - 60, "seasons: the longest session is kept")
  refresh()
  local se = ns.cache.seasons
  check(se.hours == "night", "seasons: abroad after dark by the game's clock: " .. tostring(se.hours))
  check(se.fests[1] and se.fests[1].key == "hallowsend" and se.fests[1].where == "Undercity", "seasons: Hallow's End kept, in Undercity")
  check(se.streak == 12, "seasons: the run of days reads back")
  local hist = C.History()
  check(hist:find("after dark", 1, true) or hist:find("night", 1, true), "History: abroad after dark")
  check(hist:find("Hallow's End", 1, true) and hist:find("Undercity", 1, true), "History: the festival and where it was kept")
  check(hist:find("twelve days", 1, true) or hist:find("in twelve", 1, true) or hist:find("last twelve", 1, true), "History: twelve days running")
  local lately = C.LatelyGlance()
  check(lately.TI == "Hallow's End" and lately.TX:find("Undercity", 1, true), "Lately: keeping a festival: " .. tostring(lately.TI) .. ": " .. tostring(lately.TX))
  -- Eleven days away, then back.
  NOW = at(2025, 11, 2, 12)   -- the last session ended late on the 21st of October
  session(1)
  refresh()
  se = ns.cache.seasons
  check(se.back and math.floor(se.back.n / 86400) == 11, "seasons: back after eleven days")
  check(se.streak == 1, "seasons: the run starts again")
  hist = C.History()
  check(hist:find("after eleven days", 1, true), "History: came back after eleven days away")
  lately = C.LatelyGlance()
  check(lately.TI == "Back on the Road" or lately.TX:find("eleven days", 1, true), "Lately: back on the road: " .. tostring(lately.TX))
  -- Statistics: on the road since, festivals kept.
  local stats = C.Stats()
  check(stats.since == "The 10th of October, 2025", "Stats: on the road since: " .. tostring(stats.since))
  check(stats.festivals and stats.festivals:find("^Hallow's End"), "Stats: festivals kept: " .. tostring(stats.festivals))
  check(ns.UI.TipFor({ path = { "fields", "stat_since" } }) and ns.UI.TipFor({ path = { "fields", "stat_festivals" } }) and ns.UI.TipFor({ path = { "timeNotes" } }),
    "the new statistics and the time switch have tooltips")
  check(ns.TRP.FIELDS.stat_since and ns.TRP.FIELDS.stat_festivals and ns.db.fields.stat_since == true, "the new statistics are Total RP 3 fields with switches")
  -- The Darkmoon Faire: once a day, however long they stay.
  state.zone, state.sub = "Elwynn Forest", "Darkmoon Faire"
  session(2)
  session(1)
  refresh()
  check(ns.cache.seasons.faire and ns.cache.seasons.faire.n == 1 and ns.cache.seasons.faire.zone == "Elwynn Forest", "seasons: a day at the Darkmoon Faire counts once")
  check(C.Stats().festivals:find("Darkmoon Faire once", 1, true), "Stats: the faire with the festivals: " .. C.Stats().festivals)
  state.sub = "Goldshire"
  -- A hard autumn: the mood journal's bad days fold into their months.
  for k = 1, 20 do
    local key = os.date("%Y-%m-%d", at(2025, 10, 10) + k * 86400 * 2)
    ns.char.days[key] = { moods = { downcast = 5, merry = 1 }, zones = { Undercity = 3 } }
  end
  NOW = at(2025, 12, 20, 19)
  session(1)
  refresh()
  se = ns.cache.seasons
  check(se.tone and se.tone.season == "autumn" and se.tone.tone == "hard", "seasons: a hard autumn: " .. tostring(se.tone and se.tone.season))
  hist = C.History()
  local hard = false
  for _, l in ipairs(W.SEASONS.season_hard) do
    local phrase = ns.U.Pron((l:gsub("{season}", "autumn"))):gsub("^%S+ ", "")
    if hist:find(phrase, 1, true) then hard = true end
  end
  check(hard, "History: a hard autumn of it: " .. hist)
  -- Winter Veil kept too: "Festivals kept" lists both.
  state.zone = "Ironforge"
  hour = 8
  session(2, function() state.buffs = { "Winter Veil Spirit" } end)
  state.buffs = keep.buffs
  refresh()
  stats = C.Stats()
  check(stats.festivals:find("^Winter Veil and Hallow's End"), "Stats: two festivals, the latest first: " .. stats.festivals)
  -- A year on: the anniversary, in History, Lately, the mood and the journal.
  NOW = at(2026, 10, 4, 12)   -- out a week before the day
  session(1)
  NOW = at(2026, 10, 11, 12)
  state.zone, state.sub = "Elwynn Forest", "Goldshire"
  session(1)
  refresh()
  se = ns.cache.seasons
  check(se.anniv and se.anniv.kind == "setout" and se.anniv.span == "a year", "seasons: a year on the road this week")
  hist = C.History()
  check(hist:find("a year", 1, true) and (hist:find("set out", 1, true) or hist:find("on the road", 1, true) or hist:find("road began", 1, true) or hist:find("took to the road", 1, true)),
    "History: a year this week since setting out")
  lately = C.LatelyGlance()
  local yearOn
  for _, cd in ipairs(C.TimeLately()) do if cd.g.TI == "A Year On" then yearOn = cd.g end end
  check(yearOn and yearOn.TX:find("Aldric", 1, true) and (lately.TI == "A Year On" or lately.TI == "Back on the Road"), "Lately: a year on (or the return that came with it): " .. tostring(yearOn and yearOn.TX))
  check(moved("proud", "a year on the road"), "mood: a little proud on the anniversary")
  local jd = ns.char.journal.days[ns.Mood.Day()]
  local noted = false
  for _, e in ipairs(jd and jd.ev or {}) do if e.k == "season" and e.text:find("year", 1, true) then noted = true end end
  check(noted, "journal: a line on the anniversary")
  S.CheckAnniversaries()
  check((ns.U.Count(S.Store().told)) >= 1, "seasons: an anniversary is told once")
  -- A month since a new rank.
  ns.char.milestones = { { level = 40, rank = "Templar", t = NOW - 30 * 86400 } }
  refresh()
  local a = ns.cache.seasons.anniv
  check(a and a.kind == "setout", "seasons: the year outranks the month since a rank")
  NOW = NOW + 9 * 86400
  ns.char.milestones = { { level = 40, rank = "Templar", t = NOW - 30 * 86400 } }
  refresh()
  a = ns.cache.seasons.anniv
  check(a and a.kind == "rank" and a.span == "a month", "seasons: a month since rising to Templar")
  check(C.History():find("Templar", 1, true), "History: a month since rising to Templar")
  -- Bounded: sixty more sessions over two months keep thirty.
  for k = 1, 60 do NOW = NOW + 86400; session(0.1) end
  d = S.Store()
  check(#d.sessions <= S.KEEP_SESSIONS and ns.U.Count(d.months) <= S.KEEP_MONTHS and ns.U.Count(d.fests) <= S.KEEP_FESTS, "seasons: storage is bounded")
  -- Switched off, History and Lately leave the time out.
  ns.db.timeNotes = false
  refresh()
  check(#C.TimeLines().road == 0 and #C.TimeLines().now == 0 and #C.TimeLately() == 0, "seasons: the switch leaves time out")
  ns.db.timeNotes = true
  -- Nothing names another player, and the pronouns are only the allowed tags.
  local badTag
  local function scan(t) for _, v in pairs(t) do
    if type(v) == "table" then scan(v) elseif type(v) == "string" then
      for tag in v:gmatch("{([%a']+)}") do
        if not ({ they = 1, them = 1, their = 1, ["they've"] = 1, ["they're"] = 1, s = 1, es = 1, name = 1, span = 1, when = 1,
          rank = 1, day = 1, n = 1, fest = 1, zone = 1, list = 1, times = 1, season = 1, month = 1 })[tag] then badTag = tag end
      end
    end
  end end
  scan(W.SEASONS)
  check(not badTag, "seasons: only allowed tags in the words: " .. tostring(badTag))
  local short
  for k, list in pairs(W.SEASONS) do if k ~= "titles" and k ~= "journal" and #list < 4 then short = k end end
  for k, list in pairs(W.SEASONS.journal) do if #list < 4 then short = "journal." .. k end end
  check(not short, "seasons: four or more ways to say each: " .. tostring(short))
  if os.getenv("SAMPLES") then
    print("\n=== The shape of their time ===")
    for i = 1, 6 do
      ns.char.seedName = "time" .. i
      local tl = C.TimeLines()
      for _, l in ipairs(tl.road) do print("road: " .. ns.U.Pron(l)) end
      for _, l in ipairs(tl.now) do print("now:  " .. ns.U.Pron(l)) end
      for _, cd in ipairs(C.TimeLately()) do print("lately: " .. cd.g.TI .. ": " .. cd.g.TX) end
    end
    print("stats: since " .. C.Stats().since .. " | festivals " .. C.Stats().festivals)
    ns.char.seedName = keep.seed
  end
  ns.char.seasons, ns.char.days, ns.char.milestones, ns.char.journal, ns.char.mood = keep.seasons, keep.days, keep.milestones, keep.journal, keep.mood
  RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB = keep.others[1], keep.others[2], keep.others[3]
  ns.Mood.Push = push
  for k, v in pairs(keep.own) do ns.char[k] = v end
  NOW, state.zone, state.sub, state.buffs, GetGameTime = keep.now, keep.zone, keep.sub, keep.buffs, keep.clock
  state.debuffs = {}
  refresh()
end

-- Possessions and keepsakes (Sources/Pack.lua, Keepsakes.lua): mock bags read through the
-- game's container API, then everything the bags give the profile, and nothing they don't.
do
  local C, P, K = ns.Compose, ns.Sources.Pack, ns.Keepsakes
  local saved = { GetItemInfo = GetItemInfo, GetInventoryItemLink = GetInventoryItemLink, zone = state.zone }
  -- id -> { name, quality, type, subType, sell price }
  local ITEMS = {
    [1001] = { "Cat Carrier (Siamese)", 1, "Miscellaneous", "Junk", 0 },
    [1002] = { "Toy Train Set", 1, "Miscellaneous", "Junk", 0 },
    [1003] = { "Strong Fishing Pole", 1, "Weapon", "Fishing Poles", 100 },
    [1004] = { "Workshop Key", 1, "Key", "Key", 0 },
    [1005] = { "Silver Skeleton Key", 1, "Key", "Key", 0 },
    [1006] = { "Recipe: Westfall Stew", 1, "Recipe", "Cooking", 50 },
    [1007] = { "Plain Letter", 1, "Miscellaneous", "Junk", 0 },
    [1008] = { "Letter from Mirelle", 1, "Miscellaneous", "Junk", 0 },
    [1009] = { "The Story of Morgan Ladimore", 1, "Miscellaneous", "Junk", 0 },
    [1010] = { "Tattered Ribbon", 0, "Miscellaneous", "Junk", 0 },
    [1011] = { "Linen Bandage", 1, "Consumable", "Consumable", 10 },
    [6948] = { "Hearthstone", 1, "Miscellaneous", "Junk", 0 },
    [1013] = { "An Old History Book", 1, "Quest", "Quest", 0 },
    [1014] = { "Mechanical Squirrel Box", 1, "Miscellaneous", "Junk", 0 },
    [1015] = { "Gold Pickup Schedule", 1, "Miscellaneous", "Junk", 0 },
    [1016] = { "Aldric's Diary", 1, "Miscellaneous", "Junk", 0 },
    [1020] = { "Light Quiver", 1, "Quiver", "Quiver", 10 },
    [1021] = { "Rough Arrow", 1, "Projectile", "Arrow", 1 },
  }
  local BAGS = {}
  local function fill(list)
    BAGS = { [0] = {}, [-2] = {} }
    local n = 0
    for _, e in ipairs(list) do
      if e.bag == -2 then BAGS[-2][#BAGS[-2] + 1] = e
      else n = n + 1; BAGS[0][n] = e end
    end
  end
  GetContainerNumSlots = function(bag) if bag == 0 then return 16 elseif bag == -2 then return 32 end return 0 end
  GetContainerItemInfo = function(bag, slot)
    local e = BAGS[bag] and BAGS[bag][slot]
    if not e then return nil end
    local it = ITEMS[e.id]
    return "icon", e.n or 1, false, it[2], e.readable or false, false,
      "|cffffffff|Hitem:" .. e.id .. "::::|h[" .. it[1] .. "]|h|r", false, it[5] == 0, e.id
  end
  GetContainerItemQuestInfo = function(bag, slot)
    local e = BAGS[bag] and BAGS[bag][slot]
    if e and e.quest then return true, e.quest, false end
    return false, nil, false
  end
  GetItemInfo = function(link)
    local it = type(link) == "number" and ITEMS[link]
    if it then return it[1], "link", it[2], 10, 1, it[3], it[4], 20, "", "icon", it[5] end
    return saved.GetItemInfo(link)
  end
  local everything = {
    { id = 1001 }, { id = 1002 }, { id = 1003 }, { id = 1004, bag = -2 }, { id = 1005, bag = -2 }, { id = 1006 },
    { id = 1007, readable = true }, { id = 1008, readable = true }, { id = 1009, readable = true }, { id = 1010 },
    { id = 1011, n = 20 }, { id = 6948 }, { id = 1013, quest = 337 }, { id = 1016, readable = true },
  }
  local function rescan() local ok = P.Scan(); C.SourcesChanged(); C.Refresh(); return ok end
  local function pack() return ns.char.pack end

  -- Before the bags have been read there's nothing to say.
  ns.char.pack = nil
  BAGS = {}
  local saveNum = GetContainerNumSlots
  GetContainerNumSlots = function() return 0 end
  check(rescan() == false and ns.cache.pack == nil, "no bags read yet: nothing kept, nothing told")
  check(not C.Physical():find("hearthstone"), "no bags, no hearthstone in Physical")
  GetContainerNumSlots = saveNum

  -- The first read: everything already carried was there before the record began.
  fill(everything)
  check(rescan() == true, "the bags are read out of combat")
  local pk = ns.cache.pack
  local kinds = {}
  for _, it in ipairs(pk.carried) do kinds[it.name] = it.kind end
  check(kinds["Cat Carrier (Siamese)"] == "pet" and kinds["Toy Train Set"] == "toy" and kinds["Strong Fishing Pole"] == "pole"
    and kinds["Workshop Key"] == "key" and kinds["Silver Skeleton Key"] == "key" and kinds["Recipe: Westfall Stew"] == "recipe"
    and kinds["Plain Letter"] == "letter" and kinds["The Story of Morgan Ladimore"] == "book" and kinds["Tattered Ribbon"] == "keepsake"
    and kinds["Hearthstone"] == "hearth", "each notable thing is known for what it is")
  check(pk.byKind.starts and pk.byKind.starts[1].name == "An Old History Book", "a thing that starts a job is noticed")
  check(not kinds["Letter from Mirelle"] and not kinds["Aldric's Diary"], "letters and books whose titles carry a name are skipped")
  check(pk.hearth == "Goldshire", "the hearthstone's town, only with a hearthstone in the bags")
  check(pk.stacks[1] and pk.stacks[1].name == "Linen Bandage" and pk.stacks[1].n == 20, "the biggest stack: " .. tostring(pk.stacks[1] and pk.stacks[1].name))
  check(#pk.events == 0, "what was there at the first read isn't news")
  local function allText()
    local sh = C.Sheet(true)
    local t = { sh.bearing or "", sh.history or "", sh.physical or "", sh.currently or "" }
    for _, g in pairs(sh.glances) do t[#t + 1] = g.TX or "" end
    for _, v in pairs(sh.stats) do t[#t + 1] = v end
    return table.concat(t, "\n")
  end
  local all = allText()
  check(not all:find("Letter from Mirelle", 1, true) and not all:find("Aldric's Diary", 1, true), "no other player's name reaches the profile from a letter")
  local carry = K.Carry(function(n) return n end)
  check(#carry > 0 and #carry <= 3, "Physical: a few sentences of what they carry: " .. table.concat(carry, ". "))
  local named = 0
  for _, line in ipairs(carry) do
    for _, it in pairs(ITEMS) do if line:find(it[1], 1, true) or line:find((it[1]:gsub("^%a+: ", "")), 1, true) then named = named + 1 end end
  end
  check(named >= 1, "what they carry is named by the items' own names")
  check(C.Physical():find("{col:", 1, true), "item names in their quality's colour in Physical")
  check(C.Physical():find("an Old History Book", 1, true), "Physical: the thing that starts a job: " .. C.Physical())

  -- Long kept: the ribbon carried three weeks and more, from before the record.
  for _, it in pairs(pack().items) do it.first = NOW - 25 * 86400 end
  pack().items[1010].first = NOW - 40 * 86400
  C.SourcesChanged(); C.Refresh()
  check(C.Stats().keepsake == "Tattered Ribbon, carried for at least five weeks", "statistic: treasured keepsake: " .. tostring(C.Stats().keepsake))
  check(C.History():find("Tattered Ribbon", 1, true), "History: the keepsake kept longest")
  local marks = K.Marks()
  local mk = {}
  for _, m in ipairs(marks) do mk[m.title] = m.text end
  check(mk["A Keepsake"] and mk["A Keepsake"]:find("Tattered Ribbon", 1, true), "Marks: a keepsake carried a long time")
  check(mk["A Small Companion"] and mk["Something Fun"] and mk["Something to Deliver"], "Marks: a pet, a toy, a job to deliver")
  local lt = K.Lately()
  local long
  for _, l in ipairs(lt) do if l.g.TI == "Long Carried" then long = l end end
  check(long and long.g.TX:find("Tattered Ribbon", 1, true) and long.t < NOW - 86400, "Lately: long carried, as an older moment")
  check(ns.TRP.FIELDS.stat_keepsake ~= nil and ns.db.fields.stat_keepsake == true, "the keepsake statistic has its own switch, on by default")
  check(ns.UI.TipFor({ path = { "fields", "stat_keepsake" } }) ~= nil, "the keepsake statistic's switch has a tooltip")

  -- Something new picked up in Westfall, kept a month, then sold.
  state.zone = "Westfall"
  local withPet = { { id = 1014 } }
  for _, e in ipairs(everything) do withPet[#withPet + 1] = e end
  fill(withPet)
  rescan()
  local ev = ns.cache.pack.events[1]
  check(ev and ev.kind == "new" and ev.name == "Mechanical Squirrel Box" and ev.zone == "Westfall", "a new pet in the bags is news")
  local newPet
  for _, l in ipairs(K.Lately()) do if l.g.TI == "A New Companion" then newPet = l end end
  check(newPet and newPet.g.TX:find("Mechanical Squirrel Box", 1, true), "Lately: a new companion")
  state.zone = saved.zone
  pack().items[1014].first = NOW - 50 * 86400
  C.SourcesChanged(); C.Refresh()
  check(C.Stats().keepsake == "Mechanical Squirrel Box, carried for seven weeks, from Westfall", "keepsake statistic says where from: " .. tostring(C.Stats().keepsake))
  check(table.concat(K.Carry(), " "):find("Westfall", 1, true), "Physical: carried since Westfall")
  check(C.History():find("Westfall", 1, true), "History: kept since Westfall")
  P.SetWindow("merchant", true)
  fill(everything)
  rescan()
  P.SetWindow("merchant", false)
  ev = ns.cache.pack.events[1]
  check(ev and ev.kind == "sold" and ev.name == "Mechanical Squirrel Box" and ev.held >= 49 * 86400, "a thing sold is a change, with how long it was kept")
  local sold
  for _, l in ipairs(K.Lately()) do if l.g.TI == "Let Go" then sold = l end end
  check(sold and sold.g.TX:find("seven weeks", 1, true), "Lately: let go after seven weeks: " .. tostring(sold and sold.g.TX))
  check(not pack().items[1014], "a thing let go is no longer kept")

  -- Into the bank and back: not lost, and still kept from when it was first seen.
  P.SetWindow("bank", true)
  local noToy = {}
  for _, e in ipairs(everything) do if e.id ~= 1002 then noToy[#noToy + 1] = e end end
  fill(noToy)
  rescan()
  check(pack().items[1002] and pack().items[1002].banked and #ns.cache.pack.events == 2, "banked is not lost")
  local carriedToy = false
  for _, it in ipairs(ns.cache.pack.carried) do if it.name == "Toy Train Set" then carriedToy = true end end
  check(not carriedToy, "a banked thing isn't told as carried")
  P.SetWindow("bank", false)
  fill(everything)
  rescan()
  check(pack().items[1002].here and pack().items[1002].first == NOW - 25 * 86400, "back from the bank, kept since it was first seen")

  -- Thrown away.
  event("DELETE_ITEM_CONFIRM", "Tattered Ribbon")
  local noRibbon = {}
  for _, e in ipairs(everything) do if e.id ~= 1010 then noRibbon[#noRibbon + 1] = e end end
  fill(noRibbon)
  rescan()
  ev = ns.cache.pack.events[1]
  check(ev and ev.kind == "destroyed" and ev.name == "Tattered Ribbon", "a thing destroyed is a change")
  fill(everything)
  rescan()

  -- Nothing is read in a fight; the read waits for it to end.
  state.combat = true
  fill({ { id = 6948 } })
  check(P.Scan() == false and pack().items[1001].here, "the bags aren't read in combat")
  state.combat = false
  fill(everything)
  rescan()

  -- Habits: a stack kept well stocked for days, not one seen once.
  local function habits() return table.concat(C.Habits(9), " | ") end
  check(not habits():find("Linen Bandages", 1, true), "no hoarding habit from a stack seen just now")
  pack().hoard["Linen Bandage"].first = NOW - 4 * 86400
  C.SourcesChanged(); C.Refresh()
  check(habits():find("Linen Bandages", 1, true), "Personality: a habit from bandages kept for days: " .. habits())
  local few = {}
  for _, e in ipairs(everything) do few[#few + 1] = e.id == 1011 and { id = 1011, n = 4 } or e end
  fill(few)
  rescan()
  check(not habits():find("Linen Bandages", 1, true), "no habit when the counts don't back it")
  fill(everything)
  rescan()

  -- Full bags, a quiver, and a big stack of arrows.
  local full = {}
  for i = 1, 16 do full[i] = { id = 1021, n = 200 } end
  full[16] = { id = 6948 }
  fill(full)
  GetContainerNumSlots = function(bag) if bag == 0 then return 16 elseif bag == 1 then return 0 end return 0 end
  rescan()
  local fm = {}
  for _, m in ipairs(K.Marks()) do fm[m.title] = true end
  check(fm["Heavy Pack"] and fm["Well Stocked"], "Marks: full bags, and a big stack")
  GetInventoryItemLink = function(u, slot) if slot == 20 then return "item:1020" end return saved.GetInventoryItemLink(u, slot) end
  GetContainerNumSlots = function(bag) if bag == 0 or bag == 1 then return 16 end return 0 end
  rescan()
  local qv = table.concat(K.Carry(), ". ")
  check(qv:find("Light Quiver", 1, true) and qv:find("3,000 Rough Arrows", 1, true) and qv:find("Goldshire", 1, true),
    "Physical: the quiver, the arrows, the hearthstone: " .. qv)
  GetInventoryItemLink = saved.GetInventoryItemLink

  -- Bounded storage.
  for i = 1, 200 do pack().items[50000 + i] = { name = "Old thing " .. i, kind = "keepsake", first = NOW - i, last = NOW - i } end
  GetContainerNumSlots = saveNum
  fill(withPet)
  rescan()
  check(ns.U.Count(pack().items) <= P.CAP and #pack().events <= P.CAP_EVENTS, "what's kept stays bounded: " .. ns.U.Count(pack().items))
  for i = 1, 200 do pack().items[50000 + i] = nil end

  if os.getenv("SAMPLES") then
    ns.char.pack = nil
    fill(everything); rescan()
    for _, it in pairs(pack().items) do it.first = NOW - 12 * 86400 end
    local rb = pack().items[1010]
    rb.first, rb.before, rb.zone = NOW - 23 * 86400, nil, "Westfall"
    pack().hoard["Linen Bandage"].first = NOW - 5 * 86400
    C.SourcesChanged(); C.Refresh()
    print("\n=== what they carry ===")
    print("Carry: " .. table.concat(K.Carry(), ". "))
    for _, m in ipairs(K.Marks()) do print("Mark: " .. m.title .. ": " .. m.text) end
    for _, l in ipairs(K.Lately()) do print("Lately: " .. l.g.TI .. ": " .. l.g.TX) end
    print("Habits: " .. habits())
    print("History: " .. tostring(K.History()))
    print("Stat: " .. tostring(C.Stats().keepsake))
  end
  GetContainerNumSlots, GetContainerItemInfo, GetContainerItemQuestInfo = nil, nil, nil
  GetItemInfo, state.zone = saved.GetItemInfo, saved.zone
  C.SourcesChanged(); C.Refresh()
end

-- 0.23.0, how they fight (Sources/Style.lua): fake combat-log lines for a healer, a tank, a
-- caster and a melee fighter; the role, style, school and habits each gives, and the words.
do
  local C, Style, W = ns.Compose, ns.Sources.Style, ns.Words
  local KEYS = { "IsInGroup", "GetNumGroupMembers", "UnitExists", "UnitCanAttack", "UnitIsPlayer", "UnitCreatureType",
    "GetNumSkillLines", "GetSkillLineInfo", "UnitClass", "GetNumTalentTabs", "GetTalentTabInfo", "UnitIsAFK" }
  local saved = {}
  for _, k in ipairs(KEYS) do saved[k] = _G[k] end
  local ME, ALLY, FOE = "Player-1-0001", "Player-2-0002", "Creature-0-1-0-1-1-0001"
  local FRIEND_FLAGS, FOE_FLAGS = 0x511, 0xa48
  local log
  CombatLogGetCurrentEventInfo = function() return unpack(log, 1, 21) end
  local function cl(...) log = { ... }; event("COMBAT_LOG_EVENT_UNFILTERED") end
  local function hit(amount, school, spell)   -- the player strikes the foe
    if spell then cl(0, "SPELL_DAMAGE", false, ME, "Aldric", 0x511, 0, FOE, "Foe", FOE_FLAGS, 0, 1, spell, school, amount)
    else cl(0, "SWING_DAMAGE", false, ME, "Aldric", 0x511, 0, FOE, "Foe", FOE_FLAGS, 0, amount) end
  end
  local function struck(amount) cl(0, "SWING_DAMAGE", false, FOE, "Foe", FOE_FLAGS, 0, ME, "Aldric", 0x511, 0, amount) end
  local function healAlly(amount, over) cl(0, "SPELL_HEAL", false, ME, "Aldric", 0x511, 0, ALLY, "Someone", FRIEND_FLAGS, 0, 2061, "Flash Heal", 2, amount, over or 0) end
  local function cast(spell) cl(0, "SPELL_CAST_SUCCESS", false, ME, "Aldric", 0x511, 0, FOE, "Foe", FOE_FLAGS, 0, 1, spell, 1) end
  local function kick() cl(0, "SPELL_INTERRUPT", false, ME, "Aldric", 0x511, 0, FOE, "Foe", FOE_FLAGS, 0, 1766, "Kick", 1, 116, "Frostbolt", 16) end
  local grouped, foeKind = false, "Beast"
  IsInGroup = function() return grouped end
  GetNumGroupMembers = function() return grouped and 3 or 0 end
  UnitExists = function(u) return u == "target" or (grouped and (u == "party1" or u == "party2")) end
  UnitCanAttack = function(_, u) return u == "target" end
  UnitIsPlayer = function() return false end
  UnitCreatureType = function() return foeKind end
  UnitIsAFK = function() return false end
  local function fight(fn, secs)
    event("PLAYER_REGEN_DISABLED")
    fn()
    NOW = NOW + (secs or 8)
    event("PLAYER_REGEN_ENABLED")
  end
  local function find(t, s) for k, v in pairs(t) do if v == s or k == s or (type(v) == "table" and find(v, s)) then return true end end end
  local function read() return Style.Read() end
  local function fresh() ns.char.style = nil; Style.party.fights = 0; Style.party.roles = {} end
  local function words(list, text)
    for _, l in ipairs(list) do if text:find(ns.U.Pron(l), 1, true) then return l end end
  end

  -- Nothing about the player: two comparisons and out, nothing counted.
  fresh()
  Style.Store()
  event("PLAYER_REGEN_DISABLED")
  cl(0, "SPELL_HEAL", false, ALLY, "Someone", FRIEND_FLAGS, 0, "Player-3-0003", "Other", FRIEND_FLAGS, 0, 1, "Heal", 2, 900, 0)
  cl(0, "SWING_DAMAGE", false, ALLY, "Someone", FRIEND_FLAGS, 0, FOE, "Foe", FOE_FLAGS, 0, 300)
  cl(0, "SPELL_INTERRUPT", false, ALLY, "Someone", FRIEND_FLAGS, 0, FOE, "Foe", FOE_FLAGS, 0, 1, "Kick", 1, 116, "Frostbolt", 16)
  event("PLAYER_REGEN_ENABLED")
  local st = read()
  check(st.fights == 0 and st.heal == 0 and st.dmg == 0 and st.interrupts == 0, "other people's lines count for nothing")
  check(not find(ns.char.style, "Someone") and not find(ns.char.style, "Player-2"), "and nobody is kept")
  -- A physical strike is melee unless it's a shot or a throw; magic is spell.
  fresh()
  Style.Store()
  fight(function() hit(10); hit(100, 1, "Heroic Strike"); hit(200, 1, "Multi-Shot"); hit(50, 1, "Throw"); hit(400, 4, "Fireball") end)
  st = ns.char.style
  check(st.melee == 110 and st.ranged == 250 and st.spell == 400,
    "physical shots and throws are ranged, other physical strikes melee, magic spell: "
    .. tostring(st.melee) .. "/" .. tostring(st.ranged) .. "/" .. tostring(st.spell))

  -- A healer: group fights spent mending others, with a little holy damage.
  fresh()
  grouped = true
  event("GROUP_ROSTER_UPDATE")
  for _ = 1, 24 do
    fight(function()
      hit(120, 2, "Smite"); healAlly(900, 150); healAlly(600, 0); struck(80)
      cl(0, "SPELL_DISPEL", false, ME, "Aldric", 0x511, 0, ALLY, "Someone", FRIEND_FLAGS, 0, 528, "Cure Disease", 2, 1, "Plague", 8, "DEBUFF")
      cl(0, "SPELL_HEAL", false, ME, "Aldric", 0x511, 0, ME, "Aldric", 0x511, 0, 2061, "Flash Heal", 2, 5000, 0)
    end)
  end
  st = read()
  check(st.role == "healer" and st.roles.healer == 24 and st.group == 24, "healer: every group fight read as healing: " .. tostring(st.role))
  check(st.heal == 24 * 1350, "healing counts what landed on others, not overhealing or self-healing: " .. st.heal)
  check(Style.RoleStat(st) == "Healer, nearly always", "Role: " .. tostring(Style.RoleStat(st)))
  check(st.cleanse == 24, "cleansing others counted")
  C.SourcesChanged(); C.Refresh()
  local stats = C.Stats()
  check(stats.role == "Healer, nearly always", "the Role statistic: " .. tostring(stats.role))
  local bearing = C.Bearing()
  check(words(W.STYLE.TEMPER.healer, bearing) ~= nil, "Personality: a healer's line: " .. bearing)
  check(words(W.STYLE.PHYSICAL.healer, C.Physical()) == nil, "Physical waits for thirty fights")
  check(Style.PartyClause(ns.cache.style) and words(W.STYLE.COMPANY.healer, C.CompanyGlance().TX), "Company: the group's healer: " .. C.CompanyGlance().TX)
  check(#C.CompanyGlance().TX <= C.GLANCE_MAX and C.CompanyGlance().TX:find("Aldric is ", 1, true),
    "Company: the role is its own short sentence, by name: " .. C.CompanyGlance().TX)
  check(words(W.STYLE.HISTORY.healer, C.History()) == nil, "History waits for more fights before telling the role")
  for _ = 1, 6 do fight(function() healAlly(900, 0) end) end
  C.SourcesChanged(); C.Refresh()
  local history = C.History()
  check(words(W.STYLE.HISTORY.healer, history) ~= nil, "History: the role in the older record: " .. history:sub(-300))
  check(words(W.STYLE.PHYSICAL.healer, C.Physical()) ~= nil, "Physical: how a healer carries themselves in a fight")

  -- A tank: taunts and sunders, the foe's blows on them.
  fresh()
  for _ = 1, 20 do
    fight(function() cast("Sunder Armor"); cast("Taunt"); hit(150); hit(90, 1, "Heroic Strike"); struck(400); struck(350) end)
  end
  st = read()
  check(st.role == "tank" and st.style == "melee", "tank: taunts and sunders read as holding the foe: " .. tostring(st.role))
  check(Style.RoleStat(st) == "Defender, nearly always", "Role: " .. tostring(Style.RoleStat(st)))
  check(st.taken == 20 * 750, "the blows taken counted")
  C.SourcesChanged(); C.Refresh()
  check(words(W.STYLE.TEMPER.tank, C.Bearing()) ~= nil, "Personality: a tank's line")
  check(words(W.STYLE.COMPANY.tank, C.CompanyGlance().TX) ~= nil, "Company: out in front: " .. C.CompanyGlance().TX)
  -- A dps fight in the same group moves the current group's reading only when it's most of them.
  for _ = 1, 2 do fight(function() hit(500) end) end
  check(Style.Read().party.role == "tank", "the group they're in now: still the tank")

  -- A caster: fire spells, alone and in company, short fights; the school and the style.
  fresh()
  grouped = false
  event("GROUP_ROSTER_UPDATE")
  UnitClass = function() return "Mage", "MAGE" end
  for i = 1, 40 do
    fight(function()
      hit(400, 4, "Fireball"); hit(250, 4, "Fire Blast"); if i % 4 == 0 then hit(200, 16, "Frostbolt") end
      if i % 2 == 0 then cl(0, "SPELL_AURA_APPLIED", false, ME, "Aldric", 0x511, 0, FOE, "Foe", FOE_FLAGS, 0, 118, "Polymorph", 64, "DEBUFF") end
    end, 6)
  end
  st = read()
  check(st.style == "spell" and st.school == "Fire" and st.schoolShare > 0.8, "caster: spells, mostly fire: " .. tostring(st.school))
  check(st.group == 0 and Style.RoleStat(st) == nil, "no group fights: no Role")
  check(st.cc == 20 and st.ccTop == "sheep", "crowd control counted by kind")
  C.SourcesChanged(); C.Refresh()
  bearing = C.Bearing()
  check(words(W.STYLE.TEMPER.Fire, bearing) ~= nil, "Personality: reaches for fire: " .. bearing)
  check(words(W.STYLE.PHYSICAL.spell, C.Physical()) ~= nil, "Physical: a caster in a fight")

  -- A melee fighter: a rogue who cuts off casters, opens the group's fights, mostly against undead.
  fresh()
  grouped = true
  event("GROUP_ROSTER_UPDATE")
  UnitClass = function() return "Rogue", "ROGUE" end
  foeKind = "Undead"
  local moodWas = ns.char.mood.emo.satisfied or 0
  for i = 1, 120 do
    hit(60)       -- the opening blow lands just before the fight starts
    fight(function()
      hit(110); hit(180, 1, "Sinister Strike"); struck(60)
      if i % 6 == 0 then kick() end
      if i == 60 then kick(); kick(); kick() end
    end, 9)
  end
  st = read()
  check(st.role == "damage" and st.style == "melee" and st.school == "Physical", "melee: striking, up close: " .. tostring(st.style))
  check(Style.RoleStat(st) == "Striker, nearly always", "Role: " .. tostring(Style.RoleStat(st)))
  check(st.interrupts == 23 and st.kickTop == "Kick" and st.bestKicks == 4, "interrupts counted, the most in one fight kept: " .. st.interrupts)
  check(st.opened == 120 and st.openShare == 1, "opening the group's fights: " .. st.opened)
  check(st.foe == "Undead" and st.foeN == 120, "the kind of foe, read as each fight starts")
  check(math.abs(st.avgSecs - 9) < 0.01, "fight length: " .. st.avgSecs)
  check((ns.char.mood.emo.satisfied or 0) > moodWas and tostring(ns.char.mood.why.satisfied):find("four", 1, true),
    "a well-played fight (four casters cut off) is satisfying: " .. tostring(ns.char.mood.why.satisfied))
  -- Weapon skills, at their best for the level.
  GetNumSkillLines = function() return 3 end
  local SK = { { "Weapon Skills", true, 0, 0 }, { "Daggers", false, 108, 110 }, { "Swords", false, 90, 110 } }
  GetSkillLineInfo = function(i) local s = SK[i]; return s[1], s[2], false, s[3], 0, 0, s[4] end
  C.SourcesChanged(); C.Refresh()
  bearing = C.Bearing()
  check(words(W.STYLE.TEMPER.interrupt, bearing) or words(W.STYLE.TEMPER.opener, bearing), "Personality: cutting casters off or striking first: " .. bearing)
  history = C.History()
  check(words(W.STYLE.HISTORY.damage, history) and history:find("the undead", 1, true) and history:find("daggers", 1, true),
    "History: the striking, the undead, the daggers: " .. history:sub(-400))
  check(not history:find("swords", 1, true), "a weapon skill below the level's best isn't told")
  check(words(W.STYLE.COMPANY.melee, C.CompanyGlance().TX) ~= nil, "Company: doing the close work: " .. C.CompanyGlance().TX)

  -- Speciality: the main tree, the second when it's worth saying.
  local TREES = { { "Assassination", 0 }, { "Combat", 21 }, { "Subtlety", 10 } }
  GetNumTalentTabs = function() return 3 end
  GetTalentTabInfo = function(i) return TREES[i][1], "icon", TREES[i][2], "bg" end
  check(C.Stats().speciality == "Combat, 21 points, and 10 in Subtlety", "Speciality: " .. tostring(C.Stats().speciality))
  TREES[3][2] = 0
  check(C.Stats().speciality == "Combat, 21 points", "Speciality, one tree: " .. tostring(C.Stats().speciality))

  -- Bounded: a hundred kinds of foe and spell still keep a handful.
  for i = 1, 100 do
    foeKind = "Kind" .. i
    fight(function() hit(10); cl(0, "SPELL_INTERRUPT", false, ME, "Aldric", 0x511, 0, FOE, "Foe", FOE_FLAGS, 0, 1, "Kick" .. i, 1, 116, "Frostbolt", 16) end, 1)
  end
  check(ns.U.Count(ns.char.style.foes) <= Style.CAP_FOES and ns.U.Count(ns.char.style.kicked) <= Style.CAP, "every list is bounded")

  -- Tooltips for the new switches, and the Role and Speciality entries in the TRP fields.
  check(ns.TRP.FIELDS.stat_role and ns.TRP.FIELDS.stat_speciality and ns.UI.TIPS["fields.stat_role"] and ns.UI.TIPS["fields.stat_speciality"],
    "Role and Speciality have fields, switches and tooltips")
  -- No banned phrase or unbacked noun in the new words.
  local banned = {}
  for l in io.lines("tests/banned_phrases.txt") do
    if not l:match("^%s*#") and l:match("%S") then banned[#banned + 1] = (l:match("^(.-)%s*|") or l):gsub("^%s+", ""):gsub("%s+$", ""):lower() end
  end
  local nouns = {}
  for l in io.lines("tests/unbacked_nouns.txt") do if not l:match("^%s*#") and l:match("%S") then nouns[#nouns + 1] = l:gsub("%s+$", ""):lower() end end
  local bad, n = {}, 0
  local function scan(t, checkNouns)
    for _, v in pairs(t) do
      if type(v) == "table" then scan(v, checkNouns)
      elseif type(v) == "string" then
        n = n + 1
        local low = v:lower()
        for _, b in ipairs(banned) do if low:find(b, 1, true) then bad[#bad + 1] = b .. ": " .. v end end
        if checkNouns then
          local plain = " " .. low:gsub("{%l+}", ""):gsub("[^%a' ]", " ") .. " "
          for _, nn in ipairs(nouns) do if plain:find(" " .. nn .. "s? ") then bad[#bad + 1] = nn .. ": " .. v end end
        end
        for tag in v:gmatch("{([%a']+)}") do
          local ok = ({ they = 1, them = 1, their = 1, ["they've"] = 1, ["they're"] = 1, s = 1, es = 1, n = 1, foes = 1, list = 1 })[tag]
          if not ok then bad[#bad + 1] = "tag {" .. tag .. "}: " .. v end
        end
      end
    end
  end
  scan(W.STYLE.TEMPER, true); scan(W.STYLE.PHYSICAL, true); scan(W.STYLE.COMPANY, true)
  scan(W.STYLE.HISTORY, false); scan(W.STYLE.MOOD, false)
  check(#bad == 0 and n > 100, "the fighting words: " .. n .. " lines, no banned phrase, unbacked noun or stray tag: " .. table.concat(bad, " | "))
  for k, list in pairs(W.STYLE.TEMPER) do check(#list >= 4, "four or more ways to say " .. k) end

  if os.getenv("SAMPLES") then
    print("\n=== How they fight (a melee rogue, the last scenario) ===")
    print("Role: " .. tostring(C.Stats().role) .. " | Speciality: " .. tostring(C.Stats().speciality))
    print("Company: " .. C.CompanyGlance().TX)
    print("\n-- Personality --\n" .. C.Bearing())
    print("\n-- Physical --\n" .. C.Physical())
    print("\n-- History --\n" .. C.History())
    for _, role in ipairs({ "healer", "tank", "melee", "ranged", "spell" }) do
      print(role .. ": " .. ns.U.Pron(W.STYLE.TEMPER[role][1]) .. " / " .. ns.U.Pron(W.STYLE.PHYSICAL[role][1]) .. " / " .. W.STYLE.COMPANY[role][1])
    end
  end

  fresh()
  grouped = false
  for _, k in ipairs(KEYS) do _G[k] = saved[k] end
  CombatLogGetCurrentEventInfo = nil
  event("GROUP_ROSTER_UPDATE")
  C.SourcesChanged(); C.Refresh()
end

-- Reputation as people would see it (Sources/Renown.lua): standing over time, what caused
-- each change, guards and the war, and the hearsay built from it, every line traced.
do
  local C, R, W = ns.Compose, ns.Sources.Renown, ns.Words
  local keep = { ns.char.renown, ns.char.self and ns.char.self.towns, state.zone, state.sub, GetNumFactions, GetFactionInfo,
    GetTitleText, UnitExists, UnitCanAttack, UnitIsPlayer, ns.char.seedName, ns.char.honours, UnitName }
  ns.char.renown, ns.char.honours = nil, nil
  local function rep(msg) event("CHAT_MSG_COMBAT_FACTION_CHANGE", msg) end
  -- Pirates killed on the Stranglethorn coast: Bloodsail standing lost, Booty Bay's gained.
  state.zone, state.sub = "Stranglethorn Vale", "Wild Shore"
  for _ = 1, 10 do
    ns.Sources.Deeds.Kill("Bloodsail Swashbuckler")
    rep("Reputation with Bloodsail Buccaneers decreased by 25.")
    rep("Reputation with Booty Bay increased by 5.")
  end
  local r = ns.char.renown
  local bs = r.f["Bloodsail Buccaneers"]
  check(bs and bs.down == 250 and bs.why["k:Bloodsail Swashbuckler"] and bs.why["k:Bloodsail Swashbuckler"].down == 250
    and bs.why["k:Bloodsail Swashbuckler"].zone == "Stranglethorn Vale", "a loss is kept with the kill that caused it, and where")
  check(r.f["Booty Bay"].up == 50 and r.f["Booty Bay"].days[1].up == 50, "a gain is kept, by day")
  -- A quest whose standing is announced just before the turn-in still owns the change.
  local keepNow = NOW
  NOW = NOW + 30
  state.sub = "Booty Bay"
  GetTitleText = function() return "Avast Ye, Admiral!" end
  event("QUEST_COMPLETE")
  rep("Reputation with Booty Bay decreased by 150.")
  rep("Reputation with Bloodsail Buccaneers increased by 50.")
  event("QUEST_TURNED_IN", 4621)
  local bb = r.f["Booty Bay"]
  check(bb.down == 150 and bb.why["q:Avast Ye, Admiral!"] and bb.why["q:Avast Ye, Admiral!"].down == 150 and not bb.why.other,
    "a change just before the turn-in belongs to the quest")
  -- Argent Dawn tokens turned in, four times over.
  state.zone, state.sub = "Western Plaguelands", "Chillwind Camp"
  GetTitleText = function() return "Minion's Scourgestones" end
  for _ = 1, 4 do
    event("QUEST_COMPLETE"); event("QUEST_TURNED_IN", 5401)
    rep("Reputation with Argent Dawn increased by 75.")
  end
  local ad = r.f["Argent Dawn"].why["q:Minion's Scourgestones"]
  check(ad and ad.up == 300 and ad.n == 4, "tokens turned in are counted with their quest")
  -- Guards killed in Booty Bay; the war in Ashenvale.
  state.zone, state.sub = "Stranglethorn Vale", "Booty Bay"
  ns.Sources.Deeds.Kill("Booty Bay Bruiser"); ns.Sources.Deeds.Kill("Booty Bay Bruiser"); ns.Sources.Deeds.Kill("Kurzen Medicine Man")
  check(r.guards["Booty Bay"] and r.guards["Booty Bay"].k == 2, "guards killed are counted where it happened, nobody else")
  UnitExists = function() return true end
  UnitCanAttack = function() return true end
  UnitIsPlayer = function() return false end
  UnitName = function(u) if u == "target" then return "Booty Bay Bruiser" end return "Aldric" end
  R.Died()
  check(r.guards["Booty Bay"].d == 1, "killed by a guard")
  UnitIsPlayer = function() return true end
  UnitName = function(u) if u == "target" then return "Gankalot" end return "Aldric" end
  state.zone, state.sub = "Ashenvale", "Splintertree Post"
  R.Died()
  for _ = 1, 4 do event("CHAT_MSG_COMBAT_HONOR_GAIN", "Someone dies, honorable kill") end
  UnitName, UnitExists, UnitCanAttack, UnitIsPlayer = keep[13], keep[8], keep[9], keep[10]
  check(r.honour.Ashenvale and r.honour.Ashenvale.k == 4 and r.honour.Ashenvale.d == 1, "honour kills and deaths to the other side, by land")
  local stored = {}
  local function scanAll(t) for k, v in pairs(t) do stored[#stored + 1] = tostring(k); if type(v) == "table" then scanAll(v) elseif type(v) == "string" then stored[#stored + 1] = v end end end
  scanAll(r)
  check(not table.concat(stored, "|"):find("Gankalot", 1, true), "an enemy player is never kept by name")

  -- Standings over time: read twice, a step down is seen, and felt.
  local REPS = { { "Booty Bay", 5, 3500 }, { "Bloodsail Buccaneers", 2, -5000 }, { "Argent Dawn", 6, 1000 } }
  GetNumFactions = function() return #REPS end
  GetFactionInfo = function(i) local x = REPS[i]; return x[1], "", x[2], 0, 0, x[3], false, false, false, false, true end
  R.Scan()
  check(#r.steps == 0 and r.f["Booty Bay"].st == 5, "the first look only remembers")
  local mood = ns.char.mood
  mood.emo.ashamed, mood.why.ashamed = 0, nil
  REPS[1][2] = 4
  R.Scan()
  check(#r.steps == 1 and r.steps[1].from == 5 and r.steps[1].to == 4, "a step down between standings is kept")
  check((mood.emo.ashamed or 0) >= 10 and mood.why.ashamed == "fell out with Booty Bay", "falling out is felt: " .. tostring(mood.why.ashamed))

  C.SourcesChanged(); C.Refresh()
  -- The rumours: every one built from a stored record.
  ns.char.self.towns = { Goldshire = { quests = 6, zone = "Elwynn Forest", min = 300, n = 300 } }
  for _, q in ipairs({ "Riverpaw Gnoll Bounty", "Protect the Frontier", "Find the Lost Guards" }) do ns.Sources.Deeds.Quest(q, nil, "Elwynn Forest") end
  C.SourcesChanged(); C.Refresh()
  local all = R.Rumours(ns.cache, 6)
  local kinds, untraced = {}, {}
  local finished = C.Finished()
  for _, x in ipairs(all) do
    kinds[x.kind] = true
    local f, ok = x.from, false
    if f.kind == "faction" then
      local fr = r.f[f.faction]
      ok = fr ~= nil and (not f.cause or (fr.why[f.cause] and ((f.down and fr.why[f.cause].down > 0) or (f.up and fr.why[f.cause].up > 0))))
        and (f.cause ~= nil or (f.down or 0) > 0)
    elseif f.kind == "guards" then ok = r.guards[f.place] and ((f.killed and r.guards[f.place].k == f.killed) or (f.killedBy and r.guards[f.place].d == f.killedBy)) and true
    elseif f.kind == "honour" then ok = r.honour[f.zone] and ((f.kills and r.honour[f.zone].k == f.kills) or (f.deaths and r.honour[f.zone].d == f.deaths)) and true
    elseif f.kind == "town" then
      local t = ns.char.self.towns[f.town]
      ok = t and t.quests >= 4
      if ok and f.story then
        local beats = 0
        for _, st in ipairs(W.SELF_STORIES) do
          if st.id == f.story and st.zone == t.zone then
            for _, q in ipairs(st.quests) do if finished[q] then beats = beats + 1 end end
            for _, q in ipairs(st.ends or {}) do if finished[q] then beats = beats + 2 end end
          end
        end
        ok = beats >= 2
      end
    end
    if not ok then untraced[#untraced + 1] = x.text end
    print("     rumour (" .. x.kind .. "): " .. ns.U.Pron(x.text))
  end
  check(#all == 6 and kinds.fallout and kinds.town and kinds.guards and kinds.good and kinds.honour and kinds.cooling,
    "six kinds of hearsay from six kinds of record: " .. #all)
  check(#untraced == 0, "every rumour traces to a stored record: " .. table.concat(untraced, " | "))
  local fac = {}
  local dup = false
  for _, x in ipairs(all) do if x.from.faction then if fac[x.from.faction] then dup = true end fac[x.from.faction] = true end end
  check(not dup, "a faction is talked of once")
  local text = ""
  for _, x in ipairs(all) do text = text .. x.text .. "\n" end
  check(text:find("the Bloodsail Buccaneers", 1, true) and text:find("Stranglethorn Vale", 1, true) and not text:find("Wild Shore", 1, true),
    "the Bloodsail grudge says where, by the land (a stretch of shore isn't a town)")
  check(text:find("Goldshire", 1, true) and text:find("gnoll", 1, true), "the town's talk is of the story its land saw")
  check(text:find("Minion's Scourgestones", 1, true) and text:find("four times", 1, true), "the Argent Dawn's good word is for the tokens")
  check(text:find("Booty Bay", 1, true) and text:find("two", 1, true), "the guards of Booty Bay")
  check(text:find("Horde", 1, true) and text:find("Ashenvale", 1, true), "the war in Ashenvale, against the other side")
  local rest = text:gsub("{col:%x+}", ""):gsub("{/col}", ""):gsub("{they've}", ""):gsub("{they're}", ""):gsub("{they}", ""):gsub("{them}", ""):gsub("{their}", "")
  check(not rest:find("[{}]"), "rumours leave only pronoun tags: " .. rest)
  local h = C.History()
  local three = C.Rumours()
  check(#three == 3, "History tells three at most")
  local inHistory = true
  for _, s in ipairs(three) do if not h:find(ns.U.Pron(s):sub(8, 40), 1, true) then inHistory = false end end
  check(inHistory, "the rumours are in History's people paragraph")
  print("\n--- History, with what's said ---\n" .. h)
  check(h:find("fell out with Booty Bay", 1, true) or h:find("Booty Bay turned against", 1, true) or h:find("goodwill of Booty Bay", 1, true)
    or h:find("welcome with Booty Bay", 1, true) or h:find("favour with Booty Bay", 1, true), "falling out is History's news")
  local fame = {}
  for _, w in ipairs({ "hero", "legend", "renowned", "famed", "famous", "known in", "people know the name" }) do
    if text:lower():find(w, 1, true) then fame[#fame + 1] = w end
  end
  check(#fame == 0, "hearsay stays local and modest: " .. table.concat(fame, ", "))

  -- SAMPLES=1 prints the same records said other ways, and the news.
  if os.getenv("SAMPLES") then
    for i = 1, 4 do
      ns.char.seedName = "rumour" .. i
      print("\n=== What's said, sample " .. i .. " ===")
      for _, x in ipairs(R.Rumours(ns.cache, 6)) do print("  " .. ns.U.Cap(ns.U.Pron(x.text)) .. ".") end
      for _, e in ipairs(C.StandingNews()) do print("  news: " .. ns.U.Pron(e.text)) end
      print("  title: " .. tostring(R.Title({ factions = { { name = "Argent Dawn", standing = 7 + i % 2, word = "x" } } })))
    end
    ns.char.seedName = keep[11]
  end

  -- Nothing recorded, nothing said.
  local full = ns.char.renown
  ns.char.renown, ns.char.self.towns = nil, {}
  C.SourcesChanged(); C.Refresh()
  check(#R.Rumours(ns.cache, 6) == 0 and #C.StandingNews() == 0, "no record, no rumour and no news")
  ns.char.renown = full
  C.SourcesChanged(); C.Refresh()

  -- The statistic, and the Full title from real standing.
  local stat = C.Stats().renown
  check(stat == "Revered with Stormwind, Honored with the Argent Dawn, out of favour with 1", "the Standing statistic names a few factions: " .. tostring(stat))
  check(not (C.Record(C.Stats()) or ""):find("Best standing", 1, true), "and Best standing, which it already says, is left off the record")
  check(ns.TRP.FIELDS.stat_renown ~= nil and ns.db.fields.stat_renown == true, "the Standing statistic has its own switch, on by default")
  local tip = ns.UI.TipFor({ path = { "fields", "stat_renown" } })
  check(tip and tip:find("Standing", 1, true), "and a tooltip: " .. tostring(tip))
  local t8 = R.Title({ factions = { { name = "Argent Dawn", standing = 8, word = "Exalted" } } })
  local t7 = R.Title({ factions = { { name = "Cenarion Circle", standing = 7, word = "Revered" } } })
  check(t8 and t8:find("the Argent Dawn$") and t7 and t7:find("the Cenarion Circle$") and not R.Title({ factions = { { name = "X", standing = 6 } } }),
    "a Full title from Revered or Exalted standing only: " .. tostring(t8) .. " / " .. tostring(t7))

  -- Kept small: factions and causes are capped.
  for i = 1, 100 do R.Change("Faction " .. i, -1, { kind = "kill", name = "Foe " .. i }) end
  for i = 1, 20 do R.Change("Argent Dawn", 1, { kind = "kill", name = "Scourge " .. i }) end
  check(ns.U.Count(r.f) <= R.KEEP_FACTIONS and ns.U.Count(r.f["Argent Dawn"].why) <= R.KEEP_CAUSES and #r.f["Argent Dawn"].days <= R.KEEP_DAYS,
    "the record stays bounded: " .. ns.U.Count(r.f))
  check(r.f["Argent Dawn"].why["q:Minion's Scourgestones"] ~= nil, "the biggest causes are the ones kept")

  -- The words: four to six ways of saying each, and only the pronoun tags allowed.
  local short, badTag = {}, {}
  local OK = { they = 1, them = 1, their = 1, ["they've"] = 1, ["they're"] = 1, s = 1, es = 1, town = 1, story = 1, n = 1, people = 1,
    why = 1, foes = 1, where = 1, quest = 1, times = 1, place = 1, zone = 1, enemy = 1, faction = 1, word = 1 }
  for key, list in pairs(W.RENOWN) do
    if type(list) == "table" and type(list[1]) == "string" and key ~= "STANDING" and key ~= "GUARDS" then
      if #list < 4 or #list > 6 then short[#short + 1] = key .. " " .. #list end
      for _, l in ipairs(list) do for tag in l:gmatch("{([%a']+)}") do if not OK[tag] then badTag[#badTag + 1] = tag end end end
    end
  end
  check(#short == 0, "four to six variants per line: " .. table.concat(short, ", "))
  check(#badTag == 0, "only the allowed tags: " .. table.concat(badTag, ", "))

  ns.char.renown, ns.char.honours = keep[1], keep[12]
  if ns.char.self then ns.char.self.towns = keep[2] or {} end
  state.zone, state.sub, GetNumFactions, GetFactionInfo, GetTitleText = keep[3], keep[4], keep[5], keep[6], keep[7]
  ns.char.seedName = keep[11]
  NOW = keepNow
  C.SourcesChanged(); C.Refresh()
end

-- The bestiary (Sources/Bestiary.lua): creatures sized up at engage, kills joined by name,
-- and the writing it feeds. Other players and their pets are never taken in.
do
  local C, Be = ns.Compose, ns.Sources.Bestiary
  local names = { "UnitName", "UnitLevel", "UnitIsPlayer", "UnitExists", "UnitCanAttack", "UnitClassification",
    "UnitCreatureType", "UnitCreatureFamily", "UnitPlayerControlled", "UnitGUID", "CombatLogGetCurrentEventInfo",
    "InCombatLockdown", "IsInInstance" }
  local keepAPI = {}
  for _, k in ipairs(names) do keepAPI[k] = _G[k] end
  local keep = { RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB, ns.char.deeds, ns.char.bestiary, ns.char.lastFight }
  RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB = nil, nil, nil
  ns.char.deeds, ns.char.bestiary, ns.char.lastFight = nil, nil, nil
  local keepZone = state.zone
  local level = 3
  local tg = {}
  UnitName = function(u) if u == "target" then return tg.name end return "Aldric" end
  UnitLevel = function(u) if u == "target" then return tg.level end return level end
  UnitIsPlayer = function(u) return u == "player" or (u == "target" and tg.player) or false end
  UnitPlayerControlled = function(u) return u == "target" and tg.pet or false end
  UnitExists = function(u) return u == "player" or (u == "target" and tg.name ~= nil) end
  UnitCanAttack = function(_, u) return u == "target" and tg.name ~= nil and not tg.friendly end
  UnitClassification = function() return tg.class or "normal" end
  UnitCreatureType = function() return tg.type end
  UnitCreatureFamily = function() return tg.family end
  UnitGUID = function() return "Player-1-0001" end
  local fighting = false
  InCombatLockdown = function() return fighting end
  IsInInstance = function() return false, "none" end
  local log
  CombatLogGetCurrentEventInfo = function() return unpack(log) end
  Be.Store()   -- the record starts at level 3: firsts can be claimed
  local function fight(t, kill)
    tg = t
    event("PLAYER_TARGET_CHANGED")
    fighting = true
    event("PLAYER_REGEN_DISABLED")
    if kill then
      log = { 0, "PARTY_KILL", false, "Player-1-0001", "Aldric", 0, 0, "Creature-0-1-" .. t.name, t.name }
      event("COMBAT_LOG_EVENT_UNFILTERED")
    end
    fighting = false
    event("PLAYER_REGEN_ENABLED")
  end
  state.zone = "Elwynn Forest"
  for _ = 1, 40 do fight({ name = "Young Wolf", level = 3, type = "Beast", family = "Wolf" }, true) end
  for _ = 1, 12 do fight({ name = "Kobold Vermin", level = 3, type = "Humanoid" }, true) end
  level = 10
  fight({ name = "Hogger", level = 11, type = "Humanoid", class = "elite" }, true)
  local b = ns.char.bestiary
  check(b.types.Beast.kills == 40 and b.families.Wolf.kills == 40 and b.types.Humanoid.kills == 13,
    "kills counted by kind and family: " .. tostring(b.types.Beast.kills) .. "/" .. tostring(b.types.Humanoid.kills))
  check(b.types.Beast.firstName == "Young Wolf" and b.types.Beast.firstZone == "Elwynn Forest", "the first of a kind, with where")
  check(b.greatest and b.greatest.name == "Hogger" and b.greatest.class == "elite", "the greatest kill: " .. tostring(b.greatest and b.greatest.name))
  check(b.notable.Hogger ~= nil, "a notable creature met by name")
  -- Duskwood: the undead, lately, and a rare left be.
  level = 25
  state.zone = "Duskwood"
  for _ = 1, 15 do fight({ name = "Rotting Horror", level = 25, type = "Undead" }, true) end
  fight({ name = "Mor'Ladim", level = 35, type = "Undead", class = "rareelite" }, true)
  tg = { name = "Naraxis", level = 27, type = "Beast", family = "Spider", class = "rare" }
  event("PLAYER_TARGET_CHANGED")
  tg = {}
  event("PLAYER_TARGET_CHANGED")
  b.seen.Naraxis.last = NOW - 600
  -- A leader met; a world boss seen; another player and a player's pet are never kept.
  tg = { name = "Highlord Bolvar Fordragon", level = 63, type = "Humanoid", class = "elite", friendly = true }
  event("PLAYER_TARGET_CHANGED")
  tg = { name = "Gankalot", level = 25, player = true, type = "Humanoid" }
  event("PLAYER_TARGET_CHANGED")
  tg = { name = "Fluffy", level = 25, pet = true, type = "Beast", family = "Cat" }
  event("PLAYER_TARGET_CHANGED")
  check(not b.names.Gankalot and not b.names.Fluffy and not b.seen.Gankalot, "other players and their pets are never taken in")
  state.zone = "Azshara"
  local wonder = ns.char.mood and ns.char.mood.emo and ns.char.mood.emo.wonder or 0
  tg = { name = "Azuregos", level = -1, type = "Dragonkin", class = "worldboss" }
  event("PLAYER_TARGET_CHANGED")
  tg = {}
  check(b.seen.Azuregos and b.seen.Azuregos.world and (ns.char.mood.emo.wonder or 0) > wonder, "a world boss seen in the open is something to see")
  check(b.dragonSeen and b.dragonSeen.name == "Azuregos", "a first dragon sighted")
  state.zone = "Duskwood"
  -- Deaths to a kind.
  for _ = 1, 3 do
    tg = { name = "Rotting Horror", level = 25, type = "Undead" }
    event("PLAYER_REGEN_DISABLED")
    event("PLAYER_DEAD")
  end
  tg = {}
  check(b.types.Undead.deaths == 3, "deaths counted by the kind that did it: " .. tostring(b.types.Undead.deaths))
  -- Bounded.
  for i = 1, 120 do Be.Note({ name = "Thing " .. i, type = "Beast", hostile = true }, false) end
  Be.Trim()
  check(ns.U.Count(b.names) <= Be.KEEP_NAMES, "creatures kept by name stay bounded: " .. ns.U.Count(b.names))
  -- The wolves and kobolds were weeks ago; the undead are lately.
  b.types.Beast.recent.since, b.types.Humanoid.recent.since = NOW - 20 * 86400, NOW - 20 * 86400

  C.SourcesChanged(); C.Refresh()
  local hist = C.History()
  print("\nHistory with a bestiary:\n" .. hist)
  local fought = table.concat(C.FoughtLines(), ". ")
  print("\nWhat they've fought: " .. fought)
  if os.getenv("SAMPLES") then
    local keepSeed = ns.char.seedName
    for i = 1, 4 do
      ns.char.seedName = "bestiary" .. i
      print("  " .. ns.U.Pron(table.concat(C.FoughtLines(), ". ")) .. ".")
      print("  " .. ns.U.Pron(table.concat(C.BestiaryTraits(3), ". ")) .. ".")
    end
    ns.char.seedName = keepSeed
  end
  check(fought:find("Mor'Ladim", 1, true) and fought:find("far beyond", 1, true), "the greatest kill, told with its gap: " .. fought)
  local anyKind = false
  for _, w in ipairs(ns.Words.BESTIARY.TYPE.Beast) do if fought:find(w, 1, true) then anyKind = true end end
  check(anyKind, "the kind fought most, in words")
  local undead = false
  for _, w in ipairs(ns.Words.BESTIARY.TYPE.Undead) do if fought:find(w .. " in Duskwood", 1, true) then undead = true end end
  check(undead, "the undead of Duskwood, lately")
  check(fought:find("Highlord Bolvar Fordragon", 1, true) or fought:find("Azuregos", 1, true), "a leader met or a world boss seen")
  check(hist:find("Mor'Ladim", 1, true) ~= nil, "History tells what they've fought")
  check(not hist:find("Gankalot", 1, true) and not hist:find("Fluffy", 1, true), "History names no other player")
  local bearing = C.Bearing()
  print("\nPersonality with a bestiary:\n" .. bearing)
  local wary = false
  for _, l in ipairs(ns.Words.BESTIARY.WARY.Undead) do if bearing:find((l:gsub("{times}", "three times")):sub(1, 30), 1, true) then wary = true end end
  check(wary, "Personality: wary of the kind that has killed them")
  local lately = C.BestiaryLately()
  local tis = {}
  for _, l in ipairs(lately) do tis[#tis + 1] = l.g.TI .. ": " .. l.g.TX end
  print("\nLately from the bestiary:\n  " .. table.concat(tis, "\n  "))
  local left = false
  for _, l in ipairs(lately) do if l.g.TI == "Left Be" and l.g.TX:find("spider", 1, true) and l.g.TX:find("Duskwood", 1, true) then left = true end end
  check(left, "Lately: a rare seen and left be")
  local st = C.Stats()
  check(st.kinds and st.kinds:find("beasts", 1, true) and st.kinds:find("undead", 1, true), "statistic: foes by kind: " .. tostring(st.kinds))
  check(st.greatest and st.greatest:find("Mor'Ladim, rare elite, level 35", 1, true), "statistic: greatest kill: " .. tostring(st.greatest))
  for _, k in ipairs({ "kinds", "greatest" }) do
    check(ns.TRP.FIELDS["stat_" .. k] ~= nil and ns.db.fields["stat_" .. k] == true, "statistic " .. k .. " has its own switch, on by default")
  end
  for _, k in ipairs(names) do _G[k] = keepAPI[k] end
  RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB = keep[1], keep[2], keep[3]
  ns.char.deeds, ns.char.bestiary, ns.char.lastFight = keep[4], keep[5], keep[6]
  state.zone = keepZone
  C.SourcesChanged(); C.Refresh()
end

-- How the About pages read, across races, classes, levels, pronouns and sources: no two
-- sentences in a row open on the same word, no paragraph runs past seven sentences, no tag
-- is left unfilled, the verbs agree with the pronoun, "a"/"an" fit, and the punctuation is clean.
do
  local C = ns.Compose
  local AGREE = { has = 1, is = 1, holds = 1, keeps = 1, wears = 1, travels = 1, answers = 1, belongs = 1, carries = 1,
    counts = 1, calls = 1, knows = 1, goes = 1, means = 1, seems = 1, gets = 1, walks = 1, believes = 1, thinks = 1,
    stands = 1, moves = 1, was = 1, ["doesn't"] = 1, ["isn't"] = 1 }
  local function lint(text)
    local out = {}
    local t = text:gsub("{h3}[^{]*{/h3}\n?", ""):gsub("{col:%x+}", ""):gsub("{/col}", "")
    -- A quotation is the character's (or a book's) own words: one token, keeping its full stop.
    t = t:gsub('"([^"]*)"', function(q) return q:find("[%.!%?]$") and "Q." or "Q" end)
    if t:find("{", 1, true) then out[#out + 1] = "a tag left: " .. t:match("{[^}]*}") end
    for _, bad in ipairs({ "  ", " ,", "%.%.", " %.", ",,", ", %.", "%. %l", "%a%.%a" }) do
      local at = t:find(bad)
      if at then out[#out + 1] = "punctuation '" .. bad .. "': " .. t:sub(math.max(1, at - 20), at + 20) end
    end
    for w in t:gmatch("[Tt]hey ([%a']+) ") do if AGREE[w] then out[#out + 1] = "they " .. w end end
    for w in t:gmatch("%f[%a][Ss]?[Hh]e ([%a']+) ") do
      if w == "have" or w == "are" or w == "were" or w == "don't" or w == "aren't" then out[#out + 1] = "he/she " .. w end
    end
    for w in t:gmatch("%f[%a][Aa] ([aeiouAEIOU]%a*)") do
      local l = w:lower()
      if not (l:find("^one") or l:find("^us") or l:find("^un[ai]") or l:find("^eu")) then out[#out + 1] = "a " .. w end
    end
    for w in t:gmatch("%f[%a][Aa]n ([^aeiouAEIOUhH%s%p]%a*)") do out[#out + 1] = "an " .. w end
    for para in (t .. "\n\n"):gmatch("(.-)\n\n") do
      local n, last = 0, nil
      for sen in (para .. " "):gmatch("(.-[%.!%?])%s+") do
        n = n + 1
        local w = sen:match("^%s*(%S+)")
        w = w and w:lower():gsub("[^%a']", "")
        if w and w == last and w ~= "q" then out[#out + 1] = "two in a row open on '" .. w .. "': " .. sen:sub(1, 50) end
        last = w
      end
      if n > 7 then out[#out + 1] = "a paragraph of " .. n .. " sentences: " .. para:sub(1, 40) end
    end
    return out
  end
  local combos = { { "Human", "PALADIN", "Alliance" }, { "Human", "MAGE", "Alliance" }, { "Dwarf", "HUNTER", "Alliance" },
    { "Dwarf", "PRIEST", "Alliance" }, { "Gnome", "WARLOCK", "Alliance" }, { "Gnome", "ROGUE", "Alliance" },
    { "NightElf", "DRUID", "Alliance" }, { "NightElf", "WARRIOR", "Alliance" }, { "Orc", "SHAMAN", "Horde" },
    { "Orc", "HUNTER", "Horde" }, { "Troll", "PRIEST", "Horde" }, { "Troll", "MAGE", "Horde" },
    { "Tauren", "DRUID", "Horde" }, { "Tauren", "WARRIOR", "Horde" }, { "Scourge", "ROGUE", "Horde" },
    { "Scourge", "WARLOCK", "Horde" }, { "Goblin", "ROGUE", "Horde" }, { "Orc", "DEATHKNIGHT", "Horde" } }
  local levels, prons = { 5, 25, 45, 60 }, { "she/her", "he/him", false }
  local keepAPI = { UnitRace, UnitClass, UnitFactionGroup, UnitLevel, ns.TRP.CustomPronouns }
  local keepDB = { RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB }
  local keepSeed = ns.char.seedName
  local problems, runs = {}, 0
  for i, c in ipairs(combos) do
    for k = 0, 2 do
      local level, pron = levels[(i + k) % 4 + 1], prons[(i + k) % 3 + 1]
      UnitRace = function() return c[1], c[1] end
      UnitClass = function() return c[2], c[2] end
      UnitFactionGroup = function() return c[3] end
      UnitLevel = function() return level end
      ns.TRP.CustomPronouns = function() return pron or nil end
      -- Total RP 3 alone, with RPG Dialogue, and with every source.
      RPGDialogueCharDB = k > 0 and keepDB[1] or nil
      SocialDiaryCharDB = k == 2 and keepDB[2] or nil
      ChronicleCharDB = k == 2 and keepDB[3] or nil
      ns.char.seedName = "lint" .. i .. ":" .. k
      ns.World.slow = nil
      C.SourcesChanged()
      local sh = C.Sheet()
      runs = runs + 1
      for _, key in ipairs({ "bearing", "history", "physical" }) do
        for _, p in ipairs(lint(sh[key] or "")) do
          if #problems < 8 then problems[#problems + 1] = c[1] .. " " .. c[2] .. " " .. level .. " " .. key .. ": " .. p end
        end
      end
    end
  end
  UnitRace, UnitClass, UnitFactionGroup, UnitLevel, ns.TRP.CustomPronouns = keepAPI[1], keepAPI[2], keepAPI[3], keepAPI[4], keepAPI[5]
  RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB = keepDB[1], keepDB[2], keepDB[3]
  ns.char.seedName = keepSeed
  ns.World.slow = nil
  C.SourcesChanged(); C.Refresh()
  check(#problems == 0, "About reads cleanly across " .. runs .. " characters (openers, paragraph length, tags, agreement, articles): "
    .. table.concat(problems, " | "))
end

-- Kills by name stay bounded: past 400 names, the 300 most killed are kept, out of combat.
do
  local D = ns.Sources.Deeds
  local keepDeeds = ns.char.deeds
  ns.char.deeds = nil
  for i = 1, 450 do D.Kill("Creature " .. i) end
  for _ = 1, 5 do D.Kill("Kobold Vermin") end
  event("PLAYER_REGEN_ENABLED")
  local n = 0
  for _ in pairs(ns.char.deeds.kills.byName) do n = n + 1 end
  check(n == 300 and ns.char.deeds.kills.byName["Kobold Vermin"] == 5 and ns.char.deeds.kills.total == 455,
    "kills by name are capped at 300, the most killed kept, the total exact: " .. n)
  ns.char.deeds = keepDeeds
  ns.Compose.SourcesChanged(); ns.Compose.Refresh()
end

-- Names within reach: a quest in the log that would earn a name shows in Ambition and
-- /atrp names, until it's turned in.
do
  local C = ns.Compose
  local threads, goals, deeds, names = RPGDialogueCharDB.threads, ns.db.chronicleGoals, ns.char.deeds, ns.char.names
  RPGDialogueCharDB.threads, ns.db.chronicleGoals = {}, false
  ns.char.deeds = nil
  local LOG = { { "Elwynn Forest", true }, { "Kill Some Boars" }, { 'Wanted: "Hogger"' }, { "Princess Must Die!" } }
  GetNumQuestLogEntries = function() return #LOG end
  GetQuestLogTitle = function(i) return LOG[i][1], 10, nil, LOG[i][2] end
  event("QUEST_LOG_UPDATE")
  C.SourcesChanged(); C.Refresh()
  local r = C.InReach()
  check(#r == 2 and r[1].nick == "Pig-Sticker" and r[2].nick == "Hogger's Bane", "a chain's step outranks a bounty, headers and errands left out")
  -- The chain's last step is Goals' chain ambition ("Seeing It Through"), told once.
  local amb = C.AmbitionGlance()
  check(amb.TI == "Seeing It Through", "the chain that earns a name is the ambition, once: " .. amb.TI .. " / " .. amb.TX)
  local kinds = {}
  for _, a in ipairs(C.Ambitions()) do kinds[#kinds + 1] = a.kind .. ":" .. tostring(a.vars and a.vars.q) end
  local listed = table.concat(kinds, ",")
  check(listed:find('inreach:Wanted: "Hogger"', 1, true) and not listed:find("inreach:Princess", 1, true)
    and not listed:find('current:Wanted: "Hogger"', 1, true), "the bounty within reach joins the ambitions, not twice: " .. listed)
  table.remove(LOG, 4); event("QUEST_LOG_UPDATE"); C.Refresh()
  amb = C.AmbitionGlance()
  check(amb.TI == "Unfinished Business" and amb.TX:find('Hogger', 1, true), "with only the bounty, Ambition names the job in hand: " .. amb.TX)
  table.insert(LOG, { "Princess Must Die!" }); event("QUEST_LOG_UPDATE"); C.Refresh()
  local said = {}
  local oldChat = DEFAULT_CHAT_FRAME.AddMessage
  DEFAULT_CHAT_FRAME.AddMessage = function(_, m) said[#said + 1] = m end
  ns.UI.ListNames()
  DEFAULT_CHAT_FRAME.AddMessage = oldChat
  check(table.concat(said, "\n"):find("Within reach") and table.concat(said, "\n"):find("Pig%-Sticker"), "/atrp names lists what's within reach")
  ns.Sources.Deeds.Quest("Princess Must Die!", 88, "Elwynn Forest")
  table.remove(LOG, 4); event("QUEST_REMOVED")
  C.Refresh()
  check(#C.InReach() == 1 and C.InReach()[1].nick == "Hogger's Bane", "once earned it's no longer within reach")
  GetNumQuestLogEntries, GetQuestLogTitle = nil, nil
  event("QUEST_LOG_UPDATE")
  check(#C.InReach() == 0, "no quest log, nothing within reach")
  RPGDialogueCharDB.threads, ns.db.chronicleGoals, ns.char.deeds, ns.char.names = threads, goals, deeds, names
  C.SourcesChanged(); C.Refresh()
end

-- The annals: History keeps its moments month by month, and they stay once the record
-- they came from forgets them.
do
  local C = ns.Compose
  local ms, hon = ns.char.milestones, ns.char.honours
  ns.char.annals = nil
  local old = NOW - 400 * 86400
  ns.char.milestones = { { level = 10, zone = "Westfall", t = old }, { level = 20, zone = "Duskwood", t = NOW - 2000 },
    { level = 30, zone = "Arathi Highlands", t = NOW - 1000 } }
  ns.char.honours = {}
  C.Refresh()
  local h = C.History()
  local d = os.date("*t", old)
  local MONTHS = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" }
  check(h:find("In " .. MONTHS[d.month] .. " " .. d.year .. ", Aldric was made ", 1, true) and h:find("in Westfall", 1, true),
    "an old rank is told with its month and year")
  local _, n = h:gsub("Was made ", "")
  check(not h:find("was made [^.]* in Duskwood%. ") or n <= 1, "the ranks History already tells aren't told twice")
  ns.char.milestones = {}
  C.Refresh()
  check(C.History():find("in Westfall", 1, true), "and the moment stays after its record forgets it")
  ns.db.annals = false
  check(not C.History():find("In " .. MONTHS[d.month] .. " " .. d.year, 1, true), "switched off, History leaves it out")
  ns.db.annals = true
  -- The news tells the last three weeks: a moment from then isn't told again by its month.
  ns.char.milestones = { { level = 10, zone = "Westfall", t = old }, { level = 30, zone = "Arathi Highlands", t = NOW - 1000 } }
  ns.char.annals = nil
  C.Refresh()
  h = C.History()
  local _, twice = h:gsub("Arathi Highlands", "")
  check(twice == 1 and not h:find("This month, Aldric was made", 1, true), "a rank in the news isn't told by its month as well: " .. twice)
  -- The month-by-month lines count toward History's budget, and go early when it runs long.
  local function visible(x) return #(x:gsub("{h3}[^{]*{/h3}\n?", ""):gsub("{col:%x+}", ""):gsub("{/col}", "")) end
  for k = 1, 4 do ns.char.annals[#ns.char.annals + 1] = { k = "inside:Old" .. k, t = old + k * 40 * 86400, kind = "inside", name = "Old Place " .. k } end
  local keep = C.HISTORY_BUDGET
  C.HISTORY_BUDGET = 100000
  local long = C.History()
  C.HISTORY_BUDGET = visible(long) - 120
  local trimmed = C.History()
  C.HISTORY_BUDGET = keep
  local function places(x) local _, m = x:gsub("Old Place", ""); return m end
  check(places(long) >= 2 and places(trimmed) < places(long), "past the budget, the month-by-month lines give way: " .. places(long) .. " -> " .. places(trimmed))
  ns.char.milestones, ns.char.honours, ns.char.annals = ms, hon, nil
  C.Refresh()
end

-- The change log: each write is kept with what changed, from and to, and why.
do
  ns.char.writeLog = nil
  RPGDialogueCharDB.drunk, RPGDialogueCharDB.drunkAt = 2, NOW
  ns.UI.Update(true)
  local log = ns.char.writeLog
  check(log and #log >= 1 and #log[#log].fields >= 1 and log[#log].fields[1].to, "a write is logged with its fields")
  for i = 1, 40 do ns.UI.LogWrite({ "currently" }, { currently = { from = "a", to = "b" } }, { title = "Merry", reasons = { "drink" } }) end
  check(#ns.char.writeLog == ns.UI.KEEP_LOG, "only the newest writes are kept")
  local said = {}
  local oldChat = DEFAULT_CHAT_FRAME.AddMessage
  DEFAULT_CHAT_FRAME.AddMessage = function(_, m) said[#said + 1] = m end
  SlashCmdList.AUTOTRP("log 2")
  DEFAULT_CHAT_FRAME.AddMessage = oldChat
  local out = table.concat(said, "\n")
  check(out:find("last 2 writes") and out:find("mood merry %(drink%)") and out:find("a|r %-> b"), "/atrp log shows what changed and why")
  RPGDialogueCharDB.drunk, RPGDialogueCharDB.drunkAt = nil, nil
end

-- Firsts and milestones: a first dungeon, a battleground, a craft's new rank, dozing at the inn.
do
  local C = ns.Compose
  ns.char.instances, ns.char.battles, ns.char.crafts, ns.char.annals = nil, nil, nil, nil
  local pushed, push = {}, ns.Mood.Push
  ns.Mood.Push = function(name, amount, why) pushed[#pushed + 1] = { name = name, why = why }; return push(name, amount, why) end
  local function felt(name, why)
    local n = 0
    for _, p in ipairs(pushed) do if p.name == name and (not why or p.why == why) then n = n + 1 end end
    return n
  end
  -- A place the record already had (Sources/Deeds.lua) isn't a first time again.
  ns.char.deeds.instances["Gnomeregan"] = { t = NOW - 100 * 86400, kind = "party" }
  GetInstanceInfo = function() return "Razorfen Kraul", "party" end
  GetRealZoneText = function() return "Razorfen Kraul" end
  event("ZONE_CHANGED_NEW_AREA")
  check(ns.char.instances["Razorfen Kraul"], "the first time inside a dungeon is remembered")
  check(felt("wonder") == 1, "and felt once, not again as a new land: " .. felt("wonder"))
  check(ns.char.instances["Gnomeregan"] and ns.char.instances["Gnomeregan"].t == NOW - 100 * 86400,
    "a place entered before keeps its own day, and isn't a first time again")
  ns.char.deeds.instances["Gnomeregan"], ns.char.instances["Gnomeregan"] = nil, nil
  local t = ns.char.instances["Razorfen Kraul"].t
  NOW = NOW + 5; event("ZONE_CHANGED_NEW_AREA"); NOW = NOW - 5
  check(ns.char.instances["Razorfen Kraul"].t == t, "only the first time")
  GetInstanceInfo, GetRealZoneText = nil, nil
  -- A battleground's end goes through Sources/Life.lua, which counts it once per game.
  local oldInside, oldInfo = IsInInstance, GetInstanceInfo
  IsInInstance = function() return true, "pvp" end
  GetInstanceInfo = function() return "Warsong Gulch", "pvp" end
  UnitFactionGroup = function() return "Alliance" end
  local fought = ns.char.life.pvp.fought or 0
  event("PLAYER_ENTERING_WORLD")
  GetBattlefieldWinner = function() return 0 end; event("UPDATE_BATTLEFIELD_STATUS")
  check(felt("frustrated", "a battleground lost") == 1 and not ns.char.battles.firstWin, "a battleground lost is frustrating")
  event("PLAYER_ENTERING_WORLD")
  GetBattlefieldWinner = function() return nil end; event("UPDATE_BATTLEFIELD_STATUS")
  GetBattlefieldWinner = function() return 1 end
  event("UPDATE_BATTLEFIELD_STATUS"); event("UPDATE_BATTLEFIELD_STATUS")
  check(ns.char.life.pvp.fought == fought + 2 and felt("triumphant", "a battleground won") == 1, "a battleground won counts once, a triumph")
  check(ns.char.battles.firstWin and ns.char.battles.firstWin.zone == "Warsong Gulch", "the first win is kept")
  GetBattlefieldWinner, IsInInstance, GetInstanceInfo = nil, oldInside, oldInfo
  event("PLAYER_ENTERING_WORLD")
  event("CHAT_MSG_SKILL", "Your skill in Fishing has increased to 150.")
  event("CHAT_MSG_SKILL", "Your skill in Fishing has increased to 151.")
  check(ns.char.crafts["fishing:150"] and not ns.char.crafts["fishing:151"], "a craft's new rank is remembered, not every point")
  check(felt("accomplished") == 1, "a craft's new rank is felt once: " .. felt("accomplished"))
  ns.Mood.Push = push
  C.Refresh()
  local h = C.History()
  check(h:lower():find("went into razorfen kraul for the first time", 1, true), "History tells the first time inside")
  -- The news keeps to five things at a time; past the news, the month-by-month paragraph tells it.
  local kept
  for _, e in ipairs(C.Annals()) do if e.k == "craft:fishing:150" then kept = e end end
  check(kept, "the craft's rank is kept in the annals")
  if kept then kept.t = NOW - 40 * 86400 end
  local h2 = C.History()
  check(h2:find("became an expert angler", 1, true) or h2:find("Became an expert angler", 1, true), "and told by its month once it's older: " .. h2)
  check(h:find("first battleground", 1, true), "and the first battleground won")
  local w = ns.World.Snapshot()
  w.away, w.resting, w.subzone, w.context = true, true, "Lion's Pride Inn", nil
  local a = ns.World.Activity(w, "x")
  check(a:find("nodding off") or a:find("half asleep") or a:find("dozing"), "away at an inn, they doze: " .. a)
  ns.char.instances, ns.char.battles, ns.char.crafts, ns.char.annals = nil, nil, nil, nil
  C.Refresh()
end

-- Fixes carried over from review: the tavern given as the zone, the crafting window,
-- the alignment title, Social Diary, plurals and capitals.
do
  local C, R, SD = ns.Compose, ns.Sources.RPGD, ns.Sources.SocialDiary
  local oz, os_, oinst, omap = state.zone, state.sub, IsInInstance, C_Map
  IsInInstance = function() return false, "none" end
  state.zone, state.sub = "Scarlet Raven Tavern", "Scarlet Raven Tavern"
  C_Map = { GetBestMapForUnit = function() return 1431 end, GetMapInfo = function() return { name = "Duskwood" } end }
  local z, sub = ns.World.Zone()
  check(z == "Duskwood" and sub == "Scarlet Raven Tavern", "a tavern given as the zone is a spot in its land: " .. tostring(z) .. " / " .. tostring(sub))
  local snap = ns.World.Snapshot()
  check(snap.zone == "Duskwood" and snap.subzone == "Scarlet Raven Tavern", "and the snapshot agrees")
  C_Map = nil
  z, sub = ns.World.Zone()
  check(z == nil and sub == "Scarlet Raven Tavern", "without a map, the tavern still isn't a land")
  state.zone, state.sub, IsInInstance, C_Map = oz, os_, oinst, omap

  local oldInfo, oldOwn = GetSpellInfo, IsPlayerSpell
  GetSpellInfo = function(id) return ({ [3275] = "Linen Bandage", [2061] = "Flash Heal" })[id] end
  IsPlayerSpell = function() return true end
  local keep = ns.char.casts
  ns.char.casts = nil
  event("TRADE_SKILL_SHOW")
  local realNow = GetServerTime
  GetServerTime = function() return NOW + 400 end   -- a long Create All, past the usual few minutes
  event("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 3275)
  check(not (ns.char.casts and ns.char.casts.n["Linen Bandage"]), "crafting isn't counted while the window is open")
  event("TRADE_SKILL_CLOSE")
  event("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 2061)
  check(ns.char.casts and ns.char.casts.n["Flash Heal"] == 1, "and spells cast after closing it are")
  GetServerTime, GetSpellInfo, IsPlayerSpell, ns.char.casts = realNow, oldInfo, oldOwn, keep

  check(R.AlignTitle({ light = 55, order = 95, honor = 0 }, "Alliance") ~= R.AlignTitle({ light = 95, order = 55, honor = 0 }, "Alliance"),
    "the strongest leaning names the alignment title")
  check(SD.PartnerStatus("Wife") == 3 and SD.PartnerStatus("Fiancée") == 2, "a wife or fiancée is a partner")
  check(not SD.PartnerStatus("Ex-wife") and not SD.PartnerStatus("late husband") and not SD.PartnerStatus("unmarried")
    and not SD.PartnerStatus("midwife") and not SD.PartnerStatus("glover"), "a former partner, a midwife or a glover isn't")
  check(SD.Unfriendly("Rival") and SD.Unfriendly("Owes me money") and not SD.Unfriendly("Sworn sister"), "a rival isn't named as a friend")
  check(C.Plural("Symbol of Kings") == "Symbols of Kings" and C.Plural("Rune of Portals") == "Runes of Portals", "plurals before 'of'")
  check(ns.U.LowerFirst("Full of Winter Veil cheer") == "full of Winter Veil cheer", "lowercasing keeps names")
end

-- 0.24.0: easier to read. History under small headings; the preview shows them; Lately says a
-- character is back on their feet; chat lines read plainly; Personality says a thing once.
do
  local C = ns.Compose
  C.SourcesChanged(); C.Refresh()
  local h = C.History() or ""
  check(h:find("{h3}Beginnings{/h3}", 1, true) and h:find("{h3}These Days{/h3}", 1, true), "History has headings")
  local _, heads = h:gsub("{h3}", "")
  local _, paras = (h .. "\n\n"):gsub("\n\n", "")
  check(heads <= paras, "no more headings than paragraphs")
  ns.db.richText = false
  check(not (C.History() or ""):find("{h3}", 1, true), "plain text: no headings")
  ns.db.richText = true
  local D = ns.TRP.Describe
  check(D({ "glance_mood", "currently" }) == "Currently and the mood glance", D({ "glance_mood", "currently" }))
  check(D({ "stat_wealth", "history", "stat_deaths" }) == "About: History and two statistics (deaths and wealth)",
    D({ "stat_wealth", "history", "stat_deaths" }))
  check(D({ "glance_mood", "glance_lately", "glance_company", "glance_ambition", "glance_marks" }) == "all five glances", "all five glances")
  local b = C.Bearing() or ""
  local _, lights = b:gsub("%f[%a]Light%f[%A]", "")
  check(lights <= 1, "Personality names the Light once: " .. b)
end

-- SAMPLES=1 lua5.1 tests/run.lua prints a few race/class combinations.
if os.getenv("SAMPLES") then
  local combos = { { "Scourge", "ROGUE", "Horde" }, { "Dwarf", "HUNTER", "Alliance" }, { "Tauren", "WARRIOR", "Horde" },
    { "NightElf", "PRIEST", "Alliance" }, { "Troll", "SHAMAN", "Horde" }, { "Gnome", "MAGE", "Alliance" }, { "Orc", "WARLOCK", "Horde" } }
  for i, c in ipairs(combos) do
    UnitRace = function() return c[1], c[1] end
    UnitClass = function() return c[2], c[2] end
    UnitFactionGroup = function() return c[3] end
    ns.char.seedName = "sample" .. i
    RPGDialogueCharDB.origin = nil
    local sh = ns.Compose.Sheet()
    print(("\n=== %s %s: %s / %s ==="):format(c[1], c[2], sh.title, sh.fulltitle))
    print("CU: " .. sh.currently)
    print("Mood: " .. sh.glances.mood.TX)
    print("Ambition: " .. sh.glances.ambition.TX .. " | Motto: " .. tostring(sh.motto))
    print("\n-- Personality --\n" .. sh.bearing)
    print("\n-- History --\n" .. sh.history)
    print("\n-- Physical --\n" .. sh.physical)
  end
  -- The same with no other addon and nothing earned: what race and class alone give.
  local keep = { RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB, ns.char.deeds, ns.char.names, ns.char.milestones, ns.char.finds }
  RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB = nil, nil, nil
  ns.char.deeds, ns.char.names, ns.char.milestones, ns.char.finds = nil, nil, nil, nil
  local bare = { { "Dwarf", "PALADIN", "Alliance", 34 }, { "Scourge", "PRIEST", "Horde", 22 }, { "Troll", "SHAMAN", "Horde", 47 },
    { "Human", "WARLOCK", "Alliance", 15 }, { "Goblin", "ROGUE", "Horde", 28 }, { "NightElf", "DRUID", "Alliance", 52 },
    { "Orc", "DEATHKNIGHT", "Horde", 58 }, { "Gnome", "WARRIOR", "Alliance", 8 } }
  local lvl = UnitLevel
  for i, c in ipairs(bare) do
    UnitRace = function() return c[1], c[1] end
    UnitClass = function() return c[2], c[2] end
    UnitFactionGroup = function() return c[3] end
    UnitLevel = function() return c[4] end
    ns.char.seedName = "bare" .. i
    ns.World.slow = nil
    ns.Compose.SourcesChanged()
    local sh = ns.Compose.Sheet()
    print(("\n=== bare %s %s (%d): %s / %s | %s | %s ==="):format(c[1], c[2], c[4], sh.title, sh.fulltitle, tostring(sh.nickname), tostring(sh.motto)))
    for _, g in ipairs({ "mood", "lately", "company", "ambition", "marks" }) do print(g .. ": " .. sh.glances[g].TX) end
    print("\n-- Personality --\n" .. sh.bearing)
    print("\n-- History --\n" .. sh.history)
    print("\n-- Physical --\n" .. sh.physical)
  end
  -- Race and homeland (Sources/Kin.lua): a record a few weeks old, for four peoples.
  local kinSamples = {
    { "Scourge", "ROGUE", "Horde", "Tirisfal Glades", { ["Will of the Forsaken"] = { n = 34, m = 12 }, Cannibalize = { n = 50, m = 30 } },
      { scarlet = { n = 140 }, worgen = { n = 22 } }, { Orcish = 30, Gutterspeak = 5 }, { "Gutterspeak" }, { "Ruins of Lordaeron", "Stratholme" } },
    { "Dwarf", "HUNTER", "Alliance", "Stranglethorn Vale", { Stoneform = { n = 41, m = 9 } }, { darkiron = { n = 64 } },
      { Common = 12, Dwarvish = 30 }, { "Dwarvish" }, { "Uldaman", "Thandol Span" } },
    { "NightElf", "DRUID", "Alliance", "Darnassus", { Shadowmeld = { n = 80, m = 3 } }, { satyrs = { n = 31 } },
      { Common = 50 }, { "Darnassian" }, { "Moonglade", "Felwood" } },
    { "Tauren", "WARRIOR", "Horde", "Mulgore", { ["War Stomp"] = { n = 120, m = 18 } }, { centaur = { n = 210 }, quilboar = { n = 40 } },
      { Orcish = 20, Taurahe = 22 }, { "Taurahe" }, { "Red Rocks" } },
  }
  local keepZone = { state.zone, state.sub }
  for i, s in ipairs(kinSamples) do
    UnitRace = function() return s[1], s[1] end
    UnitClass = function() return s[2], s[2] end
    UnitFactionGroup = function() return s[3] end
    UnitLevel = function() return 44 end
    ns.char.seedName = "kin" .. i
    state.zone, state.sub = s[4], s[4]
    local racials = {}
    for name, r in pairs(s[5]) do racials[name] = { n = r.n, m = r.m, t = NOW - 2 * 86400 } end
    local foes = {}
    for key, f in pairs(s[6]) do foes[key] = { n = f.n, t = NOW - 86400 } end
    local known = { [1] = s[3] == "Horde" and "Orcish" or "Common", [2] = s[8][1] }
    local places = {}
    for k2, p in ipairs(s[9]) do places[p] = { t = NOW - k2 * 5 * 86400, last = NOW - 86400, n = 2 } end
    ns.char.kin = { since = NOW - 50 * 86400, time = { capital = 8 * 3600, home = 6 * 3600, abroad = 70 * 3600 }, zones = {},
      visits = { n = 3, log = { { t = NOW - 6 * 3600, away = 12 * 86400 } } }, racials = racials,
      mattered = { { t = NOW - 3 * 86400, name = next(s[5]), why = ({ Scourge = "fear", Dwarf = "poison", NightElf = "fight", Tauren = "low" })[s[1]] } },
      langs = s[7], known = known, default = known[1], places = places, foes = foes, lastCapital = NOW - 6 * 3600 }
    if i == 2 then ns.char.kin.lastCapital = NOW - 45 * 86400; ns.char.kin.visits.log = {} end
    ns.World.slow = nil
    ns.Compose.SourcesChanged()
    local sh = ns.Compose.Sheet()
    print(("\n=== kin %s %s in %s ==="):format(s[1], s[2], s[4]))
    for _, g in ipairs({ "lately", "marks" }) do print(g .. ": " .. sh.glances[g].TI .. ": " .. sh.glances[g].TX) end
    print("stats: " .. sh.stats.kinhome .. " | " .. sh.stats.racial .. " | " .. sh.stats.kinfoes)
    print("\n-- Personality --\n" .. sh.bearing)
    print("\n-- History --\n" .. sh.history)
    print("\n-- Physical --\n" .. sh.physical)
  end
  ns.char.kin = nil
  state.zone, state.sub = keepZone[1], keepZone[2]
  UnitLevel = lvl
  RPGDialogueCharDB, SocialDiaryCharDB, ChronicleCharDB = keep[1], keep[2], keep[3]
  ns.char.deeds, ns.char.names, ns.char.milestones, ns.char.finds = keep[4], keep[5], keep[6], keep[7]
  ns.Compose.SourcesChanged()
end

---------------------------------------------------------------------------
-- 0.23.0 review: regressions
---------------------------------------------------------------------------
print("\n--- 0.23.0 review ---")
do
  local C = ns.Compose
  -- History keeps to a budget: the least goes first, the start and the close stay.
  C.SourcesChanged(); C.Refresh()
  local full = C.History() or ""
  local function visible(s) return #(s:gsub("{col:%x+}", ""):gsub("{/col}", "")) end
  local keepBudget = C.HISTORY_BUDGET
  C.HISTORY_BUDGET = math.floor(visible(full) * 0.6)
  C.SourcesChanged(); C.Refresh()
  local short = C.History() or ""
  C.HISTORY_BUDGET = keepBudget
  local firstFull, firstShort = full:match("^[^%.]+%."), short:match("^[^%.]+%.")
  local lastFull = full:match("([^%.!%?\"]+[%.!%?]\"?)%s*$")
  check(visible(short) < visible(full) and firstFull == firstShort and lastFull and short:find(lastFull, 1, true),
    ("History over its budget sheds lines but keeps where it began and how it closes: %d -> %d"):format(visible(full), visible(short)))
  check(keepBudget >= 2000 and visible(full) <= keepBudget + 400, "History's budget is set, and the sample keeps near it: " .. visible(full))
  check(not full:find(" among them and ", 1, true), "the named foes felled don't muddle the list they join")

  -- A run that ends on the place's last master reached the end, whatever was skipped.
  local RS = ns.Runs.ShortOf
  check(RS({ place = "The Deadmines", of = 6, got = 1, full = false }, "Edwin VanCleef") == nil
    and RS({ place = "The Deadmines", of = 6, got = 2, full = false }, "Sneed") == 4,
    "never \"turned back after Edwin VanCleef, five masters short of the end\"")
  local hist = full
  check(not hist:find("after Edwin VanCleef, %a+ masters? short"), "History: no run turned back after the last master")

  -- The journal counts the people who helped as the mood says them ("three people tended ...").
  local jd = function() local j = ns.char.journal; return j and j.days and j.days[ns.Mood.Day()] end
  local h0, b0 = jd() and jd().healed or 0, jd() and jd().blessed or 0
  ns.Mood.Push("grateful", 20, "three people tended {their} wounds")
  ns.Mood.Push("grateful", 10, "blessings from four people")
  local h1, b1 = jd() and jd().healed or 0, jd() and jd().blessed or 0
  check(h1 - h0 == 3 and b1 - b0 == 4 and ns.Journal.CountIn("twenty-one") == 21,
    ("the journal counts helpers said in words: +%d healed, +%d blessed"):format(h1 - h0, b1 - b0))

  -- Work kinds agree with their number in the statistic.
  local Wk = ns.Sources.Work
  check(Wk.Stat({ kinds = { { kind = "bounty", n = 1 }, { kind = "bounty", n = 6 }, { kind = "rescue", n = 2 } } }, tostring)
    == "1 bounty, 6 bounties, 2 rescues", "work statistic: \"1 bounty\", \"6 bounties\", \"2 rescues\"")
end

-- Another player's pet or demon, brought down, is never kept by the name its owner gave it.
do
  local keepCL = CombatLogGetCurrentEventInfo
  local function kill(guid, name, flags)
    local line = { NOW, "PARTY_KILL", false, "Player-1-0001", "Aldric", 0x511, 0, guid, name, flags, 0 }
    CombatLogGetCurrentEventInfo = function() return unpack(line, 1, 11) end
    event("COMBAT_LOG_EVENT_UNFILTERED")
  end
  kill("Pet-0-1-0-1-300-0000AA", "Fluffy", 0x1148)
  kill("Creature-0-1-0-1-416-0000BB", "Grimnax", 0x1148)
  kill("Creature-0-1-0-1-300-0000CC", "Review Wolf", 0xa48)
  CombatLogGetCurrentEventInfo = keepCL
  local byName = ns.char.deeds and ns.char.deeds.kills and ns.char.deeds.kills.byName or {}
  check(byName.Fluffy == nil and byName.Grimnax == nil and (byName["Review Wolf"] or 0) >= 1,
    "a player's pet or demon killed isn't kept by name; a creature is")
  byName["Review Wolf"] = nil

  -- Killed while fighting one: the death isn't put down to it by name either.
  local G = { UnitExists = UnitExists, UnitCanAttack = UnitCanAttack, UnitName = UnitName,
    UnitPlayerControlled = UnitPlayerControlled, UnitIsDeadOrGhost = UnitIsDeadOrGhost }
  UnitExists = function(u) return u == "target" or u == "player" end
  UnitCanAttack = function(_, u) return u == "target" end
  UnitName = function(u) if u == "target" then return "Fluffy" end return G.UnitName(u) end
  UnitPlayerControlled = function(u) return u == "target" end
  event("PLAYER_REGEN_DISABLED")
  UnitIsDeadOrGhost = function() return true end
  event("PLAYER_DEAD")
  UnitIsDeadOrGhost = G.UnitIsDeadOrGhost
  event("PLAYER_REGEN_ENABLED")
  for k, v in pairs(G) do _G[k] = v end
  local leak = {}
  local function scan(t, path, seen)
    seen = seen or {}
    if seen[t] then return end
    seen[t] = true
    for k, v in pairs(t) do
      if v == "Fluffy" or k == "Fluffy" then leak[#leak + 1] = path .. "." .. tostring(k) end
      if type(v) == "string" and v:find("Fluffy", 1, true) then leak[#leak + 1] = path .. "." .. tostring(k) end
      if type(v) == "table" then scan(v, path .. "." .. tostring(k), seen) end
    end
  end
  scan(ns.char, "char")
  check(#leak == 0, "a player's pet that killed them isn't named in anything kept: " .. table.concat(leak, ", "))
end

-- 0.24.0: the profile icon by class, race and talents.
do
  local C = ns.Compose
  local was = { GetNumTalentTabs = GetNumTalentTabs, GetTalentTabInfo = GetTalentTabInfo, UnitSex = UnitSex,
    GetFileIDFromPath = GetFileIDFromPath, UnitClass = UnitClass, UnitRace = UnitRace }
  local trees = { { "Balance", 21 }, { "Feral Combat", 5 }, { "Restoration", 0 } }
  UnitClass = function() return "Druid", "DRUID" end
  UnitRace = function() return "Night Elf", "NightElf" end
  UnitSex = function() return 3 end
  GetNumTalentTabs = function() return #trees end
  GetTalentTabInfo = function(i) return trees[i][1], 136000 + i, trees[i][2], "bg" end
  local function icon() C.SourcesChanged(); C.Refresh(); return C.Icon() end
  check(icon() == "Spell_Nature_StarFall", "a Balance druid wears Starfall: " .. tostring(C.Icon()))
  trees[1][2], trees[2][2] = 5, 31
  check(icon() == "Ability_Racial_BearForm", "a Feral one, the bear: " .. tostring(C.Icon()))
  GetTalentTabInfo = function(i) return i, trees[i][1], "desc", 136000 + i, trees[i][2] end
  check(icon() == "Ability_Racial_BearForm", "on either talent API")
  GetTalentTabInfo = function(i) return trees[i][1], 136000 + i, trees[i][2], "bg" end
  trees[1][2], trees[2][2] = 0, 0
  check(icon() == "Achievement_Character_Nightelf_Female", "no talents yet: the face of their people: " .. tostring(C.Icon()))
  trees[1][2], trees[2][2] = 8, 8
  check(icon() == "Achievement_Character_Nightelf_Female", "too few points in any tree: still the portrait")
  -- A client with no talent functions at all (C_SpecializationInfo's one spec per class):
  -- the tree their casting leans on.
  GetNumTalentTabs, GetTalentTabInfo = nil, nil
  UnitSex = function() return 3 end
  UnitRace, UnitClass = function() return "Night Elf", "NightElf" end, function() return "Druid", "DRUID" end
  local castsWas = ns.char.casts
  ns.char.casts = { n = { Wrath = 1839, Moonfire = 126, Regrowth = 89, Rejuvenation = 44, ["Healing Touch"] = 8, ["Abolish Poison"] = 6 } }
  GetFileIDFromPath = nil
  check(icon() == "Spell_Nature_StarFall", "no talent functions: Starfall for a druid who casts Wrath most: " .. tostring(C.Icon()))
  check(ns.More.Speciality() == "Balance, by the spells most cast", "and Speciality says so: " .. tostring(ns.More.Speciality()))
  local styleWas = ns.cache.style
  ns.cache.style = nil
  check(C.Stats().role == "Spellcaster, by the spells most cast", "no group fights read: Role by the tree's part: " .. tostring(C.Stats().role))
  ns.cache.style = styleWas
  ns.char.casts = { n = { Wrath = 12, Regrowth = 10 } }
  check(C.HabitSpec() == nil, "too few casts to tell: no tree")
  ns.char.casts = { n = { Wrath = 300, Regrowth = 200, Rejuvenation = 150, Shred = 200 } }
  check(C.HabitSpec() == nil, "no tree with most of them: none")
  ns.char.casts = castsWas
  -- Age, eyes, height and body shape: never blank, in the race's terms.
  UnitSex, UnitRace = function() return 3 end, function() return "Night Elf", "NightElf" end
  UnitClass = function() return "Druid", "DRUID" end
  C.SourcesChanged(); C.Refresh()
  local eyes = C.Eyes()
  check(eyes and eyes.name == "Glowing silver" and eyes.hex == "c9d6e8", "a night elf's eyes are silver, as Physical says: " .. tostring(eyes and eyes.name))
  check(C.Height() == "Around six and a half feet", "height by race and body type: " .. tostring(C.Height()))
  check(C.Age() == "Centuries old, with the stillness to match", "age as the kaldorei count it, at level 22: " .. tostring(C.Age()))
  check(C.Build():find("^Tall and lithe"), "body shape opens on the race's frame: " .. tostring(C.Build()))
  UnitClass = function() return "Death Knight", "DEATHKNIGHT" end
  C.SourcesChanged(); C.Refresh()
  check(C.Eyes().name == "Glowing ice-blue", "a death knight's eyes, whatever the race")
  UnitRace, UnitClass = function() return "Human", "Human" end, function() return "Priest", "PRIEST" end
  C.SourcesChanged(); C.Refresh()
  local e1 = C.Eyes()
  C.SourcesChanged(); C.Refresh()
  check(e1 and C.Eyes().name == e1.name, "a human's eye colour is picked once and stays: " .. tostring(e1 and e1.name))
  UnitSex = function() return 2 end
  C.SourcesChanged(); C.Refresh()
  check(C.Height() == "Around six feet" and C.Age():find("^In the prime of life"), "a human man's height and age")
  check(C.RelationshipStatus() == 1 or (ns.cache.sd and ns.cache.sd.partner), "no partner named: Single, never unset")
  ns.UI.Update(true)
  local pc = profiles[ns.char.profileID].player.characteristics
  check(pc.AG and pc.AG ~= "" and pc.EC and pc.EH and pc.HE and pc.WE, "written to Total RP 3: AG, EC (with EH), HE, WE")
  for k, v in pairs(was) do _G[k] = v end
  C.SourcesChanged(); C.Refresh()
end

-- 0.24.0: a client with secret values keeps the combat log to itself; asking for it would
-- bring up the game's "blocked from an action" warning on every load.
do
  local was = issecretvalue
  check(ns.Restricted("COMBAT_LOG_EVENT_UNFILTERED") == false, "without secret values the combat log is asked for as before")
  issecretvalue = function() return false end
  check(ns.Restricted("COMBAT_LOG_EVENT_UNFILTERED") == true and ns.On("COMBAT_LOG_EVENT_UNFILTERED", function() end) == false,
    "with them it isn't asked for at all")
  check(ns.Restricted("PLAYER_LEVEL_UP") == false, "and every other event still is")
  issecretvalue = was
end

-- 0.24.0: a building some clients give as the zone isn't a land.
do
  local W = ns.World
  local maps = {
    [947] = { mapID = 947, name = "Azeroth", mapType = 1, parentMapID = 0 },
    [1415] = { mapID = 1415, name = "Eastern Kingdoms", mapType = 2, parentMapID = 947 },
    [1431] = { mapID = 1431, name = "Duskwood", mapType = 3, parentMapID = 1415 },
    [1429] = { mapID = 1429, name = "Elwynn Forest", mapType = 3, parentMapID = 1415 },
    [1581] = { mapID = 1581, name = "The Deadmines", mapType = 4, parentMapID = 1436 },
    [9001] = { mapID = 9001, name = "Darkshire Town Hall", mapType = 5, parentMapID = 1431 },
  }
  for i = 1, 12 do maps[9100 + i] = { mapID = 9100 + i, name = "Filler " .. i, mapType = 3, parentMapID = 1415 } end
  local here = 1431
  local cmapWas, zoneWas = C_Map, GetRealZoneText
  C_Map = {
    GetMapInfo = function(id) return maps[id] end,
    GetBestMapForUnit = function() return here end,
    GetMapChildrenInfo = function(root)
      local out = {}
      for id, m in pairs(maps) do if id ~= root then out[#out + 1] = m end end
      return out
    end,
  }
  W.ResetLands()
  local folded = W.FoldLands({ { name = "Scarlet Raven Tavern", t = 10 }, { name = "Duskwood", t = 20 },
    { name = "Darkshire Town Hall", t = 30 }, { name = "Elwynn Forest", t = 5 } })
  check(#folded == 2 and folded[1].name == "Elwynn Forest" and folded[2].name == "Duskwood" and folded[2].t == 20,
    "a tavern isn't a land, a town hall counts as Duskwood: " .. tostring(#folded))
  GetRealZoneText = function() return "Scarlet Raven Tavern" end
  local zone, building = W.Where(false)
  check(zone == "Duskwood" and building == "Scarlet Raven Tavern", "inside the tavern, the zone is Duskwood: " .. tostring(zone))
  check(W.Land("Scarlet Raven Tavern") == "Duskwood", "and the tavern is remembered by its zone")
  check(W.Where(true) == "Scarlet Raven Tavern", "an instance keeps the name the game gives")
  GetRealZoneText = function() return "Elwynn Forest" end
  check(W.Where(false) == "Elwynn Forest", "a zone the map hasn't caught up with stays itself")
  C_Map, GetRealZoneText = cmapWas, zoneWas
  ns.db.innerAreas = nil
  W.ResetLands()
end

-- The README lists every field `/atrp claim` and `/atrp release` take (the retired ones aside).
do
  local fh = io.open("README.md")
  local readme = fh and fh:read("*a") or ""
  if fh then fh:close() end
  local fieldsLine = readme:match("\nFields: ([^\n]+)") or ""
  local retired, missing = {}, {}
  for _, st in ipairs(ns.Compose.STATS) do if st.retired then retired["stat_" .. st.key] = true end end
  for _, k in ipairs(ns.TRP.ORDER) do
    if not retired[k] and not fieldsLine:find("`" .. k .. "`", 1, true) then missing[#missing + 1] = k end
  end
  check(#missing == 0, "README lists every field: " .. table.concat(missing, ", "))
  local function slurp(p) local h = io.open(p); local s = h and h:read("*a") or ""; if h then h:close() end; return s end
  local toc, changes = slurp("AutoTRP/AutoTRP.toc"), slurp("CHANGELOG.md")
  local firstRelease = changes:match("\n## (%d+%.%d+%.%d+) ")
  check(toc:find("## Version: " .. ns.VERSION, 1, true) and toc:find("|cff8a8a8a" .. ns.VERSION .. "|r", 1, true)
    and firstRelease == ns.VERSION,
    "the version agrees in Core.lua, the .toc and the changelog: " .. ns.VERSION)
end

-- Event payloads are passed on whole, with no table built per handler where nothing is secret.
do
  local got
  ns.On("AUTOTRP_TEST_EVENT", function(_, a, b, c) got = { a, b, c } end)
  event("AUTOTRP_TEST_EVENT", 1, nil, "x")
  check(got and got[1] == 1 and got[2] == nil and got[3] == "x", "event arguments reach handlers, nils and all")
end

-- Fixes: alignment title, time alone, /atrp release without a profile
do
  check(ns.Sources.RPGD.AlignTitle({ light = 55, order = 0, honor = -90 }, "Alliance") == "Silvertongue", "the strongest lean names the title")
  local before = ns.char.mood.lastSocial
  ns.char.mood.lastSocial = NOW - 3 * 3600
  event("GROUP_ROSTER_UPDATE")
  check(ns.char.mood.lastSocial == NOW, "leaving a group starts the time alone from now")
  ns.char.mood.lastSocial = before
  local id = ns.char.profileID
  ns.char.profileID = nil
  local printed, oldPrint = {}, ns.Print
  ns.Print = function(m) printed[#printed + 1] = m end
  SlashCmdList.AUTOTRP("release history")
  ns.Print, ns.char.profileID = oldPrint, id
  check(printed[1] and printed[1]:find("Choose a profile first"), "release without a profile says so: " .. tostring(printed[1]))
end

-- Smaller triggers (Sources/Triggers.lua): each one is something the game reports.
do
  local T, W = ns.Triggers, ns.Words
  local st = ns.char.mood
  local function emo(name) return st.emo[name] or 0 end
  local function reason(name) return tostring(st.why[name]) end
  T.Reset()

  local before = emo("sociable")
  event("CHAT_MSG_WHISPER", "hello", "Mirelle")
  check(emo("sociable") > before and reason("sociable") == "a word in private", "a whisper")
  local after = emo("sociable")
  event("CHAT_MSG_WHISPER", "hello again", "Mirelle")
  check(emo("sociable") == after, "but not every whisper")
  event("PARTY_INVITE_REQUEST", "Mirelle")
  check(reason("sociable") == "asked along by Mirelle", "an invitation: " .. reason("sociable"))

  local oldGroup = IsInGroup
  IsInGroup = function() return true end
  event("GROUP_ROSTER_UPDATE")
  IsInGroup = function() return false end
  event("GROUP_ROSTER_UPDATE")
  check(reason("lonely") == "the group went separate ways", "the group parts")
  IsInGroup = oldGroup

  event("BATTLEFIELDS_SHOW")
  check(ns.World.Context().kind == "battlemaster", "a battlemaster")
  event("PETITION_SHOW")
  check(ns.World.Context().kind == "charter", "a charter to sign")
  event("CONFIRM_SUMMON")
  check(ns.World.Context().kind == "summoned", "a summons")

  local oldMail = HasNewMail
  HasNewMail = function() return true end
  event("UPDATE_PENDING_MAIL")
  check(reason("newsy") == "post waiting", "post waiting")
  HasNewMail = oldMail
  event("UI_ERROR_MESSAGE", 3, "Inventory is full.")
  check(reason("burdened") == "no room left to carry anything", "a full pack")
  event("CHARACTER_POINTS_CHANGED", -1)
  check(reason("satisfied"):find("honed"), "talent points spent")

  -- The weather of a land, going back to where you started, a campfire.
  local world = {}
  for k, v in pairs(ns.cache.world) do world[k] = v end
  world.zone, world.zoneKey, world.subzone = "Winterspring", "Winterspring", nil
  world.indoors, world.resting, world.instance, world.night = false, false, nil, true
  local scores = ns.Mood.Scores(world)
  check((scores.chilled or 0) >= 20, "the cold of Winterspring at night: " .. tostring(scores.chilled))
  world.indoors = true
  check(not ns.Mood.Scores(world).chilled, "not indoors")
  world.indoors = false
  world.zone, world.zoneKey, world.night, world.hour = "Tanaris", "Tanaris", false, 13
  scores = ns.Mood.Scores(world)
  check((scores.sweltering or 0) >= 20 and not scores.chilled, "the midday heat of Tanaris: " .. tostring(scores.sweltering))
  world.night = true
  check(not ns.Mood.Scores(world).sweltering, "no heat at night")
  world.zone, world.zoneKey, world.level, world.race = "Elwynn Forest", "Elwynn Forest", 40, "Human"
  check((ns.Mood.Scores(world).nostalgic or 0) >= 16, "a veteran back where they started")
  world.level = 12
  check(not ns.Mood.Scores(world).nostalgic, "a beginner isn't wistful for home")
  world.auras = { names = { ["Cozy Fire"] = true } }
  local _, why = ns.Mood.Scores(world)
  local warm = false
  for _, r in ipairs(why.ease or {}) do if r == "by a campfire" then warm = true end end
  check(warm, "a campfire's warmth")

  -- More seasons, on the same dates as Sources/Seasons.lua.
  local oldDate = date
  for _, c in ipairs({ { 5, 3, "children" }, { 11, 2, "dead" }, { 9, 14, "harvest" } }) do
    date = function(fmt, t) if fmt == "*t" then return { month = c[1], day = c[2] } end return oldDate(fmt, t) end
    local f = ns.World.Festival()
    check(f == c[3] and W.FESTIVALS[f] ~= nil, "the festive mood knows " .. c[3])
  end
  date = oldDate

  -- Every moment has words, and every spell's mood and moment exists.
  local missing = {}
  for kind in pairs(ns.World.CONTEXT_LENGTH) do
    if not W.ACTIVITY[kind] then missing[#missing + 1] = kind end
  end
  for _, def in pairs(W.SPELLS) do
    if def.mood and not W.MOODS[def.mood[1]] then missing[#missing + 1] = def.mood[1] end
    if def.context and not W.ACTIVITY[def.context] then missing[#missing + 1] = def.context end
  end
  for _, places in pairs(W.RACE_PLACES) do for _, v in pairs(places) do if not W.MOODS[v[1]] then missing[#missing + 1] = v[1] end end end
  for _, places in pairs(W.CLASS_PLACES) do for _, v in pairs(places) do if not W.MOODS[v[1]] then missing[#missing + 1] = v[1] end end end
  check(#missing == 0, "every moment has words and every trigger a mood: " .. table.concat(missing, ", "))
  ns.World.SetContext("none")
end

-- Audit fixes: trims that crashed or forgot the newest, a run in wings, homecomings
do
  local U = ns.U
  local B = ns.Sources.Bestiary
  local b = B.Store()
  b.types = { Beast = { kills = 10, last = NOW, zones = {} } }
  for i = 1, 9 do b.types.Beast.zones["Zone " .. i] = i end
  local ok, err = pcall(B.Trim)
  check(ok and U.Count(b.types.Beast.zones) == B.KEEP_ZONES and b.types.Beast.zones["Zone 9"] and not b.types.Beast.zones["Zone 1"],
    "a creature's zones are trimmed by count, without an error: " .. tostring(err))
  local SS = ns.Sources.Self
  local st = SS.Store and SS.Store() or ns.char.self
  if st and type(st.npcs) == "table" then
    for i = 1, SS.KEEP_NPCS + 2 do st.npcs["Npc " .. i] = { n = 5, last = NOW - i } end
    UnitGUID = function(u) return u == "npc" and "Creature-0-1-2-3-4-5" or "Player-1" end
    local oldName = UnitName
    UnitName = function(u) if u == "npc" then return "Brand New Vendor" end return oldName(u) end
    SS.MetNPC("vendor")
    UnitName = oldName
    check(st.npcs["Brand New Vendor"] and st.npcs["Brand New Vendor"].n == 1, "a new NPC is kept even when the list is full")
  end
  local out = {}
  local ok2, err2 = pcall(ns.Runs.Stats, { delves = { runs = {}, places = { sm = { name = "the Scarlet Monastery", best = 3, clears = 1,
    entry = { wings = { {}, {} } } } } } }, out)
  check(ok2 and out.deepest and out.deepest:find("3 masters"), "the deepest run in a place with wings: " .. tostring(out.deepest) .. " / " .. tostring(err2))
end

-- Every glance reads with a subject: each line a glance can draw on (gathered as the tests
-- ran, plus every mood's lines for every race and class) opens in a way Compose.Subject knows,
-- and comes out as a sentence with a subject for they, she and he.
do
  local C, U, W = ns.Compose, ns.U, ns.Words
  local world = { race = "Human", class = "PRIEST", pet = "Fang", money = 100, gear = { offType = "Shields",
    names = { [1] = "Cap", [3] = "Mantle", [5] = "Vest", [15] = "Cape", [16] = "Mace", [17] = "Buckler", [18] = "Bow" } } }
  for key in pairs(W.MOODS) do
    for _, r in ipairs({ "Human", "Dwarf", "Gnome", "NightElf", "Orc", "Troll", "Tauren", "Scourge" }) do
      for _, cl in ipairs({ "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }) do
        world.race, world.class = r, cl
        for _, t in ipairs(ns.Mood.Tells(key, world) or {}) do glanceLines[t] = true end
      end
    end
  end
  for key in pairs(W.CALM) do
    for _, t in ipairs(ns.Mood.Tells("calm:" .. key, world) or {}) do glanceLines[t] = true end
  end
  local unknown, bad, n, shapes = {}, {}, 0, {}
  local oldPron = ns.TRP.CustomPronouns
  for line in pairs(glanceLines) do
    -- Lines that start lower-case are pieces joined into a sentence, not openings.
    local filled = U.Pron((line:gsub("{(%a+)}", function(k)
      if k == "they" or k == "them" or k == "their" or k == "themselves" or k == "they've" or k == "they're"
        or k == "s" or k == "es" or k == "ies" or k == "are" or k == "have" then return nil end
      return "Thing"
    end)))
    -- A line opening with a tag opens with a name from the game: its own subject.
    if filled:find("^%u") and not line:find("^{") then
      n = n + 1
      local shape = C.GlanceShape(filled, world)
      local w = filled:match("^([%a'%-]+)")
      if not shape then unknown[#unknown + 1] = filled
      elseif os.getenv("GLANCES") then
        ns.TRP.CustomPronouns = function() return os.getenv("GLANCES") end
        shapes[#shapes + 1] = shape .. "\t" .. C.Subject(filled, "Aldric", world)
      end
      for _, pron in ipairs({ "they/them", "she/her", "he/him" }) do
        ns.TRP.CustomPronouns = function() return pron end
        local out = C.Subject(filled .. (filled:find("[%.!%?]\"?$") and "" or ".") .. " Smiles.", "Aldric", world)
        local first, second = out:match("^(.-[%.!%?]\"?) (.*)$")
        first = first or out
        local function problem(why) bad[#bad + 1] = pron .. " " .. why .. ": " .. out end
        if out:find("  ") or out:find(" ,") then problem("spacing") end
        if shape and shape ~= "subject" and not first:find("^Aldric") then problem("no name first") end
        if not (out:find("They smile%.$") or out:find("She smiles%.$") or out:find("He smiles%.$")) then
          problem("the pronoun's verb")
        end
      end
    end
  end
  ns.TRP.CustomPronouns = oldPron
  table.sort(unknown); table.sort(shapes)
  if os.getenv("GLANCES") then print("\n" .. table.concat(shapes, "\n")) end
  check(n > 500 and #unknown == 0, "every glance line opens in a way that takes a subject (" .. n .. " lines): "
    .. table.concat(unknown, " | "))
  check(#bad == 0, "and reads with one, for they, she and he: " .. table.concat(bad, " | ", 1, math.min(#bad, 20)))
  -- The written glances say who
  local gl = C.Glances(ns.Mood.Current(ns.cache.world), true)
  for _, k in ipairs({ "mood", "lately", "company", "marks" }) do
    local tx = gl[k] and gl[k].TX or ""
    check(C.GlanceShape(tx, ns.cache.world) == "subject" or tx:find("^%u%l+ ") , k .. " glance has a subject: " .. tx)
  end
  check(C.Subject("Jaw clenched, hand on his Mace.", "Aldric") == "Aldric's jaw is clenched, hand on his Mace.", "a body part takes the name's")
  check(C.Subject("A booming laugh.", "Aldric") == "Aldric has a booming laugh.", "a thing they have takes has: " .. C.Subject("A booming laugh.", "Aldric"))
  check(C.Subject("Just back from the Deadmines.", "Aldric") == "Aldric is just back from the Deadmines.", "an adverb before a description takes is")
  ns.TRP.CustomPronouns = function() return "they/them" end
  check(C.Subject("Nostrils flared. Doesn't like the smell of this place.", "Aldric") == "Aldric's nostrils are flared. They don't like the smell of this place.", "the next sentence takes the pronoun, its verb agreeing")
  ns.TRP.CustomPronouns = oldPron
end

-- The tests from here on each put back what they change. Settings are noted now and compared at the
-- end, so a test that forgets (leaving, say, every field switched off) is caught at once.
local settingsBefore
do
  settingsBefore = { enabled = ns.db.enabled, fields = {}, sources = {}, options = {} }
  for k, v in pairs(ns.db.fields or {}) do settingsBefore.fields[k] = v end
  for k, v in pairs(ns.db.sources or {}) do settingsBefore.sources[k] = v end
  for _, opt in ipairs(ns.UI.OPTIONS or {}) do
    if opt.path and opt.path[1] ~= "fields" and opt.path[1] ~= "sources" then
      local t = ns.db
      for j = 1, #opt.path - 1 do t = type(t) == "table" and t[opt.path[j]] or nil end
      local key = table.concat(opt.path, ".")
      settingsBefore.options[key] = { t = t, k = opt.path[#opt.path], v = type(t) == "table" and t[opt.path[#opt.path]] or nil }
    end
  end
end

-- The kill tally keeps only the creatures killed most once it grows past its cap (and some slack).
do
  local D = ns.Sources.Deeds
  local keep = ns.char.deeds
  ns.char.deeds = nil
  D.Read()
  local d = ns.char.deeds
  local cap = D.KEEP_KILL_NAMES
  d.kills = d.kills or {}
  d.kills.byName, d.kills.names = {}, cap + 100
  for i = 1, cap + 100 do d.kills.byName["Beast " .. i] = i end
  D.TrimKills()
  check(d.kills.names == cap + 100, "the kill tally isn't trimmed until it's past its cap and slack")
  d.kills.byName["Beast 0"], d.kills.names = 0, cap + 101
  D.TrimKills()
  local count = 0
  for _ in pairs(d.kills.byName) do count = count + 1 end
  check(count == cap and d.kills.names == cap and d.kills.byName["Beast " .. (cap + 100)] and not d.kills.byName["Beast 100"]
    and not d.kills.byName["Beast 0"], "past its cap, the kill tally keeps the creatures killed most: " .. count)
  ns.char.deeds = keep
end

-- Solitude: no share until three hours are counted; how long alone, and companions met again.
do
  local Co = ns.Sources.Company
  local keep, keepGrouped = ns.char.company, state.grouped
  state.grouped = false
  ns.char.company = { since = NOW - 86400, time = { group = 3600, alone = 3600 }, companions = {
    a = { n = 3, last = NOW - 86400 }, b = { n = 1, last = NOW - 30 * 86400 }, c = { n = 2, last = NOW - 20 * 86400 } } }
  local sol = Co.Solitude()
  check(sol.share == nil and sol.neverGrouped and sol.aloneFor == 86400 and sol.recurring == 2 and sol.week == 1 and sol.known == 3,
    "solitude: no share under three hours, alone since the start, companions met again and this week counted")
  ns.char.company.time.alone, ns.char.company.lastGrouped = 3 * 3600, NOW - 600
  sol = Co.Solitude()
  check(sol.share == 0.25 and sol.aloneFor == 600 and not sol.neverGrouped, "solitude: the share grouped, and time since the last group")
  state.grouped = true
  sol = Co.Solitude()
  check(sol.aloneFor == nil, "solitude: no time alone while in a group")
  ns.char.company, state.grouped = keep, keepGrouped
end

-- A stretch of time as a person says it, at each boundary.
do
  local Span = ns.Sources.Company.Span
  local cases = { { -1, nil }, { "x", nil }, { 0, "a few minutes" }, { 19 * 60, "a few minutes" }, { 20 * 60, "half an hour" },
    { 45 * 60, "an hour or so" }, { 2 * 3600, "a couple of hours" }, { 5 * 3600, "some hours" }, { 86400, "a day" },
    { 3 * 86400, "three days" }, { 7 * 86400, "a week" }, { 14 * 86400, "a fortnight" }, { 21 * 86400, "three weeks" },
    { 30 * 86400, "a month" }, { 90 * 86400, "three months" }, { 400 * 86400, "more than a year" } }
  local bad = {}
  for _, c in ipairs(cases) do
    if Span(c[1]) ~= c[2] then bad[#bad + 1] = tostring(c[1]) .. "=" .. tostring(Span(c[1])) end
  end
  check(#bad == 0, "a stretch of time reads as a person says it: " .. table.concat(bad, ", "))
end

-- Flights: one per time control is lost to a taxi, not for a stun, not twice in one flight.
do
  local D = ns.Sources.Deeds
  D.Read()
  local d = ns.char.deeds
  local f0, keepTaxi, onTaxi = d.flights, UnitOnTaxi, false
  UnitOnTaxi = function() return onTaxi end
  event("PLAYER_CONTROL_LOST"); event("PLAYER_CONTROL_GAINED")            -- a stun
  onTaxi = true
  event("PLAYER_CONTROL_LOST"); event("PLAYER_CONTROL_LOST")              -- one flight
  event("PLAYER_CONTROL_GAINED"); event("PLAYER_CONTROL_LOST")            -- and another
  onTaxi = false; event("PLAYER_CONTROL_GAINED")
  UnitOnTaxi = keepTaxi
  check(d.flights - f0 == 2, "a flight is counted once each time, a stun isn't: " .. (d.flights - f0))
  d.flights = f0
end

-- How much a beast counts: its level over yours plus its kind; and which jobs earn a name.
do
  local B, D = ns.Sources.Bestiary, ns.Sources.Deeds
  check(B.Weight("normal", 2) == 2 and B.Weight("elite", 0) == 6 and B.Weight("rare", -1) == 2 and B.Weight("worldboss", 10) == 30
    and B.Weight(nil, nil) == 0, "a beast counts for its level over yours and its kind")
  check(D.EarnsName("Princess Must Die!") and D.EarnsName("Wanted: \"Hogger\"") and not D.EarnsName("Wanted: Syndicate Personnel")
    and not D.EarnsName("The Killing Fields") and not D.EarnsName(nil), "a famous job or a bounty on someone earns a name; a plain job doesn't")
end

-- How a run is judged against the place's masters: the wing, a full clear, who's left standing.
do
  local Dv = ns.Sources.Delves
  local function run(place, ...) local b = {}; for _, n in ipairs({ ... }) do b[#b + 1] = { name = n } end return { place = place, bosses = b } end
  local j = Dv.Judge(run("Scarlet Monastery", "Houndmaster Loksey", "Arcanist Doan", "Arcanist Doan"))
  check(j.wing == "the Library" and j.full and j.got == 2 and j.of == 2 and j.standing == nil,
    "a run is judged by its wing, and a master killed twice counts once")
  j = Dv.Judge(run("Scarlet Monastery", "High Inquisitor Fairbanks"))
  check(j.wing == "the Cathedral" and not j.full and j.got == 1 and j.of == 3 and j.standing == "Scarlet Commander Mograine",
    "a wing left half done names the first master still standing")
  j = Dv.Judge(run("The Deadmines", "Rhahk'Zor", "Sneed", "Gilnid", "Mr. Smite", "Captain Greenskin", "Edwin VanCleef"))
  check(j.full and j.got == 6 and j.of == 6, "a place without wings: every master down is a full clear")
  j = Dv.Judge(run("Nowhere Known", "Someone", "Someone Else"))
  check(j.got == 2 and j.of == nil and j.full == nil, "a place not on the list: only how many fell")
end

-- The dungeon list holds together: every alias leads to a place, every place has masters and
-- lines, and no master is listed twice in one place.
do
  local W, Dv = ns.Words, ns.Sources.Delves
  local bad = {}
  for alias, to in pairs(W.DELVE_ALIAS) do if not W.DELVES[to] then bad[#bad + 1] = "alias " .. alias end end
  for name, e in pairs(W.DELVES) do
    local wings = e.wings or { { bosses = e.bosses } }
    local seen = {}
    for _, w in ipairs(wings) do
      if type(w.bosses) ~= "table" or #w.bosses == 0 then bad[#bad + 1] = name .. " has a wing with no masters" end
      for _, b in ipairs(w.bosses or {}) do
        if seen[b] then bad[#bad + 1] = name .. " lists " .. b .. " twice" end
        seen[b] = true
      end
    end
    if type(e.lines) ~= "table" or #e.lines == 0 then bad[#bad + 1] = name .. " has no lines" end
  end
  check(#bad == 0, "the dungeon list holds together: " .. table.concat(bad, "; "))
  check(Dv.Place("Stockade") == W.DELVES["The Stockade"] and Dv.Place("Nowhere") == nil and Dv.Place(nil) == nil,
    "a place is found by any of its names")
end

-- A class's own quest: the first one their level allows and they haven't done.
do
  local G = ns.Sources.Goals
  local keep, known = IsPlayerSpell, {}
  IsPlayerSpell = function(id) return known[id] == true end
  local function goal(level) local g = G.ClassQuest({ class = "WARLOCK", level = level }); return g and g.key end
  known[697] = true
  local a, b = goal(9), goal(25)
  known[712] = true
  local c = goal(25)
  known = {}
  local d = goal(25)
  IsPlayerSpell = keep
  check(a == nil and b == "succubus" and c == nil and d == "voidwalker",
    "a class quest is the first their level allows and they haven't done: " .. table.concat({ tostring(a), tostring(b), tostring(c), tostring(d) }, "/"))
end

-- Homecomings: each one counted, only the last six kept, how long away in whole seconds.
do
  local K = ns.Sources.Kin
  local d = K.Store and K.Store()
  if d then
    local keepVisits = d.visits
    d.visits = {}
    for i = 1, 8 do K.Homecoming(i * 86400 + 0.5) end
    local v = d.visits
    check(v.n == 8 and #v.log == 6 and v.log[1].away == 3 * 86400 and v.log[6].away == 8 * 86400,
      "homecomings are counted, and only the last six are kept: " .. tostring(v.n) .. "/" .. #v.log)
    d.visits = keepVisits
  else
    check(false, "Kin has a store to test homecomings with")
  end
end

-- When a racial mattered, by health and combat: low for the desperate ones, mending, a fight.
do
  local K = ns.Sources.Kin
  local kHP, kMax, kLock, kCombat = UnitHealth, UnitHealthMax, InCombatLockdown, UnitAffectingCombat
  local hp, fighting = 100, false
  UnitHealth, UnitHealthMax = function() return hp end, function() return 100 end
  InCombatLockdown, UnitAffectingCombat = function() return fighting end, function() return fighting end
  local r = {}
  hp = 30; r[#r + 1] = tostring(K.Mattered("Blood Fury")); r[#r + 1] = tostring(K.Mattered("Cannibalize"))
  hp = 50; r[#r + 1] = tostring(K.Mattered("Blood Fury")); r[#r + 1] = tostring(K.Mattered("Cannibalize"))
  hp = 90; r[#r + 1] = tostring(K.Mattered("Cannibalize"))
  r[#r + 1] = tostring(K.Mattered("Shadowmeld")); fighting = true; r[#r + 1] = tostring(K.Mattered("Shadowmeld"))
  r[#r + 1] = tostring(K.Mattered("Not A Racial"))
  UnitHealth, UnitHealthMax, InCombatLockdown, UnitAffectingCombat = kHP, kMax, kLock, kCombat
  check(table.concat(r, ",") == "low,mend,nil,mend,nil,nil,fight,nil",
    "a racial matters when health is low, when mending is needed, or in a fight: " .. table.concat(r, ","))
end

-- Quests taken: when the list passes forty, only the ones still in the log are kept (and the new one).
do
  local G = ns.Sources.Goals
  local kN, kT, kTaken = GetNumQuestLogEntries, GetQuestLogTitle, ns.char.questsTaken
  local open = { "The Fargodeep Mine", "Red Linen Goods" }
  GetNumQuestLogEntries = function() return #open end
  GetQuestLogTitle = function(i) return open[i], 10, nil, false, nil, 0, nil, 100 + i end
  G.Invalidate(); G.Log()
  ns.char.questsTaken = {}
  for i = 1, 40 do ns.char.questsTaken["Old Job " .. i] = NOW - i end
  for _, t in ipairs(open) do ns.char.questsTaken[t] = NOW - 100 end
  G.Taken("A Fresh Start")
  local left = {}
  for k in pairs(ns.char.questsTaken) do left[#left + 1] = k end
  table.sort(left)
  check(table.concat(left, "|") == "A Fresh Start|Red Linen Goods|The Fargodeep Mine",
    "past forty quests taken, only those still in the log are kept: " .. table.concat(left, "|"))
  GetNumQuestLogEntries, GetQuestLogTitle, ns.char.questsTaken = kN, kT, kTaken
  G.Invalidate()
end

-- Pets are listed by how often they've been at your side, then by name; a damaged entry is skipped.
do
  local Co = ns.Sources.Company
  local keep = ns.char.company
  ns.char.company = { pets = { Fang = { kind = "wolf", n = 5 }, Bramble = { kind = "boar", n = 9 }, Ash = { kind = "cat", n = 5 },
    Broken = "not a table" } }
  local names = {}
  for _, p in ipairs(Co.Pets()) do names[#names + 1] = p.name end
  check(table.concat(names, ",") == "Bramble,Ash,Fang", "pets are listed by time together, then by name: " .. table.concat(names, ","))
  ns.char.company = keep
end

-- The guild: how many others are about (not counting yourself), and since when, only for the same guild.
do
  local Co = ns.Sources.Company
  local keep, kNum = ns.char.company, GetNumGuildMembers
  ns.char.company = { guild = { name = "Silver Lanterns", since = NOW - 86400 } }
  GetNumGuildMembers = function() return 40, 40, 6 end
  local g = Co.Guild({ guild = "Silver Lanterns", guildRank = "Member" })
  check(g.total == 40 and g.online == 5 and g.since == NOW - 86400 and g.rank == "Member",
    "the guild: members, others about (yourself not counted), and since when")
  GetNumGuildMembers = function() return 40, 40, 1 end
  g = Co.Guild({ guild = "Another Guild" })
  check(g.online == nil and g.since == nil, "alone online, nobody is about; another guild has no 'since'")
  check(Co.Guild({}) == nil and Co.Guild(nil) == nil, "no guild, nothing")
  ns.char.company, GetNumGuildMembers = keep, kNum
end

-- Time away from home, in words.
do
  local Days, D = ns.Sources.Kin.Days, 86400
  local got = { Days(3600), Days(D), Days(3 * D), Days(15 * D), Days(29 * D), Days(31 * D), Days(95 * D) }
  check(table.concat(got, "|") == "a day|a day|three days|two weeks|four weeks|over a month|over three months",
    "time away from home reads in days, weeks and months: " .. table.concat(got, "|"))
end

-- The small word helpers in Core.lua.
do
  local U = ns.U
  local r = {
    U.Join({}), U.Join({ "Fang" }), U.Join({ "a", "b", "c" }),
    U.Humanize("silver_hand_recruit"), U.Truncate("short", 10), U.Truncate("the quick brown fox jumps", 14),
    U.Plural(1, "wolf", "wolves"), U.Plural(2, "wolf", "wolves"), U.Plural(3, "boar"),
    U.Number(7), U.Number(42), U.Number(1234567),
    U.Roughly(50), U.Roughly(150), U.Roughly(500), U.Roughly(1500), U.Roughly(5000), U.Roughly(100), U.Roughly(1000),
    tostring(U.Clamp(-1, 0, 5)), tostring(U.Clamp(9, 0, 5)), tostring(U.Clamp(3, 0, 5)),
  }
  local want = { "", "Fang", "a, b and c", "Silver Hand Recruit", "short", "the quick...",
    "wolf", "wolves", "boars", "seven", "forty-two", "1,234,567",
    "fifty", "more than a hundred", "hundreds of", "well over a thousand", "thousands of", "a hundred", "a thousand", "0", "5", "3" }
  local bad = {}
  for i = 1, #want do if r[i] ~= want[i] then bad[#bad + 1] = i .. ":" .. tostring(r[i]) end end
  check(#bad == 0, "Core's word helpers (join, humanize, truncate, plural, numbers, roughly, clamp): " .. table.concat(bad, ", "))
end

-- Pronouns from the profile, by the first whole word.
do
  local U, keep = ns.U, ns.TRP.CustomPronouns
  local function sub(p) ns.TRP.CustomPronouns = function() return p end; return U.Pronouns().sub end
  local got = { sub("she/her"), sub("She"), sub("her/hers"), sub("he/him"), sub("He/They"), sub("him"), sub("they/them"),
    sub("hero"), sub("shell"), sub(nil) }
  ns.TRP.CustomPronouns = keep
  check(table.concat(got, ",") == "she,she,she,he,he,he,they,they,they,they",
    "pronouns are read by the first whole word, so her/hers is she: " .. table.concat(got, ","))
end

-- The people dealt with: a town's generic guards are skipped, a named one who gives jobs isn't.
do
  local S = ns.Sources.Self
  local kGUID, kName, kPlayer = UnitGUID, UnitName, UnitIsPlayer
  local who
  UnitGUID = function(u) if u == "npc" then return "Creature-0-1-" .. who end return kGUID(u) end
  UnitName = function(u) if u == "npc" then return who end return kName(u) end
  UnitIsPlayer = function(u) if u == "npc" then return false end return kPlayer(u) end
  local got = {}
  for _, n in ipairs({ "Deathguard Simmer", "Deathguard Elite", "Guard Thomas", "Stormwind City Guard", "Orgrimmar Grunt" }) do
    who = n; got[#got + 1] = tostring(S.NPCName())
  end
  UnitGUID, UnitName, UnitIsPlayer = kGUID, kName, kPlayer
  check(table.concat(got, "|") == "Deathguard Simmer|nil|Guard Thomas|nil|nil",
    "generic guards are skipped, named ones who give jobs are people: " .. table.concat(got, "|"))
end

-- Inns by a whole word in the name; a hall, a library or a graveyard outpost isn't one.
do
  local IsInn = ns.World.IsInn
  local got = {}
  for _, n in ipairs({ "Lion's Pride Inn", "Shady Rest Inn", "Gallows' End Tavern", "The Farstrider Lodge", "Inner Sanctum",
    "Hall of Explorers", "Hall of Champions", "Valor's Rest", "Tavernkeep's Cellar" }) do got[#got + 1] = IsInn(n) and "inn" or "-" end
  check(table.concat(got, ",") == "inn,inn,inn,inn,-,-,-,-,-",
    "an inn is told by a whole word in its name, not a hall or a graveyard: " .. table.concat(got, ","))
end

-- What a carried thing is, by its name and type.
do
  local P = ns.Sources.Pack
  local function k(name, itype, sub, slot) return tostring(P.Kind(1, name, 1, itype or "Miscellaneous", sub or "Junk", slot or {}, 1)) end
  local got = { k("Reins of the Black Stallion"), k("Gray Kodo"), k("Swift Frost Ram"), k("Ram Horn", "Trade Goods"),
    k("Worg Carrier"), k("Recipe: Westfall Stew", "Recipe"), k("Pattern: Red Linen Robe"), k("Strong Fishing Pole"),
    k("Cell Key", "Key"), k("Rough Stone", "Trade Goods") }
  check(table.concat(got, ",") == "mount,mount,mount,nil,pet,recipe,recipe,pole,key,nil",
    "carried things are told apart by name and type: " .. table.concat(got, ","))
end

-- Deaths: the last twenty are kept, and the very first one always (for "the first to...").
do
  local D = ns.Sources.Deeds
  local keep = ns.char.deeds
  ns.char.deeds = nil
  D.Read()
  for i = 1, 25 do D.Death("Killer " .. i, true) end
  local d = ns.char.deeds
  check(#d.deaths == 20 and d.deaths[1].killer == "Killer 1" and d.deaths[2].killer == "Killer 7" and d.deaths[20].killer == "Killer 25"
    and d.deathCount == 25, "deaths: twenty kept, the first always among them, every one counted")
  ns.char.deeds = keep
end

-- What a target is: nothing for a player or a player's pet; level against yours, a skull as far beyond.
do
  local B = ns.Sources.Bestiary
  local names = { "UnitExists", "UnitIsPlayer", "UnitPlayerControlled", "UnitName", "UnitLevel", "UnitCreatureType",
    "UnitCreatureFamily", "UnitClassification", "UnitCanAttack" }
  local keep = {}
  for _, k in ipairs(names) do keep[k] = _G[k] end
  local t = {}
  UnitExists = function(u) return u ~= "target" or t.name ~= nil end
  UnitIsPlayer = function(u) return u == "target" and t.player or false end
  UnitPlayerControlled = function(u) return u == "target" and t.pet or false end
  UnitName = function(u) if u == "target" then return t.name end return "Aldric" end
  UnitLevel = function(u) if u == "target" then return t.level end return 20 end
  UnitCreatureType = function() return t.ctype end
  UnitCreatureFamily = function() return t.family end
  UnitClassification = function() return t.class or "normal" end
  UnitCanAttack = function() return true end
  t = { name = "Kestrel", level = 20, player = true }; local a = B.Look("target")
  t = { name = "Fluffy", level = 20, pet = true }; local b = B.Look("target")
  t = { name = "Mangy Wolf", level = 17, ctype = "Beast", family = "Wolf" }; local c = B.Look("target")
  t = { name = "Hogger", level = -1, ctype = "Humanoid", class = "elite" }; local d = B.Look("target")
  for _, k in ipairs(names) do _G[k] = keep[k] end
  check(a == nil and b == nil, "a player or a player's pet is no beast")
  check(c and c.diff == -3 and c.type == "Beast" and c.family == "Wolf" and c.hostile and c.level == 17,
    "a creature is read with its level against yours")
  check(d and d.diff == 10 and d.level == nil and d.class == "elite", "a skull-level foe counts as far beyond")
end

-- Inns stayed at: a stay counts again only after an hour away; past forty, the least visited makes room.
do
  local L = ns.Sources.Life
  local d = L.Store and L.Store()
  if d then
    local keep, keepNow = d.inns, NOW
    d.inns = {}
    local first = L.Inn("Lion's Pride Inn")
    local again = L.Inn("Lion's Pride Inn")
    NOW = NOW + 7200; L.Inn("Lion's Pride Inn")
    check(first and not again and d.inns["Lion's Pride Inn"].n == 2, "an inn is a new stay only after an hour away")
    for i = 1, 39 do d.inns["Inn " .. i] = { t = NOW, last = NOW, n = 5 } end
    d.inns["Rarely"] = d.inns["Inn 39"]; d.inns["Inn 39"] = nil; d.inns["Rarely"].n = 1
    L.Inn("The New One")
    check(d.inns["The New One"] and not d.inns["Rarely"] and d.inns["Lion's Pride Inn"],
      "past forty inns, the least visited makes room")
    d.inns, NOW = keep, keepNow
  else
    check(false, "Life has a store to test inns with")
  end
end

-- What counts as a grey foe: the classic rule by level, or the game's own green range when it has one.
do
  local S = ns.Sources.Self
  local names = { "UnitExists", "UnitCanAttack", "UnitLevel", "UnitIsPlayer", "UnitFactionGroup", "UnitCreatureType",
    "UnitClassification", "UnitReaction", "IsResting", "GetQuestGreenRange" }
  local keep = {}
  for _, k in ipairs(names) do keep[k] = _G[k] end
  local tl
  UnitExists, UnitCanAttack = function() return true end, function() return true end
  UnitLevel = function(u) if u == "target" then return tl end return 45 end
  UnitIsPlayer = function() return false end
  UnitFactionGroup = function() return nil end
  UnitCreatureType = function() return "Beast" end
  UnitClassification = function() return "normal" end
  UnitReaction = function() return 2 end
  IsResting = function() return false end
  GetQuestGreenRange = nil
  local n = S.Store().n
  local function easy(level) local e = n.easyFights or 0; tl = level; S.FightStarted(); local d = (n.easyFights or 0) - e; n.easyFights = e ~= 0 and e or nil; return d end
  local a, b = easy(35), easy(36)
  GetQuestGreenRange = function() return 8 end
  local c = easy(36)
  for _, k in ipairs(names) do _G[k] = keep[k] end
  check(a == 1 and b == 0 and c == 1, "grey at 45 is 35 and below by the classic rule, or by the game's green range when it has one")
end

-- Who a run was with: alone, a raid by its size, a handful of others, or friends by name only
-- when the player lets friends be named and Social Diary knows them.
do
  local R = ns.Runs
  local keepName, keepSd = ns.db.nameFriends, ns.cache.sd
  local raid = R.Company({ start = NOW, others = 14, kind = "raid" })
  local few = R.Company({ start = NOW + 1, others = 2, kind = "party" })
  ns.db.nameFriends, ns.cache.sd = true, { friends = { { name = "Mirelle" } } }
  local named = R.Company({ start = NOW, others = 3, kind = "party", friends = { "Mirelle", "Stranger" } })
  ns.db.nameFriends = false
  local unnamed = R.Company({ start = NOW, others = 3, kind = "party", friends = { "Mirelle" } })
  ns.db.nameFriends, ns.cache.sd = keepName, keepSd
  check(raid:find("fifteen") or raid:find("fourteen others"), "a raid by its size: " .. raid)
  check(few:find("^ with ") and not few:find("Mirelle"), "a party: a few others or their classes: " .. few)
  check(named == " with Mirelle and two others", "a known friend is named, a stranger never: " .. named)
  check(not unnamed:find("Mirelle"), "no friend is named unless the player allows it: " .. unnamed)
end

-- A run's setback: the boss that beat them back most, else the group's losses, else their own falls.
do
  local R = ns.Runs
  local _, b1 = R.Setback({ start = NOW, others = 0, tries = { ["Rhahk'Zor"] = 2 } }, "Aldric")
  local t2, b2 = R.Setback({ start = NOW, others = 4, tries = { Sneed = 1, ["Mr. Smite"] = 3 } }, "Aldric")
  local t3, b3 = R.Setback({ start = NOW, others = 4, tries = {}, bosses = { { name = "Gilnid", lost = 1 }, { name = "Sneed", lost = 2 } } }, "Aldric")
  local t4 = R.Setback({ start = NOW, others = 0, tries = {}, mine = 1 }, "Aldric")
  local t5 = R.Setback({ start = NOW, others = 0, tries = {} }, "Aldric")
  check(b1 == "Rhahk'Zor" and b2 == "Mr. Smite" and t2:find("Mr. Smite") and b3 == "Sneed" and t3:find("Sneed")
    and type(t4) == "string" and t5 == nil,
    "a setback names the boss that beat them back most, else the worst loss, else their own fall, else nothing")
end

-- A run worth telling: anything at all happened in it (a boss, a wipe, a death, loot).
do
  local E = ns.Runs.Eventful
  check(not E({}) and E({ bosses = { { name = "Sneed" } } }) and E({ wipes = 1 }) and E({ deaths = 1 }) and E({ mine = 1 })
    and E({ loot = { { name = "Cruel Barb" } } }), "a run is worth telling once a boss, wipe, death or find is in it")
end

-- No runs and no places: no tales, and an uneventful run alone tells nothing either.
do
  local R = ns.Runs
  check(R.Tales(nil, "Aldric") == nil and R.Tales({}, "Aldric") == nil
    and R.Tales({ delves = { runs = {}, places = {} } }, "Aldric") == nil, "no runs and no places: no tales")
  local t = R.Tales({ delves = { runs = { { place = "The Deadmines", start = NOW - 7200, stop = NOW - 3600, others = 4 } }, places = {} } }, "Aldric")
  check(t == nil or #t == 0, "an uneventful run tells nothing")
end

-- The day's best catch: the finest quality first, a first-ever catch breaking ties.
do
  local J = ns.Journal
  local key = ns.Mood.Day()
  local days = ns.char.journal and ns.char.journal.days
  if days then
    local keep = days[key]
    days[key] = nil
    J.Fish("Raw Brilliant Smallfish", 3, 1)
    J.Fish("Oily Blackmouth", 1, 1, true)
    J.Fish("Raw Spotted Yellowtail", 1, 1)
    local f = days[key].fish
    local mid = f.best.name
    J.Fish("Oily Blackmouth", 1, 2)
    check(f.n == 6 and mid == "Oily Blackmouth" and f.best.name == "Oily Blackmouth" and f.best.q == 2,
      "the day's best catch: a first-ever catch over a common one, and finer quality over both")
    days[key] = keep
  else
    check(false, "the journal has days to test fish with")
  end
end

-- The day's duels: wins and losses kept apart.
do
  local J, key = ns.Journal, ns.Mood.Day()
  local days = ns.char.journal.days
  local keep = days[key]
  days[key] = nil
  J.Duel(true); J.Duel(true); J.Duel(false)
  local du = days[key].duels
  check(du.won == 2 and du.lost == 1, "the day's duels: two won, one lost")
  days[key] = keep
end

-- A day's list of kinds stops at its cap; kinds already on it still count up.
do
  local J, key = ns.Journal, ns.Mood.Day()
  local days = ns.char.journal.days
  local keep = days[key]
  days[key] = nil
  for i = 1, J.KINDS + 5 do J.Fish("Fish " .. i, 1, 1) end
  J.Fish("Fish 1", 4, 1)
  local f = days[key].fish
  local kinds = 0
  for _ in pairs(f.kinds) do kinds = kinds + 1 end
  check(kinds == J.KINDS and f.kinds["Fish 1"] == 5 and f.n == J.KINDS + 9,
    "a day's kinds stop at the cap, every fish still counted: " .. kinds .. "/" .. f.n)
  days[key] = keep
end

-- The day's crafting by item and trade ("other" isn't a trade), and emotes by verb whatever the case.
do
  local J, key = ns.Journal, ns.Mood.Day()
  local days = ns.char.journal.days
  local keep = days[key]
  days[key] = nil
  J.Made("Linen Bandage", 3, "First Aid"); J.Made("Linen Bandage", 2, "First Aid"); J.Made("Mysterious Gizmo", 1, "other")
  J.Emote("Wave"); J.Emote("wave"); J.Emote(nil)
  local d = days[key]
  check(d.made.n == 6 and d.made.items["Linen Bandage"] == 5 and d.made.prof["First Aid"] == 5 and d.made.prof.other == nil
    and d.emotes.wave == 2, "crafting counted by item and trade, emotes by verb in any case")
  days[key] = keep
end

-- Guild changes in the journal: the first look only remembers; then a join, a promotion (not a
-- demotion) and leaving are written. A note already in the day isn't written twice.
do
  local J, key = ns.Journal, ns.Mood.Day()
  local j = ns.char.journal
  local keepDay, keepGuild = j.days[key], j.guild
  local kInfo, kIn = GetGuildInfo, IsInGuild
  j.days[key], j.guild = nil, nil
  local g = {}
  GetGuildInfo = function() return g.name, g.rank, g.index end
  IsInGuild = function() return g.name ~= nil end
  J.Guild()                                                        -- no guild, first look
  g = { name = "Silver Lanterns", rank = "Initiate", index = 4 }; J.Guild()   -- joined
  g.rank, g.index = "Member", 3; J.Guild()                         -- promoted
  g.rank, g.index = "Initiate", 4; J.Guild()                       -- demoted: not written
  g = {}; J.Guild()                                                -- left
  local what = {}
  for _, e in ipairs(j.days[key] and j.days[key].ev or {}) do if e.k == "guild" then what[#what + 1] = e.what end end
  local first = J.Note({ k = "test", text = "Same thing" })
  local again = J.Note({ k = "test", text = "Same thing" })
  GetGuildInfo, IsInGuild = kInfo, kIn
  j.days[key], j.guild = keepDay, keepGuild
  check(table.concat(what, ",") == "join,rank,left", "guild changes in the journal: join, promotion, leaving: " .. table.concat(what, ","))
  check(first ~= nil and again == nil, "a note already in the day isn't written twice")
end

-- Zones in the journal: a new land is new ground; staying put writes nothing; going back is "again".
do
  local J, key = ns.Journal, ns.Mood.Day()
  local days = ns.char.journal.days
  local keep, kZone, kInst = days[key], state.zone, IsInInstance
  IsInInstance = function() return false, "none" end
  days[key] = nil
  state.zone = "Elwynn Forest"; J.Zone({})
  state.zone = "Westfall"; J.Zone({ ["Elwynn Forest"] = true })
  J.Zone({ ["Elwynn Forest"] = true })
  state.zone = "Elwynn Forest"; J.Zone({ ["Elwynn Forest"] = true, Westfall = true })
  local zs = {}
  for _, e in ipairs(days[key].ev) do
    if e.k == "zone" then zs[#zs + 1] = e.zone .. (e.first and "+new" or "") .. (e.again and "+again" or "") end
  end
  days[key], state.zone, IsInInstance = keep, kZone, kInst
  check(table.concat(zs, ",") == "Westfall+new,Elwynn Forest+again",
    "zones in the journal: new ground, nothing for staying put, a return is again: " .. table.concat(zs, ","))
end

-- Loot in a run: only rare or better, each piece once; past six, the plainest makes room.
do
  local Dv = ns.Sources.Delves
  local d = Dv.Store()
  local keep = d.cur
  d.cur = { loot = {} }
  Dv.Loot("Cruel Barb", 3); Dv.Loot("Cruel Barb", 3); Dv.Loot("Linen Cloth", 1); Dv.Loot("Smite's Mighty Hammer", 3)
  for i = 1, 4 do Dv.Loot("Blue " .. i, 3) end
  Dv.Loot("Purple Prize", 4)
  local names = {}
  for _, l in ipairs(d.cur.loot) do names[l.name] = l.q end
  local n = 0
  for _ in pairs(names) do n = n + 1 end
  check(n == 6 and names["Purple Prize"] == 4 and not names["Linen Cloth"],
    "a run keeps six fine pieces at most, each once, the plainest making room for an epic")
  d.cur.out = true; Dv.Loot("After the run", 4)
  check(not names["After the run"] and #d.cur.loot == 6, "nothing is taken in once the run is over")
  d.cur = keep
end

-- Finishing a run: it's judged, its stop is when they left, the place's totals grow, and the
-- first full clear is marked once.
do
  local Dv = ns.Sources.Delves
  local d = Dv.Store()
  local keepCur, keepRuns, keepPlaces = d.cur, d.runs, d.places
  d.runs, d.places = {}, {}
  local function run(stopAt)
    d.cur = { place = "The Deadmines", kind = "party", start = stopAt - 3600, others = 4, wipes = 1, deaths = 2, mine = 0,
      tries = { Sneed = 2 }, loot = {}, bosses = {} }
    for _, n in ipairs({ "Rhahk'Zor", "Sneed", "Gilnid", "Mr. Smite", "Captain Greenskin", "Edwin VanCleef" }) do
      d.cur.bosses[#d.cur.bosses + 1] = { name = n }
    end
    d.cur.out = stopAt
    return Dv.Finish()
  end
  local a = run(NOW - 7200)
  local b = run(NOW - 60)
  local p = d.places["The Deadmines"]
  check(a.full and a.firstClear and not b.firstClear and b.stop == NOW - 60 and d.cur == nil,
    "a finished run is judged, stops when they left, and only the first full clear is marked as such")
  check(p.runs == 2 and p.clears == 2 and p.wipes == 2 and p.deaths == 4 and p.tries.Sneed == 4 and #d.runs == 2,
    "the place keeps totals over its runs")
  d.cur, d.runs, d.places = keepCur, keepRuns, keepPlaces
end

-- Runs kept: forty at most, the oldest dropped first.
do
  local Dv = ns.Sources.Delves
  local d = Dv.Store()
  local keepCur, keepRuns, keepPlaces = d.cur, d.runs, d.places
  d.runs, d.places = {}, {}
  for i = 1, Dv.KEEP + 3 do
    d.cur = { place = "Ragefire Chasm", kind = "party", start = NOW - 100000 + i * 100, out = NOW - 100000 + i * 100 + 50,
      others = 4, tries = {}, loot = {}, bosses = {}, n = i }
    Dv.Finish()
  end
  check(#d.runs == Dv.KEEP and d.runs[1].n == 4 and d.runs[#d.runs].n == Dv.KEEP + 3 and d.places["Ragefire Chasm"].runs == Dv.KEEP + 3,
    "runs kept: forty at most, the oldest dropped, the place still counting every one")
  d.cur, d.runs, d.places = keepCur, keepRuns, keepPlaces
end

-- Boss fights in a run: a wipe counts a try and who was lost to it; the kill records the tries before it.
do
  local Dv = ns.Sources.Delves
  local d = Dv.Store()
  local keep = d.cur
  d.cur = { bosses = {}, tries = {}, wipes = 0, deaths = 0, mine = 0, loot = {} }
  Dv.EncounterStart("Mr. Smite"); d.cur.fight.lost = 2; Dv.EncounterEnd("Mr. Smite", 0)
  Dv.EncounterStart("Mr. Smite"); Dv.EncounterEnd("Mr. Smite", 1)
  local r = d.cur
  check(r.wipes == 1 and r.tries["Mr. Smite"] == 1 and r.lostTo["Mr. Smite"] == 2 and #r.bosses == 1
    and r.bosses[1].tries == 1 and r.bosses[1].lost == 0 and r.fight == nil,
    "a wipe counts a try and who was lost; the kill notes the tries it took")
  d.cur = keep
end

-- Stepping out and back in soon is the same run; coming back late, or to another place, starts a new one.
do
  local Dv = ns.Sources.Delves
  local d = Dv.Store()
  local keepCur, keepRuns, keepPlaces, keepNow = d.cur, d.runs, d.places, NOW
  d.cur, d.runs, d.places = nil, {}, {}
  Dv.Enter("The Deadmines", "party"); local first = d.cur
  Dv.Leave(); NOW = NOW + 60; Dv.Enter("The Deadmines", "party")
  local same = d.cur == first and d.cur.out == nil
  Dv.Leave(); NOW = NOW + Dv.AWAY + 60; Dv.Enter("The Deadmines", "party")
  local fresh = d.cur ~= first and #d.runs == 1
  Dv.Enter("Shadowfang Keep", "party")
  local other = d.cur.place == "Shadowfang Keep" and #d.runs == 2
  d.cur, d.runs, d.places, NOW = keepCur, keepRuns, keepPlaces, keepNow
  check(same and fresh and other, "a run survives a short step outside; a long absence or another place starts a new one")
end

-- Deaths in a run: the player's own apart from the group's; any during a boss fight are lost to that boss.
do
  local Dv = ns.Sources.Delves
  local d = Dv.Store()
  local keep = d.cur
  d.cur = { bosses = {}, tries = {}, wipes = 0, deaths = 0, mine = 0, loot = {} }
  Dv.Died(false)
  Dv.EncounterStart("Sneed"); Dv.Died(true); Dv.Died(false); Dv.EncounterEnd("Sneed", 0)
  local r = d.cur
  check(r.mine == 1 and r.deaths == 2 and r.lostTo.Sneed == 2, "deaths in a run: own apart, and those in a boss fight lost to it")
  d.cur = nil; Dv.Died(true)
  check(d.cur == nil, "a death outside a run isn't counted in one")
  d.cur = keep
end

-- Skills: headers skipped, the best riding of any kind, and only real trades listed.
do
  local G = ns.Sources.Goals
  local kN, kI = GetNumSkillLines, GetSkillLineInfo
  local lines = {
    { "Professions", true }, { "Herbalism", false, nil, 120, nil, nil, 150 }, { "Mining", false, nil, 0, nil, nil, 75 },
    { "Secondary Skills", true }, { "Horse Riding", false, nil, 75 }, { "Ram Riding", false, nil, 150 }, { "Swords", false, nil, 95, nil, nil, 100 },
  }
  GetNumSkillLines = function() return #lines end
  GetSkillLineInfo = function(i) return unpack(lines[i], 1, 7) end
  G.Invalidate()
  local sk = G.Skills()
  GetNumSkillLines, GetSkillLineInfo = kN, kI
  G.Invalidate()
  local listed = {}
  for _, p in ipairs(sk.list) do listed[#listed + 1] = p.name end
  check(sk.riding == 150 and sk.names.Professions == nil and sk.names.Swords == 95 and table.concat(listed, ",") == "Herbalism",
    "skills: headers skipped, the best riding kept, only trades with a rank listed: " .. table.concat(listed, ","))
end

-- Quest progress from the log: counted objectives by their numbers ("7/15", even "7 / 15"),
-- the rest one each; headers skipped; a finished quest marked complete.
do
  local G = ns.Sources.Goals
  local names = { "GetNumQuestLogEntries", "GetQuestLogTitle", "GetNumQuestLeaderBoards", "GetQuestLogLeaderBoard", "IsQuestWatched" }
  local keep = {}
  for _, k in ipairs(names) do keep[k] = _G[k] end
  local log = {
    { "Elwynn Forest", 0, nil, true },
    { "The Defias Brotherhood", 18, nil, false, nil, 0, nil, 65, { { "Defias Pillager slain: 7 / 15", false }, { "Find the letter", true } } },
    { "Red Linen Goods", 10, nil, false, nil, 1, nil, 66, { { "Red Linen Bandana: 6/6", true } } },
  }
  GetNumQuestLogEntries = function() return #log end
  GetQuestLogTitle = function(i) return unpack(log[i], 1, 8) end
  GetNumQuestLeaderBoards = function(i) return #(log[i][9] or {}) end
  GetQuestLogLeaderBoard = function(j, i) local o = log[i][9][j]; return o[1], nil, o[2] end
  IsQuestWatched = function() return false end
  local out = G.ReadLog()
  for _, k in ipairs(names) do _G[k] = keep[k] end
  local q1, q2 = out.quests[1], out.quests[2]
  check(out.n == 2 and q1.header == "Elwynn Forest" and q1.have == 8 and q1.need == 16 and q1.finished == 1 and not q1.complete
    and q2.complete and q2.progress == 1, "quest progress is read from the log's objectives, headers skipped")
end

-- A quest's kind from the log's tag: its text, a group size, or the game's tag id or name.
do
  local G = ns.Sources.Goals
  local names = { "GetNumQuestLogEntries", "GetQuestLogTitle", "GetNumQuestLeaderBoards", "IsQuestWatched", "GetQuestTagInfo" }
  local keep = {}
  for _, k in ipairs(names) do keep[k] = _G[k] end
  local log = {
    { "A", 20, "Dungeon", false, nil, 0, nil, 1 }, { "B", 20, 5, false, nil, 0, nil, 2 }, { "C", 20, nil, false, nil, 0, nil, 3 },
    { "D", 60, nil, false, nil, 0, nil, 4 }, { "E", 20, "Elite", false, nil, 0, nil, 5 }, { "F", 20, nil, false, nil, 0, nil, 6 },
    { "G", 60, "Schlachtzug", false, nil, 0, nil, 7 },
  }
  GetNumQuestLogEntries = function() return #log end
  GetQuestLogTitle = function(i) return unpack(log[i], 1, 8) end
  GetNumQuestLeaderBoards = function() return 0 end
  IsQuestWatched = function() return false end
  GetQuestTagInfo = function(id) if id == 3 then return 81 end if id == 4 then return 0, "Raid (10)" end if id == 7 then return 62, "Schlachtzug" end end
  local out = G.ReadLog()
  for _, k in ipairs(names) do _G[k] = keep[k] end
  local tags = {}
  for _, q in ipairs(out.quests) do tags[#tags + 1] = tostring(q.tag) end
  check(table.concat(tags, ",") == "dungeon,group,dungeon,raid,elite,nil,raid",
    "a quest's kind is read from its tag text, group size, or the game's tag id or name (the id when the name isn't English): " .. table.concat(tags, ","))
end

-- Reputations: plain headers skipped (a header with its own standing kept), how far to the next
-- standing as a share, and a bar with no width left out.
do
  local G = ns.Sources.Goals
  local kN, kI, kC = GetNumFactions, GetFactionInfo, C_Reputation
  local f = {
    { "Alliance", nil, nil, nil, nil, nil, nil, nil, true, nil, false },
    { "Stormwind", nil, 5, 3000, 9000, 7500, nil, nil, false, nil, false },
    { "Alliance Forces", nil, 4, 0, 3000, 1500, nil, nil, true, nil, true },
    { "Broken", nil, 4, 100, 100, 100, nil, nil, false, nil, false },
  }
  C_Reputation = nil
  GetNumFactions = function() return #f end
  GetFactionInfo = function(i) return unpack(f[i], 1, 11) end
  G.Invalidate()
  local r = G.Reputations()
  GetNumFactions, GetFactionInfo, C_Reputation = kN, kI, kC
  G.Invalidate()
  check(#r == 2 and r[1].name == "Stormwind" and r[1].frac == 0.75 and r[1].standing == 5 and r[2].name == "Alliance Forces" and r[2].frac == 0.5,
    "reputations: plain headers and empty bars skipped, a header with a standing kept, progress as a share")
end

-- Reputations on clients with C_Reputation: the same rules from its tables.
do
  local G = ns.Sources.Goals
  local kC = C_Reputation
  local rows = {
    { name = "Alliance", isHeader = true, isHeaderWithRep = false },
    { name = "Darnassus", reaction = 6, currentReactionThreshold = 9000, nextReactionThreshold = 21000, currentStanding = 12000 },
    "not a table",
  }
  C_Reputation = { GetNumFactions = function() return #rows end, GetFactionDataByIndex = function(i) return rows[i] end }
  G.Invalidate()
  local r = G.Reputations()
  C_Reputation = kC
  G.Invalidate()
  check(#r == 1 and r[1].name == "Darnassus" and r[1].standing == 6 and r[1].frac == 0.25,
    "reputations through C_Reputation: header and bad rows skipped, progress as a share")
end

-- Class spells sorted into what they do, by name.
do
  local C = ns.Sources.Calling
  local keep = C_Spell
  local names = { [880001] = "Portal: Ironforge", [880002] = "Teleport: Darnassus", [880003] = "Conjure Water", [880004] = "Polymorph: Pig",
    [880005] = "Freezing Trap", [880006] = "Instant Poison II", [880007] = "Track Beasts", [880008] = "Fireball", [880009] = "Create Healthstone (Major)" }
  C_Spell = { GetSpellName = function(id) return names[id] end }
  local function a(id) return C.SpellAction(id) end
  local r = { a(880001), a(880002), a(880003), a(880004), a(880005), a(880006), a(880007), a(880008), a(880009) }
  C_Spell = keep
  check(r[1].portal == "Ironforge" and r[2].teleport == "Darnassus" and r[3].k == "conjured" and r[4].k == "polymorph"
    and r[5].k == "traps" and r[6].k == "poisons" and r[7].track == "Beasts" and r[8] == false and r[9].k == "healthstones",
    "class spells are sorted by what they do: portals, teleports, conjuring, polymorph, traps, poisons, tracking, healthstones")
end

-- Every /atrp command runs without an error; on and off do what they say. (Settings the commands
-- change, like "all off", are put back afterwards so later tests see the profile as it was.)
do
  local enabled = ns.db.enabled
  local keepFields = {}
  for k, v in pairs(ns.db.fields or {}) do keepFields[k] = v end
  -- And every other option in the settings window (sources, badge, quiet...), which "all off" also turns off.
  local keepOptions = {}
  for i, opt in ipairs(ns.UI.OPTIONS or {}) do
    if opt.path then
      local t = ns.db
      for j = 1, #opt.path - 1 do t = t and t[opt.path[j]] end
      if type(t) == "table" then keepOptions[i] = { t = t, k = opt.path[#opt.path], v = t[opt.path[#opt.path]] } end
    end
  end
  local broke = {}
  for _, c in ipairs({ "", "settings", "config", "help", "welcome", "preview", "update", "setup", "use", "off", "on", "mood", "why",
    "feel", "feel weary", "feel", "intent Looking for passage to Theramore.", "intent", "badge", "status", "log", "days", "journal",
    "names", "spells", "all on", "all off", "nonsense" }) do
    local ok, err = pcall(SlashCmdList.AUTOTRP, c)
    if not ok then broke[#broke + 1] = "/atrp " .. c .. ": " .. tostring(err) end
  end
  SlashCmdList.AUTOTRP("off"); local off = ns.db.enabled
  SlashCmdList.AUTOTRP("on"); local on = ns.db.enabled
  ns.db.enabled = enabled
  for _, o in pairs(keepOptions) do o.t[o.k] = o.v end
  for k in pairs(ns.db.fields) do ns.db.fields[k] = keepFields[k] end
  for k, v in pairs(keepFields) do ns.db.fields[k] = v end
  check(#broke == 0, "every /atrp command runs without an error: " .. table.concat(broke, " | "))
  check(off == false and on == true, "/atrp off pauses and /atrp on resumes")
end

-- Every game event the addon listens to, fired with no arguments, is handled without an error.
do
  local names, seen = {}, {}
  for _, f in ipairs(frames) do
    for e in pairs(f.events) do if not seen[e] then seen[e] = true; names[#names + 1] = e end end
  end
  table.sort(names)
  local broke = {}
  -- No arguments, then arguments of the wrong kinds.
  for _, args in ipairs({ {}, { "junk", "junk", "junk" }, { 1, 2, 3 }, { true, {}, -1 } }) do
    for _, e in ipairs(names) do
      for _, f in ipairs(frames) do
        if f.events[e] and f.scripts.OnEvent then
          local ok, err = pcall(f.scripts.OnEvent, f, e, unpack(args))
          if not ok then broke[#broke + 1] = e .. "(" .. tostring(args[1]) .. "): " .. tostring(err) end
        end
      end
    end
  end
  check(#names > 20 and #broke == 0, "all " .. #names .. " events are handled with no arguments or the wrong kinds: " .. table.concat(broke, " | "))
end

-- Damaged saved data: any field that should be a table (or seedName a string) holding something
-- else is dropped when the character's data loads, and the profile is still written.
do
  local C = ns.Compose
  local broke = {}
  for _, k in ipairs(ns.CHAR_TABLES) do
    for _, junk in ipairs({ "junk", 5, true }) do
      local keep = ns.char[k]
      ns.char[k] = junk
      ns.SanitizeChar(ns.char)
      local ok, err = pcall(function() C.SourcesChanged(); C.Refresh(); C.Sheet() end)
      if not ok then broke[#broke + 1] = k .. "=" .. tostring(junk) .. ": " .. tostring(err) end
      ns.char[k] = keep
    end
  end
  local keepSeed = ns.char.seedName
  ns.char.seedName = true
  ns.SanitizeChar(ns.char)
  local ok, err = pcall(function() C.SourcesChanged(); C.Refresh(); C.Sheet() end)
  if not ok then broke[#broke + 1] = "seedName: " .. tostring(err) end
  ns.char.seedName = keepSeed
  check(#broke == 0 and type(ns.SanitizeChar(nil)) == "table", "damaged saved fields are dropped on load and the profile is still written: "
    .. table.concat(broke, " | "))
end

-- The other addons' saved data may change shape between their versions: any of their top-level
-- fields holding the wrong kind of value leaves the profile still written.
do
  local C = ns.Compose
  local broke, tried = {}, 0
  for _, g in ipairs({ "RPGDialogueCharDB", "SocialDiaryCharDB", "ChronicleCharDB" }) do
    local db = _G[g]
    if type(db) == "table" then
      -- Each field, and the fields inside it two levels down.
      local function walk(t, path, depth)
        local ks = {}
        for k in pairs(t) do ks[#ks + 1] = k end
        for _, k in ipairs(ks) do
          local keep = t[k]
          for _, junk in ipairs({ "junk", 5, true }) do
            t[k] = junk
            tried = tried + 1
            local ok, err = pcall(function() C.SourcesChanged(); C.Refresh(); C.Sheet() end)
            t[k] = keep
            if not ok then broke[#broke + 1] = path .. "." .. tostring(k) .. "=" .. tostring(junk) .. ": " .. tostring(err) end
          end
          if type(keep) == "table" and depth < 3 then walk(keep, path .. "." .. tostring(k), depth + 1) end
        end
      end
      walk(db, g, 1)
    end
  end
  C.SourcesChanged()
  check(tried > 10 and #broke == 0, "the other addons' data in an unexpected shape doesn't stop the profile (" .. tried .. " tried): "
    .. table.concat(broke, " | "))
end

-- Damaged account settings: a field that should be a table holding something else is reset on
-- load, and the profile is still written and saved.
do
  local C = ns.Compose
  local broke = {}
  local keys = {}
  for k in pairs(ns.DEFAULTS) do if type(ns.DEFAULTS[k]) == "table" then keys[#keys + 1] = k end end
  for _, k in ipairs(ns.DB_TABLES) do keys[#keys + 1] = k end
  for _, k in ipairs(keys) do
    for _, junk in ipairs({ "junk", 5, true }) do
      local keep = ns.db[k]
      ns.db[k] = junk
      ns.SanitizeDB(ns.db)
      local ok, err = pcall(function() C.SourcesChanged(); C.Refresh(); C.Sheet(); ns.UI.Update(true) end)
      if not ok then broke[#broke + 1] = k .. "=" .. tostring(junk) .. ": " .. tostring(err) end
      ns.db[k] = keep
    end
  end
  check(#broke == 0 and type(ns.SanitizeDB(nil).fields) == "table", "damaged account settings are reset on load: " .. table.concat(broke, " | "))
end

-- Total RP 3's own profile in an unexpected shape (another TRP3 version): any field three levels
-- deep holding the wrong kind of value doesn't stop Auto TRP reading and writing it.
do
  local C = ns.Compose
  local p = ns.TRP.Current()
  local broke, tried = {}, 0
  local function walk(t, path, depth)
    local ks = {}
    for k in pairs(t) do ks[#ks + 1] = k end
    for _, k in ipairs(ks) do
      local keep = t[k]
      for _, junk in ipairs({ "junk", 5, true }) do
        t[k] = junk
        tried = tried + 1
        local ok, err = pcall(function() C.SourcesChanged(); C.Refresh(); C.Sheet(); ns.UI.Update(true) end)
        t[k] = keep
        if not ok then broke[#broke + 1] = path .. "." .. tostring(k) .. "=" .. tostring(junk) .. ": " .. tostring(err) end
      end
      if type(keep) == "table" and depth < 3 then walk(keep, path .. "." .. tostring(k), depth + 1) end
    end
  end
  if type(p) == "table" then walk(p, "profile", 1) end
  C.SourcesChanged()
  check(tried > 50 and #broke == 0, "a Total RP 3 profile in an unexpected shape doesn't stop Auto TRP (" .. tried .. " tried): "
    .. table.concat(broke, " | "))
end

-- Game functions returning the wrong kind of value: the clock falls back to time(), and a level
-- that isn't a number is left out rather than break the profile.
do
  local C = ns.Compose
  local kST, kUL, kNF, kNS = GetServerTime, UnitLevel, GetNumFactions, GetNumSkillLines
  GetServerTime = function() return "junk" end
  local now = ns.U.Now()
  UnitLevel = function() return "junk", "junk" end
  GetNumFactions, GetNumSkillLines = function() return "junk" end, function() return "junk" end
  ns.World.slow = nil
  local ok, err = pcall(function() C.SourcesChanged(); C.Refresh(); C.Sheet() end)
  GetServerTime, UnitLevel, GetNumFactions, GetNumSkillLines = kST, kUL, kNF, kNS
  ns.World.slow = nil
  C.SourcesChanged()
  check(type(now) == "number" and ok, "a clock, a level or a count of factions or skills of the wrong kind doesn't break anything: " .. tostring(err))
end

-- Rebuilding stays cheap: a full rebuild takes about a millisecond here; the budget is generous so
-- only a real slowdown (say, a loop over something unbounded) trips it.
do
  local C = ns.Compose
  local t0 = os.clock()
  for _ = 1, 20 do C.SourcesChanged(); C.Refresh() end
  local ms = (os.clock() - t0) / 20 * 1000
  check(ms < 100, string.format("a full rebuild stays within budget: %.1f ms", ms))
end

-- The same data gives the same profile: two rebuilds in a row write identical text, so nothing is
-- rewritten (or logged as changed) for no reason.
do
  local C = ns.Compose
  local function snap()
    C.SourcesChanged(); C.Refresh()
    local s, out = C.Sheet(), {}
    for k, v in pairs(s) do if type(v) ~= "table" then out[tostring(k)] = tostring(v) end end
    return out
  end
  local a, b = snap(), snap()
  local diff, n = {}, 0
  for k, v in pairs(a) do n = n + 1; if b[k] ~= v then diff[#diff + 1] = k end end
  for k in pairs(b) do if a[k] == nil then diff[#diff + 1] = k end end
  check(n > 10 and #diff == 0, "two rebuilds from the same data write the same text: " .. table.concat(diff, ", "))
end

-- Other client languages: every event and a full rebuild run without an error (the text stays
-- English; zone names and quest kinds take their non-English paths).
do
  local C, keep, broke = ns.Compose, GetLocale, {}
  for _, loc in ipairs({ "deDE", "frFR", "esES", "ruRU", "koKR", "zhCN" }) do
    GetLocale = function() return loc end
    local ok, err = pcall(function()
      for _, fr in ipairs(frames) do
        for e in pairs(fr.events) do if fr.scripts.OnEvent then fr.scripts.OnEvent(fr, e, "player") end end
      end
      C.SourcesChanged(); C.Refresh(); C.Sheet()
    end)
    if not ok then broke[#broke + 1] = loc .. ": " .. tostring(err) end
  end
  GetLocale = keep
  C.SourcesChanged()
  check(#broke == 0, "six other client languages run every event and a rebuild without an error: " .. table.concat(broke, " | "))
end

-- And on a German client, the words the game gives in German (a pet's family, a creature's kind, a
-- class or race, a craft or skill) never reach the profile's English prose.
do
  local C = ns.Compose
  local DE = { Cat = "Katze", Wolf = "Wolfi", Beast = "Wildtier", Humanoid = "Humanoide", ["Night Elf"] = "Nachtelf",
    Human = "Mensch", Orc = "Orkin", Warrior = "Krieger", Hunter = "Jäger", Priest = "Priesterin", Alchemy = "Alchemie",
    Cooking = "Kochkunst", Fishing = "Angeln", Herbalism = "Kräuterkunde", Swords = "Schwerter", Tailoring = "Schneiderei" }
  local names = { "UnitCreatureFamily", "UnitCreatureType", "UnitClass", "UnitRace", "GetTradeSkillLine",
    "GetCraftDisplaySkillLine", "GetSkillLineInfo" }
  local keep, keepLoc = {}, GetLocale
  for _, n in ipairs(names) do
    keep[n] = _G[n]
    if type(keep[n]) == "function" then
      _G[n] = function(...)
        local r = { keep[n](...) }
        if type(r[1]) == "string" and DE[r[1]] then r[1] = DE[r[1]] end
        return unpack(r, 1, 12)
      end
    end
  end
  -- (A hunter with a cat out, so the pet's family is read.)
  local kE, kN, kC, kF = UnitExists, UnitName, UnitClass, UnitCreatureFamily
  UnitExists = function(u) if u == "pet" then return true end return kE(u) end
  UnitName = function(u) if u == "pet" then return "Claw" end return kN(u) end
  UnitClass = function(u) if u == "player" then return "Jäger", "HUNTER" end return kC(u) end
  UnitCreatureFamily = function(u) if u == "pet" then return "Katze" end return kF(u) end
  GetLocale = function() return "deDE" end
  local ok, err = pcall(function()
    for _, fr in ipairs(frames) do
      for e in pairs(fr.events) do if fr.scripts.OnEvent then fr.scripts.OnEvent(fr, e, "player") end end
    end
    C.SourcesChanged(); C.Refresh()
  end)
  local sheet = ok and C.Sheet() or {}
  UnitExists, UnitName, UnitClass, UnitCreatureFamily = kE, kN, kC, kF
  for _, n in ipairs(names) do _G[n] = keep[n] end
  GetLocale = keepLoc
  C.SourcesChanged(); C.Refresh()
  local leaks = {}
  for k, v in pairs(sheet) do
    -- (The Crafts statistic names each craft as the game does: a label, not prose.)
    if k ~= "stat_crafts" then
      local text = type(v) == "string" and v or (type(v) == "table" and ((v.TI or "") .. " " .. (v.TX or ""))) or ""
      for _, de in pairs(DE) do
        if text:lower():find(de:lower(), 1, true) then leaks[#leaks + 1] = tostring(k) .. ": " .. de end
      end
    end
  end
  table.sort(leaks)
  check(ok and #leaks == 0, "a German client's own words stay out of the profile: " .. tostring(err or "") .. table.concat(leaks, ", "))
end

-- Total RP 3 missing or disabled: every event, a rebuild, an update and the main /atrp commands
-- run without an error.
do
  local C, keep = ns.Compose, TRP3_API
  TRP3_API = nil
  local broke = {}
  local ok, err = pcall(function()
    for _, fr in ipairs(frames) do
      for e in pairs(fr.events) do if fr.scripts.OnEvent then fr.scripts.OnEvent(fr, e, "player") end end
    end
    C.SourcesChanged(); C.Refresh(); C.Sheet(); ns.UI.Update(true)
  end)
  if not ok then broke[#broke + 1] = "events/rebuild: " .. tostring(err) end
  for _, c in ipairs({ "", "help", "preview", "update", "setup", "use", "status", "restore", "claim", "release", "mood" }) do
    local ok2, err2 = pcall(SlashCmdList.AUTOTRP, c)
    if not ok2 then broke[#broke + 1] = "/atrp " .. c .. ": " .. tostring(err2) end
  end
  local loaded = ns.TRP.Loaded()
  TRP3_API = keep
  C.SourcesChanged()
  check(not loaded and #broke == 0, "without Total RP 3 nothing throws: " .. table.concat(broke, " | "))
end

-- The promise that matters most: whatever field Auto TRP wrote, once the player changes it by hand
-- it's theirs, and the next update leaves it alone.
do
  local T, C = ns.TRP, ns.Compose
  C.SourcesChanged(); ns.UI.Update(true)
  local profile = T.Managed()
  local edited, kept, lost = {}, 0, {}
  if profile then
    for key, def in pairs(T.FIELDS) do
      if T.Status(key) == "auto" and def.write and def.read then
        local mine = (key == "icon") and "INV_Misc_QuestionMark" or (key == "namecolour") and "ff00ff" or ("Typed by hand: " .. key)
        local ok = pcall(def.write, profile, mine)
        if ok then edited[key] = def.read(profile) end
      end
    end
    C.SourcesChanged(); ns.UI.Update(true)
    for key, was in pairs(edited) do
      if T.FIELDS[key].read(profile) == was then kept = kept + 1 else lost[#lost + 1] = key end
    end
  end
  check(kept >= 5 and #lost == 0, "every field the player edits by hand is left alone (" .. kept .. " checked): " .. table.concat(lost, ", "))
end

-- An update with nothing new changes nothing: the second of two updates in a row adds nothing to
-- the change log and leaves every field as the first wrote it.
do
  local T, C = ns.TRP, ns.Compose
  C.SourcesChanged(); ns.UI.Update(true)
  local profile = T.Managed()
  local before, logN = {}, #(ns.char.writeLog or {})
  for key, def in pairs(T.FIELDS) do if profile and def.read then before[key] = def.read(profile) end end
  C.SourcesChanged(); ns.UI.Update(true)
  local changed = {}
  for key, def in pairs(T.FIELDS) do if profile and def.read and def.read(profile) ~= before[key] then changed[#changed + 1] = key end end
  check(profile and #changed == 0 and #(ns.char.writeLog or {}) == logN,
    "a second update with nothing new changes no field and logs nothing: " .. table.concat(changed, ", "))
end

-- Switching every field off: a plain field is left exactly as it is; a statistic or glance Auto TRP
-- wrote is taken down rather than left to go stale. The settings are put back afterwards.
-- (Earlier tests leave most fields released, so take them all back first.)
do
  local T, C = ns.TRP, ns.Compose
  for key in pairs(T.FIELDS) do if ns.db.fields[key] then T.Claim(key) end end
  C.SourcesChanged(); ns.UI.Update(true)
  local profile = T.Managed()
  local before, auto = {}, {}
  for key, def in pairs(T.FIELDS) do
    if def.read then before[key] = def.read(profile); auto[key] = T.Owned()[key] ~= nil end
  end
  local keep = {}
  for k, v in pairs(ns.db.fields) do keep[k] = v end
  for k in pairs(T.FIELDS) do ns.db.fields[k] = false end
  C.SourcesChanged(); ns.UI.Update(true)
  local wrong, cleared, untouched = {}, 0, 0
  for key, def in pairs(T.FIELDS) do
    if def.read and auto[key] then
      local now = def.read(profile)
      if def.clearWhenOff then
        local isClear = def.cleared and def.cleared(now) or (not def.cleared and now == "")
        if isClear then cleared = cleared + 1 else wrong[#wrong + 1] = key .. " (not taken down)" end
      elseif now == before[key] then untouched = untouched + 1
      else wrong[#wrong + 1] = key .. " (changed)" end
    end
  end
  for k in pairs(ns.db.fields) do ns.db.fields[k] = keep[k] end
  for k, v in pairs(keep) do ns.db.fields[k] = v end
  C.SourcesChanged(); ns.UI.Update(true)
  check(cleared > 10 and untouched > 3 and #wrong == 0, "switched off, statistics and glances are taken down (" .. cleared
    .. ") and other fields left as they are (" .. untouched .. "): " .. table.concat(wrong, ", "))
end

-- A statistic the player edited is handed to them when switched off, not taken down.
-- (Earlier tests leave every statistic released, so take one back first.)
do
  local T, C = ns.TRP, ns.Compose
  local pick, profile = "stat_level", T.Managed()
  local def, was = T.FIELDS[pick], ns.db.fields[pick]
  T.Claim(pick); C.SourcesChanged(); ns.UI.Update(true)
  local wrote = def.read(profile)
  def.write(profile, "Edited by hand")
  ns.db.fields[pick] = false
  C.SourcesChanged(); ns.UI.Update(true)
  local kept = def.read(profile)
  ns.db.fields[pick] = was
  local status = T.Status(pick)
  check(wrote ~= "" and kept ~= "" and status == "yours",
    "an edited statistic switched off is left for the player (wrote '" .. tostring(wrote) .. "', now " .. tostring(status) .. ")")
end

-- A statistic switched off and on again is written back.
do
  local T, C = ns.TRP, ns.Compose
  local key, profile = "stat_level", T.Managed()
  local def, was = T.FIELDS[key], ns.db.fields[key]
  T.Claim(key); ns.db.fields[key] = true; C.SourcesChanged(); ns.UI.Update(true)
  local first = def.read(profile)
  ns.db.fields[key] = false; C.SourcesChanged(); ns.UI.Update(true)
  local gone = def.read(profile)
  ns.db.fields[key] = true; C.SourcesChanged(); ns.UI.Update(true)
  local back = def.read(profile)
  ns.db.fields[key] = was; C.SourcesChanged(); ns.UI.Update(true)
  check(first ~= "" and gone == "" and back == first,
    "a statistic switched off and on is written back ('" .. tostring(first) .. "' / '" .. tostring(gone) .. "' / '" .. tostring(back) .. "')")
end

-- A glance switched off is hidden, and switched back on is shown again.
do
  local T, C = ns.TRP, ns.Compose
  local key, profile = "glance_mood", T.Managed()
  local def, was = T.FIELDS[key], ns.db.fields[key]
  T.Claim(key); ns.db.fields[key] = true; C.SourcesChanged(); ns.UI.Update(true)
  local first = def.read(profile)
  ns.db.fields[key] = false; C.SourcesChanged(); ns.UI.Update(true)
  local gone = def.read(profile)
  ns.db.fields[key] = true; C.SourcesChanged(); ns.UI.Update(true)
  local back = def.read(profile)
  ns.db.fields[key] = was; C.SourcesChanged(); ns.UI.Update(true)
  check(first ~= "" and not first:find("^off:") and def.cleared(gone) and back == first,
    "a glance switched off is hidden and comes back on ('" .. tostring(first) .. "' / '" .. tostring(gone) .. "' / '" .. tostring(back) .. "')")
end

-- A field the player took over and then handed back is written by Auto TRP again on the next update.
do
  local T, C = ns.TRP, ns.Compose
  local key, profile = "stat_level", T.Managed()
  local def = T.FIELDS[key]
  T.Claim(key); C.SourcesChanged(); ns.UI.Update(true)
  local auto = def.read(profile)
  def.write(profile, "Mine now"); C.SourcesChanged(); ns.UI.Update(true)
  local mineStatus, mineText = T.Status(key), def.read(profile)
  T.Claim(key); C.SourcesChanged(); ns.UI.Update(true)
  check(mineStatus == "yours" and mineText == "Mine now" and T.Status(key) == "auto" and def.read(profile) == auto,
    "a field handed back is written again (" .. mineStatus .. ", then " .. T.Status(key) .. ": '" .. tostring(def.read(profile)) .. "')")
end

-- A statistic switched off in combat stays up until the fight ends, then comes down.
do
  local T, C = ns.TRP, ns.Compose
  local key, profile = "stat_level", T.Managed()
  local def, was = T.FIELDS[key], ns.db.fields[key]
  T.Claim(key); ns.db.fields[key] = true; C.SourcesChanged(); ns.UI.Update(true)
  local first = def.read(profile)
  state.combat = true
  ns.db.fields[key] = false; C.SourcesChanged(); ns.UI.Update(true)
  local during = def.read(profile)
  state.combat = false; ns.UI.Update(true)
  local after = def.read(profile)
  ns.db.fields[key] = was; C.SourcesChanged(); ns.UI.Update(true)
  check(first ~= "" and during == first and after == "",
    "a statistic switched off in combat comes down once the fight ends ('" .. tostring(during) .. "' / '" .. tostring(after) .. "')")
end

-- A statistic switched off while TRP3's editor is open waits until the editor closes.
do
  local T, C = ns.TRP, ns.Compose
  local key, profile = "stat_level", T.Managed()
  local def, was = T.FIELDS[key], ns.db.fields[key]
  T.Claim(key); ns.db.fields[key] = true; C.SourcesChanged(); ns.UI.Update(true)
  local first = def.read(profile)
  TRP3_API.navigation = { page = { getCurrentContext = function() return { isEditMode = true } end } }
  ns.db.fields[key] = false; C.SourcesChanged(); ns.UI.Update(true)
  local during = def.read(profile)
  TRP3_API.navigation = nil; ns.UI.Update(true)
  local after = def.read(profile)
  ns.db.fields[key] = was; C.SourcesChanged(); ns.UI.Update(true)
  check(first ~= "" and during == first and after == "" and T.Status(key) ~= "yours",
    "a statistic switched off while editing comes down once the editor closes ('" .. tostring(during) .. "' / '" .. tostring(after) .. "')")
end

-- A statistic switched off while another TRP3 profile is in use comes down when the player returns.
do
  local T, C = ns.TRP, ns.Compose
  local key, profile = "stat_level", T.Managed()
  local def, was, home = T.FIELDS[key], ns.db.fields[key], currentID
  T.Claim(key); ns.db.fields[key] = true; C.SourcesChanged(); ns.UI.Update(true)
  local first = def.read(profile)
  currentID = "abc*"
  ns.db.fields[key] = false; C.SourcesChanged(); ns.UI.Update(true)
  local during = def.read(profile)
  currentID = home; ns.UI.Update(true)
  local after = def.read(profile)
  ns.db.fields[key] = was; C.SourcesChanged(); ns.UI.Update(true)
  check(first ~= "" and during == first and after == "",
    "a statistic switched off on another profile comes down on return ('" .. tostring(during) .. "' / '" .. tostring(after) .. "')")
end

-- Nothing written to the profile carries template leftovers: "nil", a stray %s or %d, an unfilled {slot}.
do
  local T, C = ns.TRP, ns.Compose
  C.SourcesChanged(); ns.UI.Update(true)
  local profile, bad = T.Managed(), {}
  for key, def in pairs(T.FIELDS) do
    local v = def.read and def.read(profile)
    if type(v) == "string" then
      if v:find("%f[%a]nil%f[%A]") or v:find("%%[sd]") or v:find("{%a+}") then bad[#bad + 1] = key .. ": " .. v:sub(1, 60) end
    end
  end
  check(#bad == 0, "no template leftovers in what's written: " .. table.concat(bad, " | "))
end

do
  local bad = {}
  for k in pairs(leftovers) do bad[#bad + 1] = k end
  table.sort(bad)
  local sp = {}
  for k in pairs(spacing) do sp[#sp + 1] = k end
  table.sort(sp)
  check(#sp == 0, "no doubled spaces or words, space before punctuation, stray '..' or edge whitespace in any value written: " .. table.concat(sp, " | "))
  check(applied > 1000 and #bad == 0, "no template leftovers in any of the " .. applied .. " values written over the run: " .. table.concat(bad, " | "))
  local low = {}
  for k in pairs(lowStarts) do low[#low + 1] = k end
  table.sort(low)
  check(#low == 0, "no sentence in a value written opens in lowercase: " .. table.concat(low, " | "))
  local bg = {}
  for k in pairs(badGlance) do bg[#bg + 1] = k end
  table.sort(bg)
  check(#bg == 0, "every glance written opens with a capital and ends on a stop: " .. table.concat(bg, " | "))
  local art = {}
  for k in pairs(composeArticles) do art[#art + 1] = k end
  table.sort(art)
  check(composeSeen > 1000 and #art == 0, "no wrong a or an, leftover tag, nil or stray space in the " .. composeSeen .. " outputs of Compose, the journal and the records: " .. table.concat(art, " | "))
end

-- The scan catches each slip it looks for, and passes clean text.
do
  local missed = {}
  for _, v in ipairs({ "a nil here", "left %s in", "an {unfilled} slot", "two  spaces", "space ,before", "odd,.", "stray..dots",
      " leading", "trailing ", "the the end", "Stop!.", 'He said "Go.".', 'Took on {col:f2e8d0}"Die!"{/col}.', '{col:f2e8d0}word{/col} ,next', "-nan days", "inf times" }) do
    local lo, sp = {}, {}
    scanText("x", v, lo, sp)
    if not next(lo) and not next(sp) then missed[#missed + 1] = v end
  end
  local lo, sp = {}, {}
  scanText("x", 'Ha ha! No, no... Wait. She said: fine. "Go," he said. "Why?" Then "Stop." Done.', lo, sp)
  check(#missed == 0 and not next(lo) and not next(sp), "the text scan catches every slip and passes clean text: " .. table.concat(missed, " | "))
end

-- The same scan over every line in the word lists, including ones the run never happened to pick.
do
  local lo, sp, seen, n = {}, {}, {}, 0
  local function walk(t, path)
    if seen[t] then return end
    seen[t] = true
    for k, v in pairs(t) do
      -- {slots} become a placeholder word; a leading or trailing space marks a fragment joined onto another line.
      if type(v) == "string" and #v > 3 and v:find(" ") then
        n = n + 1
        scanText(path .. "." .. tostring(k), (v:gsub("{%a+}", "Q"):gsub("^ ", ""):gsub(" $", "")), lo, sp)
        -- Two determiners together, before the {slots} are blanked: "the {their} nose", "a the", "{their} the".
        for _, pat in ipairs({ "[%s\"%(][Tt]he {their}", "[%s\"%(][Aa]n? {their}", "[%s\"%(][Aa]n? [Tt]he%f[%A]", "[%s\"%(][Tt]he an?%f[%A]",
            "{their} [Tt]he%f[%A]", "{their} an?%f[%A]", "[%s\"%(][Tt]he [Tt]heir%f[%A]" }) do
          if (" " .. v):find(pat) then sp[path .. "." .. tostring(k) .. " (" .. pat .. "): " .. v:sub(1, 60)] = true end
        end
        -- A verb after {they} that agrees only with she or he: "{they} walks" (it wants "walk{s}"), "{they} is".
        local ADV = { often = true, sometimes = true, never = true, always = true, still = true, rarely = true, usually = true,
          only = true, also = true, just = true, seldom = true }
        local function agreesOnlyWithOne(verb)
          return verb == "is" or verb == "has" or verb == "was" or verb == "does" or (verb:find("[^s]s$") and not ADV[verb])
        end
        -- ...and one that agrees only with they: "{they} carry" reads "she carry" (it wants "carr{ies}"). A word
        -- after {they} is a past tense, a modal, an adverb, or takes its ending tag.
        local AFTER_THEY = { can = true, could = true, would = true, should = true, ["won't"] = true, ["can't"] = true,
          had = true, went = true, came = true, got = true, wrote = true, won = true, took = true, saw = true, grew = true,
          brought = true, thought = true, spent = true, put = true, kept = true, gave = true, found = true, fell = true,
          caught = true, meant = true, last = true, first = true, mostly = true, ever = true, might = true, must = true,
          will = true, did = true, ["didn't"] = true, made = true, left = true, lost = true, met = true, ran = true, sat = true }
        for w1, nxt in v:gmatch("{they} ([%l']+)(.?)") do
          if nxt ~= "{" and not AFTER_THEY[w1] and not ADV[w1] and not w1:find("ed$") then
            sp[path .. "." .. tostring(k) .. " ({they} " .. w1 .. ", no ending tag): " .. v:sub(1, 60)] = true
          end
        end
        for w1, rest in v:gmatch("{they} (%l+)(%f[^%l'].?)") do
          local verb = w1
          if ADV[w1] then verb = v:match("{they} " .. w1 .. " (%l+)%f[^%l'{]") or "" end
          if rest ~= "{" and agreesOnlyWithOne(verb) then
            sp[path .. "." .. tostring(k) .. " ({they} " .. w1 .. "): " .. v:sub(1, 60)] = true
          end
        end
      elseif type(v) == "table" then walk(v, path .. "." .. tostring(k)) end
    end
  end
  walk(ns.Words, "Words")
  local bad = {}
  for k in pairs(sp) do bad[#bad + 1] = k end -- ({slots} are expected in templates, so only spacing and repeats)
  table.sort(bad)
  check(n > 500 and #bad == 0, "no slips in any of the " .. n .. " word-list lines: " .. table.concat(bad, " | "))
end

-- Every field has a label and a place in the write order, and the order names no field twice or that doesn't exist.
do
  local T, bad, inOrder = ns.TRP, {}, {}
  for _, key in ipairs(T.ORDER) do
    if inOrder[key] then bad[#bad + 1] = key .. " twice in ORDER" end
    if not T.FIELDS[key] then bad[#bad + 1] = key .. " in ORDER but not a field" end
    inOrder[key] = true
  end
  for key in pairs(T.FIELDS) do
    if not inOrder[key] then bad[#bad + 1] = key .. " missing from ORDER" end
    if type(T.LABELS[key]) ~= "string" or T.LABELS[key] == "" then bad[#bad + 1] = key .. " has no label" end
  end
  table.sort(bad)
  check(#bad == 0, "every field is labelled and ordered once: " .. table.concat(bad, ", "))
end

-- The README's list of field names (for /atrp <field> on|off) names every field there is.
do
  local line
  for l in io.lines("README.md") do if l:find("^Fields: `") then line = l end end
  local listed, missing = {}, {}
  for k in (line or ""):gmatch("`([%w_]+)`") do listed[k] = true end
  -- (Retired statistics are kept only to take down what an old version wrote, so they aren't listed.)
  for _, st in ipairs(ns.Compose.STATS) do if st.retired then listed["stat_" .. st.key] = true end end
  for key in pairs(ns.TRP.FIELDS) do if not listed[key] then missing[#missing + 1] = key end end
  table.sort(missing)
  -- ...and names nothing that isn't one (/atrp claim and release would answer "No field called ...").
  local real = {}
  for key in pairs(ns.TRP.FIELDS) do real[key] = true end
  local sentence = (line or ""):match("^(.-)%(") or line or ""
  for k in sentence:gmatch("`([%w_]+)`") do if not real[k] then missing[#missing + 1] = k .. " (not a field)" end end
  -- The in-game help names every field that isn't a statistic.
  local help
  for _, l in ipairs(ns.UI.HELP or {}) do if type(l) == "string" and l:find("^Fields:") then help = l end end
  if not help then missing[#missing + 1] = "(no Fields line in /atrp help)" end
  if help then
    for key in pairs(ns.TRP.FIELDS) do
      if not key:find("^stat_") and not help:find("%f[%w_]" .. key .. "%f[^%w_]") then missing[#missing + 1] = key .. " (not in /atrp help)" end
    end
  end
  check(line and #missing == 0, "the README lists every field name in use: missing " .. table.concat(missing, ", "))
end

-- /atrp help's list of statistic names matches the statistics in use, both ways.
do
  local help
  for _, l in ipairs(ns.UI.HELP or {}) do if type(l) == "string" and l:find("^Fields:") then help = l end end
  local listed, bad = {}, {}
  for name in ((help or ""):match("stat_<name> %((.-)%)") or ""):gmatch("[%w]+") do listed[name] = true end
  local live = {}
  for _, st in ipairs(ns.Compose.STATS) do
    if not st.retired then live[st.key] = true; if not listed[st.key] then bad[#bad + 1] = st.key .. " (missing)" end end
  end
  for name in pairs(listed) do if not live[name] then bad[#bad + 1] = name .. " (not a statistic in use)" end end
  table.sort(bad)
  check(next(listed) and #bad == 0, "/atrp help names every statistic in use and nothing else: " .. table.concat(bad, ", "))
end

-- Every field in use has a switch in the settings window, and each switch has a hover tip.
do
  local paths, tips, bad = {}, {}, {}
  for _, row in ipairs(ns.UI.OPTIONS or {}) do
    if type(row) == "table" and type(row.path) == "table" and row.path[1] == "fields" then paths[row.path[2]] = true end
  end
  for k in pairs(ns.UI.TIPS or {}) do tips[k] = true end
  local retired = {}
  for _, st in ipairs(ns.Compose.STATS) do if st.retired then retired["stat_" .. st.key] = true end end
  for key in pairs(ns.TRP.FIELDS) do
    if not retired[key] then
      if not paths[key] then bad[#bad + 1] = key .. " (no switch)"
      elseif not tips["fields." .. key] then bad[#bad + 1] = key .. " (no tip)" end
    end
  end
  table.sort(bad)
  check(next(paths) and #bad == 0, "every field in use has a settings switch with a tip: " .. table.concat(bad, ", "))
end

-- Every switch in the settings window, not only the fields, has a hover tip.
do
  local bad = {}
  for _, opt in ipairs(ns.UI.OPTIONS or {}) do
    if opt.path then
      local key = table.concat(opt.path, ".")
      if not (ns.UI.TIPS or {})[key] then bad[#bad + 1] = key end
    end
  end
  -- ...and no tip is left over for a switch that no longer exists.
  local paths = {}
  for _, opt in ipairs(ns.UI.OPTIONS or {}) do if opt.path then paths[table.concat(opt.path, ".")] = true end end
  for key in pairs(ns.UI.TIPS or {}) do if not paths[key] then bad[#bad + 1] = key .. " (tip with no switch)" end end
  table.sort(bad)
  check(#bad == 0, "every settings switch has a hover tip, and every tip a switch: " .. table.concat(bad, ", "))
end

-- The same scan over the settings window's text: every tip, switch label and help line.
do
  local lo, sp, n = {}, {}, 0
  local function scan(k, v) if type(v) == "string" then n = n + 1; scanText(k, (v:gsub("^%s+", "")), lo, sp) end end
  for k, v in pairs(ns.UI.TIPS or {}) do scan("tip " .. k, v) end
  for i, opt in ipairs(ns.UI.OPTIONS or {}) do scan("label " .. i, opt.label) end
  for i, h in ipairs(ns.UI.HELP or {}) do
    if type(h) == "table" then scan("help " .. i, h[2]) else scan("help " .. i, h) end
  end
  local bad = {}
  for k in pairs(lo) do bad[#bad + 1] = k end
  for k in pairs(sp) do bad[#bad + 1] = k end
  table.sort(bad)
  check(n > 100 and #bad == 0, "no slips in the " .. n .. " lines of settings and help text: " .. table.concat(bad, " | "))
end

-- And over the README's prose (code spans and table pipes set aside).
do
  local lo, sp, n = {}, {}, 0
  local i = 0
  for l in io.lines("README.md") do
    i = i + 1
    local t = l:gsub("`[^`]*`", "Q"):gsub("|", " "):gsub("^[%s#>*-]+", ""):gsub("%s+$", "")
    t = t:gsub("  +", " "):gsub(" !(%a)", " %1")  -- cells are spaced on purpose; "!ClassColors" is an addon's name
    if t:find("%a %a") then n = n + 1; scanText("README:" .. i, t, lo, sp) end
  end
  local bad = {}
  for k in pairs(sp) do bad[#bad + 1] = k end
  table.sort(bad)
  check(n > 50 and #bad == 0, "no slips in the README's " .. n .. " lines of prose: " .. table.concat(bad, " | "))
end

-- The addon makes no globals at run time beyond the ones it means to (its saved variables, slash
-- command and bindings). Globals the test harness itself sets up are listed too.
do
  local allowed = { AutoTRPDB = true, AutoTRPCharDB = true, SLASH_AUTOTRP1 = true, SLASH_AUTOTRP2 = true }
  local f = io.open("tests/run.lua"); local harness = f:read("*a"); f:close()
  local extra = {}
  for k in pairs(_G) do
    k = tostring(k)
    local mocked = harness:find("[\n ]" .. k .. "[ ,]") ~= nil and harness:find(k .. "[%w_, ]* = ") ~= nil  -- a game API mock the harness sets up later
    if not globalsBefore[k] and not allowed[k] and not mocked and not k:find("^AutoTRP") and not k:find("^BINDING_") then
      extra[#extra + 1] = k
    end
  end
  table.sort(extra)
  check(#extra == 0, "the addon makes no stray globals at run time: " .. table.concat(extra, ", "))
end

-- Every key binding in Bindings.xml has a name to show in the game's key bindings window, each
-- header its title, and each binding's action runs. (Pause is pressed twice so it ends as it began.)
do
  local f = io.open("AutoTRP/Bindings.xml"); local xml = f:read("*a"); f:close()
  local bad, ran = {}, 0
  local enabledBefore = ns.db.enabled
  for attrs, body in xml:gmatch("<Binding ([^>]*)>(.-)</Binding>") do
    local name = attrs:match('name="([^"]+)"')
    local header = attrs:match('header="([^"]+)"')
    if type(_G["BINDING_NAME_" .. tostring(name)]) ~= "string" then bad[#bad + 1] = tostring(name) .. " (no name)" end
    if header and type(_G["BINDING_HEADER_" .. header]) ~= "string" then bad[#bad + 1] = header .. " (no header)" end
    local code = body:match("^%s*(.-)%s*$")
    local chunk = loadstring(code)
    local times = code:find('"pause"') and 2 or 1
    for _ = 1, times do
      local ok, err = pcall(chunk)
      if not ok then bad[#bad + 1] = tostring(name) .. " (" .. tostring(err) .. ")" end
    end
    ran = ran + 1
  end
  if ns.UI.HidePreview then pcall(ns.UI.HidePreview) end
  check(ran >= 3 and #bad == 0 and ns.db.enabled == enabledBefore,
    "every key binding has a name and runs (" .. ran .. "): " .. table.concat(bad, ", "))
end

-- What the TOC names exists: the saved-variable tables the addon uses, and the addon-menu functions,
-- which run (the click opens the settings; hovering shows and hides a tip).
do
  local bad, saved = {}, {}
  for line in io.lines("AutoTRP/AutoTRP.toc") do
    local key, val = line:match("^## ([%w]+): (.+)$")
    if key == "SavedVariables" or key == "SavedVariablesPerCharacter" then
      for name in val:gmatch("[%w_]+") do saved[#saved + 1] = name; if type(_G[name]) ~= "table" then bad[#bad + 1] = name .. " (not a table)" end end
    elseif key and key:find("^AddonCompartmentFunc") then
      local fn = _G[val]
      if type(fn) ~= "function" then bad[#bad + 1] = val .. " (missing)"
      else
        local ok, err = pcall(fn, CreateFrame and CreateFrame("Frame") or {}, "LeftButton")
        if not ok then bad[#bad + 1] = val .. " (" .. tostring(err) .. ")" end
      end
    end
  end
  check(#saved == 2 and _G.AutoTRPDB == ns.db and _G.AutoTRPCharDB == ns.char and #bad == 0,
    "what the TOC names exists and runs: " .. table.concat(bad, ", "))
end

-- A full profile stays well under TRP3's "profile is large" warning. TRP3 warns when the profile's uncompressed
-- size over ChatThrottleLib's 800 bytes a second passes 20 (about 16 KB); keep a margin, at 12 KB.
do
  local function size(v)
    if type(v) == "string" then return #v + 2 elseif type(v) ~= "table" then return #tostring(v) + 1 end
    local n = 2
    for k, x in pairs(v) do n = n + size(k) + size(x) + 1 end
    return n
  end
  ns.Compose.SourcesChanged(); ns.UI.Update(true)
  local bytes = size(ns.TRP.Managed() or {})
  check(bytes > 2000 and bytes < 12000, "a full profile is " .. bytes .. " bytes, well under TRP3's size warning (about 16 KB)")
  -- And the worst case: every field at the longest it reached anywhere in the run, all at once.
  local worst = 0
  for _, n in pairs(longest) do worst = worst + n end
  check(worst > bytes / 2 and worst < 12000, "every field at its longest is " .. worst .. " bytes of text, still under 12 KB")
end

-- Commands work however they're typed: capitals and extra spaces. (Pause and resume, so it ends as it began.)
do
  local was = ns.db.enabled
  SlashCmdList.AUTOTRP("  OFF  ")
  local paused = ns.db.enabled == false
  SlashCmdList.AUTOTRP("On")
  local resumed = ns.db.enabled == true
  ns.db.enabled = was
  local said = {}
  local orig = ns.Print
  ns.Print = function(m) said[#said + 1] = tostring(m) end
  SlashCmdList.AUTOTRP("   HELP")
  ns.Print = orig
  check(paused and resumed and #said > 5, "/atrp reads commands in any case and with extra spaces (" .. #said .. " help lines)")
end

-- /atrp claim and release with a field name that doesn't exist say so (and point to help), and change nothing.
do
  local said, owned = {}, {}
  for k, v in pairs(ns.TRP.Owned()) do owned[k] = v end
  local orig = ns.Print
  ns.Print = function(m) said[#said + 1] = tostring(m) end
  local ok = pcall(SlashCmdList.AUTOTRP, "claim nosuchfield") and pcall(SlashCmdList.AUTOTRP, "release nosuchfield")
  ns.Print = orig
  local same = true
  for k, v in pairs(ns.TRP.Owned()) do if owned[k] ~= v then same = false end end
  check(ok and #said == 2 and said[1]:find("No field called 'nosuchfield'", 1, true) and same,
    "an unknown field name for claim or release is answered and changes nothing (" .. tostring(said[1]) .. ")")
end

-- /atrp slot with input it can't use answers with how to use it and moves nothing.
do
  local before = {}
  for k, v in pairs(ns.char.glanceSlots) do before[k] = v end
  local said, bad = {}, {}
  local orig = ns.Print
  ns.Print = function(m) said[#said + 1] = tostring(m) end
  for _, a in ipairs({ "slot", "slot mood", "slot nosuch 2", "slot mood 6", "slot mood 10", "slot mood x", "slot 3 mood" }) do
    local n = #said
    local ok = pcall(SlashCmdList.AUTOTRP, a)
    if not ok or #said ~= n + 1 or not said[#said]:find("^Usage: /atrp slot") then bad[#bad + 1] = a end
  end
  ns.Print = orig
  for k, v in pairs(ns.char.glanceSlots) do if before[k] ~= v then bad[#bad + 1] = k .. " moved" end end
  check(#bad == 0, "/atrp slot with unusable input shows its usage and moves nothing: " .. table.concat(bad, ", "))
end

-- /atrp name with a number or name it doesn't know says so and leaves the chosen name alone.
do
  local was = ns.char.chosenName
  local said, bad = {}, {}
  local orig = ns.Print
  ns.Print = function(m) said[#said + 1] = tostring(m) end
  for _, a in ipairs({ "name 0", "name -1", "name 999", "name 1.5", "name nobody at all" }) do
    local n = #said
    local ok = pcall(SlashCmdList.AUTOTRP, a)
    if not ok or #said ~= n + 1 or not said[#said]:find("^No earned name") or ns.char.chosenName ~= was then bad[#bad + 1] = a end
  end
  ns.Print = orig
  ns.char.chosenName = was
  check(#bad == 0, "/atrp name with an unknown number or name says so and changes nothing: " .. table.concat(bad, ", "))
end

-- /atrp log with an odd count lists a sensible number of writes, never "the last -5" or "the last 0".
do
  local orig, bad = ns.Print, {}
  if #(ns.char.writeLog or {}) >= 2 then
    for _, a in ipairs({ "log -5", "log 0", "log 1.5", "log abc", "log 99999" }) do
      local said = {}
      ns.Print = function(m) said[#said + 1] = tostring(m) end
      local ok = pcall(SlashCmdList.AUTOTRP, a)
      ns.Print = orig
      local head = said[1] or ""
      local n = tonumber(head:match("The last (%-?%d+) write"))
      local plural = head:find(" writes ") ~= nil
      if not ok or not n or n < 1 or plural ~= (n ~= 1) then bad[#bad + 1] = a .. " (" .. head .. ")" end
    end
  else
    bad[1] = "no writes logged to test with"
  end
  ns.Print = orig
  check(#bad == 0, "/atrp log with an odd count lists a sensible number of writes: " .. table.concat(bad, ", "))
end

-- /atrp intent keeps the player's words and drops the game's markup: a colour, an item link, a texture, a
-- stray pipe. Over 120 characters it's cut short; only markup, it adds nothing.
do
  local was, orig = ns.char.intent, ns.Print
  ns.Print = function() end
  SlashCmdList.AUTOTRP("intent Selling |cff1eff00|Hitem:2589::::::::|h[Linen Cloth]|h|r |TInterface\\Icons\\x:0|t cheap")
  local a = ns.char.intent and ns.char.intent.text
  SlashCmdList.AUTOTRP("intent " .. string.rep("looking for a guide ", 12))
  local b = ns.char.intent and ns.char.intent.text
  ns.char.intent = nil
  SlashCmdList.AUTOTRP("intent |cffff0000|r")
  local c = ns.char.intent
  ns.Print = orig
  ns.char.intent = was
  check(a == "Selling [Linen Cloth] cheap" and b and #b <= 120 and c == nil,
    "/atrp intent keeps the words, drops the markup and stays short ('" .. tostring(a) .. "', " .. tostring(b and #b) .. " chars)")
end

-- Shortened text stays within its limit and never splits an accented letter, with or without spaces.
do
  local bad = {}
  for _, s in ipairs({ string.rep("\195\169", 80), "Quel th\195\169 d\195\169licieux, \195\160 Hurlevent " .. string.rep("\195\171", 40),
      string.rep("\226\128\148", 30) }) do
    for n = 6, 60 do
      local t = ns.U.Truncate(s, n)
      local body = t:gsub("%.%.%.$", "")
      local lead = body:match("([\192-\255][\128-\191]*)$")
      local need = lead and (lead:byte(1) >= 224 and 3 or 2)
      if #t > n or (lead and #lead ~= need) then bad[#bad + 1] = n .. ":" .. t; break end
    end
  end
  check(#bad == 0, "shortened text keeps to its limit and never splits a letter: " .. table.concat(bad, " | "))
end

-- Plain text keeps an escaped pipe (||) and drops a stray one, which the game would read as the start of a code.
do
  local P = ns.U.Plain
  check(P("a|cool plan") == "a cool plan" and P("this || that") == "this || that" and P("|cffff0000red|r and |") == "red and",
    "a stray pipe becomes a space and an escaped one is kept ('" .. tostring(P("a|cool plan")) .. "', '" .. tostring(P("this || that")) .. "')")
end

-- Shortened text ends cleanly: cut at a word, no comma or dash left before the dots, short text untouched.
do
  local T = ns.U.Truncate
  local a = T("Selling cloth, cheap and plenty of it today", 20)
  local b = T("A long day - and longer night ahead of us", 16)
  check(a == "Selling cloth..." and b == "A long day..." and T("Short", 20) == "Short" and #T(string.rep("x", 50), 10) == 10,
    "shortened text ends cleanly ('" .. tostring(a) .. "', '" .. tostring(b) .. "')")
end

-- Quoting text that already has quote marks doesn't double them.
do
  local Q, Uq = ns.Compose.Quote, ns.U.Unquote
  local plain = function(x) return (x:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("{col:%x+}", ""):gsub("{/col}", "")) end
  check(plain(Q('"Never again."')) == '"Never again."' and plain(Q("Never again.")) == '"Never again."'
      and Uq("\226\128\156Curly\226\128\157") == "Curly" and Uq('He said "no" twice') == 'He said "no" twice' and Uq('"Yes" and "no"') == '"Yes" and "no"',
    "quoting text that already has quotes doesn't double them (" .. plain(Q('"Never again."')) .. ")")
end

-- How long /atrp feel and /atrp intent last matches what the help tells the player (an hour; two hours).
do
  local help = {}
  for _, h in ipairs(ns.UI.HELP or {}) do if type(h) == "table" then help[h[1]:match("^/atrp (%a+)") or ""] = h[2] end end
  local orig, wasIntent = ns.Print, ns.char.intent
  ns.Print = function() end
  local t0 = ns.U.Now()
  ns.Mood.SetManual("weary")
  local feelFor = (ns.char.mood.manual or {}).untilT and ns.char.mood.manual.untilT - t0
  ns.Mood.SetManual(nil)
  SlashCmdList.AUTOTRP("intent Testing how long this lasts")
  local intentFor = ns.char.intent and ns.char.intent.untilT - t0
  ns.char.intent = wasIntent
  ns.Print = orig
  check((help.feel or ""):find("next hour") and feelFor == 3600 and (help.intent or ""):find("two hours") and intentFor == 7200,
    "/atrp feel and intent last as long as the help says (" .. tostring(feelFor) .. "s, " .. tostring(intentFor) .. "s)")
end

-- The README's timings are the code's: Currently every 15 seconds at most, the story within half a minute,
-- the rest every five minutes, and the 30-second tickers.
do
  local f = io.open("README.md"); local readme = f:read("*a"); f:close()
  local bad = {}
  local function both(ok, what) if not ok then bad[#bad + 1] = what end end
  both(ns.DEFAULTS.currentlyEvery == 15 and readme:find("at most every 15 seconds", 1, true), "Currently every 15 seconds")
  both(ns.UI.STORY_GAP == 30 and readme:find("within half a minute", 1, true), "story within half a minute")
  both(ns.UI.STORY_EVERY == 300 and readme:find("every five minutes", 1, true), "the rest every five minutes")
  both(ns.Mood.TICK == 30 and readme:find("ticker every thirty seconds", 1, true), "a ticker every thirty seconds")
  both(ns.UI.PULSE == 5 and readme:find("a few counters every five seconds", 1, true), "other addons' counters every five seconds")
  both(ns.Mood.KEEP_DAYS == 14 and readme:find("for two weeks", 1, true), "the mood journal keeps two weeks")
  both(ns.Journal.KEEP_DAYS == 30 and readme:find("the last 30 days are kept", 1, true), "the journal keeps 30 days")
  both(ns.Journal.KEEP_WEEKS == 6 and readme:find("six weekly", 1, true), "six weekly look-backs")
  check(#bad == 0, "the README's timings match the code: " .. table.concat(bad, ", "))
end

-- The README's "off by default" fields are off by default.
do
  local f = io.open("README.md"); local readme = f:read("*a"); f:close()
  local bad = {}
  for row in readme:gmatch("\n| %*%*([^*]+)%*%*[^\n]-Off by default") do
    local key = ({ ["Open to walk-ups"] = "walkup", ["OOC note"] = "ooc" })[row]
    if not key then bad[#bad + 1] = row .. " (unknown row)"
    elseif ns.DEFAULTS.fields[key] ~= false then bad[#bad + 1] = row .. " (on by default)" end
  end
  if ns.DEFAULTS.fields.ooc_doing ~= false then bad[#bad + 1] = "ooc_doing (on by default)" end
  check(#bad == 0, "what the README calls off by default is off by default: " .. table.concat(bad, ", "))
end

-- The promise of the setup window: Auto TRP made its own copy and only ever wrote to that. After every test
-- above, the player's original profile is exactly as it was before Auto TRP loaded.
check(serialize(profiles["abc*"]) == originalProfile, "the player's original profile is exactly as it was before Auto TRP loaded")
-- Nor does it write to the other addons' saved data. (The tests above change it to set scenes, so this
-- snapshots it now, runs Auto TRP through a full round, every event and an update, and compares.)
do
  local before = {}
  for _, name in ipairs(OTHER_DBS) do if type(_G[name]) == "table" then before[name] = serialize(_G[name]) end end
  local names, seen = {}, {}
  for _, f in ipairs(frames) do for e in pairs(f.events) do if not seen[e] then seen[e] = true; names[#names + 1] = e end end end
  table.sort(names)
  for _, e in ipairs(names) do pcall(event, e, "player") end
  ns.Compose.SourcesChanged(); ns.Compose.Refresh(); ns.UI.Update(true)
  local changed, n = {}, 0
  for name, s0 in pairs(before) do
    n = n + 1
    if serialize(_G[name]) ~= s0 then changed[#changed + 1] = name end
  end
  check(n >= 3 and #changed == 0, "a full round (" .. #names .. " events and an update) writes nothing to the other addons' saved data: " .. table.concat(changed, ", "))
end

-- Kin: places that matter to their people (first visit, again only after an hour away, known before the record settled).
do
  local K = ns.Sources.Kin
  local d = K.Store()
  local kRace, kPlaces, kSince, kNow = UnitRace, d.places, d.since, NOW
  UnitRace = function() return "Human", "Human" end
  d.places = {}
  d.since = NOW - 60
  local r = {}
  r[#r + 1] = tostring(K.Place("Northshire Abbey"))
  local early = d.places["Northshire Abbey"] and d.places["Northshire Abbey"].before
  d.since = NOW - 2 * K.SETTLE
  r[#r + 1] = tostring(K.Place("Westfall"))
  local late = d.places["Westfall"] and d.places["Westfall"].before
  NOW = NOW + 1800; r[#r + 1] = tostring(K.Place("Westfall"))
  local n1 = d.places["Westfall"].n
  NOW = NOW + 3601; r[#r + 1] = tostring(K.Place("Westfall"))
  local n2 = d.places["Westfall"].n
  r[#r + 1] = tostring(K.Place("Durotar")); r[#r + 1] = tostring(K.Place(nil))
  check(table.concat(r, ",") == "true,true,false,false,false,false" and early == true and late == nil and n1 == 1 and n2 == 2
    and d.places["Durotar"] == nil,
    "a place that matters is new once, counted again only after an hour away, and marked known-before in the first hour: "
      .. table.concat(r, ",") .. " " .. tostring(early) .. "/" .. tostring(late) .. " " .. tostring(n1) .. "/" .. tostring(n2))
  UnitRace, d.places, d.since, NOW = kRace, kPlaces, kSince, kNow
end

-- Kin: old enemies of their people, counted by kind; anyone else isn't.
do
  local K = ns.Sources.Kin
  local d = K.Store()
  local kRace, kFoes, kNow = UnitRace, d.foes, NOW
  UnitRace = function() return "Human", "Human" end
  K.ResetFoes()
  d.foes = {}
  local a = K.Kill("Defias Pillager")
  NOW = NOW + 10
  local b = K.Kill("Defias Cutpurse")
  local c = K.Kill("Riverpaw Gnoll")
  local e = K.Kill("Kobold Vermin")
  local f = K.Kill(nil)
  local df = d.foes.defias or {}
  check(a and b and c and not e and not f and df.n == 2 and df.first == kNow and df.t == NOW and (d.foes.gnolls or {}).n == 1
    and ns.U.Count(d.foes) == 2,
    "old enemies of their people are counted by kind, first and last kept; others aren't: "
      .. tostring(df.n) .. "/" .. tostring((d.foes.gnolls or {}).n) .. "/" .. ns.U.Count(d.foes))
  K.ResetFoes()
  UnitRace, d.foes, NOW = kRace, kFoes, kNow
end

-- Kin: their home city's regard; a change keeps what it was, the same standing changes nothing.
do
  local K = ns.Sources.Kin
  local d = K.Store()
  local kRace, kRep, kN, kInfo, kNow = UnitRace, d.rep, GetNumFactions, GetFactionInfo, NOW
  UnitRace = function() return "Human", "Human" end
  local rep = 5
  local list = { { "Ironforge", 6 }, { "Stormwind", 5 } }
  GetNumFactions = function() return #list end
  GetFactionInfo = function(i) list[2][2] = rep; local f = list[i]; return f[1], "", f[2] end
  d.rep = nil
  local s1 = K.Standing(); local t1 = d.rep and d.rep.t
  NOW = NOW + 100
  local s2 = K.Standing(); local t2 = d.rep and d.rep.t
  rep = 6
  local s3 = K.Standing()
  local ok3 = d.rep.id == 6 and d.rep.was == 5 and d.rep.t == NOW
  list[2][1] = "Darnassus"
  local s4 = K.Standing()
  check(s1 == 5 and s2 == 5 and t1 == kNow and t2 == kNow and s3 == 6 and ok3 and s4 == nil and d.rep.id == 6,
    "their home city's standing is noted with when it changed and what it was: "
      .. table.concat({ tostring(s1), tostring(s2), tostring(s3), tostring(s4) }, ","))
  UnitRace, d.rep, GetNumFactions, GetFactionInfo, NOW = kRace, kRep, kN, kInfo, kNow
end

-- Kin wording: time played said briefly, and place names with "the" where English wants one.
do
  local K = ns.Sources.Kin
  local spans = { K.Span(nil), K.Span(3599), K.Span(3600), K.Span(31 * 3600), K.Span(47 * 3600), K.Span(48 * 3600), K.Span(6 * 86400) }
  check(table.concat(spans, "|") == "under an hour|under an hour|1 hour|31 hours|47 hours|2 days|6 days",
    "time played is said briefly: " .. table.concat(spans, "|"))
  local names = { K.PlaceName("The Hinterlands"), K.PlaceName("Ruins of Lordaeron"), K.PlaceName("Thandol Span"),
    K.PlaceName("Moonglade"), K.PlaceName("Hallow's End Fair") }
  check(table.concat(names, "|") == "the Hinterlands|the Ruins of Lordaeron|the Thandol Span|Moonglade|Hallow's End Fair"
    and K.PlaceName(nil) == nil,
    "place names take \"the\" where they should: " .. table.concat(names, "|"))
end

-- Kin.Older: the long view in History (homecomings, journeys to their people's places, old enemies), only when backed.
do
  local K = ns.Sources.Kin
  local home = ns.Words.KIN.HOME.Human
  local function lines(k, told) return table.concat(K.Older({ kin = k }, told), " / ") end
  local function place(name, days, before) return { name = name, t = NOW - days * 86400, before = before } end
  local full = lines({ race = "Human", home = home, visits = 3,
    places = { place("Stormwind Keep", 1), place("Stromgarde Keep", 30), place("Westfall", 40), place("Ruins of Lordaeron", 50),
      place("Redridge Mountains", 60) },
    foes = { { key = "blackrock", say = "Blackrock orcs", n = 20 } } })
  local okFull = full:find("Stormwind City " .. ns.U.Times(3), 1, true)
    and full:find("Redridge Mountains, the Ruins of Lordaeron and Stromgarde Keep", 1, true)
    and full:find(" twenty Blackrock orcs", 1, true) and not full:find("Westfall", 1, true) and select(2, full:gsub(" / ", "")) == 2
  local two = { place("Stormwind Keep", 1), place("Stromgarde Keep", 30) }
  local plain = lines({ race = "Human", home = home, visits = 1, places = two, foes = {} })
  local told = lines({ race = "Human", home = home, visits = 1, places = two, foes = {} }, { ["kin:place"] = true })
  local known = lines({ race = "Human", home = home, visits = 1, places = { place("Stormwind Keep", 1, true), place("Stromgarde Keep", 30) },
    foes = {} }, { ["kin:place"] = true })
  local thin = lines({ race = "Human", home = home, visits = 1, places = { place("Stromgarde Keep", 30), place("Westfall", 40) },
    foes = { { key = "defias", say = "of the Defias Brotherhood", n = 19 } } })
  local homeless = lines({ race = "Goblin", visits = 5, places = {}, foes = {} })
  check(okFull and plain:find("Stromgarde Keep and Stormwind Keep", 1, true) and told == "" and known:find("Stromgarde Keep and Stormwind Keep", 1, true)
    and thin == "" and homeless == "" and #K.Older(nil) == 0 and #K.Older({}) == 0,
    "History's long view tells homecomings, journeys and old enemies only when the record backs them: "
      .. table.concat({ full, plain, "[" .. told .. "]", known, "[" .. thin .. "]", "[" .. homeless .. "]" }, " || "))
end

-- Kin's combat log: crowd control, snares and poisons on the player make a racial matter for a few seconds;
-- kills by the player or their pet count against old enemies, others' kills and players don't.
do
  local K = ns.Sources.Kin
  local d = K.Store()
  local kRace, kGUID, kFoes, kNow = UnitRace, UnitGUID, d.foes, NOW
  UnitRace = function() return "Human", "Human" end
  local me = UnitGUID("player")
  UnitGUID = function(u) if u == "pet" then return "Pet-0-1-0-1-1860-000042" end return kGUID(u) end
  local function age() K.Hurt("fear", 0); K.Hurt("root", 0); K.Hurt("snare", 0); K.Hurt("poison", 0) end
  local function aura(dst, spell, kind) K.OnCombatLog(NOW, "SPELL_AURA_APPLIED", false, "Creature-x", "Foe", 0, 0, dst, "You", 0, 0, 1, spell, 1, kind) end
  local function tick(dst, school) K.OnCombatLog(NOW, "SPELL_PERIODIC_DAMAGE", false, "Creature-x", "Foe", 0, 0, dst, "You", 0, 0, 1, "Venom", school, 5) end
  local function kill(src, dst, name) K.OnCombatLog(NOW, "PARTY_KILL", false, src, "Someone", 0, 0, dst, name, 0, 0) end
  local WotF, EA, SF = "Will of the Forsaken", "Escape Artist", "Stoneform"
  local r = {}
  local function m(name) r[#r + 1] = tostring(K.Mattered(name)) end
  age(); m(WotF)
  aura(me, "Fear", "DEBUFF"); m(WotF); NOW = NOW + 6; m(WotF)
  age(); aura("Player-9-9999", "Fear", "DEBUFF"); m(WotF); aura(me, "Fear", "BUFF"); m(WotF); aura(me, "Polymorph", "DEBUFF"); m(WotF)
  age(); aura(me, "Hamstring", "DEBUFF"); m(EA); NOW = NOW + 7; m(EA)
  age(); tick(me, 8); m(SF); tick(me, 1); m(SF); age(); tick(me, 4); m(SF); tick("Player-9-9999", 8); m(SF)
  age(); K.OnCombatLog(NOW, "SWING_DAMAGE", false, "Creature-x", "Foe", 0, 0, me, "You", 0, 0, 1, "Fear", 1, "DEBUFF"); m(WotF)
  K.ResetFoes(); d.foes = {}
  kill(me, "Creature-0-1-0-1-6-01", "Defias Pillager"); kill("Pet-0-1-0-1-1860-000042", "Creature-0-1-0-1-6-02", "Defias Cutpurse")
  kill("Player-9-9999", "Creature-0-1-0-1-6-03", "Defias Looter"); kill(me, "Player-9-8888", "Defias Pretender")
  local n = (d.foes.defias or {}).n
  check(table.concat(r, ",") == "nil,fear,nil,nil,nil,nil,snare,nil,poison,bleed,nil,nil,nil" and n == 2,
    "the combat log makes a racial matter only for what was done to the player, briefly, and counts only their own kills: "
      .. table.concat(r, ",") .. " kills=" .. tostring(n))
  age(); K.ResetFoes()
  UnitRace, UnitGUID, d.foes, NOW = kRace, kGUID, kFoes, kNow
end

-- Kin's clock: time away from the keyboard isn't counted; in a fight the place isn't read again (the time goes to
-- where they were); logging out in the capital and back in days later is no homecoming, leaving and coming back is.
do
  local K = ns.Sources.Kin
  local kRace, kAFK, kLock, kKin, kNow = UnitRace, UnitIsAFK, InCombatLockdown, ns.char.kin, NOW
  local kZone, kSub = state.zone, state.sub
  local afk, fighting = false, false
  UnitRace = function() return "Dwarf", "Dwarf" end
  UnitIsAFK = function() return afk end
  InCombatLockdown = function() return fighting end
  ns.char.kin = nil
  K.ResetClock()
  local d = K.Store()
  d.since = NOW - 30 * 86400
  local function at(zone) state.zone, state.sub = zone, zone; K.Tick() end
  at("Wetlands"); NOW = NOW + 30
  afk = true; at("Wetlands"); NOW = NOW + 30
  afk = false; at("Wetlands")
  local abroadAfk = d.time.abroad
  fighting = true; state.zone, state.sub = "Ironforge", "Ironforge"; NOW = NOW + 30; K.Tick(); NOW = NOW + 30; K.Tick()
  local abroadFight, capFight = d.time.abroad, d.time.capital
  fighting = false; NOW = NOW + 30; K.Tick(); NOW = NOW + 30; K.Tick()
  local capAfter = d.time.capital
  local visits0 = d.visits.n or 0
  K.ResetClock(); NOW = NOW + 5 * 86400; at("Ironforge")
  local loggedBack = d.visits.n or 0
  NOW = NOW + 30; at("Dun Morogh"); NOW = NOW + 4 * 86400; at("Ironforge")
  local cameHome = d.visits.n or 0
  check(abroadAfk == 30 and abroadFight == 90 and capFight == nil and capAfter == 30 and visits0 == 0 and loggedBack == 0 and cameHome == 1
    and d.lastHome == NOW,
    "the clock skips time away from the keyboard, holds the place through a fight, and a homecoming needs leaving first: "
      .. table.concat({ tostring(abroadAfk), tostring(abroadFight), tostring(capFight), tostring(capAfter), loggedBack, cameHome }, ","))
  UnitRace, UnitIsAFK, InCombatLockdown, ns.char.kin, NOW = kRace, kAFK, kLock, kKin, kNow
  state.zone, state.sub = kZone, kSub
  K.ResetClock()
end

-- Calling statistics: one stranger is "a stranger", never "all of them strangers" or "1 of them strangers".
do
  local Cl = ns.Sources.Calling
  local function given(counts)
    local n = setmetatable(counts, { __index = function() return 0 end })
    return Cl.Stats({ calling = { n = n, forms = {}, beasts = {}, demons = {}, totems = {} }, world = { class = "PRIEST" } }).given
  end
  local a = given({ rez = 1, rezStrangers = 1 })
  local b = given({ fort = 1, fortStrangers = 1 })
  local c = given({ rez = 2, rezStrangers = 1, fort = 3, fortStrangers = 1 })
  local d = given({ rez = 8, rezStrangers = 8, pws = 5, pwsStrangers = 2 })
  check(a == "1 raised, a stranger" and b == "1 Fortitude, on a stranger"
    and c == "2 raised, 1 of them a stranger; 3 Fortitudes, 1 of them on a stranger"
    and d == "8 raised, all of them strangers; 5 shields, 2 of them on strangers",
    "\"Given to others\" says a stranger for one: " .. table.concat({ tostring(a), tostring(b), tostring(c), tostring(d) }, " | "))
end

-- Spans in words at their singular edges: never "one hours", "one days", "one weeks" or "one months".
do
  local S, Ks = ns.Sources.Seasons, ns.Keepsakes
  local H, D = 3600, 86400
  local got = {
    S.Span(0), S.Span(H), S.Span(2 * H), S.Span(D - 1), S.Span(D), S.Span(2 * D), S.Span(13 * D), S.Span(14 * D),
    S.Span(45 * D), S.Span(60 * D), S.Span(359 * D), S.Span(365 * D), S.Span(800 * D),
    S.Hours(nil), S.Hours(H), S.Hours(1.5 * H), S.Hours(2 * H),
    Ks.Days(nil), Ks.Days(D), Ks.Days(2 * D), Ks.Days(13 * D), Ks.Days(14 * D), Ks.Days(59 * D), Ks.Days(60 * D),
  }
  local want = {
    "an hour", "an hour", "two hours", "twenty-four hours", "a day", "two days", "thirteen days", "two weeks",
    "six weeks", "two months", "twelve months", "a year", "two years",
    "an hour", "an hour", "an hour and a half", "two hours",
    "a day", "a day", "two days", "thirteen days", "two weeks", "eight weeks", "two months",
  }
  local bad = {}
  for i = 1, #want do if got[i] ~= want[i] then bad[#bad + 1] = i .. ": " .. tostring(got[i]) .. " (want " .. want[i] .. ")" end end
  for _, s in ipairs(got) do if s:find("^one ") then bad[#bad + 1] = "singular count: " .. s end end
  check(#bad == 0, "spans in words read right at their edges: " .. table.concat(bad, " | "))
end

-- Creature and item plurals that only look irregular: Shamans, Humans, Chiefs, Matriarchs; the real ones still change.
do
  local C = ns.Compose
  local pairsIn = {
    { "Bloodscalp Shaman", "Bloodscalp Shamans" }, { "Human", "Humans" }, { "Gnoll Chief", "Gnoll Chiefs" },
    { "Raptor Matriarch", "Raptor Matriarchs" }, { "Grimtotem Tauren", "Grimtotem Tauren" }, { "Raptor Flesh", "Raptor Flesh" },
    { "Defias Footman", "Defias Footmen" }, { "Fisherman", "Fishermen" }, { "Timber Wolf", "Timber Wolves" },
    { "Night Elf", "Night Elves" }, { "Mangy Wolf", "Mangy Wolves" }, { "Harpy", "Harpies" }, { "Witch", "Witches" },
    { "Mageweave Patch", "Mageweave Patches" }, { "Kobold Miner", "Kobold Miners" }, { "Dwarf", "Dwarves" },
    { "Hero", "Heroes" }, { "Skinning Knife", "Skinning Knives" }, { "Rabbit's Foot", "Rabbit's Feet" }, { "Succubus", "Succubi" },
    { "Raw Mithril Head Trout", "Raw Mithril Head Trout" }, { "Raw Brilliant Smallfish", "Raw Brilliant Smallfish" },
    { "Wickerman", "Wickermen" }, { "Mongoose", "Mongooses" }, { "succubus", "succubi" }, { "Giraffe", "Giraffes" },
    { "Linen Boots", "Linen Boots" }, { "Heavy Woolen Gloves", "Heavy Woolen Gloves" }, { "Rough Bronze Leggings", "Rough Bronze Leggings" },
    { "Brown Linen Pants", "Brown Linen Pants" }, { "Green Leather Bracers", "Green Leather Bracers" }, { "Flying Tiger Goggles", "Flying Tiger Goggles" },
    { "Gloves of Meditation", "Gloves of Meditation" }, { "Boots of the Enchanter", "Boots of the Enchanter" },
    { "Copper Bracers", "Copper Bracers" }, { "Beer Basted Boar Ribs", "Beer Basted Boar Ribs" }, { "Hot Lion Chops", "Hot Lion Chops" },
    { "Boiled Clams", "Boiled Clams" }, { "Mithril Spurs", "Mithril Spurs" }, { "Crab Cake", "Crab Cakes" },
    { "Bloodsail Buccaneers", "Bloodsail Buccaneers" }, { "Arcane Missiles", "Arcane Missiles" }, { "Daggers", "Daggers" },
    { "Atlas", "Atlases" }, { "Archbishop Benedictus", "Archbishop Benedictuses" }, { "Glass", "Glasses" }, { "Fox", "Foxes" }, { "Linen Belt", "Linen Belts" }, { "Embossed Leather Vest", "Embossed Leather Vests" },
  }
  local bad = {}
  for _, p in ipairs(pairsIn) do local got = C.Plural(p[1]); if got ~= p[2] then bad[#bad + 1] = p[1] .. " -> " .. got end end
  check(#bad == 0, "plurals of creature and item names: " .. table.concat(bad, " | "))
end

-- A glance's later sentence after "they": the opening verb loses only its -s ("raise", "close", "gaze"), or -es where English
-- adds one ("watch", "bless", "flex"), or -ies to -y ("carry").
do
  local C = ns.Compose
  local old = ns.TRP.CustomPronouns
  ns.TRP.CustomPronouns = function() return "they/them" end
  local cases = {
    { "Raises an eyebrow", "They raise an eyebrow" }, 
    { "Gazes at the horizon", "They gaze at the horizon" }, { "Loses the thread", "They lose the thread" },
    { "Pauses at doors", "They pause at doors" }, 
    { "Watches the door", "They watch the door" }, 
    { "Flexes a hand", "They flex a hand" }, { "Carries a worn map", "They carry a worn map" },
    { "Smiles easily", "They smile easily" },
  }
  local bad = {}
  for _, c in ipairs(cases) do
    local got = C.Subject("Smiles. " .. c[1] .. ".", "Aldric")
    local want = "Aldric smiles. " .. c[2] .. "."
    if got ~= want then bad[#bad + 1] = tostring(got) end
  end
  ns.TRP.CustomPronouns = old
  check(#bad == 0, "after \"they\", a glance's opening verb reads right: " .. table.concat(bad, " | "))
end

-- Leading a group: every way of saying it takes the name ("Mira is leading three others"), like "setting the pace".
do
  local C = ns.Compose
  local bad = {}
  for _, l in ipairs(ns.Words.COMPANY and ns.Words.COMPANY.party_lead or {}) do
    local got = C.Subject((l:gsub("{party}", "three others")) .. ".", "Mira", {})
    if not got:find("^Mira ") then bad[#bad + 1] = got end
  end
  check(ns.Words.COMPANY and #ns.Words.COMPANY.party_lead >= 4 and #bad == 0, "leading a group, every line takes the name: " .. table.concat(bad, " | "))
end

-- Every glance line gathered in the run, as a later sentence for she, he and they: the verb agrees with the pronoun
-- ("They are", "She has"), never "They is", "They has", "She are" or "He have".
do
  local old = ns.TRP.CustomPronouns
  local n, bad = 0, {}
  local fill = { party = "three others", n = "five" }
  local wrong = { they = { "is", "has", "was", "does", "isn't", "hasn't", "wasn't", "doesn't" },
    she = { "are", "have", "were", "aren't", "haven't", "weren't" }, he = { "are", "have", "were", "aren't", "haven't", "weren't" } }
  for _, pron in ipairs({ "she/her", "he/him", "they/them" }) do
    ns.TRP.CustomPronouns = function() return pron end
    local sub = pron:match("^(%a+)")
    for l in pairs(glanceLines) do
      local text = ns.U.Pron((l:gsub("{(%a+)}", function(k) return fill[k] end)))
      if not text:find("{") then
        n = n + 1
        local second = (ns.Compose.Subject("Smiles. " .. text, "Mira", { pet = "Fang" }):match("^Mira smiles%. (.*)$") or ""):lower()
        for _, v in ipairs(wrong[sub]) do
          if second:find("^" .. sub .. " " .. v:gsub("'", "'") .. " ") then bad[#bad + 1] = pron .. ": " .. second:sub(1, 60) end
        end
      end
    end
  end
  ns.TRP.CustomPronouns = old
  check(n > 1000 and #bad == 0, "every glance line's verb agrees with she, he and they (" .. n .. " checked): " .. table.concat(bad, " | "))
end

-- Every war line, filled with either side as the enemy, keeps "a"/"an" right ("a Horde fighter", never "a Alliance fighter").
do
  local bad, n = {}, 0
  local function walk(t, path)
    for k, v in pairs(t) do
      if type(v) == "table" then walk(v, path .. "." .. tostring(k))
      elseif type(v) == "string" and v:find("{enemy}", 1, true) then
        for _, side in ipairs({ "Horde", "Alliance" }) do
          n = n + 1
          local s = " " .. v:gsub("{enemy}", side)
          if s:find("[^%a][Aa] [AEIOUaeiou]") or s:find("[^%a][Aa]n [^AEIOUaeiou%s]") then bad[#bad + 1] = path .. ": " .. s end
        end
      end
    end
  end
  walk(ns.Words.WAR, "WAR")
  check(n > 20 and #bad == 0, "war lines read right with either side as the enemy (" .. n .. "): " .. table.concat(bad, " | "))
end

-- A quoted title or line that ends its own sentence takes no second full stop, coloured or not.
do
  local E = ns.UI.EndQuote
  local got = {
    E('Has taken on a job worth finishing: "Princess Must Die!".'),
    E('Has taken on a job worth finishing: {col:f2e8d0}"Princess Must Die!"{/col}.'),
    E('Wrote: "Never again." Then left.'), E('Asked "Why?".'), E('Took on "The Fargodeep Mine".'), E('Said "Go," and went.'),
  }
  local want = {
    'Has taken on a job worth finishing: "Princess Must Die!"',
    'Has taken on a job worth finishing: {col:f2e8d0}"Princess Must Die!"{/col}',
    'Wrote: "Never again." Then left.', 'Asked "Why?"', 'Took on "The Fargodeep Mine".', 'Said "Go," and went.',
  }
  local bad = {}
  for i = 1, #want do if got[i] ~= want[i] then bad[#bad + 1] = tostring(got[i]) end end
  check(#bad == 0, "a quote that ends its sentence takes no second full stop: " .. table.concat(bad, " | "))
end

-- End to end: whatever the sheet holds, what reaches the profile has no full stop after a quote that ended its sentence.
do
  local C, T = ns.Compose, ns.TRP
  local kSheet, kApply = C.Sheet, T.Apply
  local got
  C.Sheet = function(...)
    local sh = kSheet(...)
    sh.history = 'Has taken on a job worth finishing: {col:f2e8d0}"Princess Must Die!"{/col}.'
    sh.currently = 'Wondering "Why?".'
    return sh
  end
  T.Apply = function(values, only) got = { history = values.history, currently = values.currently }; return nil, "test" end
  ns.UI.Update(true)
  C.Sheet, T.Apply = kSheet, kApply
  local h, cu = got and got.history or "", got and got.currently or ""
  check(h:find('Die!"{/col}', 1, true) and not h:find('"{/col}.', 1, true) and cu == 'Wondering "Why?"',
    "what's written has no full stop after a quote that ended its sentence: " .. h:sub(1, 90) .. " / " .. cu)
  C.SourcesChanged(); ns.UI.Update(true)
end

-- Currently stays within Compose.CURRENTLY_MAX even with the longest intent /atrp allows (120), wherever they are.
do
  local C = ns.Compose
  local kI, kZone, kSub = C.Intent, state.zone, state.sub
  C.Intent = function() return string.rep("word ", 23) .. "end" end
  local long = {}
  -- Every zone as the place, and every known subzone (each in some zone).
  local subs = {}
  for sub in pairs(ns.Words.SUBZONE_FLAVOR or {}) do subs[#subs + 1] = sub end
  table.sort(subs)
  local zones = { "Lion's Pride Inn" }
  for z in pairs(ns.Words.ZONE_KIND or {}) do zones[#zones + 1] = z end
  table.sort(zones)
  local places = {}
  for _, z in ipairs(zones) do places[#places + 1] = { z, z } end
  for i, sub in ipairs(subs) do places[#places + 1] = { zones[(i % #zones) + 1], sub } end
  for _, zs in ipairs(places) do
    do
      local z, sub = zs[1], zs[2]
      state.zone, state.sub = z, sub
      C.Refresh()
      local t = C.Currently(ns.Mood.Current())
      if #t > C.CURRENTLY_MAX or not t:find(". Word word word", 1, true) then long[#long + 1] = #t .. ": " .. t end
    end
  end
  C.Intent, state.zone, state.sub = kI, kZone, kSub
  C.Refresh()
  check(#long == 0, "Currently keeps the intent (shortened if need be) and stays within " .. C.CURRENTLY_MAX .. " letters with a 120-letter intent: " .. table.concat(long, " | "))
end

-- Coin looted is read in any client's words, from the game's own GOLD_AMOUNT, SILVER_AMOUNT and COPPER_AMOUNT.
do
  local L = ns.Sources.Life
  local keep = { GOLD_AMOUNT, SILVER_AMOUNT, COPPER_AMOUNT }
  local function with(g, s, c, msg) GOLD_AMOUNT, SILVER_AMOUNT, COPPER_AMOUNT = g, s, c; return L.ParseMoney(msg) end
  local r = {
    with(nil, nil, nil, "You loot 2 Silver, 31 Copper"),
    with("%d Gold", "%d Silver", "%d Copper", "Your share of the loot is 1 Gold, 2 Silver, 3 Copper."),
    with("%d Gold", "%d Silber", "%d Kupfer", "Ihr erbeutet 1 Gold, 2 Silber, 3 Kupfer."),
    with("%d Or", "%d Argent", "%d Cuivre", "Vous ramassez 4 Argent, 7 Cuivre."),
    with("%d |4золотой:золотых:золотых;", "%d |4серебряная:серебряных:серебряных;", "%d |4медная:медных:медных;",
      "Вы добыли 2 золотых, 1 серебряная, 15 медных."),
    with("%d Gold", "%d Silver", "%d Copper", "Nothing here"),
  }
  GOLD_AMOUNT, SILVER_AMOUNT, COPPER_AMOUNT = keep[1], keep[2], keep[3]
  check(table.concat(r, ",") == "231,10203,10203,407,20115,0", "coin looted is read in any language: " .. table.concat(r, ","))
end

-- Game messages are known by the game's own format strings, so loot and crafting count in any language.
do
  local U, T = ns.U, ns.Sources.Trade
  local names = { "LOOT_ITEM_SELF", "LOOT_ITEM_CREATED_SELF", "DUEL_WINNER_KNOCKOUT", "KO_TEST" }
  local keep = {}
  for _, k in ipairs(names) do keep[k] = _G[k] end
  local link = "|cffffffff|Hitem:2589::::::::1:::::::|h[Leinenstoff]|h|r"
  LOOT_ITEM_SELF, LOOT_ITEM_CREATED_SELF = "Ihr bekommt Beute: %s.", "Ihr stellt her: %s."
  DUEL_WINNER_KNOCKOUT, KO_TEST = "%1$s hat %2$s in einem Duell besiegt", "%s|1을;를; 획득했습니다."
  U.ResetMsgFormats()
  local r = {
    U.IsMsg("Ihr bekommt Beute: " .. link .. ".", { "LOOT_ITEM_SELF" }, "^You receive loot"),
    U.IsMsg("Ihr stellt her: " .. link .. "x2.", { "LOOT_ITEM_SELF" }, "^You receive loot"),
    U.IsMsg("Aldric hat Brann in einem Duell besiegt", { "DUEL_WINNER_KNOCKOUT" }),
    U.IsMsg(link .. "을 획득했습니다.", { "KO_TEST" }),
    U.IsMsg("You receive loot: " .. link .. ".", { "NO_SUCH_GLOBAL" }, "^You receive loot"),
    U.IsMsg(nil, { "LOOT_ITEM_SELF" }, "^You"),
  }
  local made
  local kMade = T.Made
  T.Made = function(item, q, prof, n) made = item .. "x" .. tostring(n) end
  T.OnLoot("Ihr stellt her: " .. link .. "x2.")
  T.Made = kMade
  for k, v in pairs(keep) do _G[k] = v end
  U.ResetMsgFormats()
  local got = {}
  for i = 1, 6 do got[i] = tostring(r[i]) end
  check(table.concat(got, ",") == "true,false,true,true,true,false" and made == "Leinenstoffx2",
    "game messages are known in any language from the game's own formats: " .. table.concat(got, ",") .. " made=" .. tostring(made))
end

-- Duels and auction sales are read in any language, the duel's names in the format's own order.
do
  local U, L = ns.U, ns.Sources.Life
  local keep = { DUEL_WINNER_KNOCKOUT, DUEL_WINNER_RETREAT, ERR_AUCTION_SOLD_S }
  DUEL_WINNER_KNOCKOUT = "%2$s wurde von %1$s in einem Duell besiegt."
  DUEL_WINNER_RETREAT = "%2$s ist vor %1$s aus einem Duell geflohen."
  ERR_AUCTION_SOLD_S = "Für Eure Auktion von %s wurde ein Käufer gefunden."
  U.ResetMsgFormats()
  local me = UnitName("player")
  local duels, kDuel = {}, L.Duel
  L.Duel = function(won) duels[#duels + 1] = tostring(won) end
  L.OnSystem("Brann wurde von " .. me .. " in einem Duell besiegt.")
  L.OnSystem(me .. " ist vor Brann aus einem Duell geflohen.")
  L.OnSystem("Brann wurde von Mira in einem Duell besiegt.")
  L.Duel = kDuel
  local d = ns.char.life
  local before = d and d.money and d.money.auctions or 0
  L.OnSystem("Für Eure Auktion von Leinenstoff wurde ein Käufer gefunden.")
  local after = d and d.money and d.money.auctions or 0
  if d and d.money then d.money.auctions = before end
  local args = U.MatchMsg("Brann wurde von Aldric in einem Duell besiegt.", { "DUEL_WINNER_KNOCKOUT" })
  DUEL_WINNER_KNOCKOUT, DUEL_WINNER_RETREAT, ERR_AUCTION_SOLD_S = keep[1], keep[2], keep[3]
  U.ResetMsgFormats()
  check(table.concat(duels, ",") == "true,false" and after == before + 1 and args and args[1] == "Aldric" and args[2] == "Brann",
    "duels and auction sales are read in any language: " .. table.concat(duels, ",") .. " sales+" .. tostring(after - before)
      .. " winner=" .. tostring(args and args[1]))
end

-- Reputation and skill-ups are read in any language: a German standing ("Wohlwollend") maps back to Honored, and the
-- arguments come in the format's own order.
do
  local U = ns.U
  local keep = { FACTION_STANDING_CHANGED, FACTION_STANDING_LABEL6, SKILL_RANK_UP }
  FACTION_STANDING_CHANGED = "Euer Ruf bei %2$s ist jetzt %1$s."
  FACTION_STANDING_LABEL6 = "Wohlwollend"
  SKILL_RANK_UP = "Eure Fertigkeit in %s hat sich auf %d erhöht."
  U.ResetMsgFormats()
  local kHon = ns.char.honours
  ns.char.honours = {}
  local kIn = IsInInstance
  IsInInstance = function() return false end
  -- Today's page may be full after the run (J.MAX_EVENTS): a fresh one for this test, put back after.
  local days = ns.char.journal and ns.char.journal.days or {}
  local kDay = days[ns.Mood.Day()]
  days[ns.Mood.Day()] = nil
  event("CHAT_MSG_COMBAT_FACTION_CHANGE", "Euer Ruf bei Sturmwind ist jetzt Wohlwollend.")
  event("CHAT_MSG_SKILL", "Eure Fertigkeit in Kräuterkunde hat sich auf 125 erhöht.")
  IsInInstance = kIn
  local h = ns.char.honours[#ns.char.honours]
  local d = ns.char.journal and ns.char.journal.days[ns.Mood.Day()]
  local stand, skill
  for _, e in ipairs(d and d.ev or {}) do
    if e.k == "standing" and e.faction == "Sturmwind" then stand = e.word end
    if e.k == "skill" and e.name == "Kräuterkunde" then skill = e.rank end
  end
  ns.char.honours = kHon
  days[ns.Mood.Day()] = kDay
  FACTION_STANDING_CHANGED, FACTION_STANDING_LABEL6, SKILL_RANK_UP = keep[1], keep[2], keep[3]
  U.ResetMsgFormats()
  check(h and h.standing == "Honored" and h.faction == "Sturmwind" and stand == "honoured" and skill == 125,
    "reputation and skill-ups are read in any language: " .. tostring(h and h.standing) .. "/" .. tostring(h and h.faction)
      .. " journal " .. tostring(stand) .. " skill " .. tostring(skill))
end

-- Things received are known in any language: a German rare drop reaches the journal; and no handler is left reading
-- "You receive" in English only (a check over the addon's files).
do
  local U = ns.U
  local keep = { LOOT_ITEM_SELF, LOOT_ITEM_PUSHED_SELF }
  LOOT_ITEM_SELF, LOOT_ITEM_PUSHED_SELF = "Ihr bekommt Beute: %s.", "Ihr erhaltet Gegenstand: %s."
  U.ResetMsgFormats()
  local days = ns.char.journal and ns.char.journal.days or {}
  local kDay = days[ns.Mood.Day()]
  days[ns.Mood.Day()] = nil
  event("CHAT_MSG_LOOT", "Ihr bekommt Beute: |cff0070dd|Hitem:2100::::::::1:::::::|h[Precisely Calibrated Boomstick]|h|r.")
  event("CHAT_MSG_LOOT", "Ihr erhaltet Gegenstand: |cffa335ee|Hitem:2099::::::::1:::::::|h[Dwarven Hand Cannon]|h|r.")
  local d = ns.char.journal and ns.char.journal.days[ns.Mood.Day()]
  local got = {}
  for _, e in ipairs(d and d.ev or {}) do if e.k == "loot" then got[#got + 1] = e.item end end
  days[ns.Mood.Day()] = kDay
  LOOT_ITEM_SELF, LOOT_ITEM_PUSHED_SELF = keep[1], keep[2]
  U.ResetMsgFormats()
  -- Every Lua file of the addon: a game message read by English words alone ("^You ...", "^Your ...") must go through
  -- U.IsMsg or U.MatchMsg first. Emotes are the known exception (the README's Language section says so).
  local EMOTE_OK = { 'msg:find("^You ") or (type(sender)', 'or msg:find("^You ") then return end', 'msg:match("^You (%a+)")',
    'byMe or msg:find("^You ")', 'not msg:find("^You ") then return end' }
  local english = {}
  local list = io.popen("ls AutoTRP/*.lua AutoTRP/Sources/*.lua AutoTRP/Data/*.lua 2>/dev/null")
  local files = list and list:read("*a") or ""
  if list then list:close() end
  local scanned = 0
  for f in files:gmatch("[^\n]+") do
    local h = io.open(f)
    local src = h and h:read("*a") or ""
    if h then h:close(); scanned = scanned + 1 end
    for line in src:gmatch("[^\n]+") do
      if line:find('[fm][ia][nt][dc]h?%("%^Your? ') and not line:find("U%.IsMsg") and not line:find("else") then
        local ok = false
        for _, e in ipairs(EMOTE_OK) do if line:find(e, 1, true) then ok = true end end
        if not ok then english[#english + 1] = f .. ": " .. line:gsub("^%s+", "") end
      end
    end
  end
  if scanned < 30 then english[#english + 1] = "only " .. scanned .. " files scanned" end
  check(table.concat(got, ",") == "Precisely Calibrated Boomstick,Dwarven Hand Cannon" and #english == 0,
    "things received are known in any language, and no handler reads them in English only: " .. table.concat(got, ",") .. " | " .. table.concat(english, " | "))
end

-- Your own emotes are counted in any language (sent by you), others' emotes at you are not.
do
  local s = ns.char.self
  local before = s and s.n and s.n.emotes or 0
  local me = UnitName("player")
  event("CHAT_MSG_TEXT_EMOTE", "Ihr winkt.", me)
  event("CHAT_MSG_TEXT_EMOTE", "Brann winkt Euch zu.", "Brann")
  event("CHAT_MSG_TEXT_EMOTE", "You wave.", me)
  local after = ns.char.self.n.emotes
  ns.char.self.n.emotes = before
  check(after == before + 2, "your own emotes are counted in any language, others' aren't: +" .. tostring(after - before))
end

-- The game's real message formats on seven clients (Classic Era GlobalStrings, copied as text from
-- Ketho/BlizzardInterfaceResources): each, filled in as the client shows it (arguments in, grammar codes
-- resolved), is read back by U.MatchMsg with its arguments in order.
do
  local U = ns.U
  local FORMATS = {
    enUS = { LOOT_ITEM_SELF = "You receive loot: %s.", LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d.", LOOT_ITEM_PUSHED_SELF = "You receive item: %s.", LOOT_ITEM_CREATED_SELF = "You create: %s.", LOOT_ITEM_CREATED_SELF_MULTIPLE = "You create: %sx%d.", DUEL_WINNER_KNOCKOUT = "%1$s has defeated %2$s in a duel", DUEL_WINNER_RETREAT = "%2$s has fled from %1$s in a duel", ERR_AUCTION_SOLD_S = "Your auction of %s sold.", FACTION_STANDING_CHANGED = "You are now %s with %s.", FACTION_STANDING_INCREASED = "Your %s reputation has increased by %d.", FACTION_STANDING_DECREASED = "Your %s reputation has decreased by %d.", SKILL_RANK_UP = "Your skill in %s has increased to %d.", ERR_QUEST_FAILED_S = "%s failed.", ERR_LEARN_RECIPE_S = "You have learned how to create a new item: %s.", ERR_LEARN_SPELL_S = "You have learned a new spell: %s." },
    deDE = { LOOT_ITEM_SELF = "Ihr erhaltet Beute: %s.", LOOT_ITEM_SELF_MULTIPLE = "Ihr erhaltet Beute: %sx%d.", LOOT_ITEM_PUSHED_SELF = "Ihr bekommt einen Gegenstand: %s.", LOOT_ITEM_CREATED_SELF = "Ihr stellt her: %s.", LOOT_ITEM_CREATED_SELF_MULTIPLE = "Ihr stellt her: %sx%d.", DUEL_WINNER_KNOCKOUT = "%1$s hat %2$s in einem Duell besiegt.", DUEL_WINNER_RETREAT = "%2$s ist vor %1$s aus einem Duell geflüchtet.", ERR_AUCTION_SOLD_S = "Versteigerung: %1$s wurde verkauft.", FACTION_STANDING_CHANGED = "Die Fraktion %2$s ist Euch gegenüber jetzt '%1$s' eingestellt.", FACTION_STANDING_INCREASED = "Euer Ruf mit der Fraktion '%s' hat sich um %d verbessert.", FACTION_STANDING_DECREASED = "Euer Ruf mit der Fraktion '%s' hat sich um %d verschlechtert.", SKILL_RANK_UP = "Eure Fertigkeit '%1$s' hat sich auf %2$d erhöht.", ERR_QUEST_FAILED_S = "%s fehlgeschlagen.", ERR_LEARN_RECIPE_S = "Ihr habt gelernt, einen neuen Gegenstand herzustellen: %s.", ERR_LEARN_SPELL_S = "Ihr habt einen neuen Zauber erlernt: %s." },
    frFR = { LOOT_ITEM_SELF = "Vous recevez le butin : %s.", LOOT_ITEM_SELF_MULTIPLE = "Vous recevez le butin : %sx%d.", LOOT_ITEM_PUSHED_SELF = "Vous recevez l'objet : %s.", LOOT_ITEM_CREATED_SELF = "Vous créez : %s.", LOOT_ITEM_CREATED_SELF_MULTIPLE = "Vous créez : %sx%d.", DUEL_WINNER_KNOCKOUT = "%1$s a triomphé de %2$s lors d'un duel", DUEL_WINNER_RETREAT = "%2$s s'enfuit de son duel contre %1$s", ERR_AUCTION_SOLD_S = "Vente de votre %s réussie", FACTION_STANDING_CHANGED = "Vous êtes maintenant %s auprès |2 %s.", FACTION_STANDING_INCREASED = "Votre réputation auprès |2 %s a augmenté de %d points.", FACTION_STANDING_DECREASED = "Votre réputation auprès |2 %s a baissé de %d points.", SKILL_RANK_UP = "Votre compétence en %s est maintenant de %d.", ERR_QUEST_FAILED_S = "%s : échec.", ERR_LEARN_RECIPE_S = "Vous avez appris comment créer un nouvel objet : %s.", ERR_LEARN_SPELL_S = "Vous avez appris un nouveau sort : %s." },
    esES = { LOOT_ITEM_SELF = "Recibes botín: %s.", LOOT_ITEM_SELF_MULTIPLE = "Recibes el botín: %sx%d.", LOOT_ITEM_PUSHED_SELF = "Recibes: %s.", LOOT_ITEM_CREATED_SELF = "Creas: %s.", LOOT_ITEM_CREATED_SELF_MULTIPLE = "Creas: %sx%d", DUEL_WINNER_KNOCKOUT = "%1$s ha vencido a %2$s en un duelo", DUEL_WINNER_RETREAT = "%2$s ha escapado de %1$s en un duelo", ERR_AUCTION_SOLD_S = "Tu %s se ha vendido.", FACTION_STANDING_CHANGED = "Ahora eres %s con %s.", FACTION_STANDING_INCREASED = "Tu reputación con %s ha aumentado. (+%d)", FACTION_STANDING_DECREASED = "Tu reputación con %s ha disminuido. (-%d)", SKILL_RANK_UP = "Tu habilidad %s ha aumentado a %d.", ERR_QUEST_FAILED_S = "%s fracasada", ERR_LEARN_RECIPE_S = "Has aprendido a hacer un nuevo objeto: %s.", ERR_LEARN_SPELL_S = "Has aprendido un nuevo hechizo: %s." },
    ruRU = { LOOT_ITEM_SELF = "Ваша добыча: %s.", LOOT_ITEM_SELF_MULTIPLE = "Ваша добыча: %sx%d.", LOOT_ITEM_PUSHED_SELF = "Вы получаете предмет: %s.", LOOT_ITEM_CREATED_SELF = "Вы создаете: %s.", LOOT_ITEM_CREATED_SELF_MULTIPLE = "Вы создаете: %sx%d.", DUEL_WINNER_KNOCKOUT = "%1$s побеждает в поединке с |3-4(%2$s).", DUEL_WINNER_RETREAT = "%2$s сбегает от поединка с |3-4(%1$s).", ERR_AUCTION_SOLD_S = "На ваш товар \"%s\" нашелся покупатель.", FACTION_STANDING_CHANGED = "|3-6(%2$s) |3-6(%1$s).", FACTION_STANDING_INCREASED = "Отношение |3-7(%s) к вам улучшилось на %d.", FACTION_STANDING_DECREASED = "Отношение |3-7(%s) к вам ухудшилось на %d.", SKILL_RANK_UP = "|3-6(%s) повышается до %d.", ERR_QUEST_FAILED_S = "Задание \"%s\" провалено.", ERR_LEARN_RECIPE_S = "Вы научились создавать новый предмет: %s.", ERR_LEARN_SPELL_S = "Вы выучили новое заклинание: \"%s\"." },
    koKR = { LOOT_ITEM_SELF = "아이템을 획득했습니다: %s", LOOT_ITEM_SELF_MULTIPLE = "아이템을 획득했습니다: %sx%d", LOOT_ITEM_PUSHED_SELF = "아이템을 획득했습니다: %s", LOOT_ITEM_CREATED_SELF = "%s|1을;를; 만들었습니다.", LOOT_ITEM_CREATED_SELF_MULTIPLE = "%s|1을;를; %d개 만들었습니다.", DUEL_WINNER_KNOCKOUT = "%1$s|1이;가; %2$s|1과;와;의 결투에서 승리했습니다.", DUEL_WINNER_RETREAT = "%2$s|1이;가; 결투 중에 %1$s에게서 도망쳤습니다.", ERR_AUCTION_SOLD_S = "경매에 올린 %s|1이;가; 판매되었습니다.", FACTION_STANDING_CHANGED = "%2$s에 대해 %1$s 평판이 되었습니다.", FACTION_STANDING_INCREASED = "%s에 대한 평판이 %d만큼 상승했습니다.", FACTION_STANDING_DECREASED = "%s에 대한 평판이 %d만큼 하락했습니다.", SKILL_RANK_UP = "기술이 향상되었습니다: %s (%d)", ERR_QUEST_FAILED_S = "%s 퀘스트를 완수하지 못했습니다.", ERR_LEARN_RECIPE_S = "새로운 제조 방법을 익혔습니다: %s", ERR_LEARN_SPELL_S = "새로운 주문을 익혔습니다: %s" },
    zhCN = { LOOT_ITEM_SELF = "你获得了物品：%s。", LOOT_ITEM_SELF_MULTIPLE = "你得到了物品：%sx%d。", LOOT_ITEM_PUSHED_SELF = "你获得了物品：%s。", LOOT_ITEM_CREATED_SELF = "你制造了：%s。", LOOT_ITEM_CREATED_SELF_MULTIPLE = "你制造了：%sx%d。", DUEL_WINNER_KNOCKOUT = "%1$s在决斗中战胜了%2$s", DUEL_WINNER_RETREAT = "%2$s在决斗中输给了%1$s", ERR_AUCTION_SOLD_S = "你拍卖的%s已经售出。", FACTION_STANDING_CHANGED = "你在%2$s中的声望达到了%1$s。", FACTION_STANDING_INCREASED = "你在%s中的声望值提高了%d点。", FACTION_STANDING_DECREASED = "你在%s中的声望值降低了%d点。", SKILL_RANK_UP = "你的%s技能提高到了%d。", ERR_QUEST_FAILED_S = "%s失败。", ERR_LEARN_RECIPE_S = "你已经学会了制作新物品：%s", ERR_LEARN_SPELL_S = "你学会新的法术：%s" },
  }
  local function render(fmt, args)
    local n = 0
    local s = fmt:gsub("%%(%d?)%$?([sd])", function(i, k) n = n + 1; return tostring(args[tonumber(i) or n]) end)
    s = s:gsub("|3%-%d+%((.-)%)", "%1"):gsub("|1([^;]*);([^;]*);", "%1"):gsub("|4([^;]*);", function(f) return f:match("([^:]*)$") end)
      :gsub("|2 ", "de ")
    return s
  end
  local keep, bad, n = {}, {}, 0
  for _, list in pairs(FORMATS) do for name in pairs(list) do keep[name] = _G[name] end end
  for loc, list in pairs(FORMATS) do
    for name, fmt in pairs(list) do _G[name] = fmt end
    U.ResetMsgFormats()
    for name, fmt in pairs(list) do
      local count = 0
      for _ in fmt:gmatch("%%%d?%$?[sd]") do count = count + 1 end
      local args, k = {}, 0
      for i, kind in fmt:gmatch("%%(%d?)%$?([sd])") do k = k + 1; args[tonumber(i) or k] = kind == "d" and 42 or ("Arg" .. (tonumber(i) or k)) end
      local msg = render(fmt, args)
      local got = U.MatchMsg(msg, { name })
      local good = got ~= nil
      for i = 1, count do if not got or tostring(got[i]) ~= tostring(args[i]) then good = false end end
      n = n + 1
      if not good then bad[#bad + 1] = loc .. " " .. name .. ": " .. msg end
    end
  end
  for name, v in pairs(keep) do _G[name] = v end
  U.ResetMsgFormats()
  check(n >= 100 and #bad == 0, "the game's real message formats on seven clients are read back (" .. n .. "): " .. table.concat(bad, " | "))
end

-- A failed job is known in any language (deDE's real ERR_QUEST_FAILED_S).
do
  local U = ns.U
  local keep = ERR_QUEST_FAILED_S
  ERR_QUEST_FAILED_S = "%s fehlgeschlagen."
  U.ResetMsgFormats()
  local title = ns.Sources.Work.FailedTitle("Die Mine von Fargodeep fehlgeschlagen.")
  ERR_QUEST_FAILED_S = keep
  U.ResetMsgFormats()
  check(title == "Die Mine von Fargodeep", "a failed job is known in any language: " .. tostring(title))
end

-- Coin looted, with the game's real money formats on seven clients (Classic Era GlobalStrings, copied as text):
-- "You loot 2 Gold, 3 Silver, 15 Copper" in each, ruRU's plural forms both ways, reads as 20315 copper.
do
  local L = ns.Sources.Life
  local MONEY = {
    { "enUS", "%d Gold", "%d Silver", "%d Copper", "You loot %s" },
    { "deDE", "%d Gold", "%d Silber", "%d Kupfer", "Ihr plündert %s" },
    { "frFR", "%d Or", "%d Argent", "%d Cuivre", "Vous ramassez %s" },
    { "esES", "%d Oro", "%d Plata", "%d Cobre", "Despojas %s" },
    { "ruRU", "%d |4золотая:золотые:золотых;", "%d |4серебряная:серебряные:серебряных;", "%d |4медная монета:медные монеты:медных монет;", "Ваша добыча: %s." },
    { "koKR", "%d 골드", "%d 실버", "%d 코퍼", "아이템을 획득했습니다: %s" },
    { "zhCN", "%d金币", "%d银币", "%d铜币", "你拾取了%s" },
  }
  local keep = { GOLD_AMOUNT, SILVER_AMOUNT, COPPER_AMOUNT }
  local bad, n = {}, 0
  for _, m in ipairs(MONEY) do
    for _, which in ipairs({ "first", "last" }) do
      local function amount(fmt, v)
        return (fmt:gsub("%%d", tostring(v)):gsub("|4([^;]*);", function(f)
          return which == "first" and f:match("^([^:]*)") or f:match("([^:]*)$")
        end))
      end
      GOLD_AMOUNT, SILVER_AMOUNT, COPPER_AMOUNT = m[2], m[3], m[4]
      local coins = amount(m[2], 2) .. ", " .. amount(m[3], 3) .. ", " .. amount(m[4], 15)
      local msg = m[5]:gsub("%%s", coins)
      n = n + 1
      local got = L.ParseMoney(msg)
      if got ~= 20315 then bad[#bad + 1] = m[1] .. " (" .. which .. "): " .. msg .. " -> " .. tostring(got) end
    end
  end
  GOLD_AMOUNT, SILVER_AMOUNT, COPPER_AMOUNT = keep[1], keep[2], keep[3]
  check(n == 14 and #bad == 0, "coin looted reads right with the real money formats on seven clients: " .. table.concat(bad, " | "))
end

-- Classic Era's namespaced calls are used where the old globals are gone: a contested zone from C_PvP.GetZonePVPInfo.
do
  local kG, kC = GetZonePVPInfo, C_PvP
  GetZonePVPInfo, C_PvP = nil, { GetZonePVPInfo = function() return "contested" end }
  local snap = ns.World.Snapshot()
  GetZonePVPInfo, C_PvP = kG, kC
  check(snap and snap.pvpZone == "contested", "the zone's PvP state comes from C_PvP where the old global is gone: " .. tostring(snap and snap.pvpZone))
end

-- A spell learned is noticed on Classic Era, whose event is LEARNED_SPELL_IN_SKILL_LINE (LEARNED_SPELL_IN_TAB is gone).
do
  local got, kL = {}, ns.Mood.Learned
  ns.Mood.Learned = function(id) got[#got + 1] = id end
  event("LEARNED_SPELL_IN_SKILL_LINE", 133, 3, false)
  ns.Mood.Learned = kL
  check(got[1] == 133, "a spell learned is noticed on Classic Era's event: " .. tostring(got[1]))
end

-- The combat log is read through C_CombatLog where the old global is gone (Classic Era's API lists only that).
do
  local K = ns.Sources.Kin
  local d = K.Store()
  local kRace, kFoes, kG, kC = UnitRace, d.foes, CombatLogGetCurrentEventInfo, C_CombatLog
  UnitRace = function() return "Human", "Human" end
  K.ResetFoes(); d.foes = {}
  local me = UnitGUID("player")
  CombatLogGetCurrentEventInfo = nil
  C_CombatLog = { GetCurrentEventInfo = function() return NOW, "PARTY_KILL", false, me, "Me", 0, 0, "Creature-0-1-0-1-6-09", "Defias Pillager", 0, 0 end }
  event("COMBAT_LOG_EVENT_UNFILTERED")
  local n = (d.foes.defias or {}).n
  CombatLogGetCurrentEventInfo, C_CombatLog = kG, kC
  K.ResetFoes()
  UnitRace, d.foes = kRace, kFoes
  local direct = {}
  local list = io.popen("ls AutoTRP/*.lua AutoTRP/Sources/*.lua 2>/dev/null")
  for f in (list and list:read("*a") or ""):gmatch("[^\n]+") do
    local h = io.open(f)
    local src = h and h:read("*a") or ""
    if h then h:close() end
    if not f:find("Core%.lua$") and src:find("CombatLogGetCurrentEventInfo", 1, true) then direct[#direct + 1] = f end
  end
  if list then list:close() end
  check(n == 1 and #direct == 0, "the combat log is read through C_CombatLog where the old global is gone, and only through U.CombatLogFn: "
    .. tostring(n) .. " " .. table.concat(direct, ", "))
end

-- A spell known is asked of C_SpellBook where the old globals are gone (Classic Era's API lists only that).
do
  local G = ns.Sources.Goals
  local keep = { IsPlayerSpell, IsSpellKnown, C_SpellBook, UnitClass }
  local known = { [697] = true }
  IsPlayerSpell, IsSpellKnown = nil, nil
  C_SpellBook = { IsSpellKnown = function(id) return known[id] == true end }
  local function goal() local g = G.ClassQuest({ level = 25, class = "WARLOCK" }); return g and g.key end
  local a = goal()
  known[712] = true
  local b = goal()
  IsPlayerSpell, IsSpellKnown, C_SpellBook = keep[1], keep[2], keep[3]
  check(a == "succubus" and b ~= "succubus", "a spell known is asked of C_SpellBook where the old globals are gone: "
    .. tostring(a) .. "/" .. tostring(b))
end

-- Classic Era's quest calls: titles by ID from C_QuestLog.GetQuestInfo, completed quests from GetQuestsCompleted();
-- the backfill of name-earning jobs works with only those.
do
  local D = ns.Sources.Deeds
  local kQL, kDone, kDeeds = C_QuestLog, GetQuestsCompleted, ns.char.deeds
  local titles = { [88] = "Princess Must Die!", [5] = "Kill Some Boars" }
  C_QuestLog = { GetQuestInfo = function(id) return titles[id] end }
  GetQuestsCompleted = function() return { [88] = true, [5] = true } end
  ns.char.deeds = nil
  local added = D.Backfill()
  local d = ns.char.deeds
  local got = d and d.quests and d.quests["Princess Must Die!"]
  local title = ns.U.QuestTitle(5)
  C_QuestLog, GetQuestsCompleted, ns.char.deeds = kQL, kDone, kDeeds
  check(added == 1 and got and got.before and title == "Kill Some Boars",
    "Classic Era's quest calls give titles by ID and the jobs done before: " .. tostring(added) .. " " .. tostring(title))
end

-- Every event the addon registers exists in Classic Era (tests/classic_era_events.txt: Classic Era's event names,
-- from Ketho/BlizzardInterfaceResources). A registration under pcall never errors, so a renamed event just goes
-- quiet (LEARNED_SPELL_IN_TAB, #245); this catches the next one. Old names kept beside their new ones are allowed.
do
  local LEGACY = { LEARNED_SPELL_IN_TAB = "LEARNED_SPELL_IN_SKILL_LINE" }
  local known, n = {}, 0
  local h = io.open("tests/classic_era_events.txt")
  for line in (h and h:read("*a") or ""):gmatch("[^\n]+") do known[line] = true; n = n + 1 end
  if h then h:close() end
  local list = io.popen("ls AutoTRP/*.lua AutoTRP/Sources/*.lua 2>/dev/null")
  local missing, seen = {}, 0
  for f in (list and list:read("*a") or ""):gmatch("[^\n]+") do
    local fh = io.open(f)
    local src = fh and fh:read("*a") or ""
    if fh then fh:close() end
    local function look(e)
      seen = seen + 1
      if not known[e] and not (LEGACY[e] and known[LEGACY[e]]) then missing[#missing + 1] = f .. ": " .. e end
    end
    for e in src:gmatch('ns%.On%("([A-Z][A-Z0-9_]+)"') do look(e) end
    for e in src:gmatch('ns%.OnUnit%("([A-Z][A-Z0-9_]+)"') do look(e) end
    for e in src:gmatch('RegisterU?n?i?t?Event%("([A-Z][A-Z0-9_]+)"') do look(e) end
    -- Lists registered in a loop: for _, e in ipairs({ ... }) and the UI's FAST_EVENTS/STORY_EVENTS.
    for body in src:gmatch("for _, e in ipairs%(%{(.-)%}%)") do for e in body:gmatch('"([A-Z][A-Z0-9_]+)"') do look(e) end end
    for body in src:gmatch("_EVENTS = %{(.-)\n%}") do for e in body:gmatch('"([A-Z][A-Z0-9_]+)"') do look(e) end end
  end
  if list then list:close() end
  check(n > 1000 and seen > 100 and #missing == 0, "every event the addon registers exists in Classic Era (" .. seen .. " checked): "
    .. table.concat(missing, ", "))
end

-- Talent points on Classic Era, which has no GetTalentTabInfo: read as its own talent window does, through
-- C_SpecializationInfo.GetSpecializationInfo (_, name, _, icon, _, _, points).
do
  local St = ns.Sources.Style
  local kInfo, kNum, kCSI = GetTalentTabInfo, GetNumTalentTabs, C_SpecializationInfo
  local trees = { { "Discipline", 5 }, { "Holy", 31 }, { "Shadow", 0 } }
  GetTalentTabInfo = nil
  GetNumTalentTabs = function() return 3 end
  local asked
  C_SpecializationInfo = {
    GetActiveSpecGroup = function() return 1 end,
    GetSpecializationInfo = function(i, inspect, pet, _, _, group) asked = group; local t = trees[i]; return i, t[1], "", 135940, 0, 0, t[2] end,
  }
  local spec = St.Spec()
  GetTalentTabInfo, GetNumTalentTabs, C_SpecializationInfo = kInfo, kNum, kCSI
  check(spec and spec.name == "Holy" and spec.points == 31 and spec.split == "5/31/0" and asked == 1,
    "talent points are read through C_SpecializationInfo where GetTalentTabInfo is gone: "
      .. tostring(spec and spec.name) .. " " .. tostring(spec and spec.split))
end

do -- "Used to" takes the bare verb, whatever its ending.
  local C = ns.Compose
  local cases = {
    ["distrusts the elves"] = "Used to distrust the elves", ["pities them"] = "Used to pity them",
    ["is loyal to them"] = "Used to be loyal to them", ["has no love for them"] = "Used to have no love for them",
    ["watches the elves"] = "Used to watch the elves", ["wishes them well"] = "Used to wish them well",
    ["goes along with them"] = "Used to go along with them", ["fixes on them"] = "Used to fix on them",
    ["does well by them"] = "Used to do well by them", ["raises a toast to them"] = "Used to raise a toast to them",
    ["obeys them"] = "Used to obey them", ["keeps faith in them"] = "Used to keep faith in them",
  }
  for phrase, want in pairs(cases) do check(C.UsedTo(phrase) == want, "UsedTo: " .. phrase .. " -> " .. tostring(C.UsedTo(phrase))) end
  check(C.UsedTo("would defy them") == nil, "UsedTo: would stays out")
  for k, v in pairs(ns.Words.STANCES) do
    local u = C.UsedTo((v:gsub("{t}", "them")))
    check(u == nil or not u:find("^Used to %a+s ") or u:find("^Used to %a+ss ") ~= nil, "UsedTo stance " .. k .. ": " .. tostring(u))
  end
end

do -- "a" or "an" goes by the sound: Unholy, Unicorn, hour, one-handed, Uther's, a colour code or a quote.
  local U = ns.U
  local cases = {
    { "Apple", "an Apple" }, { "Bear", "a Bear" }, { "Unholy Avenger", "an Unholy Avenger" },
    { "Unicorn Horn", "a Unicorn Horn" }, { "Uther's Tribute", "a Uther's Tribute" }, { "useful thing", "a useful thing" },
    { "Unidentified Ore", "an Unidentified Ore" }, { "hour", "an hour" }, { "Honorable Medal", "an Honorable Medal" },
    { "one-handed sword", "a one-handed sword" }, { "Onyx Ring", "an Onyx Ring" }, { "Ewe", "a Ewe" },
    { "Hearthstone", "a Hearthstone" }, { "|cff1eff00Emerald Ring|r", "an |cff1eff00Emerald Ring|r" },
    { "\"Eye of the Beast\"", "an \"Eye of the Beast\"" }, { "Universal Remote", "a Universal Remote" }, { "8-slot bag", "an 8-slot bag" },
    { "one's own", "a one's own" }, { "ones", "a ones" }, { "Urok Doomhowl", "an Urok Doomhowl" }, { "Onyxia", "an Onyxia" },
    { "RPG Dialogue addon", "an RPG Dialogue addon" }, { "NPC", "an NPC" }, { "GM", "a GM" }, { "UI", "a UI" }, { "OOC note", "an OOC note" },
    { "UNHURRIED pace", "an UNHURRIED pace" },
  }
  local bad = {}
  for _, c in ipairs(cases) do local got = U.Article(c[1]); if got ~= c[2] then bad[#bad + 1] = c[1] .. " -> " .. got end end
  check(#bad == 0, "a or an by the sound: " .. table.concat(bad, " | "))
  check(U.Article(nil) == nil and U.An(nil) == "a", "a or an: no word, no harm")
  -- No file keeps its own vowel-only rule.
  local own = {}
  for _, f in ipairs({ "Compose.lua", "Journal.lua", "Runs.lua", "Keepsakes.lua", "Sources/Trade.lua", "Sources/Calling.lua" }) do
    local fh = io.open("AutoTRP/" .. f); local src = fh and fh:read("*a") or ""; if fh then fh:close() end
    if src:find('and "an " or "a "', 1, true) then own[#own + 1] = f end
  end
  check(#own == 0, "a or an is decided in one place: " .. table.concat(own, ", "))
end

do -- A stance agrees with its topic: "thinks humans are wrong", "feels the Forsaken were abandoned".
  local C, W = ns.Compose, ns.Words
  local cases = {
    { W.STANCES.wrong, "humans", "thinks humans are wrong" }, { W.STANCES.wrong, "the Alliance", "thinks the Alliance is wrong" },
    { W.STANCES.abandoned, "the Forsaken", "feels the Forsaken were abandoned" },
    { W.STANCES.abandoned_its_own, "the night elves", "feels the night elves abandoned their own" },
    { W.STANCES.abandoned_its_own, "the Horde", "feels the Horde abandoned its own" },
    { W.STANCES.dead, "the undead", "thinks the undead are dead and buried" }, { W.STANCES.lost, "Stromgarde", "thinks Stromgarde is lost" },
    { W.STANCES.mistaken, "the Defias", "thinks the Defias was a mistake" }, { W.STANCES.trust, "druids", "trusts druids" },
    { W.STANCES.necessary, "demons", "thinks demons are a necessary evil" }, { W.STANCES.wrong, "magic", "thinks magic is wrong" },
    { "until {t} is settled", "the axes of Ashenvale", "until the axes of Ashenvale are settled" },
    { "until {t} is settled", "the gold of Elwynn's mines", "until the gold of Elwynn's mines is settled" },
    { "until {t} is settled", "Arugal's children", "until Arugal's children are settled" },
    { "until {t} is settled", "the eye on the docks", "until the eye on the docks is settled" },
    { W.STANCES.lost, "the war in Ashenvale", "thinks the war in Ashenvale is lost" },
    { "until {t} is settled", "the hills above Jintha'Alor", "until the hills above Jintha'Alor are settled" },
    { "until {t} is settled", "the few at the top", "until the few at the top are settled" },
    { "until {t} is settled", "two at the same fire", "until two at the same fire are settled" },
    { "until {t} is settled", "the Kolkar and the water", "until the Kolkar and the water are settled" },
    { "until {t} is settled", "the one who stayed a bear", "until the one who stayed a bear is settled" },
    { "until {t} is settled", "the orc who chose frost", "until the orc who chose frost is settled" },
  }
  local bad = {}
  for _, c in ipairs(cases) do local got = C.Stance(c[1], c[2]); if got ~= c[3] then bad[#bad + 1] = got end end
  check(#bad == 0, "a stance's verb agrees with its topic: " .. table.concat(bad, " | "))
  check(C.UsedTo(C.Stance(W.STANCES.wrong, "orcs")) == "Used to think orcs are wrong", "...and keeps agreeing after 'Used to'")
  local bad2 = {}
  for _, l in ipairs(W.SAY.unfinished) do
    local out = C.Stance(l, "the missing shipments")
    if out:find("shipments is") then bad2[#bad2 + 1] = out end
    if not C.Stance(l, "the lost letter"):find("lost letter", 1, true) then bad2[#bad2 + 1] = l end
  end
  check(#bad2 == 0, "a story still unfolding agrees with its title: " .. table.concat(bad2, " | "))
end

do -- A craft named in another game language isn't written into English prose ("30 alchemie", "busy at kochkunst").
  local T, U = ns.Sources.Trade, ns.U
  local st = T.Stats({ knownTotal = 40, known = { { prof = "Alchemie", n = 30 }, { prof = "Kochkunst", n = 10 } },
    finest = { name = "Mächtiger Trank", q = 3, prof = "Alchemie" } })
  check(st.recipes == "40" and not st.finest:lower():find("alchemie", 1, true), "recipes and finest work leave a foreign craft unnamed: "
    .. tostring(st.recipes) .. " / " .. tostring(st.finest))
  local en = T.Stats({ knownTotal = 40, known = { { prof = "Alchemy", n = 30 }, { prof = "Cooking", n = 10 } } })
  check(en.recipes == "40: 30 alchemy, 10 cooking", "...and name an English one: " .. tostring(en.recipes))
  do
    local keepC = ns.cache.chronicle
    local keepP, keepB = ns.Compose.Persona, ns.Compose.Bosses
    ns.Compose.Persona, ns.Compose.Bosses = function() return nil end, function() return {} end
    ns.cache.chronicle = { professions = { { name = "Alchemie", rank = 150 } } }
    local hooks = table.concat(ns.Compose.Hooks(), " ")
    ns.cache.chronicle = { professions = { { name = "Alchemy", rank = 150 } } }
    local en = table.concat(ns.Compose.Hooks(), " ")
    ns.cache.chronicle, ns.Compose.Persona, ns.Compose.Bosses = keepC, keepP, keepB
    check(en:find("alchemy", 1, true), "...and keep an English one: " .. en)
    check(not hooks:lower():find("alchemie", 1, true), "the stories they have leave out a foreign craft: " .. hooks)
  end
  -- An enemy player's class and race are read by the game's own tokens, not its translated names.
  do
    local M = ns.Mood
    local keepR, keepF = UnitRace, UnitFactionGroup
    local keepE, keepT = UnitExists, UnitIsPlayer
    UnitRace = function(u) if u == "target" then return "Nachtelf", "NightElf" end return "Orc", "Orc" end
    UnitFactionGroup = function(u) if u == "target" then return "Alliance" end return "Horde" end
    UnitExists, UnitIsPlayer = function() return true end, function() return true end
    local why
    local keepPush = M.Push
    M.Push = function(feel, n, cause) if feel == "tense" then why = cause end return keepPush(feel, n, cause) end
    event("PLAYER_TARGET_CHANGED")
    M.Push = keepPush
    UnitRace, UnitFactionGroup, UnitExists, UnitIsPlayer = keepR, keepF, keepE, keepT
    check(why == nil or (not why:lower():find("nachtelf", 1, true) and why:find("night elf", 1, true)),
      "an enemy's race reads in English on any client: " .. tostring(why))
  end
  -- A skill the game names in another language stays out of the journal; an English one is kept.
  do
    -- (Today's page may be full after the run: a fresh one, put back after.)
    local jdays = ns.char.journal and ns.char.journal.days or {}
    local kDay = jdays[ns.Mood.Day()]
    jdays[ns.Mood.Day()] = nil
    event("CHAT_MSG_SKILL", "Your skill in Schwertkampf has increased to 50.")
    event("CHAT_MSG_SKILL", "Your skill in Swords has increased to 51.")
    local jt = (ns.Journal.Compose(ns.Mood.Day()) or {}).text or ""
    jdays[ns.Mood.Day()] = kDay
    check(not jt:lower():find("schwertkampf", 1, true) and jt:lower():find("swords", 1, true),
      "the journal's skills leave out a foreign skill name: " .. jt)
  end
  check(U.CraftName and U.CraftName("Alchemie") == nil and U.CraftName("alchemy") == "Alchemy" and U.CraftName("First Aid") == "First Aid",
    "a craft is named only in English")
end

do -- A guild rank is lowercased as prose says it, but an acronym or odd capitals are kept.
  local R = ns.Compose.RankWord
  check(R("Officer") == "officer" and R("Guild Master") == "guild master" and R("GM") == "GM" and R("PvP Lead") == "PvP Lead"
    and R("Raider") == "raider", "a guild rank reads right in prose")
end

do -- Every way of saying something in W.SAY is used by the code (a line nobody can reach is never checked in game).
  local src = {}
  for line in io.lines("AutoTRP/AutoTRP.toc") do
    if line:match("%.lua$") and not line:find("^Data") then
      local fh = io.open("AutoTRP/" .. line:gsub("\\", "/"))
      if fh then src[#src + 1] = fh:read("*a"); fh:close() end
    end
  end
  local all = table.concat(src, "\n")
  -- Keys made up as the code runs: "thread_" .. state, "when_" .. span, "mark_" .. a gathering kind.
  local DYNAMIC = { "^thread_", "^when_", "^mark_herbs$", "^mark_mining$", "^mark_skinning$" }
  local unused = {}
  for k in pairs(ns.Words.SAY) do
    local dyn = false
    for _, p in ipairs(DYNAMIC) do if k:find(p) then dyn = true end end
    if not dyn and not all:find('"' .. k .. '"', 1, true) and not all:find("SAY." .. k, 1, true) then unused[#unused + 1] = k end
  end
  table.sort(unused)
  check(#unused == 0, "every W.SAY wording is used by the code: " .. table.concat(unused, ", "))
end

do -- The journal's ways of saying a day, read across many days: the busiest day on record, written under 30 dates.
  local j = ns.char.journal
  local best, bestN
  for _, d in pairs(j and j.days or {}) do
    if type(d) == "table" and type(d.ev) == "table" and (not bestN or #d.ev > bestN) then best, bestN = d, #d.ev end
  end
  local function copy(t) if type(t) ~= "table" then return t end local o = {} for k, v in pairs(t) do o[k] = copy(v) end return o end
  local made, keys = 0, {}
  if best then
    for i = 1, 30 do
      local key = os.date("%Y-%m-%d", NOW - (400 + i) * 86400)
      keys[#keys + 1] = key
      j.days[key] = copy(best)
      local e = ns.Journal.Compose(key)
      if e and e.text then made = made + 1 end
    end
    for _, k in ipairs(keys) do j.days[k] = nil end
  end
  check(made >= 20, "the busiest journal day reads under 30 dates (" .. made .. " written, each scanned)")
end

do -- The same character's profile under 20 other seeds, so the scan reads the other ways each line is said.
  local C, keep = ns.Compose, ns.char.seedName
  local built, seen, distinct = 0, {}, 0
  for i = 1, 20 do
    ns.char.seedName = "Seed" .. i
    C.SourcesChanged(); C.Refresh()
    local ok, sheet = pcall(C.Sheet)
    if ok then
      built = built + 1
      local h = type(sheet) == "table" and tostring(sheet.history) or ""
      if not seen[h] then seen[h] = true; distinct = distinct + 1 end
    end
  end
  -- And with each pronoun set, since a verb's agreement only shows with the right one.
  local keepP = ns.TRP.CustomPronouns
  for _, pron in ipairs({ "she/her", "they/them", "he/him" }) do
    ns.TRP.CustomPronouns = function() return pron end
    for i = 1, 10 do
      ns.char.seedName = pron .. i
      C.SourcesChanged(); C.Refresh()
      pcall(C.Sheet)
    end
  end
  ns.TRP.CustomPronouns = keepP
  -- And as every class and every race, for the lines each has of its own.
  local kC, kR = UnitClass, UnitRace
  local classes = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
  local races = { { "Human", "Human" }, { "Dwarf", "Dwarf" }, { "Night Elf", "NightElf" }, { "Gnome", "Gnome" },
    { "Orc", "Orc" }, { "Undead", "Scourge" }, { "Tauren", "Tauren" }, { "Troll", "Troll" } }
  for i, cl in ipairs(classes) do
    for j, ra in ipairs(races) do
      do
        UnitClass = function(u) if u == "player" then return cl:sub(1, 1) .. cl:sub(2):lower(), cl end return kC(u) end
        UnitRace = function(u) if u == "player" then return ra[1], ra[2] end return kR(u) end
        ns.char.seedName = cl .. ra[2]
        C.SourcesChanged(); C.Refresh()
        pcall(C.Sheet)
      end
    end
  end
  UnitClass, UnitRace = kC, kR
  -- And at each stage of a life and each band of wealth.
  local kL, kM = UnitLevel, GetMoney
  for _, lv in ipairs({ 3, 18, 38, 60 }) do
    for _, money in ipairs({ 0, 2500, 450000, 25000000 }) do
      UnitLevel = function(u) if u == "player" then return lv end return kL(u) end
      GetMoney = function() return money end
      ns.char.seedName = "lv" .. lv .. ":" .. money
      C.SourcesChanged(); C.Refresh()
      pcall(C.Sheet)
    end
  end
  UnitLevel, GetMoney = kL, kM
  -- And in every mood.
  local moods = {}
  for k in pairs(ns.Words.MOODS) do moods[#moods + 1] = k end
  table.sort(moods)
  for _, m in ipairs(moods) do
    ns.Mood.SetManual(m)
    ns.char.seedName = "mood:" .. m
    C.SourcesChanged(); C.Refresh()
    pcall(C.Sheet)
  end
  ns.Mood.SetManual(nil)
  -- And at each hour of the day, in a spread of lands.
  local kT, kZ = GetGameTime, state.zone
  local lands = { "Elwynn Forest", "Duskwood", "Tanaris", "Winterspring", "Durotar", "Undercity", "Stormwind City",
    "The Barrens", "Deadwind Pass", "Silithus", "Blackrock Depths", "Ironforge" }
  for h = 0, 21, 3 do
    for i, land in ipairs(lands) do
      if (h / 3 + i) % 4 == 0 then
        GetGameTime = function() return h, 15 end
        state.zone = land
        ns.char.seedName = "t" .. h .. land
        C.SourcesChanged(); C.Refresh()
        pcall(C.Sheet)
      end
    end
  end
  GetGameTime, state.zone = kT, kZ
  -- And every journal page on record, and the week's, under 10 seeds each.
  local jdays = ns.char.journal and ns.char.journal.days or {}
  local jkeys = {}
  for k in pairs(jdays) do jkeys[#jkeys + 1] = k end
  for i = 1, 10 do
    ns.char.seedName = "journal" .. i
    for _, k in ipairs(jkeys) do pcall(ns.Journal.Compose, k) end
    if ns.Journal.ComposeWeek then pcall(ns.Journal.ComposeWeek) end
  end
  ns.char.seedName = keep
  C.SourcesChanged(); C.Refresh()
  check(built == 20 and distinct >= 10, "the profile builds under 20 other seeds, worded differently (each scanned): "
    .. built .. " built, " .. distinct .. " different Histories")
end

do -- A full bestiary, to reach the lines a modest one never does (first of a kind, killed again, rare
  -- quarry hunted or let be, bigger foes, world bosses), each through the output scan.
  local C = ns.Compose
  local keepBe = ns.cache.bestiary
  local function build(hunt)
    local seen = {}
    for i = 1, 6 do seen[i] = { name = "Rare" .. i, class = "rare", killed = hunt and 1 or 0, fought = hunt } end
    return {
      kills = 900, deaths = 9, fromStart = true, strongKills = 40,
      types = {
        { type = "Beast", kills = 500, deaths = 1, firstName = "Mangy Wolf", firstZone = "Elwynn Forest", recent = 0 },
        { type = "Humanoid", kills = 300, deaths = 2, firstName = "Kobold Miner", firstZone = "Elwynn Forest", recent = 0 },
        { type = "Undead", kills = 60, deaths = 6, firstName = "Skeletal Warrior", firstZone = "Duskwood", recent = 5 },
        { type = "Dragonkin", kills = 30, deaths = 0, firstName = "Black Whelp", firstZone = "Burning Steppes", recent = 0 },
      },
      families = { { type = "Beast", family = "Wolf", kills = 300 } },
      seen = seen, seenBy = { ["Black Whelp"] = { class = "normal" } },
      greatest = { name = "Mor'Ladim", class = "rareelite", type = "Undead", w = 9, kills = 3, level = 35, mine = 31 },
      notable = { { kind = "foe", name = "Hogger" }, { kind = "leader", name = "Thrall" } },
      worldBosses = { { name = "Azuregos" } },
    }
  end
  local n = 0
  for _, hunt in ipairs({ true, false }) do
    for i = 1, 6 do
      ns.char.seedName = "bst" .. tostring(hunt) .. i
      ns.cache.bestiary = build(hunt)
      local ok1, a = pcall(C.FoughtLines, ns.cache)
      local ok2, b = pcall(C.BestiaryTraits, 4)
      if ok1 and ok2 and type(a) == "table" and type(b) == "table" then n = n + #a + #b end
    end
  end
  ns.cache.bestiary = keepBe
  check(n > 20, "a full bestiary's lines are written (and scanned): " .. n)
end

-- (See above, before the kill tally test.) Settings are as they were before the later tests ran.
do
  local changed = {}
  if ns.db.enabled ~= settingsBefore.enabled then changed[#changed + 1] = "enabled" end
  for k, v in pairs(settingsBefore.sources) do if ns.db.sources[k] ~= v then changed[#changed + 1] = "sources." .. k end end
  for key, o in pairs(settingsBefore.options) do
    -- (An option left unset and one set to false both mean off.)
    local now, was = o.t and o.t[o.k], o.v
    if now == nil then now = false end
    if was == nil then was = false end
    if type(o.t) == "table" and now ~= was then changed[#changed + 1] = key end
  end
  for k, v in pairs(settingsBefore.fields) do if ns.db.fields[k] ~= v then changed[#changed + 1] = "fields." .. k end end
  for k in pairs(ns.db.fields) do if settingsBefore.fields[k] == nil then changed[#changed + 1] = "fields." .. k end end
  check(#changed == 0, "the later tests leave the settings as they found them: " .. table.concat(changed, ", "))
end

-- The output scan once more, for what the later tests made (the first report is above, before them).
do
  local art = {}
  for k in pairs(composeArticles) do art[#art + 1] = k end
  table.sort(art)
  check(#art == 0, "...and nothing wrong in what the later tests made (" .. composeSeen .. " outputs in all): " .. table.concat(art, " | "))
end

-- Every text Auto TRP put on its windows (settings, preview, welcome, tips) over the run, through the same scan.
do
  local lo, sp, n = {}, {}, 0
  for txt in pairs(uiTexts) do
    n = n + 1
    local plain = txt:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")
    for line in (plain .. "\n"):gmatch("(.-)\n") do
      line = line:gsub("^%s+", ""):gsub("%s+$", ""):gsub("  +", " ")
      if line ~= "" then scanText("ui", line, lo, sp) end
    end
  end
  local bad = {}
  for k in pairs(lo) do bad[#bad + 1] = k end
  for k in pairs(sp) do bad[#bad + 1] = k end
  table.sort(bad)
  check(n > 20 and #bad == 0, "the " .. n .. " texts on Auto TRP's windows read cleanly: " .. table.concat(bad, " | "))
end

print(fails == 0 and "\nall passed" or ("\n" .. fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
