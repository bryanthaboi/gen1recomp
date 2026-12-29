-- The C-Gear on the lower screen in the field, overlay 29.
local Art=require("src.core.game4.UiArt")
local Binary=require("src.import.gen5.Binary")
local Animation=require("src.import.gen5.Animation")
local Clock=require("src.core.game5.Clock")
local Gear={}
Gear.__index=Gear
local art="a/0/3/0"
local floor=math.floor
local sheets={boy={14,15,16,17,18,palette=13,objects=19,dark={1,2,1}},girl={7,8,9,10,11,palette=6,objects=12,dark={3,1,1}}}

-- 0x021f323c: the palette of a part by its distance to the middle.
local ramps={[0]={6,5,4,3,2},{5,4,3,2,1},{5,4,3,2,1},{5,4,3,2,1},{5,4,3,2,1}}
-- 0x021f3354: the first tile of an empty part, IR, wireless and online.
local tiles={[0]=24,12,16,20,24}
-- 0x021f31a8: the color of each kind that its light changes.
local glow={15,7,11}
-- 0x021f3255
local wave={0,4,8,10,14,18,20,22,24,26,28,30,31,31,31,31,31,30,28,26,24,22,20,18,14,10,8,4,0}
-- 0x021f3522: sequence and position of the clock, the logo and the buttons.
local clock={{1,32},{2,38},{3,42},{4,47},{5,53},{6,178},{17,128}}
local buttons={{14,174},{37,198},{38,222}}

function Gear.new(cart)
  return setmetatable({cart=cart,looks={}},Gear)
end

function Gear.on(p) return p.cgearActive~=false end

-- Members 25 to 34 are the ten arrangements a C-Gear can come with.
function Gear:panel(p)
  local id=25+(p.trainerId or 0)%10
  self.panels=self.panels or {}
  self.panels[id]=self.panels[id] or self.cart:member(art,id)
  return self.panels[id]
end

function Gear.place(col,row) return 32*col-16,(col%2==0 and 48 or 32)+32*row end

local function color(palette,row,index)
  local v=palette.u16(0x28+2*(16*row+index))
  return v%32,floor(v/32)%32,floor(v/1024)%32
end

local function look(self,p)
  local sheet=sheets[p.gender] or sheets.boy
  local shape=(p.cgearShape or 0)%5+1
  local key=p.gender..shape
  if self.looks[key] then return self.looks[key] end
  local cart,id=self.cart,sheet[shape]
  local out={sheet=sheet,parts={},lights={},base=Binary.reader(cart:member(art,sheet.palette)),
    back=Art.screen(cart,art,id,2,sheet.palette,{opaque=true}),top=Art.screen(cart,art,id,1,sheet.palette)}
  local target=Binary.reader(cart:member(art,23))
  for kind=0,4 do
    out.parts[kind]={}
    for row=1,6 do
      local part={}
      for i=0,3 do
        part[i]=Art.tiles(cart,art,id,sheet.palette,4,1,{palette=row,first=tiles[kind]+32*i})
      end
      for light=1,3 do
        part[-light]={}
        for i=0,3 do
          part[-light][i]=Art.tiles(cart,art,id,sheet.palette,4,1,
            {palette=row,first=tiles[kind]+32*i,mask=16*row+glow[light]})
        end
      end
      out.parts[kind][row]=part
    end
  end
  for light=1,3 do
    out.lights[light]={}
    for row=1,5 do
      out.lights[light][row]={{color(out.base,row,glow[light])},{color(target,5+light,10+row)}}
    end
  end
  self.looks={[key]=out}
  return out
end

-- Offline each kind glows for 100 of 160 ticks, 12 ticks apart.
local function amount(light,tick)
  local at=(tick+12*(3-light))%160-12
  return at>=0 and at<=100 and wave[floor(at*28/100)+1] or 0
end

function Gear:sprite(sequence,x,y,frame,sheet)
  self.tracks=self.tracks or assert(Animation.nanr(self.cart:member(art,20)))
  local cell=self.tracks.animations[sequence+1].frames[(frame or 0)+1].index
  self.cells=self.cells or {}
  local key=sheet.objects..":"..cell
  self.cells[key]=self.cells[key] or Art.cell(self.cart,art,22,21,cell,sheet.objects)
  self.cells[key](x,y)
end

function Gear:draw(p,time)
  local g=love.graphics
  local own=look(self,p)
  local on,panel=Gear.on(p),self:panel(p)
  local tick=floor(time*30)
  local dark=own.sheet.dark
  g.setColor(1,1,1)
  g.draw(own.back)
  local marks={}
  for col=0,8 do
    for row=0,col%2==0 and 2 or 3 do
      local v=panel:byte(4*col+row+1)
      local kind,chosen=v%16,v>=128
      kind=tiles[kind] and kind or 4
      local state=chosen and 4 or math.min(col,8-col)
      local bank=ramps[kind][state+1]
      local x,y=Gear.place(col,row)
      local part=own.parts[kind][bank]
      if chosen and kind>0 and kind<4 then marks[kind]={x+16,y+15} end
      g.setColor(1,1,1)
      for i=0,3 do g.draw(part[i],x,y+8*i) end
      for light=1,3 do
        local ends=own.lights[light][bank]
        local by=on and amount(light,tick) or 0
        if ends and by>0 then
          local a,z=ends[1],ends[2]
          g.setColor((a[1]+(z[1]-a[1])*by/31)/31,(a[2]+(z[2]-a[2])*by/31)/31,(a[3]+(z[3]-a[3])*by/31)/31)
          for i=0,3 do g.draw(part[-light][i],x,y+8*i) end
        end
      end
    end
  end
  if not on then
    g.setColor(dark[1]/31,dark[2]/31,dark[3]/31,0.5)
    g.rectangle("fill",0,32,256,128)
  end
  g.setColor(9/16,9/16,9/16)
  local mode,alpha=g.getBlendMode()
  g.setBlendMode("add")
  g.draw(own.top)
  g.setBlendMode(mode,alpha)
  g.setColor(1,1,1)
  local t=Clock.date(p)
  local frames={floor(t.hour/10),t.hour%10,t.sec%2,floor(t.min/10),t.min%10,0,0}
  for i,row in ipairs(clock) do
    if i~=1 or frames[1]>0 then self:sprite(row[1],row[2],22,frames[i],own.sheet) end
  end
  for i,row in ipairs(buttons) do
    if on or i==3 then self:sprite(row[1],row[2],170,i==1 and 1 or 0,own.sheet) end
  end
  for kind=1,3 do
    if on and marks[kind] then self:sprite(7+kind,marks[kind][1],marks[kind][2],0,own.sheet) end
  end
end

-- 0x021f3272: the logo changes the shape and the last button is the power.
function Gear.tap(g,x,y)
  local p=g.player
  if y>=14 and y<30 and x>=96 and x<160 then
    p.cgearShape=((p.cgearShape or 0)+1)%5
    if g.audio then g.audio:effect(0x628) end
    return true
  elseif y>=162 and y<178 and x>=214 and x<230 then
    if g.audio then g.audio:effect(0x628) end
    g:event(function()
      if g:ask(g.battle:msg(22,Gear.on(p) and 2 or 0)) then p.cgearActive=not Gear.on(p) end
    end)
    return true
  end
  return false
end

return Gear
