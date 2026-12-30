-- Prepared playback of the two independent app scopes in member 556 e3.
-- Leave the intervening story, battles and player state to the route tests.
local function eleven(g,render,advance)
  local scene,calls=g.castleDemo,g.audio.calls
  assert(scene.id==11 and scene.frames==1261 and #scene.objects==3)
  assert(#calls==1 and calls[1][1]=="play" and calls[1][2]==1166)
  local dark,blank=render()
  assert(dark==blank)
  advance(154.5)
  assert(#calls==1)
  advance(155)
  assert(#calls==4 and calls[2][2]==1885 and calls[3][2]==1521 and calls[4][2]==1700)
  assert(calls[2][3]==2^(-200/768) and calls[2][4]==120/127)
  advance(350)
  local a,b=render("eleven-350")
  assert(a~=b and a~=dark and b~=dark)
  advance(807)
  local c,d=render("eleven-807")
  assert(c~=a and d~=b)
  g.dualScreen=false
  assert(render()~=c)
  g.dualScreen=true
  advance(1120.5)
  local upper,lower=render()
  assert(upper==dark and lower==dark)
  advance(1190)
  assert(render("eleven-1190")~=dark and #calls==18)
  advance(1220)
  assert(#calls==19 and calls[19][1]=="fadeMusic" and calls[19][3]==30)
  advance(1260)
  assert(render()==dark and g.castleDemo==scene)
  assert(advance(1261) and calls[20][1]=="stopMusic")
end

local function digest(canvas,label,i)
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

local function verify()
  require("src.core.GameVersion").set("black")
  local Demo=require("src.core.game5.field.CastleDemo")
  local Scenes=require("src.core.game5.Scenes")
  local View=require("src.core.game5.View")
  local Script=require("src.core.game5.script.Script")
  local C=require("src.core.game5.script.Commands")
  local file=assert(io.open(assert(os.getenv("BLACK_ROM")),"rb"))
  local cart=require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()
  local audio={calls={}}
  for _,name in ipairs({"play","effect","stopEffect","fadeMusic","stopMusic"}) do
    audio[name]=function(_,...) audio.calls[#audio.calls+1]={name,...} end
  end
  local lg=love.graphics
  local g={mode="field",time=8,since=3,blackHold=true,dualScreen=true,audio=audio,
    canvas=lg.newCanvas(512,384,{dpiscale=1}),
    depth=lg.newCanvas(512,384,{format="depth24stencil8",readable=false,dpiscale=1})}
  assert(not Demo.play(g,11,0))
  for _,bad in ipairs({182,181}) do
    g.cart={member=function(_,path,id)
      local bytes=cart:member(path,id)
      if id==bad then return bytes:sub(1,-2) end
      return bytes
    end}
    local ok,err=Demo.play(g,11,0)
    assert(not ok and err:find("re-import Black",1,true))
  end
  g.cart=cart
  assert(not Demo.play(g,12,0) and not Demo.play(g,11,1))
  local r=require("src.import.gen5.Binary").reader(cart:member("a/0/5/7",556))
  local s=setmetatable({g=g,member=556,entry=3,r=r,at=0x4df,pc=0x4e1},Script)
  assert(not pcall(C[0x154],s))
  s.app,s.at,s.pc=true,0x653,0x4e1
  assert(not pcall(C[0x154],s))
  assert(not g.castleDemo and g.blackHold and #audio.calls==0)

  local function run(at,check)
    local function command()
      s.at=s.pc
      s.op=s:word()
      C[s.op](s)
    end
    s.app,s.pc=nil,at-2
    local thread=coroutine.create(function()
      if not check then
        local ok,err=Demo.play(g,11,0)
        assert(not ok and err:find("re-import Black",1,true))
        return
      end
      command()
      assert(s.app and s.pc==at)
      command()
      command()
      assert(not s.app and s.pc==at+8)
    end)
    function g.resume() assert(coroutine.resume(thread)) end
    g:resume()
    local scene=assert(g.castleDemo)
    assert(Scenes.active(g.mode) and g.mode=="castleDemo" and not Demo.play(g,9,0))
    local duration=g.duration
    Scenes.update(g,0,true)
    assert(g.duration==duration and g.castleDemo==scene)
    local function advance(frame)
      local t=scene.started+frame/30
      local dt=t-g.time
      g.time=t
      Scenes.update(g,dt,false)
      return coroutine.status(thread)=="dead"
    end
    local function render(label)
      local depth=lg.getStackDepth()
      View.draw(g)
      assert(not scene.error and lg.getStackDepth()==depth)
      return digest(g.canvas,label,1),digest(g.bottom,label,2)
    end
    if check then check(g,render,advance)
    else
      advance(155)
      scene.camera=nil
      local depth=lg.getStackDepth()
      View.draw(g)
      assert(scene.error and lg.getStackDepth()==depth and advance(156))
      assert(audio.calls[#audio.calls-1][1]=="stopEffect")
    end
    local count=#audio.calls
    Demo.release(g)
    assert(#audio.calls==count and not scene.objects and not scene.shader and not scene.camera)
    assert(not g.castleDemo and not g.duration and g.mode=="field" and g.since==3 and g.blackHold)
  end
  run(0x4df,eleven)
  run(0x653,require("tests.gen5.black_castle_demo.nine"))
  run(0x4df,nil)
  g.canvas:release()
  g.bottom:release()
  g.depth:release()
end

function love.load()
  local ok,err=xpcall(verify,debug.traceback)
  love.graphics.setCanvas()
  print(ok and "Black castle scenes passed" or err)
  love.event.quit(ok and 0 or 1)
end
