-- Two games in one process that fight each other.
local Duel=require("src.core.game4.battle.Duel")
local Exchange=require("src.battle.duel.Exchange")
local Fight=require("src.core.game4.frontier.Fight")
local Video=require("tests.gen4.support.video")
local Pair={}

function Pair.wires()
  local a,b={},{}
  local function wire(out,into)
    return {send=function(_,text) out[#out+1]=text end,take=function(self)
      if into[1] then return table.remove(into,1) end
      return nil,self.closed
    end}
  end
  return wire(a,b),wire(b,a)
end

-- teams are lists of entries. teams[1] belongs to seat 0.
function Pair.new(cart,teams,seed,double)
  local wires={Pair.wires()}
  local out={wires=wires}
  for seat=0,1 do
    local records={assert(Duel.team(cart,teams[seat+1])),assert(Duel.team(cart,teams[2-seat]))}
    local own=Fight.loan({name="P"..seat,sprite=0,trainerId=1,settings={1,1,0}},records[1])
    local b=Duel.make(cart,own,{trainer=Duel.rival(cart,"P"..(1-seat),1,records[2]),double=double,seed=seed,
      exchange=Exchange.new(wires[seat+1],seat)},function() end)
    b.said={}
    local display=b._display
    function b:_display(text,...) self.said[#self.said+1]=tostring(text) return display(self,text,...) end
    out[seat+1]=b
  end
  return out
end

-- Both take turns until both are over. step makes a choice for one of them.
function Pair.run(pair,step,most)
  for _=1,most or 200000 do
    local busy=false
    for i,b in ipairs({pair[1],pair[2]}) do
      if b.phase~="done" then
        busy=true
        if b.phase=="choose" then (step or Video.step)(b,i-1) else b:update(4) end
      end
    end
    if not busy then return true end
  end
  return false
end

return Pair
