-- Postgame unlocks, daily flag rollover, Hall of Fame records and
-- verified post-credits script commands (IRBO).
local Species = require("src.core.game5.Species")
local Clock = require("src.core.game5.Clock")
local Scenes = require("src.core.game5.Scenes")
local Postgame = {
  DAILY_FIRST = 0x0AA0, -- ARM9 0x020143F0 ClearFlagRange(work, 0x0AA0, 0x0B5F)
  DAILY_LAST = 0x0B5F,
  MAX_HOF = 15, -- ARM9 0x0200ebf8
  OLD_HOF = 30, -- earlier versions of the port kept more
  MAX_RECORD = 999999999,
}

local dirs = {[0]="up","down","left","right"}

local function integer(x, lo, hi)
  return type(x) == "number" and x % 1 == 0 and x >= lo and x <= hi
end

local function services(p)
  if not p.services then
    p.services = {visited={}, claimed={}, care={}, objects={}}
  end
  return p.services
end

local function store(p)
  local s = services(p)
  if not s.postgame then s.postgame = {} end
  return s.postgame
end

-- ARM9 0x020143F0 clears daily event flags 0x0AA0..0x0B5F inclusive on
-- calendar rollover. Story, unlock and defeated-trainer flags are untouched.
function Postgame.resetDaily(p)
  if type(p) ~= "table" or type(p.flags) ~= "table" then return false end
  for flag = Postgame.DAILY_FIRST, Postgame.DAILY_LAST do
    p.flags[flag] = nil
  end
  return true
end

local known = {id=true, level=true, form=true, nickname=true, gender=true, shiny=true,
  pid=true, otId=true, otSecret=true, otName=true, moves=true}

local function name(x) return type(x) == "string" and #x >= 1 and #x <= 40 end

local function validMoves(moves)
  if type(moves) ~= "table" or #moves > 4 then return false end
  for k, id in pairs(moves) do
    if not integer(k, 1, #moves) or not integer(id, 1, 559) then return false end
  end
  return true
end

local function validMon(mon)
  if type(mon) ~= "table" then return false end
  for k in pairs(mon) do
    if not known[k] then return false end
  end
  if mon.gender ~= nil and not integer(mon.gender, 0, 2) or mon.shiny ~= nil and mon.shiny ~= true
      or mon.pid ~= nil and not integer(mon.pid, 0, 4294967295)
      or mon.otId ~= nil and not integer(mon.otId, 0, 65535)
      or mon.otSecret ~= nil and not integer(mon.otSecret, 0, 65535)
      or mon.otName ~= nil and not name(mon.otName)
      or mon.moves ~= nil and not validMoves(mon.moves) then
    return false
  end
  return Species.stored(mon.id)
    and integer(mon.level, 1, 100)
    and (mon.form == nil or integer(mon.form, 0, 31))
    and (mon.nickname == nil or name(mon.nickname))
end

local function validEntry(e)
  if type(e) ~= "table" then return false end
  for k in pairs(e) do
    if k ~= "entry" and k ~= "year" and k ~= "month" and k ~= "day" and k ~= "party" then
      return false
    end
  end
  if not integer(e.entry, 1, 65535)
      or not integer(e.year, 2000, 2099)
      or not integer(e.month, 1, 12)
      or not integer(e.day, 1, 31)
      or type(e.party) ~= "table" or #e.party < 1 or #e.party > 6 then
    return false
  end
  local count = 0
  for k, mon in pairs(e.party) do
    if not integer(k, 1, #e.party) or not validMon(mon) then return false end
    count = count + 1
  end
  return count == #e.party
end

function Postgame.valid(state)
  if type(state) ~= "table" then return false end
  for k in pairs(state) do
    if k ~= "records" and k ~= "hallOfFame" and k ~= "firstClear" then return false end
  end
  if state.firstClear ~= nil and not (validEntry(state.firstClear) and state.firstClear.entry == 1) then
    return false
  end
  if state.records ~= nil then
    if type(state.records) ~= "table" then return false end
    for id, value in pairs(state.records) do
      if not integer(id, 0, 255) or not integer(value, 0, Postgame.MAX_RECORD) then
        return false
      end
    end
  end
  if state.hallOfFame ~= nil then
    local log = state.hallOfFame
    if type(log) ~= "table" or #log > Postgame.OLD_HOF then return false end
    local count, prev = 0, 0
    for k, entry in pairs(log) do
      if not integer(k, 1, #log) or not validEntry(entry) then return false end
      count = count + 1
    end
    if count ~= #log then return false end
    for i = 1, #log do
      if log[i].entry <= prev then return false end
      prev = log[i].entry
    end
  end
  return true
end

-- ARM9 0x0200ea3c copies the team without its Eggs.
local function snapshot(p, now)
  local party = {}
  for _, mon in ipairs(p.party or {}) do
    if type(mon) == "table" and not mon.egg then
      if not Species.stored(mon.id) or not integer(mon.level, 1, 100) then return nil end
      local snap = {id=mon.id, level=mon.level, gender=mon.gender, shiny=mon.shiny or nil,
        pid=mon.pid, otId=mon.otId or p.trainerId, otSecret=mon.otSecret or not mon.otId and p.secretId or nil,
        otName=mon.otName or p.name, moves={}}
      if mon.form ~= nil and mon.form ~= 0 then snap.form = mon.form end
      if type(mon.nickname) == "string" and #mon.nickname > 0 then snap.nickname = mon.nickname end
      for i, move in ipairs(mon.moves or {}) do snap.moves[i] = move.id end
      party[#party + 1] = snap
    end
  end
  if #party == 0 then return nil end
  local date = now and os.date("*t", now) or Clock.date(p)
  return {entry=1, year=math.max(2000, math.min(2099, date.year or 2000)), month=date.month,
    day=date.day, party=party}
end

-- The team of the first ending, save block 0x42.
function Postgame.firstClear(p, now)
  local entry = snapshot(p, now)
  if entry then store(p).firstClear = entry end
end

-- Snapshot the eligible Hall of Fame party after a verified postgame
-- League victory. Eggs are excluded and the log keeps the latest 15 clears.
function Postgame.recordHallOfFame(p, now)
  if type(p) ~= "table" or p.postgame ~= true or type(p.party) ~= "table" then
    return nil, "invalid"
  end
  local entry = snapshot(p, now)
  if not entry then return nil, "invalid" end
  local data = store(p)
  data.hallOfFame = data.hallOfFame or {}
  local log = data.hallOfFame
  local last = log[#log]
  local nextNum = last and (last.entry + 1) or 1
  if nextNum > 65535 then return nil, "invalid" end
  entry.entry = nextNum
  log[#log + 1] = entry
  require("src.core.game5.CardData").famed(p)
  require("src.core.game5.field.GateBoard").fame(p, now)
  while #log > Postgame.MAX_HOF do table.remove(log, 1) end
  return entry
end

-- Ending param 1 (ov10 0x0215F988) commits state 11 after Hall of Fame
-- recording and member 866 entry 2 (which sets 0x97B and returns home).
-- Retry only the save write without duplicating Hall of Fame entries.
function Postgame.secondClear(game, writer)
  local p = game and game.player
  if type(p) ~= "table" or p.postgame ~= true or not integer(p.credits, 1, 65534)
      or p.stage == 0 or type(p.flags) ~= "table"
      or p.flags[0x960] ~= true or p.flags[0x97B] ~= true
      or p.map ~= "bedroom" or p.x ~= 5 or p.y ~= 6 or p.dir ~= "down" then
    return false, "invalid"
  end
  local log = p.services and p.services.postgame and p.services.postgame.hallOfFame
  local latest = type(log) == "table" and log[#log]
  -- Expect a newly recorded Hall of Fame entry ahead of already-committed rematches.
  if not latest or latest.entry ~= p.credits then
    return false, "invalid"
  end
  local before = p.credits
  p.credits = before + 1
  local write = writer or require("src.core.game5.Lifecycle").write
  local saved, reason = write(game)
  if not saved then p.credits = before end
  return saved, reason
end

-- IRBO ov10 0x0215F988 mode 1 (#290 e1 +0xD5, 0x0156 1):
-- preflight resources -> Hall of Fame record (states 5/6) -> #866 e2 (state 10)
-- -> save via secondClear (state 11) -> credits (7/8) -> The End (13).
-- No demo (state 9) or inter-part wait (state 12). Errors before commit roll
-- back via Script; errors after commit preserve both live and saved state.
function Postgame.ending(s)
  local g = s.g
  local p = g.player
  assert(s.zone.id == 145 and s.member == 290 and s.at == 0xD5
    and s.hallOfFameReady == true
    and p.postgame == true and type(p.flags) == "table" and p.flags[0x960] == true
    and integer(p.credits, 1, 65534) and not s.limit.returning,
    "second clear requires Hall of Fame readiness after first clear")
  local resources, err = require("src.core.game5.Credits").load(g.cart)
  assert(resources, err)
  local entry, recErr = Postgame.recordHallOfFame(p)
  assert(entry, recErr or "Unable to record Hall of Fame.")
  local hadSecond = p.flags[0x97B] == true
  s.limit.returning = true
  s.limit.clearMode = 1
  s.limit.hadSecondClear = hadSecond
  s:common(866, 2, 158)
  s.limit.returning = nil
  s.limit.clearMode = nil
  s.limit.hadSecondClear = nil
  assert(p.flags[0x960] and p.flags[0x97B] and s.limit.home, "incomplete return event")
  require("src.core.game5.field.Roamers").revive(g)
  -- Clear zone 145's ceremony actor pose so repeat Hall of Fame visits start
  -- Alder at the cartridge coordinates instead of walking past the top edge.
  if p.services and p.services.objects then p.services.objects["zone:145"] = nil end
  for attempt = 1, 8 do
    local saved, reason = Postgame.secondClear(g)
    if saved then s.limit.committed = true break end
    if attempt == 8 or not g:ask("Saving failed. Retry saving?") then
      error("Game was not saved (" .. tostring(reason) .. ").")
    end
  end
  -- The save is already committed. Any playback failure below keeps both
  -- the live player and the committed save at home with the new clear.
  local ok, reason = g:playCredits("credits", resources)
  assert(ok, reason or "Unable to play the ending.")
  ok, reason = g:playCredits("end", resources)
  assert(ok, reason or "Unable to play the ending.")
end

local function addRecord(p, id, delta)
  assert(integer(id, 0, 255) and integer(delta, 0, 65535), "invalid trainer record")
  local data = store(p)
  data.records = data.records or {}
  local cur = data.records[id] or 0
  data.records[id] = math.min(Postgame.MAX_RECORD, cur + delta)
end
Postgame.record = addRecord
function Postgame.records(p) return store(p).records or {} end

function Postgame.install(C)
  -- ARM9 0x020056EC: uniform random integer in [0, n-1] (or [0, 65535] if n==0).
  C[0x00cb] = function(s)
    local dest, bound = s:word(), s:value()
    if bound == 0 then s:write(dest, math.random(0, 65535))
    else s:write(dest, math.random(0, bound - 1)) end
  end

  -- OV21 0x021B2219: Champion room warp-pad vanish on Alder (zone 144, #288 e3).
  C[0x007e] = function(s)
    local id = s:value()
    assert(s.zone.id == 144, "unsupported warp vanish")
    local pose = s.g.field:pose(s.g.player)
    for _, actor in ipairs(pose and pose.list or {}) do
      if actor.id == id then actor.hidden = true return end
    end
    assert(s.zone.actors and s.zone.actors[id], "missing warp actor " .. id)
  end

  -- OV21 0x021AFE65: immediate-operand map transfer (no fade; used with 0x21
  -- in Champion -> Hall of Fame #288 e3 and stadium/court transitions).
  C[0x00bf] = function(s)
    local zone, x, y, dir = s:word(), s:word(), s:word(), s:word()
    local g = s.g
    local map = g.field:mapName(zone)
    s.target = g.field:zone(map)
    assert(s.target and dirs[dir], "missing warp destination")
    g:place({map=map, x=x, y=y, dir=dirs[dir]})
  end

  -- OV21 0x021B2AB1 -> 0x021C0AA0: Hall of Fame machine Pokeball placement
  -- in zone 145 (#290 e1, 20 ticks per party member before 0x0156 1).
  C[0x0125] = function(s)
    assert(s.zone.id == 145, "unsupported Hall of Fame machine")
    local count = 0
    for _, mon in ipairs(s.g.player.party or {}) do
      if not mon.egg then count = count + 1 end
    end
    assert(count > 0, "empty Hall of Fame party")
    Scenes.timed(s.g, "wipe", count * 20 / 30)
    s.hallOfFameReady = true
  end

  -- OV10 0x0215AFE1 / 0x0215AFF5 -> ARM9 0x0200CA28 / 0x0200CA38:
  -- National Mode Pokedex unlock (#778 e15 Cedric) and query (#792 e4).
  C[0x01d0] = function(s)
    s.g.player.nationalDex = true
  end
  C[0x01d1] = function(s)
    s:write(s:word(), s.g.player.nationalDex and 1 or 0)
  end

  -- OV21 0x021D2ADD -> ARM9 0x02008DAC: increment bounded trainer record.
  C[0x023a] = function(s)
    addRecord(s.g.player, s:value(), s:value())
  end
  C[0x023b] = function(s)
    local id, dest = s:value(), s:word()
    local records = store(s.g.player).records
    s:write(dest, math.min(records and records[id] or 0, 65535))
  end
end

return Postgame
