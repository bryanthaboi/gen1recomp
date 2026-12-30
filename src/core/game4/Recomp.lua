-- The OPTIONS screen in the graphics of HeartGold's OptionsApp.
local Controller = require("src.core.ds.Recomp")
local Bindings = require("src.ui.BindingsMenu")
local Strings = require("src.core.Strings")
local Preferences = require("src.core.game4.Preferences")
local Colors = require("src.core.ds.Colors")
local Sound = require("src.core.game4.field.Sound")
local Art = require("src.core.game4.UiArt")
local TextSpeed = require("src.core.game4.TextSpeed")
local Recomp = {generation=4,fade=12} -- src/options_app.c:424

local function text(game,i) return game.dialogue:message(45,i) end

-- First caption and number of choices, in the order of the save.
local own = {
  {"textSpeed",9,3}, {"battleScene",12,2}, {"battleStyle",14,2}, {"sound",16,2}, {"buttonMode",18,2},
}

function Recomp.title(game) return text(game,0) end

function Recomp.rows(game)
  local settings,list = game.player.settings,{}
  local function preview(typed)
    local menu=game.menu and game.menu.recomp
    if menu then menu.sample={since=game.time or 0,typed=typed,page=menu:top()} end
  end
  for i,info in ipairs(own) do
    local id,choices=info[1],{}
    for j=1,info[3] do choices[j]=text(game,info[2]+j-1) end
    if id=="buttonMode" then choices[2]="L=A" end
    list[id]=Controller.choice(id,text(game,i),choices,
      function() return settings[i]+1 end,
      function(choice)
        settings[i]=choice-1
        if id=="sound" then game.audio.mono=choice==2 end
        if id=="textSpeed" then preview(true) end
      end)
  end
  list.frameType={
    id="frameType", label=text(game,6),
    value=function() return text(game,20+settings[6]) end,
    step=function(_,dir)
      settings[6]=(settings[6]+dir)%20
      preview(false)
    end,
  }
  return list
end

function Recomp.applyAudio(game)
  game.audio:applyOptions(game.cart,game.options,game.player.map)
  Sound.ambient(game)
end
function Recomp.applyDisplay(game) game:applyOptions() end
function Recomp.toggleScreens(game)
  game.options.dualScreen,game.options.screensPicked=not game.dualScreen,true
  game:applyOptions()
end
function Recomp.sound(game,key) game:effect(key=="x" and Sound.cancel or Sound.select) end
function Recomp.onChange(game)
  if game.touchControls then
    game.touchControls:applyOptions(Preferences.touchControls(game.options))
  end
end
function Recomp.extra(game) return game.menu and game.menu.extra end
function Recomp.leave(game,after)
  game.menu=nil
  if after then after() end
end
function Recomp.closed(game) if game.menu then game.menu.recomp=nil end end

function Recomp.finish(game,_,view)
  if game.player.canSave
      and not require("src.core.game4.field.BugContest").active(game.player)
      and not require("src.core.game4.safari.Zone").active(game.player) then
    -- SELECT asks the same, but a phone without buttons has none.
    view[#view+1]={
      id="launcher", label=Strings("LAUNCHER"), value=function() return Strings("SAVE & QUIT") end,
      activate=function()
        game.menu=nil
        game:action("select")
      end,
    }
  end
end

local two,three={140,220},{132,180,228}
local function spots(row) return #row.choices==3 and three or two end
function Recomp.pick(row,x)
  for i,at in ipairs(spots(row)) do
    if math.abs(x-at)<24 then return i end
  end
end

function Recomp.new(game)
  return Controller.new(game,game.options,Recomp)
end

local path="a/0/7/2"
local function background(cart,kinds)
  local sheet=Art.member(cart,path,17)
  local map=require("src.core.game4.battle.Widgets").map(cart,path,sheet)
  for slot=1,6 do
    local y=slot*3
    local from=tonumber(kinds:sub(slot,slot))
    if from then map:copy(sheet,14,from*3,17,3,14,y)
    else
      map:copy(sheet,1,y,10,3,12,y)
      map:copy(sheet,1,y,9,3,22,y)
    end
  end
  return map:render(7,2,true)
end

local function skin(cart)
  return {
    marker={Art.cell(cart,path,4,9,0,0),Art.cell(cart,path,4,9,1,0)},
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

local function sample(game,since)
  local settings=game.player.settings
  local line=text(game,40+settings[6])
  if since then line=line:sub(1,math.floor(((game.time or 0)-since)*TextSpeed(settings))) end
  game.hud:message(line,settings[6],4) -- src/options_app.c:719
end

local function darkness(menu)
  local step=menu.leaving and math.floor((menu.tick-menu.leaving)/2)+1 or 6-math.floor(menu.tick/2)
  return math.floor(math.max(0,math.min(6,step))*16/6)/16
end

function Recomp.draw(self,p,list,start,confirm)
  local game,g=self.game,love.graphics
  self.art=self.art or skin(game.cart)
  local art,font=self.art,game.font
  local shown=self.sample
  if game.dualScreen then
    art.upper=art.upper or Art.screen(game.cart,path,8,19,3,{opaque=true})
    game:screen(1)
    g.draw(art.upper)
    sample(game,shown and shown.typed and shown.since)
    game:screen(2)
  end
  local kinds=""
  for i=start,math.min(start+5,#list) do
    local choices=list[i].choices
    kinds=kinds..(not choices and 6 or #choices==3 and 1 or 4)
  end
  art.bg[kinds]=art.bg[kinds] or background(game.cart,kinds)
  g.draw(art.bg[kinds])
  font:draw(fit(font,p.title,134),10,5,white)
  font:draw(("%d / %d"):format(math.min(p.index,#list),#list),244,5,dark)
  for i=start,math.min(start+5,#list) do
    local y,row=(i-start+1)*24,list[i]
    font:draw(fit(font,row.label,94),9,y+5,white)
    if row.choices then
      local wide=#row.choices==2
      for j,x in ipairs(spots(row)) do
        local on=j==row.get()
        if on then art.marker[wide and 2 or 1](x-(wide and 28 or 20),y) end
        font:draw(row.choices[j],x,y+5,on and valueInk or middle)
      end
    else
      local value=row.value and row.value(p.game) or row.right or ""
      local adjust=row.step or row.param
      if adjust then art.left(115,y);art.right(213,y) end
      font:draw(fit(font,value,adjust and 68 or 104),180,y+5,valueInk)
    end
  end
  local back=p.index>#list
  if not back and not p.grid then
    local y=(p.index-start+1)*24
    g.draw(art.cursor,0,y-16)
    if Colors.paper() then
      g.rectangle("fill",1,y-3,254,2);g.rectangle("fill",1,y+25,254,2)
      g.rectangle("fill",1,y-3,2,30);g.rectangle("fill",253,y-3,2,30)
    end
  end
  if #list>(p.grid and 20 or 6) then
    local last=start+5>=#list
    if p.grid then last=p:atEnd() end
    art.button(116,170)
    font:draw(last and "TOP" or "MORE",148,174,middle)
  end
  local button=back and art.active or art.button
  button(188,170)
  font:draw(Strings("BACK"),220,174,middle)
  if p.grid then
    p:drawGrid()
    font:draw(fit(font,p.footer or "",240),128,150,middle)
  end
  if confirm then
    game.hud:message(p.footer)
    game.hud:yesNo(confirm.index==2)
  elseif self.failed then font:draw("SAVE FAILED",8,174,white)
  elseif p.capture then game.hud:message("Press a key or button.\nTap to cancel.")
  elseif getmetatable(p)==Bindings then font:draw("SELECT  Clear",8,174,white)
  elseif p.footer and not p.grid then font:draw(fit(font,p.footer:match("[^\n]+") or "",102),8,174,white) end
  if shown and shown.page==p and not game.dualScreen and (game.time or 0)<shown.since+1.4 then
    sample(game,shown.typed and shown.since)
  end
  local dim=darkness(self)
  if dim>0 then
    g.setColor(0,0,0,dim)
    g.rectangle("fill",0,0,256,192)
    if game.dualScreen then
      game:screen(1)
      g.rectangle("fill",0,0,256,192)
      game:screen(2)
    end
    g.setColor(1,1,1)
  end
end

return Recomp
