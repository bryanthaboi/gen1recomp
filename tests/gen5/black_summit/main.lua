-- Isolated playback fixture. No map entry, script writes or save slots.
local function verify()
  require("src.core.GameVersion").set("black")
  local Game5 = require("src.core.Game5")
  local Summit = require("src.core.game5.field.Summit")
  local Scenes = require("src.core.game5.Scenes")
  local View = require("src.core.game5.View")
  local file = assert(io.open(assert(os.getenv("BLACK_ROM")),"rb"))
  local cart = require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()
  local calls = {}
  local audio = {}
  function audio.effect(_,id,pitch,gain) calls[#calls+1]={id,pitch,gain} end
  function audio.stopEffect(_,id) calls[#calls+1]={-id} end
  local lg = love.graphics
  local g = {audio=audio,mode="field",time=5,since=2,menu={},blackHold=true,
    dualScreen=true,canvas=lg.newCanvas(512,384,{dpiscale=1}),
    depth=lg.newCanvas(512,384,{format="depth24stencil8",readable=false,dpiscale=1})}
  local function clean()
    assert(not g.summit and not g.duration and g.mode=="field" and g.since==2 and g.blackHold)
  end
  local function reject(id,param)
    local ok,err = Summit.play(g,id,param)
    assert(not ok and err and #calls==0)
    clean()
    return err
  end
  reject(14,0)
  reject(13,1)
  assert(reject(13,0):find("re-import Black",1,true))
  for _,bad in ipairs({203,196,202}) do
    g.cart = {member=function(_,path,id)
      local bytes=cart:member(path,id)
      if id==bad then return bytes:sub(1,12) end
      return bytes
    end}
    assert(reject(13,0):find("re-import Black",1,true))
  end
  g.cart=cart
  local done,reason,script
  function g.resume() assert(coroutine.resume(script)) end
  local function start()
    done,reason=nil,nil
    script=coroutine.create(function() done,reason=Summit.play(g,13,0) end)
    g:resume()
    assert(Scenes.active(g.mode) and g.mode=="summit" and not g.blackHold)
    return assert(g.summit)
  end
  local function capture(canvas,label)
    local pixels=canvas:newImageData()
    local digest=love.data.hash("sha256",pixels:getString())
    local dir=os.getenv("BLACK_FRAMES")
    if dir and label then
      local out=assert(io.open(dir.."/"..label..".png","wb"))
      out:write(pixels:encode("png"):getString())
      out:close()
    end
    pixels:release()
    return digest
  end
  local function render(label)
    local depth=lg.getStackDepth()
    View.draw(g)
    assert(lg.getStackDepth()==depth and lg.getCanvas()==nil)
    assert(not g.summit.error,g.summit.error)
    return capture(g.canvas,label),capture(g.bottom)
  end
  local scene=start()
  assert(scene.camera.u32(0)==552 and #scene.objects==2)
  assert(scene.objects[1].joints.frames==551 and scene.objects[2].joints.frames==552)
  local covered,black=render()
  assert(covered==black)
  for _,key in ipairs({"a","b","start","left"}) do
    Game5.press(g,key)
    assert(g.summit==scene and #calls==0 and not done)
  end
  local function advance(frame)
    local before=g.time
    g.time=scene.started+frame/30
    Scenes.update(g,g.time-before,false)
  end
  advance(15)
  assert(select(2,Scenes.brightness(g))==0.5)
  advance(30)
  local first=render("summit-opening")
  assert(first~=black and select(2,Scenes.brightness(g))==0)
  advance(99.5)
  assert(#calls==0)
  advance(100)
  assert(#calls==1 and calls[1][1]==2044 and calls[1][2]==2^(-1000/768) and calls[1][3]==20/127)
  advance(250)
  local middle,lower=render("summit-pan")
  assert(middle~=first and middle~=black and lower==black)
  advance(329.5)
  assert(#calls==1)
  advance(330)
  assert(#calls==2 and calls[2][1]==2045 and calls[2][2]==2^(-500/768) and calls[2][3]==1)
  advance(430)
  local last=render("summit-close")
  assert(last~=middle and last~=black)
  advance(490)
  local dim=render("summit-fade")
  assert(dim~=last and dim~=black)
  advance(548.5)
  assert(#calls==2)
  advance(549)
  assert(#calls==3 and calls[3][1]==-2044)
  advance(551.5)
  assert(not done and render()==black)
  advance(552)
  assert(done and not reason and coroutine.status(script)=="dead" and #calls==3)
  assert(not scene.objects and not scene.shader and not scene.camera)
  Summit.release(g)
  clean()

  -- Lose camera data between draws. The script must receive failure
  -- on update, after the graphics stack and active voices are released.
  scene=start()
  advance(331)
  assert(#calls==5)
  scene.camera=nil
  local depth=lg.getStackDepth()
  View.draw(g)
  assert(scene.error and lg.getStackDepth()==depth and not reason)
  advance(331.5)
  assert(not done and reason==scene.error and coroutine.status(script)=="dead")
  assert(calls[6][1]==-2044 and calls[7][1]==-2045 and not scene.shader and not scene.objects)
  clean()
  g.canvas:release()
  g.bottom:release()
  g.depth:release()
end

function love.load()
  local ok,err=xpcall(verify,debug.traceback)
  love.graphics.setCanvas()
  print(ok and "Black summit playback passed" or err)
  love.event.quit(ok and 0 or 1)
end
