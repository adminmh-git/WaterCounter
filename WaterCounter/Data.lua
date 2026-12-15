-- What counts as conjured water and food on WoW Forever.
-- Items and spells come from Water Dispenser's Forever table (Data/Camelot/Collections-Camelot.lua),
-- which its author validated on client 1.60.1.70425. A water or food this list misses is learned the
-- first time a Conjure Water/Food cast makes it (Core.lua, CheckMiss).
local _, ns = ...

-- [itemID] = rank
ns.ITEMS = {
  water = {
    [5350] = 1, -- Conjured Water
    [2288] = 2, -- Conjured Fresh Water
    [2136] = 3, -- Conjured Purified Water
    [3772] = 4, -- Conjured Spring Water
    [8077] = 5, -- Conjured Mineral Water
    [8078] = 6, -- Conjured Sparkling Water
    [8079] = 7, -- Conjured Crystal Water
    [231778] = 8, -- Mountain Spring Water
  },
  food = {
    [5349] = 1, -- Conjured Muffin
    [1113] = 2, -- Conjured Bread
    [1114] = 3, -- Conjured Rye
    [1487] = 4, -- Conjured Pumpernickel
    [8075] = 5, -- Conjured Sourdough
    [8076] = 6, -- Conjured Sweet Roll
    [22895] = 7, -- Conjured Cinnamon Roll
  },
}

-- Every Conjure Water/Food spell ID, learned ranks plus the helper spells some ranks cast.
-- A cast whose spell name matches rank 1's name counts too (KindOfSpell in Core.lua).
ns.SPELLS = {
  water = { 5504, 5505, 5506, 6127, 10138, 10139, 10140, 10141, 10142, 10143, 468766 },
  food = { 587, 597, 990, 6129, 10144, 10145, 10146, 10147, 28612, 1250, 8736 },
}

-- Rank 1 of each spell, for its name in the client's language.
ns.KIND_SPELL = { water = 5504, food = 587 }
ns.KIND_LABEL = { water = "Water", food = "Food" }
ns.KINDS = { "water", "food" }
