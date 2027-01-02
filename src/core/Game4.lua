-- US HeartGold and SoulSilver. Keep the saved field state separate from
-- transient animation, menu, battle, GPU and cartridge resources.
local Species = require("src.core.game4.Species")
local Records = require("src.core.game4.Records")
local Runtime=require("src.mods.Runtime")
local Cart = require("src.import.gen4.Cart")
local FieldLayer = require("src.core.ds.FieldLayer")
local Companion = require("src.core.ds.Companion")
local SaveData = require("src.core.SaveData")
local Input = require("src.core.Input")
local TextSpeed = require("src.core.game4.TextSpeed")
local GamepadMap = require("src.core.GamepadMap")
local Logger = require("src.core.Logger")
local GameSpeed = require("src.core.GameSpeed")
local FixedStep = require("src.core.FixedStep")
local DeferredWrite = require("src.core.DeferredWrite")
local TouchControls = require("src.core.TouchControls")
local Route = require("src.core.game4.field.Route")
local Preferences = require("src.core.game4.Preferences")
local Tilt = require("src.core.ds.Tilt")
local Actors = require("src.core.game4.Actors")
local World = require("src.core.game4.World")
local Scene = require("src.core.game4.Scene")
local Battle = require("src.core.game4.battle.Battle")
local Blackout = require("src.core.game4.field.Blackout")
local BattleIntro = require("src.core.game4.battle.Intro")
local BugContest = require("src.core.game4.field.BugContest")
local Safari = require("src.core.game4.safari.Zone")
local Wild = require("src.core.game4.battle.Wild")
local Dialogue = require("src.core.game4.Dialogue")
local Hud = require("src.core.game4.Hud")

local Menu = require("src.core.game4.FieldMenu")
local Profile = require("src.core.game4.Profile")
local SaveCheck = require("src.core.game4.SaveCheck")
local State = require("src.core.game4.State")
local ModHost = require("src.core.game4.ModHost")
local DSHost = require("src.mods.DSHost")
local DSMapScripts = require("src.mods.DSMapScripts")
local DSPipelines = require("src.mods.DSPipelines")
local DSScreens = require("src.mods.DSScreens")
local DSRender = require("src.mods.DSRender")
local GameViewport = require("src.render.GameViewport")
local DSHooks = require("src.mods.DSHooks")
local DSWorld = require("src.mods.DSWorld")
local Lifecycle = require("src.core.game4.Lifecycle")
local Ids = require("src.mods.gen4.Ids")
local Font = require("src.core.game4.Font")
local Starter = require("src.core.game4.Starter")

local Roster = require("src.core.game4.battle.Roster")
local Rules = require("src.core.game4.battle.Rules")
local Shiny = require("src.core.game4.battle.Shiny")
local Theme = require("src.core.game4.battle.Theme")
local Trainer = require("src.core.game4.battle.Trainer")
local Inventory = require("src.core.game4.Inventory")
local Events = require("src.core.game4.field.Events")
local Follower = require("src.core.game4.field.Follower")
local PartnerBall = require("src.core.game4.field.PartnerBall")
local Movement = require("src.core.game4.field.Movement")
local Stairs = require("src.core.game4.field.Stairs")
local Threshold = require("src.core.game4.field.Threshold")
local Panel = require("src.core.game4.field.Panel")
local Tiles = require("src.core.game4.field.tiles.Index")
local Wander = require("src.core.game4.field.Wander")
local Travel = require("src.core.game4.field.Travel")
local Rope = require("src.core.game4.field.Rope")
local Registered = require("src.core.game4.field.Registered")
local Choices = require("src.core.game4.field.Choices")
local Shaymin = require("src.core.game4.field.Shaymin")
local Roamer = require("src.core.game4.field.Roamer")
local Egg = require("src.core.game4.field.Egg")
local DayCare = require("src.core.game4.field.DayCare")
local Days = require("src.core.game4.field.Days")
local Phone = require("src.core.game4.field.Phone")
local UnionRoom = require("src.core.game4.field.UnionRoom")
local Plaza = require("src.core.game4.field.UnionPlaza")
local Sound = require("src.core.game4.field.Sound")
local MapMusic = require("src.core.game4.field.MapMusic")
local Poison = require("src.core.game4.field.Poison")
local Costume = require("src.core.game4.field.ops.Costume")
local Unown = require("src.core.game4.Unown")
local FuchsiaGym = require("src.core.game4.FuchsiaGym")
local Aprijuice = require("src.core.game4.Aprijuice")
local Game4 = {}
Game4.__index = Game4
local steps = {up={0,-1}, down={0,1}, left={-1,0}, right={1,0}}
local directions = {"up","down","left","right"}

-- The other games run on FixedStep itself, so it can still hold the frame
-- times and phase of one played earlier. Share only its rules and settings.
local shared={init=true, update=true, endFrame=true, discardCatchup=true, STEP=true, refreshPeriod=true}
local Clock={__index=function(_,key) if shared[key] then return FixedStep[key] end end}

function Game4.new(version)
  version = Cart.normalizeVersion(version)
  local self=setmetatable({version = version, label = Cart.labelFor(version),
    time = 0, stride = 0, toastTimer = 0, input = Input,
    options=SaveData.defaultOptions(), clock=setmetatable({}, Clock)}, Game4)
  self.clock:init(function(dt)
    self:step(dt)
    -- A fast overworld mustn't spend the rest of this frame advancing
    -- an unaccelerated battle, menu or cutscene.
    if self.frameSpeed ~= self:logicSpeed() then self.clock:endFrame() end
  end)
  return self
end

-- math.random starts the same way in every process, so every new game would
-- get the same Trainer ID and starter. LÖVE seeds its own generator: go on
-- from that. Test drivers need the same numbers every time.
function Game4.seed()
  if love.math and love.math.getRandomSeed and not os.getenv("POKEPORT_DRIVER") then
    math.randomseed(love.math.random(0,0x7fffffff))
    require("src.core.game4.Rng").seed(love.math.random(0,0xffff)*65536+love.math.random(0,0xffff))
  end
end

function Game4:load()
  Game4.seed()
  -- Finding the slot can migrate a flat save and register slot1. Keep that
  -- registry in the options snapshot used by F6 and speed changes.
  SaveData.saveFilename(self.version)
  TouchControls:init()
  TouchControls:setHotkeyHandler(function(action,pressed) self:skinAction(action,pressed) end)
  self.touchControls = TouchControls
  self:applyOptions(SaveData.loadOptions())
  self.cart = Cart.cached(self.version)
  ModHost.start(self)
  self.world = World.new(self.cart)
  self.dialogue = Dialogue.new(self.cart)
  Preferences.configureScreens(self,self.options)
  self.scene = Scene.new(self.cart, self.world, self)
  self.font = Font.new(self.cart)
  self.hud = Hud.new(self.cart, self.font)
  self.starterView = Starter.new(self.cart)
  self.audio = require("src.core.game4.Audio").new(self.cart,self.options)
  self.audio.saying=function() return self.player and self.player.chatot end
  Input:init(true,true)
  Input:applyBindings(self.options.bindings)
  self.title = require("src.core.game4.Title").new(self, self:openSlot())
  self.title:startOpening(self)
  DSHost.ready(self)
end

-- OS_ResetSystem after the credits or Frontier: the opening movie and the save read
-- back from disk. Nothing of the old session may be left.
local session={"pc","events","motion","follower","battle","runNext","deferred","buffer","slide","dialog","pages","typed","after",
  "prompt","no","choice","list","menu","fieldPanel","namingScreen",
  "fade","shade","route","tapMark","lowerTap","unlock","menuAway","pressing","scriptDoor","fishing","stepUntil","bumpUntil","matTime",
  "blockedDir","wild","avatarBits","poisonAt","toast","ice","bike","turnGrace","skipStep","showMoney",
  "showSavings","release","mayRelease","comeOut","tucked","floorBox","alarm","phone","lastSelection","hooked","more","marks","followingMon","boxes",
  "bikeLocked","bagPlace","lowerMenu","dowsing","frontier","union","scratched","entered","judged","saveDesk","keepSong","asks",
  "extraKey","itemKey","shortcutHint","player"}
function Game4:restart(skipOpening)
  Plaza.close(self)
  for _,key in ipairs(session) do self[key]=nil end
  self.toastTimer,self.areaTimer=0,0
  if self.audio.restart then self.audio:restart() else self.audio.theme=nil end
  self.world=World.new(self.cart)
  self.scene=Scene.new(self.cart,self.world,self)
  self.title=require("src.core.game4.Title").new(self,self:openSlot())
  if skipOpening then self.title:startTitle(self) else self.title:startOpening(self) end
end

-- Returns the active slot's save. When the slot has one that can't be
-- continued, self.refused says why and Game4:save leaves the slot alone.
function Game4:openSlot()
  State.close(self)
  local save,note=Profile.open(self.world,function(p)
    SaveCheck.prepare(self.cart,p)
    Roamer.prepare(self.cart,p)
  end,self.version)
  self.hasSave=save~=nil
  self.recovered,self.refused=save and note,not save and note or nil
  self.nextSlot=Profile.nextSlot(self.version)
  return save
end

function Game4:changeSlot()
  SaveData.live.setActiveSlot(self.version,self.nextSlot)
  return self:openSlot()
end

function Game4:applyOptions(options)
  self.options = options or self.options
  self.dualScreen = Companion.dual(self.options)
  Preferences.apply(self.options,self.dualScreen)
  if self.canvas and Preferences.configureScreens(self,self.options) then
    self.scene:prepareScreen(self)
  end
  if self.touchControls then
    self.touchControls:applyOptions(Preferences.touchControls(self.options))
  end
end

function Game4:displaysChanged()
  if self.dualScreen ~= Companion.dual(self.options) then self:applyOptions() end
end

-- Buttons of a touch skin that aren't keys or console buttons.
function Game4:skinAction(action,pressed)
  if action=="fast_forward_hold" then
    if pressed and self.skinSpeed==nil then
      self.skinSpeed,self.speedOverride=self.speedOverride or false,4
    elseif not pressed and self.skinSpeed~=nil then
      self.skinSpeed,self.speedOverride=nil,self.skinSpeed or nil
    end
  elseif action=="fast_forward_toggle" then
    if pressed then self:_cycleSpeed(1) end
  elseif action=="cycle_zoom" and pressed then self:zoomStep()
  elseif action=="cycle_tilt" and pressed then self:tiltStep()
  elseif action=="toggle_screens" and pressed then self:toggleScreens()
  elseif action=="item_1" and pressed then self.extraKey="y"
  elseif action=="item_2" and pressed then self.extraKey="u"
  elseif action=="menu" and pressed and self:roaming() then
    self.route=nil
    self:action("escape")
  end
end

-- The lower screen is a touch screen, so buttons make way for it. A single
-- screen is one while it shows a battle, a menu or an app.
function Game4:fitPad()
  local pad=self.touchControls
  Preferences.makeRoom(pad,self.dualScreen)
  local left,top,scale=Preferences.viewport(self.dualScreen)
  if self.dualScreen then pad:keepClear(Preferences.lower())
  elseif self.battle or self.menu or self.pc or self.namingScreen or self.choice then
    pad:keepClear(left,top,512*scale,384*scale)
  else pad:keepClear() end
  pad.idleShoulders=not (self.pc or self.namingScreen or self.player and self.player.settings[5]==1)
end

-- An answer on a single screen lies under the buttons, but comes before them.
function Game4:answerAt(x,y)
  if self.dualScreen or self.pc or self.namingScreen then return end
  x,y=Preferences.touch(x,y)
  if not x then return end
  local l=self.list
  if l then return x>=l.left*2 and y>=l.top*2 and y<(l.top+16*#l.items)*2 end
  if self.title or self.battle or self.menu or self.choice then return end
  return self.dialog and self.prompt and not self.pages[1] and not self:isPrinting()
    and x>=416 and y>=160 and y<288
end

function Game4:writeOptions()
  DeferredWrite.cancel("options")
  -- Slots can change while these options are in use. Write back the current
  -- ones, or a speed change would forget a new slot.
  local disk = SaveData.loadOptions()
  for _,key in ipairs({"saveSlots","cartSlots","playthroughIds"}) do self.options[key]=disk[key] end
  local ok = SaveData.saveSessionOptions(self.options)
  if not ok then self:notice("Could not save options.") end
  return ok
end

function Game4:speedCategory()
  if self.battle then return "battle" end
  if self.menu or self.pc or self.namingScreen or self.choice or self.list then return "menu" end
  return "overworld"
end

local function selectedSpeed(self)
  -- Start each opening at normal speed until the player changes it.
  if self.title then return self.title.speed or 1 end
  return GameSpeed.clamp(self.options[GameSpeed.optionKey(self:speedCategory())])
end

local function nativeSpeed(self)
  if self.speedOverride then return GameSpeed.clamp(self.speedOverride) end
  if self.pc and self.pc.realtime then return 1 end
  return selectedSpeed(self)
end

function Game4:logicSpeed()
  return DSHost.speed(self,nativeSpeed)
end

local function shortcut(self,text)
  self.shortcutHint={text=text,remaining=1.3}
end

function Game4:toggleScreens()
  self.options.dualScreen,self.options.screensPicked=not self.dualScreen,true
  self:applyOptions()
  shortcut(self,self.dualScreen and "Dual screens" or "Single screen")
  return self:writeOptions()
end

function Game4:_cycleSpeed(dir)
  if self.pc and self.pc.realtime then return end
  local speed=GameSpeed.step(selectedSpeed(self),dir)
  if self.title then self.title.speed=speed end
  for _,category in ipairs(GameSpeed.CATEGORIES) do
    self.options[GameSpeed.optionKey(category)]=speed
  end
  shortcut(self,"Speed  "..speed.."×")
  self:writeOptions()
end

local function freeRoaming(self)
  return not (self.title or self.battle or self.menu or self.dialog or self.choice or self.list
      or self.namingScreen or self.pc or not self.player or (self.events and self.events.thread))
end

function Game4:tiltStep()
  if not freeRoaming(self) then return end
  shortcut(self,"Tilt  "..Tilt.cycle(self.options))
  DeferredWrite.schedule("options",function() self:writeOptions() end)
  return true
end

function Game4:zoomStep(dir)
  if not freeRoaming(self) then return end
  Preferences.zoom(self.options,dir)
  shortcut(self,"Zoom  "..require("src.core.ds.Zoom").label(self.options))
  DeferredWrite.schedule("options",function() self:writeOptions() end)
end

function Game4:naming(kind,mon,after)
  self.buffer=nil
  Input:reset()
  self.namingScreen=require("src.core.game4.field.Naming").new(self,kind,mon,function(name)
    self.namingScreen=nil
    after(name)
  end)
end

function Game4:newGame(sprite,name)
  self.player=Profile.new(sprite,name,self.version)
  State.adopt(self,true)
  self:place(true)
  self.fade=0.22
end

function Game4:place(fresh,via)
  local p=self.player
  if fresh or not self.adopted then via="boot";self.world.extras=nil;UnionRoom.resume(p) end
  local warp=self.motion and self.motion.dest
  local after=Lifecycle.enter(self,fresh)
  -- A callback may already have placed another adventure.
  if self.player~=p then return end
  -- Raikou and Entei are somewhere else after Continue, a blackout or Fly.
  -- Doors only add to the places where the player has been.
  if via=="boot" then Roamer.prepare(self.cart,p) end
  Roamer.move(p,p.map,(via=="boot" or via=="respawn") and "fly" or "warp",self.world.random)
  if via~="boot" then Travel.enter(p,true) end
  p.song,self.keepSong=self.keepSong or p.song,nil
  Travel.stop(self)
  -- A scene can leave its pose on the player when it warps away.
  p.hidden,p.jump,p.emote,p.frame=nil,nil,nil,nil
  Phone.stop(self)
  self.world.ride,self.world.quake,self.world.snuff,self.world.mount,self.world.heal=nil,nil,nil,nil,nil
  self.world.pose,self.avatarBits,self.poisonAt=nil,nil,nil
  self.audio.mono = p.settings[4] == 1
  self.motion, self.follower, self.buffer, self.battle, self.runNext = nil, nil, nil, nil, nil
  self.release, self.mayRelease, self.tucked, self.world.ball = self.mayRelease, nil, nil, nil
  self.comeOut = warp and warp.panel and "down" or p.dir
  self.slide=nil
  self.stepUntil,self.bumpUntil=nil,nil
  self.matTime,self.blockedDir,self.wild=nil,nil,nil
  self.route,self.tapMark,self.lowerTap=nil,nil,nil
  if self.scene and self.scene.grass then self.scene.grass.tiles,self.scene.ground.list={},{} end
  Movement.follow(p,nil)
  self.scriptDoor=nil
  if self.scene and self.scene.weather then self.scene.weather:reset() end
  self.areaTimer = 2.4
  self.events=self.events or Events.new(self)
  self.events:enter(via,warp)
  self.audio.theme=function(map) return MapMusic.of(self.player,map) end
  Travel.music(self)
  Sound.ambient(self)
  if after then after() end
end

function Game4:notice(text)
  self.toast, self.toastTimer = text, 2.5
end

Game4.effect = Sound.effect

-- Writes the open adventure without a word. Returns whether it is safe, or
-- why it can't be saved now and whether that only takes a moment.
function Game4:write()
  local ready,why,wait=Lifecycle.prepareSave(self)
  if not ready then return false,why,wait end
  self.player.actors=self.world:snapshot(self.player.map)
  local ran,ok = pcall(self.refused and Profile.saveApart or SaveData.save,self.player)
  self.player.actors=nil
  if not ran then error(ok,0) end
  if ok then
    self.hasSave,self.refused = true,nil
    pcall(Profile.keepSlot,self.version) -- the save itself is safe either way
  end
  return ok
end

function Game4:unsaved(why,wait)
  Logger.warn("%s was not saved: %s",self.label or "HeartGold",why)
  if wait then self:notice("The game can't be saved now.")
  else self:say("The game was not saved. Your last save is safe.\r"..why) end
end

function Game4:save()
  local ok,why,wait=Game4.write(self)
  if why then
    self:unsaved(why,wait)
    return false,why
  end
  -- A script that saves tells about it itself.
  if ok and self.saveDesk then return ok end
  if ok then self:effect("save") end
  self:notice(ok and "Game saved" or "Save failed. Check free space.")
  return ok
end

-- The cartridge distinguishes a line break, a clean page and a one-line
-- scroll. Wrap only if a substitution really exceeds the window.
function Game4:say(text, after, prompt)
  local pages,typed,lines,kept={},{},{},0
  local function push()
    if #lines>0 then pages[#pages+1],typed[#typed+1]=table.concat(lines,"\n"),kept end
    kept=0
  end
  self.more,self.marks=text:find("[\r\f]$")~=nil,nil -- src/render_text.c:252
  text=text:gsub("[\r\n\f]+$","")
  local ink="0"
  for line,control in (text.."\r"):gmatch("([^\r\n\f]*)([\r\n\f])") do
    for _,part in ipairs(self.hud.font:wrap(line,216)) do
      if #lines==2 then push();lines={} end
      lines[#lines+1]=(ink=="0" and "" or "\4"..ink)..part
      ink=part:match(".*\4(%d)") or ink
    end
    if control=="\r" then push();lines={}
    elseif control=="\f" then
      push()
      lines={lines[#lines]}
      -- The line that moves up is already printed.
      kept=lines[1] and #Font.plain(lines[1])+1 or 0
    end
  end
  self.pages,self.typed=pages,typed
  self.dialog, self.after, self.prompt, self.no = table.remove(pages,1), after, prompt, false
  self.textTime,self.loose = table.remove(typed,1) or 0,nil
  return pages[#pages] or self.dialog
end

function Game4:advance(key)
  -- What a registered item says goes away with a direction too.
  if self.loose and steps[key] and not self:isPrinting() then key="x" end
  if self.prompt and not self.pages[1] and steps[key] then
    self.no = not self.no
    self:effect(Sound.select)
  elseif key == "z" or key == "x" or key == "escape" then
    if self:isPrinting() then self.textTime = math.huge; return end
    if self.prompt and not self.pages[1] then self:effect(Sound.prompt) end
    self.dialog, self.textTime = table.remove(self.pages,1), self.typed and table.remove(self.typed,1) or 0
    if not self.dialog then
      local after = self.after
      self.after, self.pages, self.typed, self.prompt = nil, nil, nil, nil
      if after then after(key=="z" and not self.no) end
    end
  end
end

function Game4:isPrinting()
  return self.dialog and self.textTime < #Font.plain(self.dialog)
end

function Game4:talk()
  self.events:talk()
end

function Game4:whiteOut()
  local p=self.player
  local map,x,z=Events.blackoutSpawn(p.spawn)
  p.money=p.money-Rules.fine(p)
  p.flags["2401"]=nil -- whoever travelled with the player is left behind
  self.shade=nil
  DSWorld.blackedOut(self,map,x,z)
  Blackout.open(self,map,function()
    p.map,p.x,p.z,p.y=map,x,z,nil
    p.dir=p.map==63 and "right" or "up"
    self:place(nil,"respawn")
    -- The script that follows opens on black.
    self.shade={out=true,time=1,length=1}
    self.events:begin(p.map==63 and 2012 or 2013)
  end)
end

-- Someone who travels with the player heals the party after every battle that
-- didn't end in a blackout (Task_StartEncounter and Task_WildEncounter).
local function escort(game)
  if game.player.flags["2401"] then Roster.heal(game.cart,game.player) end
end

-- second is the other trainer when two of them spot the player at once.
-- losable is for one after which the story goes on in any case.
function Game4:challenge(kind,id,after,second,losable)
  local events=self.events
  if kind~="trainer" or not events then return self:contest(kind,id,after,second,losable) end
  local thread,actor=events.thread,events.actor
  self.deferred=true
  DSWorld.beforeBattle(self,{trainerClass=Trainer.class(self.cart,id),partyIndex=id,trainerId=id,
    npcId=actor and actor.id},
    function() return events.thread==thread and not self.battle end,
    function() self.deferred=nil;self:contest(kind,id,after,second,losable) end,
    function() self.deferred=nil;events:abort() end)
end

function Game4:contest(kind,id,after,second,losable)
  local p=self.player
  if self.audio.ambient then self.audio:ambient(nil) end
  local savings=p.savings
  local function done(result)
    self.battle=nil
    Phone.fought(self,savings)
    if kind=="trainer" and result=="won" then p.wins=p.wins+1 end
    if result=="won" then escort(self) end
    if result~="lost" or losable then
      self.audio:play(p.map)
      Sound.ambient(self)
      self.fade=0.22
    -- The field doesn't come back before the script blacks out.
    else self.shade={white=true,out=true,time=1,length=1} end
    after(result)
  end
  if kind=="tutorial" then self.battle=Battle.tutorial(self.cart,p,done)
  else
    Records.add(p,9) -- src/encounter.c:725
    self.battle=Battle.trainer(self.cart,p,id,done,second)
  end
  self.battle.losable=losable or nil
  Theme.start(self.audio,kind=="tutorial" and "wild" or Theme.here(p,BattleIntro.song(self.battle)))
  self.battle:start(self)
end

function Game4:capture(record,first,previousBox,after)
  local p,battle=self.player,self.battle
  if battle.claimed then previousBox=nil end
  local function finish()
    self.battle,self.fade=nil,0.22
    self.audio:play(p.map)
    Sound.ambient(self)
    if after then after("caught") end
  end
  local function nickname()
    self.battle=battle
    if battle.claimed then return finish() end
    local verdict=DSHooks.nickname(battle,record,battle.foe.name)
    if verdict~=true then
      if verdict then record.nickname,battle.foe.name=verdict,verdict end
      if previousBox then return battle:boxNotice(previousBox,finish) end
      return finish()
    end
    battle:nickname(function(yes)
      if yes then
        self.battle=nil
        self:naming("pokemon",record,function(nick)
          record.nickname=nick
          if nick and nick~="" then Records.add(p,50) end -- src/battle/battle_command.c:6972
          if not previousBox then return finish() end
          self.battle=battle
          if nick and nick~="" then battle.foe.name=nick end
          battle:boxNotice(previousBox,finish)
        end)
      elseif previousBox then battle:boxNotice(previousBox,finish)
      else finish() end
    end)
  end
  if not p.dex or not first then return nickname() end
  battle:register(function()
    self.battle=nil
    self.fieldPanel=true
    self.menu=require("src.core.game4.Dex").entry(self.cart,p,record.species,function()
      self.menu,self.fieldPanel=nil,nil
      nickname()
    end,record)
    -- Its own flow plays the cry. The battle's ground stays on the lower screen.
    self.menu.audio,self.menu.game,self.menu.back=self.audio,self,battle.ui and battle.ui.back
  end)
end

-- after is for a battle inside a field script. The script itself blacks out
-- after a loss, so that isn't done, or paid for, twice.
-- roamer is the record of a Pokémon that wanders between the Routes.
-- how comes from a script, see StaticBattle.lua.
function Game4:startBattle(species, level, after, roamer, roamerId, how)
  local p = self.player
  if not after and BugContest.active(p) then
    return require("src.core.game4.battle.BugContest").start(self,species,level)
  elseif not after and Safari.active(p) then
    return require("src.core.game4.battle.Safari").start(self,species,level)
  end
  Records.add(p,8) -- src/encounter.c:356
  if self.audio.ambient then self.audio:ambient(nil) end
  Phone.stop(self)
  local first=not p.caught[Species.key(species)]
  local previousBox=#p.party==6 and (p.activeBox or 1)
  local savings=p.savings
  if species==Unown.species then how=how or Unown.wild(self) end
  local function done(result,record)
    Phone.fought(self,savings,true)
    if not after then Roamer.afterBattle(p,p.map,self.battle,result,self.world.random) end
    if result~="lost" then escort(self) end
    if result=="caught" and record then return self:capture(record,first,previousBox,after) end
    self.battle = nil
    if result == "lost" and not after then return self:whiteOut()
    elseif result == "won" then p.wins = p.wins + 1 end
    if result ~= "lost" then
      self.fade = 0.22
      self.audio:play(p.map)
      Sound.ambient(self)
    else self.shade={white=true,out=true,time=1,length=1} end
    if after then after(result) end
  end
  self.battle = roamer and Battle.roamer(self.cart,p,roamer,roamerId,done)
    or Battle.new(self.cart,p,species,level,done,how)
  Theme.start(self.audio,Theme.wild(p,species))
  if roamer and DSHooks.live(self) and Runtime.wants("roamer.encountered") then
    Runtime.emit("roamer.encountered",{index=roamerId+1,slot=roamer,species=species,level=level,mapId=Ids.map(p.map)})
  end
  self.battle:start(self)
end

local obstacles={object="entity",boundary="bounds"}
local function clearing(self,dir)
  local p,d=self.player,steps[dir]
  local x,z=p.x+d[1],p.z+d[2]
  local cell=self.world:cell(p.map,x,z)
  if not cell or not self.world:tile(p.map,x,z) then return nil,"boundary" end
  return {map=cell.map,x=x,z=z,y=p.y and self.world:height(cell.map,x,z,p.y),dir=dir,jump=false,warp=false,
    liftUp=p.liftUp}
end

local function redirect(self,dest)
  local map,x,z=DSWorld.warp(self,dest.map,dest.x,dest.z,{x=dest.fromX,y=dest.fromZ})
  if not map then return dest end
  if not self.world:canStand(map,x,z,nil,nil,true) then
    Logger.warn("warp.destination answered a blocked tile: %s,%s",x,z)
    return dest
  end
  dest.map,dest.x,dest.z,dest.toX,dest.toZ=map,x,z,x,z
  dest.y=dest.y and map~=135 and self.world:height(map,x,z) or nil
  dest.stairs,dest.panel=nil,nil
  return dest
end

-- coasting is a tile that the Bicycle rolls on without any input. how is set
-- when the ground moves the player, by a tile rule's arrive or its destination:
-- ticks is the time for the step and pose(hero,ticks) changes how the player
-- looks after so many of them. Such a step makes no footfall and no bump.
function Game4:walk(dir,coasting,how)
  local p = self.player
  local riding=Travel.riding(p) and not how
  if riding and Travel.turn(self,dir) then return end
  local turning=p.dir~=dir
  if turning then self.stride,self.runNext,self.bumpUntil=0,nil,nil end
  p.dir = dir
  local dest,reason,other = self.world:step(p.map,p.x,p.z,dir,p.starter,p.liftUp,{y=p.y,travel=p.travel})
  local allowed=DSWorld.collision(self,dest~=nil,dir,obstacles[reason] or reason)
  if dest and not allowed then dest,reason,other=nil,nil,nil
  elseif allowed and not dest then dest,reason=clearing(self,dir) end
  if not dest then
    if reason=="object" and Tiles.bump(self,other,dir,how and "slide" or turning and "turn") or how then return end
    if riding then Travel.bump(self) end
    -- Wall bumps are 16 ticks of walking in place plus completion.
    -- Holding the direction polls this function every display frame.
    if not self.bumpUntil or self.time>=self.bumpUntil then
      if not FuchsiaGym.bump(self,dir) then self:effect("bump") end
      self.bumpUntil=self.time+17/Movement.rate
      if reason=="boundary" then self:notice("The way ahead isn't open yet.") end
    end
    return
  end
  if coasting and dest.warp then return Travel.stop(self) end
  self.bumpUntil=nil
  if dest.play then return dest.play(self) end
  how=how or dest.ruled and dest or nil
  if not how then self.stride = 1 + self.stride % 2 end
  local bike=riding and Travel.pace(self,coasting)
  local ticks = how and how.ticks or bike and bike.ticks or p.travel=="surf" and (dest.land and 8 or 4)
    or p.shoes and (Input:isDown("b") or p.run) and 4 or 8
  local runStart=not how and not p.travel and ticks==4 and not dest.jump and (self.runNext or 0) or nil
  self.runNext=runStart and (runStart+ticks)%16 or nil
  if dest.warp then
    dest=redirect(self,dest)
    Phone.stop(self)
    Rope.mark(self,dest)
    p.dynamicWarp=dest.back or p.dynamicWarp
    local transition=dest.panel and Panel or dest.stairs and Stairs or Threshold
    local along=Follower.allowed(self,dest.map)
    local calls=self:followerVisible() and not p.travel and (dest.panel or not along)
    self.motion=transition.new(self,dest,self.stride,ticks,turning)
    self.motion.runStart=runStart
    if calls then PartnerBall.leave(self.motion,self.motion.tick+(self.motion.door and 0 or self.motion.approach)) end
    -- See Game4:place. From a panel it always comes out of its Ball.
    self.mayRelease=dest.panel and along or not dest.panel and not Follower.allowed(self,p.map) or nil
    return
  end
  PartnerBall.step(self)
  local duration=(dest.jump and 16 or ticks)/Movement.rate
  if not how then
    duration=DSWorld.speed(self,duration,{onBike=riding==true,surfing=p.travel=="surf",
      running=not p.travel and ticks==4,dir=dir})
  end
  self.motion = {dest=dest, elapsed=0, duration=duration,
    ticks=ticks,runStart=runStart,bike=bike,how=how}
  -- What counts as a step, on land and over a ledge only on the Bicycle.
  if p.travel~="surf" and not how and (riding or not dest.jump) then Aprijuice.walked(p,riding) end
  -- Off the water it is one jump, and the Pokémon stays behind.
  if dest.land then self.world.mount={x=p.x,z=p.z,dir=dir} end
  local hop=dest.jump or dest.land
  local grass=self.scene and self.scene.grass
  if grass then
    local ground,f=self.scene.ground,self:followerVisible() and self.follower
    if not hop then
      grass:step(dest,self.time)
      if p.travel~="surf" then ground:step(p,dest,self.time,ticks) end
    end
    if f then
      grass:step(p,self.time)
      if Follower.large(self) and f.z==p.z then grass:step({map=p.map,x=f.x,z=f.z},self.time) end
      if f.x~=p.x or f.z~=p.z then ground:step({map=p.map,x=f.x,z=f.z,y=f.y},p,self.time,ticks) end
    end
  end
  if hop then self:effect("jump")
  elseif not how then Sound.step(self,dest,ticks==4) end
end

function Game4:arrive()
  local p, dest = self.player, self.motion.dest
  if dest.jump or dest.land then
    self:effect(1606)
    if self.scene and self.scene.grass then
      self.scene.grass:step(dest,self.time)
      self.scene.ground:land(dest.map,dest.x,dest.z,dest.y,self.time)
    end
  end
  if p.starter and not p.travel then
    local f=self.follower
    self.follower = not self.tucked and Follower.allowed(self,dest.map) and {x=p.x, z=p.z, y=p.y,
      dir=f and PartnerBall.toward(f,p) or p.dir, hop=dest.jump and p.dir or nil} or nil
  end
  local changed = dest.map~=p.map
  local running = self.motion.ticks==4 and not p.travel
  local carried = self.motion.how and self.motion.how~=dest
  p.x, p.z, p.y, p.map, p.liftUp = dest.x, dest.z, dest.y, dest.map, dest.liftUp
  self.matTime=self.time
  self.motion = nil
  if dest.land then Travel.ashore(self) end
  Sound.ambient(self)
  if changed then
    self.areaTimer=2.4
    Roamer.move(p,p.map,"step",self.world.random)
    Travel.enter(p)
    Travel.music(self,nil,60,Travel.riding(p))
    self.events:enter("connection")
  end
  Lifecycle.stepped(self)
  local scene=self.events.thread
  local on,how=Tiles.arrive(self,dest)
  self.slide=on and {dir=on,how=how or {}} or nil
  -- A tile that starts a scene of its own ends the step before it counts.
  if p.starter and not carried and not self.slide and self.events.thread==scene then Follower.step(self) end
  if changed then self.events:update(0) end
  if self.events.thread then return end
  if DSMapScripts.stepped(self) then return self.slide and self:slideOn() end
  if dest.lift then self:effect("lift"); self.follower=nil;return end
  if self.events:step() then return end
  -- The original counts no steps and starts no wild battles on the way. The
  -- last tile isn't counted either, but something wild may wait there.
  if self.slide then return self:slideOn() end
  if not carried then
    Aprijuice.step(self.cart,p)
    local survived=Poison.step(self)
    if survived then return self.events:begin(survived) end
    if DayCare.step(self.cart,p) and p.calls[tostring(Phone.eggFound)] then Phone.soon(self) end
    if Egg.step(self.cart,p) then return self.events:begin(2021) end
  end
  if p.starter then
    if not carried and (p.repel or 0)>0 then
      p.repel=p.repel-1
      if p.repel==0 then return self.events:begin(2022) end
    end
    local context=Wild.step(self,running)
    if not context then return end
    local species, level, roamer, roamerId = DSHooks.encounter(self, Ids.map(p.map), context.surf and "water" or "land",
      function() return self.world:encounter(p.map, p.x, p.z, nil, context) end,
      context.contest and "contest" or context.safari and "safari" or nil)
    if species and ((p.repel or 0)==0 or level>=p.party[Roster.first(p) or 1].level) then
      self.buffer = nil
      self:startBattle(species, level, nil, roamer, roamerId)
    end
  end
end

-- The step that the ground asked for, at once or after the scene it met.
function Game4:slideOn()
  local slide=self.slide
  self.slide,self.route=nil,nil
  self:walk(slide.dir,nil,slide.how)
end

function Game4:action(key)
  if self.motion and self.motion.update then return end
  if self.pc then return self.pc:action(key) end
  if self.namingScreen then return self.namingScreen:action(key=="escape" and "start" or key) end
  if self.unionUi and not self.menu then return Plaza.key(self,key) end
  if Choices.action(self,key) then return end
  if self.list then
    local l=self.list
    if key=="z" or not l.must and (key=="x" or key=="escape") then
      self:effect(key=="z" and Sound.select or Sound.cancel)
      self.list=nil
      -- B stands for the last button, where the list is one of buttons.
      l.done(key=="z" and l.items[l.cursor].value or l.items.buttons and l.items[#l.items].value or 0xfffe)
    elseif key=="up" or key=="down" then
      l.cursor=(l.cursor-1+(key=="up" and -1 or 1))%#l.items+1
      self:effect(Sound.select)
    end
    return
  end
  if self.title then return self.title:action(self, key) end
  if self.battle then return self.battle:keypressed(key) end
  if self.dialog then return self:advance(key)
  elseif self.choice then return self.starterView:action(key)
  elseif self.menu and self.fieldPanel then return self.menu:keypressed(key)
  elseif self.menu then return self.menu:action(self,key)
  elseif self.events and (self.events.thread or self.events.checkFrame or self.scene:lifting()) then return
  elseif self.motion or self.fade then
    self.buffer = key
  elseif key == "escape" then
    self:effect(1532)
    self.lowerMenu = nil
    self.menu = Menu.new(self)
  elseif key == "select" and self.player.canSave and not BugContest.active(self.player)
      and not Safari.active(self.player) then
    self:say("Save and return to the launcher?",function(yes)
      if yes and self:save() then self.returnToLauncher() end
    end,true)
  elseif key == "z" then self:talk()
  elseif steps[key] then
    -- From a standstill, a short press in a new direction turns in place
    -- like HeartGold on DS; holding continues walking once turnGrace ends,
    -- and turning mid-walk steps immediately.
    local p,f,d=self.player,self.follower,steps[key]
    local standing=not (self.matTime and self.time-self.matTime<1.5/Movement.rate)
    if p.dir~=key and standing and not Travel.riding(p) then
      local towardFollower=f and f.x==p.x+d[1] and f.z==p.z+d[2]
      p.dir=key
      self.stride,self.runNext,self.bumpUntil=0,nil,nil
      self.turnGrace=self.time+(towardFollower and 0.12 or 3/Movement.rate-1e-8)
    else self:walk(key) end
  end
end

function Game4:finishWarp()
  local m,p=self.motion,self.player
  self.motion=nil
  -- Keep polling held directions after the landing and any entry script.
  -- Some stairs turn the player around, so the very same input would
  -- immediately take the paired warp back. Only that exit needs a release.
  if m.heading~=m.dest.dir then
    local nextStep=self.world:step(p.map,p.x,p.z,m.heading,p.starter,p.liftUp,{y=p.y})
    if nextStep and nextStep.warp and nextStep.fromX==m.dest.toX and nextStep.fromZ==m.dest.toZ then
      self.blockedDir=m.heading
    end
  end
end

function Game4:updateMotion(dt)
  local m=self.motion
  if m.update then return m:update(self,dt) end
  m.elapsed=m.elapsed+dt
  if m.elapsed+1e-8>=m.duration then self:arrive() end
end

function Game4:update(dt)
  if self.paused then return end
  Companion.update(self)
  -- Keep the shortcut visible for the same duration even at 200×.
  if self.shortcutHint then
    self.shortcutHint.remaining=self.shortcutHint.remaining-dt
    if self.shortcutHint.remaining<=0 then self.shortcutHint=nil end
  end
  DeferredWrite.tick()
  dt = math.min(dt, 0.1)
  self.frameSpeed=self:logicSpeed()
  self.clock.maxAccum=FixedStep.catchupLimit(self.frameSpeed,dt)
  self.clock:update(dt,self.frameSpeed)
  self.audio:update(dt,true)
  DSPipelines.update(self,dt)
  Tilt.update(dt)
end

local function escapeRope(game)
  local p=game.player
  p.escapeRope=nil
  local dest=Rope.target(game.world,p)
  if not dest then
    -- The bag has already closed. Never charge for a blocked return.
    Inventory.add(p,78)
    return game:notice(game.dialogue:message(40,37,p.name))
  end
  require("src.core.game4.field.Escape").rope(game,dest)
end

-- The field can accept movement once the menu is out of the way.
local function fieldReady(self)
  local events=self.events
  return self.player and events and not (events.thread or events.checkFrame or self.title or self.battle
    or self.dialog or self.list or self.pc or self.namingScreen or self.choice or self.fade or self.deferred
    or self.unionRoom and self.unionRoom.open
    or self.scene:lifting())
end

function Game4:roaming()
  return not self.menu and fieldReady(self)
end

function Game4:step(dt)
  if DSScreens.isOpen(self) then
    if self.audio.advance then self.audio:advance(dt) end
    Sound.update(self)
    return DSScreens.step(self,dt)
  end
  self.time = self.time + dt
  if self.audio.advance then self.audio:advance(dt) end
  if self.title then self.title:update(self,dt) end
  Sound.update(self)
  self.areaTimer = math.max(0, (self.areaTimer or 0) - dt)
  self.toastTimer = math.max(0, (self.toastTimer or 0) - dt)
  if self.player then self.player.playtime = self.player.playtime + dt end
  if self.dialog then
    local speed = TextSpeed(self.player.settings)
    self.textTime = self.textTime + dt * (Input:isDown("b") and 180 or speed)
  end
  if self.menu then self.menu:update(dt) else self.fieldPanel=nil end
  Choices.update(self,dt)
  if self.choice then self.starterView:update(dt) end
  if self.dowsing then self.dowsing:update(dt) end
  PartnerBall.update(self)
  if self.pc then self.pc:update(dt) end
  local lifting=self.scene:lifting()
  self.scene:update(dt)
  if lifting and not self.scene:lifting() then self:effect("liftStop") end
  if self.events then
    if self.player.escapeRope and not self.menu then escapeRope(self) end
    if not self.motion then self.events:update(dt) end
  end
  if self.battle then self.battle:update(dt)
  elseif self.fade then
    self.fade = self.fade - dt
    if self.fade <= 0 then self.fade = nil end
  elseif self.motion then self:updateMotion(dt) end
  if self:roaming() then
    if self.player.day then Days.update(self.player,self.cart) end
    Phone.update(self)
    if not (self.motion and self.motion.update) then Wander.update(self,dt) end
  end
  Phone.sound(self,dt)
  Plaza.step(self,dt)
  DSHost.step(self,dt)
  Input:step()
  if self.menu and self.menu.recomp and self.menu.recomp:captureInput() then return end
  if self.blockedDir and not Input:isDown(self.blockedDir) then self.blockedDir = nil end
  -- Y and X of the DS: a registered item in the field, and the Pokédex.
  if Input:wasPressed("y") then self.extraKey=(Input:isDown("r") or Input:wasPressed("r")) and "u" or "y"
  elseif Input:wasPressed("x") then self.extraKey="c" end
  local extra,panel=self.extraKey,self.menu and (self.fieldPanel and self.menu or self.menu.panel)
  panel=panel and (panel.bag or panel).allKeys
  if not self.pc then self.extraKey=nil end
  if not self:roaming() then self.itemKey=nil
  elseif extra=="y" or extra=="u" then self.itemKey=extra=="y" and 1 or 2 end
  if self.slide and not self.motion and self:roaming() then return self:slideOn() end
  local key
  if Input:wasPressed("start") then key = "escape"
  elseif Input:wasPressed("a") or (self.player and self.player.settings[5]==1 and Input:wasPressed("l")) then key = "z"
  elseif Input:wasPressed("select") then key = "select"
  elseif Input:wasPressed("b") then key = "x"
  elseif self.pc or self.namingScreen or panel then
    key = Input:wasPressed("l") and "l" or Input:wasPressed("r") and "r" or nil
  end
  for _, dir in ipairs(directions) do
    if not key and Input:wasPressed(dir) then key = dir end
  end
  if panel and not key and (extra=="y" or extra=="c") then key=extra end
  -- src/field/field_control.c:151, src/start_menu.c:576
  if extra=="c" and not key and (self:roaming() or Menu.isRoot(self.menu)) then key="escape" end
  if key then self.buffer,self.route,self.lowerTap = nil,nil,nil; return self:action(key) end
  -- After the keys, or one meant for the question would answer its list.
  if self.asks and self.dialog and not self.pages[1] and not self:isPrinting() then
    self.asks=nil
    return self:advance("z")
  end
  if not self.motion and self:roaming() then
    if BugContest.update(self) or Shaymin.land(self) or Phone.try(self) then self.route,self.lowerTap=nil,nil; return end
    if self.itemKey then
      local slot=self.itemKey
      self.itemKey,self.route,self.lowerTap=nil,nil,nil
      return Registered.use(self,slot)
    end
    if self.lowerTap then
      local at=self.lowerTap
      self.lowerTap=nil
      return Menu.touchLower(self,at[1],at[2])
    end
    if self.buffer then
      key, self.buffer = self.buffer, nil
      return self:action(key)
    end
    for _, dir in ipairs(directions) do
      if dir ~= self.blockedDir and Input:isDown(dir) and self.time>=(self.turnGrace or 0) then
        self.route=nil
        return self:walk(dir)
      end
    end
    if self.route then return Route.follow(self) end
    local roll=Travel.coast(self)
    if roll then self:walk(roll,true) end
  elseif not self.motion then self.route,self.lowerTap=nil,nil; Travel.stop(self) end
end

local function interpolate(a, b, t) return a + (b - a) * t end
-- Heights are missing until the first step after loading, and in Violet Gym.
local function between(a, b, t) return a and b and interpolate(a, b, t) or a or b end

function Game4:followerVisible()
  local f,p=self.follower,self.player
  -- Another Pokémon may have come to the front in the menu.
  if f and not Follower.allowed(self,p.map) then self.follower,f=nil,nil end
  return f and not f.hidden and (f.talking or f.fresh or f.hop or (f.moving and (f.x~=p.x or f.z~=p.z))
    or math.abs(f.x-p.x)+math.abs(f.z-p.z)==1)
end

function Game4:cast()
  local p, m = self.player, self.motion
  local t = 0
  local landing = m and m.dest and m.dest.land
  local hero = {x=p.x, z=p.z, floor=p.y, dir=p.dir, sprite=landing and p.sprite or Travel.sprite(p),
    frame=p.frame or 0,jump=p.jump,emote=p.emote,hidden=p.hidden,surf=p.travel=="surf" and not landing or nil}
  if m and m.position then
    t=m:position(hero,self.scene)
  elseif m then
    t=m.elapsed/m.duration
    hero.target,hero.from=m.dest,p
    hero.frame=m.how and 0 or Movement.pose(t*m.ticks,m.ticks,self.stride)
    if m.runStart then hero.runTick=m.runStart+t*m.ticks
    elseif m.bike then hero.runTick=Travel.pedal(m.bike,t*m.ticks) end
    hero.x, hero.z = interpolate(p.x, m.dest.x, t), interpolate(p.z, m.dest.z, t)
    hero.floor = between(p.y, m.dest.y, t)
    if m.dest.jump or landing then hero.jump = math.sin(t * math.pi) * 10 end
    if m.how and m.how.pose then m.how.pose(hero,t*m.ticks) end
  end
  Costume.dress(self,hero)
  if self.fishing then self.fishing:pose(hero) end
  local cast = {hero}
  local f = self.follower
  if self:followerVisible() then
    -- It looks the way it walked last, also when the player turns around it.
    local dir = f.hop or m and not m.how and PartnerBall.toward(f,p) or f.dir or "down"
    local lead = p.party[Roster.first(p) or 1]
    -- Whoever is carried stands still, but the Pokémon behind keeps walking.
    local frame = m and t<1 and (m.how and m.how~=m.dest and Movement.pose(t*m.ticks,m.ticks,self.stride) or hero.frame) or 0
    if f.fresh then frame=0 end
    cast[2] = {sprite=Actors.follower(lead.species,self.flying or lead.form,lead.gender), shiny=Shiny.of(p,lead), x=interpolate(f.x, p.x, t), z=interpolate(f.z, p.z, t),
      floor=between(f.y, p.y, t),
      dir=f.facing or f.turned and f.dir or dir, frame=f.frame or frame, jump=f.jump, emote=f.emote, scale=f.scale}
    if m and not m.position then cast[2].target,cast[2].followFrom,cast[2].from=p,f,f end
    f.large=Follower.large(self)
    cast[2].large=f.large
    if f.hop and m and m.ticks then cast[2].jump=Follower.hop(self,lead,t*m.duration*Movement.rate,m.duration*Movement.rate) end
    PartnerBall.pose(self,cast[2])
  end
  return cast
end

function Game4:field()
  if (self.dualScreen or not self.menu or self.menu.overField) and not self.choice then
    self.scene.zoom,self.scene.tilt=Preferences.scale(),Tilt.angle()
    local cast=self:cast()
    local m=self.motion
    local escalator=m and m.escalator and m:escalatorFrame()
    self.scene.passage=m and type(m.camera)=="function" and m or nil
    self.scene.climbing=m and m.ladder and m.entering
    local function paint(layer)
      self.fieldHost=layer
      DSPipelines.draw(self,self.scene,function()
        self.scene:draw(self.player.map,cast[1].x,cast[1].z,cast,self.time,escalator,
          m and m.door or self.scriptDoor)
      end,function() self.scene:overlay() end)
      self.fieldHost=nil
      Poison.draw(self)
      Route.draw(self)
    end
    if self.world.legend then
      self.layer=nil
      paint()
    else FieldLayer.draw(self,self.scene.zoom,self.options,false,paint) end
    self.scene.passage,self.scene.climbing=nil,nil
  end
  love.graphics.push("all")
  love.graphics.scale(2)
  if self.motion and self.motion.card then self.motion:draw() end
  if self.unionRoom and (self.dualScreen or not self.menu) then self.unionRoom:drawTags() end
  local chooses=Choices.list(self)
  if self.dualScreen and (self.menu or self.list and not chooses) then
    Menu.drawStrip(self)
    self:screen(2)
    if self.list then Menu.drawLower(self) end
  end
  if self.fieldPanel and self.menu then self.menu:draw()
  else self.hud:draw(self) end
  if self.dualScreen and not self.menu and not self.choice and (chooses or not self.list) then
    self:screen(2)
    Menu.drawLower(self)
    self.hud:fade(self,true)
  end
  if not self.menu then Plaza.draw(self) end
  love.graphics.pop()
end

function Game4:screen(index)
  love.graphics.setCanvas({index==2 and self.dualScreen and self.bottom or self.canvas, depthstencil=self.depth})
  -- Both screens share depth. Clear it on every switch.
  love.graphics.clear(false,false,true)
end

function Game4:draw()
  local g = love.graphics
  g.push("all")
  g.origin()
  -- Resolve the mod viewport before sizing either DS screen for this frame.
  DSRender.begin(self)
  self.layer=nil
  if self.options.highResModels and Preferences.configureScreens(self,self.options) then
    self.scene:prepareScreen(self)
  end
  if self.dualScreen then
    self.bottom=self.bottom or Preferences.newScreen(self.modelDpi)
    self:screen(2)
    g.clear(0,0,0,1,0,1)
  end
  self:screen(1)
  g.clear(0, 0, 0, 1, 0, 1)
  g.setColor(1, 1, 1, 1)
  if self.pc then
    if self.dualScreen then self:screen(2) end
    g.push("all");g.scale(2);self.pc:draw();g.pop()
  elseif self.namingScreen then g.push("all");g.scale(2);self.namingScreen:draw();g.pop()
  elseif self.title then self.title:draw(self)
  elseif self.battle then self.battle:draw() else self:field() end
  if self.scene and self.scene.weather then
    if self.menu and Menu.isRoot(self.menu) and not self.battle then self.scene.weather:stay(self.time) end
    local rain=self.scene.weather:sound()
    if self.audio and self.audio.loop then self.audio:loop(rain) end
  end
  if DSScreens.isOpen(self) then
    self:screen(1)
    g.push("all");g.scale(2);DSScreens.draw(self);g.pop()
  end
  if self.shortcutHint then
    self:screen(1)
    g.push("all");g.origin();g.scale(2);self.hud:shortcut(self.shortcutHint.text);g.pop()
  end
  GameViewport.setTarget()
  g.setColor(1, 1, 1, 1)
  Preferences.present(self.canvas,self.dualScreen and self.bottom or nil,self)
  g.pop()
  if GameViewport.active() then GameViewport.setTarget() end
  DSHost.hud(self,Preferences.hudViewport)
  DSRender.finish(self)
  if self.touchControls then self:fitPad(); self.touchControls:draw() end
end

function Game4:pointer(x, y)
  if DSScreens.isOpen(self) then return end
  local ux,uy=x,y
  if self.unionUi and not self.menu and not self.pc then return Plaza.pointer(self,x,y) end
  if self.dualScreen then
    x,y=Preferences.touch(ux,uy,true,true)
    if x then
      if self.pc and self.pc.upper then return self.pc:pointer(x/2,y/2,true) end
      return self:tapField(x,y,ux,uy)
    end
  end
  x,y=Preferences.touch(ux,uy,self.dualScreen)
  if not x then
    x,y=Preferences.beyond(self,ux,uy)
    if x and not (self.title or self.battle or self.menu or self.list or self.choice or self.prompt or self.events.thread and not self.dialog) then
      return self:tapField(x,y,ux,uy)
    end
    return
  end
  if self.pc then return self.pc:pointer(x/2,y/2) end
  if self.namingScreen then return self.namingScreen:pointer(x/2,y/2) end
  if Choices.pointer(self,x/2,y/2) then return end
  if self.list then
    local l,rows = self.list,math.min(#self.list.items,8)
    local row = math.floor((y/2-l.top)/16)+1
    if x>=l.left*2 and row>=1 and row<=rows then
      l.cursor=row+math.max(0,math.min(l.cursor-math.ceil(rows/2),#l.items-rows))
      self:action("z")
    end
    return
  end
  if self.fieldPanel and self.menu then return self.menu:mousepressed(x,y,1) end
  if self.title then return self.title:pointer(self, x, y) end
  if self.battle then return self.battle:mousepressed(x, y, 1) end
  if self.choice then
    return self.starterView:touch(x/2,y/2)
  elseif self.menu then return self.menu:pointer(self,x/2,y/2)
  elseif self.prompt and not self.pages[1] and not self:isPrinting() then
    if x < 416 or y < 160 or y >= 288 then return end
    self.no = y >= 224
  elseif not self.dialog then
    if self.events.thread then
      -- Reeling in is all that a touch can do while something else goes on.
      if self.fishing then self.fishing:tap() end
      return
    end
    if self.dualScreen then return Menu.touchLower(self,x/2,y/2) end
    if x > 432 and y < 55 then return self:action("escape") end
    return self:tapField(x,y,ux,uy)
  end
  self:action("z")
end

-- A tap on the field itself, which is the upper of two screens. x and y are
-- pixels of the picture, wx and wy of the window.
function Game4:tapField(x,y,wx,wy)
  -- A thumb that misses a button must not walk off.
  if self.touchControls and self.touchControls:near(wx,wy) then return end
  if self.dialog and not self.choice and not (self.prompt and not self.pages[1]) then
    return self:action("z")
  end
  if self.battle then return self.battle:tapField(x/2,y/2) end
  if not fieldReady(self) then return end
  if self.menu then
    if not self.dualScreen or not Menu.isRoot(self.menu) then return end
    self.menu:action(self,"x")
  end
  Route.tap(self,x,y)
end

function Game4:mousepressed(x, y, button, istouch)
  if button == 1 and not istouch then self:pointer(x, y) end
end
-- The on-screen buttons come first. Any other touch is the stylus.
function Game4:touchpressed(id, x, y)
  -- While a control is being rebound, any touch cancels.
  local page=self.menu and self.menu.recomp and self.menu.recomp:top()
  if page and page.capture then return page:endCapture() end
  if self.touchControls and id~="companion" then
    self:fitPad()
    if not self:answerAt(x,y) and self.touchControls:touchpressed(id,x,y) then return end
  end
  self:pointer(x, y)
end
function Game4:touchmoved(id, x, y)
  if self.touchControls then self.touchControls:touchmoved(id,x,y) end
end
function Game4:touchreleased(id, x, y)
  if self.touchControls then self.touchControls:touchreleased(id,x,y) end
end
-- A controller puts the buttons away until the next touch.
local function usingPad(game)
  if game.touchControls then game.touchControls:noteGamepad() end
end
function Game4:keypressed(key,isrepeat,scancode)
  -- Input tracks holds. A repeated press would also cancel an armed binding.
  if isrepeat then return end
  if not Input.captureArmed and not (Input.keyBindings and Input.keyBindings[key]) then
    if key=="f6" then return self:toggleScreens() end
    if key=="u" then self.extraKey=key; return end
    local hot=Input.hotkeyKey(key,scancode)
    if hot=="1" or hot=="0" then return self:_cycleSpeed(hot=="1" and 1 or -1) end
    if hot=="3" then return self:tiltStep() end
    if hot=="4" then return self:zoomStep() end
    if key=="-" or key=="kp-" then return self:zoomStep(-1) end
    if key=="=" or key=="+" or key=="kp+" then return self:zoomStep(1) end
    if DSPipelines.hotkey(self,key,self:roaming(),self.options) then return end
  end
  Input:keypressed(key)
end

function Game4:wheelmoved(_,y)
  if y~=0 then self:zoomStep(y>0 and 1 or -1) end
end

function Game4:gamepadpressed(joystick,button)
  usingPad(self)
  Input:padEventSeen(button)
  local action=not Input.captureArmed and Input:padAction(button,true)
  if action then return self:_cycleSpeed(action=="speedUp" and 1 or -1) end
  if require("src.core.ds.Controls").tilts(self,button,self.selectHeld) then
    self.selectHeld="used"
    return
  end
  if not Input.captureArmed and Input.padBindings[button]=="select" and freeRoaming(self) then
    self.selectHeld="alone"
    return
  end
  Input:gamepadpressed(joystick,button)
end

function Game4:gamepadreleased(joystick,button)
  if self.selectHeld and Input.padBindings[button]=="select" then
    local alone=self.selectHeld=="alone" and freeRoaming(self)
    self.selectHeld=nil
    if alone then self:action("select") end
    return
  end
  Input:gamepadreleased(joystick,button)
end

function Game4:gamepadaxis(joystick,axis,value)
  if math.abs(value)>0.5 then usingPad(self) end
  local trigger,phase=Input:triggerAxis(axis,value)
  if trigger then
    if phase=="pressed" then self:gamepadpressed(joystick,trigger)
    elseif phase=="released" then self:gamepadreleased(joystick,trigger) end
    return
  end
  local events=Input:stickAxisEvents(axis,value,joystick)
  if events then
    for _,event in ipairs(events) do
      if event.phase=="pressed" then self:gamepadpressed(joystick,event.button)
      else self:gamepadreleased(joystick,event.button) end
    end
  end
end

function Game4:joystickpressed(joystick,button)
  if GamepadMap.ignoreRawForJoystick(joystick) or GamepadMap.isAccelerometer(joystick) then return end
  usingPad(self)
  if not Input.captureArmed then
    local action=Input:joyAction(button)
    if action then return self:_cycleSpeed(action=="speedUp" and 1 or -1) end
    local pad=GamepadMap.mapRawToGamepadButton(button)
    if pad and not Input.joyBindings[button] then
      action=Input:padAction(pad,true)
      if action then return self:_cycleSpeed(action=="speedUp" and 1 or -1) end
      local binding=Input.padBindings[pad]
      if binding then return Input:sourcePress(binding,"joy:"..button) end
    end
  end
  Input:joystickpressed(joystick,button)
end

for _, name in ipairs({"keyreleased","joystickreleased"}) do
  Game4[name] = function(_, ...) Input[name](Input, ...) end
end
function Game4:joystickaxis(joystick,axis,value)
  if GamepadMap.ignoreRawForJoystick(joystick) or GamepadMap.isAccelerometer(joystick) then return end
  -- The bindings menu records these directions as leftstick_* buttons.
  if axis==1 or axis==2 then self:gamepadaxis(joystick,axis==1 and "leftx" or "lefty",value) end
end
function Game4:joystickhat(joystick,hat,direction)
  if GamepadMap.ignoreRawForJoystick(joystick) or GamepadMap.isAccelerometer(joystick) then return end
  if direction~="c" then usingPad(self) end
  Input:joystickhat(joystick,hat,direction)
end
-- Android never ends a touch that the system interrupts.
function Game4:releaseTouches()
  self.route,self.lowerTap=nil,nil
  if self.touchControls then self.touchControls:reset() end
end
function Game4:joystickadded() Input:joysticksChanged() end
function Game4:joystickremoved()
  Input:joysticksChanged()
  Input:reset()
  if self.touchControls then self.touchControls:joystickremoved() end
end
function Game4:focus(f)
  self.paused = not f and not os.getenv("POKEPORT_DRIVER")
  self:releaseTouches()
  if self.paused then DeferredWrite.flush("options"); Input:reset(); self.buffer = nil end
  self.audio:pause(self.paused)
end
function Game4:visible(v) self:focus(v) end
function Game4:onResume() self:focus(true) end
function Game4:reset()
  ModHost.close(self)
  DeferredWrite.flush("options")
  Preferences.reset()
  self.audio:stop()
  if self.touchControls then
    self.touchControls:reset()
    self.touchControls:setHotkeyHandler(nil)
    self.touchControls:keepClear()
    self.touchControls.idleShoulders=nil
    self.touchControls=nil
  end
  FieldLayer.release(self)
  if self.canvas then self.canvas:release(); self.canvas = nil end
  if self.depth then self.depth:release(); self.depth = nil end
  if self.bottom then self.bottom:release(); self.bottom = nil end
  Input:reset()
end
for _, name in ipairs({"mousemoved","mousereleased"}) do
  Game4[name] = function() end
end
require("src.mods.DSInput").install(Game4)

return Game4
