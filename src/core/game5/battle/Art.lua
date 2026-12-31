-- Reuse the BW multicell compositor, caching a small atlas per pose map.
-- The NMAR track selects maps and transforms the entire MCSS actor.
local Species = require("src.core.game5.Species")
local DSArt = require("src.mods.DSArt")
local DSRecords = require("src.mods.DSRecords")
local DSSprites = require("src.mods.DSSprites")
local Bw = require("src.import.gen5.BwImport")
local Binary = require("src.import.gen5.Binary")
local Lz = require("src.import.gen5.Lz")
local Graphics = require("src.import.gen5.Graphics")
local Animation = require("src.import.gen5.Animation")
local Cells = require("src.import.gen5.Cells")
local Clock = require("src.core.game5.Clock")
local Lighting = require("src.core.game5.battle.Lighting")
local Art = {}
Art.__index = Art

-- A Musical passes a/0/5/2, whose blocks match a/0/0/4 but also mark
-- where Props attach. The marks use palettes other than the first.
function Art.new(cart,path)
  return setmetatable({cart=cart,atlases={},formInfo={},path=path},Art)
end

-- Named actors already identify portrait blocks. Only front trainer
-- classes use the IRBO lookup at 0x020a023c (ARM9 +0x295f8).
local backTrainers={boy=0,girl=1,juniper=2,cheren_back=3,bianca_back=4,partner_back=5}
local frontTrainers={cheren=37,bianca=38}
local aliases={
  [47]=40, [92]=71, [93]=4, [94]=70, [95]=74, [96]=75, [97]=69,
  [98]=42, [99]=41, [100]=91, [101]=40, [102]=92, [103]=93, [104]=94,
}

local function trainerBlock(cart,kind)
  if type(kind)~="string" then return end
  local path=backTrainers[kind] and "a/0/7/3" or "a/0/7/2"
  local index=backTrainers[kind] or frontTrainers[kind]
  if not index then
    local class=tonumber(kind:match("^class(%d+)$"))
    if not class or class>104 then return end
    -- Class 47 shares a portrait. The next 44 classes are offset by one.
    index=aliases[class] or (class>=48 and class-1 or class)
  end
  local base=index*8
  if base+7<cart:archive(path).count then return path,base end
end

function Art.hasTrainer(cart,kind)
  return trainerBlock(cart,kind)~=nil
end

-- NCER mapping 4 numbers pieces on the sheet, the rest for the packed member.
local SHEET=4
local function onSheet(cells)
  if cells.mapping==SHEET then return cells end
  for _,cell in ipairs(cells.cells) do
    local left,top=math.huge,math.huge
    for _,oam in ipairs(cell.oams) do left,top=math.min(left,oam.draw_x),math.min(top,oam.draw_y) end
    for _,oam in ipairs(cell.oams) do oam.tile_index=(oam.draw_x-left)/8+(oam.draw_y-top)*4 end
  end
  return cells
end

local function trainer(cart,kind)
  local path,base=trainerBlock(cart,kind)
  assert(path,"missing trainer portrait")
  local function read(offset)
    return Lz.decode(cart:member(path,base+offset))
  end
  return {graphics=Graphics.ncgr(read(1)),normal=Graphics.nclr(read(7)),
    cells=onSheet(Cells.parse(read(2))),nanr=assert(Animation.nanr(read(3))),
    nmcr=assert(Animation.nmcr(read(4))),nmar=assert(Animation.nmar(read(5)))}
end

-- Resolve species + form to its verified 20-member block in a/0/0/4 using
-- personal table (a/0/1/6) bytes 30..33 (sprite offset, count and flags).
-- Blocks 652..711 store forms for the 17 species with distinct form sprites
-- (Unown, Castform, Deoxys, Burmy, Wormadam, Cherrim, Shellos, Gastrodon,
-- Rotom, Giratina, Shaymin, Basculin, Darmanitan, Deerling, Sawsbuck,
-- Meloetta, Genesect). A third result selects a separate palette pair.
function Art.spriteIndex(cart,id,form,cache)
  local species,f=id,form or 0
  if type(id)=="table" then species,f=id.id,id.form or 0 end
  if type(species)=="number" then species=Species.base(species) end
  if type(species)~="number" or species<1 or species>649 then return species,false end
  if type(f)~="number" or f<1 or f%1~=0 then return species,false end
  local info=cache and cache[species]
  if not info then
    local r=Binary.reader(cart:member("a/0/1/6",species))
    if r.size<33 then return species,false end
    info={sprite=r.u16(30),count=r.u8(32),external=r.size>33 and r.u8(33)>=128}
    if cache then cache[species]=info end
  end
  if f>=info.count then return species,false end
  -- ARM9 +0x29548 keeps the base animation for palette-only forms.
  -- IRBO has one such species, with 16 normal/shiny pairs after the sprites.
  if info.external then
    if species==493 and info.sprite==0 and f<=16 then
      return species,false,0x37ad+2*(f-1)
    end
    return species,false
  end
  if info.sprite==0 and species~=201 then return species,false end
  -- ARM9 +0x2955c starts extra forms at member 0x32f0 (652 * 20).
  -- The intervening blocks 650 and 651 belong to eggs.
  local block=652+info.sprite+f-1
  local archive=cart:archive("a/0/0/4")
  if (block+1)*20<=archive.count and #archive.member(block*20+2)>0 and #archive.member(block*20+11)>0 then
    return block,true
  end
  return species,false
end

local function readPokemonBlock(archive,block,side,female)
  -- Block 0 is a blank one, for a species whose mod is off.
  if block>0 and block<=Bw.COUNT then return Bw.readPokemon(archive,block,side,female) end
  local base=block*20
  local graphicsOffset=side=="front" and 2 or 11
  if female and #archive.member(base+graphicsOffset+1)>0 then
    graphicsOffset=graphicsOffset+1
  end
  local function member(offset) return Lz.decode(archive.member(base+offset)) end
  local first=side=="front" and 4 or 13
  local sprite={graphics=Graphics.parseGraphics(member(graphicsOffset)),
    cells=Cells.parse(member(first)),nanr=assert(Animation.nanr(member(first+1))),
    nmcr=assert(Animation.nmcr(member(first+2))),nmar=assert(Animation.nmar(member(first+3))),
    normal=Graphics.parsePalette(member(18)),shiny=Graphics.parsePalette(member(19))}
  sprite.map,sprite.animation=Animation.idle(sprite.nmar)
  assert(sprite.animation~=nil,"missing idle animation")
  return sprite
end

local function hideMarks(cells)
  for _,cell in ipairs(cells.cells) do
    for _,oam in ipairs(cell.oams) do
      if oam.palette~=0 then oam.disabled=true end
    end
  end
end

-- OAM mode 1 marks the eyes. Overlay 112 +0x2480 closes them by moving
-- the texture down by the height of the piece.
local function closed(cells)
  local out={cells={}}
  for i,cell in ipairs(cells.cells) do
    local top,bottom=math.huge,-math.huge
    for _,oam in ipairs(cell.oams) do
      if oam.obj_mode==1 and oam.palette==0 then
        top,bottom=math.min(top,oam.draw_y),math.max(bottom,oam.draw_y+oam.height)
      end
    end
    local oams={}
    for j,oam in ipairs(cell.oams) do
      oams[j]=oam
      if oam.obj_mode==1 and oam.palette==0 then
        oams[j]=setmetatable({tile_index=oam.tile_index+(bottom-top)*4},{__index=oam})
      end
    end
    out.cells[i]={oams=oams}
  end
  return out
end

local function image(data,filter)
  local texture=love.graphics.newImage(data)
  data:release()
  texture:setFilter(filter,filter)
  return texture
end

local function poseMap(sprite,index,shiny)
  sprite.map=index
  local poses=Bw.poses(sprite)
  local data,meta=Bw.image(poses,shiny and sprite.shiny or sprite.normal)
  local width,height=data:getDimensions()
  local atlas={image=image(data,"nearest"),frames={},ticks=poses.ticks,
    origin=-poses.min_x,baseline=-poses.min_y,height=poses.height,width=poses.width}
  for i,ticks in ipairs(poses.durations) do
    local x=(i-1)%meta.columns*poses.width
    local y=math.floor((i-1)/meta.columns)*poses.height
    local quad=love.graphics.newQuad(x,y,poses.width,poses.height,width,height)
    for _=1,ticks do atlas.frames[#atlas.frames+1]=quad end
  end
  return atlas
end

-- Consecutive keys can move or rotate a map without resetting its limbs.
-- Start local NANR time at a map change. The parent track often exceeds
-- the 240-frame limit of a single exported pose (e.g. Oshawott runs 690).
function Art.track(bank,index)
  local keys,previous,start={},nil,0
  for _,frame in ipairs(bank.animations[index+1].frames) do
    if frame.map_index~=previous then start=#keys end
    previous=frame.map_index
    for _=1,frame.duration do
      keys[#keys+1]={frame=frame,age=#keys-start}
    end
  end
  return keys
end

local function formPalette(archive,index)
  local bytes=Lz.decode(archive.member(index),72)
  assert(#bytes==72)
  local palette=Graphics.parsePalette(bytes)
  assert(palette.color_count==16)
  return palette
end

function Art:actor(id,back)
  local isTrainer=type(id)=="string"
  local female=type(id)=="table" and id.gender==1
  local shiny=type(id)=="table" and id.shiny==true
  local block,_,palette=Art.spriteIndex(self.cart,id,nil,self.formInfo)
  local key=isTrainer and id or (tostring(block)..":"..(back and "b" or "f")..(female and "F" or "M")..(shiny and "S" or ""))
  if palette then
    palette=palette+(shiny and 1 or 0)
    key=key..":"..palette
  end
  -- A mod's species shares the block of its base.
  local ramp=not isTrainer and DSSprites.monRamp(type(id)=="table" and id.id or id,shiny)
  if ramp then key=key..":"..tostring(ramp) end
  local actor=self.atlases[key]
  if not actor then
    local archive=not isTrainer and self.cart:archive(self.path or "a/0/0/4")
    local sprite=isTrainer and trainer(self.cart,id)
      or readPokemonBlock(archive,block,back and "back" or "front",female)
    if self.path then hideMarks(sprite.cells) end
    -- Older imports can lack the palette tail. Keep the corresponding
    -- normal or shiny base palette when the requested member is unusable.
    if palette and palette<archive.count then
      local ok,colors=pcall(formPalette,archive,palette)
      if ok then sprite[shiny and "shiny" or "normal"]=colors end
    end
    local side=shiny and "shiny" or "normal"
    if ramp then sprite[side]=DSSprites.recolor(sprite[side],ramp) end
    actor={sprite=sprite,maps={},tracks={},shiny=shiny}
    self.atlases[key]=actor
  end
  return actor
end

function Art:pose(id,time,back,speaking,shut)
  local isTrainer=type(id)=="string"
  local actor=self:actor(id,back)
  -- Effect 63 asks for sequence 2 while speaking. Cheren has only
  -- the first two sequences, so he rests in pose 0 during his line.
  local sequences=#actor.sprite.nmar.animations
  local seq=isTrainer and (speaking and (sequences>=3 and 2 or 0) or math.min(1,sequences-1)) or tonumber(speaking) or 0
  actor.tracks[seq]=actor.tracks[seq] or Art.track(actor.sprite.nmar,seq)
  local track=actor.tracks[seq]
  local tick=math.max(0,math.floor((time or 0)*60+1e-6))
  local step=track[(isTrainer and math.min(tick,#track-1) or tick%#track)+1]
  local frame=step.frame
  local index=frame.map_index
  local key=shut and -1-index or index
  local map=actor.maps[key]
  if not map then
    local sprite=actor.sprite
    if shut then
      actor.shut=actor.shut or setmetatable({cells=closed(sprite.cells)},{__index=sprite})
      sprite=actor.shut
    end
    map=poseMap(sprite,index,actor.shiny)
    actor.maps[key]=map
  end
  local age=isTrainer and math.min(step.age,map.ticks-1) or step.age%map.ticks
  return map,map.frames[age+1],frame,age
end

-- The picture that does not move, 96 pixels wide and high. Its tiles are in
-- the order of four objects, ARM9 0x0202d4a8.
local corners={{0,0,8,8},{8,0,4,8},{0,8,8,4},{8,8,4,4}}
function Art:still(mon,x,y)
  local actor=self:actor(mon)
  if not actor.still then
    local archive=self.cart:archive("a/0/0/4")
    local base=Art.spriteIndex(self.cart,mon,nil,self.formInfo)*20
    if mon.gender==1 and #archive.member(base+1)>0 then base=base+1 end
    -- The section names the size of a whole sheet, so read the tiles directly.
    local bytes=Lz.decode(archive.member(base))
    assert(#bytes==0x30+144*32,"unexpected picture size")
    local colors=actor.sprite[actor.shiny and "shiny" or "normal"].colors
    local data=love.image.newImageData(96,96)
    local tile=0
    for _,c in ipairs(corners) do
      for row=0,c[4]-1 do
        for col=0,c[3]-1 do
          for at=0,63 do
            local px,py=at%8,math.floor(at/8)
            local pair=bytes:byte(0x31+tile*32+math.floor(at/2))
            local color=at%2==0 and pair%16 or math.floor(pair/16)
            if color>0 then
              local k=colors[color+1]
              data:setPixel((c[1]+col)*8+px,(c[2]+row)*8+py,k.r/255,k.g/255,k.b/255,1)
            end
          end
          tile=tile+1
        end
      end
    end
    actor.still=image(data,"nearest")
  end
  love.graphics.draw(actor.still,math.floor(x-48),math.floor(y-48))
end

-- Frames of a Pokémon's movement before it repeats. An Egg has a second
-- sequence, in which it opens.
function Art:length(id,sequence)
  self:pose(id,0,false,sequence)
  return #self:actor(id).tracks[sequence or 0]
end

function Art:shadow(id,x,y,scale,time,back,speaking,sx,sy,slotSize)
  local atlas,quad,frame=self:pose(id,time,back,speaking)
  self.lighting:shadow(atlas,quad,frame,type(id)=="string",back,x,y,scale,sx,sy,slotSize)
end

function Art:sprite(id,x,y,scale,time,back,bottom,speaking,sink,shut,kind)
  local atlas,quad,frame=self:pose(id,time,back,speaking,shut)
  local ox=bottom and atlas.origin or atlas.width/2
  local oy=bottom and atlas.baseline or atlas.height/2
  if sink and sink>0 then
    local u,v,w,h=quad:getViewport()
    local fall=math.floor(h*sink)
    if fall>=h then return end
    atlas.clip=atlas.clip or love.graphics.newQuad(u,v,w,h,atlas.image:getDimensions())
    atlas.clip:setViewport(u,v,w,h-fall)
    quad,oy=atlas.clip,oy-fall
  end
  x,y=x+scale*frame.translate_x,y+scale*frame.translate_y
  local species=type(id)=="table" and id.id or id
  if type(species)=="number" and (species<650 or Species.added(species)) then
    local mon=type(id)=="table" and DSRecords.handles(id,5) and id.level and id or nil
    local path,game=DSArt.sprite(species,back,kind,mon,mon and mon.shiny)
    local own=path and DSArt.image(path,game)
    if own then
      if sink and sink>0 then
        own.clip=own.clip or love.graphics.newQuad(0,0,own.w,own.h,own.w,own.h)
        own.clip:setViewport(0,0,own.w,math.max(1,math.floor(own.h*(1-sink))))
        y=y+scale*math.floor(own.h*sink)
      end
      local quad=sink and sink>0 and own.clip or own.quad
      love.graphics.draw(own.image,quad,math.floor(x+0.5),math.floor(y+0.5),frame.rotation*math.pi/32768,
        scale*frame.scale_x/4096,scale*frame.scale_y/4096,own.w/2,bottom and own.h or own.h/2)
      return
    end
  end
  love.graphics.draw(atlas.image,quad,math.floor(x+0.5),math.floor(y+0.5),
    frame.rotation*math.pi/32768,scale*frame.scale_x/4096,scale*frame.scale_y/4096,ox,oy)
end

-- Members 0, 1, 9 and 10 of a block are still pictures of 96 by 96, cut
-- into objects of 64x64, 32x64, 64x32 and 32x32.
local pieces={{0,0,8,8},{64,0,4,8},{0,64,8,4},{64,64,4,4}}

local function still(actor,archive,block,back,female)
  local at=block*20+(back and 9 or 0)
  if female and #archive.member(at+1)>0 then at=at+1 end
  local bytes=Lz.decode(archive.member(at))
  local colors=(actor.shiny and actor.sprite.shiny or actor.sprite.normal).colors
  local data,tile=love.image.newImageData(96,96),0
  for _,piece in ipairs(pieces) do
    for row=0,piece[4]-1 do
      for col=0,piece[3]-1 do
        for i=0,63 do
          local byte=bytes:byte(49+tile*32+math.floor(i/2))
          local n=i%2==0 and byte%16 or math.floor(byte/16)
          local c=n>0 and colors[n+1]
          if c then data:setPixel(piece[1]+col*8+i%8,piece[2]+row*8+math.floor(i/8),c.r/255,c.g/255,c.b/255,1) end
        end
        tile=tile+1
      end
    end
  end
  return image(data,"nearest")
end

-- Members 8 and 17 keep how far the middle of the body is from the origin.
function Art:lean(mon,back)
  local actor=self:actor(mon,back)
  if not actor.lean then
    local block=Art.spriteIndex(self.cart,mon,nil,self.formInfo)
    local n=Binary.reader(Lz.decode(self.cart:archive("a/0/0/4").member(block*20+(back and 17 or 8)))).u16(8)
    actor.lean=n>=32768 and n-65536 or n
  end
  return actor.lean
end

-- The picture of a Pokémon outside of battle, by its center.
function Art:still(mon,x,y,scale,back)
  if DSArt.sprite(mon.id,back,nil,nil,mon.shiny) then return self:sprite(mon,x,y,scale,0,back) end
  local actor=self:actor(mon,back)
  if not actor.still then
    actor.still=still(actor,self.cart:archive("a/0/0/4"),Art.spriteIndex(self.cart,mon,nil,self.formInfo),back,mon.gender==1)
  end
  love.graphics.draw(actor.still,x,y,0,scale or 1,scale or 1,48,48)
end

function Art:background(battle,time,camera)
  -- Sample the area's light at battle start, keeping it fixed through the
  -- rest of the fight.
  if self.place~=battle.place or self.format~=battle.format or not self.lighting then
    if self.lighting then self.lighting:release() end
    self.place,self.format=battle.place,battle.format
    self.lighting=Lighting.new(self.cart,battle.place,battle.place.season or battle.season or 1,Clock.date(battle.p),battle.fieldWeather,battle.format)
  end
  self.lighting:draw(time,camera,battle)
end

return Art
