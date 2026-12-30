local Avatars = require("src.online.union.Avatars")
local GameVersion = require("src.core.GameVersion")
local Route = require("src.core.game5.field.Route")
local Skin5 = require("src.ui.union.ds.Skin5")
local Ui = require("src.ui.union.ds.Ui")
local UnionRoom = require("src.core.game5.field.UnionRoom")

local Host = {}
Host.__index = Host

Host.gen = 5
Host.map = UnionRoom.map
Host.FIRST = 300
Host.ATTENDANT = { x = 18, y = 2 }
Host.BOARD = { x = 17, y = 2 }
Host.CLERK = 80

local AROUND = { { 0, -1, "down" }, { 1, 0, "left" }, { 0, 1, "up" }, { -1, 0, "right" } }
local CENTERS = { { 11, 10 }, { 7, 10 }, { 15, 10 }, { 11, 5 }, { 7, 5 }, { 15, 5 }, { 3, 10 }, { 19, 10 }, { 3, 5 }, { 19, 5 } }

function Host.new(game)
  local self = setmetatable({ game = game, version = GameVersion.get() }, Host)
  self.ui = Ui.new(game, Skin5.new(game))
  return self
end

function Host:ctx()
  local p = self.game.player
  return { version = self.version, game = self.game, name = p.name, trainerId = p.trainerId,
    gender = p.gender == "girl" and 1 or 0, style = "player" }
end

function Host:data() return require("src.online.xgen.Datasets").get(self.version) end
function Host:party() return self.game.player.party end

function Host:cell(slot)
  local c = CENTERS[(slot - 1) % #CENTERS + 1]
  local a = AROUND[math.floor((slot - 1) / #CENTERS) + 1]
  if c and a then return c[1] + a[1], c[2] + a[2], a[3] end
end

function Host:player()
  local p, m = self.game.player, self.game.motion
  return { x = p.x, y = p.y, dir = p.dir, tx = m and p.x + m.x, ty = m and p.y + m.y }
end

function Host:idle()
  local g = self.game
  return g.mode == "field" and not (g.script or g.motion or g.cover or g.reveal or g.pending)
end

local function objects(self)
  local extras = self.game.field.extras or {}
  self.game.field.extras = extras
  extras[Host.map] = extras[Host.map] or {}
  return extras[Host.map]
end

local function picture(o)
  local e = o.union
  local entry = e.avatar
  if e.shown ~= entry then e.shown, e.poses = entry, {} end
  if e.poses[o.dir] == nil then
    local image = Avatars.poseImage(entry, Avatars.pose(entry, o.dir, 0, false))
    e.poses[o.dir] = image and { image = image, width = image:getWidth(), height = image:getHeight(),
      feet = entry.anchor and entry.anchor.y } or false
  end
  return e.poses[o.dir]
end

local function person(self, id, at, onTalk)
  local o = { id = Host.FIRST + id, runtime = true, kind = "actor", x = at.x, y = at.y, dir = at.dir or "down",
    script = 0, lift = 0, texture = 0, onTalk = onTalk }
  local list = objects(self)
  list[#list + 1] = o
  return o
end

local function drop(self, o)
  local list = objects(self)
  for i = #list, 1, -1 do if list[i] == o then table.remove(list, i) end end
end

function Host:add(e)
  e.object = person(self, e.unionSlot, e, function() self.session:talk(e) end)
  e.object.union, e.object.picture, e.object.alpha = e, picture, e.alpha
end

function Host:remove(e) drop(self, e.object) end

function Host:open(session)
  self.session = session
  self.clerk = person(self, 0, Host.ATTENDANT, function() session:board("attendant") end)
  self.clerk.model, self.clerk.texture = Host.CLERK, self.game.field.models[Host.CLERK]
  self.sign = person(self, 41, Host.BOARD, function() session:board("check") end)
  self.sign.picture = require("src.ui.union.ds.Sign").pose
end

function Host:close()
  drop(self, self.clerk)
  drop(self, self.sign)
end

function Host:sync(e) e.object.dir, e.object.alpha = e.dir, e.alpha end

function Host:project(e) return Route.project(self.game, e.x, e.y, 2) end

local function pick(g, onPick)
  g.usingPotion, g.mode, g.cursor = true, "party", 1
  g.partyPrompt = g.text:get(157, 9)
  local index = coroutine.yield()
  g.usingPotion, g.partyPrompt = nil, nil
  g.afterEvent = function() onPick(index and g.player.party[index]) end
end

function Host:pickMon(onPick) self.game:event(pick, onPick) end

function Host:atOrigin(save) return UnionRoom.atOrigin(self.game, save) end

return Host
