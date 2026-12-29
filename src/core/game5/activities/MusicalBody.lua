-- A performer's sprite with worn Props, from a/0/5/2 and a/0/4/5.
-- Overlay 112 +0x2cf8 loads the attachments, +0x3b44 turns the sprite
-- around marker 5 and +0x3c6c hangs each Prop on its own marker.
local Animation=require("src.import.gen5.Animation")
local Art=require("src.core.game5.battle.Art")
local Binary=require("src.import.gen5.Binary")
local Nitro=require("src.core.game4.Nitro")
local bit=require("bit")
local Body={}
Body.__index=Body
local missing="Missing or damaged Musical data. Please re-import Black."

function Body.new(cart)
  return setmetatable({cart=cart,art=Art.new(cart,"a/0/5/2"),marks={},props={},
    rows=Binary.reader(cart:member("a/0/4/5",101))},Body)
end

-- Each 56-byte part belongs to one cell and lists up to eight of the
-- 20-byte rows that follow all parts.
local function rows(cart,block,back)
  local r=Binary.reader(cart:member("a/0/5/2",block*20+(back and 17 or 8)))
  local count,parts=r.u32(0),{}
  local first=4+56*count
  assert(first<=r.size and (r.size-first)%20==0,missing)
  for part=0,count-1 do
    parts[part]={}
    for i=0,7 do
      local row=r.u8(4+56*part+48+i)
      if row==255 then break end
      local at=first+20*row
      parts[part][i+1]={marker=r.u32(at+4),x=r.s32(at+8),y=r.s32(at+12),angle=r.s32(at+16)*math.pi/16}
    end
  end
  return parts
end

local function place(frame,x,y,angle)
  local turn=(frame.rotation or 0)*math.pi/32768
  x,y=x*(frame.scale_x or 4096)/4096,y*(frame.scale_y or 4096)/4096
  local c,s=math.cos(turn),math.sin(turn)
  return x*c-y*s+(frame.translate_x or 0),x*s+y*c+(frame.translate_y or 0),angle+turn
end

-- Markers of the frame drawn at this time, relative to the feet.
function Body:markers(id,time,back)
  local block=Art.spriteIndex(self.cart,id,nil,self.art.formInfo)
  local key=block..(back and "b" or "f")
  local parts=self.marks[key]
  if not parts then
    parts=rows(self.cart,block,back)
    self.marks[key]=parts
  end
  local sprite=self.art:actor(id,back).sprite
  local _,_,frame,age=self.art:pose(id,time,back)
  local out={}
  for _,node in ipairs(sprite.nmcr.maps[frame.map_index+1].records) do
    local pose=assert(Animation.frame(sprite.nanr,node.animation_index,age))
    for _,row in ipairs(parts[pose.cell_id] or {}) do
      local x,y,angle=place(pose,row.x,row.y,row.angle)
      x,y,angle=place(frame,x+node.x,y+node.y,angle)
      out[row.marker]={x=x,y=y,angle=angle}
    end
  end
  return out
end

local function prop(self,id)
  local item=self.props[id]
  if not item then
    local set=Nitro.textures(self.cart:member("a/0/4/5",id))
    local tex=set.textureByIndex[0]
    local palette=set.paletteByIndex[0]
    local data=love.image.newImageData(tex.width,tex.height,"rgba8",Nitro.pixels(set,tex,palette))
    local mask,at=self.rows.u16(12*id+6),12*id
    local function offset(i)
      local n=self.rows.u8(at+i)
      return n>127 and n-256 or n
    end
    item={image=love.graphics.newImage(data),x=tex.width/2+offset(4),y=tex.height/2+offset(5),w=tex.width,h=tex.height,
      behind=bit.band(mask,0x80)~=0,mirrored=bit.band(mask,0x200)~=0}
    item.image:setFilter("nearest","nearest")
    data:release()
    self.props[id]=item
  end
  return item
end

local swapped={[0]=1,[1]=0,[7]=8,[8]=7}

-- Where a slot's marker is on screen, relative to the performer's feet.
function Body:hold(id,time,back,angle,flip,slot)
  local marks=self:markers(id,time,back)
  local feet,center=assert(marks[4],missing),assert(marks[5],missing)
  local mark=marks[7+(flip and swapped[slot] or slot)]
  if not mark then return end
  local x,y=(mark.x-feet.x)*(flip and -1 or 1),mark.y-center.y
  local c,s=math.cos(angle),math.sin(angle)
  return x*c-y*s,x*s+y*c+center.y-feet.y
end

-- One Prop on its own, once it has left the hand.
function Body:loose(id,x,y,angle,sx,sy)
  local item=prop(self,id)
  love.graphics.draw(item.image,x,y,angle,sx,sy,item.x,item.y)
end

-- How far a Prop's middle is from the point where it hangs.
function Body:offset(id)
  local item=prop(self,id)
  return item.x-item.w/2,item.y-item.h/2
end

function Body:case(id,x,y,scale,angle)
  local item=prop(self,id)
  love.graphics.draw(item.image,math.floor(x),math.floor(y),angle or 0,scale,scale,item.w/2,item.h/2)
end

-- worn holds Props by slot 0..8. Kinds 2 and 3 leave the hand once used.
-- moves holds the running effect of a used Prop.
function Body:draw(id,time,back,angle,flip,worn,moves,shut)
  local lg,marks=love.graphics,self:markers(id,time,back)
  local feet,center=assert(marks[4],missing),assert(marks[5],missing)
  lg.push()
  lg.translate(0,center.y-feet.y)
  lg.rotate(angle)
  lg.scale(flip and -1 or 1,1)
  lg.translate(-feet.x,-center.y)
  local function wear(first,last,behind)
    for slot=first,last do
      local own=worn and worn[slot]
      local mark=own and not (own.spent and (own.kind==2 or own.kind==3)) and marks[7+(flip and swapped[slot] or slot)]
      if mark then
        local item=prop(self,own.id)
        if item.behind==behind then
          local move=moves and moves[slot]
          lg.draw(item.image,mark.x,mark.y,mark.angle+(own.tip or 0)+(move and move.angle or 0),
            (flip and not item.mirrored and -1 or 1)*(move and move.sx or 1),move and move.sy or 1,item.x,item.y)
        end
      end
    end
  end
  wear(0,8,true)
  self.art:sprite(id,0,0,1,time,back,true,nil,nil,shut,"musical")
  wear(0,6,false)
  wear(7,8,false)
  lg.pop()
end

function Body:release()
  for _,item in pairs(self.props) do item.image:release() end
  for _,actor in pairs(self.art.atlases) do
    for _,map in pairs(actor.maps) do map.image:release() end
  end
  self.props,self.art.atlases={},{}
end

return Body
