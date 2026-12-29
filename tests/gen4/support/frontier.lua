-- For tests of the Battle Frontier: a strong save, commands of other parts of
-- the game that the scripts need, and the Frontier's own screen played by
-- choosing rows of its menus. Opens the region if it is still closed.
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do if Maps.region[id]=="frontier" then Maps[id]=row end end
local Fight=require("src.core.game4.frontier.Fight")
local Ops=require("src.core.game4.field.ops.Index").ops
local Profile=require("src.core.game4.Profile")
local Roster=require("src.core.game4.battle.Roster")
local Run=require("tests.gen4.support.field_run")
local Aim=require("tests.gen4.support.battle_aim")
local Frontier={wins=true,fights={},launch=Fight.launch}

-- The desks for two systems bring these along (ops/Online.lua).
local function stand(id,name,args,run)
  if not Ops[id] then Ops[id]={name,args,run=run or function() end} end
end
stand(47,"NPCMsgVar","h",function(s,id) s:message(s.bank,s:get(id)) s:flush() end)
stand(253,"GetSaveFileState","h",function(s,to) s:set(to,s.game.hasSave and 3 or 1) end)
stand(254,"SaveGameNormal","h",function(s,to) s:set(to,s.game:save() and 1 or 0) end)
stand(345,"AddWaitingIcon","")
stand(346,"RemoveWaitingIcon","")
stand(348,"WaitButtonOrDelay","h",function(s) s:flush() end)
stand(512,"PlayerMovementSavingSet","")
stand(513,"PlayerMovementSavingClear","")
stand(579,"SyncMapObjectsToSave","")
stand(641,"SaveWipeExtraChunks","")
stand(642,"CheckExtraSaveChunksExist","h",function(s,to) s:set(to,1) end)

stand(813,"MomGiftCheck","h",function(s,to) s:set(to,0) end)
-- Asks first which question it is, and no gift is waiting.
if not Ops[489] then
  Ops[489]={"MysteryGift",read=function(r)
    local action=r.h()
    if action>=1 and action<=3 then return action,r.h() end
    if action==5 or action==6 then return action,r.h(),r.h() end
    return action
  end,run=function(s,action,to) if action>=1 and action<=3 then s:set(to,0) end end}
end

-- Three of level 60 and one that may not enter.
function Frontier.player(cart)
  local p=Profile.new(0,"Ethan",cart.version)
  Profile.prepare(p)
  p.map,p.x,p.z,p.dir,p.starter=265,11,10,"up",155
  p.level,p.experience,p.maxHp,p.hp,p.pp=60,200000,200,200,{}
  p.party={}
  for i,row in ipairs({{157,126,53,98,89},{130,57,242,240,89},{65,94,247,7,115},{143,34,89,8,156},{150,94}}) do
    p.party[i]={species=row[1],level=60,moves={unpack(row,2)},pid=1000*i,ot="Ethan",otId=p.trainerId,ivs={31,31,31,31,31,31}}
  end
  p.party[1].item,p.party[2].item=234,158
  Roster.prepare(cart,p)
  p.flags["2404"]=true -- FLAG_GAME_CLEAR
  return p
end

-- One go of a battle that is really fought, with whatever move comes first.
function Frontier.turn(b)
  if b.phase~="choose" then return b:update(2) end
  if b.panel then
    if b.panel.notice then b.panel.notice=nil end
    for i,record in ipairs(b.player.party) do
      if Roster.eligible(record) and not b:isActiveSlot(i) and b:switch(i,b.panel.forced) then return end
    end
    error("nobody can come in")
  end
  if b.menu=="options" then b.cursor=1
  elseif b.menu=="moves" then
    b.cursor=b.random and math.random(#b.moves) or 1
    b.emptyPP,b.blockedNotice=nil,nil
  elseif b.menu=="target" then Aim.target(b)
  else b.cursor=1 end
  b:_select()
end

-- Scratch cards: the first card each time, and the fields in the order of
-- Frontier.fields.
Frontier.fields={1,2,3}
function Frontier.scratch(card)
  if card.state=="choose" then card:action("z")
  elseif card.state=="scratch" and not card.coin and card.count<3 then
    card.keyed,card.cursor=true,Frontier.fields[card.count+1]
    card:action("z")
  end
  card:update(1/30)
end

-- A run whose battles are decided by wins: true, false or what wins(how) says,
-- or by fighting them if it is "fight".
-- Frontier.fights holds what each battle was started with.
function Frontier.run(cart,p,opts)
  Frontier.fights={}
  Fight.launch=function(app,how,done)
    Frontier.fights[#Frontier.fights+1]=how
    if Frontier.wins=="fight" then
      local battle=Frontier.launch(app,how,done)
      if Frontier.began then Frontier.began(battle) end
      return battle
    end
    local won=Frontier.wins
    if type(won)=="function" then won=won(how) end
    app:launch({frame=function() return true end},function() done(won and "won" or "lost",nil,how.party) end)
  end
  local run=Run.new(cart,p,opts)
  run.game.hasSave=true
  local disk={}
  function run.game.save()
    local w=run.w
    p=run.p
    p.actors=w:snapshot(p.map)
    disk.text=require("src.core.SaveData").encode(p)
    p.actors=nil
    return true
  end
  run.disk=disk
  function run.menu(_,menu) menu:keypressed("x") end
  -- The title draws as soon as it is there.
  function run.game.openSlot() end
  require("src.core.game4.Scene").new=function() return run.game.scene end
  require("src.core.game4.Title").new=function() return {startOpening=function() end} end
  -- Continue from what was saved last.
  function run.resume()
    local again=assert(require("src.core.SaveData").decode(disk.text))
    local w=require("src.core.game4.World").new(cart,run.random)
    w:setPlayer(again)
    if again.actors then w:restore(again.map,again.actors) end
    local why=Profile.refusal(w,again)
    assert(not why,"The saved game is refused: "..tostring(why))
    run.game.title=nil
    run:load(again)
    return run
  end
  run.menus,run.heard={},{}
  -- pick(run,app,list) names the row of a menu, from 0. YES is 0.
  run.pick=function() return 0 end
  function run:drain()
    local game,ev=self.game,self.ev
    local idle=0
    while game.pc or ev and (ev.thread or ev.checkFrame) or game.dialog or game.list or game.menu do
      idle=idle+1
      assert(idle<60000,"The Frontier did not finish")
      if game.pc then
        local screen=game.pc
        if screen.child and screen.child.battle and screen.state=="child" then
          if screen.child.begun and not screen.child.over then Frontier.turn(screen.child.battle) end
          screen:frame()
        elseif screen.system then
          local menu=screen.menu
          local list=menu and (menu.items or menu.text)
          if list and (menu.shown or menu.text) and not menu.result and (menu.delay or 0)==0 and screen:faded() then
            local lines={}
            for i,item in ipairs(list) do lines[i]=type(item)=="table" and item.text or item end
            self.menus[#self.menus+1]=table.concat(lines,"|")
            local at=self.pick(self,screen,lines)
            if game.pc==screen and at then
              if at<0 then screen.pressed={b=true} else menu.cursor=at screen.pressed={a=true} end
            end
          elseif screen.text and not screen.text.done then
            if self.reading~=screen.text then self.heard[#self.heard+1]=screen.text.text end
            self.reading=screen.text
            screen.text.count=1e6
            screen.pressed={a=true}
          elseif not menu then screen.pressed={a=true} end
          if game.pc then screen:frame() end
          if not game.pc and not game.player then return self end
        elseif self.screen and self.screen(self,screen)~=false then idle=idle
        elseif screen.chosen then Frontier.scratch(screen)
        elseif screen.order then
          for _,slot in ipairs(self.team or {1,2,3}) do
            if #screen.order==screen.count then break end
            screen.cursor=slot
            screen:keypressed("z") screen:keypressed("z")
          end
          screen:keypressed("z")
          if game.pc==screen then screen:keypressed("z") screen:keypressed("x") end
        else
          screen:update(0.1)
          if game.pc==screen then screen:action("x") end
        end
      else
        Frontier.step(self)
      end
      if game.title then return self end
    end
    return self
  end
  return run
end

-- One go of what field_run does, for everything that isn't the Frontier's.
function Frontier.step(run)
  local game,ev=run.game,run.ev
  game.fade=nil
  if game.dialog then
    game.textTime=1e7
    local no=game.prompt and not game.pages[1] and run.refuse[ev.id]
    game:advance(no and "x" or "z")
  elseif game.list then
    local at=run.choose and run.choose(run,game.list)
    if at then game.list.cursor=at game:action("z") else game:action("x") end
  elseif game.menu then run.menu(run,game.menu)
  else ev:update(run.dt or 100) end
end

return Frontier
