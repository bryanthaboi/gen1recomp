-- Prepared winter terrain and tap checks using the current seasonal matrix.
local function verify()
  local file=assert(io.open(assert(os.getenv("BLACK_ROM")),"rb"))
  local cart=require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()
  local field=require("src.core.game5.Field").new(cart)
  local color=love.graphics.newCanvas(256,192)
  local depth=love.graphics.newCanvas(256,192,{format="depth24",readable=false})
  local occluded={}
  local Route=require("src.core.game5.field.Route")
  local function render(map,x,y,label,block,tx,ty)
    local p={map="zone:"..map,x=x,y=y,stage=5,dir="up",season=4,flags={},vars={}}
    local g={field=field,player=p,mode="field",time=0}
    assert(field:gridCell(p,x,y)==block)
    assert(field:tile(p,x,y)=="floor",label)
    local sx,sy=Route.project(g,tx,ty)
    local target=assert(Route.pick(g,sx,sy))
    local route=Route.plan(g,target)
    assert(target.x==tx and target.y==ty and not route.short,label.." winter touch")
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
    assert(field.scene.blocks[(field:zone(p.map).area+3).."/"..block])
    land:release()
    frame:release()
    print(label,lo,hi,pixels)
    assert(hi-lo>0.45,"blank landscape "..label)
    if pixels<35 then occluded[#occluded+1]=label end

  end
  render(199,14,47,"mountain",398,14,44)
  render(199,9,24,"west",396,11,24)
  render(113,184,196,"north",194,181,196)
  assert(not field.lastError,field.lastError)
  assert(#occluded==0,"player occluded "..table.concat(occluded,", "))
end

function love.load()
  local ok,err=xpcall(verify,debug.traceback)
  love.graphics.setCanvas()
  print(ok and "Black winter scenes passed" or err)
  love.event.quit(ok and 0 or 1)
end
