-- English Black, from the title demo to Route 1. Gameplay and UI run on
-- separate clocks so holding a direction cannot skip a scene or a choice.
local Input = require("src.core.Input")
local Preferences = require("src.core.game4.Preferences")
local TouchControls = require("src.core.TouchControls")
local GameSpeed = require("src.core.GameSpeed")
local FixedStep = require("src.core.FixedStep")
local DeferredWrite = require("src.core.DeferredWrite")
local Zoom = require("src.render.Zoom")
local Volume = require("src.core.ds.Volume")
local Route = require("src.core.game5.field.Route")
local SaveData = require("src.core.SaveData")
local Cart = require("src.import.gen5.Cart")
local Audio = require("src.core.game5.Audio")
local Opening = require("src.core.game5.Opening")
local Text = require("src.core.game5.Text")
local Font = require("src.core.game5.Font")
local Field = require("src.core.game5.Field")
local Battle = require("src.core.game5.Battle")
local Menu = require("src.core.game5.Menu")
local Naming = require("src.core.game5.Naming")
local Options = require("src.core.game5.Options")
local Scenes = require("src.core.game5.Scenes")
local Story = require("src.core.game5.Story")
local Profile = require("src.core.game5.Profile")
local Game5 = {}
Game5.__index = Game5

local keys = {"start","a","b","select","up","down","left","right"}
local dirs = {up={0,-1}, down={0,1}, left={-1,0}, right={1,0}}
local function delta(key)
  if key=="left" or key=="up" then return -1 end
  if key=="right" or key=="down" then return 1 end
  return 0
end

function Game5.new()
  local self=setmetatable({time=0, input=Input, host=SaveData.defaultOptions()}, Game5)
  self.clock=FixedStep.newClock(function(dt)
    self:step(dt)
    if self.frameSpeed~=self:logicSpeed() then self.clock:endFrame() end
  end)
  return self
end

function Game5:load()
  if love.math and love.math.random and not os.getenv("POKEPORT_DRIVER") then
    math.randomseed(love.math.random(0,0x7fffffff))
  end
  self:init(Cart.cached(), SaveData.loadOptions())
  self.touchControls=TouchControls
  TouchControls:init()
  TouchControls:setHotkeyHandler(function(action,pressed) self:skinAction(action,pressed) end)
  self:applyDisplay()
  self.canvas = love.graphics.newCanvas(512,384,{dpiscale=1})
  self.canvas:setFilter("nearest","nearest")
  self.depth = love.graphics.newCanvas(512,384,{format="depth24stencil8",readable=false,dpiscale=1})
end

local function audioOptions(opts)
  return {musicVol=Volume.get(opts,5,"musicVol"),
    sfxVol=Volume.get(opts,5,"sfxVol"), audioMode=opts.audioMode}
end

function Game5:applyAudio()
  self.audio:applyOptions(self.cart,audioOptions(self.host),self.track)
end

function Game5:init(cart, options)
  self.cart, self.host = cart, options
  local display=type(options.game5)=="table" and options.game5 or {}
  self.dualScreen=display.dualScreen~=false
  self.player = Profile.new()
  self.opening, self.field, self.battle = Opening.new(Cart.new(cart.read)), Field.new(cart), Battle.new(cart)
  self.font, self.small = Font.new(cart), Font.new(cart,1)
  self.text = Text.new(cart)
  self.audio = Audio.new(cart,audioOptions(options))
  self.menu = Menu.new(cart,self.font,self.small)
  self.naming = Naming.new(cart,self.font,self.small)
  self.options = Options.new(cart,self.font,self.small)
  self.battle.audio, self.menu.audio = self.audio, self.audio
  self.naming.audio, self.options.audio = self.audio, self.audio
  self.encounterRate = cart:member("a/1/2/6",77):byte(1)
  self.input:init(true)
  self.input:applyBindings(options.bindings)
  self:scene("opening")
end

-- Use HeartGold's compositor, resolution limits and touch layout. Keep
-- Black's screen preference independent of the other DS save and options.
function Game5:applyDisplay()
  local opts=setmetatable({dualScreen=self.dualScreen},{__index=self.host})
  Preferences.apply(opts)
  if self.touchControls then
    self.touchControls:applyOptions(Preferences.touchControls(self.host,5))
    self:fitPad()
  end
  self.field.zoom=Preferences.scale()
end

function Game5:fitPad()
  if not self.dualScreen then return self.touchControls:keepClear() end
  local x,y,s=Preferences.viewport(true)
  self.touchControls:keepClear(x,y+384*s,512*s,384*s)
end

function Game5:toggleScreens(deferWrite)
  self.dualScreen=not self.dualScreen
  self.bagDetail=nil
  if type(self.host.game5)~="table" then self.host.game5={} end
  self.host.game5.dualScreen=self.dualScreen
  self:applyDisplay()
  if not deferWrite then self:writeOptions() end
end

function Game5:writeOptions()
  DeferredWrite.cancel("options")
  -- The launcher and the save system can have updated these since boot.
  local disk=SaveData.loadOptions()
  for _,key in ipairs({"saveSlots","cartSlots","playthroughIds"}) do self.host[key]=disk[key] end
  local saved=SaveData.saveSessionOptions(self.host)
  if not saved then self:notice("Could not save options.") end
  return saved
end

function Game5:notice(text)
  self.hint,self.hintTime=text,1.3
end

local menus={menu=true,options=true,party=true,bag=true,dex=true,name=true,starter=true,
  gender=true,confirm=true,saving=true}
local titleModes={opening=true,title=true,cry=true,titlesave=true}
function Game5:speedCategory()
  if self.encounter or self.cover and self.cover.view=="battle" then return "battle" end
  if self.mode=="battle" then return self.battle.mode=="message" and "battle" or "menu" end
  if menus[self.mode] or self.saveWindow then return "menu" end
  return "overworld"
end

function Game5:logicSpeed()
  if self.skinSpeed or self.speedOverride then return GameSpeed.clamp(self.skinSpeed or self.speedOverride) end
  -- Keep the movie synced to its score unless speed was explicitly changed.
  if titleModes[self.mode] or self.background=="titlesave" then return self.titleSpeed or 1 end
  return GameSpeed.clamp(self.host[GameSpeed.optionKey(self:speedCategory())])
end

function Game5:_cycleSpeed(dir)
  local speed=GameSpeed.step(self.host[GameSpeed.optionKey(self:speedCategory())],dir)
  if titleModes[self.mode] then self.titleSpeed=speed end
  for _,category in ipairs(GameSpeed.CATEGORIES) do
    self.host[GameSpeed.optionKey(category)]=speed
  end
  self:notice("Game speed   "..GameSpeed.levelLabel(speed))
  self:writeOptions()
end

function Game5:music(track)
  if track==self.track then return end
  self.track = track
  if track then self.audio:play(track,true) else self.audio:stopMusic() end
end

function Game5:scene(name)
  self.background, self.mode, self.since = name, name, self.time
  if name=="title" then
    self.opening.resumeAt=nil
    self:music(1007)
  elseif name=="intro" then self:music(1009)
  elseif name=="field" then
    self.opening=nil
    self:music(Story.fieldMusic(self))
  end
end

function Game5:place(target)
  local p = self.player
  if target.map=="bedroom" or p.map=="bedroom" then self.audio:effect(1369) end
  p.map,p.x,p.y,p.dir = target.map,target.x,target.y,target.dir
  self.banner, self.steps = self.time, 0
  self:scene("field")
end

-- Scripts may yield at prompts, timed scenes and battles. Their locals, including
-- pending answers, never enter a save file.
function Game5:resume(answer)
  local ok, err = coroutine.resume(self.script,answer)
  if not ok then error(debug.traceback(self.script,err),0) end
  if coroutine.status(self.script)=="dead" then
    self.script = nil
    if self.mode~="title" then self:scene("field") end
  end
end

function Game5:event(fn,...)
  self.pendingTap=nil
  Route.cancel(self)
  assert(not self.script,"Overlapping Black events")
  local args = {...}
  self.script = coroutine.create(function() fn(self,unpack(args)) end)
  self:resume()
end

local function glyphCount(s)
  return select(2,s:gsub("[^\128-\191]",""))
end

function Game5:say(text)
  for page in (text.."\f"):gmatch("(.-)\f") do
    local lines = self.font:wrap(page,232)
    -- BE01 clears the window. BE00 scrolls its last printed line up,
    -- leaving only the incoming line to animate.
    local pages=#lines>1 and #lines-1 or #lines
    for i=1,pages do
      self.pageAt,self.scrollFrom=self.time,i>1 and lines[i-1] or nil
      self.mode, self.page = "dialogue", {lines[i],lines[i+1]}
      self.printRate = ({30,60,120})[self.player.speed]
      local balloon=self.speaker and self.speaker~="system"
      self.waited=0
      self.printTime=i>1 and glyphCount(lines[i])/self.printRate or balloon and -8/60 or 0
      self.pageLength = glyphCount(table.concat(self.page))
      coroutine.yield()
    end
  end
  if self.speaker and self.speaker~="system" then
    self.scrollFrom=nil
    Scenes.timed(self,"closeText",4/60)
  end
end

function Game5:ask(prompt, negative)
  local lines = self.font:wrap(prompt,232)
  while #lines>2 do
    self:say(table.remove(lines,1))
  end
  self.mode, self.page, self.cursor = "confirm", lines, negative and 2 or 1
  return coroutine.yield()
end

function Game5:fight(kind)
  local trainer=kind=="bianca" or kind=="cheren"
  self:music(trainer and 1133 or 1128)
  local Encounter=require("src.core.game5.Encounter")
  self.encounter={trainer=trainer,kind=kind}
  Scenes.timed(self,"encounter",trainer and Encounter.rivalDuration or Encounter.duration)
  self.encounter=nil
  self.battle:begin(self.player,kind)
  -- The demonstration uses the professor's party and Pokédex.
  if kind~="tutorial" then self.player.seen[tostring(self.battle.foe.id)] = true end
  Scenes.reveal(self,trainer and 24 or 20,not trainer)
  self.mode = "battle"
  local result = coroutine.yield()
  -- The field is rebuilt under black after the 16-tick battle fade.
  Scenes.cover(self,"battle",16,false,118)
  self:scene("field")
  Scenes.reveal(self,4)
  return result
end

function Game5:checkBattle()
  if self.battle.result then self:resume(self.battle.result) end
end

local function readProfile(g)
  local ok,save,recovered=pcall(SaveData.load,"black")
  if not ok or type(save)~="table" then return nil,not ok or save~=nil end
  save.options=nil
  local ran,valid=pcall(Profile.valid,save,g.field,g.battle)
  return ran and valid and save or nil,true,recovered
end

local function openTitle(g)
  g:scene("title")
  g.continue,g.hasFile=readProfile(g)
  g.hasFile=g.hasFile or SaveData.persistenceFs().getInfo(SaveData.saveFilename("black"))~=nil
end

local function startGame(g)
  if g.hasFile then
    if not g:ask("Saving a new game will replace your previous save. Start over?",true) then
      g:scene("title")
      return
    end
  end
  g.player = Profile.new()
  Story.intro(g)
end

function Game5:interact()
  local p = self.player
  local d = dirs[p.dir]
  local x,y = p.x+d[1],p.y+d[2]
  local kind = self.field:tile(p,x,y)
  if type(kind)=="table" then self:event(Story.warp,kind)
  else self:event(Story.talk,kind,x,y) end
end

function Game5:walk(dir)
  local p = self.player
  p.dir = dir
  local d = dirs[dir]
  local x,y = p.x+d[1],p.y+d[2]
  local kind = self.field:tile(p,x,y)
  if kind=="floor" or kind=="grass" then
    if kind=="grass" then self.audio:effect(1657) end
    p.x,p.y = x,y
    self.motion = {x=-d[1], y=-d[2], elapsed=0, duration=Input:isDown("b") and 0.095 or 0.16, kind=kind}
  elseif type(kind)=="table" or kind=="end" then
    self.blocked = dir
    if kind=="end" then self:event(Story.talk,kind,x,y)
    else self:event(Story.warp,kind) end
  else
    self.blocked=dir
    self.audio:effect(1370)
  end
end

local function writeProfile(p)
  local old=p.meta
  p.meta=SaveData.buildMeta(nil,old)
  local ok,saved=pcall(SaveData.save,p)
  if ok and saved then return true end
  p.meta=old
  return false
end

-- Quick save and load use the same validated profile as Save and Continue.
-- Never serialize (or abandon) an active script, step or tap-to-move route.
function Game5:quickSaveAllowed()
  return self.mode=="field" and not (self.script or self.motion or self.route or self.pendingTap or self.pending)
end

function Game5:quickSave()
  if not self:quickSaveAllowed() then return end
  if not Profile.valid(self.player,self.field,self.battle) or not writeProfile(self.player) then
    return self:notice("Could not save")
  end
  self.audio:effect(1368)
  self:notice("Game saved")
end

function Game5:quickLoad()
  if not self:quickSaveAllowed() then return end
  local p,_,recovered=readProfile(self)
  if not p then return self:notice("No usable save") end
  self.player,self.steps,self.blocked=p,0,nil
  self.audio.mono=p.mono
  self.field:clearAnimation()
  self.menu.choice=nil
  self.banner,self.season=self.time,(os.date("*t").month-1)%4+1
  Route.cancel(self)
  Input:reset()
  self:scene("field")
  self.audio:effect(1356)
  self:notice(recovered and "Recovered save" or "Game loaded")
end

local function saveGame(g)
  local p = g.player
  if not Profile.valid(p,g.field,g.battle) then
    return g:say("You can't save here. Move to a clear space first.")
  end
  g.saveWindow=true
  if not g:ask(g.text:get(39,3)) then g.saveWindow=nil return end
  if writeProfile(p) then
    Scenes.timed(g,"saving",80/60)
    g.audio:effect(1368)
    g:say((g.text:get(36,4):gsub("{0100:0}",function() return p.name end)))
  else
    g:say("The game couldn't be saved. Check your storage and try again.")
  end
  g.saveWindow=nil
end

-- Pause on the outgoing page, change the controls while covered, and
-- fade in the new app. Save uses the existing lower LCD over the field.
local function switchPage(g)
  Scenes.cover(g,g.mode,6)
  Scenes.reveal(g,6)
end

local function useMenu(g, choice)
  local p = g.player
  if choice==4 then return saveGame(g) end
  switchPage(g)
  if choice==1 then
    g.mode, g.cursor = "party", 1
    local slot = coroutine.yield()
    switchPage(g)
    if slot and slot>1 and p.party[slot].hp>0 then
      p.party[1],p.party[slot] = p.party[slot],p.party[1]
    end
  elseif choice==2 then
    g.items,g.bagDetail = {},nil
    if p.potions>0 then table.insert(g.items,17) end
    if p.balls>0 then table.insert(g.items,4) end
    if p.stage>=2 then table.insert(g.items,p.gender=="boy" and 621 or 626) end
    if p.townMap then table.insert(g.items,442) end
    g.mode, g.cursor = "bag", 1
    local item = coroutine.yield()
    switchPage(g)
    if item==17 then
      g.mode, g.cursor, g.usingPotion = "party", 1, true
      local slot = coroutine.yield()
      switchPage(g)
      g.usingPotion = nil
      if slot then
        local mon = p.party[slot]
        if mon.hp==0 or mon.hp==mon.maxHp then return g:say(g.text:get(18,91)) end
        mon.hp, p.potions = math.min(mon.maxHp,mon.hp+20), p.potions-1
        g:say((g.text:get(14,387):gsub("{0102:0}",function() return g.battle:label(mon) end)))
      end
    end
  elseif choice==3 then
    g.regional={}
    local last=501
    for id=502,506 do if p.seen[tostring(id)] then last=id end end
    for id=495,last do g.regional[#g.regional+1]=id end
    g.mode, g.cursor = "dex", 1
    coroutine.yield()
    switchPage(g)
  elseif choice==5 then
    g.mode = "options"
    g.options:begin(p)
    local action = coroutine.yield()
    switchPage(g)
    g.audio.mono = p.mono
    if action=="launcher" and g:ask("Return to the launcher? Unsaved progress will be lost.",true) then
      g.returnToLauncher()
    end
  end
end

function Game5:acceptName(done,name)
  if done then self:resume(name) end
end

function Game5:menuAction(choice)
  if choice==6 then
    self.mode="field"
    self.menu.openAt,self.menu.closeAt=nil,self.time
  elseif choice==8 then self:openRecomp()
  elseif choice then self:event(useMenu,choice) end
end

function Game5:openRecomp()
  self.menu.recomp=require("src.core.game5.Recomp").new(self)
  self.audio:effect(1356)
end

function Game5:optionsAction(action)
  if action then self:resume(action) end
end

local function restore(g)
  g.season=(os.date("*t").month-1)%4+1
  Scenes.timed(g,"season",4)
  g.banner=g.time
  Scenes.reveal(g,16)
end

local function chooseStartRow(g)
  -- ov088 STARTMENU_StateSelectAnim alternates palette 3 and palette 1
  -- for five ticks each, twice, then starts the six-frame screen wipe.
  Scenes.timed(g,"startrow",20/60)
  Scenes.cover(g,"titlesave",6)
  if g.cursor==1 and g.continue then
    g.player,g.continue=g.continue,nil
    g.audio.mono=g.player.mono
    restore(g)
  else
    if g.hasFile then Scenes.reveal(g,6) end
    startGame(g)
  end
end

function Game5:press(key)
  local m, p = self.mode, self.player
  if self.menu.recomp then
    return self.menu.recomp:action(({a="z",b="x",start="escape"})[key] or key)
  end
  if key=="select" and (m=="menu" and not self.menu.card or m=="options" and not self.options.ask) then
    return self:openRecomp()
  end
  if self.motion then
    if key=="a" or key=="start" then self.pending = key end
    return
  end
  if Scenes.active(m) then
    if (m=="encounter" or self.cover and self.cover.view=="battle") and key~="start" then return end
    if key=="a" or key=="b" or key=="start" then Scenes.update(self,0,true) end
    return
  end
  if m=="cry" then return end
  if m~="field" and m~="opening" and m~="title" and m~="battle" and m~="dialogue"
      and m~="menu" and m~="name" and m~="options" then
    self.audio:effect(dirs[key] and 1352 or key=="b" and 1361 or m=="gender" and 1357 or 1356)
  end
  if m=="opening" then
    if key=="a" or key=="start" or key=="b" then openTitle(self) end
  elseif m=="title" then
    if self.opening:resumeTitle(self.time-self.since,key) then return end
    if key=="a" or key=="start" then
      self.audio:fadeMusic(0,4)
      self.audio:cry(643)
      self:scene("cry")
    elseif key=="b" then self.returnToLauncher() end
  elseif m=="titlesave" then
    if key=="b" then self:scene("title")
    elseif dirs[key] and self.continue then self.cursor=3-self.cursor
    elseif key=="a" or key=="start" then self:event(chooseStartRow) end
  elseif m=="dialogue" then
    if key=="a" or key=="b" or key=="start" then
      if self.printTime*self.printRate < self.pageLength then
        self.printTime = self.pageLength/self.printRate+0.01
        self.pageAt,self.scrollFrom=nil,nil
      else
        self.audio:effect(1351)
        self:resume()
      end
    end
  elseif m=="confirm" then
    if dirs[key] then self.cursor=3-self.cursor
    elseif key=="a" or key=="b" or key=="start" then self:resume(key~="b" and self.cursor==1) end
  elseif m=="gender" then
    if dirs[key] then
      self.cursor=3-self.cursor
      p.gender=self.cursor==1 and "boy" or "girl"
    elseif key=="a" or key=="start" then self:resume() end
  elseif m=="name" then self:acceptName(self.naming:press(key))
  elseif m=="starter" then
    self.touchChoice=nil
    local old=self.choice
    if not self.choice then
      if dirs[key] then self.choice=delta(key)>0 and 2 or 3
      elseif key=="a" or key=="start" then self.choice=1 end
    elseif dirs[key] then self.choice=(self.choice-1+delta(key))%3+1
    elseif key=="a" or key=="start" then self:resume() end
    if self.choice~=old then self.choiceAt,self.unzoomAt=self.time,nil end
  elseif m=="field" then
    if dirs[key] then self:walk(key)
    elseif key=="a" then self:interact()
    elseif key=="start" then
      self.mode="menu"
      self.menu:begin(p)
      self.menu.openAt,self.menu.closeAt=self.time,nil
    end
  elseif m=="menu" then self:menuAction(self.menu:press(key))
  elseif m=="options" then self:optionsAction(self.options:press(key))
  elseif m=="party" then
    if dirs[key] then self.cursor=(self.cursor-1+delta(key))%#p.party+1
    elseif key=="a" then self:resume(self.cursor)
    elseif key=="b" or key=="start" then self:resume() end
  elseif m=="bag" and self.dualScreen then
    require("src.core.game5.Bag").press(self,key)
  elseif m=="bag" or m=="dex" then
    local rows = m=="bag" and self.items or self.regional
    if dirs[key] and #rows>0 then self.cursor=(self.cursor-1+delta(key))%#rows+1
    elseif key=="a" then
      if m=="dex" and p.seen[tostring(rows[self.cursor])] then self.audio:cry(rows[self.cursor])
      elseif m=="bag" then self:resume(rows[self.cursor]) end
    elseif key=="b" or key=="start" then self:resume() end
  elseif m=="battle" then
    self.battle:press(key)
    self:checkBattle()
  end
end

function Game5:update(dt)
  if self.paused then return end
  DeferredWrite.tick()
  dt = math.min(dt,0.1)
  if self.hintTime then
    self.hintTime=self.hintTime-dt
    if self.hintTime<=0 then self.hint,self.hintTime=nil,nil end
  end
  self.frameSpeed=self:logicSpeed()
  self.clock.maxAccum=math.max(dt,FixedStep.catchupLimit(self.frameSpeed,dt))
  self.clock:update(dt,self.frameSpeed)
  self.audio:update(dt,true)
end

function Game5:step(dt)
  self.time = self.time+dt
  if self.reveal and self.time-self.reveal.start>=self.reveal.duration then self.reveal=nil end
  if self.menu.closeAt and self.time-self.menu.closeAt>=3/60 then self.menu.closeAt=nil end
  self.audio:advance(dt)
  if self.audio.roadMovement then self.audio:roadMovement(dt,self.motion~=nil) end
  if self.background=="opening" then
    if self.time>=Opening.duration then openTitle(self)
    else self:music(Opening.music(self.time)) end
  elseif self.background=="title" then
    local elapsed=self.time-self.since
    if elapsed>=Opening.titleDuration then
      self:music(nil)
      self:scene("opening")
      self.time,self.since=0,0
    elseif elapsed>=Opening.titleFade and elapsed-dt<Opening.titleFade then
      self.audio:fadeMusic(0,16)
    end
  elseif self.background=="cry" then
    if self.time-self.since>=Opening.cryDuration then
      self:music(nil)
      self:scene("titlesave")
      Scenes.reveal(self,6)
      self.cursor=1
    end
  elseif self.background~="title" and self.background~="titlesave" then
    self.player.playtime=self.player.playtime+dt
  end
  if self.mode=="dialogue" then self.printTime=self.printTime+dt end
  Input:step()
  if self.menu.recomp and self.menu.recomp:captureInput() then return end
  if self.blocked and not Input:isDown(self.blocked) then self.blocked=nil end
  local key
  for _,button in ipairs(keys) do
    if Input:wasPressed(button) then key=button break end
  end
  if self.motion then
    local motion=self.motion
    motion.elapsed=motion.elapsed+dt
    if motion.elapsed>=motion.duration then
      self.motion=nil
      self.steps=(self.steps or 0)+1
      if motion.kind=="grass" and self.steps>=3 and math.random(100)<=self.encounterRate then
        self.steps,self.pending=0,nil
        return self:event(Story.wild)
      end
    end
  end
  if not self.motion and self.pending then key,self.pending=self.pending,nil end
  -- A held/repeated button must not steal time from battle effects.
  -- Consume it in the current state before advancing the fixed clock.
  if key and self.mode=="battle" and self.battle.mode=="message" then
    self:press(key)
    if self.mode=="battle" then
      self.battle:update(dt)
      self:checkBattle()
    end
    return
  end
  if self.encounter or self.cover and self.cover.view=="battle" then
    if key~="start" then key=nil end
  end
  if key then
    self.pendingTap=nil
    Route.cancel(self)
    return self:press(key)
  elseif self.pendingTap and not self.motion then
    local pos=self.pendingTap
    self.pendingTap=nil
    return require("src.core.game5.View").tap(self,pos[1],pos[2])
  end
  if Scenes.active(self.mode) then Scenes.update(self,dt)
  elseif self.mode=="field" and not self.motion then
    for i=5,#keys do
      local dir=keys[i]
      if dir~=self.blocked and Input:isDown(dir) then
        Route.cancel(self)
        return self:walk(dir)
      end
    end
    Route.update(self,dt)
  elseif self.mode=="dialogue" and Input:isDown("b") then
    self.waited=self.waited+dt
    if self.waited>=0.28 then self:resume() end
  elseif self.mode=="battle" then
    self.battle:update(dt)
    self:checkBattle()
  end
end

function Game5:draw()
  require("src.core.game5.View").draw(self)
end

function Game5:pointer(x,y)
  self.pendingTap=nil
  local upper=self.dualScreen and select(1,Preferences.touch(x,y,true,true))~=nil
  local sx,sy=Preferences.touch(x,y,self.dualScreen,upper)
  if not sx then return end
  sx,sy=sx/2,sy/2
  if self.mode=="field" and (upper or not self.dualScreen) then
    if self.touchControls and self.touchControls:near(x,y) then return end
    if not self.dualScreen and sx>216 and sy<28 then
      Route.cancel(self)
      return self:press("start")
    end
    return Route.tap(self,sx,sy)
  end
  if self.dualScreen then
    local m=self.mode
    local topChoice=m=="gender" or m=="titlesave" or (m=="confirm" and self.background~="starter" and not self.saveWindow)
    if topChoice then
      if not upper then return end
    elseif upper and m~="dialogue" and m~="opening" and m~="title" and not Scenes.active(m) then return end
  end
  Route.cancel(self)
  if self.motion then
    self.pendingTap={sx,sy}
    return
  end
  require("src.core.game5.View").tap(self,sx,sy)
end

function Game5:skinAction(action,pressed)
  if action=="fast_forward_hold" then self.skinSpeed=pressed and 4 or nil
  elseif pressed and action=="fast_forward_toggle" then self:_cycleSpeed(1)
  elseif pressed and action=="menu" and self.mode=="field" then
    Route.cancel(self)
    self:press("start")
  end
end

function Game5:touchpressed(id,x,y)
  if self.touchControls then
    self:fitPad()
    if self.touchControls:touchpressed(id,x,y) then return end
  end
  self:pointer(x,y)
end
function Game5:touchmoved(id,x,y)
  if self.touchControls then self.touchControls:touchmoved(id,x,y) end
end
function Game5:touchreleased(id,x,y)
  if self.touchControls then self.touchControls:touchreleased(id,x,y) end
end
function Game5:mousepressed(x,y,button,istouch)
  if button==1 and not istouch then self:pointer(x,y) end
end
function Game5:zoomStep(dir)
  if self.mode~="field" or self.script then return end
  Preferences.zoom(self.host,dir)
  self.field.zoom=Preferences.scale()
  self:notice("Zoom   "..Zoom.offsetLabel(self.host.zoom))
  DeferredWrite.schedule("options",function() self:writeOptions() end)
end
function Game5:wheelmoved(_,y)
  if y~=0 then self:zoomStep(y>0 and 1 or -1) end
end
function Game5:keypressed(key)
  if not Input.captureArmed and not (Input.keyBindings and Input.keyBindings[key]) then
    if key=="f1" then return self:quickSave() end
    if key=="f2" then return self:quickLoad() end
    if key=="f6" then return self:toggleScreens() end
    local hot=Input.hotkeyKey(key)
    if hot=="1" or hot=="0" then
      return self:_cycleSpeed(hot=="1" and 1 or -1)
    end
    if hot=="4" then return self:zoomStep() end
    if key=="-" or key=="kp-" then return self:zoomStep(-1) end
    if key=="=" or key=="+" or key=="kp+" then return self:zoomStep(1) end
  end
  Input:keypressed(key)
end
function Game5:joystickadded() Input:joysticksChanged() end
function Game5:joystickremoved()
  Input:joysticksChanged()
  Input:reset()
  Route.cancel(self)
  if self.touchControls then self.touchControls:joystickremoved() end
end
for name,handler in pairs(require("src.core.ds.Controls")) do Game5[name]=handler end
function Game5:mousemoved() end
function Game5:mousereleased() end

function Game5:focus(f)
  self.paused=not f and not os.getenv("POKEPORT_DRIVER")
  if self.paused then DeferredWrite.flush("options") end
  self.audio:pause(self.paused)
  self.pending,self.skinSpeed,self.pendingTap=nil,nil,nil
  Route.cancel(self)
  if self.touchControls then self.touchControls:reset() end
  Input:reset()
end
Game5.visible=Game5.focus
function Game5:onResume() self:focus(true) end
function Game5:reset()
  DeferredWrite.flush("options")
  self.audio:stop()
  Preferences.reset()
  if self.touchControls then
    self.touchControls:reset()
    self.touchControls:setHotkeyHandler(nil)
    self.touchControls:keepClear()
    self.touchControls=nil
  end
  if self.canvas then self.canvas:release() self.depth:release() end
  if self.bottom then self.bottom:release() end
  Input:reset()
end

return Game5
