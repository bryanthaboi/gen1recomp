-- Who came where in an event, and what it is worth.
local Data=require("src.core.game4.pokeathlon.Data")
local Scores={}

-- results[team] is each team's result, 1 to 4. Returns places in order: a list
-- of {team,score,rank} with ranks from 0. Equal results share a rank and the
-- next one is that much lower (PokeathlonCourseScoreList_Rank).
function Scores.rank(results,lowest)
  local list={}
  for team=1,#results do list[team]={team=team,score=results[team]} end
  table.sort(list,function(a,b)
    if a.score~=b.score then
      if lowest then return a.score<b.score end
      return a.score>b.score
    end
    return a.team<b.team
  end)
  for i,entry in ipairs(list) do
    entry.rank=i>1 and entry.score==list[i-1].score and list[i-1].rank or i-1
  end
  return list
end

-- The points of each event, before the most of 200. Goal Roll goes by places.
local worth={
  [0]=function(s) return 11500/(s/30) end, -- the three times in ticks
  function(s) return s*3 end, function(s) return s*3 end, function(s) return s end,
  function(s) return 150-120/(1+s*0.08) end, function(s) return s/3.5 end, function(s) return s/1024*10 end,
  function(s) return s*1.5 end, function(s) return s*3 end,
}
function Scores.points(cart,event,places)
  for _,entry in ipairs(places) do
    local n
    if event==9 then
      local prizes,sharing=Data.reader(cart,"pokeathlon.rankPoints"),0
      for _,other in ipairs(places) do if other.rank==entry.rank then sharing=sharing+1 end end
      n=prizes.u8(math.min(3,entry.rank+sharing-1))+entry.score*5
    else n=worth[event](entry.score) end
    entry.points=math.max(0,math.min(200,math.floor(n)))
  end
  return places
end

-- The medal of a total: 2 gold, 1 silver, 0 bronze.
function Scores.medal(total) return total>=450 and 2 or total>=420 and 1 or 0 end

return Scores
