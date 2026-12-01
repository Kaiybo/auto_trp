-- What the bags tell, from Sources/Pack.lua (read into ns.cache.pack): how full they are, and
-- the healing and mana potions kept to hand, and where the hearthstone is set. A line in About: Physical, a mark at first
-- glance, and a habit in Personality once a stock has been kept up for days. Nothing else
-- in the bags is named.
local _, ns = ...

local U = ns.U
local W = ns.Words
local Compose = ns.Compose
local K = {}
ns.Keepsakes = K

local function seed(key) return (ns.char and ns.char.seedName or "") .. ":pack:" .. key end

-- One line of a list with {item}, {n} and {town} filled; pronoun tags are left for U.Pron.
local function fill(list, vars, key)
  if type(list) ~= "table" or #list == 0 then return nil end
  local line = U.Pick(list, seed(key))
  return (line:gsub("{([%a']+)}", function(k) if vars[k] ~= nil then return vars[k] end end))
end

local function plain(name) return name end

-- About: Physical, a line or two: the potions carried, and how full the bags are.
function K.Carry(fmt)
  fmt = fmt or plain
  local pack = ns.cache.pack
  if not pack then return {} end
  local C = W.PACK.CARRY
  local out = {}
  local top = pack.stacks[1]
  if top and top.n >= top.min then
    out[#out + 1] = fill(C.stack, { n = U.Number(top.n), item = fmt(Compose.Plural(top.name), top.q) }, "carry:stack")
  end
  if pack.slots >= 16 and pack.free == 0 then out[#out + 1] = fill(C.full, {}, "carry:full")
  elseif pack.slots >= 30 and pack.free >= pack.slots * 0.75 then out[#out + 1] = fill(C.light, {}, "carry:light") end
  if pack.hearth then out[#out + 1] = fill(C.hearth, { town = pack.hearth }, "carry:hearth") end
  return out
end

-- Marks: { prio, title, text, icon }, below anything about their gear or their state.
function K.Marks()
  local c = ns.cache
  local pack, world = c.pack, c.world or {}
  if not pack or world.combat or world.dead then return {} end
  local M = W.PACK.MARK
  local out = {}
  local function add(prio, key, vars)
    local m = M[key]
    local text = m and fill(m[3], vars or {}, "mark:" .. key)
    if text and not text:find("{item}") then out[#out + 1] = { prio = prio, title = m[1], text = text, icon = m[2] } end
  end
  if pack.slots >= 16 and pack.free == 0 then add(1.7, "full") end
  local top = pack.stacks[1]
  if top and top.n >= top.min * 2 then add(1.1, "hoard", { n = U.Number(top.n), item = Compose.Plural(top.name) }) end
  return out
end

-- Personality: { score, key, list } for Compose.Habits, a potion stock kept up three days or more.
function K.Habits()
  local pack = ns.cache.pack
  if not pack then return {} end
  local H = W.PACK.HABIT
  for _, h in ipairs(pack.hoards) do
    if H[h.kind] and U.Now() - (h.first or U.Now()) >= 3 * 86400 then
      local line = fill(H[h.kind], { item = Compose.Plural(h.name) }, "habit:" .. h.kind)
      return { { score = 1.6, key = "pack:" .. h.kind, list = { line } } }
    end
  end
  return {}
end

Compose.Keepsakes = K.Carry
Compose.KeepsakeMarks = K.Marks
Compose.KeepsakeHabits = K.Habits
