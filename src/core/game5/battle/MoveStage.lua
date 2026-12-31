-- What a move script puts on the screen besides the battlers: its picture
-- behind the field and its particles.
local Binary=require("src.import.gen5.Binary")
local Camera=require("src.core.game5.battle.Camera")
local Graphics=require("src.import.gen5.Graphics")
local Motion=require("src.core.game5.battle.Motion")
local MoveScript=require("src.core.game5.battle.MoveScript")
local Particles=require("src.core.game4.battle.Particles")
local Spl=require("src.core.game4.battle.anim.Spl")
local Stage={}
Stage.__index=Stage
local floor=math.floor
local ROW=Spl.FIELDS

function Stage.new(cart) return setmetatable({cart=cart,pictures={},sets={}},Stage) end

-- Three members: the screen, its tiles and palettes 8 to 15.
-- Overlay 94 0x021fc398.
local function decode(cart,id)
  local path=MoveScript.pictures
  local sections,r=Binary.sections(cart:member(path,id),"RCSN")
  local at=sections.NRCS.dataOffset
  local w,h=r.u16(at),r.u16(at+2)
  local tiles=Graphics.ncgr(cart:member(path,id+1))
  local colors=Graphics.nclr(cart:member(path,id+2)).colors
  local data=love.image.newImageData(w,h)
  -- Each quarter of 32 by 32 tiles is stored on its own.
  for i=0,w*h/64-1 do
    local entry=r.u16(at+12+i*2)
    local page,cell=floor(i/1024),i%1024
    local x0=(cell%32+page%2*32)*8
    local y0=(floor(cell/32)+floor(page/2)*32)*8
    if w<=256 or h<=256 then x0,y0=i%(w/8)*8,floor(i/(w/8))*8 end
    local tile,flip,flop,palette=entry%1024,floor(entry/1024)%2==1,floor(entry/2048)%2==1,floor(entry/4096)-8
    for y=0,7 do for x=0,7 do
      local c=tiles:getPixel(tile,flip and 7-x or x,flop and 7-y or y)
      local color=c>0 and colors[palette*16+c+1]
      if color then data:setPixel(x0+x,y0+y,color.r/255,color.g/255,color.b/255,1) end
    end end
  end
  local image=love.graphics.newImage(data)
  data:release()
  image:setFilter("nearest","nearest")
  image:setWrap("repeat","repeat")
  return image
end

function Stage:backdrop(script)
  local layer,id=script.layers.picture,script.picture
  local g=love.graphics
  if not (script.layers.field.hidden or id) then return end
  g.setColor(0,0,0)
  g.rectangle("fill",0,0,256,192)
  if id and not layer.hidden then
    self.pictures[id]=self.pictures[id] or decode(self.cart,id)
    local image=self.pictures[id]
    self.window=self.window or g.newQuad(0,0,256,192,512,512)
    self.window:setViewport(floor(script.scroll.x)%512,floor(script.scroll.y)%512,256,192)
    local fade=math.min(1,layer.level/16)
    if fade<1 then
      g.setColor(1,1,1)
      g.draw(image,self.window)
    end
    if fade>0 then
      local c=layer.color
      g.setColor(c%32/31,floor(c/32)%32/31,floor(c/1024)%32/31,fade)
      g.rectangle("fill",0,0,256,192)
    end
  end
  g.setColor(1,1,1)
end

-- Distances of the two sides from the camera. Particles draw behind both,
-- between them or in front.
local function distances(b,camera)
  local function side(team,mon)
    local list=Motion.isMulti(b) and team or {mon}
    local sum=0
    for _,one in ipairs(list) do
      local slot=Motion.slotCamera(b,one,camera)
      sum=sum+(slot and slot.w>0 and Camera.fy/slot.w or 0)
    end
    return sum/#list
  end
  return side(b.enemies,b.foe),side(b.allies,b.hero)
end

function Stage:particles(script,camera,b)
  local foes,allies=distances(b,camera)
  local out={{},{},{}}
  local c=camera
  local eye={x=c.eye.x*4096,y=c.eye.y*4096,z=c.eye.z*4096,tx=c.target.x*4096,ty=c.target.y*4096,tz=c.target.z*4096}
  local none={x=0,y=0,z=0,tx=0,ty=0,tz=-4096}
  for _,system in ipairs(script.systems) do
    if system.flat then system.camera,system.perspective=none,1
    else system.camera,system.perspective,system.focal,system.across=eye,0,Camera.fy,Camera.fx/Camera.fy end
    local list=system:list()
    if list then
      local parts={}
      for i=1,#list,ROW do
        local layer=3
        if not system.flat then
          local away=1800/(901-899*list[i+ROW-1])
          layer=away>foes and 1 or away>allies and foes>allies and 2 or 3
        end
        local part=parts[layer]
        if not part then part={path=list.path,id=list.id} parts[layer]=part out[layer][#out[layer]+1]=part end
        for j=0,ROW-1 do part[#part+1]=list[i+j] end
      end
    end
  end
  return out
end

function Stage:show(parts,layer)
  local g=love.graphics
  self.transform=self.transform or love.math.newTransform()
  for _,list in ipairs(parts[layer]) do
    local set=self.sets[list.id]
    if not set then
      set=Particles.decode(self.cart:member(list.path,list.id))
      self.sets[list.id]=set
    end
    Particles.show(g,set,list,self.transform)
  end
end

return Stage
