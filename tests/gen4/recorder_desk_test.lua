-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/recorder_desk_test.lua
-- RECORD in the Battle Frontier with the real scripts and battles that are
-- fought: between two battles, after a loss, over an older video, and what is
-- there after Continue.
local T=require("tests.harness").suite("HeartGold RECORD at the Frontier")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local F=require("tests.gen4.support.frontier")
local S=require("tests.gen4.support.factory")
local H=require("tests.gen4.support.hall")
local Fight=require("src.core.game4.frontier.Fight")
local Recording=require("src.core.game4.battle.Recording")
local SaveCheck=require("src.core.game4.SaveCheck")
local Videos=require("src.core.game4.recorder.Save")
local eq,check=T.eq,T.check

local function heard(run,words,from)
  for i=from or 1,#run.heard do if run.heard[i]:gsub("%s+"," "):find(words,1,true) then return i end end
end
local function giveUp(battle)
  local act=battle._act
  function battle:_act(...)
    if self.quits then return act(self,...) end
    self.quits=true
    return act(self)
  end
end

-- Wins the first battle, records it, and gives the second one up and records
-- that too. record is the row, from 0.
F.wins="fight"
local function challenge(run,go,label)
  local fought,asked,middle={},{},nil
  F.began=function(battle)
    fought[#fought+1]=battle
    if #fought>1 then giveUp(battle) end
  end
  local launch=F.launch
  F.launch=function(app,how,done)
    if #fought==0 then for _,mon in ipairs(how.trainer.party) do mon.hp=1 end end
    return launch(app,how,done)
  end
  run.pick=function(_,_,list)
    asked[#asked+1]=table.concat(list,"|")
    if #fought==2 and Videos.video(run.p) then middle=run.disk.text end
    for i,row in ipairs(list) do if row=="RECORD" then return i-1 end end
    return 0
  end
  local ok,why=pcall(go,run)
  F.launch=launch
  check(ok,label.." comes to its end: "..tostring(why))
  eq(#fought,2,label.." has two battles")
  local first=heard(run,"Would you like to save the last battle as your Battle Video?")
  check(first,label.." asks before the first is kept")
  local done=heard(run,"battle has been saved as a Battle Video.",first)
  check(done and run.heard[done]:find("Ethan"),label.." says it is")
  local over=heard(run,"Delete your existing Battle Video and",done)
  check(over and heard(run,"battle has been saved as a Battle Video.",over),label.." asks before the second takes its place")
  local rows={}
  for _,text in ipairs(asked) do if text:find("RETIRE") then rows[#rows+1]=text end end
  check(rows[1] and rows[1]:find("RECORD") and rows[2] and not rows[2]:find("RECORD"),label.." offers one battle once")
  return middle,fought
end
local function video(run,label,type,streak,result)
  local v=Videos.video(run.p)
  eq(v and v.type,type,label.." has its name")
  eq(v and v.streak,streak,label.." has its number")
  eq(v and v.result,result,label.." has its end")
  check(v and Recording.check(cart,v),label.." can be played")
  local fine,why=SaveCheck.check(cart,run.p,run.w)
  check(fine,label.." can be saved: "..tostring(why))
  return v
end

math.randomseed(12)
local run=F.run(cart,F.player(cart))
run.choose=function(_,list)
  for i,item in ipairs(list.items) do if item.text:find("SINGLE") then return i end end
  return 1
end
local middle=challenge(run,function() run:go(265,15,6,"up") end,"the Tower")
local last=video(run,"the Tower's second",15,2,"lost")
eq(last.log,"r","where nothing else was done")

-- Whoever switches off after RECORD has the video, but the challenge is over.
run.disk.text=middle
run.messages={}
run.resume()
local v=video(run,"after Continue the first",15,1,"won")
check(#v.log>0 and run:var(16715)==0,"and nothing waits at the desk")

-- ------- the other places
math.randomseed(5)
run=S.run(cart,F.player(cart),"SINGLE","LEVEL 50")
challenge(run,run.desk,"the Factory")
video(run,"the Factory's second",18,2,"lost")
run=S.run(cart,F.player(cart),"DOUBLE","OPEN")
challenge(run,run.desk,"the open Factory")
video(run,"the open Factory's second",22,2,"lost")
run=H.run(cart,F.player(cart),"SINGLE")
run.team={1}
challenge(run,run.desk,"the Hall")
video(run,"the Hall's second",24,2,"lost")

T.finish()
