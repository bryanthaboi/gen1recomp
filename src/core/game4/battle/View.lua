local Art = require("src.core.game4.UiArt")
local Widgets = require("src.core.game4.battle.Widgets")
local Targets = require("src.core.game4.battle.Targets")
local Portrait = require("src.core.game4.battle.Portrait")
local Shiny = require("src.core.game4.battle.Shiny")
local Trainer = require("src.core.game4.battle.Trainer")
local Gauge = require("src.core.game4.battle.Gauge")
local Roster = require("src.core.game4.battle.Roster")
local Animation = require("src.core.game4.battle.Animation")
local Motion = require("src.core.game4.battle.MotionView")
local Opening = require("src.core.game4.battle.Opening")
local Printer = require("src.core.game4.battle.Printer")
local Maps = require("src.core.game4.Maps")
local MovePictures = require("src.core.game4.battle.anim.Draw")
local DSHooks = require("src.mods.DSHooks")
local View = {}
local floor = math.floor
local bg, obj = "a/0/0/7", "a/0/0/8"

-- Native touch rectangles, in left-to-right navigation order. The Fight
-- button deliberately has a larger hit area than its visible outline.
local command = {{0,24,256,120},{0,144,80,48},{88,152,80,40},{176,144,80,48}}
local moves = {{0,24,128,56},{128,24,128,56},{0,88,128,56},{128,88,128,56},{8,152,240,40}}
local twoOptions = {{8,40,240,56},{8,112,240,56}}
function View.hit(menu, x, y)
  local rects = menu == "options" and twoOptions or menu == "command" and command
    or moves
  return Widgets.hit(rects, x, y)
end

-- Platform char/palette indices from src/battle/battle_terrain.c.
local terrainRes = {
  [0]={135,136,7},   -- TERRAIN_PLAIN
  [1]={145,146,22},  -- TERRAIN_SAND
  [2]={127,130,1},   -- TERRAIN_GRASS
  [3]={151,152,31},  -- TERRAIN_PUDDLE
  [4]={139,140,13},  -- TERRAIN_MOUNTAIN
  [5]={149,150,28},  -- TERRAIN_CAVE
  [6]={141,142,16},  -- TERRAIN_SNOW
  [7]={133,134,4},   -- TERRAIN_WATER
  [8]={137,138,10},  -- TERRAIN_ICE
  [9]={143,144,19},  -- TERRAIN_BUILDING
  [12]={153,154,34}, -- TERRAIN_WILL
  [13]={155,156,37}, -- TERRAIN_KOGA
  [14]={157,158,40}, -- TERRAIN_BRUNO
  [15]={159,160,43}, -- TERRAIN_KAREN
  [16]={161,162,46}, -- TERRAIN_LANCE
  [17]={163,164,49}, -- TERRAIN_DISTORTION_WORLD
  [18]={165,166,52}, -- TERRAIN_BATTLE_TOWER
  [19]={167,168,55}, -- TERRAIN_BATTLE_FACTORY
  [20]={169,170,58}, -- TERRAIN_BATTLE_ARCADE
  [21]={171,172,61}, -- TERRAIN_BATTLE_CASTLE
  [22]={173,174,64}, -- TERRAIN_BATTLE_HALL
}
-- sBattleBgTerrains (src/battle/battle_setup.c): the ground of each backdrop.
local bgTerrain = {[0]=0,7,9,2,4,6,9,9,9,5,5,5}
for i=12,22 do bgTerrain[i]=i end
-- gBattleBgFillColors (asm/battle_main_data.s).
local outdoorFill = {0x7b51, 0x023e, 0x5e00}
local snowFill = {0x7f5f, 0x5b5f, 0x5ad8}

-- What loadField reads for a battle: scene screen and palette, platform row,
-- platform palette and the colour behind the scene (0-5 vary by time of day).
function View.scenery(background,terrain,tile,hour)
  -- A terrain of 0 on a backdrop with its own floor comes from a battle that
  -- does not know it.
  if terrain==nil or terrain==0 and background>=12 then
    terrain=tile==8 and 5 or (tile==2 or tile==3) and 2 or bgTerrain[background] or 0
  end
  local res=terrainRes[terrain] or terrainRes[0]
  local zone=background>=6 and 0 or (hour>=20 or hour<4) and 2 or hour>=17 and 1 or 0
  local fill=background==3 and 0x16ab or background==5 and snowFill[zone+1]
    or (background>=9 and background<=11) and 0x1ca5
    or background>=6 and 0x7fff or outdoorFill[zone+1]
  return {screen=3+background,palette=176+background*3+zone,near=res[1],far=res[2],platform=res[3]+zone,fill=fill,terrain=terrain}
end

local function backdropOf(battle)
  if battle.backdrop ~= nil then return battle.backdrop end
  local row = Maps[battle.player.map]
  return row and row.backdrop or 0
end

local function loadField(battle)
  local cart=battle.cart
  local background=backdropOf(battle)
  local row=View.scenery(background,battle.terrain,battle.tile,os.date("*t").hour)
  local near,far,pal,fill=row.near,row.far,row.platform,row.fill
  local scene = Widgets.map(cart,bg,2):render(row.screen,row.palette,true)
  local field = {scene=scene, row=row, fill={fill%32/31,floor(fill/32)%32/31,floor(fill/1024)%32/31},
    near={}, far={}, ally={}, foe={}, allyD={{},{}}, foeD={{},{}}}
  for i=1,3 do
    field.near[i] = Art.tiles(cart,obj,near,pal,8,4,{first=i*32})
  end
  for i=1,2 do
    local offset = {first=(i-1)*64}
    field.far[i] = Art.tiles(cart,obj,far,pal,8,8,offset)
    field.ally[i] = Art.tiles(cart,obj,191,71,8,8,offset)
    field.foe[i] = Art.tiles(cart,obj,188,71,8,8,offset)
    if battle.double then
      field.foeD[1][i] = Art.tiles(cart,obj,194,71,8,8,offset)
      field.foeD[2][i] = Art.tiles(cart,obj,197,71,8,8,offset)
      field.allyD[1][i] = Art.tiles(cart,obj,200,71,8,8,offset)
      field.allyD[2][i] = Art.tiles(cart,obj,203,71,8,8,offset)
    end
  end
  return field
end

-- With numbers there are five pieces of the box's own in place of the bar.
local function numbers(ui,mon,hp,x,y)
  local g=love.graphics
  ui:hpPiece(70,x+56,y)
  g.setColor(ui.hp[15])
  g.rectangle("fill",x+64,y,64,8)
  g.setColor(1,1,1)
  ui:number(hp,x+88,y,true)
  ui:hpPiece(69,x+88,y)
  ui:number(mon.maxHp,x+96,y)
  ui:hpPiece(71,x+120,y)
end

local function health(b,ui,mon,box,x,y,showExp,leftPad)
  local experience
  if showExp and mon==b.ally then mon,experience=Animation.expStatus(b) end
  local hp,fill=Animation.hp(b,mon)
  local g = love.graphics
  g.draw(box[1],x,y)
  g.draw(box[2],x+64,y)
  local left = x+(leftPad or (experience and 24 or 8))
  ui.normal:draw(ui:species(mon),left,y+16,{color=ui.hp[14],shadow=ui.hp[2]})
  ui:level(mon,left+64,y+20,b:isAlly(mon) and "battle.player" or "battle.enemy")
  if b.showNumbers and b.double and b:isAlly(mon) then numbers(ui,mon,hp,x,y+32)
  else ui:hpBar(left+48,y+34,mon,fill or hp) end
  local status=Animation.status(b,mon)
  -- The icon is what it was until the message is out, even for one with no HP.
  if status then ui:status({status=status,hp=1},left+8,y+32) end
  -- A wild Pokémon of a kind that was caught before has a Ball beside it.
  if b.familiar and mon==b.foe and DSHooks.markerVisible(b) then ui:hpPiece(59,left,y+32) end
  if experience then
    ui:number(hp,x+88,y+40,true)
    ui:number(mon.maxHp,x+96,y+40)
    if mon.level < 100 then
      local base = mon.growth.u32(4*mon.level)
      ui:expBar(x+24,y+51,96,experience-base,mon.growth.u32(4*(mon.level+1))-base)
    end
  end
end

-- A lost battle turns white in 16 steps, first behind the message and then all
-- of it (Task_OpponentScreenFade).
local function whiten(g,battle,since)
  if not since then return end
  g.setColor(1,1,1,math.min(16,floor((battle.time-since)*30+1e-6))/16)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
end

-- DrawFrameAndWindow2 covers the terrain at the bottom of the viewport.
-- The command prompt's YESNO 0 control loads the first 24x32 graphic
-- with RenderScreenFocusIndicatorTile, in the last three text columns.
local function fieldMessage(g,battle,ui,text,focus)
  ui.corner=ui.corner or {battle.hud:corner()}
  g.setColor(ui.corner)
  g.rectangle("fill",0,144,256,48)
  battle.hud:message(text)
  if focus then
    ui.focus=ui.focus or Art.tiles(battle.cart,"a/0/1/6",6,8,3,4)
    g.draw(ui.focus,208,152)
  end
end

local function shade(g,color,opacity,y,height)
  if opacity<=0 then return end
  g.setColor(color,color,color,math.min(1,opacity))
  g.rectangle("fill",0,y or 0,256,height or 192)
  g.setColor(1,1,1)
end

-- Task_PlayEncounterAnimation fades just the palettes behind the
-- orthographic particles. The text window has a separate black fade.
local function entrance(g,battle,ui,t)
  if t<31 then return shade(g,0,1) end
  if t<65 then
    g.setColor(ui.field.fill)
    g.rectangle("fill",0,0,256,192)
    g.setColor(1,1,1)
    if t<39 then
      local height=3+(t-31)*6
      shade(g,0,1,192-height,height)
      return
    end
  end
  shade(g,1,math.min((t-47)/8,(72-t)/8),0,144)
  Motion.effects(g,battle)
  if t>=87 then fieldMessage(g,battle,ui,"") end
  shade(g,0,(94-t)/8,144,48)
end

-- One Pokémon, or each of those coming out together, on its own timeline.
local function battler(g,battle,mon)
  local part=mon and Opening.part(battle,mon)
  if part then Opening.with(battle,part,function() Motion.battler(g,battle,mon) end)
  elseif mon then Motion.battler(g,battle,mon) end
end
local function effects(g,battle)
  if not battle.anim or not battle.anim.parts then return Motion.effects(g,battle) end
  for _,part in ipairs(battle.anim.parts) do Opening.with(battle,part,function() Motion.effects(g,battle) end) end
end
local function balls(g,battle,ui,behind)
  if not battle.anim or not battle.anim.parts then return Motion.ball(g,battle,ui,behind) end
  for _,part in ipairs(battle.anim.parts) do
    Opening.with(battle,part,function()
      -- Still in the trainer's hand.
      local held=part.handX and part.frame<part.thrown
      g.push()
      if held then g.translate(part.handX,part.handY) end
      Motion.ball(g,battle,ui,behind)
      g.pop()
    end)
  end
end

-- The opposing trainers. moved is how far they have left or still have to
-- come.
local function trainers(battle,moved)
  local one,two=battle.trainer,battle.trainer.partnerTrainer
  if not two then return Trainer.draw(battle.cart,one,152+moved,10,battle.time) end
  for slot=2,1,-1 do
    local x,y=Opening.place(2,slot)
    Trainer.draw(battle.cart,slot==2 and two or one,x-40+moved,y-40,battle.time)
  end
end

-- The player seen from behind, and the partner. throw is the time since they
-- let their first Pokémon out.
local function backs(g,battle,pose,throw,slide,following)
  if not battle.partner then
    if throw<.7 then Trainer.back(battle.cart,pose,throw,slide,following) end
    return
  end
  battle.partnerPose=battle.partnerPose or {class=Opening.back(battle.partner.class)}
  battle.partnerPose.throw=pose.throw
  for slot=1,2 do
    local x,y=Opening.place(1,slot)
    if x-150*throw>-40 then
      g.push()
      g.translate(0,y-112)
      Trainer.back(battle.cart,slot==2 and battle.partnerPose or pose,throw,slide+x-64,slot==1 and following)
      g.pop()
    end
  end
end

local function field(g,battle,ui)
  if not ui.field then ui.field = loadField(battle) end
  local data = ui.field
  local show,frame=Animation.show(battle)
  if show then
    ui.pictures=ui.pictures or {}
    MovePictures.frame(g,show,frame,data,ui.pictures)
  else g.draw(data.scene) end
  if battle.nicknaming then
    local mon=battle.foe
    g.draw(Portrait.get(battle.cart,Portrait.of(mon),false,1,mon.female,Shiny.of(battle.player,mon),"battle",mon),88,32)
    fieldMessage(g,battle,ui,Printer.visible(battle),battle.phase=="choose")
    return
  end
  local a=battle.anim
  local slide=Motion.slide(battle)
  local entering=a and a.kind=="entrance"
  local sending=a and a.kind=="send"
  local foeOut=sending and a.mon==battle.foe
  local allyOut=sending and a.mon==battle.ally
  local x=foeOut and math.max(0,math.min(128,floor(a.frame+1e-6)*5)) or 0
  if not show then
    for i=1,2 do g.draw(data.far[i],64+i*64-slide,56) end
    for i=1,3 do g.draw(data.near[i],(i-1)*64+slide,120) end
  end
  balls(g,battle,ui,true)
  if show then -- the sides are in its picture
  elseif battle.trainerPose or (foeOut and a.behind and x<(a.parts and 120 or 104)) then
    trainers(battle,x-slide)
    -- The second of two trainers is still leaving when the Balls open.
    if foeOut and a.parts then for slot=2,1,-1 do battler(g,battle,battle.foes[slot]) end end
  elseif not battle.caughtBall then
    if battle.double then
      for slot=2,1,-1 do battler(g,battle,battle.foes[slot]) end
    else Motion.battler(g,battle,battle.foe) end
  end
  local pose=battle.playerPose
  local throw=pose and pose.throw and math.max(0,battle.time-pose.throw) or 0
  -- In an ordinary double battle the player throws a Ball in any case.
  local following=battle.followerSlot==battle.active and (not battle.double or battle.partner~=nil)
  if not show and (not pose or pose.throw) then
    if battle.double then
      for slot=1,2 do battler(g,battle,battle.allies[slot]) end
    else Motion.battler(g,battle,battle.ally) end
  end
  -- In the Safari Zone the player stays and throws things.
  if battle.safari then battle.safari.back(battle,slide)
  elseif pose then backs(g,battle,pose,throw,slide,following) end
  local visitor=battle.visitor
  if visitor then
    local who=visitor.who==2 and battle.trainer.partnerTrainer or battle.trainer
    Trainer.draw(battle.cart,who,battle:_visitorAt()-40,10,battle.time)
  end
  if entering then entrance(g,battle,ui,floor(a.frame+1e-6))
  else effects(g,battle) end
  balls(g,battle,ui)
  if battle.gauges then Gauge.draw(g,battle,ui) end
  -- The box stays up through a catch, until the picture fades out.
  local boxes=ui.statusShown and not (show and show.hideBoxes)
  local visible=not battle.trainerPose and boxes
  -- Task_BattleHpBarSlide starts at +/-160 and travels 24 pixels a
  -- tick. The first step remains entirely outside the viewport.
  local function inset(age) return math.max(0,160-24*floor(age+2+1e-6)) end
  -- While the Bag or the party is open the message window is empty and dark.
  local switching=battle.panel and battle.panel.page~="learn" and battle.panel.page~="forget"
  local bob=switching and 0 or Motion.bob(battle)
  -- Those that come out together have a box each on the way in.
  local function coming(mon)
    local part=Opening.part(battle,mon)
    if part and part.hpAt then return inset(a.frame-part.delay-part.hpAt) end
    return a and a.kind=="send" and a.mon==mon and a.hpAt and inset(a.frame-a.hpAt) or 0
  end
  -- The box of one that is called back slides out once the Ball has it, that
  -- of one that fell with the message.
  local function leaving(mon)
    local fell=battle.fell and battle.fell[mon]
    if fell then return 24*math.max(0,floor((battle.time-fell)*30+1e-6)) end
    local part=Opening.part(battle,mon) or a
    local since=part and part.kind=="recall" and part.mon==mon and part.hpOut
    if battle.called and battle.called[mon] then return 160 end
    return since and 24*math.max(0,floor(a.frame+1e-6)-since) or 0
  end
  local function up(mon)
    return mon and (not Animation.fallen(battle,mon) or battle.fell and battle.fell[mon] and leaving(mon)<160)
  end
  if battle.double then
    if visible then
      local foePos={{0,-16},{-6,13}}
      for s=1,2 do
        local f=battle.foes[s]
        if up(f) then
          health(battle,ui,f,data.foeD[s],foePos[s][1]-coming(f)-leaving(f),foePos[s][2],false,8)
        end
      end
    end
    if boxes and (not pose or pose.throw) then
      local allyPos={{128,71},{134,100}}
      for s=1,2 do
        local al=battle.allies[s]
        if up(al) then
          local activeBob=(battle.commandSlot==s) and bob or 0
          health(battle,ui,al,data.allyD[s],allyPos[s][1]+coming(al)+leaving(al),allyPos[s][2]+activeBob,false,16)
        end
      end
    end
  else
    if visible and up(battle.foe) then
      local dx=(entering or foeOut) and inset(a.frame-a.hpAt) or leaving(battle.foe)
      if dx<120 then health(battle,ui,battle.foe,data.foe,-6-dx,8,false,8) end
    end
    -- HeartGold loads the arrow resources (183–185) but BattleHpBar_LoadResources
    -- only creates the box sprite. StartActiveEffect runs the bob with arrowObj nil.
    if boxes and (not pose or pose.throw) and up(battle.ally) then
      local dx=allyOut and inset(a.frame-a.hpAt) or leaving(battle.ally)
      if dx<120 then health(battle,ui,battle.ally,data.ally,128+dx,84+bob,true,24) end
    end
    if battle.safari and boxes then battle.safari.box(battle,ui) end
  end
  if entering then return end
  if switching then
    -- While the switch panel is active the upper prompt is empty and
    -- dimmed. The frame's transparent corners expose the dark backdrop.
    g.setColor(2/31,2/31,2/31)
    g.rectangle("fill",0,144,256,48)
    local frame=battle.player.settings and battle.player.settings[6] or 0
    ui:partyMessage(nil,frame,27,4,nil,true)
    return
  end
  local text,focus = Printer.visible(battle),false
  if battle.phase == "choose" and not battle.asking then
    if not battle.safari and not battle.trainer and battle.turns == 0 and battle.time < 1.15 then
      text = ui.text:message(197,battle.opening or 965,ui:species(battle.foe),true) or text
    else
      if not battle.safari then text = ui.text:message(197,921,ui:species(battle.ally),true) or text end
      -- PaletteBlink_UpdateColors restores inks 11–14 for 24 ticks
      -- and makes them identical to the window for eight ticks.
      focus=not battle.chooseStart or floor((battle.time-battle.chooseStart)*30+1e-6)%32>=8
    end
  end
  whiten(g,battle,battle.white)
  if ui.bottomShown then fieldMessage(g,battle,ui,text,focus) end
  if battle.levelWindow then battle.levelWindow:draw(battle,ui) end
end

-- Task_AnimateBallGauge: the Ball of a Pokémon that has come at least 87% of
-- the way to its next level rocks twice, waits for 10 to 17 ticks, and again.
local rock={1,3,1,0,-1,-3,-1,0,1,0,-1,0}
local turns={1,2,1,0,-1,-2,-1,0,1,0,-1,0}
local function rocking(battle,ui,i,record)
  ui.rocks=ui.rocks or {}
  local r=ui.rocks[i]
  if not r or r.record~=record or r.exp~=record.experience then
    local share=0
    if (record.level or 100)<100 and record.experience then
      local growth=Roster.mon(battle.cart,record).growth
      local base,goal=growth.u32(4*record.level),growth.u32(4*(record.level+1))
      share=floor(100*(record.experience-base)/(goal-base))
    end
    r={record=record,exp=record.experience,share=share,at=battle.time,wait=10+math.random(0,7)}
    ui.rocks[i]=r
  end
  if r.share<87 or record.hp==0 then return 0,0 end
  local t=floor((battle.time-r.at)*30+1e-6)-r.wait-1
  if t>#rock then r.at,r.wait=battle.time,10+math.random(0,7) end
  return rock[t] or 0,(turns[t] or 0)*math.pi/16
end

local function gauges(g,battle,ui)
  if not ui.gauge then
    ui.gauge,ui.enemyGauge={},{}
    for i=0,3 do
      ui.gauge[i]=Art.tiles(battle.cart,obj,208,72,4,4,{first=i*16})
      ui.enemyGauge[i]=Art.tiles(battle.cart,obj,205,72,2,2,{palette=1,first=i*4})
    end
  end
  local icon={[0]=1,2,3,0}
  local mine={}
  for _,record in ipairs(battle:lineup(1)[1]) do if not record.egg then mine[#mine+1]=record end end
  local theirs=battle.trainer and Gauge.states(battle,2)
  for i=0,battle.contest and 0 or 5 do
    local record,x,angle=mine[i+1],0,0
    if record then x,angle=rocking(battle,ui,i,record) end
    local image=ui.gauge[not record and 0 or record.hp==0 and 3 or record.status and 2 or 1]
    g.draw(image,19*i+12+x,13,angle,1,1,16,16)
    if theirs then g.draw(ui.enemyGauge[icon[theirs[i+1]]],238-12*i,1) end
  end
end

local function replaceBank(data, dest, palette, source)
  local at, from = 40+dest*32,40+source*32
  return data:sub(1,at) .. palette:sub(from+1,from+32) .. data:sub(at+33)
end

local function button(ui,id,x,y,index,value)
  local colors = ui.buttons
  local text=ui.text:message(197,id,value)
  -- BattleInput_CreateTextObject truncates the half-width before subtraction.
  ui.bold:draw(text,x-floor(ui.bold:width(text)/2),y-8,{
    color=colors[32+index],shadow=colors[33+index]})
end

-- BattleInput_CreateSwitchOrKeepMenuObjects and the other two-choice
-- menus share a tilemap, text anchors, and inset cursor rectangles.
local function options(g,battle,ui)
  if not ui.options then ui.options=Art.screen(battle.cart,bg,28,39,ui.palette) end
  g.draw(ui.options)
  local o=battle.options
  button(ui,o.first,128,67,1,o.value)
  button(ui,o.first+1,128,139,10,o.value)
  local r=twoOptions[battle.cursor]
  ui:cursor({r[1]+8,r[2]+8,r[3]-16,r[4]-16},battle.time)
end

local function commands(g,battle,ui)
  if not ui.commands then
    ui.commands=Art.screen(battle.cart,bg,28,36,ui.palette)
    ui.slots=Art.screen(battle.cart,bg,28,41,ui.palette)
  end
  -- G2S_SetBlendAlpha(BG1, ..., 8, 12). The first pass leaves 12/16
  -- of BG2 visible, the additive pass supplies the other 4/16 of BG1.
  local safari=battle.safari
  if not safari then
    g.push("all")
    g.setColor(1,1,1,.25)
    g.draw(ui.slots)
    g.setBlendMode("add")
    g.draw(ui.slots)
    g.pop()
  end
  g.draw(ui.commands)
  if safari then
    for _,b in ipairs(safari.buttons) do button(ui,b[1],b[2],b[3],b[4]) end
    if not battle.touch then ui:cursor(command[battle.cursor],battle.time,true) end
    return
  end
  button(ui,924,128,83,1)
  button(ui,battle.contest and 1270 or 925,40,169,4)
  button(ui,926,216,168,7)
  local runId = (battle.double and battle.commandSlot == 2 and battle.allies[1] and battle.allies[1].hp > 0)
    and 929 or 927
  button(ui,runId,128,176,10)
  ui:icon(battle.ally,96-floor(ui.bold:width(ui.text:message(197,924))/2),59,battle.time)
  if battle.contest then battle.contest.draw(battle,ui) end
  if battle.menu=="command" and not battle.touch then
    ui:cursor(command[battle.cursor],battle.time,true)
  end
end

-- LoadMoveTypePalette colors the bevel in inks 2–8, and the same
-- outline and PP panel in every occupied slot (overlay_06.h).
local bevel = {
  [0]={0x6ad7,0x6675,0x6233,0x518f,0x456d,0x394c,0x2d2a},
  {0x3adf,0x2a9f,0x1a5f,0x019c,0x0159,0x0514,0x00cf},
  {0x7eaf,0x7e4a,0x7de6,0x7140,0x5d01,0x48e2,0x34c3},
  {0x7e1a,0x7d7a,0x7cda,0x7016,0x6032,0x4c4f,0x3c8b},
  {0x32de,0x229c,0x123a,0x01d8,0x0195,0x0131,0x04ed},
  {0x4276,0x3635,0x2e14,0x1990,0x154f,0x150c,0x10ca},
  {0x373a,0x26f9,0x12b8,0x0256,0x01f2,0x01af,0x054b},
  {0x50d9,0x48d5,0x3cd2,0x30ee,0x30cd,0x24ab,0x20a9},
  {0x6b9c,0x6339,0x5ad6,0x4e52,0x4210,0x31ad,0x256b},
  {0x5a7a,0x4e17,0x45b5,0x3d72,0x3130,0x28ed,0x20cb},
  {0x3a3f,0x299e,0x18fd,0x087c,0x0c78,0x1493,0x1cae},
  {0x7792,0x730c,0x6a86,0x6200,0x51a0,0x3d20,0x28c1},
  {0x23af,0x1b6c,0x0f09,0x02c6,0x0666,0x09e6,0x0d86},
  {0x37bf,0x2b9f,0x1b3c,0x02fa,0x0297,0x0214,0x05b0},
  {0x7dff,0x719f,0x613e,0x50fd,0x48b9,0x4474,0x3c4f},
  {0x7f94,0x7b51,0x770d,0x72aa,0x6229,0x4da9,0x4588},
  {0x6df2,0x6daf,0x696d,0x652a,0x5ce8,0x50a7,0x4486},
  {0x3dd5,0x35b2,0x316f,0x294c,0x210b,0x1ccb,0x18aa},
}
local function movePalette(data, bank, move)
  local base=40+bank*32
  local function ink(i,color)
    local pos=base+2*i
    data=data:sub(1,pos)..string.char(color%256,floor(color/256))..data:sub(pos+3)
  end
  for i,color in ipairs(bevel[move.type] or bevel[0]) do ink(i+1,color) end
  ink(10,0x18c6)
  ink(13,0x52f9)
  ink(14,0x637c)
  return data
end
local function loadMoves(battle,ui)
  local map = Widgets.map(battle.cart,bg,37)
  local palette = ui.palette
  for i=1,4 do
    local move = battle.moves[i]
    if move then palette=movePalette(palette,7+i,move)
    else
      palette = replaceBank(palette,7+i,ui.palette,14)
      local x,y = moves[i][1]/8,moves[i][2]/8
      map:copy(37,x,y,16,7,x,y,nil,0x22f-3*(i-1))
    end
  end
  return map:render(28,palette)
end

local function moveMenu(g,battle,ui)
  if ui.moves ~= battle.moves then
    ui.moveScreen = loadMoves(battle,ui)
    ui.moves = battle.moves
  end
  g.draw(ui.moveScreen)
  for i,move in ipairs(battle.moves) do
    local x,y = moves[i][1],moves[i][2]+21-(i%2==0 and 1 or 0)-(i>2 and 1 or 0)
    local label=ui:move(move)
    ui.bold:draw(label,x+64-floor(ui.bold:width(label)/2),y-8,{color=ui.buttons[55],shadow=ui.buttons[56]})
    ui:typeIcon(move.type,x+16,y+8)
    if move.key then
      local pp = battle.ally.pp[move.key]
      local ratio = pp/move.maxPP
      local index = pp == 0 and 71 or ratio <= 0.25 and 69 or ratio <= 0.5 and 67 or 65
      local ink = {color=ui.buttons[index],shadow=ui.buttons[index+1]}
      ui:pp(pp,move.maxPP,x+59,y+8,ink)
    end
  end
  if battle.emptyPP then
    battle.hud:message(ui.text:message(197,823))
  elseif battle.blockedNotice then
    battle.hud:message(battle.blockedNotice.text)
  else
    button(ui,929,128,175,10)
    if not battle.touch then ui:cursor(moves[battle.cursor],battle.time,true) end
  end
end

local function lower(g,battle,ui)
  local a=battle.anim
  local t=a and a.kind=="entrance" and floor(a.frame+1e-6)
  if t and t<65 then
    shade(g,math.max(0,math.min(1,(t-47)/16)),1)
    return
  end
  if battle.panel then
    battle.panel:draw()
  else
    if not ui.back then
      local pal=247+backdropOf(battle)
      ui.palette = replaceBank(Art.member(battle.cart,bg,246),0,Art.member(battle.cart,bg,pal),0)
      ui.back = Art.screen(battle.cart,bg,28,43,ui.palette,{opaque=true})
    end
    g.draw(ui.back)
    if t then shade(g,1,(72-t)/8) end
    if battle.phase~="choose" or not ui.bottomShown then return end
    if battle.menu == "options" then options(g,battle,ui)
    elseif battle.menu == "target" then Targets.draw(g,battle,ui,button)
    else
      if battle.menu == "moves" then moveMenu(g,battle,ui) else commands(g,battle,ui) end
      if not battle.safari then gauges(g,battle,ui) end
    end
  end
end

function View.draw(battle)
  local g = love.graphics
  g.push("all")
  g.scale(2)
  g.setColor(1,1,1)
  if not battle.ui then battle.ui = Widgets.new(battle.cart) end
  local ui = battle.ui
  if not battle.hud then battle.hud = require("src.core.game4.Hud").new(battle.cart,ui.normal) end
  ui.statusShown,ui.bottomShown=DSHooks.statusVisible(battle),DSHooks.bottomVisible(battle)
  local game=battle.game
  if game and game.dualScreen then
    field(g,battle,ui)
    whiten(g,battle,battle.whiteAll)
    game:screen(2)
    g.setColor(1,1,1)
    lower(g,battle,ui)
    whiten(g,battle,battle.whiteAll)
    game:screen(1)
  elseif not battle.panel and (battle.phase ~= "choose" or battle.menu == "field" or not ui.bottomShown) then
    field(g,battle,ui)
    whiten(g,battle,battle.whiteAll)
  else lower(g,battle,ui) end
  DSHooks.overlay(battle)
  g.pop()
end

return View
