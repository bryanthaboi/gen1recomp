local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path then
  print("Black facility battle skipped (set BLACK_ROM)")
  return
end
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local b=require("src.core.game5.Battle").new(cart)
local p={name="Test",money=50,balls=5,potions=1,party={},seen={},stage=0,inventory={}}
local function advance()
  for _=1,50 do
    if b.mode~="message" then return end
    if b.facility and b.effect then
      local kind=b.effect.kind
      assert(kind~="prize" and kind~="level" and kind~="exp" and kind~="learn",kind)
    end
    b:press("start")
  end
  error("battle did not reach a choice")
end
local function finish()
  for _=1,24 do
    advance()
    if b.result then break end
    b:press("a")
  end
  T.eq(b.result,"win","battle resolved")
end
for format=0,1 do
  local opponent={id=9999,name="Guest",class=2,quotes={},format=format,party={}}
  local start={}
  for i=1,format+1 do
    local mon=b:mon(501,50)
    mon.moves={{id=129,pp=b:move(129).pp}}
    p.party[i],start[i]=mon,mon.exp
    opponent.party[i]=b:mon(504,5)
  end
  T.check(b:begin(p,"trainer",{facilityTrainer=opponent}),"injected trainer accepted")
  T.eq(b.trainer,opponent.name,"use facility name outside ordinary trainer bank")
  T.eq(b.format,format,"facility format")
  advance()
  b:press("left")
  b:press("a")
  T.eq(b.mode,"commands","facility bag disabled")
  b:press("up")
  finish()
  T.eq(p.money,50,"no prize")
  T.eq(next(p.seen),nil,"no dex entries")
  for i,mon in ipairs(p.party) do T.eq(mon.exp,start[i],"no experience") end
end

local old=p.party[1].exp
b:begin(p,"trainer",{trainerId=1})
advance()
b:press("left")
b:press("a")
T.eq(b.mode,"bag","ordinary trainer restores bag")
b:press("b")
finish()
T.check(p.money>50 and p.party[1].exp>old and next(p.seen),"ordinary trainer restores rewards")
T.finish("Black facility battle")
