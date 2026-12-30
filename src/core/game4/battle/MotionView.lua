local Art=require("src.core.game4.UiArt")
local Animation=require("src.core.game4.battle.Animation")
local Portrait=require("src.core.game4.battle.Portrait")
local Particles=require("src.core.game4.battle.Particles")
local Ball=require("src.core.game4.battle.Ball")
local Shiny=require("src.core.game4.battle.Shiny")
local Show=require("src.core.game4.battle.anim.Show")
local MovePictures=require("src.core.game4.battle.anim.Draw")
local BallCapsules=require("src.core.game4.BallCapsules")
local V={}
local min,max,floor=math.min,math.max,math.floor
local sin,pi=math.sin,math.pi
local function pixel(n) return floor(n+.5) end

-- The enemy terrain moves in from the left at eight pixels per tick.
function V.slide(b)
  local a=b.anim
  return a and a.kind=="entrance" and max(0,272-max(0,floor(a.frame-a.slideAt+1e-6))*8) or 0
end

-- Task_BattleHpBarBob starts at zero degrees, the corresponding picture
-- starts at 180. Both truncate the offset toward zero at 30 Hz.
function V.bob(b)
  if b.phase~="choose" or not b.chooseStart then return 0 end
  -- The command controller starts both tasks two updates after
  -- printing the prompt. The first nonzero offset appears on tick five.
  local angle=max(0,floor((b.time-b.chooseStart)*30+1e-6)-2)%18
  local offset=sin(angle*pi/9)*1.5
  return offset<0 and math.ceil(offset) or floor(offset)
end

-- What follows a move's own pictures: the flicker of a hit and a faint.
local function movePose(a,mon,p)
  local t=floor(a.frame+1e-6)
  if t<0 then return end
  for _,at in ipairs(mon==a.target and a.flickers or {}) do
    if t>=at and t<at+16 and floor((t-at)/3)%2==0 then p.scale=0 end
  end
  local bar=a.bars[mon]
  if not bar then return end
  if bar.faint and t>=bar.faint+2 then
    local drop=max(0,floor(t-bar.sink))*8
    p.y=p.y+min(bar.shadow,floor(t-bar.faint-1)*8)+drop
    if t>=bar.sink then
      p.height=bar.height-drop
      if p.height<=0 then p.scale=0 end
    end
  end
end

-- Out of a Ball in eight steps from the ground up, in the Ball's color,
-- which then fades over 32 ticks (Task_PokemonSendOut).
local function emerge(b,a,mon,back,p,age)
  p.scale=min(8,max(0,age))/8
  if p.scale<1 then
    local lift=back and 0 or Portrait.timing(b.cart,mon.species,false).shadowHeight
    p.y=p.y+floor((40-lift)*(1-p.scale))
  end
  local fade=age<8 and 16 or 16-floor((age-8)/2)
  if fade>0 then p.fade,p.color=fade,Ball.color(a.ball>=492 and a.ball-475 or a.ball) end
  p.noShadow=age<=8
end

function V.pose(b,mon)
  local a=b.anim
  local back=b.isAlly and b:isAlly(mon) or mon==b.ally
  local p={x=0,y=0,rotation=0,sx=1,sy=1,scale=1,frame=1}
  if Animation.fallen(b,mon) then return end
  if not a then
    if back and (not b.double or mon==b.ally) then p.y=-V.bob(b) end
    return p
  end
  local t=a.frame
  if a.mon==mon and a.entry and t>=a.entry and Animation.enabled(b) then
    local cel=Portrait.pose(b.cart,mon.species,back,(t-a.entry)/30)
    for k,v in pairs(cel) do p[k]=v end
  end
  if a.kind=="entrance" then
    p.x=p.x+(back and 1 or -1)*V.slide(b)
    if a.entry and t<a.entry then p.fade,p.color=min(8,math.ceil(a.entry-t)),0 end
  elseif a.ticks and a.mon==mon then
    p.x=p.x+Animation.slideX(a,t)-(b.allyX or 64)
  elseif a.kind=="send" and a.mon==mon then
    if t<a.open then return end
    emerge(b,a,mon,back,p,floor(t-a.open+1e-6))
  elseif a.kind=="recall" and a.mon==mon then
    if not a.ball then return end
    -- Task_RecallPokemon: 16 ticks into the Ball's color, then eight to shrink.
    local age=floor(t+1e-6)
    p.scale=min(8,max(0,25-age))/8
    p.y=p.y+floor(40*(1-p.scale))
    p.fade,p.color=min(16,max(0,age)),Ball.color(a.ball>=492 and a.ball-475 or a.ball)
  elseif a.kind=="capture" and not back then
    if t>=a.result and a.shakes~=4 then
      emerge(b,a,mon,back,p,floor(t-a.result+1e-6))
    elseif t>=a.absorb then
      -- Task_PokemonEnterBall
      local age=floor(t-a.absorb+1e-6)
      p.scale=max(0,1-age/8)
      p.y=p.y-age
      p.fade,p.color=min(16,age),Ball.color(a.ball>=492 and a.ball-475 or a.ball)
    end
  elseif a.kind=="move" then movePose(a,mon,p) end
  if p.scale>0 then return p end
end

function V.battler(g,b,mon)
  -- In the air, under the ground, in the water or gone. An action may change it.
  if Animation.hidden(b,mon) or b.called and b.called[mon] then return end
  local p=V.pose(b,mon)
  if not p then return end
  local back=b.isAlly and b:isAlly(mon) or mon==b.ally
  local center,body=Animation.center(b,mon),Animation.body(b,mon)
  if Animation.doll(b,mon) then
    local base=center.y-Animation.lift(b,mon,back)
      +(back and 0 or Portrait.timing(b.cart,body.species,false).shadowHeight)
    return g.draw(Portrait.doll(b.cart,back),pixel(center.x+p.x),pixel(base+Portrait.dollLift(b.cart,back)+p.y),0,p.scale,p.scale,40,40)
  end
  if not back and not p.height and not p.noShadow then
    local info=Portrait.timing(b.cart,body.species,false)
    local shadow=Portrait.shadow(b.cart,info.shadowSize,p.fade,p.color)
    if shadow then
      g.draw(shadow,pixel(center.x+info.shadowXOffset+(p.shadowX or p.x)),86,0,p.scale,p.scale,32,8)
    end
  end
  local look,grain=Animation.look(b,mon)
  p.mosaic=grain
  local image=Portrait.get(b.cart,look,back,p,body.female,Shiny.of(b.player,mon),"battle",mon)
  if p.height then
    -- Crop the bottom of the 80x80 picture as it sinks, without scaling.
    b.sinkQuad=b.sinkQuad or g.newQuad(0,0,80,80,80,80)
    b.sinkQuad:setViewport(0,0,80,p.height)
    return g.draw(image,b.sinkQuad,center.x-40,center.y+p.y-40)
  end
  g.draw(image,pixel(center.x+p.x),pixel(center.y+p.y),p.rotation,p.sx*p.scale,p.sy*p.scale,40,40)
end

-- PaletteData_BlendPalette on the Ball's 16 colors.
local function faded(data,fade,color)
  local out={data:sub(1,40)}
  for i=0,15 do
    local lo,hi=data:byte(41+2*i,42+2*i)
    local value,result=lo+256*hi,0
    for shift=0,2 do
      local unit=32^shift
      local from,to=floor(value/unit)%32,floor(color/unit)%32
      result=result+(from+floor((to-from)*fade/16))*unit
    end
    out[#out+1]=string.char(result%256,floor(result/256))
  end
  return table.concat(out)..data:sub(73)
end

local function drawBall(g,b,ui,id,p)
  local index=id>=492 and id-476 or id-1
  if index<0 or index>23 then index=3 end
  local open=p.cell==9
  local key=index.."/"..p.cell.."/"..p.fade.."/"..(p.fade>0 and p.color or 0)
  ui.balls=ui.balls or {}
  if not ui.balls[key] then
    local colors=Art.member(b.cart,"a/0/0/8",83+index)
    if p.fade>0 then colors=faded(colors,p.fade,p.color) end
    local size=open and 4 or 2
    ui.balls[key]=Art.tiles(b.cart,"a/0/0/8",261+index*3,colors,size,size,{first=4*p.cell})
  end
  local half=open and 16 or 8
  g.draw(ui.balls[key],pixel(p.x),pixel(p.y),p.rotation,1,1,half,half)
end

-- The Ball of the opening throw is behind the trainer and the Pokémon.
-- Later ones are in front.
function V.ball(g,b,ui,behind)
  local a=b.anim
  local id,p
  if a and a.kind=="capture" and not b.caughtBall then
    id,p=a.ball,Ball.catch(a,a.frame)
  elseif a and a.kind=="send" and a.ball then
    if (a.behind or false)~=(behind or false) then return end
    id,p=a.ball,Ball.send(a,b.isAlly and b:isAlly(a.mon) or a.mon==b.ally,a.frame)
    behind=false
  elseif a and a.kind=="recall" and a.ball then
    id,p=a.ball,Ball.recall(a,a.frame)
  elseif b.caughtBall or not a and b.ball then
    id,p=b.caughtBall or b.ball.id,{x=Ball.rest.x,y=Ball.rest.y,cell=0,rotation=0,fade=b.caughtBall and 10 or 0,color=0}
  end
  if p and not behind then drawBall(g,b,ui,id,p) end
end

function V.effects(g,b)
  local a=b.anim
  if not a then return end
  Particles.draw(g,a)
  BallCapsules.draw(g,a)
  local frame=a.sparkle and Show.frame(a.sparkle,a.frame)
  if frame then MovePictures.sparkle(g,a.sparkle,frame) end
end

return V
