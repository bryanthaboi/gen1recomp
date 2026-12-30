-- Prepared playback only. Activity tests own fare, scripts and rewards.
local function verify()
  require("src.core.GameVersion").set("black")
  local Game5=require("src.core.Game5")
  local Cruise=require("src.core.game5.field.Cruise")
  local Scenes=require("src.core.game5.Scenes")
  local View=require("src.core.game5.View")
  local file=assert(io.open(assert(os.getenv("BLACK_ROM")),"rb"))
  local cart=require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()
  local lg=love.graphics
  local p={map="zone:52",x=92,y=20,dir="up",stage=5,gender="boy",flags={},vars={}}
  local calls={}
  local g={cart=cart,player=p,time=5,mode="field",blackHold=true,since=2,audio={},menu={},
    dualScreen=true,canvas=lg.newCanvas(512,384,{dpiscale=1}),
    depth=lg.newCanvas(512,384,{format="depth24stencil8",readable=false,dpiscale=1})}
  function g.audio:effect(id) calls[#calls+1]=id end
  function g.audio:stopEffect(id) calls[#calls+1]=-id end
  local function clean(scene)
    assert(not g.cruise and not g.duration and g.blackHold and g.mode=="field" and g.since==2)
    assert(not scene or not scene.objects and not scene.shader and not scene.camera)
  end
  for _,id in ipairs({10,35,20,30}) do
    g.cart={member=function(_,path,n)
      local bytes=cart:member(path,n)
      if path=="a/1/6/0" and n==id then return bytes:sub(1,8) end
      return bytes
    end}
    local result,err=Cruise.play(g,id==10 and 2 or 1,0)
    assert(not result and err==Cruise.missing and #calls==0)
    clean()
  end
  g.cart=cart
  local script,elapsed,status
  function g.resume() assert(coroutine.resume(script)) end
  local function start(id,ticks)
    calls,elapsed,status={},nil,nil
    script=coroutine.create(function() elapsed,status=Cruise.play(g,id,ticks) end)
    g:resume()
    assert(not g.blackHold and Scenes.active(g.mode) and g.cruise,status)
    return g.cruise
  end
  local function capture(canvas,label)
    local pixels=canvas:newImageData()
    local digest=love.data.hash("sha256",pixels:getString())
    if label and os.getenv("BLACK_FRAMES") then
      local out=assert(io.open(os.getenv("BLACK_FRAMES").."/"..label..".png","wb"))
      out:write(pixels:encode("png"):getString())
      out:close()
    end
    pixels:release()
    return digest
  end
  local function render(label,lower)
    local depth=lg.getStackDepth()
    View.draw(g)
    assert(lg.getStackDepth()==depth and lg.getCanvas()==nil)
    assert(not g.cruise.error,g.cruise.error)
    return capture(g.canvas,label),capture(g.bottom,lower)
  end
  local function advance(frame)
    local before=g.time
    g.time=g.cruise.started+frame/30
    Scenes.update(g,g.time-before,false)
  end
  local scene=start(2,0)
  local black,lower=render()
  assert(black==lower)
  advance(40)
  Game5.press(g,"a")
  local port,blank=render("port")
  assert(port~=black and blank==black and calls[1]==2007)
  advance(125)
  advance(201)
  local sailing=render("departure")
  assert(sailing~=port and calls[2]==2025 and calls[3]==1757)
  advance(269)
  advance(301)
  assert(elapsed==0 and status==0 and calls[4]==1376)
  clean(scene)

  scene=start(1,1300)
  Game5.press(g,"b")
  assert(not scene.exit)
  advance(50)
  local deck,map=render("deck","map")
  assert(deck~=black and map~=black and calls[1]==1758 and calls[2]==1757)
  advance(130)
  Game5.press(g,"b")
  advance(131)
  assert(elapsed==1430 and status==0 and calls[3]==-1758)
  clean(scene)

  p.gender="girl"
  scene=start(1,2700)
  advance(300)
  local late,changed=render("return","map-return")
  assert(deck~=late and map~=changed and #calls==1)
  advance(1350)
  assert(calls[2]==1757)
  advance(2680)
  assert(render("fade")~=late)
  advance(2700)
  assert(elapsed==5400 and status==2 and calls[3]==-1758)
  clean(scene)

  scene=start(1,0)
  advance(120)
  render("start")
  scene.camera=nil
  View.draw(g)
  assert(scene.error and not elapsed)
  advance(121)
  assert(status==Cruise.missing and calls[2]==-1758)
  clean(scene)
  scene=start(2,0)
  advance(2)
  Cruise.release(g)
  Cruise.release(g)
  assert(calls[2]==-2007)
  clean(scene)

  local field=require("src.core.game5.Field").new(cart)
  p.vars[0x4020],p.vars[0x4027]=30,44
  p.royal={slots={{model=52}}}
  lg.setCanvas({g.canvas,depthstencil=g.depth})
  lg.clear(0,0,0,1,0,1)
  lg.push("all")
  lg.scale(2)
  field:draw(p,0)
  lg.pop()
  lg.setCanvas()
  capture(g.canvas,"passengers")
  assert(field.scene.sprites[field.models[52]] and field.scene.sprites[field.models[44]])
  g.canvas:release()
  g.bottom:release()
  g.depth:release()
end

function love.load()
  local ok,err=xpcall(verify,debug.traceback)
  love.graphics.setCanvas()
  print(ok and "Black cruise playback passed" or err)
  love.event.quit(ok and 0 or 1)
end
