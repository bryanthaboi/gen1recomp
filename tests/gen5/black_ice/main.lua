-- Prepared ice floor, switch and crossing views. No save or script.
local function verify()
  local file=assert(io.open(assert(os.getenv("BLACK_ROM")),"rb"))
  local field=require("src.core.game5.Field").new(require("src.import.gen5.Cart").open(file:read("*a")))
  file:close()
  local color=love.graphics.newCanvas(256,192)
  local depth=love.graphics.newCanvas(256,192,{format="depth24",readable=false})
  local p={map="zone:114",season=1,dir="up",stage=5,vars={},flags={}}
  local ice=require("src.core.game5.field.IceGym")
  assert(ice.available(field))
  local function render(label,x,y,index,clip,t,motion)
    p.x,p.y=x,y
    field.iceTurn=clip and {index=index,clip=clip,started=0}
    local function draw(hidden)
      field.hideActors=hidden
      love.graphics.setCanvas({color,depthstencil=depth})
      love.graphics.clear(0,0,0,1,0,1)
      field:draw(p,t or 0,0,0,nil,motion)
      love.graphics.setCanvas()
      return color:newImageData()
    end
    local land,frame=draw(true),draw(false)
    local pixels=0
    for y=65,99 do for x=115,141 do
      local r,g,b=land:getPixel(x,y)
      local a,c,d=frame:getPixel(x,y)
      if math.abs(r-a)+math.abs(g-c)+math.abs(b-d)>0.05 then pixels=pixels+1 end
    end end
    if os.getenv("BLACK_FRAMES") then
      local out=assert(io.open(os.getenv("BLACK_FRAMES").."/"..label..".png","wb"))
      out:write(frame:encode("png"):getString())
      out:close()
    end
    local hash=love.data.hash("sha256",land:getString())
    print(label,pixels)
    land:release()
    frame:release()
    assert(pixels>=35,"player occluded on "..label)
    return hash
  end
  local before=render("ramp",18,57)
  local during=render("turn",18,57,0,5,1)
  p.vars[0x4001]=1
  local after=render("rotated",18,57)
  assert(before~=during and during~=after and before~=after)
  local up=render("switch",59,42)
  local down=render("pressed",59,42,1,8,0.3)
  assert(up~=down)
  render("middle",55,46)
  render("top",17,36)
  render("leader",17,15)
  p.x,p.y=29,48
  local _,_,_,_,_,_,motion=ice.step(field,p,"right",30,48)
  motion.elapsed=motion.duration/2
  render("crossing",29,48,nil,nil,0,motion)
  assert(not field.lastError,field.lastError)
end

function love.load()
  local ok,err=xpcall(verify,debug.traceback)
  love.graphics.setCanvas()
  print(ok and "Black ice scenes passed" or err)
  love.event.quit(ok and 0 or 1)
end
