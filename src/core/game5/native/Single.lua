-- One 256 x 192 play surface. Layouts describe both the visible pieces of
-- the two live screens and where a press on each piece should go. Keep
-- those decisions together, including for a drag across a moving menu.
local ffi=require("ffi")
local bit=require("bit")
local C=require("src.core.game5.native.Client").bind()
local Intro=require("src.core.game5.native.SingleIntro")
local Ending=require("src.core.game5.native.SingleEnding")
local Album=require("src.core.game5.native.SingleAlbum")
local Relearn=require("src.core.game5.native.SingleRelearn")
local Recorder=require("src.core.game5.native.SingleRecorder")
local Mail=require("src.core.game5.native.SingleMail")
local Trade=require("src.core.game5.native.SingleTrade")
local Union=require("src.core.game5.native.SingleUnion")
local Facility=require("src.core.game5.native.SingleFacility")
local Battle=require("src.core.game5.native.SingleBattle")
local Field=require("src.core.game5.native.SingleField")
local Activities=require("src.core.game5.native.SingleActivities")
local Single={}
local View={}
View.__index=View
local band,bor=bit.band,bit.bor
local function has(bits,mask) return band(bits,mask)~=0 end
local full={[0]={base=0},{base=1},{base=2}}
local detail={base=1,{hidden=true,action="other"}}

function View:pixel(screen,x,y)
  local p=self[screen]
  local i=(y*256+x)*4
  return p[i],p[i+1],p[i+2]
end

local function button(game,_,_,layer)
  game.options.buttons:draw(layer.label,layer.dx,layer.dy,layer.dw,false)
end
local function key(label,action,x,y,w)
  return {draw=button,action=action,label=label,dx=x,dy=y,dw=w,dh=24}
end
local walk={base=1,key("X","dsx",224,168,32)}
local gear={base=1,walk[1],key("C-Gear","other",0,168,64)}
local gearOpen={base=2,key("Back","other",0,0,48)}
-- Geonet lists use the D-pad's page commands. Move the original list
-- four pixels up to fit the buttons above its message window.
local locations={base=1,{screen=1,y=4,h=124},
  key("Prev","left",16,122,72),key("Back","b",96,122,64),key("Next","right",168,122,72)}
-- The entire touch surface (including View and Quit) fits above the
-- original message. Repeat the empty grid under the sides so a saved
-- location's text never peeks around the globe. Tap the message to
-- see the complete area record, then tap it again to return.
local globe={base=2,{screen=1,action="other"},
  {screen=1,y=64,h=64,action="other"},
  {screen=2,dx=32,dw=192,dh=144}}
local noWalk=bor(C.BLACK_EVENT,C.BLACK_FIELD_SHORTCUT,C.BLACK_FIELD_TEXT,
                 C.BLACK_FIELD_CHOICE,C.BLACK_GEAR_BOOT,C.BLACK_X_MENU)

-- A small number of activities switch off one LCD completely. Keep a
-- visible picture through those changes without reading screen-sized
-- tables back from the graphics driver.
local function blank(view,screen)
  local r,g,b=view:pixel(screen,0,0)
  if r~=g or r~=b or (r>8 and r<247) then return false end
  for y=8,191,24 do
    for x=8,255,32 do
      local a,c,d=view:pixel(screen,x,y)
      if a~=r or c~=g or d~=b then return false end
    end
  end
  return true
end

local function layout(game,f,view)
  if f.overlay==219 then
    if f.sub==17 or f.sub==18 then return globe end
    if f.sub==9 or f.sub==12 then return locations end
    return 1
  end
  local intro=Intro.layout(game,f,view)
  if intro then return intro end
  local ending=Ending.layout(game,f,view)
  if ending then return ending end
  local album=Album.layout(game,f,view)
  if album then return album end
  local recorder=Recorder.layout(game,f,view)
  if recorder then return recorder end
  local mail=Mail.layout(game,f,view)
  if mail then return mail end
  local trade=Trade.layout(game,f,view)
  if trade then return trade end
  local union=Union.layout(game,f,view)
  if union then return union end
  local facility=Facility.layout(game,f,view)
  if facility then return facility end
  local battle=Battle.layout(game,f,view)
  if battle then return battle end
  local activity=Activities.layout(game,f,view)
  if activity then return activity end
  local relearn=Relearn.layout(game,f,view)
  if relearn then return relearn end
  local field=Field.layout(game,f,view)
  if field==1 and f.overlay==21 and has(f.flags,C.BLACK_FREE) and not has(f.flags,noWalk) then
    local mode=bit.rshift(band(f.flags,C.BLACK_FIELD_MODE_MASK),20)
    if mode==0 or mode==8 then return has(f.flags,C.BLACK_CGEAR) and gear or walk end
    if mode==5 then return walk end
  end
  if field then return field end
  if f.overlay==101 then return 2 end -- Feeling Check
  if blank(view,1) and not blank(view,2) then return 2 end
  return 1
end

local context=bor(C.BLACK_IN_GAME,C.BLACK_FIELD,C.BLACK_X_MENU,C.BLACK_BATTLE,
   C.BLACK_EVOLUTION,C.BLACK_EVENT,C.BLACK_TITLE_MENU,C.BLACK_FIELD_MODE_MASK,
   C.BLACK_FIELD_SHORTCUT,C.BLACK_FIELD_TEXT,C.BLACK_FIELD_CHOICE,C.BLACK_SUMMARY,
   C.BLACK_EVOLUTION_MENU,C.BLACK_EVOLUTION_LIST,C.BLACK_GEAR_BOOT)

-- F7 and Details are temporary. A menu change, cutscene or new prompt
-- returns control to the automatic layout. Each local player has its own
-- view, as well as its own pair of image buffers.
function Single.get(game)
  local core=game.native
  local f=core.displayFrame or core.frame
  local v=core.singleView
  if not v or v.handle~=core.handle then
    v=setmetatable({state={},handle=core.handle,
      ffi.cast("const uint8_t *",core.top),ffi.cast("const uint8_t *",core.bottom)},View)
    core.singleView=v
  end
  if v.number==f.frame then return v end
  v.number=f.frame
  v.f=f
  local flags=band(f.flags,context)
  local state=has(f.flags,C.BLACK_BATTLE) and f.battle_screen or
              (f.root==88 or f.overlay==-1 or f.overlay==219) and f.sub or 0
  if v.flags~=flags or v.overlay~=f.overlay or v.root~=f.root or v.sub~=state then
    v.manual=nil
  end
  v.flags,v.overlay,v.root,v.sub=flags,f.overlay,f.root,state
  local auto=layout(game,f,v)
  auto=full[auto] or auto
  local primary=auto.base==2 and 2 or 1
  if v.manual==primary then v.manual=nil end
  v.index=v.manual or primary
  v.layout=not v.manual and auto or auto.alternate or v.manual==1 and detail or auto==gear and gearOpen or full[2]
  return v
end

function Single.toggle(game)
  local v=Single.get(game)
  if v.manual then v.manual=nil else v.manual=3-v.index end
  v.number=nil
end

function Single.reset(game)
  if game.native then game.native.singleView=nil end
  game.choiceTap=nil
end

local function size(p)
  return p.dx or 0,p.dy or 0,p.dw or p.w or 256,p.dh or p.h or 192
end

local quad
function Single.draw(game)
  local v=Single.get(game)
  local layers=v.layout
  local g=love.graphics
  if layers.base>0 then g.draw(game.textures[layers.base]) end
  for _,p in ipairs(layers) do
    if not p.hidden then
      if p.draw then
        g.push("all")
        p.draw(game,v.f,v,p)
        g.pop()
      elseif p.screen then
        local x,y,w,h=size(p)
        local sw,sh=p.w or 256,p.h or 192
        quad=quad or g.newQuad(0,0,256,192,256,192)
        quad:setViewport(p.x or 0,p.y or 0,sw,sh)
        g.draw(game.textures[p.screen],quad,x,y,0,w/sw,h/sh)
      end
    end
  end
end

-- Keep the source rect of a pen stroke until lift. The pointer can move
-- off a small crop without falling through to an unrelated command.
local function project(p,x,y)
  local dx,dy,dw,dh=size(p)
  local w,h=p.w or 256,p.h or 192
  local sx=math.max(0,math.min(w-1,math.floor((x-dx)*w/dw)))
  local sy=math.max(0,math.min(h-1,math.floor((y-dy)*h/dh)))
  return p.screen,(p.x or 0)+sx,(p.y or 0)+sy,p.action,p
end
local source={{screen=1},{screen=2}}
function Single.map(layers,x,y,stroke)
  if stroke then return project(stroke,x,y) end
  for i=#layers,1,-1 do
    local p=layers[i]
    local dx,dy,dw,dh=size(p)
    if (p.action or p.screen) and x>=dx and y>=dy and x<dx+dw and y<dy+dh then
      return project(p,x,y)
    end
  end
  if layers.base==0 then return nil,x,y,"none" end
  return project(source[layers.base],x,y)
end

-- Script choices are on the upper LCD. Walk the real cursor using the
-- D-pad and confirm only after the requested row is selected. Ignore
-- stray taps beside the window, particularly on a Yes/No question.
function Single.choice(game,f,x,y)
  local w,h=f.choice_w*8,f.choice_h*8
  local u,v=x-8*f.choice_x,y-8*f.choice_y
  game.choiceTap=nil
  if u<0 or v<0 or u>=w or v>=h or f.choice_rows==0 then return end
  local index=f.choice_scroll+math.floor(v*f.choice_rows/h)
  if index<f.choice_count then
    game.choiceTap={index=index,start=f.frame,next=f.frame,count=f.choice_count,
                    x=f.choice_x,y=f.choice_y}
  end
end
function Single.choiceKeys(game,f)
  local tap=game.choiceTap
  if not has(f.flags,C.BLACK_FIELD_CHOICE) or f.frame-tap.start>180 or
     f.choice_count~=tap.count or f.choice_x~=tap.x or f.choice_y~=tap.y then
    game.choiceTap=nil
    return 0
  end
  if f.frame<tap.next then return 0 end
  local pos=f.choice_scroll+f.choice_cursor
  if pos==tap.index then
    game.choiceTap=nil
    return 1
  end
  tap.next=f.frame+8
  return pos<tap.index and 128 or 64
end

return Single
