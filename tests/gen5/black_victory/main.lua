-- Prepared gate playback, cliff motion and large-room views.
local function verify()
  local file=assert(io.open(assert(os.getenv("BLACK_ROM")),"rb"))
  local cart=require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()
  local field=require("src.core.game5.Field").new(cart)
  local color=love.graphics.newCanvas(256,192)
  local depth=love.graphics.newCanvas(256,192,{format="depth24",readable=false})
  local occluded={}
  local function render(map,rail,x,y,label,time,flags,dir)
    local p={map="zone:"..map,rail=rail,x=x,y=y,stage=5,dir="up",season=1,
      flags=flags or {},vars={}}
    local motion
    if dir then
      local _,_,_,_,_,_,m=field:step(p,dir)
      motion=assert(m)
      motion.elapsed=motion.duration/2
    end
    local function draw(hide)
      field.hideActors=hide
      love.graphics.setCanvas({color,depthstencil=depth})
      love.graphics.clear(0,0,0,1,0,1)
      field:draw(p,time or 0,0,0,nil,motion)
      love.graphics.setCanvas()
      return color:newImageData()
    end
    local land=draw(true)
    local frame=draw(false)
    local lo,hi,pixels=3,0,0
    for v=0,191,4 do for u=0,255,4 do
      local r,g,b=land:getPixel(u,v)
      lo,hi=math.min(lo,r+g+b),math.max(hi,r+g+b)
    end end
    for v=61,103 do for u=112,144 do
      local r,g,b=land:getPixel(u,v)
      local a,c,d=frame:getPixel(u,v)
      if math.abs(r-a)+math.abs(g-c)+math.abs(b-d)>0.05 then pixels=pixels+1 end
    end end
    if os.getenv("BLACK_FRAMES") then
      local out=assert(io.open(os.getenv("BLACK_FRAMES").."/"..label..".png","wb"))
      out:write(frame:encode("png"):getString())
      out:close()
    end
    local hash=love.data.hash("sha256",land:getString())
    land:release()
    frame:release()
    print(label,lo,hi,pixels)
    assert(hi-lo>0.45,"blank landscape "..label)
    if pixels<35 then occluded[#occluded+1]=label end
    return hash
  end
  render(136,nil,32,55,"south")
  render(136,nil,19,49,"west")
  render(214,21,5,2,"cliff")
  render(214,21,5,2,"slide",0,nil,"down")
  render(214,1,0,0,"jump",0,nil,"left")
  render(223,nil,5,8,"ledge")
  local closed=render(356,nil,15,9,"closed")
  local flags={[136]=true}
  field.scriptProp={map="zone:356",id=162,frames=54,started=0}
  local active=render(356,nil,15,9,"active",1,flags)
  field.scriptProp=nil
  local open=render(356,nil,15,9,"open",2,flags)
  assert(closed~=active and active~=open and closed~=open,"gate did not move")
  assert(not field.lastError,field.lastError)
  assert(#occluded==0,"player occluded "..table.concat(occluded,", "))
end

function love.load()
  local ok,err=xpcall(verify,debug.traceback)
  love.graphics.setCanvas()
  print(ok and "Black Victory Road scenes passed" or err)
  love.event.quit(ok and 0 or 1)
end
