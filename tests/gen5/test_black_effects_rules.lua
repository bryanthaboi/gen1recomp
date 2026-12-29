-- Isolated action state, with optional read-only checks of cartridge rows.
local T=require("tests.harness").suite("Black move effects")
local R=require("src.core.game5.battle.Rules")
local function member(id)
  return {id=id,ability=1,level=30,hp=96,maxHp=96,moves={},iv=31}
end
local hero,foe=member(501),member(504)
local rows={}
local function row(id,e,kind,power)
  rows[id]={id=id,effect=e,category=power and 1 or 0,kind=kind or 0,power=power or 0,accuracy=100}
  return rows[id]
end
local b={hero=hero,foe=foe,p={party={hero}},foes={foe},used={[hero]=true},data={},
  stages={[hero]={},[foe]={}},notify=function() end,say=function() end,
  label=function() return "" end,msg=function() return "" end}
function b:move(id) return assert(rows[id]) end
function b.data:personal(id) return {kind=id==568 and 3 or 0,weight=60} end
function b.data:stat() return 100 end
function b.data:item(id) if id==220 then return {id=id,effect=55} end end
local function slot(id,pp) return {id=id,pp=pp or 3} end
local function use(m) return R.effects(b,hero,foe,m) end
local function cast(s) return R.prepare(b,hero,foe,s) end
local function power(m) return R.power(b,hero,foe,m,1) end
local function reset()
  b.stages={[hero]={},[foe]={}}
  hero.hp,foe.hp,hero.status,foe.status,hero.item,hero.ability=96,96,nil,nil,nil,1
  R.reset(b)
end

reset()
local tackle=row(33,0,0,50)
local fly=row(19,155,2,90)
local beam=row(63,80,0,150)
local s=slot(19,1)
T.eq(cast(s),nil,"first turn charges")
T.eq(R.forced(b,hero),s,"hold original slot even at zero PP")
T.check(not R.accurate(b,foe,hero,tackle),"in flight")
T.eq(R.power(b,foe,hero,row(16,149,2,40),1),80,"Gust in flight")
T.eq(cast(s),fly,"release")
T.eq(s.pp,0,"single debit")
T.eq(R.forced(b,hero),nil,"release before accuracy")
s=slot(19)
cast(s)
hero.status,hero.sleepTurns=2,1
T.eq(cast(s),nil,"sleep cancels charge")
T.eq(R.forced(b,hero),nil,"no charge after sleep")
T.eq(s.pp,2,"no extra debit on cancellation")
reset()
hero.item=220
s=slot(63)
T.eq(cast(s),beam,"attack")
T.eq(R.prepare(b,hero,foe,s,true),beam,"same spread action")
T.eq(s.pp,2,"one PP per spread")
T.check(not R.canUse(b,hero,slot(33)),"choice locked")
R.afterHit(b,hero,foe,beam,1)
T.eq(R.forced(b,hero),s,"recharge")
T.eq(cast(s),nil,"skip one action")
T.eq(R.forced(b,hero),nil,"recharge cleared")
T.eq(s.pp,2,"no PP for recharge")
T.eq(R.hits(b,hero,tackle),1,"synthetic row without hit count")
T.eq(R.hits(b,hero,{hits=34}),2,"fixed pair")
hero.ability=92
T.eq(R.hits(b,hero,{hits=82}),5,"Skill Link")

reset()
local sub=row(164,79)
T.check(R.effects(b,foe,hero,sub),"create substitute")
T.eq(foe.hp,72,"substitute cost")
local hit=row(34,6,0,85)
hit.ailment,hit.chance=1,100
T.eq(R.damage(b,hero,foe,hit,30),0,"substitute absorbs entire strike")
R.afterHit(b,hero,foe,hit,0)
T.eq(foe.status,nil,"secondary blocked on breaking hit")
T.eq(R.damage(b,hero,foe,hit,10),10,"next strike hits")
R.afterHit(b,hero,foe,hit,10)
T.eq(foe.status,1,"secondary reaches target")
T.eq(R.damage(b,hero,foe,row(206,101),999),71,"False Swipe")
T.eq(R.damage(b,hero,foe,row(69,87),999),30,"level damage")
T.eq(power(row(67,196,1,1)),20,"light target")
T.eq(power(row(512,317,2,55)),110,"Acrobatics")
hero.status=1
T.eq(power(row(263,169,0,70)),140,"Facade")
hero.status=nil
hero.hp=1
T.eq(power(row(175,99,0,1)),200,"Flail")
hero.hp=96
T.check(use(row(240,136)),"rain")
T.eq(power(row(55,0,10,40)),60,"rain water")
T.eq(power(row(52,0,9,40)),20,"rain fire")
local ball=row(311,203,0,50)
local action=cast(slot(311))
T.eq(action.kind,10,"Weather Ball type")
T.eq(power(action),150,"Weather Ball power")
T.eq(ball.kind,0,"cached row unchanged")
for i=1,5 do R.tick(b) end
T.eq(b.weather,nil,"weather expires")
use(row(241,137))
local solar=row(76,151,11,120)
T.eq(cast(slot(76)),solar,"sun skips charging")

reset()
use(row(281,187))
R.residual(b,foe)
T.eq(foe.status,nil,"delayed drowsiness")
R.residual(b,foe)
T.eq(foe.status,2,"Yawn")
foe.status,foe.sleepTurns=nil,nil
use(row(269,175))
T.check(not R.canUse(b,foe,slot(164)),"Taunt blocks status")
for i=1,3 do R.residual(b,foe) end
T.check(R.canUse(b,foe,slot(164)),"Taunt expires")
R.prepare(b,foe,hero,slot(33))
row(383,242)
T.eq(cast(slot(383)),tackle,"Copycat")
row(102,82)
s=slot(102)
T.check(use(cast(s)),"Mimic records last move")
T.eq(cast(s),tackle,"volatile copied move")
T.eq(s.id,102,"no party move replacement")
T.eq(s.pp,2,"separate PP for copied move")
use(row(212,106))
T.check(R.trapped(b,foe),"Mean Look")
use(row(46,28))
local out,flee=R.switchRequest(b)
T.check(out==foe and flee,"forced switch")
T.eq(R.switchRequest(b),nil,"consume once")
R.afterHit(b,hero,foe,row(369,228),10)
out,flee=R.switchRequest(b)
T.check(out==hero and not flee,"pivot")
reset()
b.stages[hero][2]=2
use(row(226,127))
R.switchRequest(b)
b.stages[hero]={}
R.enter(b,hero)
T.eq(b.stages[hero][2],2,"Baton Pass stages")
local spikes=row(191,112)
for i=1,3 do T.check(use(spikes),"Spikes layer "..i) end
T.check(not use(spikes),"layer cap")
use(row(446,266))
use(row(390,249))
use(rows[390])
R.enter(b,foe)
T.eq(foe.hp,60,"hazards on entry")
T.eq(foe.status,6,"two Toxic Spikes")
R.afterHit(b,foe,hero,row(229,129),1)
foe.hp,foe.status=96,nil
R.enter(b,foe)
T.eq(foe.hp,96,"Rapid Spin clears hazards")
T.eq(foe.status,nil,"Rapid Spin clears Toxic Spikes")

reset()
local bide=row(117,26,0,1)
s=slot(117)
T.eq(cast(s),nil,"Bide starts storing")
R.afterHit(b,foe,hero,tackle,7)
R.tick(b)
T.eq(cast(R.forced(b,hero)),nil,"second Bide turn")
R.afterHit(b,foe,hero,tackle,4)
R.tick(b)
T.eq(cast(R.forced(b,hero)),bide,"Bide released")
T.eq(R.damage(b,hero,foe,bide,1),22,"twice the actual damage")
T.eq(s.pp,2,"Bide one debit")
local counter=row(68,89,1,1)
T.eq(cast(slot(68)),nil,"Counter ignores previous turn")
R.afterHit(b,foe,hero,tackle,12)
T.eq(cast(slot(68)),counter,"Counter physical")
T.eq(R.damage(b,hero,foe,counter,1),24,"Counter damage")
local assist=row(274,180)
T.eq(cast(slot(274)),nil,"Assist without partner fails")
b.p.party[2]={moves={slot(assist.id),slot(33)}}
T.eq(cast(slot(274)),tackle,"Assist cannot call itself")
T.eq(b.p.party[2].moves[2].pp,3,"Assist preserves partner PP")
local incinerate=row(510,314,9,30)
foe.item=155
R.afterHit(b,hero,foe,incinerate,10)
T.eq(foe.item,nil,"Incinerate removes berry")
foe.item=220
R.afterHit(b,hero,foe,incinerate,10)
T.eq(foe.item,220,"Incinerate leaves non-berry")

local path=os.getenv("BLACK_ROM")
if path then
  local file=assert(io.open(path,"rb"))
  local cart=require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()
  local Battle=require("src.core.game5.Battle")
  local live=Battle.new(cart)
  local a,d=live:mon(501,20,15),live:mon(504,50,15)
  a.ability=99 -- No Guard removes the miss roll from the action test.
  live.hero,live.foe,live.used,live.stages=a,d,{[a]=true},{[a]={},[d]={}}
  live.p,live.foes={party={a},noScene=true},{d}
  R.reset(live)
  T.eq(R.hits(live,a,live:move(24)),2,"cartridge Double Kick")
  T.eq(R.hits(live,a,live:move(33)),1,"cartridge Tackle")
  local function strike(attacker,defender,slot)
    local co=coroutine.create(function() live:attack(attacker,defender,slot) end)
    local hits=0
    repeat
      local ok,err=coroutine.resume(co)
      assert(ok,err)
      if coroutine.status(co)~="dead" and live.effect and live.effect.kind=="hit" then hits=hits+1 end
    until coroutine.status(co)=="dead"
    return hits
  end
  s=slot(24)
  T.eq(strike(a,d,s),2,"two distinct hits")
  T.eq(s.pp,2,"one PP for Double Kick")
  strike(d,a,slot(164))
  T.check(live.stages[d].substitute,"cartridge Substitute")
  strike(a,d,slot(63))
  T.check(R.forced(live,a),"Hyper Beam into substitute")
  strike(a,d,R.forced(live,a))
  T.eq(R.forced(live,a),nil,"recharge text and release")
  s=slot(117)
  strike(a,d,s)
  local before=a.hp
  strike(d,a,slot(49))
  local taken=before-a.hp
  strike(a,d,s)
  local previous=d.hp
  live.stages[d].substitute=nil
  strike(a,d,s)
  T.eq(previous-d.hp,2*taken,"cartridge Bide")
  local seen={}
  for _,id in ipairs({1,2,85,9,10,8,11,53,59}) do
    for _,mon in ipairs(live.data:trainer(id).party) do
      for _,known in ipairs(mon.moves) do
        local m=live:move(known.id)
        seen[m.effect]=true
        T.check(R.hits(live,a,m)>=1,"trainer "..id.." move "..m.id)
      end
    end
  end
  local effects={}
  for e in pairs(seen) do effects[#effects+1]=e end
  table.sort(effects)
  print("Sampled trainer effects (hit-count check only) "..table.concat(effects,","))
  -- Keep the remaining dispatch gaps inspectable as data changes. Generic
  -- damage or stat changes alone cannot prove a special condition works.
  local dispatch={}
  for _,e in ipairs({0,7,9,25,26,28,29,35,37,39,40,41,42,44,65,79,80,82,84,86,87,88,89,
      90,91,99,101,104,106,111,112,113,114,115,116,121,123,124,126,127,129,130,132,135,
      136,137,143,144,145,147,149,151,152,154,155,164,165,169,171,175,180,181,185,186,187,
      189,190,196,203,217,219,221,225,227,228,230,231,235,236,237,242,245,249,251,252,255,
      256,257,259,260,261,263,266,272,283,291,293,304,305,310,313,314,317,331,332,337}) do
    dispatch[e]=true
  end
  local gaps={}
  for id=1,cart:archive("a/0/2/1").count-1 do
    local m=live:move(id)
    if not dispatch[m.effect] and not (m.id==116 or m.id==346) and
      (m.category==0 and #m.changes==0 and m.heal==0 and (m.ailment==0 or m.ailment>6)
      or m.category~=0 and m.power<=1) then gaps[#gaps+1]=id end
  end
  print("Status or low-power moves without specialized dispatch (IDs) "..table.concat(gaps,","))
end
T.finish()
