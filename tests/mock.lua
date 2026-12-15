-- Small WoW API mock for Water Counter: enough of the client to load the addon and drive it.
-- Calling a frame or tooltip method the mock does not know is an error, so an API the addon would
-- need from the real client shows up here.
MOCK = {
  now = 1000, epoch = 1765800000, timers = {}, prints = {}, frames = {},
  inv = {}, class = "MAGE", name = "Tilly", realm = "Testrealm",
  postCalls = {}, consumables = {},
}
MOCK.SECRET = setmetatable({}, { __tostring = function() return "<secret>" end })
function issecretvalue(v) return v == MOCK.SECRET end

local function strict(kind, methods)
  return setmetatable({}, { __index = function(t, k)
    local m = methods[k]
    if m then return m end
    if type(k) == "string" and k:match("^[A-Z]") then
      error(("mock: %s has no method %s"):format(kind, k), 2)
    end
    return nil
  end })
end

-- frames
local frameMethods = {}
function frameMethods.RegisterEvent(s, e) s.__events[e] = true end
function frameMethods.UnregisterEvent(s, e) s.__events[e] = nil end
function frameMethods.RegisterUnitEvent(s, e, unit) s.__events[e] = unit end
function frameMethods.SetScript(s, what, fn) s.__scripts[what] = fn end
function frameMethods.HookScript(s, what, fn) s.__scripts[what] = fn end
function frameMethods.IsEventRegistered(s, e) return s.__events[e] ~= nil end

function CreateFrame(kind)
  local f = strict(kind, frameMethods)
  rawset(f, "__events", {})
  rawset(f, "__scripts", {})
  table.insert(MOCK.frames, f)
  return f
end

function MOCK.Fire(event, ...)
  for _, f in ipairs(MOCK.frames) do
    local reg = f.__events[event]
    local unit = ...
    if reg and (reg == true or reg == unit) and f.__scripts.OnEvent then
      f.__scripts.OnEvent(f, event, ...)
    end
  end
end

function MOCK.Registered(event)
  for _, f in ipairs(MOCK.frames) do
    if f.__events[event] then return true end
  end
  return false
end

-- time
function GetTime() return MOCK.now end
function time() return MOCK.epoch end
date = os.date
C_Timer = {}
function C_Timer.After(sec, fn) table.insert(MOCK.timers, { at = MOCK.now + sec, fn = fn }) end
function MOCK.Advance(sec)
  MOCK.now = MOCK.now + sec
  local due, keep = {}, {}
  for _, t in ipairs(MOCK.timers) do
    if t.at <= MOCK.now then due[#due + 1] = t else keep[#keep + 1] = t end
  end
  MOCK.timers = keep
  table.sort(due, function(a, b) return a.at < b.at end)
  for _, t in ipairs(due) do t.fn() end
end

-- bags: every item ID in MOCK.inv is one slot of bag 0 (only the sums matter)
NUM_BAG_SLOTS = 4
C_Container = {}
function C_Container.GetContainerNumSlots(bag)
  if bag ~= 0 then return 16 end
  local n = 0
  for _ in pairs(MOCK.inv) do n = n + 1 end
  return math.max(16, n)
end
function C_Container.GetContainerItemInfo(bag, slot)
  if bag ~= 0 then return nil end
  local ids = {}
  for id, count in pairs(MOCK.inv) do
    if count > 0 then ids[#ids + 1] = id end
  end
  table.sort(ids)
  local id = ids[slot]
  if not id then return nil end
  local count = MOCK.inv[id]
  if MOCK.secretBags then count = MOCK.SECRET end
  return { itemID = id, stackCount = count }
end

-- units, spells, items
function UnitName(unit) if unit == "player" then return MOCK.name end end
function GetRealmName() return MOCK.realm end
function UnitClass(unit)
  if unit == "player" then return MOCK.class:sub(1, 1) .. MOCK.class:sub(2):lower(), MOCK.class end
end
MOCK.spellNames = {
  [5504] = "Conjure Water", [10140] = "Conjure Water", [587] = "Conjure Food", [28612] = "Conjure Food",
  [999001] = "Conjure Water", [133] = "Fireball",
}
C_Spell = {}
function C_Spell.GetSpellName(id) return MOCK.spellNames[id] end
MOCK.itemNames = { [8079] = "Conjured Crystal Water", [22895] = "Conjured Cinnamon Roll", [2589] = "Linen Cloth" }
C_Item = {}
function C_Item.GetItemInfo(id)
  local name = MOCK.itemNames[id]
  if not name then return nil end
  return name, ("|cffffffff|Hitem:%d::::::::|h[%s]|h|r"):format(id, name)
end
function C_Item.GetItemNameByID(id) return MOCK.itemNames[id] end
function C_Item.GetItemInfoInstant(id)
  local classID = MOCK.consumables[id] and 0 or 15
  return id, "x", "y", "", 134400, classID, 0
end

-- chat and slash commands
DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) table.insert(MOCK.prints, msg) end }
SlashCmdList = {}

-- tooltips
Enum = { TooltipDataType = { Item = 0, Spell = 1 } }
TooltipDataProcessor = {}
function TooltipDataProcessor.AddTooltipPostCall(kind, fn)
  MOCK.postCalls[kind] = MOCK.postCalls[kind] or {}
  table.insert(MOCK.postCalls[kind], fn)
end
local tipMethods = {}
function tipMethods.AddLine(s, text) table.insert(s.__lines, text) end
function tipMethods.HookScript(s, what, fn) s.__hooks[what] = fn end
function tipMethods.IsForbidden() return false end
-- What GetItem/GetSpell return when the post-call data carries no usable id.
function tipMethods.GetItem() return MOCK.tipItemName, MOCK.tipItemLink end
function tipMethods.GetSpell() return MOCK.tipSpellName, MOCK.tipSpellID end
GameTooltip = strict("GameTooltip", tipMethods)
rawset(GameTooltip, "__lines", {})
rawset(GameTooltip, "__hooks", {})

-- Fill the tooltip like the client does: clear, then the post-calls for the data type.
function MOCK.ShowTooltip(kind, id, keep)
  if not keep then
    GameTooltip.__lines = {}
    if GameTooltip.__hooks.OnTooltipCleared then GameTooltip.__hooks.OnTooltipCleared(GameTooltip) end
  end
  for _, fn in ipairs(MOCK.postCalls[Enum.TooltipDataType[kind]] or {}) do
    fn(GameTooltip, { id = id, type = Enum.TooltipDataType[kind] })
  end
  return table.concat(GameTooltip.__lines, "\n")
end
