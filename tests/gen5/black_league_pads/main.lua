-- Isolated model states. The field controller owns when each prop plays.
local function verify()
  local file=assert(io.open(assert(os.getenv("BLACK_ROM")),"rb"))
  local cart=require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()
  local field=require("src.core.game5.Field").new(cart)
  local League=require("src.core.game5.field.League")
  local Route=require("src.core.game5.field.Route")
  local lg=love.graphics
  local canvas=lg.newCanvas(256,192)
  local depth=lg.newCanvas(256,192,{format="depth24",readable=false})
  local p={map="zone:137",stage=5,flags={},vars={},dir="up",x=31,y=52}
  local g={field=field,player=p,time=0,mode="field"}
  local function render(time,label)
    lg.setCanvas({canvas,depthstencil=depth})
    lg.clear(0,0,0,1,0,1)
    field:draw(p,time)
    lg.setCanvas()
    local image=canvas:newImageData()
    if os.getenv("BLACK_FRAMES") and label then
      local out=assert(io.open(os.getenv("BLACK_FRAMES").."/"..label..".png","wb"))
      out:write(image:encode("png"):getString())
      out:close()
    end
    local hash=love.data.hash("sha256",image:getString())
    image:release()
    return hash
  end
  local function prop(id)
    for _,block in pairs(field.scene.blocks) do
      for _,entry in ipairs(block) do if entry.scripted==id then return entry.parts end end
    end
    error("missing prop "..id)
  end
  field.scriptProp={map=p.map,id=294,visible=false}
  local open=render(0,"open")
  field.scriptProp.visible=true
  field.scriptProp.started=0
  local middle=render(6/30,"closing")
  assert(prop(294).frame==6)
  field.scriptProp=nil
  local closed=render(6/30,"closed")
  assert(prop(294).frame==12 and middle~=closed and open~=closed)
  for i,spec in ipairs(League.rooms) do
    p.map=spec.map
    local pad=spec.returnPad
    p.x,p.y=pad.x,pad.y+1
    local x,y=Route.project(g,pad.x,pad.y,0)
    local gx,gy=Route.unproject(g,x,y)
    assert(math.abs(gx-pad.x)+math.abs(gy-pad.y)<0.001)
    local idle=render(0,"room-"..i)
    local parts=prop(114)
    assert(parts.anim.frames==21 and parts.frame==0)
    field.scriptProp={map=p.map,id=114,started=0}
    local active=render(6/30,"active-"..i)
    assert(parts.frame==6 and parts[3].scroll[2]~=0 and active~=idle)
    render(21/30)
    assert(parts.frame==0)
    field.scriptProp=nil
    p.x,p.y=spec.afterX,spec.afterY
    render(0,"land-"..i)
  end
  canvas:release()
  depth:release()
end
function love.load()
  local ok,err=xpcall(verify,debug.traceback)
  love.graphics.setCanvas()
  print(ok and "Black League door and pads passed" or err)
  love.event.quit(ok and 0 or 1)
end
