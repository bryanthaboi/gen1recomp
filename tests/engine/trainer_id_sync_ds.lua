package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.harness")
love = love or require("tests.love_stub")
local bit = require("bit")

local SaveData = require("src.core.SaveData")
local GameVersion = require("src.core.GameVersion")
local TrainerIdSync = require("src.core.TrainerIdSync")

local function fresh()
  local files = {}
  love.filesystem = {
    write = function(path, content) files[path] = content return true end,
    read = function(path) return files[path] end,
    remove = function(path) files[path] = nil return true end,
    getInfo = function(path) return files[path] and { type = "file" } or nil end,
  }
  SaveData.setCart(nil)
  SaveData.resetSlotState()
  GameVersion.set("red")
end

local function sparkles(id, sid, pid)
  return bit.bxor(id, sid, pid % 65536, math.floor(pid / 65536)) < 8
end
local function shinyPid(id, sid, low) return bit.bxor(id, sid, low, 3) * 65536 + low end
local function run(scope, slot)
  local job = TrainerIdSync.newJob({ scope = scope, slot = slot })
  while not job:step() do end
  return job
end
local function read(version, slot) return SaveData.decode(SaveData.readSlotSource(version, slot)) end

local function heart()
  local wurmple = shinyPid(1000, 2000, 0x1234)
  return { version = "heartgold", engine = "game4", name = "Lyra", trainerId = 1000, secretId = 2000,
    party = { { species = 155, level = 9, pid = shinyPid(1000, 2000, 0xABCD) }, { species = 16, level = 5, pid = 77777777 },
      { species = 19, level = 4, pid = 5, otId = 30, otSecret = 40, ot = "Joey", mail = { author = "Lyra", otId = 1000 } } },
    box = { { species = 265, level = 6, pid = wurmple, pcSlot = 1 },
      { species = 495, level = 7, pid = shinyPid(12, 34, 99), otId = 12, otSecret = 34, ot = "Hilda", otGender = 1, pcSlot = 2 } },
    daycare = { mons = { { species = 132, level = 20, pid = 123456 } } },
    hallOfFame = { { mons = { { species = 155, level = 50, pid = shinyPid(1000, 2000, 0xABCD), otId = 1000, otSecret = 2000, ot = "Lyra" } } } },
    groups = { ["0"] = { name = "Club", leader = "Lyra" }, ["1"] = { name = "Else", leader = "Joey" } },
    mailbox = { { author = "Lyra", otId = 1000 }, { author = "Joey", otId = 30 } }, rawImport = "x" }
end
local function black(more)
  local save = { version = "black", engine = "game5", name = "Hilda", trainerId = 12, secretId = 34, gender = "girl",
    party = { { id = 495, level = 7, pid = shinyPid(12, 34, 0x5555), shiny = true, nature = 3 },
      { id = 504, level = 3, pid = 0x00130007, nature = 1 },
      { id = 155, level = 9, pid = 42, otId = 2000 * 65536 + 1000, otName = "Lyra", otGender = 1 } },
    boxes = { [24] = { [30] = { id = 509, level = 4, pid = shinyPid(12, 34, 0x0102), shiny = true } } },
    battleBox = { mons = { { id = 519, level = 4, pid = 991 } } },
    services = { care = { { mon = { id = 132, level = 9, pid = 992 } } }, roamers = { { mon = { id = 641, level = 40, pid = 993 } } } },
    mailbox = { { author = "Hilda", trainer = 12 } } }
  for key, value in pairs(more or {}) do save[key] = value end
  return save
end

do
  fresh()
  local red = SaveData.createSlot("red")
  SaveData.writeSlot("red", red, { version = "red", player = { id = 4242, name = "ASH" },
    party = { { species = "PIKACHU", otId = 4242, ot = "ASH" } } })
  local hg, bw = SaveData.createSlot("heartgold"), SaveData.createSlot("black")
  local before4, before5 = heart(), black()
  SaveData.writeSlot("heartgold", hg, heart())
  SaveData.writeSlot("black", bw, black())
  SaveData.setCart("unova_run", ("ab"):rep(32))
  local cartSlot = SaveData.live.createSlot("white")
  SaveData.live.writeSlot("white", cartSlot, black({ version = "white", name = "Hilbert", trainerId = 500, gender = "boy" }))
  local opts = SaveData.loadOptions()
  opts.carts = { unova_run = { base = "white" } }
  SaveData.saveOptions(opts)
  SaveData.setCart(nil)

  local job = run("red", red)
  T.eq(job.error, nil, "every save syncs to a Gen 1 trainer")
  T.eq(job.written, 3, "three DS saves changed")
  local id, sid = job.target.id, job.target.sid
  T.eq(id, 4242, "the ID is Red's")

  local h, b = read("heartgold", hg), read("black", bw)
  local c = SaveData.decode(SaveData.readCartSlotSource("unova_run", cartSlot))
  for what, save in pairs({ HeartGold = h, Black = b, ["a White cart"] = c }) do
    T.eq(save.name, "ASH", what .. " takes the name")
    T.eq(save.trainerId, id, what .. " takes the ID")
    T.eq(save.secretId, sid, what .. " takes the secret ID")
  end

  local function kept(gen, was, now, oldId, oldSid, what)
    local wasShiny = gen == 5 and was.shiny == true or gen == 4 and sparkles(oldId, oldSid, was.pid)
    T.eq(sparkles(id, sid, now.pid), wasShiny, what .. " keeps its colours")
    T.eq(now.pid % 256, was.pid % 256, what .. " keeps its gender")
    if gen == 4 then T.eq(now.pid % 25, was.pid % 25, what .. " keeps its nature") end
    if gen == 5 then
      T.eq(math.floor(now.pid / 65536) % 2, math.floor(was.pid / 65536) % 2, what .. " keeps its ability")
      T.eq(now.nature, was.nature, what .. " keeps its nature")
    end
    T.eq(now.otId, nil, what .. " is the player's own")
  end
  for i = 1, 2 do kept(4, before4.party[i], h.party[i], 1000, 2000, "HeartGold party " .. i) end
  kept(4, before4.box[1], h.box[1], 1000, 2000, "a boxed Wurmple")
  T.eq(math.floor(h.box[1].pid / 65536) % 10 < 5, math.floor(before4.box[1].pid / 65536) % 10 < 5, "Wurmple keeps its evolution")
  kept(4, before4.daycare.mons[1], h.daycare.mons[1], 1000, 2000, "the Day Care's Ditto")
  T.eq(h.party[3].ot, "Joey", "someone else's stays theirs")
  T.eq(h.party[3].pid, 5, "and is not touched")
  T.eq(h.party[3].mail.author, "ASH", "but the player's letter is")
  T.eq(h.mailbox[1].otId, id, "so is one in the mailbox")
  T.eq(h.mailbox[2].otId, 30, "another author's stays")
  T.eq(h.box[2].otId, nil, "one from the player's Black save is the player's own")
  T.check(sparkles(id, sid, h.box[2].pid), "and stays shiny")
  T.eq(h.hallOfFame[1].mons[1].otId, 1000, "the Hall of Fame keeps its record")
  T.eq(h.groups["0"].leader, "ASH", "the player's group follows")
  T.eq(h.groups["1"].leader, "Joey", "another does not")
  T.eq(h.cartOwner and h.cartOwner.trainerId, 1000, "cartridge exports still know the imported save")

  for i = 1, 2 do kept(5, before5.party[i], b.party[i], 12, 34, "Black party " .. i) end
  kept(5, before5.boxes[24][30], b.boxes[24][30], 12, 34, "Black's last Box")
  kept(5, before5.battleBox.mons[1], b.battleBox.mons[1], 12, 34, "Black's Battle Box")
  kept(5, before5.services.care[1].mon, b.services.care[1].mon, 12, 34, "Black's Day Care")
  T.eq(b.party[3].otId, nil, "one from the player's HeartGold save is the player's own")
  T.eq(b.mailbox[1].trainer, id, "Black's letters follow")

  local again = run("red", red)
  T.eq(again.error, nil, "a second sync works")
  T.eq(again.written, 0, "and finds nothing to change")
end

do
  fresh()
  local hg, em = SaveData.createSlot("heartgold"), SaveData.createSlot("emerald")
  SaveData.writeSlot("heartgold", hg, heart())
  SaveData.writeSlot("emerald", em, { version = "emerald", engine = "game3", generation = 3, trainerId = 333, secretId = 999,
    name = "MAY", party = { { species = 252, otId = 333, otSecretId = 999, otName = "MAY", personality = 12345 } } })
  local job = run("heartgold", hg)
  T.eq(job.error, nil, "a DS save can be the source")
  local e = read("emerald", em)
  T.eq(e.name, "Lyra", "Emerald takes its name")
  T.eq(e.secretId, 2000, "and its secret ID")
  T.eq(e.party[1].otSecretId, 2000, "for its Pokémon too")
end

do
  fresh()
  local bw = SaveData.createSlot("black")
  SaveData.writeSlot("black", bw, black({ globalTerminal = { gts = { mon = {} } } }))
  local before = SaveData.readSlotSource("black", bw)
  local job = run("black", bw)
  T.check(job.error and job.error:find("Global Terminal"), "a Pokémon at the GTS stops the sync")
  T.eq(SaveData.readSlotSource("black", bw), before, "without touching the save")
end

T.finish("trainer_id_sync_ds")
