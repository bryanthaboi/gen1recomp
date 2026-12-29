local Fill = require("src.ui.g3u.ds.Fill")
local Rules = require("src.core.game4.battle.Rules")

local Text = {}

local STATS = { spAtk = "specialAttack", spDef = "specialDefense" }
local WEATHER_MOVE = { STRINGID_PKMNBUFFETEDBYSANDSTORM = 201, STRINGID_PKMNPELTEDBYHAIL = 258 }

local function one(role, ids)
  local out = {}
  for name, id in pairs(ids) do out[name] = { id, role } end
  return out
end

local LINES = {}
local function add(rows)
  for name, row in pairs(rows) do LINES["STRINGID_" .. name] = row end
end

add(one(nil, { BUTNOEFFECT = 607, THEWALLSHATTERED = 606, CRITICALHIT = 774, ONEHITKO = 775,
  NOTVERYEFFECTIVE = 779, SUPEREFFECTIVE = 780, BUTNOTHINGHAPPENED = 795, BUTITFAILED = 796, ITHURTCONFUSION = 797,
  MIRRORMOVEFAILED = 798, STARTEDTORAIN = 799, DOWNPOURSTARTED = 800, RAINCONTINUES = 801, DOWNPOURCONTINUES = 802,
  RAINSTOPPED = 803, SANDSTORMBREWED = 804, SANDSTORMRAGES = 805, SANDSTORMSUBSIDED = 806, SUNLIGHTGOTBRIGHT = 807,
  SUNLIGHTSTRONG = 808, SUNLIGHTFADED = 809, STARTEDHAIL = 810, HAILCONTINUES = 811, HAILSTOPPED = 812,
  FAILEDTOSPITUP = 814, FAILEDTOSWALLOW = 815, STATCHANGESGONE = 817, COINSSCATTERED = 818, TOOWEAKFORSUBSTITUTE = 819,
  SHAREDPAIN = 820, BELLCHIMED = 821, FAINTINTHREE = 822, NOPPLEFT = 823, BUTNOPPLEFT = 824, ITISRAINING = 872,
  SANDSTORMISRAGING = 873, ELECTRICITYWEAKENED = 587, FIREWEAKENED = 588, SOOTHINGAROMA = 592,
  ITEMSCANTBEUSEDNOW = 593, CANTESCAPE2 = 794, CANTESCAPE = 794 }))

add(one("atk", { ATTACKERFAINTED = 30, ATTACKMISSED = 12, PKMNFASTASLEEP = 299, PKMNHURTBYPOISON = 73,
  PKMNHURTBYBURN = 95, PKMNISFROZEN = 111, PKMNWASDEFROSTED2 = 114, PKMNISPARALYZED = 130, PKMNISCONFUSED = 150,
  PKMNHEALEDCONFUSION = 153, PKMNIMMOBILIZEDBYLOVE = 172, PKMNFLINCHED = 181, PKMNWENTTOSLEEP = 205, PKMNBEGANTONAP = 205,
  PKMNSLEPTHEALTHY = 208, PKMNWHIPPEDWHIRLWIND = 211, PKMNTOOKSUNLIGHT = 214, PKMNLOWEREDHEAD = 217,
  PKMNISGLOWING = 220, PKMNFLEWHIGH = 223, PKMNDUGHOLE = 226, PKMNHIDUNDERWATER = 229, PKMNSPRANGUP = 232,
  PKMNCRASHED = 268, PKMNGETTINGPUMPED = 276, PKMNHITWITHRECOIL = 279, PKMNPROTECTEDITSELF2 = 282,
  PKMNSAPPEDBYLEECHSEED = 296, PKMNWOKEUP = 302, PKMNWOKEUPINUPROAR = 305, PKMNCAUSEDUPROAR = 308,
  PKMNMAKINGUPROAR = 311, PKMNCALMEDDOWN = 314, PKMNCANTSTOCKPILE = 320, PKMNSTORINGENERGY = 332,
  PKMNUNLEASHEDENERGY = 335, PKMNFATIGUECONFUSION = 338, PKMNMADESUBSTITUTE = 348, PKMNHASSUBSTITUTE = 351,
  PKMNMUSTRECHARGE = 360, PKMNMOVEDISABLEDNOMORE = 369, PKMNENCOREENDED = 375, PKMNTRYINGTOTAKEFOE = 388,
  PKMNLOCKEDINNIGHTMARE = 414, PKMNAFFLICTEDBYCURSE = 424, PKMNBRACEDITSELF = 442, PKMNCUTHPMAXEDATTACK = 449,
  PKMNFLEDFROMBATTLE = 469, PKMNFORESAWATTACK = 472, PKMNCENTERATTENTION = 484, PKMNCHARGINGPOWER = 487,
  PKMNSTATUSNORMAL = 491, PKMNTIGHTENINGFOCUS = 497, PKMNSWITCHEDITEMS = 510, PKMNPLANTEDROOTS = 536,
  PKMNABSORBEDNUTRIENTS = 539, PKMNSWAPPEDABILITIES = 559, PKMNSEALEDOPPONENTMOVE = 562, PKMNWANTSGRUDGE = 565,
  PKMNSHROUDEDITSELF = 571, PKMNWAITSFORTARGET = 577, PKMNLOSTFOCUS = 600, STATSWONTINCREASE2 = 768,
  PKMNALREADYASLEEP2 = 57 }))

add(one("def", { AVOIDEDDAMAGE = 18, PKMNAVOIDEDATTACK = 24, PKMNEVADEDATTACK = 293, ITDOESNTAFFECT = 27,
  TARGETFAINTED = 30, PKMNPROTECTEDITSELF = 15, PKMNALREADYASLEEP = 57, PKMNWASNTAFFECTED = 60,
  PKMNALREADYPOISONED = 76, PKMNENERGYDRAINED = 82, PKMNALREADYHASBURN = 98, PKMNWASDEFROSTED = 114,
  PKMNISALREADYPARALYZED = 133, PKMNHEALEDPARALYSIS = 136, PKMNDREAMEATEN = 139, PKMNALREADYCONFUSED = 159,
  PKMNFELLINLOVE = 162, PKMNREGAINEDHEALTH = 184, PKMNHPFULL = 187, PKMNUSEDSAFEGUARD = 200,
  PKMNTRAPPEDINVORTEX = 242, PKMNTRAPPEDBYSANDTOMB = 245, PKMNSEEDED = 290, PKMNCANTSLEEPINUPROAR = 323,
  PKMNUNAFFECTED = 342, SUBSTITUTEDAMAGED = 354, PKMNSUBSTITUTEFADED = 357, PKMNRAGEBUILDING = 363,
  PKMNGOTENCORE = 372, TARGETCANTESCAPENOW = 408, PKMNFELLINTONIGHTMARE = 411, PKMNENDUREDHIT = 445,
  PKMNSUBJECTEDTOTORMENT = 494, PKMNFELLFORTAUNT = 500, PKMNANCHOREDITSELF = 542, PKMNWASDRAGGEDOUT = 603,
  STATSWONTDECREASE2 = 771 }))

add(one("eff", { PKMNFELLASLEEP = 47, PKMNWASPOISONED = 63, PKMNBADLYPOISONED = 79, PKMNWASBURNED = 85,
  PKMNWASFROZEN = 101, PKMNWASPARALYZED = 120, PKMNWASCONFUSED = 156 }))
add(one("scrActive", { PKMNPROTECTEDBYMIST = 273, PKMNHURTBYSPIKES = 429 }))
add(one("active", { PKMNHASNOMOVESLEFT = 608, PKMNCANTUSEMOVETORMENT = 612 }))

add({
  HITXTIMES = { 46, value = "buff1" }, MAGNITUDESTRENGTH = { 448, value = "buff1" },
  PKMNWASDEFROSTEDBY = { 117, "atk", value = "currentMove" }, STATSWONTINCREASE = { 142, "atk", value = "buff1" },
  STATSWONTDECREASE = { 145, "def", value = "buff1" }, PKMNCHANGEDTYPE = { 178, "atk", value = "buff1" },
  PKMNHURTBY = { 262, "atk", value = "buff1" }, PKMNFREEDFROM = { 265, "atk", value = "buff1" },
  PKMNSTOCKPILED = { 317, "atk", value = "buff1" }, PKMNTRANSFORMEDINTO = { 345, "atk", value = "buff1" },
  PKMNMOVEWASDISABLED = { 366, "def", value = "buff1" }, PKMNSKETCHEDMOVE = { 385, "atk", value = "buff1" },
  PKMNLEARNEDMOVE2 = { 836, "atk", value = "buff1" }, PKMNREDUCEDPP = { 398, "def", value = "buff1", more = "buff2" },
  PKMNPERISHCOUNTFELL = { 439, "atk", value = "buff1" }, PKMNBLEWAWAYSPIKES = { 466, "atk", move = 191 },
  PKMNSHEDLEECHSEED = { 466, "atk", move = 73 }, PKMNTOOKATTACK = { 475, "def", value = "buff1" },
  PKMNCHOSEXASDESTINY = { 478, "atk", move = 353 }, PKMNLOSTPPGRUDGE = { 568, "atk", value = "buff1" },
  PKMNMOVEBOUNCED = { 574, "atk", value = "currentMove" }, PKMNMOVEISDISABLED = { 609, "active", value = "currentMove" },
  PKMNCANTUSEMOVETAUNT = { 613, "active", value = "currentMove" },
  PKMNCANTUSEMOVESEALED = { 616, "active", value = "currentMove" },
  NATUREPOWERTURNEDINTO = { 490, move = 267, value = "currentMove" },
  PKMNATTACK = { 481, mover = true, named = "buff1" }, PKMNWISHCAMETRUE = { 533, mover = true, named = "buff1" },

  PKMNINLOVE = { 165, "atk", "scrActive" }, PKMNSQUEEZEDBYBIND = { 235, "def", "atk" },
  PKMNWRAPPEDBY = { 248, "def", "atk" }, PKMNCLAMPED = { 255, "def", "atk" }, PKMNTOOKAIM = { 378, "atk", "def" },
  PKMNTOOKFOE = { 391, "def", "atk" }, PKMNLAIDCURSE = { 417, "atk", "def" }, PKMNIDENTIFIED = { 432, "atk", "def" },
  PKMNCOPIEDSTATCHANGES = { 452, "atk", "def" }, PKMNGOTFREE = { 459, "atk", "def", value = "buff1" },
  PKMNREADYTOHELP = { 503, "atk", "def" }, PKMNWASMADEDROWSY = { 545, "atk", "def" },
  PKMNSNATCHEDMOVE = { 580, "def", "scrActive" },

  PKMNRAISEDSPDEF = { 190, "atk", team = true, value = "currentMove" },
  PKMNRAISEDSPDEFALITTLE = { 192, "atk", team = true, value = "currentMove" },
  PKMNRAISEDDEF = { 194, "atk", team = true, value = "currentMove" },
  PKMNRAISEDDEFALITTLE = { 196, "atk", team = true, value = "currentMove" },
  PKMNCOVEREDBYVEIL = { 198, "atk", team = true }, PKMNSAFEGUARDEXPIRED = { 203, "atk", team = true },
  PKMNSHROUDEDINMIST = { 271, "atk", team = true }, PKMNSXWOREOFF = { 288, "atk", team = true, value = "buff1" },
  SPIKESSCATTERED = { 427, "def", team = true },
})
for name in pairs(WEATHER_MOVE) do LINES[name] = { 285, "atk", weather = true } end

for name, role in pairs({ ATTACKERSSTATROSE = "atk", ATTACKERSSTATFELL = "atk", DEFENDERSSTATROSE = "def",
  DEFENDERSSTATFELL = "def" }) do
  LINES["STRINGID_" .. name] = { 750, role, stat = true }
end

Text.LINES = LINES

function Text.names(cart)
  return {
    move = function(id) return Rules.message(cart, 750, id) end,
    species = function(id) return Rules.message(cart, 237, id) end,
    type = function(id) return Rules.message(cart, 735, id) end,
    stat = function(key) return Rules.statName(cart, STATS[key] or key) end,
  }
end

local function base(row, fill)
  if not row.stat then return row[1] end
  local delta = Fill.delta(fill)
  return delta >= 2 and 753 or delta >= 1 and 750 or delta <= -2 and 765 or 762
end

function Text.line(battle, id, fill, ctx)
  local row = LINES[id]
  if not row then return nil end
  local names = Text.names(battle.cart)
  local number = base(row, fill)
  local mon, values = nil, {}
  local seat, index = Fill.who(fill, row[2])
  if row.mover then seat = ctx.about or ctx.mover end
  if seat then mon = ctx.mon(seat, index) end
  local function value(key)
    local v = fill[key]
    if key == "currentMove" then v = { move = Fill.moveOf(v) } end
    if key == "buff1" and type(v) == "string" then return names.stat(v) end
    local out = Fill.value(v, names)
    return out ~= nil and tostring(out) or ""
  end
  local side = mon and battle:side(mon) or 0
  if row.team then
    values[1] = row.value and value(row.value) or nil
    return battle:_text(number + (side == 0 and 0 or 1), values), number, mon
  end
  if row.weather then
    values = { names.move(WEATHER_MOVE[id]), mon.name }
    return battle:_text(number + side, values), number, mon
  end
  if row.named then values[1] = value(row.named)
  elseif mon then values[1] = mon.name end
  if row.stat then values[2] = names.stat(fill.stat) end
  if row[3] then
    local otherSeat, otherIndex = Fill.who(fill, row[3])
    local other = ctx.mon(otherSeat, otherIndex)
    side = side == 0 and battle:side(other) or 5 + (battle:side(other) == 0 and 0 or 1)
    values[2] = other.name
  end
  if row.move then values[#values + 1] = names.move(row.move) end
  if row.value then values[#values + 1] = value(row.value) end
  if row.more then values[#values + 1] = value(row.more) end
  return battle:_text(number + side, values), number, mon
end

return Text
