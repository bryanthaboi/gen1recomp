-- Gen1Recomp pages inside Black's original Options app. The DS controller
-- owns navigation and persistence. The cartridge supplies the LCD artwork.
local Controller = require("src.core.ds.Recomp")
local Preferences = require("src.core.game4.Preferences")
local Recomp = {generation=5}

function Recomp.new(game)
  local menu=Controller.new(game,game.host,Recomp)
  if game.configureDSBindings then game:configureDSBindings(menu:top().rows,menu) end
  if game.native then
    require("src.core.game5.native.Unova").attach(game,menu)
    if game.pendingSkin then require("src.core.game5.native.Skins").preview(game,menu) end
  elseif game.player then
    require("src.core.game5.Accessories").attach(game,menu)
  end
  return menu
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
  zoom="Change the field camera with + and -.",
  dualScreen="Press F6 to switch screens.",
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
    face:draw(value,196-math.floor(face:width(value)/2),y+(face==font and 4 or 6),ink)
    if adjust then
      font:draw("<",146,y+4,ink)
      font:draw(">",238,y+4,ink)
    end
  end
  local row=list[p.index]
  if count<6 then
    g.draw(ui.blurb,0,144)
    local hint=row and hints[row.id] or p.footer
    if hint then small:draw(fit(small,hint:match("[^\n]+") or "",244),128,150,help) end
  end
  local btn=ui.buttons
  if self.failed then small:draw("Save failed",8,174,white)
  elseif p.shortcut then btn:draw("UNOVA",0,168,104,false)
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

return Recomp
