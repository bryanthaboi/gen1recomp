-- Rustling grass, dust clouds, rippling water and flying shadows.
-- Overlay 21 0x021aa80c places one and 0x021aa944 resolves it.
local Nitro=require("src.core.game4.Nitro")
local Joints=require("src.core.game4.title.Joints")
local Materials=require("src.core.game4.title.Materials")
local Phenomena={archive="a/0/7/5"}
local floor=math.floor

-- Overlay 21 0x021ab504.
local kinds={[4]=0,[5]=1,[33]=2,[8]=3,[10]=4,[61]=5,[63]=6,[67]=6}
local shadow=32
-- Overlay 21 0x021d8e76: x and y limits around the player.
local windows={[0]={-5,5,-5,5},{0,5,-5,5},{-5,0,-5,5},{-5,5,0,5},{-5,5,-5,0}}
-- Overlay 21 0x021d8e8a.
local gems={80,81,82,83,84,85,107,108,109,110}
-- Overlay 21 0x021d9234.
local volumes={[0]=127,90,60,40}
local found=10133

local function saved(p) return p.services and p.services.phenomenon end

function Phenomena.current(p)
  local at=saved(p)
  return at and at.map==p.map and at or nil
end

function Phenomena.clear(g)
  local s=g.player.services
  if s then s.phenomenon=nil end
end

-- The kind of phenomenon that a tile can have.
function Phenomena.kind(field,p,x,y)
  local attr,flags=field:surface(p,x,y)
  if attr==shadow then return 7 end
  return flags and floor(flags/4)%2==1 and kinds[attr] or nil
end

local function taken(field,p,x,y)
  if p.x==x and p.y==y then return true end
  for _,a in ipairs(field:actors(p)) do
    if not a.hidden and a.x==x and a.y==y then return true end
  end
  return false
end

local function place(g,setting)
  local p,field=g.player,g.field
  local w=windows[setting==2 and 0 or math.random(4)]
  local bx,by=floor(p.x/32)*32,floor(p.y/32)*32
  local list={}
  for y=math.max(by,p.y+w[3]),math.min(by+31,p.y+w[4]) do
    for x=math.max(bx,p.x+w[1]),math.min(bx+31,p.x+w[2]) do
      local kind=Phenomena.kind(field,p,x,y)
      if kind then list[#list+1]={map=p.map,x=x,y=y,kind=kind} end
    end
  end
  if #list==0 then return end
  local at=list[math.random(#list)]
  if not taken(field,p,at.x,at.y) then p.services.phenomenon,p.services.phenomenonSteps=at,nil end
end

-- Overlay 21 0x021ab018 and 0x021ab070.
local function prize(kind)
  local roll=math.random(0,999)
  if kind==7 then return roll<900 and 565+math.random(0,5) or 571 end
  if roll<100 then return gems[math.random(#gems)] end
  return roll<950 and 548+math.random(0,16) or 229
end

-- One step. Returns the battle to start, or true after an item.
function Phenomena.step(g)
  local p,field=g.player,g.field
  local s=p.services
  if not s or p.rail~=nil or not field.surface then return end
  local zone=field:zone(p.map)
  if s.phenomenon and s.phenomenon.map~=p.map then s.phenomenon=nil end
  local at=s.phenomenon
  if not zone or not zone.encounter then return end
  if at then
    if at.x==p.x and at.y==p.y then
      local kind,roll=at.kind,math.random(0,999)
      Phenomena.clear(g)
      if kind==7 and roll>=200 or kind==4 and roll>=400 then
        g.foundItem=prize(kind)
        return require("src.core.game5.Story").common(g,found)
      end
      local water=kind==5 or kind==6
      local options=require("src.core.game5.field.Wild").special(g,water and 5 or 3)
      if options and not water then
        field.phenomenon={at=at,start=field.phenomenon and field.phenomenon.start or g.time,leaving=true}
      end
      return options
    end
    if taken(field,p,at.x,at.y) then Phenomena.clear(g) end
    return
  end
  local setting=g.battle.data:phenomena(zone.encounter,g.season or p.season or 1)
  if not setting or not (p.badges and p.badges[1]) then return end
  -- The rows at 0x021d8e70.
  local steps,percent=20,10
  if setting==2 then steps,percent=5,15 end
  s.phenomenonSteps=math.min(20,(s.phenomenonSteps or 0)+1)
  if s.phenomenonSteps<steps then return end
  if math.random(0,999)>=percent*10 then s.phenomenonSteps=nil return end
  place(g,setting)
end

-- Overlay 21 0x021de094: model, texture, joint and color clips.
local function art(zone,season,kind)
  if kind<=1 then return 60+season-1+4*kind,134+season-1+4*kind end
  if kind==2 then return 60,134 end
  if kind==3 then return 68+season-1,142+season-1 end
  if kind==4 then return 76,147,119 end
  if kind==5 then
    -- ARM9 0x020140e8 tells the areas that change with the season.
    local open=zone.area>=2 and zone.area<210 and 1 or 0
    return 72+open,nil,115+open
  end
  if kind==6 then return 74,nil,117 end
  return 75,146,118,132
end
Phenomena.art=art

local sounds={[0]=0x6d5,0x6d5,0x6d5,0x6d5,0x6d8,0x6d6,0x6d6,0x6d7}

local function clips(cart,zone,season,kind)
  local model,uv,joint,color=art(zone,season,kind)
  local function member(id) return id and cart:member(Phenomena.archive,id) end
  return {model=member(model),uv=uv and Materials.textureAnimation(member(uv)),
    joints=joint and Joints.new(member(joint)),color=color and Materials.colorAnimation(member(color)),
    key=model}
end

-- The clip runs one frame per field tick and calls out when it starts over.
function Phenomena.update(g)
  local p,field=g.player,g.field
  local shown,at=field.phenomenon,Phenomena.current(p)
  if shown and shown.leaving then
    if g.background~="field" or shown.at.map~=p.map or g.mode=="field" and not g.encounter then
      field.phenomenon=nil
    end
    return
  end
  if not at then field.phenomenon=nil return end
  if not shown or shown.at~=at then
    local clip=clips(g.cart,field:zone(p.map),g.season or p.season or 1,at.kind)
    shown={at=at,start=g.time,clip=clip,frames=(clip.uv or clip.joints).frames}
    field.phenomenon=shown
  end
  local loop=floor((g.time-shown.start)*30/shown.frames+1e-6)
  if shown.loop~=loop and g.mode=="field" then
    shown.loop=loop
    local far=math.max(math.abs(at.x-p.x),math.abs(at.y-p.y))
    g.audio:effect(sounds[at.kind],nil,volumes[math.min(3,floor(far/5))]/127)
  end
end

function Phenomena.draw(scene,p,time,meshes,animate,draw)
  local shown=scene.field.phenomenon
  if not shown or shown.at.map~=p.map then return end
  local clip=shown.clip
  local cache=scene.phenomenon
  if not cache or cache.key~=clip.key then
    cache={key=clip.key,parts=meshes(clip.model,Nitro.textures(clip.model),nil,clip.joints,clip.color)}
    scene.phenomenon=cache
  end
  local frame=floor((time-shown.start)*30+1e-6)%shown.frames
  if clip.joints then animate(cache.parts,frame) end
  if clip.uv then
    for _,part in ipairs(cache.parts) do
      if clip.uv.tracks[part.material] then
        local m=clip.uv:sample(frame%clip.uv.frames,part.material)
        part.scroll={m.offsetU,m.offsetV}
      end
    end
  end
  local height=require("src.core.game5.field.Forest").height(scene.field,p,shown.at.x,shown.at.y)
  draw(cache.parts,shown.at.x,height,shown.at.y)
end

function Phenomena.valid(s,integer)
  local at=s.phenomenon
  if s.phenomenonSteps~=nil and not integer(s.phenomenonSteps,1,20) then return false end
  return at==nil or type(at)=="table" and type(at.map)=="string" and integer(at.x,0,65535)
    and integer(at.y,0,65535) and integer(at.kind,0,7)
end

function Phenomena.install(C)
  -- Overlay 21 0x021b5128.
  C[0xbc]=function(s) s:write(s:word(),assert(s.g.foundItem,"no item was found")) end
end

return Phenomena
