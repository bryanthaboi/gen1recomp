-- The OPTIONS screen of the DS games, grouped by src/ui/OptionsMenu.lua.
local OptionsMenu = require("src.ui.OptionsMenu")
local Bindings = require("src.ui.BindingsMenu")
local ChoiceBox = require("src.ui.ChoiceBox")
local Strings = require("src.core.Strings")
local Input = require("src.core.Input")
local Preferences = require("src.core.game4.Preferences")
local Tilt = require("src.core.ds.Tilt")
local VoidFill = require("src.core.ds.VoidFill")
local Colors = require("src.core.ds.Colors")
local PalettePage = require("src.core.ds.PalettePage")
local DSScreens = require("src.mods.DSScreens")
local ModSettings = require("src.core.ds.ModSettings")
local Recomp = {}
Recomp.__index = Recomp

local supported = {
  speedOverworld=true, speedBattle=true, speedMenu=true, controls=true,
  videoMode=true, orientation=true, faithfulRes=true, screenPos=true,
  fpsCap=true, vsync=true, logicClock=true, performance=true,
  colors=true, uiLetterbox=true, shaderfx=true, shaderfx2=true, tilt=true, zoom=true, voidFill=true,
  touchControls=true, haptics=true, hotbar=true,
}

-- A cartridge setting, kept in the save and not in options.lua.
function Recomp.choice(id,label,choices,get,set)
  return {
    id=id, label=label, choices=choices, get=get, set=set,
    value=function() return choices[get()] end,
    step=function(_,dir) set((get()-1+dir)%#choices+1) end,
  }
end

local function place(list,row,before)
  for i,other in ipairs(list) do
    if other.id==before then return table.insert(list,i,row) end
  end
  list[#list+1]=row
end

local function portRows(self,rows)
  local game,options,skin = self.game,self.options,self.skin
  local audio = require("src.import.LauncherSettings").audioRows(options,skin.generation,game.version)
  local list = {}
  for _,row in ipairs(rows) do
    local id = row.id
    local mixer = audio[id]
    if mixer then
      row.value = mixer.value
      row.step = function(_,dir)
        mixer.step(dir)
        if id=="audioMode" then require("src.audio.AudioMix").set(options.audioMode~="game_only") end
        skin.applyAudio(game)
        return true
      end
    elseif id=="zoom" then
      row.value = function() return Strings(require("src.core.ds.Zoom").label(options)) end
      row.step = function(_,dir)
        Preferences.zoom(options,dir,true)
        return true
      end
    elseif id=="colors" then
      row.value = function() return Colors.label(options,skin.generation) end
      row.activate = function(host)
        host.stack:push(PalettePage.new(host,skin.generation,function() Colors.apply(options,skin.generation) end))
      end
    elseif id=="voidFill" then
      row.value = function() return VoidFill.label(options) end
      row.step = function(_,dir)
        VoidFill.step(options,dir)
        VoidFill.apply(options)
        return true
      end
    elseif id=="tilt" then
      row.step = function(_,dir)
        Tilt.step(options,dir)
        return true
      end
    elseif id=="controls" then
      row.value = function() return Strings("%d OPTIONS",#Bindings.DS_BUTTONS) end
      row.activate = function(host)
        host.stack:push(Bindings.new(host,{buttons=Bindings.DS_BUTTONS}))
      end
    end
    if mixer or supported[id] or id:find("^pipeline:") then list[#list+1]=row end
  end
  local own = skin.rows(game)
  place(list,own.textSpeed,"speedOverworld")
  place(list,own.sound,"musicVol")
  if own.frameType then place(list,own.frameType,"shaderfx") end
  for _,id in ipairs({"battleScene","battleStyle","buttonMode","irSave"}) do
    if own[id] then list[#list+1]=own[id] end
  end
  place(list,{
    id="dualScreen", label=Strings("SCREENS"),
    value=function() return game.dualScreen and Strings("DUAL") or Strings("SINGLE") end,
    step=function()
      skin.toggleScreens(game)
      return true
    end,
  },"videoMode")
  list[#list+1]={
    id="highResModels", label=Strings("High Res Models"),
    value=function() return options.highResModels == true and Strings("ON") or Strings("OFF") end,
    step=function()
      options.highResModels, options.highResPicked = options.highResModels ~= true, true
      skin.applyDisplay(game)
      return true
    end,
  }
  list[#list+1]=ModSettings.row(game)
  return list
end

local function rows(page)
  return page.view or page.items
end

function Recomp.new(game,options,skin)
  local self=setmetatable({game=game,options=options,skin=skin,pages={},tick=0},Recomp)
  local host={
    stack=self, save={options=options}, options=options,
    input={wasPressed=function(_,key) return self.key==key end, isDown=function() return false end},
    applyOptions=function() skin.applyDisplay(game) end,
    writeOptions=function()
      if skin.onChange then skin.onChange(game) end
      self.failed=not game:writeOptions()
    end,
  }
  local root=OptionsMenu.new(host,{adaptRows=function(list) return DSScreens.optionRows(game,portRows(self,list)) end})
  root.title=skin.title(game)
  skin.finish(game,self,root.view)
  DSScreens.addRows(game,root.view,skin.extra(game),function(after) skin.leave(game,after) end)
  self:push(root)
  return self
end

function Recomp:top()
  return self.pages[#self.pages]
end

function Recomp:push(page)
  local prev=self:top()
  if getmetatable(page)==ChoiceBox then
    page.noSound=true
  else
    page.title=page.title or (prev and rows(prev)[prev.index].label) or "GEN1RECOMP"
  end
  self.pages[#self.pages+1]=page
end

function Recomp:pop()
  if #self.pages==1 then
    if self.skin.fade then self.leaving=self.tick else self.skin.closed(self.game) end
    return
  end
  self.pages[#self.pages]=nil
end

function Recomp:update(dt)
  self.tick=self.tick+dt*60
  if self.leaving and self.tick-self.leaving>=self.skin.fade then self.skin.closed(self.game) end
end

-- Controls capture consumes raw events on release. Drain it before normal
-- field input so the new key can't activate another row in the same step.
function Recomp:captureInput()
  if self.leaving then return false end
  local p=self:top()
  if p.capture then
    if Input.captureArmed then p:drainCapture() else p:endCapture() end
    return true
  end
  if p.pending~=nil or p.downloadJob then
    p:update(1/60)
    return p.pending~=nil
  end
  return false
end

local buttons={z="a",x="b",escape="start"}
function Recomp:action(key)
  if self.leaving then return end
  local p=self:top()
  if p.capture then return p:endCapture() end
  if p==self.pages[1] and self.skin.press and self.skin.press(self,key) then return end
  if key=="select" and p.shortcut then
    p.shortcut()
    return self.skin.sound(self.game,key)
  end
  self.key=buttons[key] or key
  if key=="escape" and getmetatable(p)~=Bindings and p.screenId~="ShaderFXParamsScreen" then
    self.key="b"
  end
  p:update(1/60)
  self.key=nil
  self.skin.sound(self.game,key)
end

local function first(p)
  return math.max(1,math.min(p.index-5,#rows(p)-5))
end

function Recomp:pointer(x,y)
  if self.leaving then return end
  local p=self:top()
  if p.capture then return p:endCapture() end
  if p==self.pages[1] and self.skin.tap and self.skin.tap(self,x,y) then return end
  if p.labels then
    if x>=208 and y>=80 and y<144 then
      p.index=y<112 and 1 or 2
      self:action("z")
    end
  elseif y>=168 then
    if x>=184 then return self:action("x") end
    if p.grid then
      if x>=112 and #rows(p)>20 then
        p:more()
        self.skin.sound(self.game,"right")
      end
      return
    end
    if x>=112 and #rows(p)>6 then
      p.index=first(p)+5>=#rows(p) and 1 or math.min(#rows(p),first(p)+11)
    elseif x<112 and p.onSelectKey then self:action("select") end
  elseif p.grid then
    local index=p:at(x,y)
    if index then
      p.index=index
      self:action("z")
    end
  elseif y>=24 then
    local index=first(p)+math.floor(y/24)-1
    local row=rows(p)[index]
    if row then
      p.index=index
      local choice=row.choices and self.skin.pick(row,x)
      if choice then
        row.set(choice)
        self.skin.sound(self.game,"z")
      elseif not row.choices then
        self:action((row.step or row.param) and x<180 and "left" or "z")
      end
    end
  end
end

function Recomp:draw()
  local p=self:top()
  local confirm=p.labels and p
  if confirm then p=self.pages[#self.pages-1] end
  self.skin.draw(self,p,rows(p),p.grid and #rows(p)+1 or first(p),confirm)
end

return Recomp
