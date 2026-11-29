-- Smaller moments the rest of Auto TRP doesn't listen for, each one something the game
-- itself reports: a whisper, an invitation, the group parting, a summons, a battlemaster,
-- a charter to sign, post waiting, a full pack, talent points spent, a campfire's warmth;
-- and live feelings: the weather of a land, and going back to where you started.
-- (Drink, auctions, battlegrounds, emotes aimed at you, deep water, teleports, flights,
-- returns after days away and the festivals kept live elsewhere: World, Mood, Life,
-- Self and Seasons.) All of it is cheap: no combat log, only events the game sends anyway.
local _, ns = ...

local U = ns.U
local W = ns.Words
local World, Mood = ns.World, ns.Mood
local T = {}
ns.Triggers = T

local function call(name, ...) return U.Call(_G[name], ...) end
local function safe(v) return World.Safe(v) end
local function poke() if ns.UI then ns.UI.Poke(false) end end
local function context(kind, detail) World.SetContext(kind, detail); poke() end
local function push(name, amount, why)
  if not ns.char then return end
  Mood.Push(name, amount, why and U.Pron(why))
end

-- Not more than once in a while per key (so a busy channel can't swamp it).
local last = {}
local function every(key, seconds)
  local now = U.Now()
  if last[key] and now - last[key] < seconds then return false end
  last[key] = now
  return true
end
function T.Reset() last = {} end

local function lastString(...)
  local s
  for i = 1, select("#", ...) do local v = select(i, ...); if type(v) == "string" then s = v end end
  return s
end

---------------------------------------------------------------------------
-- Other people: a whisper, an invitation, the group going separate ways.
---------------------------------------------------------------------------
local function social()
  if ns.char and ns.char.mood then ns.char.mood.lastSocial = U.Now() end
end
function T.Whisper()
  social()
  if every("whisper", 900) then push("sociable", 10, "a word in private") end
end
ns.On("CHAT_MSG_WHISPER", function() T.Whisper() end)
ns.On("CHAT_MSG_BN_WHISPER", function() T.Whisper() end)
ns.On("PARTY_INVITE_REQUEST", function(_, who)
  social()
  who = U.Plain(safe(who))
  if every("invite", 300) then push("sociable", 16, who and ("asked along by " .. who) or "asked to join a group") end
end)
local wasGrouped = false
ns.On("GROUP_ROSTER_UPDATE", function()
  local now = (call("IsInGroup") or call("IsInRaid")) and true or false
  if wasGrouped and not now and every("groupleft", 300) then push("lonely", 12, "the group went separate ways") end
  wasGrouped = now
end)

---------------------------------------------------------------------------
-- Moments with a place of their own in Currently.
---------------------------------------------------------------------------
for k, v in pairs({ battlemaster = 60, charter = 60, summoned = 120, campfire = 240, levitate = 60,
  waterwalk = 90, treasure = 45, firstaid = 30, scrying = 45 }) do
  World.CONTEXT_LENGTH[k] = v
end
ns.On("BATTLEFIELDS_SHOW", function() context("battlemaster") end)
ns.On("PETITION_SHOW", function() context("charter") end)
ns.On("CONFIRM_SUMMON", function() context("summoned") end)

-- A campfire's warmth (the "Cozy Fire" blessing). Not read in a fight: auras churn there.
local warmed = false
local function warm(names) return names and (names["Cozy Fire"] or names["Warmth"]) and true or false end
ns.OnUnit("UNIT_AURA", "player", function()
  if call("UnitAffectingCombat", "player") then return end
  local by = warm(World.Auras().names)
  if by and not warmed then context("campfire") end
  warmed = by
end)

---------------------------------------------------------------------------
-- Small news: post waiting, a full pack, talent points spent.
---------------------------------------------------------------------------
ns.On("UPDATE_PENDING_MAIL", function()
  if call("HasNewMail") and every("mail", 1800) then push("newsy", 14, "post waiting") end
end)
ns.On("UI_ERROR_MESSAGE", function(_, ...)
  local full = type(_G.ERR_INV_FULL) == "string" and _G.ERR_INV_FULL or "Inventory is full."
  if lastString(...) == full and every("full", 600) then push("burdened", 14, "no room left to carry anything") end
end)
ns.On("CHARACTER_POINTS_CHANGED", function(_, change)
  if type(change) == "number" and change < 0 and every("talent", 120) then push("satisfied", 12, "honed {their} craft") end
end)

ns.Listen("LOGIN", function()
  wasGrouped = (call("IsInGroup") or call("IsInRaid")) and true or false
end)

---------------------------------------------------------------------------
-- Live feelings: a land's weather, going back to where you started, a campfire.
---------------------------------------------------------------------------
table.insert(Mood.Extra, function(world, add)
  local outside = not world.indoors and not world.instance and not world.resting and not world.dead
  local key = world.zoneKey
  if outside and key then
    local cold = W.CLIMATE.cold[key]
    if cold then add("chilled", cold + (world.night and 6 or 0), "the cold of " .. (world.zone or key)) end
    local hot = W.CLIMATE.hot[key]
    local hour = world.hour or 0
    if hot and not world.night then add("sweltering", hot + ((hour >= 11 and hour < 16) and 4 or 0), "the heat of " .. (world.zone or key)) end
  end
  local start = W.START_ZONE[world.race or ""]
  if key and start == key and (world.level or 0) >= 30 and not world.instance then
    add("nostalgic", 16 + math.min(10, ((world.level or 30) - 30) / 3), "back where {they} started")
  end
  if warm(world.auras and world.auras.names) then add("ease", 15, "by a campfire") end
end)
