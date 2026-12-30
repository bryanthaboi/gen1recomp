-- The Bug-Catching Contest: 785 to 790. 34 brings back the contestants who
-- stayed away. 173, which can name the Pokémon caught there, is in Services.
local BugContest = require("src.core.game4.field.BugContest")
local Phone = require("src.core.game4.field.Phone")

return {ops={
  [34]={"ClearFlagVar","h",run=function(s,var) s:flag(s:get(var),false) end},
  [785]={"BugContestAction","bh",run=function(s,action,day)
    s:flush()
    if action==0 then
      -- The clock is the shared one, which counts whole minutes. The part of
      -- one that has gone by already is lost, as in the original.
      Phone.update(s.game)
      BugContest.start(s.game,s:get(day))
    else BugContest.finish(s.game) end
  end},
  [786]={"BufferBugContestWinner","b",run=function(s,place)
    s:flush()
    local name,species,class,score=BugContest.winner(s.cart,s.game.dialogue,s.p,place)
    s.buffers[1],s.buffers[2],s.buffers[4]=name,species,tostring(score)
    if class then s.buffers[3]=class end
  end},
  [787]={"JudgeBugContest","hhh",run=function(s,placement,prize,species)
    BugContest.judge(s.cart,s.p)
    local contest=s.p.contest
    s:set(placement,contest.placement)
    s:set(prize,contest.prize)
    s:set(species,contest.caught and contest.caught.species or 0)
  end},
  -- Whether it goes to the PC.
  [788]={"BufferBugContestMonNick","bh",run=function(s,slot,to)
    s:flush()
    local contest=s.p.contest
    local mon=contest and contest.caught
    if mon then
      local nick=mon.nickname
      s.buffers[slot+1]=nick and nick~="" and nick or s.game.dialogue:message(237,mon.species)
    end
    s:set(to,mon~=nil and #contest.held+1>=6)
  end},
  [789]={"BugContestGetTimeLeft","b",run=function(s,slot)
    s.buffers[slot+1]=tostring(BugContest.left(s.p))
  end},
  [790]={"IsBugContestantRegistered","hh",run=function(s,id,to)
    s:set(to,BugContest.registered(s.p,s:get(id)))
  end},
}}
