-- Run from project root with BLACK_ROM set and an isolated LÖVE identity.
local function verify()
  local file = assert(io.open(assert(os.getenv("BLACK_ROM")), "rb"))
  local cart = require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()
  local field = require("src.core.game5.Field").new(cart)
  local color = love.graphics.newCanvas(256,192)
  local depth = love.graphics.newCanvas(256,192,{format="depth24",readable=false})
  local function render(map,x,y,season,progress)
    local p={map=map,x=x,y=y,vars={[0x4082]=progress},stage=map=="bedroom" and 0 or 5,dir="down",season=season or 1}
    love.graphics.setCanvas({color,depthstencil=depth})
    love.graphics.clear(0,0,0,1,0,1)
    field:draw(p,0)
    love.graphics.setCanvas()
    local data = color:newImageData()
    local low,high = 3,0
    for v=0,191,4 do
      for u=0,255,4 do
        local r,g,b=data:getPixel(u,v)
        low,high=math.min(low,r+g+b),math.max(high,r+g+b)
      end
    end
    assert(high-low>0.5,"Blank scene in "..map)
    local result = love.data.hash("sha256",data:getString())
    data:release()
    return result
  end
  assert(render("bedroom",5,6)~=render("home",3,2))
  assert(render("town",782,749,1)~=render("town",782,749,4))
  -- Prop 54 on the western edge of both blocks uses an upright billboard.
  field.zoom=0.65
  assert(render("town",777,742)~=render("route",786,716))
  field.zoom=1
  assert(render("route",790,672)~=render("zone:397",790,671))
  assert(render("zone:397",796,658)~=render("zone:398",7,18))
  assert(render("zone:394",6,9)~=render("zone:395",7,2))
  assert(render("zone:399",7,9)~=render("zone:400",7,2))
  assert(render("zone:7",12,36,1,1)~=render("zone:7",12,36,1,2),"gym curtain opens")
  assert(not field.lastError,field.lastError)
  assert(not package.loaded["src.core.game5.native.Client"])
end

function love.load()
  local ok,err = xpcall(verify,debug.traceback)
  love.graphics.setCanvas()
  print(ok and "Black field scenes passed" or err)
  love.event.quit(ok and 0 or 1)
end
