-- Prepared Dragon Gym views using the normal field renderer.
local function verify()
  local file=assert(io.open(assert(os.getenv("BLACK_ROM")),"rb"))
  local cart=require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()
  local field=require("src.core.game5.Field").new(cart)
  local color=love.graphics.newCanvas(256,192)
  local depth=love.graphics.newCanvas(256,192,{format="depth24",readable=false})
  local occluded={}
  local function render(label,x,y,upper,rail,time)
    local p={map="zone:121",rail=rail,x=x,y=y,upper=upper,stage=5,dir="up",season=1,
      flags={},vars={[0x4020]=180}}
    assert(field:tile(p,x,y)=="floor",label)
    local function draw(hide)
      field.hideActors=hide
      love.graphics.setCanvas({color,depthstencil=depth})
      love.graphics.clear(0,0,0,1,0,1)
      field:draw(p,time or 0)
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
  render("entry",26,48)
  assert(not field.scene.dragonMeshes[10],"upper head should be hidden at entry")
  render("grid",13,29)
  render("lower",1,0,nil,26)
  render("upper",2,0,nil,43)
  assert(field.scene.dragonMeshes[10],"missing upper head")
  render("trainer",40,41,true)
  render("stairs",27,4)
  assert(field.scene.sprites[160],"leader model")
  render("pad",21,27,true)
  field.dragonMotion={fromX=21,toX=22,y=27,dir="right",start=0,duration=8/60}
  render("hop",21,27,true,nil,1/60)
  field.dragonMotion=nil
  render("landing",22,27,true)
  render("slope",20,27,true)
  assert(not field.lastError,field.lastError)
  assert(#occluded==0,"player occluded "..table.concat(occluded,", "))
end

function love.load()
  local ok,err=xpcall(verify,debug.traceback)
  love.graphics.setCanvas()
  print(ok and "Black dragon scenes passed" or err)
  love.event.quit(ok and 0 or 1)
end
