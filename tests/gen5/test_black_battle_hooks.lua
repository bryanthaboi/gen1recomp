-- Input-level contracts between Battle and the rule, reward and item readers.
-- Use fresh records for every encounter and keep all progress in memory.
local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path then
  print("Black battle integration skipped (set BLACK_ROM)")
  return
end
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
local b=require("src.core.game5.Battle").new(cart)
local p={name="Test",seen={},caught={},party={},stage=0,inventory={[1]=1},balls=2,potions=1}

local function moves(mon,...)
  mon.moves={}
  for _,id in ipairs({...}) do mon.moves[#mon.moves+1]={id=id,pp=b:move(id).pp} end
end
local function advance(...)
  for _,key in ipairs({...}) do b:press(key) end
  local hits=0
  for _=1,100 do
    if b.mode~="message" then return hits end
    local effect=b.effect
    if effect and effect.kind=="hit" and effect.source==b.hero then hits=hits+1 end
    b:press("start")
  end
  error("failed to return to a battle choice")
end
local function wild(level)
  b:heal(p)
  assert(b:begin(p,"wild",{species=504,level=level}))
  moves(b.foe,43)
  advance()
end

local hero=b:mon(501,30,31)
local reserve=b:mon(506,25)
p.party={hero,reserve}
wild(5)
b:press("left")
b:press("a")
b:press("right")
b:press("a")
b:press("a")
b:press("a")
T.eq(b.effect.ballId,1,"throw displays the ball just spent")
T.eq(b.ballId,4,"next stack selected when stock empties")
T.eq(b:ballCount(),2,"next stack size for the Bag panel")
advance()

hero.item=220
moves(hero,33,55)
wild(70)
advance("a","a")
T.check(not b:canUse(hero,hero.moves[2]),"choice lock blocks other slots")
advance("right","a","right","a","a")
advance("right","a","right","a","a")
T.check(b.hero==hero and b:canUse(hero,hero.moves[2]),"switch resets lock")

hero.item=nil
b:begin(p,"trainer",{trainerId=1})
advance()
b.opponent.items={17}
b.foe.hp=1
moves(hero,43)
moves(b.foe,33)
local before=hero.hp
advance("a","a")
T.eq(b.opponent.items[1],0,"trainer item consumed")
T.check(b.foe.hp>1 and hero.hp==before,"trainer heal replaces move")

moves(hero,24,19,369)
wild(70)
T.eq(advance("a","a"),2,"two hits from one command")
T.eq(hero.moves[1].pp,b:move(24).pp-1,"one PP per move")
hero.ability=99 -- No Guard prevents a random miss on release.
T.eq(advance("a","right","a"),1,"charge and release without a second command")
T.eq(hero.moves[2].pp,b:move(19).pp-1,"no second debit for release")
hero.ability=nil
wild(20)
b.foe.ability=5 -- Sturdy keeps the slower opponent alive even on a critical hit.
moves(b.foe,33)
advance("a","down","a")
T.eq(b.mode,"party","pivot requests reserve")
advance("a","a")
T.eq(b.hero,reserve,"pivot brings in selected member")
T.check(hero.hp==hero.maxHp and reserve.hp<reserve.maxHp,"pending attack follows pivot")

-- Both leads try to force a switch. Only the faster one should act.
local lead,other=b:mon(504,5),b:mon(506,5)
moves(hero,46,33)
moves(lead,46)
moves(other,43)
local trainer={id=1,name="Guest",quotes={},class=2,party={lead,other}}
assert(b:begin(p,"trainer",{facilityTrainer=trainer}))
advance()
advance("a","a")
T.check(b.foe==other and b.hero==hero,"forced replacement forfeits queued move")
T.eq(lead.moves[1].pp,b:move(46).pp,"benched lead keeps PP")
advance("a","right","a")
T.check(b.foe==lead and b.mode=="commands","earlier reserve still available")
advance("a","right","a")
T.eq(b.result,"win","win after all reserves faint")

wild(5)
b.stages[hero].trapper=b.foe
advance("down","a")
T.check(b.turn==1 and b.mode=="commands","trapped escape costs no turn")
advance("right","a","right","a","a")
T.eq(b.roster.line,b:msg(18,88,b:label(hero)),"trap blocks voluntary switching")
advance("a","b","b","b")
T.eq(b.mode,"commands","and leaves the way back")
advance("a","a")
T.eq(b.result,"run","forcing the wild target out ends the encounter")

T.finish("Black battle integration")
