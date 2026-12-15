-- Water Counter scenarios. Loaded after mock.lua and the addon files; MODE is "mage" or "other".
local ns = ADDON_NS
local passed, failed = 0, 0

local function check(name, cond, detail)
  if cond then
    passed = passed + 1
  else
    failed = failed + 1
    table.insert(MOCK.prints, "FAIL " .. name .. (detail and (" (" .. tostring(detail) .. ")") or ""))
  end
end

local function printed(pattern, from)
  for i = from or 1, #MOCK.prints do
    if MOCK.prints[i]:find(pattern) then return true end
  end
  return false
end

local function count(pattern, from)
  local n = 0
  for i = from or 1, #MOCK.prints do
    if MOCK.prints[i]:find(pattern) then n = n + 1 end
  end
  return n
end

local function add(id, n) MOCK.inv[id] = (MOCK.inv[id] or 0) + n end
local function bags() MOCK.Fire("BAG_UPDATE_DELAYED") end
local function cast(spellID) MOCK.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-guid", spellID) end
local function water() local c = ns.Char(false) return c and c.water end
local function slash(msg) SlashCmdList.WATERCOUNTER(msg) end

local CRYSTAL, CINNAMON, LINEN, NEW_WATER, NEW_JUNK = 8079, 22895, 2589, 250001, 250002

if MODE == "other" then
  -- A warrior on an account where a mage already counted water.
  MOCK.class, MOCK.name = "WARRIOR", "Bren"
  WaterCounterDB = { chars = { ["Tilly-Testrealm"] = { name = "Tilly", water = 1234, food = 10, items = {} } } }
  MOCK.Fire("ADDON_LOADED", "WaterCounter")
  MOCK.Fire("PLAYER_LOGIN")
  check("other: no counting events", not MOCK.Registered("BAG_UPDATE_DELAYED"))
  check("other: no own record", ns.Char(false) == nil)
  local tip = MOCK.ShowTooltip("Item", CRYSTAL)
  check("other: account line", tip:find("Water conjured %(all characters%):|r |cffffffff1,234") ~= nil, tip)
  local mark = #MOCK.prints + 1
  slash("")
  check("other: summary says no conjuring", printed("doesn't conjure", mark))
  check("other: summary shows account", printed("All characters: 1,234 water, 10 food", mark))
  table.insert(MOCK.prints, ("passed %d, failed %d"):format(passed, failed))
  return failed
end

-- login with 20 water left from before logout
add(CRYSTAL, 20)
MOCK.Fire("ADDON_LOADED", "WaterCounter")
MOCK.Fire("PLAYER_LOGIN")
check("db created", type(WaterCounterDB) == "table" and WaterCounterDB.settings.tooltip == true)
check("mage gets a record at login", water() == 0)
check("counting events registered", MOCK.Registered("BAG_UPDATE_DELAYED") and MOCK.Registered("TRADE_SHOW"))
MOCK.Fire("PLAYER_ENTERING_WORLD", true, false)
check("water from before login not counted", water() == 0)

-- bags that finish loading a moment after login are not counted
MOCK.Advance(1)
add(CRYSTAL, 40)
bags()
check("late-loading bags not counted", water() == 0, water())

-- a normal conjure
MOCK.Advance(11)
cast(10140)
add(CRYSTAL, 20)
bags()
check("conjure counted", water() == 20, water())
check("session counted", ns.session.water == 20)
check("per item counted", ns.Char(false).items[CRYSTAL] == 20)

-- in combat the spell ID is secret: the bags alone count
MOCK.Advance(5)
cast(MOCK.SECRET)
add(CRYSTAL, 20)
bags()
check("secret spell ID: counted by bags", water() == 40, water())

-- drinking lowers the bags, nothing changes; the next conjure counts from the new level
MOCK.Advance(5)
add(CRYSTAL, -1)
bags()
check("drinking ignored", water() == 40)
cast(10140)
add(CRYSTAL, 20)
bags()
check("conjure after drinking", water() == 60, water())

-- water traded from another mage is not counted
MOCK.Advance(5)
MOCK.Fire("TRADE_SHOW")
MOCK.Fire("TRADE_CLOSED")
add(CRYSTAL, 10)
bags()
check("traded water not counted", water() == 60, water())
MOCK.Advance(1)
add(CRYSTAL, 5)
bags()
check("still not counted in the grace time", water() == 60, water())

-- conjuring while a trade is open (Water Dispenser's conjure buttons) counts
MOCK.Advance(5)
MOCK.Fire("TRADE_SHOW")
cast(10140)
add(CRYSTAL, 20)
bags()
check("conjure during a trade counted", water() == 80, water())

-- the bag update can come in just before the cast event
MOCK.Advance(5)
add(CRYSTAL, 20)
bags()
check("gain during trade waits for a cast", water() == 80, water())
MOCK.Advance(0.2)
cast(10140)
check("late cast event counts it", water() == 100, water())
MOCK.Fire("TRADE_CLOSED")

-- a pending cast runs out
MOCK.Advance(5)
MOCK.Fire("TRADE_SHOW")
cast(10140) -- bags full, nothing made
MOCK.Advance(4)
add(CRYSTAL, 10)
bags()
check("expired cast does not vouch", water() == 100, water())
MOCK.Fire("TRADE_CLOSED")

-- water taken out of the bank is not counted
MOCK.Advance(5)
MOCK.Fire("BANKFRAME_OPENED")
add(CRYSTAL, 20)
bags()
MOCK.Fire("BANKFRAME_CLOSED")
check("bank water not counted", water() == 100, water())

-- food counts on its own
MOCK.Advance(5)
cast(28612)
add(CINNAMON, 20)
bags()
check("food counted", ns.Char(false).food == 20)
check("food leaves water alone", water() == 100)

-- an unknown rank whose name is Conjure Water still vouches
MOCK.Advance(5)
MOCK.Fire("TRADE_SHOW")
cast(999001)
add(CRYSTAL, 20)
bags()
check("spell matched by name", water() == 120, water())
MOCK.Fire("TRADE_CLOSED")
check("other spells ignored", ns.KindOfSpell(133) == nil)

-- milestones
MOCK.Advance(5)
WaterCounterDB.settings.milestone = 50
local mark = #MOCK.prints + 1
cast(10140)
add(CRYSTAL, 20)
bags()
check("milestone message", printed("140|r water conjured on Tilly", mark) == false and printed("100|r water conjured on Tilly", mark) == false, "wrong number")
check("milestone crossed 100->140 at 150? no", count("water conjured on", mark) == 0)
cast(10140)
add(CRYSTAL, 20)
bags()
check("milestone at 150", printed("150|r water conjured on Tilly!", mark), table.concat(MOCK.prints, " | ", mark))
check("one milestone message", count("water conjured on", mark) == 1)

-- a water this addon does not know yet is learned from a conjure cast
MOCK.Advance(5)
MOCK.consumables[NEW_WATER] = true
MOCK.itemNames[NEW_WATER] = "Conjured Glacier Water"
cast(10140)
add(NEW_WATER, 20)
bags()
check("unknown water waits", water() == 160, water())
MOCK.Advance(4)
check("unknown water learned", ns.ITEM_KIND[NEW_WATER] == "water" and WaterCounterDB.learned[NEW_WATER] == "water")
check("unknown water counted", water() == 180, water())
check("learn message", printed("learned a new conjured water"))
cast(10140)
add(NEW_WATER, 20)
bags()
check("learned water counts directly", water() == 200, water())

-- something else that is not a consumable is not learned
MOCK.Advance(5)
cast(10140)
add(NEW_JUNK, 1)
bags()
MOCK.Advance(4)
check("non-consumable not learned", ns.ITEM_KIND[NEW_JUNK] == nil and water() == 200, water())

-- secret bag data is skipped, no error
MOCK.Advance(5)
MOCK.secretBags = true
bags()
MOCK.secretBags = false
bags()
check("secret bag counts survive", water() == 200, water())

-- /reload: new baseline, a short quiet time
MOCK.Advance(5)
MOCK.Fire("PLAYER_ENTERING_WORLD", false, true)
add(CRYSTAL, 30)
bags()
check("reload quiet time", water() == 200, water())
MOCK.Advance(11)
-- a plain loading screen keeps the baseline and counts on
MOCK.Fire("PLAYER_ENTERING_WORLD", false, false)
cast(10140)
add(CRYSTAL, 20)
bags()
check("loading screen keeps counting", water() == 220, water())

-- tooltips
local tip = MOCK.ShowTooltip("Item", CRYSTAL)
check("item tooltip line", tip:find("Water conjured:|r |cffffffff220|r") ~= nil, tip)
check("item tooltip session", tip:find("this session") ~= nil, tip)
check("no account line with one character", tip:find("All characters") == nil, tip)
tip = MOCK.ShowTooltip("Item", CRYSTAL, true)
check("no duplicate line", select(2, tip:gsub("Water conjured", "")) == 1, tip)
check("other items untouched", MOCK.ShowTooltip("Item", LINEN) == "")
check("food tooltip", MOCK.ShowTooltip("Item", CINNAMON):find("Food conjured:|r |cffffffff20|r") ~= nil)
check("spell tooltip", MOCK.ShowTooltip("Spell", 10140):find("Water conjured") ~= nil)
check("spell by name tooltip", MOCK.ShowTooltip("Spell", 999001):find("Water conjured") ~= nil)
check("other spell untouched", MOCK.ShowTooltip("Spell", 133) == "")
check("learned water tooltip", MOCK.ShowTooltip("Item", NEW_WATER):find("Water conjured") ~= nil)
MOCK.tipItemLink = MOCK.SECRET
check("secret item id: no line, no error", MOCK.ShowTooltip("Item", MOCK.SECRET) == "" and ns.lastError == nil, ns.lastError)
MOCK.tipItemLink = "|cffffffff|Hitem:8079::::::::|h[Conjured Crystal Water]|h|r"
check("id from GetItem link", MOCK.ShowTooltip("Item", nil):find("Water conjured") ~= nil)
MOCK.tipSpellID = 10140
check("id from GetSpell", MOCK.ShowTooltip("Spell", MOCK.SECRET):find("Water conjured") ~= nil)

-- a second character on the account
WaterCounterDB.chars["Aldric-Testrealm"] = { name = "Aldric", water = 5000, food = 0, items = {} }
tip = MOCK.ShowTooltip("Item", CRYSTAL)
check("account line", tip:find("All characters: 5,220") ~= nil, tip)

-- commands
mark = #MOCK.prints + 1
slash("")
check("summary", printed("Tilly has conjured |cffffffff220|r water and |cffffffff20|r food", mark),
  table.concat(MOCK.prints, " | ", mark))
check("summary session", printed("This session: 220 water, 20 food", mark))
check("summary account", printed("All characters: 5,220 water, 20 food", mark))
mark = #MOCK.prints + 1
slash("all")
check("all sorted", MOCK.prints[mark]:find("Aldric: 5,000") and MOCK.prints[mark + 1]:find("Tilly: 220"))
mark = #MOCK.prints + 1
slash("ranks")
check("ranks", printed("Conjured Crystal Water%]|h|r x180", mark) and printed("Conjured Glacier Water%]|h|r x40", mark)
  and printed("Conjured Cinnamon Roll%]|h|r x20", mark), table.concat(MOCK.prints, " | ", mark))
slash("tooltip")
check("tooltip off", WaterCounterDB.settings.tooltip == false and MOCK.ShowTooltip("Item", CRYSTAL) == "")
slash("tooltip")
check("tooltip on", WaterCounterDB.settings.tooltip == true)
slash("milestone off")
check("milestone off", WaterCounterDB.settings.milestone == 0)
slash("milestone 2500")
check("milestone set", WaterCounterDB.settings.milestone == 2500)
mark = #MOCK.prints + 1
slash("milestone abc")
check("milestone usage", printed("usage", mark) and WaterCounterDB.settings.milestone == 2500)
mark = #MOCK.prints + 1
slash("help")
check("help", printed("/water ranks", mark))
mark = #MOCK.prints + 1
slash("reset")
check("reset asks first", water() == 220 and printed("again to confirm", mark))
slash("all")
slash("reset")
check("reset needs two in a row", water() == 220)
slash("reset")
slash("reset")
check("reset", water() == 0 and ns.session.water == 0 and next(ns.Char(false).items) == nil)
check("other character kept", WaterCounterDB.chars["Aldric-Testrealm"].water == 5000)
check("number format", ns.Num(1234567) == "1,234,567" and ns.Num(999) == "999" and ns.Num(1000) == "1,000")

table.insert(MOCK.prints, ("passed %d, failed %d"):format(passed, failed))
return failed
