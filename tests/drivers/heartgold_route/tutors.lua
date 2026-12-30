-- Phases: tutorhouse tutorfrontier
-- The people of Blackthorn's Move Tutor House from a finished adventure: the
-- Move Deleter, the Move Maniac for a Heart Scale, Grandma Wilma and the old
-- man with the ultimate moves; and the three tutors of the Frontier, who want
-- Battle Points.
local CENTER,HOUSE,FRONTIER,SCALE=185,291,531,93
local Inventory=require("src.core.game4.Inventory")
local Forget=require("src.core.game4.ForgetMove")
local Relearner=require("src.core.game4.MoveRelearner")
-- Who may learn which of the ultimate moves, and what is said.
local ultimate={[157]={307,"635/52"},[160]={308,"635/53"},[154]={338,"635/54"}}

return function(game,P)
  local p,walk=P.player,P.walk
  local S=require("tests.drivers.heartgold_route.side")(game,P)
  local flag,count,told,hush=S.flag,S.count,S.told,S.hush
  local phases={}
  local function key(name) P.tap(name);for _=1,4 do P.tick() end end
  local function has(member,move)
    for i,id in ipairs(p.party[member].moves) do if id==move then return i end end
  end
  -- slot is the move to give up, or nil to give up nothing. wanted is the
  -- move to learn from the list.
  local function answer(slot,wanted)
    S.screen=function()
      local m=game.menu
      if m and m.onTarget and not S.member then P.tap("x") return true end
      local list=getmetatable(m)==Relearner and m
      if list and not list.child then
        if list.no~=nil then key("z")
        elseif list.text then key("z")
        elseif wanted and list:move()~=wanted then
          assert(list.at<7,"Move "..wanted.." is not on the list")
          key("down")
        else key("z") end
        return true
      end
      m=list and list.child or getmetatable(m)==Forget and m
      if not m then return false end
      if not slot then key("x")
      elseif m.confirm or m.slot==slot then key("z")
      else key("down") end
      return true
    end
  end
  local function speak(id,member) hush();S.member=member;S.greet(id);S.member=nil end

  phases.tutorhouse={needs=function() assert(p.badges==16 and count(SCALE)==0,"After the credits") end,run=function()
    local pupil,starter
    for i,mon in ipairs(p.party) do
      if mon.species==7 then pupil=i elseif ultimate[mon.species] then starter=i end
    end
    assert(pupil and starter and #p.party[pupil].moves==2,"Squirtle knows two moves")
    walk(HOUSE,3,6)
    answer(1)
    -- Nothing without a yes.
    S.no["635/1"]=true
    speak(0);told("635/0","635/1","635/3")
    S.no={}
    speak(0);told("635/1","635/2","635/3") -- nobody chosen
    local first,second=unpack(p.party[pupil].moves)
    answer(2)
    speak(0,pupil);told("635/1","635/2","635/6","635/7","635/8")
    assert(#p.party[pupil].moves==1 and has(pupil,first),"One move is gone")
    -- The last one stays. The party comes again until nobody is chosen.
    local asked
    S.screen=function()
      local m=game.menu
      if not (m and m.onTarget) then return false end
      if asked then P.tap("x") else asked=true;P.card(m,pupil);P.tap("z") end
      return true
    end
    speak(0);told("635/4","635/3")
    assert(#p.party[pupil].moves==1,"The last move")

    -- The Move Maniac explains first, then wants the scale.
    answer()
    speak(1);told("635/9")
    speak(1);told("635/11")
    for _,at in ipairs({{474,377,"right"},{476,377,"left"},{475,376,"down"},{475,378,"up"}}) do
      if count(SCALE)==0 and P.path(36,at[1],at[2]) then
        walk(36,at[1],at[2]);P.press(at[3])
        if count(SCALE)==0 then P.tap("z");P.settle() end
      end
    end
    assert(count(SCALE)==1 and flag(804),"The hidden Heart Scale of Route 32")
    walk(HOUSE,3,6)
    speak(1);told("635/10","635/12","635/11")
    answer(nil,second)
    speak(1,pupil);told("635/10","635/12","635/13","635/25")
    assert(has(pupil,second)==2 and count(SCALE)==0,"Learned again for the scale")
    speak(1);told("635/11")

    -- Dragons only, and only one that trusts the player.
    local dragon
    for i,mon in ipairs(p.party) do if mon.species==147 then dragon=i end end
    S.no["635/26"]=true
    speak(3);told("635/26","635/28")
    speak(3,dragon or pupil)
    if dragon then
      if p.party[dragon].friendship<255 then told("635/27","635/30","635/31")
      else told("635/27","635/30","635/62","635/42") end
    else told("635/27","635/29") end
    local lead=p.party[starter]
    local move,words=unpack(ultimate[lead.species])
    speak(2,pupil);told("635/43","635/45","635/48")
    local slot -- an HM move stays
    for i,id in ipairs(lead.moves) do if not Inventory.locked(id) then slot=i end end
    answer(assert(slot),move)
    speak(2,starter)
    if lead.friendship<255 then told("635/44","635/45","635/50")
    else
      told("635/44","635/45",words)
      assert(has(starter,move),"An ultimate move")
      speak(2,starter);told("635/44","635/45","635/51")
    end
    S.screen,S.no=nil,{}
    walk(CENTER,8,13,"up")
  end,after=function() assert(flag(0x186) and flag(0x187) and count(SCALE)==0,"Everybody has had a say") end}

  phases.tutorfrontier={needs=function() assert(p.badges==16) end,run=function()
    walk(366,5,9) -- who sleeps in the way at the gate shows only there
    walk(411,14,30)
    walk(FRONTIER,6,7)
    -- One member is shown, who can learn something or not, then nobody.
    local member
    S.screen=function()
      local m=game.menu
      if not (m and m.onTarget) then return false end
      if member then P.card(m,member);P.tap("z");member=nil else P.tap("x") end
      return true
    end
    for id=0,2 do
      local function say(n) return "748/"..n+12*id end
      hush();S.no[say(4)]=true;S.greet(id)
      told(say(4),say(15));S.no={}
      local poor
      for i=1,#p.party do
        member,S.rows=i,{1}
        S.greet(id)
        if S.heard(say(6)) then poor=true end
        assert(S.heard(say(4),say(5),say(15)) or S.heard(say(4),say(6),say(15)),"One answer or the other")
        S.rows=nil
        hush()
      end
      assert(poor,"Somebody could learn a move for Battle Points")
    end
    S.screen=nil
    walk(CENTER,8,13,"up")
  end,after=function() end}

  return phases
end
