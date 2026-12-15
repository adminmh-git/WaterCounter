-- Where the count shows: a tooltip line on conjured water/food and on the Conjure spells, and /water.
local _, ns = ...

local BLUE, GREY, WHITE = "|cff4fc3f7", "|cff9d9d9d", "|cffffffff"

--------------------------------------------------------------------------------
-- Tooltips
--------------------------------------------------------------------------------

-- The lines for a kind ("water"/"food"), or nil when there is nothing to show.
function ns.TooltipLines(kind)
  if not ns.db or not ns.db.settings.tooltip then return nil end
  local c = ns.Char(false)
  local total = ns.Total(kind)
  local label = ns.KIND_LABEL[kind]
  local lines = {}
  if c then
    local mine = c[kind] or 0
    local line = ("%s%s conjured:|r %s%s|r"):format(BLUE, label, WHITE, ns.Num(mine))
    local s = ns.session[kind] or 0
    if s > 0 then line = line .. ("%s  (+%s this session)|r"):format(GREY, ns.Num(s)) end
    lines[1] = line
    if total > mine then lines[2] = ("%sAll characters: %s|r"):format(GREY, ns.Num(total)) end
  elseif total > 0 then
    lines[1] = ("%s%s conjured (all characters):|r %s%s|r"):format(BLUE, label, WHITE, ns.Num(total))
  end
  return lines[1] and lines or nil
end

local function Add(tooltip, kind, key)
  if not (kind and tooltip and tooltip.AddLine) then return end
  if tooltip.IsForbidden and tooltip:IsForbidden() then return end
  if tooltip.waterCounterShown == key then return end -- the same tooltip can be filled twice
  local lines = ns.TooltipLines(kind)
  if not lines then return end
  if not tooltip.waterCounterHooked and tooltip.HookScript then
    tooltip.waterCounterHooked = true
    tooltip:HookScript("OnTooltipCleared", function(self) self.waterCounterShown = nil end)
  end
  tooltip.waterCounterShown = key
  for _, line in ipairs(lines) do tooltip:AddLine(line) end
end

local function ItemTooltip(tooltip, data)
  local id = data and tonumber(ns.Plain(data.id))
  if not id and tooltip.GetItem then
    local ok, _, link = pcall(tooltip.GetItem, tooltip)
    link = ok and ns.Plain(link)
    id = type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
  end
  local kind = id and ns.ITEM_KIND[id]
  if kind then Add(tooltip, kind, "item" .. id) end
end

local function SpellTooltip(tooltip, data)
  local id = data and tonumber(ns.Plain(data.id))
  if not id and tooltip.GetSpell then
    local ok, _, spellID = pcall(tooltip.GetSpell, tooltip)
    id = ok and tonumber(ns.Plain(spellID)) or nil
  end
  local kind = id and ns.KindOfSpell(id)
  if kind then Add(tooltip, kind, "spell" .. id) end
end

-- A tooltip error must never break someone else's tooltip.
local function Safe(fn)
  return function(...)
    local ok, err = pcall(fn, ...)
    if not ok then ns.lastError = err end
  end
end

function ns.HookTooltips()
  if ns.tooltipsHooked then return end
  ns.tooltipsHooked = true
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, Safe(ItemTooltip))
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Spell, Safe(SpellTooltip))
  elseif GameTooltip and GameTooltip.HookScript then
    GameTooltip:HookScript("OnTooltipSetItem", Safe(function(tip) ItemTooltip(tip, nil) end))
    GameTooltip:HookScript("OnTooltipSetSpell", Safe(function(tip) SpellTooltip(tip, nil) end))
  end
end

--------------------------------------------------------------------------------
-- /water
--------------------------------------------------------------------------------

local function Summary()
  local c = ns.Char(false)
  local water, chars = ns.Total("water")
  local food = ns.Total("food")
  if c then
    ns.Print(("%s has conjured %s%s|r water and %s%s|r food."):format(
      c.name, WHITE, ns.Num(c.water), WHITE, ns.Num(c.food)))
    ns.Print(("This session: %s water, %s food. Counting since %s."):format(
      ns.Num(ns.session.water), ns.Num(ns.session.food), date("%Y-%m-%d", c.since or time())))
  else
    ns.Print("this character doesn't conjure.")
  end
  if chars > 1 or (not c and chars > 0) then
    ns.Print(("All characters: %s water, %s food."):format(ns.Num(water), ns.Num(food)))
  end
end

local function AllChars()
  local list = {}
  for _, c in pairs(ns.db.chars) do list[#list + 1] = c end
  if #list == 0 then
    ns.Print("nothing counted yet.")
    return
  end
  table.sort(list, function(a, b)
    if (a.water or 0) ~= (b.water or 0) then return (a.water or 0) > (b.water or 0) end
    return tostring(a.name) < tostring(b.name)
  end)
  for _, c in ipairs(list) do
    ns.Print(("%s: %s water, %s food"):format(c.name, ns.Num(c.water), ns.Num(c.food)))
  end
end

local function Ranks()
  local c = ns.Char(false)
  if not (c and c.items and next(c.items)) then
    ns.Print("nothing counted on this character yet.")
    return
  end
  for _, kind in ipairs(ns.KINDS) do
    local ids = {}
    for id in pairs(c.items) do
      if ns.ITEM_KIND[id] == kind then ids[#ids + 1] = id end
    end
    table.sort(ids, function(a, b) return (ns.ITEMS[kind][a] or 99) < (ns.ITEMS[kind][b] or 99) end)
    for _, id in ipairs(ids) do
      ns.Print(("%s x%s"):format(ns.ItemLabel(id), ns.Num(c.items[id])))
    end
  end
end

local function Help()
  ns.Print("commands:")
  ns.Print("/water - your totals and this session")
  ns.Print("/water all - every character on the account")
  ns.Print("/water ranks - this character's totals per water and food rank")
  ns.Print(("/water tooltip - tooltip line on/off (now %s)"):format(ns.db.settings.tooltip and "on" or "off"))
  local step = tonumber(ns.db.settings.milestone) or 0
  ns.Print(("/water milestone <number|off> - chat message every N water (now %s)"):format(
    step > 0 and ns.Num(step) or "off"))
  ns.Print("/water reset - set this character's count back to 0")
end

local resetAsked = false

function ns.Command(msg)
  msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  local cmd, arg = msg:match("^(%S*)%s*(.-)$")
  if cmd ~= "reset" then resetAsked = false end
  if cmd == "" then
    Summary()
  elseif cmd == "all" then
    AllChars()
  elseif cmd == "ranks" then
    Ranks()
  elseif cmd == "tooltip" then
    ns.db.settings.tooltip = not ns.db.settings.tooltip
    ns.Print("tooltip line " .. (ns.db.settings.tooltip and "on." or "off."))
  elseif cmd == "milestone" then
    local n = tonumber(arg)
    if arg == "off" or n == 0 then
      ns.db.settings.milestone = 0
      ns.Print("milestone messages off.")
    elseif n and n > 0 then
      ns.db.settings.milestone = math.floor(n)
      ns.Print(("a message every %s water."):format(ns.Num(n)))
    else
      ns.Print("usage: /water milestone <number|off>")
    end
  elseif cmd == "reset" then
    local c = ns.Char(false)
    if not c then
      ns.Print("nothing to reset on this character.")
    elseif arg == "yes" or resetAsked then
      resetAsked = false
      c.water, c.food, c.items, c.since, c.last = 0, 0, {}, time(), nil
      ns.session.water, ns.session.food = 0, 0
      ns.Print(c.name .. "'s count is back to 0.")
    else
      resetAsked = true
      ns.Print(("this sets %s's %s water back to 0. Type /water reset again to confirm."):format(
        c.name, ns.Num(c.water)))
    end
  else
    Help()
  end
end

SLASH_WATERCOUNTER1 = "/water"
SLASH_WATERCOUNTER2 = "/watercounter"
SlashCmdList.WATERCOUNTER = function(msg) ns.Command(msg) end
