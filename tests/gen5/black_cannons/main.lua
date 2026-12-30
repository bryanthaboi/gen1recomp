-- Prepared shots only. Draw the same view with and without sprites to
-- check that the camera follows the flight and leaves the player visible.
local function verify()
  local file=assert(io.open(assert(os.getenv("BLACK_ROM")),"rb"))
  local field=require("src.core.game5.Field").new(require("src.import.gen5.Cart").open(file:read("*a")))
  file:close()
  local color=love.graphics.newCanvas(256,192)
  local depth=love.graphics.newCanvas(256,192,{format="depth24",readable=false})
  local p={map="zone:108",season=1,dir="up",stage=5,vars={},flags={}}
  local function render(label,x,y,id,t)
    p.x,p.y=x,y
    local shot=id and require("src.core.game5.field.Cannons").launches[id-8]
    field.cannonFlight=id and {id=id,cannon=shot.cannon,started=0,phase="flight"}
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
  local before=render("entry",15,30)
  local during=render("launch",15,30,9,90/60)
  local after=render("landing",15,19)
  assert(before~=during and during~=after and before~=after)
  render("turn",10,27,14,60/60)
  render("side",8,19,11,60/60)
  render("left",5,6)
  render("long",26,36,20,110/60)
  render("leader",15,6)
  render("return",15,1,22,101/60)
  assert(not field.lastError,field.lastError)
end

function love.load()
  local ok,err=xpcall(verify,debug.traceback)
  love.graphics.setCanvas()
  print(ok and "Black cannon scenes passed" or err)
  love.event.quit(ok and 0 or 1)
end
