-- Prepared warp records and a single scene command. Stop at the chamber
-- threshold without entering the final script or modifying a player.
local function links(cart)
  local Maps=require("src.core.game5.field.Maps")
  local field={cart=cart}
  Maps.init(field,cart)
  for _,link in ipairs({
    {144,1,139,1},{139,0,264,1},{264,0,265,0},{265,1,269,0},
    {269,4,273,0},{273,4,277,0},{277,1,278,0},
  }) do
    local from,i,to,j=unpack(link)
    local a,b=Maps.zone(field,from).warps[i],Maps.zone(field,to).warps[j]
    assert(a.zone==to and a.anchor==j and b.zone==from and b.anchor==i)
    assert(not a.rail and not b.rail)
  end
end

local function verify()
  require("src.core.GameVersion").set("black")
  local Rise=require("src.core.game5.field.CastleRise")
  local Scenes=require("src.core.game5.Scenes")
  local View=require("src.core.game5.View")
  local Script=require("src.core.game5.script.Script")
  local C=require("src.core.game5.script.Commands")
  local file=assert(io.open(assert(os.getenv("BLACK_ROM")),"rb"))
  local cart=require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()
  links(cart)
  local calls,audio={},{}
  for _,name in ipairs({"play","effect","stopEffect","fadeMusic","stopMusic"}) do
    audio[name]=function(_,...) calls[#calls+1]={name,...} end
  end
  local lg=love.graphics
  local g={mode="field",time=8,audio=audio,dualScreen=true,blackHold=true,
    canvas=lg.newCanvas(512,384,{dpiscale=1}),
    depth=lg.newCanvas(512,384,{format="depth24stencil8",readable=false,dpiscale=1})}
  assert(not Rise.play(g,6,0))
  g.cart={member=function(_,path,id)
    if id==134 then return "" end
    return cart:member(path,id)
  end}
  local ok,err=Rise.play(g,6,0)
  assert(not ok and err:find("re-import Black",1,true) and not g.castleRise and #calls==0)
  g.cart=cart
  local r=require("src.import.gen5.Binary").reader(cart:member("a/0/5/7",288))
  local s=setmetatable({g=g,member=288,entry=1,r=r,pc=0x1a4},Script)
  local thread=coroutine.create(function()
    C[s:word()](s)
    assert(s.app and s.pc==0x1a6)
    C[s:word()](s)
    assert(s.pc==0x1ac)
    C[s:word()](s)
    assert(not s.app)
  end)
  function g.resume() assert(coroutine.resume(thread)) end
  g:resume()
  local scene=assert(g.castleRise)
  local function advance(frame)
    local t=scene.started+frame/30
    local dt=t-g.time
    g.time=t
    Scenes.update(g,dt,false)
  end
  local function render(label)
    local depth=lg.getStackDepth()
    View.draw(g)
    assert(not scene.error and lg.getStackDepth()==depth)
    local function digest(canvas,i)
      local pixels=canvas:newImageData()
      local hash=love.data.hash("sha256",pixels:getString())
      local dir=os.getenv("BLACK_FRAMES")
      if label and dir then
        local out=assert(io.open(dir.."/"..label..i..".png","wb"))
        out:write(pixels:encode("png"):getString())
        out:close()
      end
      pixels:release()
      return hash
    end
    return digest(g.canvas,1),digest(g.bottom,2)
  end
  assert(Scenes.active(g.mode) and g.mode=="castleRise" and scene.frames==1615)
  local dark,blank=render()
  assert(dark==blank)
  Scenes.update(g,0,true)
  assert(#calls==1 and calls[1][2]==1104 and g.castleRise==scene)
  advance(170)
  assert(calls[2][2]==2017)
  local a,b=render("before")
  assert(a~=b and a~=dark and b~=dark)
  advance(700)
  local c,d=render("walls")
  assert(c~=a and d~=b)
  advance(1500)
  local e,f=render("raised")
  assert(e~=c and f~=d)
  g.dualScreen=false
  assert(render("stacked")~=e)
  g.dualScreen=true
  advance(1582)
  assert(#calls==80 and calls[80][1]=="fadeMusic" and calls[80][3]==30)
  advance(1614)
  assert(render()==dark and g.castleRise==scene)
  advance(1615)
  assert(coroutine.status(thread)=="dead" and calls[81][1]=="stopMusic")
  Rise.release(g)
  assert(#calls==81 and not scene.objects and not scene.shader and not scene.camera)
  assert(g.blackHold and not g.castleRise and not g.duration and g.mode=="field")
  g.canvas:release()
  g.bottom:release()
  g.depth:release()
end

function love.load()
  local ok,err=xpcall(verify,debug.traceback)
  love.graphics.setCanvas()
  print(ok and "Black castle approach passed" or err)
  love.event.quit(ok and 0 or 1)
end
