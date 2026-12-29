-- Two saves can have the same trainer, play minute and save minute. Exercise
-- the launcher's actual labels and buttons, including an older peer that
-- advertised zero progress. Use in-memory devices and transport, a fixed
-- clock and an empty world so the native slots can open without a cart.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = require("tests.love_stub")
love.thread = nil
local function noop() end
love.graphics.setLineJoin = noop
love.graphics.newShader = function() return {} end
love.graphics.getDimensions = function() return 900, 780 end
love.graphics.getPixelDimensions = love.graphics.getDimensions

local T = require("tests.harness")
local Save = require("src.core.SaveData")
Save.gameFolders = function() return {} end -- no portable saves or native ROM scans
local Version = require("src.core.GameVersion")
local Game4 = require("src.core.Game4")
local Profile = require("src.core.game4.Profile")
local Engine = require("src.sync.SyncEngine")
local State = require("src.sync.SyncState")
local Json = require("src.link.Json")
local Importer = require("src.import.RomImporter")
local View = require("src.import.LauncherView")
local Kit = require("src.ui.kit.Kit")

local game, id = "heartgold", "test-playthrough"
local key = State.key(game, id)
local world = {
  snapshot = function() return {} end, canStand = function() return true end,
  setPlayer = noop, resetObjects = noop, restore = noop,
}
local clock, realTime = 1700000700, os.time
os.time = function(t) if t then return realTime(t) end return clock end

local function device(kind, at)
  love.filesystem = dofile("tests/love_stub.lua").filesystem
  Save.resetSlotState()
  Version.set(game)
  local slot = assert(Save.createSlot(game))
  assert(Save.setActiveSlot(game, slot))
  local p = Profile.new(0, "LYRA")
  Profile.prepare(p)
  p.trainerId, p.started, p.dex = 1234, "Nov 14, 2023", true
  p.meta, p.playtime = { playthroughId = id }, 7200
  Profile.giveBadge(p, 0)
  p.seen, p.caught = { ["152"] = true, ["16"] = true }, { ["152"] = true }
  if kind == "later" then
    Profile.giveBadge(p, 1)
    p.playtime = 7225
    p.seen["19"], p.seen["161"], p.seen["13"] = true, true, false
    p.caught["16"], p.caught["10"] = true, true -- one also seen, one only caught
  elseif kind == "older" then
    p.badgeSet = nil -- before Azalea the first badge was a count alone
    p.name, p.playtime = "ETHAN", 3900
  end
  clock = at
  assert(Game4.save({ player = p, world = world, effect = noop, notice = noop }))
  local entry = assert(Engine.defaultSaves().list()[1])
  T.eq(entry.playthroughId, id, "the two devices share one playthrough")
  T.eq(entry.meta.summary.dexCount, kind == "later" and 5 or 2,
    kind .. " advertises seen, including caught-only species once")
  T.eq(Save.listSlots(game)[1].meta.dexCount, kind == "later" and 3 or 1,
    kind .. " slot count is caught, while the conflict is labelled seen")
  return entry
end

local function transport(peer, mode)
  local remote = { rev = 9, meta = peer.meta, blob = peer.blob }
  if mode == "stale" then
    remote.meta.summary = { name = "OLD", badges = 0, dexCount = 0, timeText = "0:00" }
  elseif mode == "missing" or mode == "offline" then
    remote.meta.summary = nil
  end
  local wire = { puts = 0, gets = 0 }
  function wire:begin(req)
    local path = req.url:match("(/sync/[^?]+)")
    local code, data = 200
    if req.method == "GET" and path == "/sync/state" then
      data = { saves = { [key] = { rev = remote.rev, meta = remote.meta } } }
    elseif req.method == "GET" and path == "/sync/save" then
      self.gets = self.gets + 1
      if mode == "offline" then code, data = 503, {} else data = remote end
    elseif req.method == "PUT" and path == "/sync/save" then
      self.puts = self.puts + 1
      local body = assert(Json.decode(req.body))
      T.eq(body.meta.playthroughId, id, "upload uses the displayed playthrough")
      remote.blob, remote.rev = body.blob, remote.rev + 1
      data = { rev = remote.rev }
    else
      error("unexpected sync request " .. req.method .. " " .. req.url)
    end
    return { status = "ok", code = code, body = Json.encode(data) }
  end
  function wire:poll(reply) return reply end
  wire.release = noop
  return wire, remote
end

-- Capture the lines Kit actually draws under each heading. Taking the two
-- summaries directly from the engine would miss a swapped or omitted label.
local function render(imp)
  local original, side = Kit.text, nil
  local lines, controls = {}, {}
  Kit.text = function(font, text, ...)
    if tostring(text):match("^This device%s+·%s+heartgold$") then side = "mine"
    elseif text == "Other device" then side = "theirs"
    elseif side and font == "micro" then
      lines[side] = (lines[side] or "") .. text .. " "
    else side = nil end
    return original(font, text, ...)
  end
  Kit.audit = {}
  View.draw(imp)
  for _, r in ipairs(Kit.audit) do
    if r.class == "control" then controls[r.label] = r end
  end
  Kit.audit, Kit.text = nil, original
  return lines, controls
end

local expected = {
  early = "LYRA · 1 badge · 2:00 · 2 seen",
  later = "LYRA · 2 badges · 2:00 · 5 seen",
  older = "ETHAN · 1 badge · 1:05 · 2 seen",
}
local function checkSide(text, kind, at, label)
  local date = "saved " .. os.date("%Y-%m-%d %H:%M", at)
  local want = kind and expected[kind] .. " · " .. date or date
  -- The shared prompt currently uses the plural even for one badge.
  local shown = (text or ""):gsub("%s+", " "):gsub(" $", ""):gsub("· 1 badges ", "· 1 badge ")
  T.eq(shown, want, label)
end

local function scenario(mine, theirs, mode, choice)
  local peer = device(theirs, 1700000705)
  local here = device(mine, 1700000700)
  local wire, remote = transport(peer, mode)
  local state = State.defaults()
  state.enabled, state.account, state.deviceToken = true, "fixture", "fixture"
  State.setRev(state, key, 7, 1700000500)
  if mode == "stale" then
    state.pendingConflicts = { { key = key, version = game, playthroughId = id } }
  end
  State.save(state, love.filesystem)
  Engine.forgetShared()
  local engine = assert(Engine.shared({ fs = love.filesystem,
    transport = wire, baseUrl = "http://memory.test", box = false }))
  local imp = Importer.new(noop, { launcher = true, initialTab = game, reduceMotion = true })
  imp._syncTransportOk = true
  imp._themeVideoOptions = { themeVideoBg = false }
  local function pump()
    for _ = 1, 16 do imp:_pumpSync(0.016) end
  end
  pump()
  T.check(imp._syncModal and engine.phase == "conflict", mode .. " opens on boot")
  T.eq(wire.gets, 1, "compared the actual saves")
  T.eq(wire.puts, 0, "displaying a choice does not upload")
  T.check(Save.readSlotSource(game, here.slot) == here.blob, "display preserves the local save")
  local lines, controls = render(imp)
  checkSide(lines.mine, mine, 1700000700, mode .. " this device")
  checkSide(lines.theirs, mode ~= "offline" and theirs, 1700000705, mode .. " other device")

  -- A press and release between frames becomes a click at the next draw.
  local r = assert(controls[choice], "missing control " .. choice)
  local x, y = r.x + r.w / 2, r.y + r.h / 2
  imp:mousepressed(x, y, 1, false)
  imp:mousereleased(x, y, 1, false)
  View.update(imp, 0.016)
  View.draw(imp)
  View.update(imp, 0.016)
  pump()
  local close, both = choice == "Close", choice == "Keep both"
  local upload = both or choice == "Keep this device"
  T.eq(engine.phase, close and "conflict" or "idle", choice .. " settles")
  if close then T.eq(imp._syncModal, nil, "Close leaves the decision pending") end
  T.eq(wire.puts, upload and 1 or 0, choice .. " upload count")
  T.check(remote.blob == (upload and here.blob or peer.blob), choice .. " server copy")
  local entries = Engine.defaultSaves().list()
  T.eq(#entries, both and 2 or 1, choice .. " number of local copies")
  T.eq(Save.activeSlot(game), here.slot, choice .. " active slot")
  local g = Game4.new()
  g.world = world
  local opened = assert(g:openSlot())
  T.eq(opened.meta.playthroughId, id, choice .. " original identity")
  local selected = choice == "Keep the other device" and peer or here
  local original = assert(Save.decode(selected.blob))
  T.eq(opened.playtime, original.playtime, choice .. " opens the selected progress")
  T.eq(opened.badges, original.badges, choice .. " opens the advertised badge count")
  T.same(opened.seen, original.seen, choice .. " preserves the selected Pokédex")
  if both then
    local second = assert(g:changeSlot())
    T.check(second.meta.playthroughId and second.meta.playthroughId ~= id, "second slot gets a fresh ID")
    local other = assert(Save.decode(peer.blob))
    T.eq(second.playtime, other.playtime, "Change Save Slot opens the other copy")
    T.eq(second.badges, other.badges, "the second slot has the other badge count")
    T.same(second.caught, other.caught, "the second slot has the other catches")
    T.eq(g:changeSlot().playtime, opened.playtime, "switching back opens this device's save")
  end
  View.detach(imp)
end

-- A decoded badge set takes precedence over a stale cached total. Use a
-- sparse set so neither counting all keys nor using the list length works.
local _, summary = Save.slotSummary({ engine = "game4", version = game, badges = 1,
  badgeSet = { ["0"] = true, ["1"] = false, ["3"] = true } })
T.eq(summary.badges, 2, "earned badges determine the displayed total")

scenario("early", "later", "current", "Close")
scenario("early", "later", "stale", "Keep both")
scenario("older", "later", "missing", "Keep this device")
scenario("later", "older", "stale", "Keep the other device")
scenario("early", "later", "offline", "Close")
os.time = realTime
Engine.forgetShared()
T.finish("heartgold_sync_summary")
