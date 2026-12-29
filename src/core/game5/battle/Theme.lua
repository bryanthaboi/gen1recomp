-- The music and the opening of a battle, picked from the opponent and the
-- ground under the player: overlay 21 0x021cf5d8 (wild) and 0x021cf748.
local Light=require("src.core.game5.field.Light")
local Theme={lowHp=1146}

-- ARM9 0x0209fee4: trainer class to kind and opening.
local classes={[0]={0,5},[10]={2,12},[11]={2,14},[12]={2,13},[19]={2,15},[20]={2,16},[21]={2,17},
  [22]={2,18},[23]={2,19},[37]={0,10},[38]={1,11},[39]={9,5},[40]={5,28},[47]={6,28},[54]={2,20},
  [55]={2,21},[56]={2,22},[77]={9,30},[78]={3,23},[79]={3,25},[80]={3,24},[81]={3,26},[82]={8,30},
  [88]={11},[89]={4,27},[100]={10,5},[101]={7,29},[102]={11}}
-- Overlay 21 0x021db7e0.
local songs={[0]=1133,1133,1132,1135,1136,1137,1137,1138,1139,1134,1145}
-- ARM9 0x02013284.
local wins={[2]=1150,[3]=1150,[4]=1152,[6]=1169,[7]=1151,[8]=1151,[9]=1169,[11]=1152}
-- Zoroark, Victini and the legendary Pokémon.
local species={[571]={1129,35},[494]={1144,31},[637]={1128,31},[638]={1144,34},[639]={1144,34},
  [640]={1144,34},[641]={1143,33},[642]={1143,33},[643]={1140,32},[644]={1141,32},[645]={1143,33},
  [646]={1142,32},[647]={1144,34}}
local grass={[4]=true,[5]=true,[6]=true,[7]=true,[8]=true,[9]=true,[33]=true,[34]=true}
local sand={[11]=true,[12]=true,[35]=true} -- 0x021ab37c
local victoryRoad=214

-- ARM9 0x020a75a8: the song of a trainer who has seen the player.
local meetings={[2]=1114,[3]=1115,[4]=1114,[5]=1115,[6]=1124,[7]=1124,[8]=1125,[9]=1125,[13]=1119,
  [14]=1116,[15]=1116,[16]=1116,[17]=1114,[18]=1119,[24]=1117,[25]=1117,[26]=1125,[27]=1124,[28]=1124,
  [29]=1124,[30]=1123,[31]=1118,[32]=1123,[33]=1126,[34]=1125,[35]=1121,[36]=1121,[39]=1127,[41]=1114,
  [42]=1115,[43]=1125,[44]=1125,[45]=1124,[46]=1122,[48]=1119,[49]=1117,[50]=1117,[51]=1121,[52]=1122,
  [53]=1124,[57]=1118,[58]=1125,[59]=1123,[60]=1123,[61]=1125,[62]=1125,[63]=1118,[64]=1121,[65]=1119,
  [66]=1125,[67]=1125,[68]=1123,[69]=1123,[70]=1117,[71]=1117,[72]=1121,[73]=1124,[74]=1124,[75]=1126,
  [76]=1126,[77]=1127,[83]=1125,[84]=1120,[85]=1119,[86]=1125,[87]=1126,[90]=1120,[91]=1120}
function Theme.meeting(class) return meetings[class] or 1114 end

-- ground is {water,attr,indoor,zone}, or nil away from the field.
function Theme.trainer(class,ground)
  local row=classes[class] or {}
  local kind=row[1] or 12
  local song,win=songs[kind],wins[kind] or 1149
  if song then return {song=song,win=win,opening=row[2]} end
  ground=ground or {}
  return {song=1130,win=win,
    opening=ground.water and 6 or sand[ground.attr] and 8 or ground.indoor and 7 or 5}
end

function Theme.wild(id,ground,method,double)
  ground=ground or {}
  local own=species[id]
  if own then return {song=own[1],win=1148,opening=own[2]} end
  if method==3 or method==5 then return {song=1129,win=1148,opening=31} end
  local road=ground.zone==victoryRoad and 1129 or 1128
  if method==6 or method==7 then return {song=road,win=1148,opening=2} end
  if ground.water then return {song=road,win=1148,opening=2} end
  if grass[ground.attr] then
    return {song=double and 1129 or road,win=1148,opening=double and 1 or 0}
  end
  return {song=road,win=1148,opening=ground.attr==28 and 0 or sand[ground.attr] and 4 or 3}
end

-- Overlay 10 0x0216e910 and overlay 199: the Battle Subway and other players.
function Theme.facility() return {song=1131,win=1149,opening=9} end

function Theme.of(kind,class,id)
  if kind=="wild" or kind=="tutorial" then return Theme.wild(id) end
  return Theme.trainer(class)
end

function Theme.ground(g)
  local p,field=g.player,g.field
  local zone=field:zone(p.map)
  return {zone=zone.id,attr=field:attribute(p,p.x,p.y),water=p.rail==nil and field:water(p,p.x,p.y),
    indoor=not Light.outdoors(field,zone,g.season or p.season)}
end

function Theme.at(g,kind,options)
  if options.facilityTrainer then return Theme.facility() end
  local ground=Theme.ground(g)
  if kind=="tutorial" then return Theme.wild(504,ground) end
  if kind=="wild" then
    return Theme.wild(options.species or options.mon and options.mon.id,ground,options.method,options.paired)
  end
  local data=g.battle.data
  local trainer=kind=="trainer" and data:trainer(options.trainerId) or select(3,data:rival(kind,g.player.starter))
  return Theme.trainer(trainer.class,ground)
end

return Theme
