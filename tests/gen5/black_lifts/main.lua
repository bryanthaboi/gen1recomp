-- Prepared draw fixtures only. The identical x,y must render different
-- platforms before, during and after a ride. Never load a save file.
local function verify()
  local file=assert(io.open(assert(os.getenv("BLACK_ROM")),"rb"))
  local field=require("src.core.game5.Field").new(require("src.import.gen5.Cart").open(file:read("*a")))
  file:close()
  local color=love.graphics.newCanvas(256,192)
  local depth=love.graphics.newCanvas(256,192,{format="depth24",readable=false})
  local p={map="zone:98",x=7,y=4,season=1,dir="up",stage=5,vars={},flags={[11]=true,[13]=true,[14]=true}}
  local function render(label,level,index,dest,t)
    p.liftHeight=level
    field.liftMotion=index and {index=index,from=level,to=dest,start=0,duration=1}
    local function draw(hidden)
      field.hideActors=hidden
      love.graphics.setCanvas({color,depthstencil=depth})
      love.graphics.clear(0,0,0,1,0,1)
      field:draw(p,t or 0)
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
  render("lobby")
  p.map,p.x,p.y="zone:97",20,25
  local top=render("upper",800)
  local mid=render("moving",800,1,640,0.5)
  p.flags[10]=true
  local lower=render("lower",640)
  assert(top~=mid and mid~=lower and top~=lower)
  p.x,p.y=15,21
  render("shaft",800,6,-944,0.83)
  p.flags[15]=true
  render("bottom",-944)
  p.y=7
  render("leader",-944)
  assert(not field.lastError,field.lastError)
end

function love.load()
  local ok,err=xpcall(verify,debug.traceback)
  love.graphics.setCanvas()
  print(ok and "Black lift scenes passed" or err)
  love.event.quit(ok and 0 or 1)
end
