-- Use Gen1Recomp's options and binding screens as controllers. Each screen's
-- rows are presented in the HeartGold OptionsApp instead of the GB renderer.
local OptionsMenu = require("src.ui.OptionsMenu")
local Bindings = require("src.ui.BindingsMenu")
local ChoiceBox = require("src.ui.ChoiceBox")
local Strings = require("src.core.Strings")
local Input = require("src.core.Input")
local Preferences = require("src.core.game4.Preferences")
local Sound = require("src.core.game4.field.Sound")
local Art = require("src.core.game4.UiArt")
local DSScreens = require("src.mods.DSScreens")
local Recomp = {}
Recomp.__index = Recomp

-- Keep cartridge options such as battle style and text speed in their own
-- app and save slot. Only show engine rows with live HeartGold services.
local supported = {
  speedOverworld=true, speedBattle=true, speedMenu=true, controls=true,
  videoMode=true, orientation=true, faithfulRes=true, screenPos=true,
  fpsCap=true, vsync=true, logicClock=true, performance=true,
  uiLetterbox=true, shaderfx=true, shaderfx2=true, zoom=true,
  touchControls=true, haptics=true, hotbar=true,
}

local function portRows(game,rows)
  local audio = require("src.import.LauncherSettings").audioRows(game.options,4,game.version)
  local list = {}
  for _,row in ipairs(rows) do
    local id = row.id
    local mixer = audio[id]
    if mixer then
      row.value = mixer.value
      row.step = function(_,dir)
        mixer.step(dir)
        if id=="audioMode" then require("src.audio.AudioMix").set(game.options.audioMode~="game_only") end
        game.audio:applyOptions(game.cart,game.options,game.player.map)
        Sound.ambient(game)
        return true
      end
    elseif id=="zoom" then
      row.step = function(_,dir)
        Preferences.zoom(game.options,dir,true)
        return true
      end
    elseif id=="controls" then
      row.value = function() return Strings("%d OPTIONS",#Bindings.GEN3_BUTTONS) end
      row.activate = function(host)
        host.stack:push(Bindings.new(host,{buttons=Bindings.GEN3_BUTTONS}))
      end
    end
    if id=="touchControls" or id=="haptics" or id=="hotbar" then
      -- The shared row applies the layout of the other games.
      local step=row.step
      row.step=function(...)
        local changed=step(...)
        if game.touchControls then
          game.touchControls:applyOptions(Preferences.touchControls(game.options))
        end
        return changed
      end
    end
    if mixer or supported[id] or id:find("^pipeline:") then list[#list+1]=row end
  end
  return list
end

local function rows(page)
  return page.view or page.items
end

function Recomp.new(game)
  local self=setmetatable({game=game,pages={}},Recomp)
  local host={
    stack=self, save={options=game.options}, options=game.options,
    input={wasPressed=function(_,key) return self.key==key end, isDown=function() return false end},
    applyOptions=function(_,opts) game:applyOptions(opts) end,
    writeOptions=function() self.failed=not game:writeOptions() end,
  }
  local root=OptionsMenu.new(host,{adaptRows=function(list) return DSScreens.optionRows(game,portRows(game,list)) end})
  -- Zoom is the one supported Extras row. Keep it next to Speed so both
  -- controls are on the first page even in a six-row layout.
  for i,row in ipairs(root.view) do
    if row.id=="group.extras" then table.remove(root.view,i); break end
  end
  for _,row in ipairs(root.rows) do
    if row.id=="zoom" then table.insert(root.view,2,row); break end
  end
  table.insert(root.view,3,{
    id="dualScreen", label="SCREENS",
    value=function() return game.options.dualScreen and "DUAL" or "SINGLE" end,
    step=function()
      game.options.dualScreen=not game.options.dualScreen
      game:applyOptions()
      return true
    end,
  })
  if game.player and game.player.canSave
      and not require("src.core.game4.field.BugContest").active(game.player)
      and not require("src.core.game4.safari.Zone").active(game.player) then
    -- SELECT asks the same, but a phone without buttons has none.
    table.insert(root.view,{
      id="launcher", label="LAUNCHER", value=function() return "SAVE & QUIT" end,
      activate=function()
        game.menu=nil
        game:action("select")
      end,
    })
  end
  DSScreens.addRows(game,root.view,game.menu and game.menu.extra,function() game.menu=nil end)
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
  self.pages[#self.pages]=nil
  if #self.pages==0 then self.game.menu.recomp=nil end
end

-- Controls capture consumes raw events on release. Drain it before normal
-- field input so the new key can't activate another row in the same step.
function Recomp:captureInput()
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
  local p=self:top()
  if p.capture then return p:endCapture() end
  self.key=buttons[key] or key
  if key=="escape" and getmetatable(p)~=Bindings and p.screenId~="ShaderFXParamsScreen" then
    self.key="b"
  end
  p:update(1/60)
  self.key=nil
  self.game:effect(key=="x" and Sound.cancel or Sound.select)
end

local function first(p)
  return math.max(1,math.min(p.index-5,#rows(p)-5))
end

function Recomp:pointer(x,y)
  local p=self:top()
  if p.capture then return p:endCapture() end
  if p.labels then
    if x>=208 and y>=80 and y<144 then
      p.index=y<112 and 1 or 2
      self:action("z")
    end
  elseif y>=168 then
    if x>=184 then return self:action("x") end
    if x>=112 and #rows(p)>6 then
      p.index=first(p)+5>=#rows(p) and 1 or math.min(#rows(p),first(p)+11)
    elseif p.onSelectKey then self:action("select") end
  elseif y>=24 then
    local index=first(p)+math.floor(y/24)-1
    local row=rows(p)[index]
    if row then
      p.index=index
      self:action((row.step or row.param) and x<180 and "left" or "z")
    end
  end
end

local path="a/0/7/2"
local function background(cart,count)
  -- Repeat the frame selector only for the visible rows. Extend the plain
  -- tiles at the start of each remaining strip over the unused buttons.
  local sheet=Art.member(cart,path,17)
  local map=require("src.core.game4.battle.Widgets").map(cart,path,sheet)
  for slot=1,6 do
    local y=slot*3
    if slot<=count then map:copy(sheet,14,18,17,3,14,y)
    else
      map:copy(sheet,1,y,10,3,12,y)
      map:copy(sheet,1,y,9,3,22,y)
    end
  end
  return map:render(7,2,true)
end

local function skin(cart)
  return {
    bg={}, cursor=Art.screen(cart,path,7,18,2),
    left=Art.cell(cart,path,5,10,0,0), right=Art.cell(cart,path,5,11,0,0),
    button=Art.cell(cart,path,6,12,0,1), active=Art.cell(cart,path,6,12,2,1),
  }
end

local white={color={1,1,1}}
local dark={align="right"}
local middle={align="center",color={1,1,1}}
local valueInk={align="center"}
local function fit(font,text,limit)
  if font:width(text)<=limit then return text end
  local shown=""
  for ch in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
    if font:width(shown..ch.."…")>limit then break end
    shown=shown..ch
  end
  return shown.."…"
end

function Recomp:draw()
  local game,g=self.game,love.graphics
  self.skin=self.skin or skin(game.cart)
  local art,font,p=self.skin,game.font,self:top()
  local confirm=p.labels and p
  if confirm then p=self.pages[#self.pages-1] end
  local list,start=rows(p),first(p)
  local count=math.min(6,#list)
  art.bg[count]=art.bg[count] or background(game.cart,count)
  g.draw(art.bg[count])
  font:draw(fit(font,p.title,134),10,5,white)
  font:draw(("%d / %d"):format(math.min(p.index,#list),#list),244,5,dark)
  for i=start,math.min(start+5,#list) do
    local y,row=(i-start+1)*24,list[i]
    local value=row.value and row.value(p.game) or row.right or ""
    font:draw(fit(font,row.label,94),9,y+5,white)
    local adjust=row.step or row.param
    if adjust then art.left(115,y);art.right(213,y) end
    font:draw(fit(font,value,adjust and 68 or 104),180,y+5,valueInk)
  end
  local back=p.index>#list
  if not back then g.draw(art.cursor,0,(p.index-start+1)*24-16) end
  if #list>6 then
    art.button(116,170)
    font:draw(start+5>=#list and "TOP" or "MORE",148,174,middle)
  end
  local button=back and art.active or art.button
  button(188,170)
  font:draw(Strings("BACK"),220,174,middle)
  if confirm then
    game.hud:message(p.footer)
    game.hud:yesNo(confirm.index==2)
  elseif self.failed then font:draw("SAVE FAILED",8,174,white)
  elseif p.capture then game.hud:message("Press a key or button.\nTap to cancel.")
  elseif getmetatable(p)==Bindings then font:draw("SELECT  Clear",8,174,white)
  elseif p.footer then font:draw(fit(font,p.footer:match("[^\n]+") or "",102),8,174,white) end
end

return Recomp
