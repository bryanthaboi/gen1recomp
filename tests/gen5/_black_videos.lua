-- Battles of the Subway that end, with the answers of a seed, for tests of
-- Battle Videos. g needs its cart, battle, text and player.
local Recording=require("src.core.game5.battle.Recording")
local Subway=require("src.core.game5.activities.Subway")
local Videos={}

-- Count each choice once, including switches that take several presses
-- to confirm SHIFT or back out after a refusal.
function Videos.settle(b)
  local n=0
  for _=1,40000 do
    if b.result then return b.result end
    if b.mode=="message" then b:press("start")
    elseif b.mode=="party" and b.roster.line then
      b:press("a")
      if b.roster.page=="menu" then b:press("b") end
    elseif b.mode=="party" and b.roster.page=="menu" then
      b:press("a")
    else
      n=n+1
      b.cursor=b.mode=="commands" and (n%7==0 and 3 or 1) or n%b.count+1
      b:press(n%11==0 and "b" or "a")
    end
  end
  error("battle did not end at "..tostring(b.mode))
end

function Videos.make(g,seed,platform,car,name)
  math.randomseed(seed)
  local p,mine=g.player,g.player.party
  p.party={}
  for i=1,platform==67 and 3 or platform==69 and 4 or 2 do p.party[i]=g.battle:mon(({500,642,245,243,497,503,31})[(seed+i)%7+1],50) end
  local function foe(id) return assert(Subway.opponent(g,id,platform,math.random)) end
  local options={facilityTrainer=foe(20+seed%60)}
  if platform==71 then
    options.facilityPartner=foe(90+seed%20)
    local partner=assert(Subway.partner(g,p.party,1))
    options.allyTrainer=Subway.trainer(g,partner.id,platform)
    options.allyTrainer.party=partner.party
  end
  local real=p.name
  p.name=name or real
  options.tape=Recording.start(p,platform,car or 1,options)
  p.name=real
  assert(g.battle:begin(g.player,"trainer",options))
  Videos.settle(g.battle)
  p.party=mine
  g.battle.result=nil
  assert(options.tape.done,"a battle that ends")
  return options.tape.done
end

-- Which Pokemon a list shows, by side.
function Videos.cast(video)
  local all,four={},video.partner~=nil
  local sides=four and {video.party,video.partner.party,video.foe.party,video.second.party} or {video.party,video.foe.party}
  for side,party in ipairs(sides) do
    for i,mon in ipairs(party) do all[(side-1)*(four and 3 or 6)+i]={species=mon.id,form=mon.form or 0} end
  end
  return all,four
end

return Videos
