local Avatars = require("src.online.union.Avatars")
local GameVersion = require("src.core.GameVersion")
local UnionRoom = require("src.core.game4.field.UnionRoom")
local Skin4 = require("src.ui.union.ds.Skin4")
local Ui = require("src.ui.union.ds.Ui")

local Host = {}
Host.__index = Host

Host.gen = 4
Host.map = UnionRoom.map
Host.FEMALE = 97
Host.FIRST = 300
Host.ATTENDANT = { x = 13, y = 3 }
Host.BOARD = { x = 12, y = 3 }
Host.CLERK = 337

local AROUND = { { 0, -1, "down" }, { 1, 0, "left" }, { 0, 1, "up" }, { -1, 0, "right" } }
local CENTERS = { { 8, 7 }, { 5, 9 }, { 11, 9 }, { 10, 4 }, { 6, 4 }, { 3, 12 }, { 13, 12 }, { 2, 6 }, { 14, 6 }, { 8, 11 } }

function Host.new(game)
  local version = game.version or (game.cart and game.cart.version) or GameVersion.get()
  local self = setmetatable({ game = game, version = version }, Host)
  self.ui = Ui.new(game, Skin4.new(game))
  return self
end

function Host:ctx()
  local p = self.game.player
  return { version = self.version, game = self.game, name = p.name, trainerId = p.trainerId,
    gender = p.sprite == Host.FEMALE and 1 or 0, style = "player" }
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
  local to = m and m.dest
  return { x = p.x, y = p.z, dir = p.dir, tx = to and to.x, ty = to and to.z }
end

function Host:idle() return self.game:roaming() and not self.game.motion end

local function objects(self) return self.game.world:allObjects(Host.map) end

local function picture(o)
  local e = o.union
  local entry = e.avatar
  if e.shown ~= entry then e.shown, e.poses = entry, {} end
  if e.poses[o.dir] == nil then
    local image = Avatars.poseImage(entry, Avatars.pose(entry, o.dir, 0, false))
    e.poses[o.dir] = image and { image = image, width = image:getWidth(), height = image:getHeight() } or false
  end
  return e.poses[o.dir]
end

local function person(self, id, at, sprite, onTalk)
  local o = { id = Host.FIRST + id, runtime = true, sprite = sprite, movement = 0, type = 0, flag = 0, script = 0,
    dir = at.dir or "down", range = 0, param0 = 0, param1 = 0, param2 = 0, x = at.x, z = at.y, floor = 0,
    home = { x = at.x, z = at.y, dir = at.dir or "down", rangeX = -1, rangeZ = -1 }, onTalk = onTalk }
  local list = objects(self)
  list[#list + 1] = o
  return o
end

local function drop(self, o)
  local list = objects(self)
  for i = #list, 1, -1 do if list[i] == o then table.remove(list, i) end end
end

function Host:add(e)
  e.object = person(self, e.unionSlot, e, 0, function() self.session:talk(e) return true end)
  e.object.union, e.object.picture, e.object.alpha = e, picture, e.alpha
end

function Host:remove(e) drop(self, e.object) end

function Host:open(session)
  self.session = session
  self.clerk = person(self, 0, Host.ATTENDANT, Host.CLERK, function() session:board("attendant") return true end)
  self.sign = person(self, 41, Host.BOARD, 0, function() session:board("check") return true end)
  self.sign.picture, self.sign.shiftX = require("src.ui.union.ds.Sign").pose, -4
end

function Host:close()
  drop(self, self.clerk)
  drop(self, self.sign)
end

function Host:sync(e) e.object.dir, e.object.alpha = e.dir, e.alpha end

function Host:project(e)
  local world, scene = self.game.world, self.game.scene
  local x, y = scene:project(e.x * 16 + 8, world:height(Host.map, e.x, e.y, 0), e.y * 16 + 14)
  if x then return x / 2, y / 2 end
end

function Host:pickMon(onPick)
  local game = self.game
  local function selected(i)
    game.menu = nil
    onPick(i and game.player.party[i])
  end
  game.menu = require("src.core.game4.Party").new(game.cart, game.player, selected, selected, 29)
  game.menu.refuseEggs = true
  game.menu.audio, game.menu.game = game.audio, game
  game.fieldPanel = true
end

function Host:atOrigin(save)
  local p = self.game.player
  local back = p.dynamicWarp
  -- A profile may identify a warp by number alone. Only replace the
  -- current, playable tile when the return record includes both coordinates.
  if p.map ~= Host.map or not UnionRoom.validWarp(back) then
    return save()
  end
  local kept = { map = p.map, x = p.x, z = p.z, y = p.y, dir = p.dir, actors = p.actors, travel = p.travel }
  p.map, p.x, p.z, p.y, p.dir = back.map, back.x, back.z, nil, "down"
  p.actors, p.travel, p.dynamicWarp = nil, nil, nil
  local ok, a, b, c = pcall(save)
  for key in pairs({ map = 1, x = 1, z = 1, y = 1, dir = 1, actors = 1, travel = 1 }) do p[key] = kept[key] end
  p.dynamicWarp = back
  if not ok then error(a, 0) end
  return a, b, c
end

return Host
