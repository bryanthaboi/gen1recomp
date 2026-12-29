local Fill = require("src.ui.g3u.ds.Fill")
local Identity = require("src.online.xgen.Identity")

local Text = {}

local MON, FIELD = 14, 15
local STATS = { attack = 0, defense = 1, spAtk = 2, spDef = 3, speed = 4, accuracy = 5, evasion = 6 }
local REFLECT, SCREEN, MIST = 115, 113, 54
local OFF = { [REFLECT] = 126, [SCREEN] = 130, [MIST] = 138 }

local LINES, SILENT = {}, {}
local function add(rows)
  for name, row in pairs(rows) do LINES["STRINGID_" .. name] = row end
end
local function each(kind, role, ids)
  for name, id in pairs(ids) do LINES["STRINGID_" .. name] = { id, kind, role } end
end

each("field", nil, { BUTNOEFFECT = 68, CRITICALHIT = 81, ONEHITKO = 97, NOTVERYEFFECTIVE = 79, SUPEREFFECTIVE = 78,
  BUTNOTHINGHAPPENED = 102, BUTITFAILED = 71, ITHURTCONFUSION = 80, MIRRORMOVEFAILED = 71, STARTEDTORAIN = 85,
  DOWNPOURSTARTED = 85, RAINSTOPPED = 90, SANDSTORMBREWED = 86, SANDSTORMRAGES = 95, SANDSTORMISRAGING = 95,
  SANDSTORMSUBSIDED = 91, SUNLIGHTGOTBRIGHT = 84, SUNLIGHTFADED = 89, STARTEDHAIL = 87, HAILCONTINUES = 96,
  HAILSTOPPED = 92, FAILEDTOSPITUP = 71, FAILEDTOSWALLOW = 71, PKMNCANTSTOCKPILE = 71, STATCHANGESGONE = 101,
  COINSSCATTERED = 122, TOOWEAKFORSUBSTITUTE = 123, SHAREDPAIN = 113, BELLCHIMED = 111, FAINTINTHREE = 119,
  NOPPLEFT = 82, BUTNOPPLEFT = 82, ELECTRICITYWEAKENED = 115, FIREWEAKENED = 114, SOOTHINGAROMA = 112,
  CANTESCAPE = 74, CANTESCAPE2 = 74 })

each("mon", "atk", { ATTACKERFAINTED = 0, PKMNFASTASLEEP = 309, PKMNHURTBYPOISON = 243, PKMNHURTBYBURN = 261,
  PKMNISFROZEN = 291, PKMNWASDEFROSTED2 = 294, PKMNISPARALYZED = 276, PKMNISCONFUSED = 348, PKMNHEALEDCONFUSION = 351,
  PKMNIMMOBILIZEDBYLOVE = 336, PKMNFLINCHED = 363, PKMNWENTTOSLEEP = 306, PKMNBEGANTONAP = 306, PKMNSLEPTHEALTHY = 638,
  PKMNWHIPPEDWHIRLWIND = 547, PKMNTOOKSUNLIGHT = 553, PKMNLOWEREDHEAD = 556, PKMNISGLOWING = 550, PKMNFLEWHIGH = 529,
  PKMNDUGHOLE = 538, PKMNHIDUNDERWATER = 535, PKMNSPRANGUP = 544, PKMNCRASHED = 902, PKMNGETTINGPUMPED = 1041,
  PKMNHITWITHRECOIL = 378, PKMNPROTECTEDITSELF2 = 517, PKMNSAPPEDBYLEECHSEED = 610, PKMNWOKEUP = 312,
  PKMNWOKEUPINUPROAR = 706, PKMNCAUSEDUPROAR = 703, PKMNMAKINGUPROAR = 715, PKMNCALMEDDOWN = 718,
  PKMNSTORINGENERGY = 745, PKMNUNLEASHEDENERGY = 748, PKMNFATIGUECONFUSION = 360, PKMNMADESUBSTITUTE = 785,
  PKMNHASSUBSTITUTE = 788, PKMNMUSTRECHARGE = 848, PKMNMOVEDISABLEDNOMORE = 598, PKMNENCOREENDED = 562,
  PKMNTRYINGTOTAKEFOE = 626, PKMNLOCKEDINNIGHTMARE = 324, PKMNAFFLICTEDBYCURSE = 1071, PKMNBRACEDITSELF = 511,
  PKMNCUTHPMAXEDATTACK = 613, PKMNFLEDFROMBATTLE = 767, PKMNFORESAWATTACK = 1074, PKMNCENTERATTENTION = 670,
  PKMNCHARGINGPOWER = 664, PKMNSTATUSNORMAL = 342, PKMNTIGHTENINGFOCUS = 616, PKMNSWITCHEDITEMS = 682,
  PKMNPLANTEDROOTS = 736, PKMNABSORBEDNUTRIENTS = 739, PKMNSWAPPEDABILITIES = 508, PKMNSEALEDOPPONENTMOVE = 586,
  PKMNWANTSGRUDGE = 632, PKMNSHROUDEDITSELF = 761, PKMNWAITSFORTARGET = 751, PKMNLOSTFOCUS = 366,
  PKMNALREADYASLEEP2 = 315, PKMNBUFFETEDBYSANDSTORM = 396, PKMNPELTEDBYHAIL = 399, PKMNCHOSEXASDESTINY = 1077 })

each("mon", "def", { AVOIDEDDAMAGE = 213, PKMNAVOIDEDATTACK = 213, PKMNEVADEDATTACK = 213, ITDOESNTAFFECT = 210,
  TARGETFAINTED = 0, PKMNPROTECTEDITSELF = 523, PKMNALREADYASLEEP = 315, PKMNWASNTAFFECTED = 216,
  PKMNALREADYPOISONED = 249, PKMNENERGYDRAINED = 899, PKMNALREADYHASBURN = 267, PKMNWASDEFROSTED = 294,
  PKMNISALREADYPARALYZED = 282, PKMNHEALEDPARALYSIS = 279, PKMNDREAMEATEN = 899, PKMNALREADYCONFUSED = 354,
  PKMNFELLINLOVE = 327, PKMNREGAINEDHEALTH = 387, PKMNHPFULL = 893, PKMNUSEDSAFEGUARD = 839,
  PKMNTRAPPEDINVORTEX = 824, PKMNTRAPPEDBYSANDTOMB = 833, PKMNSEEDED = 607, PKMNCANTSLEEPINUPROAR = 712,
  PKMNUNAFFECTED = 216, SUBSTITUTEDAMAGED = 791, PKMNSUBSTITUTEFADED = 794, PKMNRAGEBUILDING = 532,
  PKMNGOTENCORE = 559, TARGETCANTESCAPENOW = 872, PKMNFELLINTONIGHTMARE = 321, PKMNENDUREDHIT = 514,
  PKMNSUBJECTEDTOTORMENT = 577, PKMNFELLFORTAUNT = 568, PKMNANCHOREDITSELF = 742, PKMNWASDRAGGEDOUT = 845,
  PKMNWASMADEDROWSY = 667, PKMNIDENTIFIED = 369, PKMNTOOKFOE = 629 })

each("mon", "eff", { PKMNFELLASLEEP = 306, PKMNWASPOISONED = 234, PKMNBADLYPOISONED = 237, PKMNWASBURNED = 255,
  PKMNWASFROZEN = 288, PKMNWASPARALYZED = 273, PKMNWASCONFUSED = 345 })
each("mon", "scrActive", { PKMNPROTECTEDBYMIST = 842, PKMNHURTBYSPIKES = 851 })
each("mon", "active", { PKMNHASNOMOVESLEFT = 836, PKMNCANTUSEMOVETORMENT = 580 })

add({
  ATTACKMISSED = { 213, "mon", "atk", across = true },
  HITXTIMES = { 32, "field", value = "buff1" }, NATUREPOWERTURNEDINTO = { 121, "field", value = "currentMove" },
  PKMNWASDEFROSTEDBY = { 303, "mon", "atk", value = "currentMove" }, PKMNCHANGEDTYPE = { 896, "mon", "atk", value = "buff1" },
  PKMNHURTBY = { 372, "mon", "atk", value = "buff1" }, PKMNFREEDFROM = { 375, "mon", "atk", value = "buff1" },
  PKMNGOTFREE = { 375, "mon", "atk", value = "buff1" }, PKMNSTOCKPILED = { 721, "mon", "atk", value = "buff1" },
  PKMNMOVEWASDISABLED = { 592, "mon", "def", value = "buff1" }, PKMNSKETCHEDMOVE = { 691, "mon", "atk", value = "buff1" },
  PKMNLEARNEDMOVE2 = { 688, "mon", "atk", value = "buff1" },
  PKMNREDUCEDPP = { 641, "mon", "def", value = "buff1", more = "buff2" },
  PKMNPERISHCOUNTFELL = { 860, "mon", "atk", value = "buff1" }, PKMNBLEWAWAYSPIKES = { 782, "mon", "atk", move = 191 },
  PKMNSHEDLEECHSEED = { 782, "mon", "atk", move = 73 }, PKMNTOOKATTACK = { 1080, "mon", "def", value = "buff1" },
  PKMNLOSTPPGRUDGE = { 635, "mon", "atk", value = "buff1" }, PKMNMOVEBOUNCED = { 764, "mon", "atk", value = "currentMove" },
  PKMNMOVEISDISABLED = { 595, "mon", "active", value = "currentMove" },
  PKMNCANTUSEMOVETAUNT = { 571, "mon", "active", value = "currentMove" },
  PKMNCANTUSEMOVESEALED = { 589, "mon", "active", value = "currentMove" },
  PKMNWISHCAMETRUE = { 700, "mon", mover = true },

  PKMNINLOVE = { 333, "mon", "atk", "scrActive" }, PKMNREADYTOHELP = { 1044, "mon", "atk", "def" },
  PKMNCOPIEDSTATCHANGES = { 1047, "mon", "atk", "def" }, PKMNSQUEEZEDBYBIND = { 804, "facing", "def", "atk" },
  PKMNWRAPPEDBY = { 811, "facing", "def", "atk" }, PKMNCLAMPED = { 818, "facing", "def", "atk" },
  PKMNTOOKAIM = { 652, "facing", "atk", "def" }, PKMNLAIDCURSE = { 1065, "facing", "atk", "def" },
  PKMNSNATCHEDMOVE = { 755, "facing", "def", "scrActive" }, PKMNTRANSFORMEDINTO = { 645, "facing", "atk", across = true },

  PKMNRAISEDSPDEF = { 128, "team", "atk" }, PKMNRAISEDSPDEFALITTLE = { 128, "team", "atk" },
  PKMNRAISEDDEF = { 124, "team", "atk" }, PKMNRAISEDDEFALITTLE = { 124, "team", "atk" },
  PKMNCOVEREDBYVEIL = { 132, "team", "atk" }, PKMNSAFEGUARDEXPIRED = { 134, "team", "atk" },
  PKMNSHROUDEDINMIST = { 136, "team", "atk" }, SPIKESSCATTERED = { 148, "team", "def" },
})

for name, role in pairs({ ATTACKERSSTATROSE = "atk", ATTACKERSSTATFELL = "atk", DEFENDERSSTATROSE = "def",
  DEFENDERSSTATFELL = "def" }) do
  LINES["STRINGID_" .. name] = { 27, "mon", role, stat = true }
end
LINES.STRINGID_STATSWONTINCREASE = { 153, "mon", "atk", limit = true }
LINES.STRINGID_STATSWONTDECREASE = { 174, "mon", "def", limit = true }

for name in ([[RAINCONTINUES DOWNPOURCONTINUES ITISRAINING SUNLIGHTSTRONG THEWALLSHATTERED PKMNATTACK ITEMSCANTBEUSEDNOW
  STATSWONTINCREASE2 STATSWONTDECREASE2]]):gmatch("%S+") do
  SILENT["STRINGID_" .. name] = true
end

Text.LINES, Text.SILENT = LINES, SILENT

function Text.names(data)
  return {
    move = function(id) return data:move(id).name end,
    species = function(id) return data:personal(id).name end,
    type = function(id)
      local name = Identity.GEN3_TYPES[id]
      for own, known in pairs(Identity.GEN5_TYPES) do if known == name then return data.text:get(199, own) end end
      return name
    end,
  }
end

local function rows(row, fill)
  if row.limit then return row[1] + 3 * STATS[fill.buff1] end
  if not row.stat then return row[1] end
  local delta = Fill.delta(fill)
  return (delta >= 2 and 48 or delta >= 1 and 27 or delta <= -2 and 111 or 90) + 3 * STATS[fill.stat]
end

function Text.line(battle, id, fill, ctx)
  if id == "STRINGID_MAGNITUDESTRENGTH" then return battle:msg(FIELD, 100 + tonumber(fill.buff1)) end
  local gone = id == "STRINGID_PKMNSXWOREOFF" and OFF[Fill.moveOf(fill.buff1)]
  local row = gone and { gone, "team", "atk" } or LINES[id]
  if not row then return nil end
  local names, values = Text.names(battle.data), {}
  local function value(key)
    local v = fill[key]
    if key == "currentMove" then v = { move = Fill.moveOf(v) } end
    v = Fill.value(v, names)
    values[#values + 1] = v ~= nil and tostring(v) or ""
  end
  local seat, index = Fill.who(fill, row[3])
  if row.mover then seat = ctx.about or ctx.mover end
  if row.across and row[2] == "mon" then seat, index = 1 - seat, nil end
  if row[2] == "team" then return battle:msg(FIELD, row[1] + (seat == ctx.seat and 0 or 1)) end
  local mon = seat and ctx.mon(seat, index)
  if mon then values[1] = battle:label(mon) end
  local number = rows(row, fill)
  if row[2] == "facing" then
    number = number + (seat == ctx.seat and 1 or 4)
  elseif row[2] == "mon" then
    number = number + (seat == ctx.seat and 0 or 2)
  end
  if row[2] == "facing" or row[4] then
    local other, at = 1 - seat, nil
    if row[4] then other, at = Fill.who(fill, row[4]) end
    values[2] = battle:label(ctx.mon(other, at))
  end
  if row.move then values[#values + 1] = names.move(row.move) end
  if row.value then value(row.value) end
  if row.more then value(row.more) end
  return battle:msg(row[2] == "field" and FIELD or MON, number, unpack(values)), mon
end

return Text
