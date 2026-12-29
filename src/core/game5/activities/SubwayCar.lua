-- Inside a Battle Subway car, zone 75 and member 150 of a/0/5/7.
local Binary=require("src.import.gen5.Binary")
local Scenes=require("src.core.game5.Scenes")
local Car={}
local map="zone:75"
local double={[71]=true,[72]=true}

-- +0x2b7 gives the bosses, trainers 307 to 314, models of their own.
local bosses={[307]=207,[308]=207,[309]=107,[310]=107,[311]=207,[312]=107,[313]=207,[314]=107}

function Car.model(trainer)
  return bosses[trainer.id] or require("src.core.game5.script.Institute").model(trainer.class)
end

-- Overlay 10 +0x12fb2 reads bank 184. Trainers have three lines each.
function Car.greeting(g,trainer)
  if trainer.greeting then return trainer.greeting end
  return (g.text:get(184,3*(trainer.id-1)):gsub("{be01:0}\n?","\f"):gsub("{be00:0}",""):gsub("\f$",""))
end

local function person(g,id,x,y,dir,model)
  return {id=id,x=x,y=y,dir=dir,lift=0,kind="actor",model=model,texture=assert(g.field.models[model])}
end

local function play(g,commands)
  Scenes.field(g,{script=Binary.reader(g.cart:member("a/0/5/7",150)),commands=commands})
end

local function walk(g,single,pair)
  local commands={}
  for id,at in pairs(double[g.car.platform] and pair or single) do commands[#commands+1]={id=id,at=at} end
  play(g,commands)
end

-- 0xc4 sets the camera's tile. The player's figure is actor 0xe0, the
-- partner 0xe1 and the opponents 0xe2 and 0xe3 (+0xd7, +0x16c, +0x3b7).
local function arrive(g,run,trainer,entering)
  local multi=double[run.platform]
  local girl=g.player.gender=="girl"
  local x=entering and 0 or 4
  local cast={}
  if multi then
    cast[1]=person(g,0xe0,x,entering and 4 or 3,"right",girl and 4 or 1)
    cast[2]=person(g,0xe1,x,entering and 4 or 5,"right",girl and 1 or 4)
    cast[3]=person(g,0xe2,9,5,"left",Car.model(trainer))
    cast[4]=person(g,0xe3,9,3,"left",Car.model(trainer.second))
  else
    cast[1]=person(g,0xe0,x,4,"right",girl and 4 or 1)
    cast[2]=person(g,0xe2,9,4,"left",Car.model(trainer))
  end
  g.field.extras=g.field.extras or {}
  g.field.extras[map],g.field.unseen=cast,map
  g.field:clearAnimation()
  g:place({map=map,x=7,y=4,dir="up"})
  Scenes.reveal(g,8)
end

-- Members 150 and 152 come back to 11,15 facing right.
function Car.enter(g,run,trainer,home)
  local p=home and {map="zone:"..run.platform,x=11,y=15,dir="right"} or g.player
  g.car={platform=run.platform,map=p.map,x=p.x,y=p.y,dir=p.dir}
  arrive(g,run,trainer)
end

-- +0x5eb, +0x639 and +0x55b.
function Car.proceed(g,run,trainer)
  walk(g,{[0xe0]=0x1386,[255]=0x138e},{[0xe0]=0x139a,[0xe1]=0x13a2,[255]=0x13aa})
  Scenes.cover(g,"field",8)
  arrive(g,run,trainer,true)
  if double[run.platform] then
    play(g,{{id=0xe0,at=0x617}})
    play(g,{{id=0xe0,at=0x639},{id=0xe1,at=0x641}})
  else play(g,{{id=0xe0,at=0x573}}) end
end

-- +0x13b6 and +0x13f0.
function Car.challenge(g,trainer)
  if trainer.second then g:say(Car.greeting(g,trainer.second)) end
  g:say(Car.greeting(g,trainer))
  walk(g,{[0xe0]=0x1b6d,[0xe2]=0x1b75},{[0xe0]=0x1b81,[0xe1]=0x1b89,[0xe2]=0x1b91,[0xe3]=0x1b99})
end

-- +0xc9c: past the opponent to the machine at the end of the car.
function Car.pass(g)
  walk(g,{[0xe2]=0x133e,[0xe0]=0x1346,[255]=0x134e},
    {[0xe2]=0x135a,[0xe3]=0x1362,[0xe0]=0x136a,[0xe1]=0x1372,[255]=0x137a})
  g.audio:fanfare(0x514)
  Scenes.waitFanfare(g)
end

-- +0xa03: the train has stopped after the seventh car.
function Car.leave(g)
  g.page=nil
  walk(g,{[0xe2]=0xc58,[0xe0]=0xc60,[255]=0xc68},
    {[0xe2]=0xc72,[0xe3]=0xc7a,[0xe0]=0xc82,[0xe1]=0xc8a,[255]=0xc92})
  Scenes.cover(g,"field",8)
  Car.exit(g)
end

-- The profile stands on the platform in every save made during the ride.
function Car.outside(g,action)
  local p,back=g.player,g.car
  if not back or p.map~=map then return action() end
  local inside={x=p.x,y=p.y,dir=p.dir}
  p.map,p.x,p.y,p.dir=back.map,back.x,back.y,back.dir
  local ok,result=pcall(action)
  p.map,p.x,p.y,p.dir=map,inside.x,inside.y,inside.dir
  if not ok then error(result,0) end
  return result
end

function Car.exit(g)
  local back=g.car
  if not back then return end
  g.car=nil
  g.field.extras[map],g.field.unseen=nil,nil
  g.field:clearAnimation()
  g:place({map=back.map,x=back.x,y=back.y,dir=back.dir})
end

return Car
