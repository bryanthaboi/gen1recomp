-- Single and stacked presentations. UI positions are in DS pixels, shared
-- with the pointer hit tests below. The field uses a double-size depth buffer.
local Art = require("src.core.game4.UiArt")
local Preferences = require("src.core.game4.Preferences")
local Route = require("src.core.game5.field.Route")
local Buttons = require("src.core.game5.menu.Buttons")
local Title = require("src.core.game5.menu.Title")
local Records = require("src.core.game5.menu.Records")
local Inventory = require("src.core.game5.Inventory")
local DSHost = require("src.mods.DSHost")
local DSPipelines = require("src.mods.DSPipelines")
local DSScreens = require("src.mods.DSScreens")
local DSRender = require("src.mods.DSRender")
local GameViewport = require("src.render.GameViewport")
local Scenes = require("src.core.game5.Scenes")
local Arrival = require("src.core.game5.Arrival")
local Gift = require("src.core.game5.Gift")
local WeatherView = require("src.core.game5.field.WeatherView")
local UnionPlaza = require("src.core.game5.field.UnionPlaza")
local View = {}
local Ready = require("src.core.game5.menu.Ready")
local floor, sin = math.floor, math.sin
local white, black = {1,1,1}, {0,0,0}
local ink, shadow = {11/31,10/31,10/31}, {20/31,20/31,21/31}

local function label(f,s,x,y,align)
  f:draw(s,x,y,{align=align,color=white,shadow=black})
end

-- The frame data in arm9/bmp_menuwork uses 3x3 patterns of 8px tiles.
-- Keep the edges at their original thickness even on the short yes/no menu.
local function frame(g,x,y,w,h,rounded)
  local lg=love.graphics
  if not g.frames then
    local path="a/0/0/5"
    g.frames={square=Art.tiles(g.cart,path,9,3,3,3),rounded=Art.tiles(g.cart,path,11,0,3,3)}
    g.arrow=Art.tiles(g.cart,path,12,4,1,1)
    g.slices={}
    for i=0,8 do g.slices[i]=lg.newQuad(i%3*8,floor(i/3)*8,8,8,24,24) end
  end
  lg.setColor(251/255,251/255,251/255)
  local image=rounded and g.frames.rounded or g.frames.square
  for i=0,8 do
    local col,row=i%3,floor(i/3)
    lg.draw(image,g.slices[i],x+(col==2 and w-8 or col*8),y+(row==2 and h-8 or row*8),
      0,col==1 and w/8-2 or 1,row==1 and h/8-2 or 1)
  end
  lg.setColor(white)
end

View.frame=frame

-- The balloon of a choice stays until the event closes it.
local function voice(g) return g.speaker or g.mode=="wipe" and g.balloon or nil end

local function high(g) return g.textTop or g.mode=="wipe" and not g.speaker and g.balloonTop end

local function speech(g)
  local who=voice(g)
  if not who or who=="system" then return end
  local id=tonumber(who:match("^#(%d+)"))
  local pose=g.field:pose(g.player)
  local actor=pose and pose[who] or id==255 and g.player
  if not actor then
    for _,a in ipairs(g.field:actors(g.player)) do
      if a.kind==who or id and a.id==id then actor=a break end
    end
  end
  if not actor or actor.hidden then return end
  local plane=g.player.map=="zone:121" and require("src.core.game5.field.Dragons").actorPlane(g.field,actor.id)
  local x,y=Route.project(g,actor.x,actor.y,2,actor.rail,plane and plane.upper)
  if not (x and x>0 and x<256) then return end
  -- Overlay 21 0x021b0960 and its offsets at 0x021d939c.
  local side=who:match("[LR]$")
  local right=side and side=="R" or not side and x>=128
  if side or x>=80 and x<176 then x=x+(right and 6 or -6) end
  return floor(x),floor(y)-(high(g) and 22 or 14),right and 184 or 72
end

local function message(g,lines,limit)
  local lg=love.graphics
  local sx,sy,base=speech(g)
  local system=voice(g)=="system"
  local top=high(g) and 0 or 144
  local field=g.background=="field"
  local x=(g.evolution or g.stage or field and g.mode=="name") and 8 or field and 16 or 12
  local age=limit and g.pageAt and floor((g.time-g.pageAt)*60+1e-6) or 8
  if g.mode=="closeText" then age=math.max(0,7-floor((g.time-g.since)*60+1e-6)) end
  -- ov021 TALKMSGWIN_UpdateBalloon opens in quarters from the speaker's
  -- position, two frames each. Only spoken messages have this motion.
  if g.mode=="closeText" and not sx then return end
  local growing
  if sx and not g.scrollFrom and age<8 then
    if age<=0 then return end
    lg.push()
    lg.translate(sx,sy)
    lg.scale(math.ceil(age/2)/4)
    lg.translate(-sx,-sy)
    limit,growing=0,true
  end
  if system then
    require("src.core.game5.menu.Box").dark(2,top+2,252,44)
  else
    if sx then
      local y=top==0 and 45 or 147
      lg.setColor(251/255,251/255,251/255)
      lg.polygon("fill",sx,sy,base-8,y,base+8,y)
    end
    frame(g,0,top,256,48,g.mode~="name" and not growing and not g.stage)
  end
  if sx and not g.scrollFrom and age<8 then lg.pop() return end
  if g.scrollFrom and age<4 then
    -- Scroll the existing two lines inside the text area before drawing
    -- the next one. Scissors use the doubled backing canvas coordinates.
    lg.push("all")
    lg.intersectScissor(x*2,(top+8)*2,464,64)
    local y=top+8-4*age
    local style=system and {color=white,shadow=black} or {color=ink,shadow=shadow}
    g.font:draw(g.scrollFrom,x,y,style)
    g.font:draw(lines[1],x,y+16,style)
    lg.pop()
    return
  end
  for i,s in ipairs(lines) do
    if limit then
      s=s:gsub("[^\128-\191][\128-\191]*",function(c)
        limit=limit-1
        return limit>=0 and c or ""
      end)
    end
    if system then
      local y=top+8+(i-1)*16
      local first,last
      if g.highlight then first,last=s:find(g.highlight,1,true) end
      if first then
        local before,word=s:sub(1,first-1),s:sub(first,last)
        label(g.font,before,x,y)
        g.font:draw(word,x+g.font:width(before),y,{color={0.3,0.68,0.94},shadow=black})
        label(g.font,s:sub(last+1),x+g.font:width(before..word),y)
      else label(g.font,s,x,y) end
    else g.font:draw(s,x,top+8+(i-1)*16,{color=ink,shadow=shadow}) end
  end
  if limit and limit>=0 and not g.stage then
    if system then lg.polygon("fill",240,top+33,248,top+33,244,top+38)
    else lg.draw(g.arrow,field and 240 or 237,top+32+floor(1.5*sin(6*g.time))) end
  end
end

View.frame=frame

function View.lines(g,lines,x,y,limit)
  for i,s in ipairs(lines) do
    if limit then
      s=s:gsub("[^\128-\191][\128-\191]*",function(c)
        limit=limit-1
        return limit>=0 and c or ""
      end)
    end
    g.font:draw(s,x,y+(i-1)*16,{color=ink,shadow=shadow})
  end
end

function View.system(g,lines)
  local speaker=g.speaker
  g.speaker="system"
  message(g,lines)
  g.speaker=speaker
end

-- The question of a choice, true while it still prints.
function View.prompt(g)
  local printing=g:printing()
  message(g,g.page,printing and floor(g.printTime*g.printRate) or nil)
  return printing
end

local function confirmation(g)
  if View.prompt(g) then return end
  local field=g.background=="field"
  local story=field or g.background=="starter"
  local rows={}
  for i=1,2 do rows[i]=story and g.text:get(430,21+i,true) or g.text:get(44,18+i) end
  require("src.core.game5.menu.Box").yesNo(g,(field or g.stage) and 184 or 168,(field or g.stage) and 72 or 96,rows,g.cursor,g.speaker=="system")
end

local function location(g,p)
  if p.map=="route" or p.map=="town" then return g.text:get(89,p.map=="town" and 4 or 14) end
  if p.map~="home" and p.map~="bedroom" and p.map~="lab" and p.map~="bianca" then
    local zone=g.field:zone(p.map)
    return zone and g.text:get(89,zone.place) or "Unknown location"
  end
  local id=p.map=="lab" and 35 or p.map=="bianca" and 34 or 32
  return (g.text:get(428,id,true):gsub("{0100:0}",function() return p.name end))
end

local titleCommands={1,2,3,7}
local unavailable={
  future="Save requires a newer version.",
  damaged="Save data is damaged.",
  slot="Save slot unavailable.",
  io="Could not read the save.",
}
local function titleLayout(g)
  if g.hasFile and not g.dualScreen then return Title.layout(#titleCommands) end
  return 16,g.hasFile and 112 or 0,24
end

local function titleSave(g,index)
  local lg,p=love.graphics,g.continue
  if not g.startArt then
    local path="a/0/3/5"
    g.startArt=Title.art(g.cart)
    g.startArt.lower=Art.screen(g.cart,path,1,0,4,{opaque=true})
    g.startArt.long=Art.screen(g.cart,path,3,6,4)
    g.startArt.selectedLong=Art.screen(g.cart,path,3,6,4,{bank=-1})
    g.startArt.flashLong=Art.screen(g.cart,path,3,6,4,{bank=-3})
    g.startArt.flash=Art.screen(g.cart,path,3,7,4,{bank=-3})
  end
  local a=g.startArt
  lg.setColor(white)
  if index==2 then return lg.draw(a.lower) end
  lg.draw(a.bg)
  local flash=g.mode=="startrow" and floor((g.time-g.since)*12+1e-6)%2==0
  local top,height,row=titleLayout(g)
  if p then
    if a.avatarGender~=p.gender then
      local n=p.gender=="girl" and 2 or 0
      a.avatar=Art.cell(g.cart,"a/0/3/1",5+n,n,0,4+n,0)
      a.avatarGender=p.gender
    end
    -- Only resize the frame. The portrait and all five lines of save
    -- information keep their original pixels.
    local nameY=top+(height==112 and 32 or 24)
    local statsY=top+(height==112 and 72 or 56)
    lg.draw(g.cursor==1 and (flash and a.flashLong or a.selectedLong) or a.long,24,top,0,1,height/112)
    label(g.font,g.text:get(179,0),40,top+(height==112 and 4 or 2))
    a.avatar(56,nameY+16)
    g.font:draw(p.name,80,nameY,{color=p.gender=="girl" and {1,0.1,0.2} or {0.15,0.65,1},shadow=black})
    label(g.font,location(g,p),80,nameY+16)
    local time=g.text:get(179,9):gsub("{0202:0}",floor(p.playtime/3600))
      :gsub("{0201:1}",("%02d"):format(floor(p.playtime/60)%60))
    label(g.font,time,40,statsY+16)
    label(g.font,g.text:get(179,11):gsub("{0201:0}",Records.count(p.badges)),40,statsY)
    if p.stage>=4 then
      local seen=Records.count(p.seen)
      label(g.font,g.text:get(179,10):gsub("{0202:0}",seen),120,statsY)
    end
  elseif g.hasFile then
    local missing=g.refused and require("src.core.game5.Persistence").missingData[g.refused]
    if missing then
      label(g.font,"Missing or damaged "..missing.." data.",128,48,"center")
      label(g.font,"Please re-import Black.",128,65,"center")
    else
      label(g.font,unavailable[g.refused] or "Save unavailable.",128,65,"center")
    end
    if g.refused then
      label(g.font,"B to return to the title",128,84,"center")
      return
    end
  end
  local y=top+height
  -- The last two rows are visible but unavailable here.
  for _,id in ipairs(titleCommands) do
    if y>=192 then break end
    local active=id==1 and (not p or g.cursor==2) or id==2 and p and g.cursor==3
    lg.draw(active and (flash and a.flash or a.selected) or a.short,24,y,0,1,row/24)
    label(g.font,g.text:get(179,id),40,y+floor((row-16)/2))
    y=y+row
  end
end

local function starter(g,index)
  local lg=love.graphics
  local choice=g.choice
  if not g.gifts then
    local path="a/2/0/5"
    g.gifts={bg={},light={}}
    for i=0,3 do
      local pal=({[0]=7,9,8,10})[i]
      g.gifts.bg[i]=Art.screen(g.cart,path,16,19,pal,{opaque=true})
      if i>0 then
        g.gifts.light[i]=Art.screen(g.cart,path,16,20,pal)
        g.gifts[i]={lit=Art.cell(g.cart,path,11+i,20+i,0,2*i-2,0),
          dim=Art.cell(g.cart,path,11+i,20+i,0,2*i-1,0)}
      end
    end
  end
  lg.setColor(white)
  local tick=floor((g.time-(g.choiceAt or g.since))*60+1e-6)
  local _,_,_,light=Gift.pose(choice or 1,tick)
  lg.draw(g.gifts.bg[0])
  if choice then
    lg.setColor(1,1,1,light)
    lg.draw(g.gifts.bg[choice])
    lg.draw(g.gifts.light[choice])
  end
  local function portrait(i,selected)
    local x,y,scale,alpha=Gift.pose(i,selected and tick or 0)
    lg.push()
    lg.translate(x,y)
    lg.scale(scale)
    lg.setColor(1,1,1,choice and 1 or light)
    if alpha<1 then g.gifts[i].dim(0,0) end
    if alpha>0 then
      lg.setColor(1,1,1,alpha)
      g.gifts[i].lit(0,0)
    end
    lg.pop()
    lg.setColor(white)
  end
  for i=1,3 do if choice~=i then portrait(i,false) end end
  if choice then
    portrait(choice,true)
    if tick<16 then return end
    lg.setColor(0,0,0,0.5)
    lg.rectangle("fill",0,136,256,48)
    lg.setColor(white)
    local text=g.text:get(430,19-choice,true):gsub("{bd02:0}",""):gsub("{0101:1}",g.battle:name(492+choice*3))
    label(g.font,text,128,145,"center")
  elseif not index then label(g.font,g.text:get(430,19,true),128,151,"center") end
end

local function back(g)
  g.buttons=g.buttons or Buttons.new(g.cart,g.font)
  g.buttons:draw(g.text:get(9,66),176,168,80,false,true)
end

local function inventory(g)
  local lg=love.graphics
  if not g.bagArt then
    local path="a/0/8/8"
    g.bagArt={bg=Art.screen(g.cart,path,6,7,8,{opaque=true}),slot=Art.screen(g.cart,path,17,23,8)}
  end
  local a,id=g.bagArt,g.items[g.cursor]
  lg.setColor(white)
  lg.draw(a.bg)
  lg.draw(a.slot)
  label(g.font,g.text:get(34,3),13,7)
  if id then
    local info=Inventory.info(g.cart,id)
    if not a[id] then
      local tile,pal=Inventory.icon(g.cart,id)
      a[id]=Art.tiles(g.cart,"a/0/2/5",tile,pal,4,4)
    end
    lg.draw(a[id],112,60)
    label(g.font,g.text:get(55,info.pocket),241,7,"right")
    label(g.font,g.text:get(54,id),128,36,"center")
    if info.pocket~=4 then label(g.font,g.text:get(17,10):gsub("{0202:0}",Inventory.count(g.player,id)),212,67,"right") end
    if #g.items>1 then
      g.arrow=g.arrow or Art.tiles(g.cart,"a/0/0/5",12,4,1,1)
      lg.draw(g.arrow,24,56,math.pi/2)
      lg.draw(g.arrow,232,64,-math.pi/2)
    end
    label(g.font,g.text:get(53,id),128,104,"center")
    if g.bagPick or Inventory.usable(g.cart,id) then
      back(g)
      g.buttons:draw(g.bagPick and g.text:get(3,5) or g.text:get(17,31),0,168,80,true)
    end
    if not g.bagPick and require("src.core.game5.menu.Trash").allowed(g,id) then
      g.buttons:draw(g.text:get(3,1),112,168,64,false)
    end
    local row=not g.bagPick and Ready.bagRow(g)
    if row then Ready.box(g,row,88,172) end
  end
  back(g)
end

local function dex(g)
  local lg,p=love.graphics,g.player
  if not g.dexArt then
    local path="a/1/5/9"
    g.dexArt={bg=Art.screen(g.cart,path,56,62,48,{opaque=true})}
    for i=66,68 do g.dexArt[i]=Art.screen(g.cart,path,58,i,48) end
  end
  local caught=Records.caught(p)
  local seen,owned=Records.count(p.seen),Records.count(caught)
  lg.setColor(white)
  lg.draw(g.dexArt.bg)
  label(g.font,g.text:get(276,0),128,1,"center")
  label(g.font,g.text:get(276,2),12,33)
  label(g.font,tostring(seen),96,33,"right")
  label(g.font,g.text:get(276,3),12,54)
  label(g.font,tostring(owned),96,54,"right")
  local current=g.regional[g.cursor]
  if p.seen[tostring(current)] then g.battle:sprite(current,51,133,1,g.time) end
  local first=math.max(1,math.min(g.cursor-2,#g.regional-4))
  for i=1,5 do
    local id=g.regional[first+i-1]
    local y=29+(i-1)*26
    local known=p.seen[tostring(id)]
    lg.setColor(1,1,1,first+i-1==g.cursor and 1 or 0.55)
    lg.draw(g.dexArt[caught[id] and 66 or known and 67 or 68],103,y)
    label(g.small,("%03d"):format(g.national and id or id-494),120,y+5,"center")
    label(g.font,known and g.battle:name(id) or g.text:get(276,7),163,y+3)
  end
  lg.setColor(white)
  back(g)
  Ready.box(g,Ready.dex,152,172)
end

local function world(g)
  if g.host.zoom~=nil then g.field.zoom=Preferences.scale() end
  local motion=g.motion
  local t=motion and (1-motion.elapsed/motion.duration) or 0
  local scene=g.field:view()
  DSPipelines.draw(g,scene,function()
    g.field:draw(g.player,g.time,motion and t*motion.x or 0,motion and t*motion.y or 0,motion and motion.duration,motion)
    if not scene.pass then WeatherView.draw(g.field,g.player.map) end
  end,function()
    scene:overlay(g.player,g.time)
    WeatherView.draw(g.field,g.player.map)
  end,g.mode=="encounter")
  if g.mode=="field" then
    Route.draw(g)
  end
  local scripted = g.scriptBanner and (g.mode=="walkscene" or g.mode=="wipe")
  if g.banner and (g.mode=="field" or scripted or (g.player.map=="route" and g.player.stage==4)) then
    g.field:banner(g.player,g.font,g.time-g.banner)
  end
end

local function opening(g,screen)
  local stage=g.background=="gender" and g.mode=="confirm" and "name" or g.background
  local drawMinccino=(g.minccino or g.recalling) and function(x,y,scale,t)
    g.battle:sprite(572,x,y,scale,t,false,true)
  end
  g.opening:draw(stage,g.time-g.since,g.player.gender,g.minccino,g.friend,g.releaseTime,drawMinccino,screen,g)
end

local function gift(g,t,index)
  g.gift=g.gift or Gift.new(g.cart)
  local selecting=g.background=="starter"
  local take=g.mode=="takeball" and floor((g.time-g.since)*60+1e-6)
  g.gift:draw(t,index,selecting and g.choice or nil,g.mode=="confirm",g.time,g.choiceAt,g.zoomAt,g.unzoomAt,take)
  if take then return end
  if g.mode=="letter" and index~=2 then
    label(g.font,g.letter,43,51)
  elseif selecting then
    label(g.font,g.text:get(430,g.mode=="confirm" and 20 or 19,true),128,152,"center")
    if g.mode=="starter" and g.touchChoice then
      g.buttons=g.buttons or Buttons.new(g.cart,g.font)
      g.buttons:draw(g.text:get(430,21,true),72,168,112,false)
    elseif g.mode=="confirm" and g.time-g.zoomAt>=18/60 then
      g.buttons=g.buttons or Buttons.new(g.cart,g.font)
      for i=1,2 do
        g.buttons:draw(g.text:get(430,21+i,true),184,88+(i-1)*24,72,g.cursor==i,i==2)
      end
    end
  end
end

local function application(g)
  local m,p=g.cover and g.cover.view or g.mode,g.player
  if g.menu.recomp then g.menu.recomp:draw()
  elseif m=="menu" or m=="field" and g.menu.closeAt then g.menu:draw(p,g.time)
  elseif m=="options" then g.options:draw(p,g.time,g.dualScreen)
  elseif m=="party" then
    g.battle:drawParty(p,g.cursor,g.time,g.partyPrompt or g.text:get(157,g.usingPotion and 13 or 9))
  elseif m=="services" then require("src.core.game5.menu.Services").draw(g)
  elseif m=="bag" then inventory(g)
  elseif m=="dex" and (g.dex or g.dexDetail) then require("src.core.game5.Dex").draw(g)
  elseif m=="dex" then dex(g)
  else return false end
  return true
end

local function lower(g)
  if application(g) then return end
  if g.background=="field" and g.dowsing then require("src.core.game5.field.Dowsing").draw(g)
  elseif g.background=="field" then g.menu:idle(g.player)
  elseif g.background=="starter" then gift(g,Gift.duration,2)
  else opening(g,2) end
end

local function screen(g,index)
  local m=g.cover and g.cover.view or g.mode
  if g.global then return g.global:paint(index) end
  if m=="credits" then return require("src.core.game5.CreditsView").draw(g,index) end
  if m=="musical" then return require("src.core.game5.activities.MusicalView").draw(g,index) end
  if m=="summit" then return require("src.core.game5.field.Summit").draw(g,index) end
  if m=="castleRise" then return require("src.core.game5.field.CastleRise").draw(g,index) end
  if m=="castleDemo" then return require("src.core.game5.field.CastleDemo").draw(g,index) end
  if m=="railMap" and index~=2 then return require("src.core.game5.script.Trains").draw(g) end
  if m=="words" then return g.words:draw(index) end
  if m=="testResult" then return require("src.core.game5.script.Institute").draw(g,index) end
  if m=="cruise" then return require("src.core.game5.field.Cruise").draw(g,index) end
  if m=="drawbridge" then return require("src.core.game5.field.Drawbridge").draw(g,index) end
  if g.stage and m~="services" then return g.stage.screen.stage(g,index,{message=message,confirmation=confirmation}) end
  if g.evolution and m~="services" then
    return require("src.core.game5.Evolution").draw(g,index,{message=message,confirmation=confirmation})
  end
  if m=="encounter" then return require("src.core.game5.Encounter").draw(g,index,world) end
  if g.saveWindow then
    if index==1 then world(g) end
    return require("src.core.game5.SaveWindow").draw(g,index,frame,location)
  end
  if m=="options" and index==1 then return g.options:drawTop(g.time) end
  if m=="party" and index==1 then return g.battle:drawPartyTop() end
  if m=="bag" and index then return require("src.core.game5.Bag").draw(g,index) end
  if m=="dex" and index then return require("src.core.game5.Dex").draw(g,index) end
  if m=="services" and g.service and g.service.screen and g.service.screen.over then
    if index==2 then g.menu:idle(g.player) else world(g) g.service.screen.draw(g) end
    return
  end
  if m=="services" and g.service and g.service.box then
    if index==2 then g.menu:idle(g.player) else
      world(g)
      if g.moneyBox then require("src.core.game5.menu.Box").money(g) end
      require("src.core.game5.menu.Services").draw(g)
    end
    return
  end
  if m=="services" and index==1 and require("src.core.game5.menu.Services").upper(g) then return end
  if m=="battle" then return g.battle:draw(g.time,index) end
  if m=="name" then
    if index==1 then
      g.naming:drawBackdrop()
      local prompt=g.naming.error or g.naming.prompt
      message(g,g.font:wrap(prompt,228))
    else g.naming:draw(g.time,index==2) end
    return
  end
  if m=="season" then
    if index~=2 then Arrival.season(g,g.time-g.since) end
    return
  elseif m=="aerial" then
    local elapsed=g.time-g.since
    if index~=2 then
      g.field.drawArrival(g,elapsed)
      Arrival.caption(g,elapsed)
    end
    if index==2 and elapsed>15 then
      love.graphics.setColor(1,1,1,math.min(1,(elapsed-15)/2))
      love.graphics.rectangle("fill",0,0,256,192)
    end
    return
  end
  if m=="gift" or m=="letter" then return gift(g,g.giftTime,index) end
  if g.background=="mysterygift" then
    return require("src.core.game5.menu.MysteryGift").draw(g,index,{message=message,confirmation=confirmation})
  end
  if g.background=="titlesave" then
    titleSave(g,index)
    if m=="confirm" and index~=2 then confirmation(g) end
    return
  end
  if index==2 then return lower(g) end
  if not index and (m=="menu" or g.menu.closeAt) then
    world(g)
    g.menu:upper(g.time)
  end
  if not index and application(g) then return end
  if g.background=="field" then
    world(g)
    if g.moneyBox then require("src.core.game5.menu.Box").money(g) end
    if not index and g.dowsing and m=="field" then require("src.core.game5.field.Dowsing").inset(g) end
    if m=="portrait" then
      frame(g,80,24,96,104)
      g.battle:sprite(g.portrait,128,76,1,0)
    elseif m=="receive" then
      require("src.core.game5.Receive").draw(g.cart,g.receiving,g.player.gender,g.time-g.since)
    end
    if m=="menu" or m=="field" and g.menu.closeAt then g.menu:upper(g.time) end
  elseif g.background=="starter" then
    if m=="takeball" and not index then return gift(g,Gift.duration) end
    starter(g,index)
    if index then return end
  else opening(g,index) end
  if m=="dialogue" then message(g,g.page,floor(g.printTime*g.printRate))
  elseif m=="closeText" then message(g,g.page,0)
  elseif m=="wipe" and g.page and not g.presenting then message(g,g.page)
  elseif m=="confirm" then confirmation(g)
  elseif m=="gender" then
    message(g,g.font:wrap(g.text:get(44,11):gsub("{.-}",""),232))
  end
end

local function render(g,target,index)
  local lg=love.graphics
  lg.push("all")
  lg.setCanvas({target,depthstencil=g.depth})
  lg.clear(0,0,0,1,0,1)
  lg.setColor(white)
  lg.scale(2,2)
  screen(g,index)
  if g.unionRoom then UnionPlaza.draw(g,index) end
  local bright,alpha=Scenes.brightness(g)
  if g.mode=="takeball" then
    bright,alpha=true,math.max(0,math.min(8,floor(((g.time-g.since)*60-57)/3)))/8
  end
  if alpha>0 then
    local c=bright and 1 or 0
    lg.setColor(c,c,c,alpha)
    lg.rectangle("fill",0,0,256,192)
    lg.setColor(white)
  end
  if g.hint and index~=2 then
    local text=g.hint
    local w,h=g.small:width(text),18
    if w>238 then
      local lines=g.small:wrap(text:gsub("%. ",".\n"),238)
      w=0
      for _,line in ipairs(lines) do w=math.max(w,g.small:width(line)) end
      text=table.concat(lines,"\n")
      h=h+(#lines-1)*g.small.h
    end
    w=w+18
    local y=g.mode=="field" and g.banner and g.time-g.banner<2.5 and 26 or 0
    lg.setColor(0,0,0,0.82)
    lg.rectangle("fill",256-w,y,w,h)
    lg.setColor(white)
    label(g.small,text,247,y+3,"right")
  end
  if index~=2 then DSScreens.draw(g) end
  lg.pop()
end

function View.draw(g)
  local lg=love.graphics
  lg.push("all")
  lg.origin()
  if g.dualScreen and not g.bottom then
    g.bottom=lg.newCanvas(512,384,{dpiscale=1})
    g.bottom:setFilter("nearest","nearest")
  end
  render(g,g.canvas,g.dualScreen and 1 or nil)
  if g.dualScreen then render(g,g.bottom,2) end
  lg.setColor(white)
  DSRender.begin(g)
  Preferences.present(g.canvas,g.dualScreen and g.bottom or nil)
  lg.pop()
  if GameViewport.active() then GameViewport.setTarget() end
  DSHost.hud(g,Preferences.hudViewport)
  DSRender.finish(g)
  if g.touchControls then g:fitPad() g.touchControls:draw() end
end

function View.tap(g,x,y)
  local m=g.mode
  if g.menu.recomp then return g.menu.recomp:pointer(x,y)
  elseif m=="battle" then
    g.battle:tap(x,y,g.dualScreen)
    return g:checkBattle()
  elseif m=="field" and g.dowsing then return require("src.core.game5.field.Dowsing").tap(g,x,y)
  elseif m=="field" then
    if g.dualScreen and g.player.cgear and not g.script and require("src.core.game5.menu.Gear").tap(g,x,y) then return end
    return g:press("start")
  elseif m=="menu" then return g:menuAction(g.menu:tap(x,y))
  elseif m=="options" then return g:optionsAction(g.options:tap(x,y))
  elseif m=="words" then return g:acceptWords(g.words:tap(x,y))
  elseif m=="services" then return require("src.core.game5.menu.Services").tap(g,x,y)
  elseif m=="party" then
    local slot=g.battle:partyTap(x,y)
    if not slot then return g:press("b") end
    if not g.player.party[slot] then return end
    g.cursor=slot
  elseif m=="bag" then
    if g.dualScreen then return require("src.core.game5.Bag").tap(g,x,y) end
    if y>=168 and x>=176 then return g:press("b") end
    if y>=168 and x>=80 and x<112 then return g:press("y") end
    if y>=168 and x>=112 then return g:press("select") end
    if y<168 then return g:press(x<128 and "left" or "right") end
    if x>=80 or not g.bagPick and not Inventory.usable(g.cart,g.items[g.cursor]) then return end
  elseif m=="dex" then
    if g.dexDetail and not g.dualScreen then return g:press("b") end
    if g.dex then return require("src.core.game5.Dex").tap(g,x,y) end
    if g.dualScreen then
      if y>=168 then
        if x>=208 then return g:press("b") end
        if x>=184 then return g:press("y") end
        if x>=136 then return g:press(x<160 and "up" or "down") end
        return
      end
      if x<96 then return g:press("a") end
      local dexView=require("src.core.game5.Dex")
      g.cursor=math.min(dexView.last(g),dexView.first(g)+floor(y/24))
    else
      if y>=168 and x>=148 then return g:press(x>=176 and "b" or "y") end
      if x<103 and y>=80 and y<168 then return g:press("a") end
      if x<103 or y<29 or y>=159 then return end
      g.cursor=math.max(1,math.min(g.cursor-2,#g.regional-4))+floor((y-29)/26)
    end
  elseif m=="name" then return g:acceptName(g.naming:tap(x,y))
  elseif m=="starter" then
    if g.dualScreen then
      local hit=Gift.touch(x,y)
      if hit=="pick" then
        if g.touchChoice then g:press("a") end
      elseif hit then
        if g.choice~=hit then g.choiceAt=g.time end
        g.choice,g.unzoomAt,g.touchChoice=hit,nil,true
        g.audio:effect(1352)
      end
      return
    end
    g.choice=math.min(3,1+floor(x/86))
    g.choiceAt,g.unzoomAt=g.time,nil
  elseif m=="titlesave" then
    if g.refused then
      if y>=80 and y<104 and x>=32 and x<224 then return g:press("b") end
      return
    end
    if x<32 or x>=224 then return end
    local top,height,row=titleLayout(g)
    local y0=top+height
    if y>=y0 and y<y0+row then g.cursor=g.continue and 2 or 1
    elseif g.continue and y>=y0+row and y<y0+2*row then g.cursor=3
    elseif g.continue and y>=top and y<y0 then g.cursor=1
    else return end
  elseif m=="confirm" then
    if g.saveWindow then
      if x<192 or y<48 or y>=96 then return end
      g.cursor=y<72 and 1 or 2
    elseif g.dualScreen and g.background=="starter" then
      if g.time-g.zoomAt<18/60 or x<184 or y<88 or y>=136 then return end
      g.cursor=y<112 and 1 or 2
    elseif g.background=="field" then
      if x<184 or y<72 or y>=120 then return end
      g.cursor=y<96 and 1 or 2
    else
      if x<168 or y<96 or y>=144 then return end
      g.cursor=y<120 and 1 or 2
    end
  elseif m=="gender" then
    g.cursor=x<128 and 1 or 2
    g.player.gender=g.cursor==1 and "boy" or "girl"
  end
  g:press("a")
end

return View
