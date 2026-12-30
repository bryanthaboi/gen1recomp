-- Prepared profiles and memory-only saves. Exercise the real desks, data
-- and battle setup. Supply the outcomes instead of playing out each turn.
local path=os.getenv("BLACK_ROM")
if not path then print("Black Super Trains skipped (set BLACK_ROM)") return end
love=require("tests.love_stub")
require("tests.gen5._black_entry")
love.audio=nil
local T=require("tests.harness")
local Services=require("src.core.game5.Services")
local Subway=require("src.core.game5.activities.Subway")
local Persistence=require("src.core.game5.Persistence")
local Cart=require("src.import.gen5.Cart")
local file=assert(io.open(path,"rb"))
local cart=Cart.open(file:read("*a"))
file:close()
local p=require("src.core.game5.Profile").new()
local g={player=p,cart=cart,field=require("src.core.game5.Field").new(cart),
  battle=require("src.core.game5.Battle").new(cart),text=require("src.core.game5.Text").new(cart)}
local state={points=0,best={},shows={}}
p.name,p.stage,p.starter="Metro",5,498
for _,id in ipairs({500,642,245,243}) do p.party[#p.party+1]=g.battle:mon(id,65) end
p.party[1].hp,p.party[1].item=7,17
Services.visit(g)
p.services.activities=state

require("tests.gen5._black_scenes")(g)
function g:ask()
  if self.answers and #self.answers>0 then return table.remove(self.answers,1) end
  return true
end
function g:say(line) self.line=(self.line or "").."\n"..line end
function g:fight(kind,options)
  self.last=options.facilityTrainer
  assert(self.battle:begin(self.player,kind,options))
  assert(self.battle.facility and self.battle.format==self.last.format)
  self.player.party[1].item=nil
  if self.outcome=="interrupt" then error("interrupted") end
  return self.outcome or "win"
end
local function board(id,choices)
  p.map,p.x,p.y,p.dir="zone:"..id,12,16,"up"
  Services.visit(g)
  assert(g.field:tile(p,12,16)=="floor")
  g.line,g.last=nil,nil
  local co=coroutine.create(function()
    return Services.interact(g,g.field:tile(p,12,15),12,15)
  end)
  local ok,handled=coroutine.resume(co)
  if ok and g.service and g.service.rows[1]==g.text:get(9,47,true) then ok,handled=coroutine.resume(co,1) end
  for _,choice in ipairs(choices) do
    assert(ok,handled)
    assert(g.service and g.service.rows[choice],g.line or "missing desk choice")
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

-- Check all exclusion bits against the actual rule records. The test
-- cartridge can read these even when an installed cache omits the archive.
local function blocked(mask,offset,id)
  return math.floor(mask:byte(offset+math.floor(id/8)+1)/2^(id%8))%2==1
end
for _,platform in ipairs({68,70}) do
  local mask=cart:member("a/1/0/5",platform==68 and 20 or 21)
  local slots=platform==68 and {1,2,3} or {1,2,3,4}
  local original=p.party[1]
  for id=1,649 do
    p.party[1]=g.battle:mon(id,50)
    local _,err=Subway.team(g.battle.data,p,platform,slots)
    assert((err=="That species cannot enter.")==blocked(mask,10,id),"species "..id)
  end
  p.party[1]=original
  for item=1,626 do
    original.item=item
    local team=Subway.team(g.battle.data,p,platform,slots)
    assert((team==nil)==blocked(mask,92,item),"item "..item)
  end
  original.item=17
  T.check(true,"all species and item bits for "..platform)
end

-- A saved ordinary team predating eligibility checks remains usable.
local old=assert(Subway.team(g.battle.data,p,67,{1,2,3}))
old[1]=g.battle:mon(150,50)
state.run={platform=67,wins=3,team=old}
state.best[67]=3
p.map,p.x,p.y,p.dir="zone:67",12,16,"up"
assert(Persistence.write(g))
reload()
board(67,{2})
T.check(state.run.wins==4 and state.run.team[1].id==150,"existing ordinary run resumes")
g.answers={false,true}
board(67,{})
reload()
T.check(not state.run and state.best[67]==4,"retire ordinary run")
p.party[5]=g.battle:mon(150,50)
board(67,{5,2,3})
T.check(not g.last and g.line:find("three\neligible",1,true),"new ordinary entry applies the same mask")

for _,platform in ipairs({68,70}) do
  local ordinary=platform-1
  local single=platform==68
  local choices=single and {1,2,3} or {1,2,3,4}
  local boss=single and 308 or 310
  state.best[ordinary]=21
  p.flags[0x960],p.postgame,p.credits=nil,false,0
  board(platform,{})
  T.check(not state.run and g.line:find("isn't ready yet"),"requires story clear")
  p.flags[0x960],p.postgame,p.credits=true,true,1
  state.best[ordinary]=20
  board(platform,{})
  T.check(not state.run and g.line:find("only for those who beat"),"requires corresponding victory")
  state.best[ordinary]=21
  g.cart=Cart.new(function() return nil end)
  board(platform,choices)
  T.check(not state.run and g.line:find("re%-import"),"incomplete cache refuses boarding")
  g.cart=cart
  g.outcome="interrupt"
  local ok,err=pcall(board,platform,choices)
  T.check(not ok and err:find("interrupted") and p.party[1].item==17,"interruption restores originals")
  local first=g.last
  reload()
  g.outcome="win"
  board(platform,{2})
  T.check(g.last.id==first.id and first.id>=111 and first.id<=160
    and g.last.format==(single and 0 or 1),"same trainer on resume")
  T.same(g.last.party,first.party,"same opponent set on resume")
  T.check(state.run.wins==1 and p.party[1].hp==7 and p.party[1].item==17,"restored after win")
  local seed=state.run.seed
  state.run.seed=0
  T.check(not Services.valid(p,g.battle),"invalid draw refused")
  state.run.seed=seed
  state.run.team[1].item=225
  T.check(not Services.valid(p,g.battle),"restricted saved item refused")
  state.run.team[1]=g.battle:mon(150,50)
  T.check(not Services.valid(p,g.battle),"restricted saved species refused")
  reload()
  local seen={[first.id]=true}
  local pools={{111,160,161,180},{141,180,181,200},{161,200,201,220},{181,220,221,240},{201,300,201,300}}
  local rewards={5,6,7,8,9,10,30,10}
  for car=2,56 do
    local group=math.ceil(car/7)
    local pool=pools[math.min(group,5)]
    local k=car%7==0 and 3 or 1
    local trainer=assert(Subway.next(g,state.run))
    local id=trainer.id
    assert(not seen[id] and #trainer.party==#choices)
    for _,mon in ipairs(trainer.party) do
      assert(mon.iv==(id<=160 and 15 or id<=180 and 18 or id<=200 and 21 or 31))
    end
    seen[id]=true
    if car==49 then assert(id==boss)
    else assert(id>=pool[k] and id<=pool[k+1]) end
    local before=state.points
    if car==7 then
      assert(Persistence.write(g))
      local write=love.filesystem.write
      love.filesystem.write=function() return false end
      board(platform,{})
      love.filesystem.write=write
      T.check(state.points==before and state.run.wins==6 and g.line:find("Could not save"),"rollback BP")
      reload()
      T.check(state.points==before and state.run.wins==6 and state.best[platform]==6,"retain last saved streak")
    end
    if car%7==0 then
      board(platform,{})
      assert(p.map=="zone:76" and state.stop.points==rewards[group])
      assert(g.last.id==id)
      reload()
      local result=Subway.car(g,state,trainer)
      T.check(result=="stop" and state.points==before+rewards[group] and state.run.wins==car
        and state.best[platform]==car,"one award after set "..group)
      seen={}
    else
      assert(Subway.car(g,state,trainer)=="win" and state.points==before)
    end
  end
  g.outcome="lose"
  board(platform,{})
  reload()
  T.check(not state.run and state.best[platform]==56,"loss clears only current challenge")
end
T.finish("Black Super Trains")
