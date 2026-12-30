-- Prepared IRBO scene. Compare identical field frames with and without
-- the manager so that unrelated NPCs cannot satisfy the visibility check.
local function verify()
  local file=assert(io.open(assert(os.getenv("BLACK_ROM")),"rb"))
  local cart=require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()
  local field=require("src.core.game5.Field").new(cart)
  local crowd=require("src.core.game5.field.StreetCrowd")
  local clock=require("src.core.game5.Clock")
  local date=clock.date
  local lg=love.graphics
  local canvas=lg.newCanvas(256,192)
  local depth=lg.newCanvas(256,192,{format="depth24",readable=false})
  local p={map="zone:32",x=15,y=35,stage=5,season=1,dir="up"}
  local g={field=field,player=p}
  local s={slots={},id=32,seed=123}
  for i=1,32 do s.slots[i]={} end
  clock.date=function() return {month=1,hour=8} end
  assert(crowd.init(field,s,p))
  field.activeStreet,field.streetManagers=32,{s}
  local function render(show,label)
    field.street=show and s or nil
    lg.setCanvas({canvas,depthstencil=depth})
    lg.clear(0,0,0,1,0,1)
    field:draw(p,s.elapsed)
    lg.setCanvas()
    local data=canvas:newImageData()
    if os.getenv("BLACK_FRAMES") and label then
      local out=assert(io.open(os.getenv("BLACK_FRAMES").."/"..label..".png","wb"))
      out:write(data:encode("png"):getString())
      out:close()
    end
    return data:getString()
  end
  local function changed(a,b)
    local pixels=0
    for i=1,#a,4 do
      if a:sub(i,i+2)~=b:sub(i,i+2) then pixels=pixels+1 end
    end
    return pixels
  end
  local empty=render(false)
  local arrival=render(true,"arrival")
  assert(changed(empty,arrival)>100,"missing street sprites")
  crowd.update(g,s,3/60)
  assert(changed(arrival,render(true,"moving"))>60,"stationary sprites")
  crowd.update(g,s,s.delay/60)
  assert(s.message)
  local spoken=render(true,"ambient")
  s.message=nil
  assert(changed(spoken,render(true))>100,"missing ambient message")
  crowd.release(field,s)
  assert(render(true)==render(false),"stale crowd after teardown")
  clock.date=date
  assert(not field.lastError,field.lastError)
end

function love.load()
  local ok,err=xpcall(verify,debug.traceback)
  love.graphics.setCanvas()
  print(ok and "Black street crowd scenes passed" or err)
  love.event.quit(ok and 0 or 1)
end
