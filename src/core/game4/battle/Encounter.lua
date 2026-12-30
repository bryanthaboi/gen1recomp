-- Runtime battle controller shared by wild encounters, the catching
-- demonstration, singles and 2v2 doubles against NPC trainers. This file has
-- the clock, the messages and the opening. The rest of a battle's functions
-- are in Slots (who stands where), Turn (choices and actions), Upkeep (what
-- comes between and after them), Switching, Rewards, BagUse and Visitor. Modes
-- says what each kind of battle starts with, and Rules is what one move does.
local Species = require("src.core.game4.Species")
local DSStatus = require("src.mods.DSStatus")
local AI = require("src.core.game4.battle.AI")
local Animation = require("src.core.game4.battle.Animation")
local Choice = require("src.core.game4.battle.Choice")
local Field = require("src.core.game4.battle.Field")
local Font = require("src.core.game4.Font")
local Gauge = require("src.core.game4.battle.Gauge")
local Intro = require("src.core.game4.battle.Intro")
local Lifecycle = require("src.core.game4.Lifecycle")
local Modes = require("src.core.game4.battle.Modes")
local Opening = require("src.core.game4.battle.Opening")
local Portrait = require("src.core.game4.battle.Portrait")
local Printer = require("src.core.game4.battle.Printer")
local RedIntro = require("src.core.game4.battle.RedIntro")
local Roster = require("src.core.game4.battle.Roster")
local Rules = require("src.core.game4.battle.Rules")
local Show = require("src.core.game4.battle.anim.Show")
local Transition = require("src.core.game4.battle.Transition")
local Wild = require("src.core.game4.battle.Wild")
local Wipes = require("src.core.game4.battle.Wipes")
local Battle = {name=Rules.name,portrait=Portrait.get,heal=Roster.heal}
Battle.__index = Battle

for _,part in ipairs({"Slots","Turn","Upkeep","Switching","Rewards","BagUse","Visitor"}) do
  for name,fn in pairs(require("src.core.game4.battle."..part)) do
    assert(not Battle[name],"Two battle files have "..name)
    Battle[name]=fn
  end
end

-- Every known move, for the player to be told why one can't be used, or
-- Struggle when none can.
local function playerMoves(mon)
  for _,move in ipairs(mon.moves) do
    if mon.pp[move.key]>0 and not Choice.blocked(mon,move) then return mon.moves end
  end
  return Choice.available(mon)
end

local function begin(fields)
  fields.moves=playerMoves(fields.ally)
  for _,side in ipairs(fields.sides) do side.field=fields.field end
  local self=setmetatable(fields,Battle)
  self.falls,self.owed,self.aims={},{},{}
  for _,place in ipairs(self:places()) do place.mon.side=self.sides[place.side] end
  self:lineup(1)
  self.familiar=not self.trainer and self.player.caught and self.player.caught[Species.key(self.foe.species)] or false
  return self
end

function Battle.new(...) return begin(Modes.wild(...)) end
function Battle.roamer(...) return begin(Modes.roamer(...)) end

function Battle.trainer(...)
  local self=begin(Modes.trainer(...))
  self:_challenge()
  return self
end

function Battle.tutorial(cart,player,onEnd)
  local self=Battle.new(cart,Modes.demo(player),19,2,onEnd)
  -- The demonstration must never faint the target with a critical hit.
  self.random=function(limit) return math.ceil(limit/2) end
  self.tutorialMode,self.guideTimer=true,1.25
  self.ally.shiny,self.foe.shiny=false,false -- OT_ID_RANDOM_NO_SHINY
  return self
end

function Battle:_text(id,values,fallback)
  AI.heard(self,values)
  local text=Rules.message(self.cart,197,id,values,true)
  return text and text:gsub("[\r\f]+$",""):gsub("[\r\f]"," ") or fallback
end

-- Actions, dialogue and scene transitions all use one clock. A confirm
-- advances exactly one message, including during trainer introductions.
function Battle:_display(message,resume,duration)
  -- The field window holds two rows. A long nickname or a compound
  -- ability message can push the last clause onto another page.
  if self.cart.archive and message then
    self.fieldFont=self.fieldFont or (self.hud and self.hud.font) or Font.new(self.cart,1)
    local lines=self.fieldFont:wrap(message,216)
    if #lines>2 then
      local rest,after=table.concat(lines,"\n",3),resume
      message=table.concat(lines,"\n",1,2)
      resume=function() self:_display(rest,after) end
    end
  end
  local prompt=self.phase=="choose" and self.message
  self.message,self.resume,self.timer=message,resume,duration or 1.1
  self.phase,self.actor,self.panel="action",nil,nil
  Printer.start(self,prompt and 14 or 5,prompt)
end

-- One after the other. A table among them is a reward (see Rewards.lua).
function Battle:_messages(lines,after)
  local i=0
  local function nextLine()
    i=i+1
    local line=self:_rewardLine(lines[i])
    if type(line)=="table" then self:_learn(line,nextLine)
    elseif line then self:_display(line,nextLine)
    else after() end
  end
  nextLine()
end

-- A question, or a choice that must be made, comes in the middle of
-- something. What was said last stays on the field's screen.
function Battle:_ask(slot)
  local said=self.message
  self:_choose(slot)
  self.message,self.asking=said,true
end

function Battle:_options(first,answer,value)
  self:_ask()
  self.options={first=first,answer=answer,value=value}
  self.menu="options"
end

-- said is whether the message is on the screen already.
function Battle:_finish(result,message,said,runner)
  self:_save(true)
  if self.animated and result=="fled" then self.audio:effect(1791,nil,nil,{{at=0,side=runner and Animation.side(self,runner) or -117}}) end
  self.result,self.message=result,message
  self.phase,self.actor,self.timer,self.resume="result",nil,said and .1 or 1.8,nil
  if not said then Printer.start(self,5) end
  self.panel=nil
  Lifecycle.turnEnded(self)
end

-- Asks for a command. In a double battle slot is whose, the first one's
-- starts the turn over.
function Battle:_choose(slot)
  self.printer,self.asking=nil,nil
  self.phase,self.timer,self.menu,self.cursor="choose",nil,"field",1
  self.turnEnd=nil
  self.pendingMove=nil
  self.chooseStart=self.time
  self.playerPose=nil
  if self.double then
    if not slot or slot==1 then
      self.pendingCommands={}
      self.pendingSwitchSlot=nil
    end
    self.commandSlot=slot or self:_commander(0) or 2
    self:_syncActive()
  end
  self.moves=playerMoves(self.ally)
  self.message=self:_text(921,self.ally.name,self.ally.name.." is ready.")
  if self.tutorialMode then self.guideTimer=1 end
end

-- Both sides are out. The weather of the place lasts for the whole battle and
-- is announced now, before anyone's ability.
function Battle:_ready()
  if self:_remark(function() self:_ready() end) then return end
  local function rest() if not self:_settle(rest) then self:_choose() end end
  local id=self.weather and Field.begins[self.weather] or self.field.trickRoom and 1267
  if not id then return rest() end
  local room=not self.weather and Rules.move(self.cart,433,{}) or nil
  self:_before(function()
    self:_display(self:_text(id,nil,"The weather is "..(self.weather or "strange").."."),rest)
  end,Animation.ahead,self.double and self.allies[1] or self.ally,Show.ahead[id],room)
end

-- BattleSetup stores the original party slot. Even after switching, the
-- visible field partner enters on foot while a reserve comes from a Ball.
function Battle:start(game)
  DSStatus.reset()
  self.game=game
  self.audio,self.hud=game.audio,game.hud
  local p=game.player
  self.tile=(game.world:tile(p.map,p.x,p.z) or 0)%256
  self.backdrop=Modes.backdrop(p)
  self.terrain=Modes.terrain(self.tile,self.backdrop)
  -- Cave headers (Union Cave, Slowpoke Well) make the whole floor cave terrain.
  if self.terrain==5 and self.tile~=2 and self.tile~=3 then self.tile=8 end
  local weather=game.world.weather and game.world:weather(p.map) or 0
  self.weather,self.field.weatherTurns=Field.ofHeader(weather),nil
  if weather==1002 then self.field.trickRoom=math.huge end
  Wild.reset(game)
  if self.tutorialMode or game:followerVisible() then self.followerSlot=self.active end
  if self.trainer then
    -- The challenge is already set to go on, so its phase stays.
    self.transition=RedIntro.new(game,self.trainer,Transition.snapshot) or Intro.new(game,self)
    if not self.transition then self:intro() end
  else
    self.phase="transition"
    self.transition=Wipes.new(game) or Intro.new(game,self) or Transition.new(game)
  end
  Lifecycle.battleStarted(self)
end

function Battle:intro()
  self.animated=true
  if not self.trainer then
    self.playerPose={class=self.player.sprite==97 and 1 or 0}
    self:_display(self.message,function()
      self:_display(self:_text(979,self.ally.name),function() self:_ready() end)
      Animation.send(self,self.ally)
    end)
  end
  Animation.open(self)
  if self.trainer then
    for side=1,2 do Gauge.show(self,side,self.anim.length) end
  end
  Printer.start(self,self.anim.length+5)
  if not self.trainer then self.timer=67/30 end
end

-- What is said about two trainers has more than one page.
function Battle:_pages(id,values,words)
  local pages={}
  for page in (Rules.message(self.cart,197,id,values,true) or words):gmatch("[^\r\f]+") do pages[#pages+1]=page end
  return pages
end

-- Shows them. show starts the pictures that belong to the last one.
function Battle:_announce(id,values,words,after,show)
  local pages=self:_pages(id,values,words)
  local function turn(i)
    self:_display(pages[i],i<#pages and function() turn(i+1) end or after,1.8)
    if i==#pages and show then show() end
  end
  turn(1)
end

-- The opening against two trainers, each with a Pokémon. A partner sends one
-- out beside the player's (GetFirstSendOutMessage).
function Battle:_challengeTwo()
  local one,two,partner=self.trainer,self.trainer.partnerTrainer,self.partner
  local ally,second=self.allies[1],self.allies[2]
  local foe1,foe2=self.foes[1].name,self.foes[2].name
  local function ready() self:_ready() end
  local function allies()
    local function show() Opening.send(self,self.allies) end
    if partner then
      return self:_announce(993,{partner.title,partner.name,second.name,ally.name},
        partner.name.." sent out "..second.name.."!\fGo! "..ally.name.."!",ready,show)
    end
    self:_display(second and self:_text(978,{ally.name,second.name},"Go! "..ally.name.." and "..second.name.."!")
      or self:_text(979,ally.name,"Go! "..ally.name.."!"),ready)
    show()
  end
  self:_announce(992,{one.title,one.name,two.title,two.name},one.name.." and "..two.name.." challenge you.",function()
    self:_announce(991,{one.title,one.name,foe1,two.title,two.name,foe2},
      one.name.." sent out "..foe1.."!\r"..two.name.." sent out "..foe2.."!",allies,
      function()
        self.trainerPose=nil
        Opening.send(self,self.foes)
      end)
  end)
end

-- What a trainer says, and who comes out first.
function Battle:_challenge()
  local trainer=self.trainer
  if trainer.partnerTrainer then return self:_challengeTwo() end
  local title,name=trainer.title,trainer.name
  local intro=self:_text(969,{title,name},name.." challenges you.")
  self:_display(intro,function()
    self.trainerPose=nil
    if not self.double then return self:_sendEnemy(1) end
    local ally,second=self.allies[1],self.allies[2]
    local foe1,foe2=self.foes[1].name,self.foes[2].name
    local sent=self:_text(973,{title,name,foe1,foe2},name.." sent out "..foe1.." and "..foe2..".")
    self:_display(sent,function()
      local go=second and self:_text(978,{ally.name,second.name},"Go! "..ally.name.." and "..second.name.."!")
        or self:_text(979,ally.name,"Go! "..ally.name.."!")
      self:_display(go,function() self:_ready() end)
      Opening.send(self,self.allies)
    end)
    Opening.send(self,self.foes)
  end,1.8)
end

-- A separate loan party drives the same Fight, Bag, and capture paths.
-- Input may advance the demonstration but cannot expend a player's items.
function Battle:_guide()
  self.guideTimer=0.8
  if self.panel then
    if self.panel.page=="bag" then self.panel.cursor=2 end
    self.panel:keypressed("z")
  elseif self.turns==0 then self:_select()
  elseif not self.guidePrompt then
    self.guidePrompt=true
    self:_display(self:_text(1226,nil,"Time to try a Poké Ball."),function() self:_choose() end,1.5)
  elseif self.menu=="field" then
    self:_select()
    self.cursor=2
  else self:_select() end
end

function Battle:update(dt)
  if self.transition then
    if self.transition:update(dt) then
      self.transition=nil
      self:intro()
    end
    return
  end
  self.time=self.time+dt
  local after=Printer.advance(self,dt)
  Animation.advance(self,self.anim and self.anim.waitText and after or dt)
  if self.gauges then Gauge.advance(self) end
  Animation.alert(self)
  if self.panel then self.panel:update(dt) end
  if self.emptyPP then
    self.emptyPP=self.emptyPP-dt
    if self.emptyPP<=0 then self.emptyPP=nil end
  end
  if self.blockedNotice then
    self.blockedNotice.timer=self.blockedNotice.timer-dt
    if self.blockedNotice.timer<=0 then self.blockedNotice=nil end
  end
  if self.timer then
    self.timer=self.timer-after
    if self.timer<=1e-6 then self:_advance() end
  elseif self.tutorialMode and self.phase=="choose" then
    self.guideTimer=self.guideTimer-dt
    if self.guideTimer<=0 then self:_guide() end
  end
end

return Battle
