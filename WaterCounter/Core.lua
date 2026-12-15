-- Counting. After every bag change the bags are compared with the bags before it, and conjured
-- water or food that appeared is added to the character's total. Water that may have come from
-- someone else (a trade, the bank, bags still loading after login) only counts when one of your
-- own Conjure Water/Food casts vouches for it.
--
-- The cast is not required otherwise: on Forever the spell ID of a cast can be a secret value in
-- combat, so a conjure there is recognised by the bags alone.
local ADDON, ns = ...

ns.ITEM_KIND, ns.SPELL_KIND = {}, {}
for kind, items in pairs(ns.ITEMS) do
  for id in pairs(items) do ns.ITEM_KIND[id] = kind end
end
for kind, spells in pairs(ns.SPELLS) do
  for _, id in ipairs(spells) do ns.SPELL_KIND[id] = kind end
end

local PENDING_SECONDS = 3 -- a conjure cast vouches for water that appears within this time
local LATE_CAST_SECONDS = 1 -- or for water that appeared this shortly before the cast event
local FOREIGN_GRACE = 3 -- water this soon after a trade or the bank closed may be someone else's
local LOGIN_QUIET = 10 -- bags may still be loading this long after login or /reload

local DEFAULTS = { tooltip = true, milestone = 1000 }

ns.session = { water = 0, food = 0 }
ns.pending = {} -- [kind] = { expires, snap } for the newest conjure cast
ns.ignored = {} -- [kind] = { at, n, items } for the newest gain not counted as foreign
ns.tradeOpen, ns.bankOpen = false, false
ns.blockUntil, ns.quietUntil = 0, 0
ns.snapshot = nil -- [itemID] = count in the bags at the last bag update

--------------------------------------------------------------------------------
-- Helpers
--------------------------------------------------------------------------------

function ns.Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cff4fc3f7Water Counter|r: " .. msg)
end

-- Forever hands out secret values for some combat data; treat them as unknown.
function ns.Plain(v)
  if issecretvalue and issecretvalue(v) then return nil end
  return v
end

function ns.Num(n)
  n = math.floor(tonumber(n) or 0)
  if BreakUpLargeNumbers then return BreakUpLargeNumbers(n) end
  local s = tostring(n):reverse():gsub("(%d%d%d)", "%1,"):reverse()
  return (s:gsub("^,", ""))
end

function ns.ItemLabel(id)
  local link
  if C_Item and C_Item.GetItemInfo then
    link = select(2, C_Item.GetItemInfo(id))
  elseif GetItemInfo then
    link = select(2, GetItemInfo(id))
  end
  if link then return link end
  local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
  return name or ("item " .. id)
end

local function ItemClass(id)
  local info = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
  if not info then return nil end
  return (select(6, info(id)))
end

--------------------------------------------------------------------------------
-- Saved data
--------------------------------------------------------------------------------

function ns.InitDB()
  local db = type(WaterCounterDB) == "table" and WaterCounterDB or {}
  db.version = 1
  db.settings = type(db.settings) == "table" and db.settings or {}
  for k, v in pairs(DEFAULTS) do
    if db.settings[k] == nil then db.settings[k] = v end
  end
  db.chars = type(db.chars) == "table" and db.chars or {}
  db.learned = type(db.learned) == "table" and db.learned or {}
  WaterCounterDB = db
  ns.db = db
  for id, kind in pairs(db.learned) do
    if ns.ITEMS[kind] and not ns.ITEM_KIND[id] then ns.ITEM_KIND[id] = kind end
  end
end

function ns.CharKey()
  local name = UnitName("player") or "?"
  local realm = GetRealmName and GetRealmName() or ""
  return name .. "-" .. realm, name, realm
end

-- This character's record; created on request (mages get one at login).
function ns.Char(create)
  local key, name, realm = ns.CharKey()
  local c = ns.db.chars[key]
  if not c and create then
    c = { name = name, realm = realm, water = 0, food = 0, items = {}, since = time() }
    ns.db.chars[key] = c
  end
  return c
end

-- Sum over every character on the account, and how many characters have a record.
function ns.Total(kind)
  local sum, chars = 0, 0
  for _, c in pairs(ns.db.chars) do
    sum = sum + (c[kind] or 0)
    chars = chars + 1
  end
  return sum, chars
end

--------------------------------------------------------------------------------
-- Counting
--------------------------------------------------------------------------------

-- [itemID] = count over all bags, or nil when the client hid part of it (then the old picture
-- stays, so hidden stacks can't look like new water later).
function ns.ScanBags()
  local counts = {}
  if not (C_Container and C_Container.GetContainerNumSlots) then return counts end
  local last = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
  for bag = 0, last do
    for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info then
        local id, n = ns.Plain(info.itemID), ns.Plain(info.stackCount)
        if not (id and n) then return nil end
        counts[id] = (counts[id] or 0) + n
      end
    end
  end
  return counts
end

-- True while water in the bags may have come from someone else.
function ns.MaybeForeign(now)
  return ns.tradeOpen or ns.bankOpen or now < ns.blockUntil or now < ns.quietUntil
end

function ns.Credit(kind, n, items)
  local c = ns.Char(true)
  local before = c[kind] or 0
  c[kind] = before + n
  c.items = c.items or {}
  for id, d in pairs(items) do c.items[id] = (c.items[id] or 0) + d end
  c.last = time()
  ns.session[kind] = ns.session[kind] + n
  local step = tonumber(ns.db.settings.milestone) or 0
  if kind == "water" and step > 0 and math.floor(before / step) < math.floor(c.water / step) then
    ns.Print(("|cffffffff%s|r water conjured on %s!"):format(ns.Num(math.floor(c.water / step) * step), c.name))
  end
end

function ns.OnBags()
  local now = GetTime()
  local counts = ns.ScanBags()
  if not counts then return end
  local before = ns.snapshot
  ns.snapshot = counts
  if not before then return end
  for _, kind in ipairs(ns.KINDS) do
    local n, items = 0, {}
    for id, k in pairs(ns.ITEM_KIND) do
      if k == kind then
        local d = (counts[id] or 0) - (before[id] or 0)
        if d > 0 then
          n = n + d
          items[id] = d
        end
      end
    end
    if n > 0 then
      local p = ns.pending[kind]
      if (p and now <= p.expires) or not ns.MaybeForeign(now) then
        ns.pending[kind] = nil
        ns.Credit(kind, n, items)
      else
        ns.ignored[kind] = { at = now, n = n, items = items }
      end
    end
  end
end

local spellNames -- [localized rank-1 name] = kind
function ns.KindOfSpell(spellID)
  local kind = ns.SPELL_KIND[spellID]
  if kind then return kind end
  local get = (C_Spell and C_Spell.GetSpellName) or GetSpellInfo
  if not get then return nil end
  if not spellNames or not next(spellNames) then
    spellNames = {}
    for k, id in pairs(ns.KIND_SPELL) do
      local name = ns.Plain(get(id))
      if name then spellNames[name] = k end
    end
  end
  local name = ns.Plain(get(spellID))
  return name and spellNames[name] or nil
end

function ns.OnSpell(_, _, spellID)
  spellID = ns.Plain(spellID)
  if not spellID then return end
  local kind = ns.KindOfSpell(spellID)
  if not kind then return end
  local now = GetTime()
  -- The bag update may have come in just before the cast event.
  local late = ns.ignored[kind]
  ns.ignored[kind] = nil
  if late and now - late.at <= LATE_CAST_SECONDS then
    ns.Credit(kind, late.n, late.items)
    return
  end
  local p = { expires = now + PENDING_SECONDS, snap = ns.snapshot }
  ns.pending[kind] = p
  C_Timer.After(PENDING_SECONDS + 0.5, function() ns.CheckMiss(kind, p) end)
end

-- A conjure cast that made none of the known items: if exactly one other consumable appeared,
-- it is a water (or food) this addon did not know yet. Remember it and count it.
function ns.CheckMiss(kind, p)
  if ns.pending[kind] ~= p then return end -- counted, or a newer cast took over
  ns.pending[kind] = nil
  if not p.snap or not ns.snapshot then return end
  local found, gain, others = nil, 0, 0
  for id, n in pairs(ns.snapshot) do
    local d = n - (p.snap[id] or 0)
    if d > 0 and not ns.ITEM_KIND[id] then
      found, gain, others = id, d, others + 1
    end
  end
  if others ~= 1 or ItemClass(found) ~= 0 then return end
  ns.db.learned[found] = kind
  ns.ITEM_KIND[found] = kind
  ns.Credit(kind, gain, { [found] = gain })
  ns.Print(("learned a new conjured %s: %s"):format(kind, ns.ItemLabel(found)))
end

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------

local frame = CreateFrame("Frame")
ns.frame = frame
local handlers = {}
ns.handlers = handlers

function handlers.ADDON_LOADED(name)
  if name ~= ADDON then return end
  frame:UnregisterEvent("ADDON_LOADED")
  ns.InitDB()
  if ns.HookTooltips then ns.HookTooltips() end
end

function handlers.PLAYER_LOGIN()
  local _, class = UnitClass("player")
  ns.isMage = class == "MAGE"
  if not ns.isMage then return end
  ns.Char(true)
  frame:RegisterEvent("PLAYER_ENTERING_WORLD")
  frame:RegisterEvent("BAG_UPDATE_DELAYED")
  frame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
  frame:RegisterEvent("TRADE_SHOW")
  frame:RegisterEvent("TRADE_CLOSED")
  frame:RegisterEvent("BANKFRAME_OPENED")
  frame:RegisterEvent("BANKFRAME_CLOSED")
end

function handlers.PLAYER_ENTERING_WORLD(isLogin, isReload)
  if ns.snapshot and not isLogin and not isReload then return end -- just a loading screen
  ns.quietUntil = GetTime() + LOGIN_QUIET
  ns.snapshot = ns.ScanBags() -- nil if hidden: the next bag update sets the baseline
end

function handlers.BAG_UPDATE_DELAYED()
  ns.OnBags()
end

function handlers.UNIT_SPELLCAST_SUCCEEDED(...)
  ns.OnSpell(...)
end

function handlers.TRADE_SHOW()
  ns.tradeOpen = true
end

function handlers.TRADE_CLOSED()
  ns.tradeOpen = false
  ns.blockUntil = GetTime() + FOREIGN_GRACE
end

function handlers.BANKFRAME_OPENED()
  ns.bankOpen = true
end

function handlers.BANKFRAME_CLOSED()
  ns.bankOpen = false
  ns.blockUntil = GetTime() + FOREIGN_GRACE
end

frame:SetScript("OnEvent", function(_, event, ...)
  local h = handlers[event]
  if h then h(...) end
end)
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
