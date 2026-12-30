local Common = require("src.core.game5.script.Common")

local UnionRoom = { zone = 422, map = "zone:422", desk = 2101, x = 11, y = 15 }

local EXIT_Y = 16
local PLACE = { "map", "x", "y", "dir", "upper", "rail", "liftHeight" }

local function line(g, id)
  local _, _, bank = Common.resolve(UnionRoom.desk)
  return (g.text:get(bank, id, true):gsub("{be01:0}\n?", "\f"):gsub("{be00:0}", ""):gsub("\f$", ""))
end

local function ask(g, id)
  local intro, prompt = line(g, id):match("^(.*)\f(.-)$")
  g:say(intro)
  return prompt
end

local function fit(p)
  for _, mon in ipairs(p.party) do if not mon.egg then return true end end
end

local function choose(g, prompt)
  g:say(prompt)
  return require("src.core.game5.menu.Services").choose(g, "Union Room", { line(g, 18), line(g, 20), line(g, 19) })
end

function UnionRoom.reception(g)
  local p = g.player
  g.audio:effect(1351)
  local prompt = ask(g, 13)
  if not fit(p) then return g:say(line(g, 21)) end
  local pick = choose(g, prompt)
  while pick == 2 do pick = choose(g, ask(g, 14)) end
  if pick ~= 1 then return g:say(line(g, 17)) end
  g:say(line(g, 16))
  local back = {}
  for _, key in ipairs(PLACE) do back[key] = p[key] end
  back.dir = "down"
  require("src.core.game5.Story").warp(g, { map = UnionRoom.map, x = UnionRoom.x, y = UnionRoom.y, dir = "up" })
  if p.map == UnionRoom.map then p.unionReturn = back end
end

local function origin(g)
  local p = g.player
  return p.unionReturn or require("src.core.game5.field.ReturnPoints").blackout(g.field, p)
end

local function depart(g)
  local to = assert(origin(g))
  g.audio:effect(1369)
  require("src.core.game5.Story").warp(g, to)
  if g.player.map ~= UnionRoom.map then g.player.unionReturn = nil end
end

function UnionRoom.leave(g, dir)
  local p = g.player
  if p.map ~= UnionRoom.map or dir ~= "down" or p.y ~= EXIT_Y then return false end
  g.blocked = dir
  g:event(depart)
  return true
end

function UnionRoom.pad(g)
  local p = g.player
  local on = p.x == UnionRoom.x and p.y == UnionRoom.y
  if not on then
    g.unionPad = true
  elseif g.unionPad then
    g.unionPad = nil
    g:event(depart)
    return true
  end
  return false
end

function UnionRoom.atOrigin(g, save)
  local p = g.player
  if p.map ~= UnionRoom.map then return save() end
  local back = origin(g)
  if not back then return false, "invalid" end
  local kept, held = {}, p.unionReturn
  for _, key in ipairs(PLACE) do kept[key], p[key] = p[key], back[key] end
  p.unionReturn = nil
  local ok, a, b, c = pcall(save)
  for _, key in ipairs(PLACE) do p[key] = kept[key] end
  p.unionReturn = held
  if not ok then error(a, 0) end
  return a, b, c
end

return UnionRoom
