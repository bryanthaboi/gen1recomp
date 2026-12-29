-- Black, ov034/report.c. The report stays on the lower LCD while the
-- field and the menu's down arrow remain visible on the upper LCD.
local Art = require("src.core.game4.UiArt")
local Buttons = require("src.core.game5.menu.Buttons")
local Records = require("src.core.game5.menu.Records")
local Clock = require("src.core.game5.Clock")
local SaveWindow = {}
local floor = math.floor
local path = "a/1/9/6"
local white = 251/255
local ink = {color={89/255,81/255,81/255},shadow={162/255,162/255,170/255}}
local light = {color={227/255,227/255,227/255},shadow={138/255,138/255,138/255}}

local function load(g)
  local art = {paper=Art.screen(g.cart,path,1,0,2),icons={},dots={},labels={}}
  for i=0,1 do art.dots[i]=Art.cell(g.cart,path,3,5,i,4) end
  for i=0,9 do art.labels[i]=g.text:get(168,i) end
  -- The last-save label begins with a centering directive, not a value.
  art.labels[7] = art.labels[7]:gsub("^{bd02:0}","")
  art.saving = g.text:get(36,3)
  art.saved = g.text:get(36,4)
  return art
end

local function fill(template,...)
  local values = {...}
  return (template:gsub("{%x+:(%d+)}",function(n) return tostring(values[tonumber(n)+1]) end))
end

local function two(n) return ("%02d"):format(n) end

local function records(g,a,location)
  local p,labels = g.player,a.labels
  local date = Clock.date(p)
  local function line(id,x,y,...)
    g.font:draw(fill(labels[id],...),x,y,ink)
  end
  -- REPORT_InitWindows: window coordinates in sReportWindowLayouts
  -- are in tiles, with two 16-pixel rows above and below the party.
  line(1,24,56,two(date.year%100),date.month,date.day)
  line(2,112,56,date.hour,two(date.min))
  line(3,24,72,location(g,p))
  line(4,24,128,Records.count(p.badges))
  if p.stage>=4 then
    line(5,128,128,Records.count(p.seen))
  end
  line(6,24,144,floor(p.playtime/3600),two(floor(p.playtime/60)%60))
  local stamp = p.meta and p.meta.savedAt
  if g.mode=="confirm" and type(stamp)=="number" and stamp>=0 and stamp<4102444800 then
    local last = os.date("*t",stamp)
    local text = fill(labels[7],two(last.year%100),last.month,last.day,last.hour,two(last.min))
    g.font:draw(text,128,172,{align="center",color=light.color,shadow=light.shadow})
  end
end

local function actors(g,a)
  local lg = love.graphics
  lg.setColor(white,white,white)
  for i,mon in ipairs(g.player.party) do
    local id = mon.egg and 650 or mon.id
    if not a.icons[id] then
      local palette=mon.egg and 1 or g.cart:member("menu_tables",0):byte(id+1)%16
      a.icons[id]=Art.cell(g.cart,"a/0/0/7",id*2+7,2,0,0,palette,nil,require("src.mods.DSSprites").monRamp(id))
    end
    a.icons[id](40+(i-1)*32,104)
  end
  -- REPORT_UpdateSaveAnim lights up to ten pieces, eight ticks apart.
  if g.mode=="saving" or (g.mode=="dialogue" and g.page[1]==fill(a.saved,g.player.name)) then
    local lit = g.mode=="saving" and floor((g.time-g.since)*60/8) or 10
    for i=1,10 do a.dots[i<=lit and 1 or 0](74+(i-1)*12,180) end
  end
  lg.setColor(1,1,1)
end

function SaveWindow.draw(g,index,frame,location)
  if index==1 then return g.menu:upper(g.time) end
  local lg = love.graphics
  g.saveArt = g.saveArt or load(g)
  local a = g.saveArt
  lg.setColor(0,0,0)
  lg.rectangle("fill",0,0,256,192)
  lg.setColor(white,white,white)
  lg.draw(a.paper)
  records(g,a,location)
  actors(g,a)
  frame(g,0,0,256,48)
  if g.mode=="saving" then
    g.font:draw(a.saving,8,8,ink)
  else
    for i,s in ipairs(g.page) do g.font:draw(s,8,8+(i-1)*16,ink) end
  end
  if g.mode=="confirm" then
    g.buttons = g.buttons or Buttons.new(g.cart,g.font)
    for i=1,2 do
      g.buttons:draw(a.labels[7+i],192,48+(i-1)*24,64,g.cursor==i,i==2)
    end
  end
end

-- The question, the save and its message. Returns nil for a no.
function SaveWindow.ask(g,write)
  local Scenes=require("src.core.game5.Scenes")
  g.saveWindow=true
  if not g:ask(g.text:get(39,3)) then
    g.saveWindow=nil
    return
  end
  local saved=write()
  if saved then
    Scenes.timed(g,"saving",80/60)
    g.audio:effect(1368)
    g:say((g.text:get(36,4):gsub("{0100:0}",function() return g.player.name end)))
  end
  g.saveWindow=nil
  return saved
end

return SaveWindow
