-- What the bags say, and no more than that: how full they are, and the healing and mana
-- potions carried (the biggest stack, and a stock kept up for days, for a habit), and the
-- town the hearthstone is set to. Nothing else in the bags is read or named: no keys, letters, pets, toys or keepsakes. What is
-- worn is told elsewhere (Sources/World.lua). Kept per character in AutoTRPCharDB.pack and
-- read into ns.cache.pack.
--
-- Light by design: the bags are read only after the game says they changed
-- (BAG_UPDATE_DELAYED), at most once every few seconds, and never during a fight (the read
-- waits for it to end).
local _, ns = ...

local U = ns.U
local W = ns.Words
local P = {}
ns.Sources = ns.Sources or {}
ns.Sources.Pack = P

P.CAP_HOARD = 4      -- potion stacks watched for a habit
P.GAP = 5            -- seconds between bag reads
P.HEARTHSTONE = 6948

local function store()
  if not ns.char then return nil end
  local d = ns.char.pack
  if type(d) ~= "table" then d = {}; ns.char.pack = d end
  -- Drop what older versions kept about the bags' contents.
  d.items, d.events = nil, nil
  if type(d.hoard) ~= "table" then d.hoard = {} end
  for name, h in pairs(d.hoard) do if type(h) ~= "table" or h.kind ~= "potion" then d.hoard[name] = nil end end
  if type(d.snap) == "table" then d.snap.bags, d.snap.special = nil, nil end
  return d
end
P.Store = store

local function inCombat()
  return U.Call(_G.InCombatLockdown) == true or U.Call(_G.UnitAffectingCombat, "player") == true
end

local function CC(name) return _G.C_Container and _G.C_Container[name] or _G[name] end
local function numSlots(bag) return tonumber((U.Call(CC("GetContainerNumSlots"), bag))) or 0 end

-- { count, id, link } or nil for an empty slot.
local function slotInfo(bag, slot)
  local C = _G.C_Container
  if C and C.GetContainerItemInfo then
    local t = U.Call(C.GetContainerItemInfo, bag, slot)
    if type(t) ~= "table" then return nil end
    return { count = t.stackCount, link = t.hyperlink, id = t.itemID }
  end
  local _, count, _, _, _, _, link, _, _, id = U.Call(_G.GetContainerItemInfo, bag, slot)
  if not count and not link then return nil end
  return { count = count, link = link or U.Call(_G.GetContainerItemLink, bag, slot), id = id }
end

-- name and quality: the item's own (the template's), never a link's text.
local function itemInfo(id)
  local fn = (_G.C_Item and _G.C_Item.GetItemInfo) or _G.GetItemInfo
  if type(fn) ~= "function" or not id then return nil end
  local name, _, q = U.CallAll(fn, id)
  return U.Plain(U.Unsecret(name)), U.Unsecret(q)
end

-- A healing or mana potion: { kind, min } or nil.
function P.StackKind(name)
  if type(name) ~= "string" then return nil end
  for _, s in ipairs((W.PACK or {}).STACKS or {}) do
    if name:find(s.pat) then return s end
  end
  return nil
end

function P.Scan()
  local d = store()
  if not d or inCombat() or numSlots(0) == 0 then return false end   -- no bags to read (yet)
  local now = U.Now()
  local counts, info, hearth = {}, {}, false
  local slots, free, used = 0, 0, 0
  for bag = 0, 4 do
    local n = numSlots(bag)
    slots = slots + n
    for s = 1, math.min(n, 40) do
      local it = slotInfo(bag, s)
      if not it then free = free + 1
      else
        used = used + 1
        local id = tonumber(it.id) or (type(it.link) == "string" and tonumber(it.link:match("item:(%d+)")))
        if id == P.HEARTHSTONE then hearth = true end
        if id then
          if info[id] == nil then
            local name, q = itemInfo(id)
            info[id] = (name and P.StackKind(name)) and { name = name, q = tonumber(q) } or false
          end
          if info[id] then counts[id] = (counts[id] or 0) + (tonumber(it.count) or 1) end
        end
      end
    end
  end
  -- Bags that read empty when they weren't a moment ago haven't loaded yet: try again later.
  if used == 0 and d.snap and (d.snap.slots or 0) - (d.snap.free or 0) > 0 then return false end

  local stacks = {}
  for id, n in pairs(counts) do
    local i = info[id]
    local sk = P.StackKind(i.name)
    if n > 1 then stacks[#stacks + 1] = { name = i.name, q = i.q, n = n, kind = sk.kind, min = sk.min } end
  end
  table.sort(stacks, function(a, b) if a.n / a.min ~= b.n / b.min then return a.n / a.min > b.n / b.min end return a.name < b.name end)
  for _, st in ipairs(stacks) do
    if st.n >= st.min then
      local h = d.hoard[st.name]
      if not h then
        if U.Count(d.hoard) >= P.CAP_HOARD then
          local lo, lk
          for k, v in pairs(d.hoard) do if not lo or (v.last or 0) < lo then lo, lk = v.last or 0, k end end
          d.hoard[lk] = nil
        end
        h = { first = now, kind = st.kind, q = st.q }
        d.hoard[st.name] = h
      end
      h.last, h.n, h.under = now, st.n, nil
    end
  end
  for name, h in pairs(d.hoard) do
    local still = false
    for _, st in ipairs(stacks) do if st.name == name and st.n >= st.min then still = true end end
    if not still then
      h.under = h.under or now
      if now - h.under > 2 * 86400 then d.hoard[name] = nil end
    end
  end
  while #stacks > 3 do table.remove(stacks) end

  d.snap = { t = now, slots = slots, free = free, stacks = stacks,
    hearth = hearth and U.Plain(U.Call(_G.GetBindLocation)) or nil }
  d.ready, d.scanned = true, now
  return true
end

-- Read soon, out of combat, at most once every P.GAP seconds.
local pending, waiting, lastScan = false, false, 0
function P.Request()
  if inCombat() then pending = true; return end
  local wait = P.GAP - (U.Now() - lastScan)
  if wait <= 0 then
    lastScan = U.Now(); pending = false
    P.Scan()
  elseif not waiting then
    waiting = true
    ns.After(wait, function() waiting = false; P.Request() end)
  end
end
ns.On("BAG_UPDATE_DELAYED", function() P.Request() end)
ns.On("PLAYER_REGEN_ENABLED", function() if pending then ns.After(2, P.Request) end end)
ns.Listen("LOGIN", function()
  if store() then ns.After(4, P.Request) end
end)

---------------------------------------------------------------------------
-- Reading it back: a fresh table each time.
---------------------------------------------------------------------------
function P.Read()
  local d = store()
  if not d or not d.ready then return nil end
  local s = d.snap or {}
  local o = { scanned = d.scanned, slots = s.slots or 0, free = s.free or 0, stacks = {}, hoards = {}, hearth = s.hearth }
  for i, st in ipairs(s.stacks or {}) do o.stacks[i] = st end
  for name, h in pairs(d.hoard) do
    if not h.under then o.hoards[#o.hoards + 1] = { name = name, kind = h.kind, q = h.q, n = h.n or 0, first = h.first } end
  end
  table.sort(o.hoards, function(a, b) if a.first ~= b.first then return a.first < b.first end return a.name < b.name end)
  return o
end
