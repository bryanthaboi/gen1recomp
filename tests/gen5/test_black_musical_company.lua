-- BLACK_ROM=/path/to/black.nds luajit tests/gen5/test_black_musical_company.lua
-- Three games put on one Musical and hear of each other's Appeals late.
love=require("tests.love_stub")
local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path then print("Black Musicals with friends skipped (set BLACK_ROM)") return end
local Company=require("src.core.game5.activities.MusicalCompany")
local Outfit=require("src.core.game5.activities.Outfit")
local Performance=require("src.core.game5.activities.MusicalPerformance")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local battle=require("src.core.game5.Battle").new(cart)

local cast={{id=495,worn={28,63}},{id=504,worn={48,70}},{id=501,worn={0,8,83}}}
local function game(show,seed,seat,people)
  local g={cart=cart,battle=battle,track=1,audio={effect=function() end,stopEffect=function() end,effectPlaying=function() end},
    music=function() end}
  local group={group="",stage="play",rev=1,show=show,seed=seed,points=2500,seat=seat,members={}}
  for i=1,people do
    group.members[i]={name="P"..i,gender=i%2,outfit={},appeals={},mon={id=cast[i].id,form=0,gender=0,shiny=false}}
  end
  local company=Company.new(nil,group)
  company.closed,company.appeals=true,{}
  company:setup(g)
  local mon=battle:mon(cast[seat+1].id,15)
  local outfit=assert(Outfit.new(cart,mon))
  local state={shows={},musicalPoints=seat*400}
  local stage=assert(Performance.new(g,state,show,"",mon,outfit,company))
  for _,id in ipairs(cast[seat+1].worn) do Outfit.equip(outfit,id) end
  return {g=g,company=company,group=group,outfit=outfit,state=state,stage=stage}
end

local function play(show,seed,people)
  local games={}
  for seat=0,people-1 do games[seat]=game(show,seed,seat,people) end
  for seat,one in pairs(games) do
    local worn={}
    for marker,id in pairs(one.outfit.placed) do worn[#worn+1]={marker-7,id,0} end
    for _,other in pairs(games) do other.group.members[seat+1].outfit=worn end
  end
  math.randomseed(seed)
  local late={}
  for seat,one in pairs(games) do
    function one.g.playMusical(g,controller,stage)
      g.musical=stage
      local open,close=stage.timeline.openTick,stage.timeline.closeTick
      local press={math.random(open+1,close-300),math.random(open+1,close)}
      while true do
        local edges={}
        for _,at in ipairs(press) do if stage.tick==at then edges[math.random(2)==1 and "left" or "right"]=true end end
        local done=controller.update(g,1/60,edges)
        for i=#late,1,-1 do
          if late[i].at<=stage.tick and late[i].to==seat then
            table.insert(one.group.members[late[i].from+1].appeals,late[i].call)
            table.remove(late,i)
          end
        end
        coroutine.yield()
        if done then return true end
      end
    end
  end
  local out,threads={},{}
  for seat,one in pairs(games) do
    threads[seat]=coroutine.create(function()
      out[seat]={Performance.play(one.g,one.state,one.stage)}
    end)
  end
  local told={}
  local busy=true
  local real=Company.ended
  -- Everyone has everything before the result is worked out.
  function Company.ended(self,_,stage)
    for i=(told[self.seat] or 0)+1,#stage.made do
      for to=0,people-1 do if to~=self.seat then table.insert(games[to].group.members[self.seat+1].appeals,stage.made[i]) end end
    end
    self.waits=true
    repeat coroutine.yield() until games[0].company.waits and (not games[1] or games[1].company.waits)
      and (not games[2] or games[2].company.waits)
    for to,one in pairs(games) do
      for i=#late,1,-1 do
        if late[i].to==to then
          table.insert(one.group.members[late[i].from+1].appeals,late[i].call)
          table.remove(late,i)
        end
      end
    end
  end
  while busy do
    busy=false
    for seat,thread in pairs(threads) do
      if coroutine.status(thread)~="dead" then
        busy=true
        local ok,why=coroutine.resume(thread)
        assert(ok,debug.traceback(thread,why))
        local made=games[seat].stage.made
        if not games[seat].company.waits then
          for i=(told[seat] or 0)+1,#made do
            told[seat]=i
            for to=0,people-1 do
              if to~=seat then late[#late+1]={from=seat,to=to,call=made[i],at=games[seat].stage.tick+math.random(0,200)} end
            end
          end
        end
      end
    end
  end
  Company.ended=real
  return games,out
end

local appeals=0
for show=1,4 do
  for people=2,3 do
    local games,out=play(show,show*1000+people,people)
    local first=assert(out[0][1],out[0][2])
    for seat=0,people-1 do
      local result,stage=out[seat][1],out[seat][2]
      T.same(result.scores,first.scores,"show "..show..": game "..seat.." of "..people.." has the same points")
      T.same(result.order,first.order,"and the same order")
      T.eq(stage.actors[result.player].person,seat,"the player stands in their own place")
      T.eq(games[seat].state.musicalPoints,seat*400+result.scores[result.player],"and earns their own points")
      appeals=appeals+#games[seat].stage.made
    end
    T.check(first.scores[0]+first.scores[1]+first.scores[2]+first.scores[3]>0,"somebody earns points")
  end
end
T.check(appeals>12,"the friends appeal: "..appeals)
T.finish()
