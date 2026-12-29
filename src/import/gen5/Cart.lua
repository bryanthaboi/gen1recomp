-- English Black. Cart.paths drives extraction and cache readiness. See PROVENANCE.md.
local Nds = require("src.import.gen5.Nds")
local Narc = require("src.import.gen5.Narc")
local Binary = require("src.import.gen5.Binary")
local GameVersion = require("src.core.GameVersion")
local Cart = {}
Cart.__index = Cart
Cart.maxSpecies = 649
-- Inclusive ranges in wb_sound_data.sdat, excluding the END markers.
Cart.soundProfile = {
  name="Black", lastSong=1177, firstJingle=1300, lastJingle=1330,
  firstEffect=1350, lastEffect=2074, roadSong=1037, lowHpSong=1146,
}
Cart.linearPan = true
Cart.sound = "wb_sound_data.sdat"
Cart.menuTables = "menu_tables"
Cart.areaTables = "area_tables"
Cart.paths = {
  "a/0/0/2", "a/0/0/3", "a/0/2/3", -- interface, field messages, fonts
  "a/0/2/6", "a/1/3/4", "a/2/2/5", "a/2/2/6", "a/1/6/0", "a/1/6/4", "a/1/7/0", -- opening and introduction
  "a/0/3/5", "a/0/3/1", "a/0/2/7", -- Continue, trainer icons, options
  "a/0/8/8", "a/1/5/9", "a/0/9/2", "a/0/9/9", -- Bag, Pokédex, trainers, battle Bag
  "a/0/0/6", "a/0/5/7", -- ball particles and scripted field movements
  "a/1/5/1", "a/1/6/1", -- seasonal titles and Nuvema flyover captions
  "a/1/1/5", "a/1/9/6", -- field item presentations and save panel
  "a/1/8/0", -- trainer portraits for the rival VS cut-in
  "a/2/0/5", "a/1/1/8", "a/1/1/9", -- starter selection, keyboard
  "a/0/0/5", "a/0/5/0", "a/0/7/1", "a/0/8/3", "a/0/3/0", -- windows, clock, field menu, pre-C-Gear
  "a/0/0/7", "a/0/2/5", "a/0/7/6", "a/0/4/0", -- party icons, item art, battle menus
  "a/1/5/2", -- battlefields of every background type
  "a/1/8/2", "a/1/8/9", -- the evolution scene and the hatching of Eggs
  "a/1/0/3", "a/1/0/4", -- trades
  "a/2/1/3", -- the teams of the Record System
  "a/1/3/1", "a/1/7/2", -- the Xtransceiver
  "a/0/4/6", -- the Dress Up screen
  "a/2/2/3", "a/2/3/1", -- the Help System
  "a/0/5/4", -- the shop's buying screen
  "a/0/0/4", "a/0/1/1", "a/0/7/2", -- Pokémon, battle stages, trainers
  "a/0/7/3", "a/0/7/5", -- throwing poses and animated field effects
  "a/0/9/5", -- capture ball cells, frames and palette
  "a/0/6/1", -- time-of-day lighting tables
  "a/1/2/9", -- encounter screen capture models and skeletal animation
  "a/0/1/6", "a/0/1/7", "a/0/1/8", "a/0/2/1", -- species, growth, learnsets, moves
  "a/0/1/9", "a/0/2/4", -- evolutions and item records
  "a/0/9/3", "a/1/2/6", -- trainer teams, wild encounters
  "a/0/9/0", "a/0/9/1", -- trainer quote pairs and offsets
  "a/0/0/8", "a/0/1/4", "a/0/4/9", "a/1/2/5", -- maps, textures, actors, zone events
  "a/0/6/0", "a/1/0/8", -- field cameras and their limits
  "a/1/0/0", -- battle party screens
  "a/0/0/9", "a/0/1/2", "a/0/4/8", -- map matrices, zone headers, actor model table
  "a/1/7/6", "a/1/7/7", "a/2/2/9", "a/2/3/0", -- buildings
  Cart.menuTables, -- machine moves and menu graphics indices from the program
  Cart.areaTables, -- season textures and light table of every area
  Cart.sound,
}
-- Required on fresh imports. Earlier caches can still play unaffected areas.
Cart.rails = "a/0/7/9"
local props, joints = "a/0/4/5", "a/0/5/2"
local lifts, street = "a/1/3/8", "a/1/8/6"
local switches = "a/1/5/3"
local cannon, coaster = "a/1/2/1", "a/1/0/7"
local dragons = "a/1/6/2"
local credits, creditTables = "a/2/2/0", "credits_tables"
local stadium = "a/2/0/9"
local cruise = "a/0/8/5"
local castle = "a/2/1/9"
local statue = "a/1/5/7"
local musical = "a/0/4/7"
local trades = "a/1/6/5"
local terrain = "terrain_tables"
local shops, outbreaks = "shop_tables", "outbreak_tables"
local residents, buildings = "a/1/5/4", "a/1/5/6"
local babies, eggMoves = "a/0/2/0", "a/1/2/3"
local boards, news, boardModel, forecast = "a/1/7/4", "a/1/6/6", "a/1/3/0", "a/0/9/7"
local songLayers = "a/1/4/7"
local ruins = "a/1/9/0"
local railMap, testResult, diploma = "a/2/0/6", "a/2/0/1", "a/2/0/2"
local collectors = "a/2/0/8"
local storms = "a/2/0/3"
local release, transform, ship, cutins = "a/2/0/4", "a/2/1/8", "a/2/1/7", "a/1/1/7"
local weather, weatherLight = "a/0/5/6", "a/0/6/2"
local townMap, readyList = "a/0/8/6", "a/1/2/8"
local dowsing, dark, darkShape = "a/1/9/5", "a/1/4/9", "a/0/7/4"
local mail, summary, regulations, pcBoxes = "a/1/5/5", "a/0/7/8", "a/1/0/5", "a/1/1/6"
local phrases, wordEntry = "phrase_tables", "a/0/4/3"
local terminal, talks = "a/0/9/6", "a/1/4/4"
local club, palPad = "a/0/8/9", "a/0/6/3"
local reminder = "a/1/2/4"
local dexAreas, dexForms, footprints, formPrints = "a/1/7/8", "a/0/9/8", "a/1/6/7", "a/2/3/3"
Cart.optional = {"a/2/1/4", "a/2/1/5", Cart.rails, props, joints, lifts, street, switches,
  cannon, coaster, dragons, credits, creditTables, stadium, cruise, castle, statue, musical, trades, terrain,
  babies, eggMoves, residents, buildings, shops, outbreaks, boards, news, boardModel, forecast, songLayers, ruins, collectors, storms, release, transform, ship, cutins, railMap,
  testResult, diploma, phrases, wordEntry, weather, weatherLight, terminal, townMap, readyList,
  dowsing, dark, darkShape, mail, regulations, summary, pcBoxes, reminder, talks, club, palPad, dexAreas, dexForms, footprints, formPrints}
local eggError = "Missing or damaged egg data. Please re-import Black."
local boardError = "Missing or damaged bulletin board data. Please re-import Black."
local dexError = "Missing or damaged Pokédex data. Please re-import Black."
local creditsError = "Missing or damaged credits data. Please re-import Black."
local musicalError = "Missing or damaged Musical data. Please re-import Black."
local cityError = "Missing or damaged Black City data. Please re-import Black."
-- Members with Nitro headers declare their own size. Raw tables use byte lengths.
local layouts = {
  [Cart.rails] = {size=164308, count=34, message="Missing or damaged rail data. Please re-import Black."},
  [props] = {size=91248, count=102, message=musicalError},
  [joints] = {size=8914092, count=14285, message=musicalError},
  [lifts] = {size=26132, message="Missing or damaged lift data. Please re-import Black.",
    members={"BMD0","BMD0","BMD0","BTA0","BTA0","BTA0","BTA0","BCA0"}},
  [street] = {size=468, count=7, message="Missing or damaged street data. Please re-import Black."},
  [switches] = {size=60708, message="Missing or damaged Gym switch data. Please re-import Black.",
    members={"BMD0","BMD0","BMD0","BCA0","BCA0","BCA0","BCA0","BTA0","BTA0"}},
  [cannon] = {size=62356, message="Missing or damaged cannon data. Please re-import Black.",
    members={"BMD0","BCA0","BMA0","BCA0","BMA0","BCA0","BMA0","BCA0","BMA0",
      968,968,1004,1148,968,968,968,968,968,1064,1112,1448,968,1232}},
  [coaster] = {size=155952, message="Missing or damaged coaster data. Please re-import Black.",
    members={"BMD0","BTA0","BMD0",
      "BTA0","BTA0","BTA0","BTA0","BTA0","BTA0","BTA0","BTA0",
      "BCA0","BCA0","BCA0","BCA0","BCA0","BCA0","BCA0","BCA0",
      "BMD0","BMD0","BMD0","BMD0",
      "BTA0","BTA0","BTA0","BTA0","BTA0","BTA0","BTA0","BTA0",
      4376,5312,3824,4304,6896,8648,5384,5480}},
  [dragons] = {size=71316, message="Missing or damaged dragon puzzle data. Please re-import Black.",
    members={"BMD0","BMD0","BMD0","BMD0",
      "BCA0","BCA0","BCA0","BCA0","BCA0","BCA0","BCA0","BCA0","BCA0","BCA0","BCA0","BCA0",
      "BMD0","BTP0","BTA0"}},
  [credits] = {size=531688, message=creditsError, members={5504,6912,"RLCN","RGCN","RCSN","RCSN",
    "BMD0","BCA0","BTP0","BMD0","BCA0","BTP0","RLCN"}},
  [creditTables] = {size=240, message=creditsError, members={168,4}},
  [stadium] = {size=916, message="Missing or damaged stadium data. Please re-import Black.",
    members={107*8}},
  [cruise] = {size=177788, message="Missing or damaged cruise data. Please re-import Black.",
    members={"RLCN","RLCN","RLCN","RLCN","RLCN",
      "RGCN","RGCN","RGCN","RGCN","RGCN","RGCN","RGCN",
      "RECN","RECN","RCSN","RCSN","RCSN","RCSN","RCSN","RNAN","RNAN"}},
  [castle] = {size=66120, message="Missing or damaged castle effect data. Please re-import Black.",
    members={"BMD0","BCA0","BMA0","BTA0","BTP0","BTP0","BMD0","BCA0","BMA0","BTP0"}},
  [trades] = {size=1560, message="Missing or damaged trade data. Please re-import Black.",
    members={108,108,108,108,108,108,108,108,108,108,108,108,108}},
  [babies] = {size=7852, count=650, message=eggError},
  [eggMoves] = {size=13140, count=650, message=eggError},
  [boards] = {size=3220, message=boardError, members={}},
  [news] = {size=448, message=boardError, members={36,36,36,36,36,36,36,36,36}},
  [boardModel] = {size=113136, message=boardError, members={"BMD0","BTX0"}},
  [weather] = {size=72308, message="Missing or damaged weather data. Please re-import Black.",
    members={"RNAN","RECN","RGCN","RLCN","RNAN","RECN","RGCN","RLCN","RGCN","RLCN","RCSN",
      "RNAN","RECN","RGCN","RLCN","RNAN","RECN","RGCN","RNAN","RECN","RGCN","RNAN",
      "RECN","RGCN","RLCN","RNAN","RECN","RGCN","RLCN","RNAN","RECN","RGCN","RNAN",
      "RECN","RGCN","RLCN","RGCN","RLCN","RCSN","BTX0","BTX0","BTX0","BTX0","BTX0"}},
  [weatherLight] = {size=7932, message="Missing or damaged weather data. Please re-import Black.",
    members={780,780,780,780,780,780,780,780,780,780}},
  [storms] = {size=11276, message="Missing or damaged storm data. Please re-import Black.",
    members={4328,1448,3608,1808}},
  [release] = {size=29092, message="Missing or damaged event effect data. Please re-import Black.",
    members={"BMD0","BCA0","BMA0","BTP0","BMD0","BCA0","BMA0","BTP0"}},
  [transform] = {size=9516, message="Missing or damaged event effect data. Please re-import Black.",
    members={"BMD0","BCA0","BMA0","BTP0"}},
  [ship] = {size=9564, message="Missing or damaged event effect data. Please re-import Black.",
    members={"BMD0","BTA0"}},
  [cutins] = {size=2384, count=53, message="Missing or damaged event effect data. Please re-import Black.", members={}},
  [phrases] = {size=7818, message="Missing or damaged word data. Please re-import Black.",
    members={1298,362,1104,88,52,92,138,88,206,94,64,20,170,188,242,188,110,170,174,218,96,24,66,142,264,86,58,226,18,
      156,536,200,36,72,152,6,36,26,28,62,82}},
  [wordEntry] = {size=175336, message="Missing or damaged word data. Please re-import Black.",
    members={"RLCN","RLCN","RLCN","RLCN","RLCN","RLCN","RLCN","RLCN","RLCN","RLCN",
      "RGCN","RGCN","RGCN","RGCN","RGCN","RGCN","RGCN","RGCN","RGCN","RGCN","RGCN",
      "RCSN","RCSN","RCSN","RCSN","RCSN","RCSN","RCSN","RCSN","RCSN","RCSN","RCSN",
      "RECN","RECN","RECN","RECN","RECN","RECN","RNAN","RNAN","RNAN","RNAN","RNAN","RNAN","RGCN","RGCN","RGCN"}},
  [collectors] = {size=1228, message="Missing or damaged collector data. Please re-import Black.",
    members={664,8,96,376}},
  [ruins] = {size=69356, message="Missing or damaged underwater effect data. Please re-import Black.",
    members={"BMA0","BMD0","BTA0","BMD0","BTA0","BMD0","BTA0"}},
  [songLayers] = {size=192, message="Missing or damaged song layer data. Please re-import Black.",
    members={27,41,43}},
  [forecast] = {size=25232, message=boardError, members={24888,274}},
  [townMap] = {size=3356, message="Missing or damaged Town Map data. Please re-import Black.",
    members={3294}},
  [dowsing] = {size=14408, message="Missing or damaged Dowsing Machine data. Please re-import Black.",
    members={"RLCN","RLCN","RGCN","RGCN","RECN","RECN","RECN","RCSN","RNAN","RNAN","RNAN","RGCN","RGCN",768}},
  [dark] = {size=92, message="Missing or damaged cave light data. Please re-import Black.", members={32}},
  [darkShape] = {size=956, message="Missing or damaged cave light data. Please re-import Black.", members={"BMD0"}},
  [mail] = {size=46844, message="Missing or damaged Mail data. Please re-import Black.",
    members={"RLCN","RLCN","RLCN","RLCN","RLCN","RLCN","RLCN","RLCN","RLCN","RLCN","RLCN",
      "RLCN",3008,4530,3492,1579,1800,1883,1811,816,1419,2346,1574,1111,738,961,
      783,624,488,622,670,404,638,791,690,492,263,360,896,"RLCN",90,472,857,
      "RLCN",814,"RECN","RNAN","RLCN"}},
  [summary] = {size=170496, message="Missing or damaged Summary data. Please re-import Black.", members={}},
  [pcBoxes] = {size=92312, message="Missing or damaged PC Box data. Please re-import Black.",
    members={528,67,402,1245,"RLCN",585,4384,"RLCN",139,139,163,141,1313,
      979,2387,2025,2338,1983,2596,2372,2067,2373,2095,2348,2485,2423,
      2024,2135,1955,1911,3777,3326,2355,2724,3206,2994,2903,3280,"RLCN",
      "RLCN","RLCN","RLCN","RLCN","RLCN","RLCN","RLCN","RLCN","RLCN","RLCN","RLCN","RLCN","RLCN",
      "RLCN","RLCN","RLCN","RLCN","RLCN","RLCN","RLCN","RLCN","RLCN","RLCN",160,"RLCN",220,
      "RECN","RNAN",1370,"RECN","RNAN","RLCN",216,"RLCN","RECN","RNAN",111,186,"RECN",
      "RNAN"}},
  [reminder] = {size=56196, message="Missing or damaged move reminder data. Please re-import Black.",
    members={"RLCN","RGCN","RCSN","RCSN","RCSN","RLCN","RGCN","RECN","RNAN","RNAN","RECN","RGCN",
      "RNAN","RECN","RGCN","RNAN","RECN","RGCN","RLCN","RGCN","RCSN","RLCN","RLCN","RGCN",
      "RECN","RNAN","RGCN","RECN","RNAN"}},
  [dexAreas] = {size=168792, message=dexError, members={}},
  [dexForms] = {size=12676, message=dexError, members={1454,650,727,1298,1298,1298,1450,1450,1450,1450}},
  [footprints] = {size=76604, count=655, message=dexError},
  [formPrints] = {size=256, message=dexError, members={86,99}},
  [regulations] = {size=5736, message="Missing or damaged battle rule data. Please re-import Black.", members={}},
  [readyList] = {size=56992, message="Missing or damaged Ready button data. Please re-import Black.",
    members={"RLCN","RNAN","RECN","RGCN","RLCN","RGCN","RLCN","RCSN"}},
  [terminal] = {size=52720, message="Missing or damaged Global Terminal data. Please re-import Black.",
    members={"RLCN","RLCN","RLCN","RLCN","RLCN","RLCN","RLCN","RLCN","RLCN",784,730,1015,560,857,"RGCN",
      "RGCN",1008,4168,"RECN","RNAN",480,454,501,632,253,245,276,271,261,251,592,334,441,"RCSN",
      "RCSN","RCSN",1094,"RECN","RNAN",3345,"RECN","RNAN"}},
  [talks] = {size=134516, message="Missing or damaged Global Terminal data. Please re-import Black.",
    members={"RLCN","RLCN","RLCN","RLCN","RLCN","RGCN","RGCN","RGCN","RGCN","RGCN","RECN","RECN",
      "RCSN","RCSN","RCSN","RCSN","RCSN","RCSN","RCSN","RCSN","RCSN","RCSN","RNAN","RNAN"}},
  [club] = {size=42088, message="Missing or damaged Wi-Fi Club data. Please re-import Black.",
    members={"RLCN","RLCN","RGCN","RCSN","RCSN","RGCN","RECN","RNAN","RGCN","RECN","RNAN","RCSN",
      "RECN","RNAN","RGCN","RGCN","RLCN","RCSN","RCSN","RLCN",4748,572,2704,2704}},
  [palPad] = {size=44504, message="Missing or damaged Pal Pad data. Please re-import Black.",
    members={"RLCN","RLCN","RLCN","RGCN","RGCN","RCSN","RCSN","RCSN","RCSN","RCSN","RCSN","RCSN","RCSN",
      "RCSN","RCSN","RECN","RNAN"}},
  [railMap] = {size=20228, message="Missing or damaged subway map. Please re-import Black.",
    members={"RLCN","RGCN","RCSN","RCSN"}},
  [testResult] = {size=39764, message="Missing or damaged Battle Institute data. Please re-import Black.",
    members={"RLCN","RLCN","RGCN","RGCN","RCSN","RCSN","RECN","RNAN"}},
  [diploma] = {size=109020, message="Missing or damaged diploma data. Please re-import Black.",
    members={"RLCN","RLCN","RLCN","RGCN","RGCN","RGCN","RCSN","RCSN","RECN","RNAN"}},
  [terrain] = {size=7298, message="Missing or damaged terrain data. Please re-import Black.",
    members={1974,5256}},
  [shops] = {size=1170, message="Missing or damaged shop data. Please re-import Black.",
    members={10,4,22,28,34,36,38,14,16,18,22,14,22,8,6,22,16,16,18,16,16,8,18,32,4,32,12,304,80}},
  [outbreaks] = {size=324, message="Missing or damaged outbreak data. Please re-import Black.",
    members={8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8}},
  [residents] = {size=3996, count=37, message=cityError},
  [buildings] = {size=149164, count=46, message=cityError},
  [statue] = {size=51428, message="Missing or damaged League statue data. Please re-import Black.",
    members={"BMD0","BMD0","BMD0","BMD0","BMD0","BMD0","BMD0","BMD0",
      "BTA0","BTA0","BTA0","BTA0","BTA0","BTA0","BTA0",
      "BTA0","BTA0","BTA0","BTA0","BTA0","BTA0","BTA0","BTA0","BMA0",740,2180}},
  [musical] = {size=624420, message=musicalError, members={"RLCN","RLCN","RLCN","RLCN","RLCN","RLCN",
      "RGCN","RGCN","RGCN","RGCN","RGCN","RGCN","RGCN","RGCN","RCSN","RCSN","RCSN","RCSN",
      "RECN","RECN","RECN","RNAN","RNAN","RNAN","BTX0","BTX0","BTX0","BTX0","BTX0","BTX0",
      "BMD0","BMD0","BMD0","BMD0","BMD0","BMD0","BTA0","BTA0","BTA0","BTA0","BTA0",
      "BTP0","BTP0","BTP0","BTP0","BTP0","BCA0","BCA0","BCA0","BCA0","BCA0",
      648,5292,1220,25212,212,944,1308,1184,960,1092,996,1596,1112,1336,984,
      500,652,316,468,604,796,912,1184,868,136,828,720,800,64}},
}
-- Each IRBO show pairs a roster (member 0) with a timeline (member 2).
-- Their raw records have no Nitro headers. Check both independently so
-- changes to a weight or wait operand cannot silently alter judging.
local shows = {
  {size=25144, timelineSize=7540, rosterSum=0x6a2f4f48, timelineSum=0x7073a243},
  {size=23876, timelineSize=6272, rosterSum=0xeda24c00, timelineSum=0x591875ea},
  {size=24000, timelineSize=6392, rosterSum=0x3b6d4dd9, timelineSum=0x9827f783},
  {size=23876, timelineSize=6256, rosterSum=0xea334fe8, timelineSum=0x90c3bb68},
}
for i, show in ipairs(shows) do
  local path = "a/1/1/" .. i
  Cart.optional[#Cart.optional+1] = path
  layouts[path] = {size=show.size, count=6, message=musicalError, show=i}
end
for i = 1, 29 do layouts[regulations].members[i] = 188 end
for i = 1, 649 do layouts[dexAreas].members[i] = 249 end
for i = 1, 24 do layouts[boards].members[i] = 124 end
for _, run in ipairs({{"RLCN",7},{"RGCN",55},{"RCSN",15},{"RECN",51},{"RNAN",51}}) do
  local list = layouts[summary].members
  for _ = 1, run[2] do list[#list+1] = run[1] end
end
for i = 1, 53 do layouts[cutins].members[i] = 36 end
for i = 3, 36 do layouts[boardModel].members[i] = i < 17 and "BTA0" or "BTP0" end
local files = {}
Cart.files = {}
for _, paths in ipairs({Cart.paths, Cart.optional}) do
  for i, path in ipairs(paths) do
    local name = path == Cart.sound and path or path:gsub("/", "") .. ".narc"
    files[path] = "data/generated/nds/" .. name
    if paths==Cart.paths then Cart.files[i] = files[path] end
  end
end
function Cart.fileFor(path) return files[path] end

-- NARC and SDAT both declare their total byte length at offset 8.
-- Check this even when a completion marker survived a short write.
Cart.headerBytes = 16
function Cart.validHeader(path, header, size)
  if type(header) ~= "string" or #header < Cart.headerBytes then return false end
  if layouts[path] and size ~= layouts[path].size then return false end
  local r = Binary.reader(header)
  local sound = path == Cart.sound
  return r.sub(0, 4) == (sound and "SDAT" or "NARC")
    and r.u32(8) == size and size >= (sound and 64 or 52)
    and r.u16(12) == (sound and 64 or 16) and r.u16(14) >= 3
end

-- IRBO pairs each RL member with a variable-length collision array 17
-- entries later. Validate the section boundaries before using any counts.
local function checkRails(archive)
  for index = 0, 16 do
    local path = Binary.reader(archive.member(index))
    local cells = Binary.reader(archive.member(index + 17))
    assert(path.u32(0) == 0x54c52 and path.u32(4) == 28 and path.u32(8) == 32 and path.u32(28) == 4096)
    local first, count = path.u32(12), cells.u32(0)
    local nodes = (first - 32) / 112
    assert(nodes >= 0 and nodes % 1 == 0 and path.u32(16) == first + 72 * count)
    assert(path.u32(20) == path.u32(16) + 36 * (nodes + count))
    assert(path.u32(24) == path.u32(20) + 36 * count and path.u32(24) == path.size)
    local pos = 4
    for line = 0, count - 1 do
      local width, length = cells.u16(pos), cells.u16(pos + 2)
      assert(length == path.u32(first + line * 72 + 20))
      pos = pos + 4 + 4 * width * length
    end
    assert(pos == cells.size)
  end
end

local function adler32(bytes)
  local a, b = 1, 0
  for i=1,#bytes do
    a = (a + bytes:byte(i)) % 65521
    b = (b + a) % 65521
  end
  return b * 65536 + a
end

local function checkedArchive(path, bytes)
  assert(Cart.validHeader(path, bytes, #bytes))
  local archive = Narc.open(bytes)
  local layout = layouts[path]
  assert(archive.count == (layout.count or #layout.members))
  if path == babies then
    for i = 0, 649 do assert(#archive.member(i) == 2) end
  elseif path == eggMoves then
    -- An empty member or a count followed by that many moves.
    for i = 0, 649 do
      local list = Binary.reader(archive.member(i))
      assert(list.size == 0 or list.size == 2 + 2*list.u16(0))
    end
  end
  if layout.members then
    for i, expected in ipairs(layout.members) do
      local member = Binary.reader(archive.member(i-1))
      if type(expected) == "number" then
        assert(member.size == expected)
      else
        assert(member.sub(0, 4) == expected and member.u32(8) == member.size)
      end
    end
    if path == statue then
      for i=24,25 do
        local motion = Binary.reader(archive.member(i))
        assert(motion.u32(4) == 0x10000 and 8 + 12 * motion.u32(0) == motion.size)
      end
    end
  elseif layout.show then
    local show = shows[layout.show]
    local roster, timeline = archive.member(0), archive.member(2)
    assert(#roster == 276 and roster:byte(7) == layout.show-1 and #timeline == show.timelineSize)
    assert(adler32(roster) == show.rosterSum and adler32(timeline) == show.timelineSum)
  elseif path == Cart.rails then checkRails(archive)
  elseif path == residents then
    for i = 0, 29 do assert(#archive.member(i) == 48) end
    assert(#archive.member(30) == 1024 and #archive.member(31) == 1024)
    assert(#archive.member(32) == 56 and #archive.member(34) == 40)
  elseif path == buildings then
    for i = 0, 45 do assert(#archive.member(i) == ((i == 14 or i == 23) and 6172 or 3100)) end
  elseif path == props then assert(#archive.member(101) == 3000)
  elseif path == street then
    for i = 0, 4 do assert(#archive.member(i) == 50) end
    assert(#archive.member(5) == 20 and #archive.member(6) == 80)
  end
  -- The Musical checks the selected performer's joint row when dressing it.
  return archive
end

function Cart.openArchive(path, bytes)
  if not layouts[path] then return Narc.open(bytes) end
  local ok, archive = pcall(checkedArchive, path, bytes)
  assert(ok, layouts[path].message)
  return archive
end

function Cart.new(read)
  return setmetatable({read=read, archives={}}, Cart)
end

function Cart.open(data)
  local file = Nds.open(data, "IRBO").file
  local tables, roll
  return Cart.new(function(path)
    if path == creditTables then
      if not roll then roll = require("src.import.gen5.CreditTables").extract(data) end
      return roll
    end
    if path == terrain then return require("src.import.gen5.TerrainTables").extract(data) end
    if path == phrases then return require("src.import.gen5.PhraseTables").extract(data) end
    if path == Cart.areaTables then return require("src.import.gen5.AreaTables").extract(data) end
    if path == shops then return require("src.import.gen5.ShopTables").extract(data) end
    if path == outbreaks then return require("src.import.gen5.OutbreakTables").extract(data) end
    if path ~= Cart.menuTables then return file(path) end
    if not tables then tables = require("src.import.gen5.MenuTables").extract(data) end
    return tables
  end)
end

function Cart.cached()
  local fs = require("src.import.CacheFs")
  return Cart.new(function(path)
    local file = assert(files[path], "Unknown Black archive: " .. tostring(path))
    local layout = layouts[path]
    if layout then
      -- Bound reads even when a damaged file is larger than its declared size.
      local prefix = GameVersion.cachePrefix("black")
      local bytes, size = fs.readHeaderAt(prefix .. file, layout.size)
      if not bytes and fs.prefix and fs.prefix ~= "" then bytes, size = fs.readHeader(file, layout.size) end
      assert(type(bytes) == "string" and #bytes == size and Cart.validHeader(path, bytes, size), layout.message)
      return bytes
    end
    local bytes = fs.readActive(file)
    assert(Cart.validHeader(path, bytes, bytes and #bytes),
      "Missing or damaged Black data (" .. file .. "). Please re-import.")
    return bytes
  end)
end

function Cart:archive(path)
  if not self.archives[path] then self.archives[path] = Cart.openArchive(path, self.read(path)) end
  return self.archives[path]
end

function Cart:member(path, index)
  local edited = self.edits and self.edits[path]
  return edited and edited[index] or self:archive(path).member(index)
end

function Cart:readSound() return self.read(Cart.sound) end

return Cart
