-- Prepared Pokédex records. No campaign, game saves or completion shortcuts.
local path=os.getenv("BLACK_ROM")
if not path then return end
love=require("tests.love_stub")
love.audio=nil
require("src.core.GameVersion").set("black")
local T=require("tests.harness").suite("Black Pokédex evaluations")
local Evaluation=require("src.core.game5.DexEvaluation")
local Script=require("src.core.game5.script.Script")
local Binary=require("src.import.gen5.Binary")
local Overlay=require("src.import.gen4.Overlay")
local file=assert(io.open(path,"rb"))
local rom=file:read("*a")
file:close()
local cart=require("src.import.gen5.Cart").open(rom)
local bytes,base=Overlay.read(rom,21)
local tableData=Binary.reader(bytes)
rom=nil
local g=require("src.core.Game5").new()
g:init(cart,{blackMusicVol=0,blackSfxVol=0})
local p=g.player
p.name,p.stage,p.starter="Test",5,495
p.nationalDex=true
g:place({map="lab",x=5,y=9,dir="up"})

local function records(first,last)
  local t={}
  for i=first,last do t[tostring(i)]=true end
  return t
end

-- Compare both sides of each threshold against the player's overlay.
-- Include optional entries so these sets never satisfy completion.
for mode,address in ipairs({0x21d992c,0x21d9904,0x21d98dc}) do
  local start=mode==1 and 1 or 494
  local at=address-base
  local function check(n,expected)
    local list=records(start,start+n-1)
    p.seen,p.caught={},{}
    if mode==2 then p.seen=list else p.caught=list end
    local id,total,done=Evaluation.report(g,mode)
    T.check(id==expected and total==n and not done,("mode %d at %d"):format(mode,n))
  end
  check(0,tableData.u16(at+2))
  while tableData.u16(at)~=0 do
    local limit=tableData.u16(at)
    check(limit,tableData.u16(at+2))
    check(limit+1,tableData.u16(at+6))
    at=at+4
  end
end

-- Extra forms, eggs, stale false flags and out-of-range keys are not
-- separate records. Only the regional table decides which IDs belong.
p.seen={["493"]=true,["494"]=true,["495"]=true,["496"]=false,["650"]=true}
p.seenForms={["495"]=7}
p.caught={["25"]=true,["649"]=true}
T.same({Evaluation.report(g,2)},{4,2,false},"regional sightings")
T.same({Evaluation.report(g,3)},{21,1,false},"regional catches")
T.same({Evaluation.report(g,1)},{34,2,false},"national catches")
p.nationalDex=nil
T.same({Evaluation.report(g,1)},{34,1,false},"before unlocking National Mode")
T.raises(function() Evaluation.report(g,4) end,"unsupported","unrecognized evaluation")

-- Drive the common entries with ordinary confirm, cancel and dialog inputs.
local function event(id,answer)
  local ok,err
  local confirmed=0
  local pages={}
  g:event(function() ok,err=Script.run(g,g.field:zone("lab"),id) end)
  for _=1,3000 do
    if not g.script then break end
    if g.mode=="dialogue" then
      pages[g.page[1]]=true
      g:press("a")
    elseif g.mode=="confirm" then
      if g:printing() then g:press("a") end
      confirmed=confirmed+1
      g:press(answer or "a")
    else g:step(1/60) end
  end
  assert(ok and not g.script,err or "unfinished lab event")
  T.eq(confirmed,id==10382 and 0 or 1,"confirmation count")
  return function(index)
    local text=g.text:get(281,index,true):gsub("{be0[01]:0}","\n")
    return pages[g.font:wrap(text,232)[1]]
  end
end

p.seen,p.caught,p.seenForms=records(495,519),{},nil
T.check(event(10380,"b")(3),"declining regional evaluation")
T.check(not p.flags[0xae] and not p.inventory[381],"decline leaves rewards pending")
p.inventory[381]=1
event(10380)
T.check(not p.flags[0xae] and p.inventory[381]==1,"duplicate machine leaves reward pending")
p.inventory[381]=nil
T.check(event(10380)(6),"regional seen result")
T.check(p.flags[0xae] and p.inventory[381]==1,"first reward at 25 sightings")
event(10380)
T.eq(p.inventory[381],1,"no duplicate reward")
p.seen=records(495,644)
p.seen["644"]=nil
p.seen["494"]=true
T.same({Evaluation.report(g,2)},{12,150,false},"optional sighting cannot replace a required one")
p.seen["644"]=true
T.same({Evaluation.report(g,2)},{13,151,true},"complete sightings plus optional entry")
T.check(event(10380)(13) and p.flags[0xbc],"script advances to regional catches")
T.check(p.flags[0xaf] and p.flags[0xb0],"remaining sighting rewards")
p.caught=records(495,644)
T.same({Evaluation.report(g,3)},{30,150,true},"regional catches complete")
T.check(event(10382)(30),"system evaluation uses unlocked regional catches")

p.nationalDex=true
p.caught=records(1,649)
p.caught["644"]=nil
T.same({Evaluation.report(g,1)},{49,648,false},"optional catches cannot replace a required one")
T.check(event(10381,"b")(33),"declining national evaluation")
T.check(event(10381)(49),"incomplete national result")
p.caught["644"]=true
for _,id in ipairs({151,251,385,386,489,490,491,492,493,494,645,646,647,648,649}) do
  p.caught[tostring(id)]=nil
end
T.same({Evaluation.report(g,1)},{50,634,true},"all required national catches")
T.check(event(10382)(50),"system evaluation uses national catches")
T.check(p.caught["151"]==nil and not p.seen["25"] and p.credits==0 and not p.postgame,
  "evaluation does not fill missing entries or change clear history")
g:reset()
T.finish()
