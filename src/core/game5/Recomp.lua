-- The OPTIONS screen in the graphics of Black's options app.
local Controller = require("src.core.ds.Recomp")
local Preferences = require("src.core.game4.Preferences")
local Strings = require("src.core.Strings")
local Ready = require("src.core.game5.menu.Ready")
local Recomp = {generation=5}

local function text(game,i) return game.text:get(29,i) end

-- Label, help and first caption in text bank 29, and the profile's key.
local own = {
  {"textSpeed",1,25,10,"speed"}, {"battleScene",2,26,13,"noScene"}, {"battleStyle",3,27,15,"setStyle"},
  {"sound",4,28,17,"mono"}, {"irSave",7,31,23,"noIrSave"},
}

function Recomp.title(game) return text(game,0) end

function Recomp.rows(game)
  local p,list=game.player,{}
  for _,info in ipairs(own) do
    local id,_,_,first,key=unpack(info)
    local speed,choices=key=="speed",{}
    for i=1,speed and 3 or 2 do choices[i]=text(game,first+i-1) end
    local row=Controller.choice(id,text(game,info[2]),choices,
      function()
        if speed then return p.speed or 2 end
        return p[key] and 2 or 1
      end,
      function(choice)
        if speed then p.speed=choice else p[key]=choice==2 end
        if key=="mono" then game.audio.mono=p.mono end
      end)
    row.help=text(game,info[3])
    list[id]=row
  end
  return list
end

function Recomp.finish(game,menu,view)
  view[#view+1]={id="unova",label="UNOVA",value=function() return Strings("%d OPTIONS",3) end,
    activate=function() menu:top().shortcut() end}
  view[#view+1]={id="launcher",label=Strings("LAUNCHER"),value=function() return Strings("QUIT") end,
    activate=function()
      if game.mode=="options" then return Recomp.finished(game,"launcher") end
      game.menu.recomp=nil
      game:event(function(g) g:askLauncher() end)
    end}
end

function Recomp.new(game)
  local menu=Controller.new(game,game.host,Recomp)
  require("src.core.game5.Accessories").attach(game,menu)
  return menu
end

function Recomp.finished(game,answer)
  game.menu.recomp=nil
  if game.mode=="options" then game:resume(answer) end
end
function Recomp.closed(game) Recomp.finished(game,"close") end
function Recomp.leave(game)
  if game.mode=="options" then Recomp.finished(game,"field") else game:closeMenu() end
end
function Recomp.extra(game) return game.mode=="menu" and game.menu.extra or nil end

function Recomp.press(menu,key)
  if key~="y" then return false end
  Ready.toggle(menu.game.player,Ready.options)
  menu.game.audio:effect(0x54C)
  return true
end

function Recomp.tap(menu,x,y)
  if y<168 then return false end
  if x>=48 and x<64 then return Recomp.press(menu,"y") end
  if x>=84 and x<100 then
    menu.game.audio:effect(0x551)
    Recomp.leave(menu.game)
    return true
  end
  return false
end

function Recomp.pick(row,x)
  if x>=112 then return math.floor((x-112)/(#row.choices==3 and 48 or 72))+1 end
end

function Recomp.applyAudio(game) game:applyAudio() end
function Recomp.applyDisplay(game) game:applyDisplay() end
function Recomp.toggleScreens(game) game:toggleScreens(true) end
function Recomp.sound(game,key)
  game.audio:effect(key=="x" and 1361 or key=="z" and 1356 or 1352)
end
function Recomp.onChange(game)
  game.field.zoom=Preferences.scale()
  if game.touchControls then
    game.touchControls:applyOptions(Preferences.touchControls(game.host,5))
    game:fitPad()
  end
end

local function fit(font,text,limit)
  if font:width(text)<=limit then return text end
  local result=""
  for ch in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
    if font:width(result..ch.."…")>limit then break end
    result=result..ch
  end
  return result.."…"
end

local white={color={1,1,1},shadow={0.12,0.12,0.18}}
local help={color=white.color,shadow=white.shadow,align="center"}
local hints={
  ["group.speed"]="Overworld, battle and menu speed",
  ["group.extras"]="Tilt and zoom of the field",
  tilt="Press 3 to lean the field camera.",
  zoom="Press 4, + or - to zoom the field camera.",
  dualScreen="Press F6 to switch screens.",
  highResModels="Scale 3D models to the display resolution.",
  ["group.audio"]="Music, effects and audio mode",
  controls="Change keyboard and controller buttons.",
  speedOverworld="Press 0 or 1 to change all speeds.",
  speedBattle="Battle animations and messages",
  speedMenu="Menus and command selection",
  musicVol="Music and item jingles",
  sfxVol="Sound effects and Pokémon cries",
  audioMode="EXT ONLY turns off game music.",
}
function Recomp.draw(self,p,list,start,confirm)
  if p.drawDream and not confirm then return p:drawDream(self) end
  local game,g=self.game,love.graphics
  local ui,font,small=game.options,game.font,game.small
  ui:drawHeader(fit(font,p.title,116))
  local count=math.min(6,#list)
  local index=math.min(p.index,#list)
  local counter=("%d / %d"):format(index,#list)
  small:draw(counter,246-small:width(counter),6,white)
  local tick=math.floor(game.time*60)
  for slot=1,count do
    local i,y=start+slot-1,24*slot
    local row=list[i]
    local active=i==p.index
    ui:drawBar(y,active,slot%2==1 and 3 or 1,tick)
    local ink=ui.ink[active and 7 or 0]
    local label=font:width(row.label)>134 and small or font
    label:draw(fit(label,row.label,134),8,y+(label==font and 4 or 6),ink)
    local adjust=row.step or row.param
    local value=tostring(row.value and row.value(p.game) or row.right or "")
    local limit=adjust and 76 or 96
    local face=font:width(value)>limit and small or font
    value=fit(face,value,limit)
    if not row.choices then face:draw(value,196-math.floor(face:width(value)/2),y+(face==font and 4 or 6),ink) end
    if row.choices then ui:drawChoices(row,y,active,tick)
    elseif adjust then
      font:draw("<",146,y+4,ink)
      font:draw(">",238,y+4,ink)
    end
  end
  local row=list[p.index]
  if count<6 then
    g.draw(ui.blurb,0,144)
    local own=row and row.help
    local hint=row and hints[row.id] or p.footer
    if own then
      if not game.dualScreen then small:draw(own,128,own:find("\n") and 146 or 151,help) end
    elseif hint then small:draw(fit(small,hint:match("[^\n]+") or "",244),128,150,help) end
  end
  local btn=ui.buttons
  if self.failed then small:draw("Save failed",8,174,white)
  elseif p==self.pages[1] then
    Ready.box(game,Ready.options,48,168)
    ui.close(80,168)
  elseif p.onSelectKey then btn:draw("Clear",0,168,104,false) end
  if #list>6 then btn:draw(start+5>=#list and "Top" or "More",112,168,72,false) end
  btn:draw(game.text:get(9,66),184,168,72,p.index>#list,true)
  if confirm or p.capture then
    g.setColor(0,0,0,0.8)
    g.rectangle("fill",0,0,256,192)
    g.setColor(1,1,1,1)
    if confirm then
      font:draw(p.footer,12,100,white)
      for i=1,2 do btn:draw(confirm.labels[i],208,84+32*(i-1),48,confirm.index==i) end
    else
      font:draw("Press a key or button.",128,76,help)
      small:draw("Tap to cancel",128,100,help)
    end
  end
end

function Recomp.drawTop(menu)
  local game,p=menu.game,menu:top()
  local row=p.view and p.view[p.index]
  if type(row)~="table" then row=nil end
  game.options:drawTop(game.time,row and row.help,row and row.id=="textSpeed" and row.get() or nil)
end

return Recomp
