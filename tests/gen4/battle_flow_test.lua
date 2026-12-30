-- The order of things within a turn: what is looked at before a move, items and
-- switches, and Pursuit.
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/battle_flow_test.lua
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.harness").suite("HeartGold battle flow")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish() return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Battle=require("src.core.game4.battle.Battle")
local Roster=require("src.core.game4.battle.Roster")
local Rules=require("src.core.game4.battle.Rules")
local eq,check=T.eq,T.check

local function record(species,level,moves)
  return {species=species,level=level,moves=moves or {33},pid=7,ability=0,
    ivs={20,20,20,20,20,20},ot="Ethan",otId=12345}
end
local function player(party)
  local p={name="Ethan",trainerId=12345,sprite=0,map=402,money=1000,party=party,box={},seen={},caught={},
    flags={},vars={},settings={1,1,1},inventory={},badges=8,badgeSet={}}
  for i=0,7 do p.badgeSet[tostring(i)]=true end
  Roster.prepare(cart,p)
  return p
end
local function text(b,id,...) return (b:_text(id,{...})) end

-- ------- before a move

-- roll says what random(n) gives. Returns the numbers of what is said, and why
-- it stops.
local function look(prepare,roll,move)
  local b=Battle.new(cart,player({record(19,30,{33,98})}),16,30,function() end)
  local user=b.ally
  prepare(user,b.foe,b)
  local lines={}
  local words,id=Rules.statusCheck(user,function(n) return roll and roll[n] or n end,Rules.move(cart,move or 33,user.pp),lines)
  local ids={}
  for _,line in ipairs(lines) do ids[#ids+1]=type(line[2])=="table" and line[2].id or line[2] end
  return table.concat(ids," ")..(words and " stops "..tostring(type(id)=="table" and id.id or id) or ""),user
end
local SNORE,FLAME_WHEEL=173,172
eq((look(function() end)),"","nothing to say")
eq((look(function(u) u.status,u.sleep="sleep",2 end))," stops 299","asleep")
local said,user=look(function(u) u.status,u.sleep="sleep",0 end)
eq(said,"302","waking up is said, and the move goes on")
eq(user.status,nil)
eq((look(function(u) u.status,u.sleep="sleep",2 end,nil,SNORE)),"","Snore is for sleeping")
eq((look(function(u) u.status="freeze" end,{[5]=2}))," stops 111","frozen")
eq((look(function(u) u.status="freeze" end,{[5]=1})),"114","one time in five it thaws")
eq((look(function(u) u.status="freeze" end,{[5]=2},FLAME_WHEEL)),"117","a hot move thaws its user")
eq((look(function(u) u.volatile.confused=3 end,{[2]=2})),"150","confused, but it goes on")
eq((look(function(u) u.volatile.confused=3 end,{[2]=1})),"150 stops 797","or hurts itself")
eq((look(function(u) u.volatile.confused=1 end,{[2]=1})),"153","the last turn of it is only an end")
eq((look(function(u,f) u.volatile.infatuated=f end,{[2]=2})),"165","in love, but it goes on")
eq((look(function(u,f) u.volatile.infatuated=f end,{[2]=1})),"165 stops 172","or not")
eq((look(function(u) u.status="paralyze" end,{[4]=1}))," stops 130","paralyzed")
eq((look(function(u) u.status="paralyze" u.volatile.confused=3 end,{[4]=1,[2]=2})),"150 stops 130",
  "confusion is looked at before paralysis")
eq((look(function(u) u.status="paralyze" u.volatile.confused=3 end,{[4]=1,[2]=1})),"150 stops 797")
eq((look(function(u,f) u.status="paralyze" u.volatile.infatuated=f end,{[4]=1,[2]=1}))," stops 130","and love after it")
eq((look(function(u) u.status="paralyze" u.volatile.flinch=true end,{[4]=1}))," stops 181","flinching comes first")
eq((look(function(u) u.volatile.disabled="33" u.volatile.confused=3 end,{[2]=1}))," stops 609","Disable before confusion")
eq((look(function(u) u.status,u.sleep="sleep",2 u.volatile.confused=3 end,{[2]=1}))," stops 299","asleep, nothing else is looked at")

-- ------- a whole battle

-- One against one with a trainer who has rest left.
local function duel(mine,theirs,rest,more)
  local party={record(mine[1],mine[2],mine[3])}
  for _,row in ipairs(more or {}) do party[#party+1]=record(row[1],row[2],row[3]) end
  local b=Battle.trainer(cart,player(party),5,function() end)
  local list={}
  for i,row in ipairs({theirs,unpack(rest or {})}) do
    list[i]=Rules.mon(cart,row[1],row[2],nil,row[3],20)
    list[i].gender=0
  end
  b.trainer.party,b.trainer.flags,b.trainer.items=list,0,{}
  b.random=function(n) return math.ceil(n/2) end
  b:put(2,1,list[1],1)
  b.said={}
  local display,finish=b._display,b._finish
  b._display=function(self,words,...) self.said[#self.said+1]=words return display(self,words,...) end
  b._finish=function(self,result,words,again)
    if not again then self.said[#self.said+1]=words end
    return finish(self,result,words,again)
  end
  for _=1,200 do if b.phase=="choose" then break end b:_advance() end
  b.said={}
  return b
end
local function rest(b)
  for _=1,300 do
    if b.phase=="choose" or b.phase=="done" then return end
    if b.levelWindow then b:keypressed("z") end
    b:_advance()
  end
end
local function at(b,words)
  for i,line in ipairs(b.said) do if line==words then return i end end
  return 0
end
-- What the opponent does this turn.
local function plan(b,action)
  b._decide=function(self,mon) action.user=mon return action end
end
local TACKLE,SPLASH,PURSUIT=33,150,228

do -- a switch of the trainer's goes before any move
  local b=duel({19,50,{TACKLE}},{16,30,{SPLASH}},{{74,30,{SPLASH}}})
  local gone,next_=b.foe,b.trainer.party[2]
  b.ally.speed,b.foe.speed=900,1
  gone.volatile.confused=4
  plan(b,{kind="call",to=2})
  b:_act(b.moves[1],b.foe)
  rest(b)
  local who=b.trainer
  local out,sent=at(b,text(b,989,who.title,who.name,gone.name)),at(b,text(b,972,who.title,who.name,next_.name))
  local hit=0
  for i,line in ipairs(b.said) do if line:find("Tackle",1,true) then hit=i end end
  check(out>0 and out<sent and sent<hit,"called back, sent out, and then the attack ("..out.." "..sent.." "..hit..")")
  check(b.foe==next_ and next_.hp<next_.maxHp and gone.hp==gone.maxHp,"which hits the new one")
  eq(gone.volatile.confused,nil,"what it had is gone")
  eq(#b:_foeReserves(),1,"it can come back")
end

do -- Pursuit gets it on the way out
  local b=duel({19,50,{PURSUIT}},{16,30,{SPLASH}},{{74,30,{SPLASH}}})
  local gone=b.foe
  plan(b,{kind="call",to=2})
  b:_act(b.moves[1],b.foe)
  rest(b)
  local once=gone.maxHp-gone.hp
  check(once>0 or gone.hp==0,"Pursuit catches the one leaving")
  eq(b.foe.hp,b.foe.maxHp,"not the one coming")
  eq(b.ally.pp[tostring(PURSUIT)],b.moves[1].maxPP-1,"once")
end

do -- both switch: the faster one first
  for _,fast in ipairs({true,false}) do
    local b=duel({19,50,{TACKLE}},{16,30,{SPLASH}},{{74,30,{SPLASH}}},{{25,40,{TACKLE}}})
    b.ally.speed,b.foe.speed=fast and 900 or 1,100
    local gone,who=b.foe,b.trainer
    plan(b,{kind="call",to=2})
    check(b:switch(2,false),"switching")
    rest(b)
    local theirs,mine=at(b,text(b,989,who.title,who.name,gone.name)),at(b,text(b,979,b.ally.name))
    if mine==0 then for i,line in ipairs(b.said) do if line:find(b.ally.name,1,true) then mine=i break end end end
    check(theirs>0 and mine>0 and (mine<theirs)==fast,"the "..(fast and "player" or "trainer").." first ("..mine.." "..theirs..")")
    eq(b.ally.species,25)
    eq(b.foe.species,74)
  end
end

do -- its item also comes first
  local b=duel({19,50,{TACKLE}},{16,30,{SPLASH}})
  b.ally.speed=900
  b.foe.hp=5
  plan(b,{kind="trainerItem",item=23})
  b:_act(b.moves[1],b.foe)
  rest(b)
  local who=b.trainer
  eq(at(b,text(b,858,who.title,who.name,"Full Restore")),1,"the item comes before the faster attack")
  check(b.foe.hp>5 and b.foe.hp<b.foe.maxHp,"healed and then hit")
end

do -- whoever comes next does so by its merit, in singles
  local b=duel({74,60,{89}},{19,20,{SPLASH}},{{16,20,{TACKLE}},{134,20,{57}},{25,20,{84}}})
  b.player.settings[3]=1
  local vaporeon=b.trainer.party[3]
  b.foe.hp=1
  b:_act(b.moves[1],b.foe)
  for _=1,300 do if b.foe==vaporeon or b.phase=="done" then break end if b.levelWindow then b:keypressed("z") end b:_advance() end
  eq(b.foe,vaporeon,"the one with the right type and move")
end

-- ------- Transform and a new level

do
  local p=player({record(132,20,{144})})
  p.party[1].experience=Roster.mon(cart,p.party[1]).growth.u32(4*21)-1
  local b=Battle.new(cart,p,143,60,function() end)
  b.random=function(n) return math.ceil(n/2) end
  for _=1,50 do if b.phase=="choose" then break end b:_advance() end
  local before=b.ally.attack
  Rules.attack(b.ally,b.foe,b.ally.moves[1],b.random,{cart=cart,battle=b,skipStatus=true})
  check(b.ally.volatile.original and b.ally.attack==b.foe.attack,"it has transformed")
  b.foe.hp=1
  b.ally.speed=900
  b.foe.moves={Rules.move(cart,SPLASH,b.foe.pp)}
  b:_act(Rules.move(cart,TACKLE,b.ally.pp),b.foe)
  rest(b)
  local r,mon=p.party[1],b.ally
  check(r.level==21,"a level higher: "..r.level)
  check(r.hp<=r.maxHp and mon.hp<=mon.maxHp and mon.maxHp==Roster.mon(cart,r).maxHp,"with no more HP than its maximum")
  b:_leave(mon)
  eq(mon.species,132)
  local fresh=Roster.mon(cart,r)
  check(mon.attack==fresh.attack and mon.attack>=before and mon.speed==fresh.speed,"and keeps its new strength as itself")
end

T.finish()
