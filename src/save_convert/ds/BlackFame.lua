local Species = require("src.core.game5.Species")
local Identity = require("src.core.game5.Identity")
local BlackFame = {}

-- ARM9 0x0200ea3c: a team is six Pokémon of 0x3C bytes, then the date.
local TEAM, MON, DATE = 0x16C, 0x3C, 0x168
-- ARM9 0x0200ebd0: fifteen teams, the next slot and how many there ever were.
local TEAMS, NEXT, TOTAL, MOST = 15, 0x1554, 0x1558, 9999

local function readTeam(v, at, entry, ctx)
  local party = {}
  for i = 0, 5 do
    local from = at + i * MON
    local id = v:u16(from)
    if id == 0 then break end
    local look, trainer = v:u8(from + 3), from + 8
    local mon = { id = id, level = v:u8(from + 2), gender = look < 128 and math.floor(look / 64) or nil, pid = v:u32(from + 4),
      otId = v:u16(trainer), otSecret = v:u16(trainer + 2), otName = ctx.name(v, from + 0x22, 8, "FAME", "name"), moves = {} }
    if look % 64 > 0 then mon.form = look % 64 end
    if mon.otName == "" then mon.otName = nil end
    local nickname = ctx.name(v, from + 0xC, 11, "FAME", "nickname")
    if nickname ~= "" and id <= 649 and nickname ~= ctx.data:personal(id).name then mon.nickname = nickname end
    for slot = 0, 3 do
      local move = v:u16(from + 0x32 + slot * 2)
      if move > 0 then mon.moves[#mon.moves + 1] = move end
    end
    if Identity.sparkles(v:u32(trainer), mon.pid) then mon.shiny = true end
    party[#party + 1] = mon
  end
  if #party == 0 then return end
  return { entry = entry, year = 2000 + v:u16(at + DATE), month = v:u8(at + DATE + 2), day = v:u8(at + DATE + 3), party = party }
end

local function putTeam(v, at, team, ctx)
  v:fill(at, TEAM)
  local party = {}
  -- The cartridge has no species that a mod added.
  for _, mon in ipairs(team.party) do if mon.id <= Species.LAST then party[#party + 1] = mon end end
  for i, mon in ipairs(party) do
    local from = at + (i - 1) * MON
    v:put16(from, mon.id)
    v:put8(from + 2, mon.level)
    v:put8(from + 3, (mon.form or 0) + (mon.gender or 2) * 64)
    v:put32(from + 4, mon.pid or 0)
    v:put16(from + 8, mon.otId or 0)
    v:put16(from + 0xA, mon.otSecret or 0)
    ctx.putName(v, from + 0xC, 11, mon.nickname or ctx.data:personal(mon.id).name, "FAME", "nickname")
    ctx.putName(v, from + 0x22, 8, mon.otName or ctx.p.name, "FAME", "name")
    for slot, move in ipairs(mon.moves or {}) do v:put16(from + 0x30 + slot * 2, move) end
  end
  v:put16(at + DATE, team.year - 2000)
  v:put8(at + DATE + 2, team.month)
  v:put8(at + DATE + 3, team.day)
end

local function log(ctx)
  ctx.services.postgame = ctx.services.postgame or {}
  return ctx.services.postgame
end

local function sound(state) return require("src.core.game5.script.Postgame").valid(state) end

local function teams(v, ctx)
  local out, total, slot = {}, v:u32(TOTAL), v:u32(NEXT)
  if slot >= TEAMS or total > MOST then return out end
  for age = math.min(total, TEAMS) - 1, 0, -1 do
    local ok, team = pcall(readTeam, v, (slot - 1 - age) % TEAMS * TEAM, total - age, ctx)
    if ok and team and sound({ hallOfFame = { team } }) then out[#out + 1] = team end
  end
  return out
end

function BlackFame.read(v, p, ctx)
  local ok, first = pcall(readTeam, v, 0, 1, ctx)
  if ok and first and sound({ firstClear = first }) then log(ctx).firstClear = first end
  local file = ctx.image:file("FAME")
  local list = file and teams(file, ctx) or {}
  if #list > 0 then log(ctx).hallOfFame = list end
  if p.postgame then p.credits = (list[#list] and list[#list].entry or 0) + 1 end
end

function BlackFame.write(v, _, ctx)
  local state = ctx.services.postgame or {}
  if state.firstClear then
    local ok, before = pcall(readTeam, v, 0, 1, ctx)
    if not (ok and ctx.alike(before, state.firstClear)) then putTeam(v, 0, state.firstClear, ctx) end
  end
  local list = state.hallOfFame or {}
  if #list == 0 then return end
  local file = ctx.image:file("FAME")
  if file and ctx.alike(teams(file, ctx), list) then return end
  ctx.image:putFile("FAME", function(plain)
    local first = math.max(1, #list - TEAMS + 1)
    for i = first, #list do putTeam(plain, (i - first) * TEAM, list[i], ctx) end
    plain:put32(NEXT, (#list - first + 1) % TEAMS)
    plain:put32(TOTAL, math.min(MOST, list[#list].entry))
  end)
end

return BlackFame
