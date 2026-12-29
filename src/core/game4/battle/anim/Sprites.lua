-- Sprites of move pictures: cell sprites from the cartridge's archives and
-- copies of a battler's picture. x and y are pixels, sx and sy sizes, turn a
-- 65536th of a circle. Draw.lua paints the snapshots.
local Animation=require("src.import.gen5.Animation")
local Art=require("src.core.game4.UiArt")
local Sprites={}
local banks=setmetatable({},{__mode="k"})
local count=0

local function bank(cart,id)
  local all=banks[cart]
  if not all then all={};banks[cart]=all end
  if all[id]==nil then all[id]=assert(Animation.nanr(Art.member(cart,"a/0/2/5",id))) end
  return all[id]
end

local function base(x,y)
  count=count+1
  return {id=count,x=x,y=y,sx=1,sy=1,turn=0,shown=true,priority=100,bg=1,seq=0,tick=0,mode=0,
    animate=false,flipH=false,flipV=false,palette={amount=0,color=0}}
end
function Sprites.new(cart,char,palette,cell,anim,x,y)
  local sprite=base(x,y)
  sprite.char,sprite.pal,sprite.cell,sprite.anim=char,palette,cell,anim
  sprite.bank=bank(cart,anim)
  return sprite
end
function Sprites.clone(from,x,y)
  local sprite=base(x,y)
  for _,key in ipairs({"char","pal","cell","anim","bank","palette"}) do sprite[key]=from[key] end
  return sprite
end
function Sprites.battler(battler,image,x,y)
  local sprite=base(x,y)
  sprite.battler,sprite.image=battler,image
  return sprite
end

function Sprites.play(sprite,seq) sprite.seq,sprite.tick=seq,0 end
-- Goes to a picture of the sequence.
function Sprites.go(sprite,index)
  local animation=sprite.bank.animations[sprite.seq+1]
  sprite.tick=0
  for i=1,math.min(index,#animation.frames-1) do sprite.tick=sprite.tick+animation.frames[i].duration end
end
function Sprites.length(sprite)
  local animation=sprite.bank and sprite.bank.animations[sprite.seq+1]
  return animation and animation.duration or 0
end
function Sprites.advance(sprite,units) sprite.tick=sprite.tick+(units or 1) end
-- A sequence that plays once stops on its last picture.
function Sprites.playing(sprite)
  local animation=sprite.bank and sprite.bank.animations[sprite.seq+1]
  if not animation then return false end
  return animation.playback_type>2 or sprite.tick<animation.duration
end
function Sprites.draw(sprite) if sprite.animate then sprite.tick=sprite.tick+(sprite.speed or 2) end end
function Sprites.frame(sprite)
  return sprite.bank and Animation.frame(sprite.bank,sprite.seq,sprite.tick)
end
function Sprites.snapshot(sprite)
  local kept={}
  for k,v in pairs(sprite) do kept[k]=v end
  kept.bank=nil
  kept.palette={amount=sprite.palette.amount,color=sprite.palette.color,tone=sprite.palette.tone}
  local frame=Sprites.frame(sprite)
  if frame then
    kept.index,kept.turn2=frame.cell_id,frame.rotation
    kept.fx,kept.fy=frame.scale_x/4096,frame.scale_y/4096
    kept.tx,kept.ty=frame.translate_x,frame.translate_y
  end
  return kept
end
return Sprites
