-- Where a move's particles start, where they fly and how they are seen
-- (src/battle/battle_anim_emitter.c). Units are 4096ths; 172 make a pixel.
local System=require("src.core.game4.battle.anim.System")
local U=require("src.core.game4.battle.anim.Util")
local Emitter={}
local div,s16=U.div,U.s16

-- A battler's place, in one of twelve lists for heads, feet and so on.
function Emitter.typePosition(sim,type,kind,perspective)
  local at=(type*24+(perspective or sim.particles[sim.current].perspective)+kind*2)*3
  local list=sim:table(0x1AA5C,0x900)
  return list[at],list[at+1],list[at+2]
end
function Emitter.position(sim,battler,kind,perspective)
  return Emitter.typePosition(sim,sim.types[battler],kind or 0,perspective)
end
function Emitter.set(m,x,y,z)
  local e=m.res
  m.x,m.y=x+e.x,y+e.y
  if z then m.z=z+e.z end
end
function Emitter.field(m,kind)
  for _,field in ipairs(m.fields) do if field.kind==kind then return field end end
end

-- ------- placed by a list in the script

-- The command after an emitter holds its numbers, read in order.
local function numbers(sim)
  local at=sim.at+2
  return function()
    local value=sim.script[at] or 0
    at=at+1
    return value
  end
end

local kinds={0,0,nil,nil,nil,1,1,11,11,2,2,nil,nil,3,3,4,4,5,5,6,6,7,7,8,8,9,9}
local onA={[1]=true,[6]=true,[8]=true}
local byType={[30]=0x19758,[31]=0x196C0,[32]=0x19720}
local axes={[1]=0x19EC0,[2]=0x19EC0,[8]=0x19800,[9]=0x19800,[10]=0x19800,[11]=0x19800,
  [12]=0x19D10,[13]=0x19D10,[14]=0x1A070,[15]=0x1A070,[16]=0x19B60,[17]=0x19B60,
  [18]=0x1A220,[19]=0x1A220,[20]=0x1A3D0,[21]=0x1A3D0}
local fixed={[3]={-800,1200,500},[22]={-3410,-2644,0},[25]={-3440,1952,0}}

local function sideSign(sim,c) return sim:enemy(c.a) and -1 or 1 end
local function position(sim,c)
  local mode,next=c.position,c.next
  local x,y,z=0,0,0
  local function offset()
    local plain,dx,dy,dz=next(),next(),next(),next()
    local by=plain==1 and 1 or sideSign(sim,c)
    x,y,z=x+dx*by,y+dy*by,z+dz*by
  end
  if kinds[mode] and mode<28 then
    local first=onA[mode] or mode>=10 and mode%2==0
    x,y,z=Emitter.position(sim,first and c.a or c.b,kinds[mode])
  elseif mode==3 then
    local plain,dx,dy,dz=next(),next(),next(),next()
    local by=plain==1 and 1 or sideSign(sim,c)
    x,y,z=dx*by,dy*by,dz
  elseif mode==4 or mode==5 then
    x,y,z=Emitter.position(sim,mode==4 and c.a or c.b)
    offset()
  elseif mode==12 or mode==13 then
    local battler=mode==12 and sim.attacker or sim.defender
    x,y,z=Emitter.typePosition(sim,sim:enemy(battler) and 1 or 0,0)
    offset()
  elseif mode==100 or mode==101 then
    local battler=mode==100 and c.a or c.b
    x,y,z=Emitter.position(sim,battler)
    for type=0,5 do
      if type==sim.types[battler] then offset() else next() next() next() next() end
    end
  elseif mode==28 then x=0x2CE0
  elseif mode==33 then x,y=-5000,-6000
  elseif mode==34 then x,y,z=Emitter.position(sim,c.a)
  elseif byType[mode] then
    local list,type=sim:table(byType[mode],0x30),sim.types[c.a]
    x,y=list[type*2],list[type*2+1]
  end
  return x,y,z
end

-- Towards the other battler, by both places. The rows of the double battle
-- keep the original's mixed-up signs.
local function rowAxis(sim,typeA,typeB)
  local rows=sim:table(0x19790,0x70)
  local function row(i,by) return rows[i*4]*by,rows[i*4+1]*by,rows[i*4+2]*by end
  local function sign(i) return rows[i*4+3]==1 and 1 or -1 end
  if typeA==0 then return row(0,1) end
  if typeA==1 then return row(0,sign(0)) end
  if typeA==2 then return row(typeB==3 and 1 or typeB==5 and 3 or 2,1) end
  if typeA==4 then return row(typeB==3 and 5 or typeB==5 and 6 or 4,1) end
  if typeA==3 then
    if typeB==2 then return row(1,sign(1)) end
    if typeB==5 then return row(4,-sign(2)) end
    return row(5,sign(5))
  end
  return row(typeB==3 and 4 or typeB==2 and 3 or 6,sign(1))
end
local function axis(sim,c)
  local mode=c.axis
  local a,b=sim.types[c.a],sim.types[c.b]
  local at=(a*6+b)*3
  if fixed[mode] then return unpack(fixed[mode]) end
  if mode==6 or mode==7 then return rowAxis(sim,a,b) end
  if mode==24 then
    local list=sim:table(0x196F0,0x30)
    return list[a*2],list[a*2+1],0
  end
  local ours=not sim:enemy(c.a)
  if mode==26 then
    if ours then return 3776,2112,0 end
    return -6000,-2200,0
  end
  if mode==4 or mode==5 then
    if sim:enemy(c.a)~=sim:enemy(c.b) then
      if ours then return 3776,2112,1532 end
      return -4228,-2728,1532
    end
    mode=1
  end
  if not axes[mode] then return end
  local list=sim:table(axes[mode],0x1B0)
  local first=(mode==10 or mode==11) and sim:table(0x199B0,0x1B0) or list
  return first[at],list[at+1],mode<12 and div(list[at+2],2) or list[at+2]
end

-- What each flag changes: a force's place or strength.
local function target(sim,c,field,way,x,y,z,by)
  if way==0 then
    if field then return field.x*by,field.y*by,field.z*by end
    return 0,0,0
  elseif way==1 then return x*by,y*by,z*by
  elseif way==2 then return Emitter.position(sim,c.a)
  elseif way==3 then return Emitter.position(sim,c.b)
  elseif way==4 then
    local px,py,pz=Emitter.position(sim,c.b)
    return div(px*x,y),div(py*x,y),div(pz*x,y)
  end
  return 0,0,0
end
local flags={
  [2]=function(_,c,m,way,x,y,z,by)
    local field=Emitter.field(m,"gravity")
    if way~=1 then x,y,z,by=-c.x,-c.y,-c.z,1 end
    if field then field.x,field.y,field.z=s16(x*by),s16(y*by),s16(z*by) end
  end,
  [16]=function(sim,c,m,way,x,y,z,by)
    local field=Emitter.field(m,"magnet")
    x,y,z=target(sim,c,field,way==4 and 9 or way,x,y,z,by)
    if field then field.x,field.y,field.z=x-c.x,y-c.y,z end
  end,
  [32]=function(_,_,m,way,x,_,_,by)
    local field=Emitter.field(m,"magnet")
    if field then field.mag=way==0 and s16(field.mag*by) or way==1 and s16(x*by) or 0 end
  end,
  [64]=function(_,_,m,way,x,_,_,by)
    local field=Emitter.field(m,"spin")
    if field then field.turn=way==0 and field.turn*by%65536 or way==1 and x*by%65536 or 0 end
  end,
  [128]=function(_,_,m,way,x)
    local field=Emitter.field(m,"spin")
    if field and way~=0 then field.axis=way==1 and x%65536 or 0 end
  end,
  [4096]=function(sim,c,m,way,x,y,z,by)
    local field=Emitter.field(m,"converge")
    x,y,z=target(sim,c,field,way,x,y,z,by)
    if field then field.x,field.y,field.z=x-c.x,y-c.y,z-c.z end
  end,
  [8192]=function(_,_,m,way,x,_,_,by)
    local field=Emitter.field(m,"converge")
    if field then field.mag=way==0 and s16(field.mag*by) or way==1 and s16(x*by) or 0 end
  end,
}
local flagOrder={2,16,32,64,128,4096,8192}

-- The camera stands four units from its target.
local presets={[1]=4,[3]=3,[4]=5,[5]=0,[6]=1}
local function look(ps,x,y)
  local c=ps.camera or {tx=0,ty=0,tz=0}
  local sx,cx,sy,cy=U.sinIdx(-x),U.cosIdx(-x),U.sinIdx(y),U.cosIdx(y)
  ps.camera={tx=c.tx,ty=c.ty,tz=c.tz,x=c.tx+4*sy*cx/4096,y=c.ty+4*sx,z=c.tz+4*cy*cx/4096}
end
local function camera(sim,c)
  local ps,mode=sim.particles[sim.current],c.camera
  if mode==0 then ps.camera=nil
  elseif mode==2 then
    c.next()
    local x,y=c.next(),c.next()
    c.next()
    look(ps,x,y)
  elseif presets[mode] then
    local list=sim:table(0x1A5F4,0x30,"u16")
    ps.perspective=1
    look(ps,list[presets[mode]*4],list[presets[mode]*4+1])
  elseif mode==7 or mode==8 then
    local x,y,z=Emitter.position(sim,mode==7 and c.a or c.b,10)
    local at=ps.camera or {x=0,y=0,z=16384}
    ps.camera={x=at.x,y=at.y,z=at.z,tx=x,ty=y,tz=z}
  end
end

-- ------- the callbacks, by number

local function at(battler)
  return function(sim,m) Emitter.set(m,Emitter.position(sim,sim[battler])) end
end
local function side(battler)
  return function(sim,m)
    Emitter.set(m,Emitter.typePosition(sim,sim:enemy(sim[battler]) and 1 or 0,0))
  end
end
local places=System.placements
places[2]=function(sim,m)
  Emitter.set(m,Emitter.position(sim,0))
  sim.particles[sim.current].up=sim.defender~=0 and -1 or 1
end
places[3],places[4],places[21]=at("attacker"),at("defender"),at("attacker")
places[19],places[20]=side("attacker"),side("defender")
places[17]=function(sim,m)
  if not m then return end
  local next=numbers(sim)
  local c={next=next,z=0,x=0,y=0}
  local zMode,order=next(),next()
  c.position,c.axis=next(),next()
  local set=next()
  c.camera=next()
  c.a,c.b=sim.attacker,sim.defender
  if order==1 or order==3 then c.a,c.b=c.b,c.a end
  if c.position~=0 then
    c.x,c.y,c.z=position(sim,c)
    Emitter.set(m,c.x,c.y,c.z)
  end
  if c.axis~=0 then
    local x,y,z=axis(sim,c)
    if x then m.ax,m.ay,m.az=s16(x),s16(y),s16(z) end
  end
  for _,bit in ipairs(flagOrder) do
    if System.has(set,bit) then
      local way,plain,x,y,z=next(),next(),next(),next(),next()
      flags[bit](sim,c,m,way,x,y,z,plain==1 and 1 or sideSign(sim,c))
    end
  end
  camera(sim,c)
  -- Behind a foe or in front of the player's own. A few scripts ask for a
  -- third way that the original left unset.
  if zMode==1 or zMode==2 then
    local near=sim.types[c.b]==0
    m.z=(zMode==1 and (near and 256 or -5120) or near and 0 or -5376)+m.res.z
  end
end
places[18]=function(sim,m)
  local index=sim.types[sim.attacker]*6+sim.types[sim.defender]
  local e=m.res
  m.x=sim:table(0x19620,0x48,"s16")[index]*172+e.x
  m.y=sim:table(0x19668,0x48,"s16")[index]*172+e.y
  m.z=e.z
end
return Emitter
