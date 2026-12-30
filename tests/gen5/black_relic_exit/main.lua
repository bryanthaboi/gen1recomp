-- Prepared #316 entry 5 camera and departure only. Run in an isolated
-- LÖVE session with read-only BLACK_ROM and optional BLACK_FRAMES.
local function verify()
  require("src.core.GameVersion").set("black")
  local file = assert(io.open(assert(os.getenv("BLACK_ROM")),"rb"))
  local cart = require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()
  local Binary = require("src.import.gen5.Binary")
  local row = Binary.reader(cart:member("a/1/1/7",17))
  assert(row.size==36 and row.u32(0)==57 and row.u32(4)==56)
  assert(row.u16(8)==103 and row.u16(16)==104 and row.u16(18)==105 and row.u16(20)==106)

  local Commands = require("src.core.game5.script.Commands")
  local Script = require("src.core.game5.script.Script")
  local Exit = require("src.core.game5.field.RelicExit")
  local g = require("src.core.Game5").new()
  g:init(cart,{blackMusicVol=0,blackSfxVol=0})
  local lg,p,field = love.graphics,g.player,g.field
  g.canvas = lg.newCanvas(512,384,{dpiscale=1})
  g.depth = lg.newCanvas(512,384,{dpiscale=1,format="depth24stencil8",readable=false})
  p.stage,p.name,p.starter = 5,"Test",495
  p.party[1] = g.battle:mon(497,50)
  g:place({map="zone:158",x=61,y=32,dir="down"})
  local zone = field:zone(p.map)
  assert(zone.script==316 and zone.actors[4].model==97)
  local function actor()
    for _,a in ipairs(field:pose(p).list) do if a.id==4 then return a end end
    error("missing actor 4")
  end
  local cue,play = nil,g.audio.effect
  function g.audio:effect(id,...)
    if id==1650 then
      assert(not cue)
      cue = math.floor((g.time-field.departure.started)*60+0.5)
    end
    return play(self,id,...)
  end
  local function render(label)
    local depth = lg.getStackDepth()
    g:draw()
    local s = field.departure
    assert(not s.error,s.error)
    assert(depth==lg.getStackDepth() and not lg.getCanvas())
    local data = g.canvas:newImageData()
    local hash = love.data.hash("sha256",data:getString())
    local dir = os.getenv("BLACK_FRAMES")
    if dir and label then
      local out = assert(io.open(dir.."/"..label..".png","wb"))
      out:write(data:encode("png"):getString())
      out:close()
    end
    data:release()
    return hash
  end

  -- Use the actual commands from camera save to camera restore. Stop
  -- before the next speaker, rewards and changes to story flags.
  local s = setmetatable({g=g,zone=zone,member=316,entry=5,base=0,pc=0x24b,
    moves={},r=Binary.reader(cart:member("a/0/5/7",316))},Script)
  g:event(function()
    while s.pc<0x281 do
      s.at = s.pc
      s.op = s:word()
      Commands[s.op](s)
      if s.at==0x273 then assert(s.op==0x1a1 and actor().hidden and not field.departure) end
    end
    assert(s.pc==0x281)
  end)
  for _=1,180 do
    if field.departure then break end
    g:step(1/60)
  end
  local scene = assert(field.departure)
  assert(scene.id==4 and scene.length==91 and scene.frames==71)
  local a = actor()
  assert(a.x==60 and a.y==33 and a.dir=="down")
  local labels = {[0]="start",[24]="cue",[48]="flight",[60]="burst",[74]="tail"}
  local previous
  for tick=0,181 do
    assert(g.mode=="departure" and field.departure==scene and not a.hidden)
    g:press("start")
    assert(g.mode=="departure" and field.departure==scene)
    local label = labels[tick/2]
    if label then
      local frame = render(label)
      assert(scene.shader and frame~=previous)
      previous = frame
    end
    g:step(1/60)
  end
  assert(cue==48 and scene.finished and not field.departure)
  assert(not (scene.objects or scene.shader or scene.particles))
  for _=1,60 do
    if not g.script then break end
    g:step(1/60)
  end
  assert(not g.script and g.mode=="field" and actor().hidden and not field:pose(p).pan)
  Exit.release(g)
  assert(not zone.actors[4].hidden and not (p.flags and p.flags[0x24d]))
  g.canvas:release()
  g.depth:release()
  g.bottom:release()
end

function love.load()
  local ok,err = xpcall(verify,debug.traceback)
  love.graphics.setCanvas()
  print(ok and "Black Relic Castle departure passed" or err)
  love.event.quit(ok and 0 or 1)
end
