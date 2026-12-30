-- Single-display views of the cartridge's live battle screens. Reframe the
-- command and move keys while keeping the live labels and touch targets.
local Panel=require("src.core.game5.native.BattlePanel")
local bit=require("bit")
local C=require("src.core.game5.native.Client").bind()
local M={}

-- The two prompts are on separate LCDs. ov094 prints the answers at
-- y=48 and y=96. ov067's evolution answers occupy y=40 through y=135.
local question={base=2,
  {screen=1,y=144,h=48,dy=144,action="none"},
}

-- After a catch, overlay 92 keeps running while the Pokédex entry gives
-- way to the nickname prompt. Only the latter has both white button
-- outlines. Preserve the Pokémon, message and native cursor brackets by
-- removing the empty span on either side of each short Yes / No label.
local nickname={base=1}
for i=0,1 do
  local x,y=i*128,32+i*48
  nickname[#nickname+1]={screen=2,x=0,  y=y,w=24,h=48,dx=x,    dy=96}
  nickname[#nickname+1]={screen=2,x=88, y=y,w=80,h=48,dx=x+24, dy=96}
  nickname[#nickname+1]={screen=2,x=232,y=y,w=24,h=48,dx=x+104,dy=96}
  nickname[#nickname+1]={hidden=true,screen=2,x=64,y=y,w=128,h=48,dx=x,dy=96}
end
local function nicknameVisible(view)
  return view:pixel(2,90,34)>200 and view:pixel(2,90,77)>200
     and view:pixel(2,90,82)>200 and view:pixel(2,90,125)>200
     and view:pixel(2,90,78)<100
end

-- In battles with the Wonder Launcher, the left button also has a
-- second line with the available points. Preserve the digits underneath.
local function hasPoints(view)
  for x=26,45 do
    local r,g,b=view:pixel(2,x,183)
    if r>155 and g>155 and b>155 then return true end
  end
  return false
end

-- The DS cursor brackets lie outside the cropped command labels. Sample
-- the pink edge of each bracket, which also preserves touch-only mode
-- (no cursor) and the user's actual keyboard selection during a flash.
local commandCorners={{0,24},{0,144},{176,144},{88,152}}
local moveCorners={{0,32,128},{128,32,128},{0,80,160},{128,80,160}}
local function cursor(view,corners)
  for index,p in ipairs(corners) do
    for y=0,4,2 do
      for x=4,14,2 do
        local r,g,b=view:pixel(2,p[1]+x,p[2]+y)
        if r>225 and g<45 and b>110 and b<187 then return index end
      end
    end
  end
end

-- The LCD already contains the scenery behind the gauges. Retain the
-- original RGB555 text, outline, gender, level and caught icon (palette
-- 162), so even a custom nickname can be lifted clear of the white bar.
local gaugeInk
local function namePlate(game,view,back)
  local x=back and 248 or 8
  for y=back and 118 or 40,back and 122 or 40 do
    -- Follow the two-pixel bob of the grey/white rim. Leave the screen
    -- alone during transitions and when a gauge is hidden.
    local edge=view:pixel(1,x,y)
    if edge>=96 and edge<=100 and view:pixel(1,x,y+1)>245 and view:pixel(1,x,y+4)>205 then
      local g=love.graphics
      gaugeInk=gaugeInk or g.newShader([[
        vec4 effect(vec4 tint,Image image,vec2 uv,vec2 screen) {
          vec3 c=Texel(image,uv).rgb;
          vec3 p=min(floor(c*32.0),vec3(31.0));
          bool ink=p==vec3(31) || p==vec3(4)
                || p==vec3(0,24,21) || p==vec3(3,16,14)
                || p==vec3(31,8,14) || p==vec3(20,9,11)
                || p==vec3(31,21,0) || p==vec3(20,16,5)
                || (uv.x<12.0/256.0 && (p==vec3(22) || p==vec3(12)));
          return vec4(c,ink ? 1.0 : 0.0);
        }
      ]])
      -- The bevel tapers towards the centre of the field.
      local edgeX=back and 142 or 117
      g.setColor(0.06,0.07,0.10,0.84)
      g.rectangle("fill",back and edgeX or edgeX-128,y-25,128,9)
      for inset=1,6 do
        g.rectangle("fill",back and edgeX+inset or edgeX-128,y-25-inset,128-inset,1)
      end
      g.setShader(gaugeInk)
      -- The red upper half of the caught icon occupies the left margin.
      local left=back and 144 or 12
      if not back then
        local r,green,b=view:pixel(1,7,y-6)
        if r>245 and green<80 and b>100 and b<125 then left=4 end
      end
      Panel.get(game):drawPart(game.textures[1],left,y-10,back and 112 or 116-left,10,left,y-27)
      g.setShader()
      return
    end
  end
end

local function drawPlates(game,f,view)
  if f.battle_rule~=0 then return end
  namePlate(game,view,false)
  namePlate(game,view,true)
end

local function drawCommands(game,_,_,layer)
  Panel.get(game):draw(layer.cursor,layer.regions,game.textures[2],layer.launcher)
end

-- Map each whole key to an interior rectangle on the touch LCD. Keep the
-- regions separate so dragging across a seam cannot select a second key.
local function commands(regions,launcher)
  local source={{93,72,70},{8,launcher and 160 or 152,64},{182,152,74},{104,160,48}}
  local field={screen=1,y=regions==Panel.row and 8 or 16,h=regions[1][2],action="none"}
  local hits={}
  for j,key in ipairs(regions) do
    local crop=source[j]
    hits[j]={screen=2,hidden=true,x=crop[1],y=crop[2],w=crop[3],h=32,
             dx=key[1],dy=key[2],dw=key[3],dh=key[4]}
  end
  local selected={}
  for i=0,4 do
    selected[i]={base=1,field,{draw=drawPlates},
      {draw=drawCommands,regions=regions,launcher=launcher,cursor=i>0 and i or nil},
      unpack(hits)}
  end
  return selected
end
local standard=commands(Panel.regions)
local launcher=commands(Panel.regions,true)
local multi=commands(Panel.row)
local multiLauncher=commands(Panel.row,true)

local function drawMoves(game,_,view)
  local panel=Panel.get(game)
  local lcd=game.textures[2]
  panel:back()
  local selected=cursor(view,moveCorners)
  for i,pos in ipairs(moveCorners) do
    local x,y,dy=unpack(pos)
    -- The centre of the top bevel carries the type colour, even when
    -- cursor brackets cover the corners. The name, badge and PP are live.
    panel:move(x,dy,view:pixel(2,x+64,y+1))
    panel:drawPart(lcd,x+14,y+11,100,13,x+14,dy+3)
    panel:drawPart(lcd,x+16,y+26,96,14,x+16,dy+15)
    if i==selected then panel:cursor(x,dy,128,32) end
  end
end

local moves={base=1,
  {screen=1,y=16,h=128},
  {draw=drawPlates},{draw=drawMoves},
  -- The first key press in touch mode only reveals the cursor. Send
  -- taps on the field and the arrow to the actual touch-screen Back key.
  {hidden=true,screen=2,x=200,y=151,w=30,h=28,dw=256,dh=128},
}
for _,pos in ipairs(moveCorners) do
  moves[#moves+1]={hidden=true,screen=2,x=pos[1],y=pos[2]+8,w=128,h=32,
                   dx=pos[1],dy=pos[3]}
end

function M.layout(game,f,view)
  local flags=f.flags
  local battle=bit.band(flags,C.BLACK_BATTLE)~=0
  local evolving=bit.band(flags,C.BLACK_EVOLUTION)~=0 or f.overlay==195
  if f.overlay==92 and not battle and not evolving then
    if bit.band(flags,C.BLACK_SUMMARY)~=0 then return nil end
    return nicknameVisible(view) and nickname or 1
  end
  if not battle and not evolving then return nil end
  if f.overlay==131 or bit.band(flags,C.BLACK_SUMMARY)~=0 then
    -- The same summary app provides the move-forget picker in battle,
    -- after evolution and in the field. Its detail view exposes the stats.
    return require("src.core.game5.native.SingleField").layout(game,f,view) or 2
  end
  if bit.band(flags,C.BLACK_EVOLUTION_LIST)~=0 then return 2 end
  if evolving then
    if bit.band(flags,C.BLACK_EVOLUTION_MENU)~=0 then return question end
    return 1
  end
  local screen=f.battle_screen
  if screen==197 or screen==198 then return 2 end -- Bag, party and their details
  if screen==4 then return question end
  -- Juniper demonstrates Fight and Pound with a moving hand over the
  -- touch LCD while manual input is locked. Its path crosses the gutters.
  if (screen==1 or screen==2) and f.battle_busy==0x2000 then return 2 end
  if screen<=0 or f.battle_busy~=0 then return 1 end -- effects, text, capture, stats
  if screen==1 then
    local row=f.battle_rule==0 and standard or multi
    if hasPoints(view) then row=f.battle_rule==0 and launcher or multiLauncher end
    return row[cursor(view,commandCorners) or 0]
  end
  if screen==2 and f.battle_rule<2 then return moves end
  -- Target selection, rotation and triple battles have additional
  -- touch regions around the grid. Keep the entire native touch screen.
  return 2
end

return M
