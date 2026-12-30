-- Isolated, muted LÖVE draw check for the forest, bridge and city meshes.
local function verify()
  local file=assert(io.open(assert(os.getenv("BLACK_ROM")),"rb"))
  local cart=require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()
  local field=require("src.core.game5.Field").new(cart)
  local color=love.graphics.newCanvas(256,192)
  local depth=love.graphics.newCanvas(256,192,{format="depth24",readable=false})
  local occluded={}
  local function render(map,rail,x,y,upper,label)
    local p={map="zone:"..map,rail=rail,x=x,y=y,upper=upper,stage=5,dir="up",season=1}
    local function draw(hide)
      field.hideActors=hide
      love.graphics.setCanvas({color,depthstencil=depth})
      love.graphics.clear(0,0,0,1,0,1)
      field:draw(p,0)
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
  if not os.getenv("BLACK_PLAZA_ONLY") then
    assert(render(155,nil,25,48,true,"log")~=render(155,nil,25,48,nil,"below"))
    assert(render(249,13,1,0,nil,"bridge")~=render(249,6,12,0,nil,"curve"))
    assert(render(249,19,15,0,nil,"middle")~=render(249,12,3,0,nil,"exit"))
    assert(render(28,1,3,1,nil,"city")~=render(28,3,14,0,nil,"street"))
  end
  assert(render(30,1,4,1,nil,"west")~=render(30,7,4,0,nil,"east"))
  assert(render(30,11,1,1,nil,"seam")~=render(30,nil,3,18,nil,"plaza"))
  assert(render(30,nil,14,18,nil,"fountain")~=render(30,nil,16,1,nil,"north"))
  assert(not field.lastError,field.lastError)
  assert(#occluded==0,"player occluded "..table.concat(occluded,", "))
end

function love.load()
  local ok,err=xpcall(verify,debug.traceback)
  love.graphics.setCanvas()
  print(ok and "Black rail scenes passed" or err)
  love.event.quit(ok and 0 or 1)
end
