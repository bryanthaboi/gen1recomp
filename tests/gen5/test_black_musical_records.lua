-- The Prop Case, visitors, host comments and photo after a Musical. The
-- first part is synthetic. The rest plays the lobby from BLACK_ROM.
love=require("tests.love_stub")
require("tests.gen5._images")
local T=require("tests.harness").suite("Black Musical records")
local Records=require("src.core.game5.activities.MusicalRecords")

local function fresh() return {points=0,best={},shows={}} end
local state=fresh()
T.eq(#Records.owned(state),15,"a new Prop Case holds 15 Props")
T.check(not Records.add(state,28) and state.props==nil,"a starting Prop is not stored twice")
T.check(Records.add(state,55) and not Records.add(state,55) and #Records.owned(state)==16,"a gift is unique")
T.check(Records.valid(state) and Records.valid(fresh()),"older and newer saves load")
for name,bad in pairs({starter={props={28}},range={props={100}},twice={props={3,3}},
  crowd={fans={{type=0,gift=false,prop=0}}},wins={wins=2,stagings=1},photo={photo={show=9}}}) do
  T.check(not Records.valid(bad),"refuse "..name)
end

local program=string.char(0,20,20,80,40,20,0)
local function show(prior,score,roll,worn)
  local s=fresh()
  s.props={33}
  Records.finish(s,{show=1,total=prior,player=2,actors={[2]={props=worn or {}}}},
    {scores={[0]=10,20,score,score},player=2},program,roll)
  return s
end
local function crowd(s)
  local n,gifts=0,0
  for _,fan in ipairs(s.fans) do
    if fan.type~=4 then n=n+1 T.eq(fan.type,2,"visitors share the show's main style") end
    if fan.gift then gifts=gifts+1 end
  end
  return n,gifts
end
local zero=function() return 0 end
T.eq(crowd(show(0,30,zero)),1,"a first show brings one visitor")
T.eq(crowd(show(70,30,zero)),2,"the show's own score counts towards 100 points")
state=show(12000,60,zero,{[7]={style=1},[2]={style=1},[0]={style=3}})
local count,gifts=crowd(state)
T.check(count==10 and gifts==10,"twelve thousand points fill the lobby")
local seen={}
for _,fan in ipairs(state.fans) do
  T.check(not seen[fan.prop] and not Records.owns(state,fan.prop),"gifts are new and different")
  seen[fan.prop]=true
end
T.check(state.wins==1 and state.stagings==1 and state.score==60,"a shared top score wins")
T.same(state.worn,{0,2,0,1},"worn styles")
T.same({Records.summary(state)},{5,7,4},"the outfit's main, second and weakest styles")
T.same({Records.summary({worn={1,1,1,0}})},{9,8,7},"three equal styles are balanced")
count,gifts=crowd(show(12000,60,function(n) return n==100 and 60 or 0 end))
T.eq(gifts,0,"a roll at the score brings no gift")
T.check(Records.valid(state),"a finished show can be saved")
T.check(not Records.present({map="zone:77",flags={}},{script=10446}),"no visitors before a show")
T.check(Records.present({map="zone:77",services={activities=state}},{script=10446})
  and Records.present({map="zone:77"},{script=10440}),"visitors arrive after a show")

local path=os.getenv("BLACK_ROM")
if not path or path=="" then print("Black Musical lobby skipped (set BLACK_ROM)") return T.finish() end
love.audio=nil
require("src.core.GameVersion").set("black")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local game=require("src.core.Game5").new()
game:init(cart,{blackMusicVol=0,blackSfxVol=0})
local p=game.player
p.stage,p.starter,p.name=5,498,"Metro"
p.party={game.battle:mon(499,30)}
p.inventory[578]=1
p.map,p.x,p.y,p.dir="zone:77",14,14,"up"
state=Records.state(p)
state.fans={}
for i=1,10 do state.fans[i]={type=4,gift=false,prop=0} end
state.fans[1]={type=0,gift=true,prop=44}
state.fans[2]={type=0,gift=false,prop=0}
state.wins,state.stagings,state.score,state.worn=5,5,40,{0,2,1,0}
for id=670,674 do p.flags[id]=true end
for id=752,756 do p.flags[id]=true end
p.flags[670],p.flags[671],p.flags[672],p.flags[673],p.flags[674]=nil,nil,true,true,true
game:scene("field")
local function present()
  local list={}
  for _,a in ipairs(game.field:actors(p)) do
    if a.script>=10446 and a.script<=10455 then list[a.script]=a end
  end
  return list
end
local actors=present()
T.check(actors[10446] and actors[10447] and not actors[10448],"only this show's visitors stand in the lobby")
local lines
local function run()
  lines={}
  for _=1,6000 do
    if not game.script then break end
    assert(not game.scriptError,game.scriptError)
    if game.mode=="dialogue" or game.mode=="services" then
      if game.mode=="dialogue" then lines[#lines+1]=table.concat(game.page," ")
      else lines[#lines+1]=game.service.title end
      if game.service and game.service.outfit then game:press("start")
      else game:keypressed("z") game:keyreleased("z") end
    elseif game.mode=="confirm" then game:press("a")
    end
    game:update(1/60)
  end
  assert(not game.script and not game.scriptError,game.scriptError or "script did not end")
  lines=table.concat(lines," ")
end
local function talk(script)
  for _,a in ipairs(game.field:actors(p)) do
    if a.script==script then p.x,p.y,p.dir=a.x,a.y+1,"up" end
  end
  game:interact()
  run()
end
talk(10446)
T.check(lines:find("Rigid Shield",1,true) and lines:find("Prop Case",1,true),"a visitor hands over a Prop")
T.check(Records.owns(state,44) and not state.fans[1].gift,"the gift goes into the Prop Case once")
talk(10446)
T.check(not lines:find("Rigid Shield",1,true) and #lines>0,"the visitor only talks afterwards")
talk(1)
T.check(Records.owns(state,55),"the owner rewards five wins with a Crown")
talk(9)
T.check(lines:find("totally cute",1,true) and lines:find("The elegant Prop",1,true),"the stylist describes the outfit")

state.fans[2].gift,state.fans[2].prop=true,85
local stage={show=2,player=1,mon=p.party[1],trainers={[0]="Eugene",[2]="Hudson",[3]="Gilda"},
  actors={[0]={species=504,props={}},{species=499,props={[7]={id=28,angle=910},[8]={id=3}}},{species=538,props={}},{species=548,props={}}}}
local result={scores={[0]=20,104,75,31},styles={[0]=0,1,4,2},order={1,2,3,0},player=1}
state.photo=Records.photo(stage,result,{year=2026,month=12,day=29})
T.check(state.photo.cast[2].top and not state.photo.cast[1].top and state.photo.cast[2].worn[1].slot==7,"photo cast")
T.check(state.photo.cast[2].worn[1].angle==910 and state.photo.cast[2].worn[2].angle==nil,"a turned Prop keeps its angle")
T.check(Records.valid(state),"a photo with and without angles")
state.photo.cast[2].worn[2].angle=2731
T.check(not Records.valid(state),"an angle the ring can't give")
state.photo.cast[2].worn[2].angle=nil
local Performance=require("src.core.game5.activities.MusicalPerformance")
local place,seen
local photo=state.photo
local play=Performance.play
Performance.play=function(_,_,cast)
  cast:dress(cart:member("a/0/4/5",101),cast.outfit)
  place,stage=cast.player,cast
  result={scores={[0]=20,31,75,31},styles={[0]=0,1,4,2},order={2,1,3,0},player=place}
  result.scores[place]=104
  for i=4,2,-1 do
    if result.order[i]==place then table.remove(result.order,i) table.insert(result.order,1,place) end
  end
  return result
end
game:event(function(g)
  local trouble=require("src.core.game5.activities.Musical").perform(g,state,2,1)
  seen={map=p.map,x=p.x,trouble=trouble}
end)
run()
Performance.play=play
T.check(state.photo~=photo and state.photo.show==2,"the photo goes up before the review")
state.photo=photo
T.check(not seen.trouble and seen.map=="zone:78" and seen.x==8+2*place,"the player waits in their place behind the stage")
local rival=stage.trainers[place==0 and 1 or 0]
T.check(lines:find("Welcome to the musical",1,true) and lines:find("Metro will participate",1,true)
  and lines:find(rival.." will participate",1,true),"the owner introduces the cast before Dress Up")
T.check(lines:find("everyone is ready",1,true),"the owner calls everyone to the stage")
T.check(lines:find("very exciting moments",1,true) and lines:find("Metro's Pokémon was the lead role",1,true),
  "the owner reviews the show")
local last=stage.trainers[result.order[4]]
T.check(lines:find(last.."'s Dress Up",1,true)<lines:find("Metro's Dress Up",1,true),"last place comes first")
for i,flag in ipairs({670,671,672,673,674,752,753,754,755,756}) do
  T.eq(p.flags[flag]==true,state.fans[i].type==4,"place "..i.." in the lobby")
end

game:place({map="zone:77",x=14,y=12,dir="up"})
local Persistence=require("src.core.game5.Persistence")
assert(Persistence.write(game))
local loaded=assert(Persistence.read(game)).services.activities
T.check(Records.owns(loaded,44) and loaded.fans[2].gift and loaded.photo.cast[2].worn[1].id==28
  and loaded.photo.cast[2].worn[1].angle==910
  and loaded.wins==5,"Props, visitors and photo survive a reload")
p.x,p.y,p.dir=14,2,"up"
game:interact()
run()
T.check(lines:find("Musical Photo",1,true) and lines:find("Forest Stroll",1,true),"the lobby frame shows the photo")
local Photo=require("src.core.game5.activities.MusicalPhoto")
local Services=require("src.core.game5.menu.Services")
local show=Services.open
Services.open=function(_,_,screen) return screen end
local tip=Photo.open(game,state.photo).cast[2].props[7].tip
Services.open=show
T.check(math.abs(tip+910*math.pi/32768)<1e-9,"the Prop is turned in the photo")
state.photo=nil
game:interact()
run()
T.check(lines:find("You can hang Musical Photos",1,true) and not lines:find("Forest Stroll",1,true),"an empty frame")
T.finish()
