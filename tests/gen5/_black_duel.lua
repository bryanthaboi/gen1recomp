-- Two games of Black in one process that fight each other.
local Battle=require("src.core.game5.Battle")
local Duel=require("src.core.game5.battle.Duel")
local Exchange=require("src.battle.duel.Exchange")
local Pair={}

function Pair.wires()
  local a,b={},{}
  local function wire(out,into)
    return {out=out,sent=0,send=function(self,text) self.sent=self.sent+1 out[#out+1]=text end,
      take=function(self)
        if #into>0 then return table.remove(into,1) end
        return nil,self.closed
      end}
  end
  return wire(a,b),wire(b,a)
end

local function copy(t)
  if type(t)~="table" then return t end
  local out={}
  for k,v in pairs(t) do out[k]=copy(v) end
  return out
end
Pair.copy=copy

-- teams[1] belongs to seat 0. pick(b,seat) answers a prompt.
function Pair.new(cart,teams,seed,format)
  local wires={Pair.wires()}
  local out={wires=wires}
  for seat=0,1 do
    local b=Battle.new(cart)
    local rival={id=0,name="P"..(1-seat),class=2,quotes={},party=copy(teams[2-seat]),format=format}
    b:begin({name="P"..seat,gender="boy",party=copy(teams[seat+1])},"trainer",
      Duel.options(Exchange.new(wires[seat+1],seat),seed,rival,format))
    b.said={}
    out[seat+1]=b
  end
  return out
end

function Pair.run(pair,pick,most)
  for step=1,most or 200000 do
    local busy=false
    for seat=0,1 do
      local b=pair[seat+1]
      if not b.result then
        busy=true
        if b.mode=="wait" then b.duel:poll(b)
        elseif b.mode=="message" then
          b.said[#b.said+1]=b.message
          b:advance()
        else b:advance(pick(b,seat)) end
        if b.result then pair.wires[2-seat].closed="gone" end
      end
    end
    if not busy then return step end
  end
end

return Pair
