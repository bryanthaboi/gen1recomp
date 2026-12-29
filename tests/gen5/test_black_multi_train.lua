-- Prepared profiles and memory-only saves. Board through the platform
-- attendant, fight with the real battle scripts and reload in between.
local path=os.getenv("BLACK_ROM")
if not path then print("Black Multi Train skipped (set BLACK_ROM)") return end
love=require("tests.love_stub")
require("tests.gen5._black_entry")
love.audio=nil
local T=require("tests.harness")
local Services=require("src.core.game5.Services")
local Subway=require("src.core.game5.activities.Subway")
local Persistence=require("src.core.game5.Persistence")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local p=require("src.core.game5.Profile").new()
local g={player=p,cart=cart,field=require("src.core.game5.Field").new(cart),
  battle=require("src.core.game5.Battle").new(cart),text=require("src.core.game5.Text").new(cart)}
local state={points=0,best={},shows={}}
p.name,p.stage,p.starter="Metro",5,498
for _,id in ipairs({500,642,245}) do p.party[#p.party+1]=g.battle:mon(id,65) end
Services.visit(g)
p.services.activities=state

local walks=require("tests.gen5._black_scenes")(g)
function g:ask(line) self.asked=line return true end
function g:say(line) self.lines[#self.lines+1]=line end
-- Pick the first move and the first choice until the battle settles.
local function settle(b)
  for _=1,20000 do
    if b.result then return b.result end
    if b.mode=="message" then b:press("start") else b.cursor=1 b:press("a") end
  end
  error("battle did not end")
end
function g:fight(kind,options)
  self.last=options
  assert(self.battle:begin(self.player,kind,options))
  if self.setup then self.setup(self.battle) end
  if self.outcome then return self.outcome end
  return settle(self.battle)
end
local function board(id,choices)
  p.map,p.x,p.y,p.dir="zone:"..id,12,16,"up"
  Services.visit(g)
  g.lines,g.last={},nil
  local co=coroutine.create(function() return Services.interact(g,"actor",12,15) end)
  local ok,handled=coroutine.resume(co)
  if ok and g.service and g.service.rows[1]==g.text:get(9,47,true) then ok,handled=coroutine.resume(co,1) end
  for _,choice in ipairs(choices) do
    assert(ok,handled)
    assert(g.service and g.service.rows[choice],g.lines[#g.lines] or "missing desk choice")
    g.rows=g.service.rows
    ok,handled=coroutine.resume(co,choice)
  end
  assert(ok,handled)
  assert(handled and coroutine.status(co)=="dead","incomplete platform interaction")
end
local function reload()
  p=assert(Persistence.read(g))
  g.player=p
  state=p.services.activities
end
local function said(part)
  for _,line in ipairs(g.lines) do if line:find(part,1,true) then return true end end
  return false
end

-- Member 882 of a/0/5/7. The partner joins from any side of the attendant.
do
  local Platform=require("src.core.game5.activities.SubwayPlatform")
  p.map="zone:71"
  for _,s in ipairs({{12,14,11,14,"left","down"},{12,16,11,16,"left","up"},{11,15,10,15,"left","right"},{13,15,13,16,"down","left"}}) do
    p.x,p.y,p.dir=s[1],s[2],"up"
    Platform.approach(g)
    local walk=walks[#walks]
    T.check(walk.partner.x==s[3] and walk.partner.y==s[4] and p.dir==s[5],"partner walks up beside "..s[1]..","..s[2])
    Platform.turnBack(g)
    T.eq(p.dir,s[6],"the player turns back to the attendant")
    Platform.board(g,true)
    walk=walks[#walks]
    T.check(walk.player.x==16 and walk.player.y==13 and walk.player.hidden
      and walk.partner.x==16 and walk.partner.y==13 and walk.partner.hidden
      and walk[0].x==17 and walk[0].y==15,"everyone reaches the train")
    T.check(p.x==s[1] and p.y==s[2] and not g.field.animation,"the save stays beside the attendant")
  end
  local met
  Platform.leave(g,true,function() met=walks[#walks] met=met.partner.x..","..met.partner.y end)
  T.check(met=="10,15" and p.x==11 and p.y==15 and p.dir=="right","both walk back from the train")
  T.check(walks[#walks-1].partner.hidden and not g.field.animation,"the partner leaves")
end

-- Partners follow the player's gender and the chosen style.
for _,gender in ipairs({"boy","girl"}) do
  p.gender=gender
  for style=1,3 do
    local team=assert(Subway.team(g.battle.data,p,71,{1,2}))
    local partner=assert(Subway.partner(g,team,style))
    T.eq(partner.id,(gender=="girl" and 300 or 303)+style,gender.." partner "..style)
    T.eq(#partner.party,2,"two Pokémon each")
    for _,mon in ipairs(partner.party) do
      T.check(mon.id~=500 and mon.id~=642 and mon.iv==31 and mon.level==50,"partner keeps clear of the player's species")
    end
  end
end
p.gender="boy"

-- Turning the partner down leaves the platform as it was.
p.party[1].hp=9
local co=coroutine.create(function() return Services.interact(g,"actor",12,15) end)
p.map,p.x,p.y,p.dir="zone:71",12,16,"up"
g.lines={}
coroutine.resume(co)
coroutine.resume(co,1)
coroutine.resume(co,1)
coroutine.resume(co,2)
coroutine.resume(co,nil)
T.check(coroutine.status(co)=="dead" and not state.run and not g.last,"declined partner")
T.check(said(g.text:get(9,66,true):match("^[^\n{]+")),"cartridge greeting")

g.outcome="run"
board(71,{1,2,2})
local first=g.last
T.check(first.facilityTrainer and first.facilityPartner and first.allyTrainer,"four trainers")
T.eq(first.allyTrainer.id,305,"defensive Hilda")
T.check(first.facilityTrainer.id~=first.facilityPartner.id,"two opponents")
local seen={}
for _,mon in ipairs(first.facilityTrainer.party) do seen[mon.id]=true end
for _,mon in ipairs(first.facilityPartner.party) do T.check(not seen[mon.id],"opponents share no species") end
reload()
T.check(state.run and state.run.wins==0 and state.met,"challenge survives the interruption")
g.outcome="win"
board(71,{2})
T.eq(g.last.facilityTrainer.id,first.facilityTrainer.id,"same first opponent on resume")
T.same(g.last.facilityPartner.party,first.facilityPartner.party,"same second team on resume")
T.same(g.last.allyTrainer.party,first.allyTrainer.party,"same partner team on resume")
reload()
T.check(state.run.wins==1 and p.party[1].hp==9,"party untouched")

-- Broken partners must not reach a battle.
local partner=state.run.partner
state.run.partner=nil
T.check(not Services.valid(p,g.battle),"missing partner refused")
state.run.partner={id=300,party=partner.party}
T.check(not Services.valid(p,g.battle),"unknown partner refused")
state.run.partner={id=305,party={partner.party[1],state.run.team[1]}}
T.check(not Services.valid(p,g.battle),"shared species refused")
state.run.partner=partner
T.check(Services.valid(p,g.battle),"saved partner accepted")

-- Every car up to the bosses, with one payout per seven.
local pools={{1,50,51,70},{31,70,71,90},{51,110}}
local used={}
for car=2,21 do
  local group=math.ceil(car/7)
  local trainer=assert(Subway.next(g,state.run))
  local ids={trainer.id,trainer.second.id}
  if car==21 then T.same(ids,{312,311},"Emmet and Ingo")
  else
    local k=car%7==0 and 3 or 1
    for _,id in ipairs(ids) do
      assert(id>=pools[group][k] and id<=pools[group][k+1] and not used[id],"trainer "..id.." in car "..car)
      used[id]=true
    end
  end
  local before=state.points
  if car==21 then
    p.flags[0x960],p.postgame,p.credits=true,true,1
    board(71,{})
    T.check(said(g.text:get(81,7,true):match("the Super Multi Train!")),"Super Multi unlocked")
  else assert(Subway.car(g,state,trainer)) end
  assert(state.points-before==(car==21 and 10 or car%7==0 and 3 or 0),"payout after "..car)
  if car%7==0 then used={} end
end
reload()
T.check(not state.run and state.best[71]==21 and state.points==16,"line completed")

state.best[71]=20
board(72,{})
T.check(not state.run and said("only for those who beat the Multi Train"),"Super Multi needs the bosses")
state.best[71]=21
p.flags[0x960],p.postgame,p.credits=nil,false,0
board(72,{})
T.check(not state.run and said("isn't ready yet"),"Super Multi needs the story")
p.flags[0x960],p.postgame,p.credits=true,true,1
g.outcome="run"
board(72,{2,3,1})
reload()
T.eq(state.run.partner.id,304,"attacking Hilda")
state.run.wins,state.best[72]=48,48
local boss=assert(Subway.next(g,state.run))
T.same({boss.id,boss.second.id},{314,313},"Super Multi bosses")
T.check(Subway.car(g,state,boss)=="stop","interrupted boss fight")
g.outcome="win"
T.check(select(2,Subway.car(g,state,boss))==30,"30 BP for the super bosses")

-- A real fight to the end. The team goes on while the partner stands.
g.outcome=nil
state.run.wins,state.best[72]=0,49
local trainer=assert(Subway.next(g,state.run))
local team
g.setup=function(b)
  team=b.p.party
  T.check(b.partner and b.allyTrainer and #b.foes==4,"both pairs on the field")
  T.check(b.message:find(b:owner(b.partner),1,true),"both challengers named")
  for _,mon in ipairs(b.p.party) do mon.hp=0 end
  b.p.party[1].hp=1
  for _,mon in ipairs(b.foes) do mon.moves={{id=129,pp=20}} end
end
local result=Subway.car(g,state,trainer)
T.eq(team[1].hp,0,"player's side fell")
T.check(result=="win" or g.battle.allyTrainer.party[2].hp==0,"partner fought on")
g.setup=nil
T.finish("Black Multi Train")
