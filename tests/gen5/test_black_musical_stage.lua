-- The moving stage of the Black Musicals: choreography, camera, curtain
-- and worn Props. The first part is synthetic. The rest reads BLACK_ROM.
love = require("tests.love_stub")
local T = require("tests.harness").suite("Black Musical stage")
local Stage = require("src.core.game5.activities.MusicalStage")
local Timeline = require("src.core.game5.activities.MusicalTimeline")

local actors = {[0]={base=80},{base=50},{base=10},{base=0}}
local function build(moves, player, traits)
  for _, move in ipairs(moves) do move.mask, move.stream = move.mask or 0, move.stream or 0 end
  return Stage.new({moves=moves}, function() error("no scene expected") end, actors, player or 0, traits)
end
local function run(stage, ticks, appeal)
  for _=1,ticks do stage:step(appeal) end
end

do
  -- Each roll of one brings the next blink a tick closer.
  local stage = Stage.new({moves={{tick=30,name="freeze",mask=2,stream=0,1}}}, nil, actors, 0, nil,
    function(_, high) return high end)
  T.eq(stage.actors[0].blink, 74, "first blink is at most 75 ticks in")
  run(stage, 46)
  T.check(not stage.actors[0].shut, "eyes open")
  run(stage, 1)
  T.check(stage.actors[0].shut and stage.actors[1].shut == false, "eyes close unless frozen")
  run(stage, 4)
  T.check(stage.actors[0].shut, "for five counts")
  run(stage, 2)
  T.check(not stage.actors[0].shut and stage.actors[0].blink < 45, "and open for the next wait")

  local View = require("src.core.game5.activities.MusicalView")
  T.check(View.shade({lead=View.lead}) == 1 and View.shade({lead=View.lead-3}) == 0.5
    and View.shade({lead=0}) == 0, "fade in before the show")
  T.check(View.shade({fade=7}) == 0 and View.shade({fade=1}) == 1, "fade out after it")
end

do
  local stage = build({
    {tick=0,name="place",mask=1,-1,0,2297856,634880,327680},
    {tick=1,name="move",mask=1,-1,8,32768,0,0},
  })
  run(stage,1)
  local a = stage.actors[0]
  T.check(a.x==561 and a.y==155 and a.z==80, "place uses 20.12 pixels")
  run(stage,5)
  T.eq(a.x, 565, "a walk covers half the way in half the time")
  run(stage,4)
  T.eq(a.x, 569, "a walk ends exactly on its target")
end

do
  local stage = build({
    {tick=0,name="jump",mask=3,-1,10,2,81920},
    {tick=0,name="rotate",mask=3,-1,10,0,180},
    {tick=0,name="flip",mask=3,-1,1},
  }, 0, {[1]={grounded=true,oneWay=true}})
  run(stage,6)
  T.check(math.abs(stage.actors[0].rise-20)<1e-6, "a hop peaks halfway through its beat")
  T.eq(stage.actors[0].angle, 90, "a turn passes a quarter in half the time")
  run(stage,20)
  T.eq(stage.actors[0].rise, 0, "a hop lands")
  T.eq(stage.actors[0].angle, 180, "a turn holds its last angle")
  T.check(stage.actors[1].rise==0 and stage.actors[1].angle==0, "a grounded species stays put")
  T.check(stage.actors[0].flip and not stage.actors[1].flip, "a one-way sprite is not mirrored")
end

do
  local stage = build({
    {tick=0,name="place",mask=1,-1,0,100*4096,155*4096,0},
    {tick=0,name="place",mask=2,-1,0,200*4096,155*4096,0},
    {tick=0,name="place",mask=4,-1,0,300*4096,155*4096,0},
    {tick=0,name="place",mask=8,-1,0,400*4096,155*4096,0},
    {tick=1,name="gather",10},
  }, 1)
  run(stage,12)
  T.check(stage.actors[0].x==136 and stage.actors[1].x==200 and stage.actors[2].x==264
    and stage.actors[3].x==328, "the cast gathers 64 pixels apart around the player")
end

do
  local stage = build({
    {tick=0,name="place",mask=1,-1,0,400*4096,155*4096,0},
    {tick=0,name="place",mask=2,-1,0,60*4096,155*4096,4096},
    {tick=0,name="curtain",op=4},
    {tick=130,name="light",0},
    {tick=130,name="aim",mask=2,0,0,0,0,-40*4096},
    {tick=200,name="curtain",op=5},
  })
  run(stage,2)
  T.eq(stage.curtain, 2, "the curtain rises two pixels a tick")
  run(stage,111)
  T.eq(stage.curtain, 224, "the curtain stops above the stage")
  T.eq(stage.scroll, 256, "the camera stops at the right edge")
  run(stage,19)
  local spots = stage:spots()
  T.check(#spots==1 and spots[1][2]==115, "one light follows its performer")
  run(stage,100)
  T.eq(stage.scroll, 0, "a single light leads the camera")
  T.check(stage.curtain<224, "the curtain falls again")
  run(stage,80,0)
  spots = stage:spots()
  T.check(stage.focused==0 and stage.scroll==256 and #spots==1
    and spots[1][1]==144 and spots[1][2]==123, "an Appeal takes the light and the camera")
  local cast = stage:cast()
  T.check(cast[1]==0 and cast[2]==1, "performers draw back to front")
end

do
  local stage = build({
    {tick=0,name="freeze",mask=2},{tick=30,name="resume",mask=2},{tick=5,name="sparkle",mask=1},
  })
  run(stage,20)
  T.check(stage.actors[1].clock<0.02 and stage.actors[0].clock>0.3, "a frozen performer stops moving")
  T.check(#stage.bursts==3 and stage.bursts[1].y==stage.actors[0].y-32, "a sparkle bursts above its performer")
  run(stage,20)
  T.check(stage.actors[1].clock>0.1, "a frozen performer starts again")
end

do
  local stage = build({})
  for slot, kind in ipairs({0,2,3,4}) do stage:use(0,slot,{id=slot,kind=kind}) end
  local moves = stage.actors[0].moves
  run(stage,60)
  T.check(math.abs(moves[1].angle%(2*math.pi)-1.5*math.pi)<1e-6, "a spun Prop turns once every 16 ticks")
  T.check(moves[2].y==-45, "a floating Prop rises steadily")
  T.check(moves[3].x<-41 and moves[3].sx>1.7 and moves[3].fall>-1, "a thrown Prop grows and slows down")
  T.check(moves[4].x==0 and moves[4].sx<1, "a pulsing Prop stays in place")
  run(stage,120)
  T.check(moves[1] and not moves[2] and not moves[3] and not moves[4], "effects last 180 ticks, a spin 192")
end

local rom = os.getenv("BLACK_ROM")
if rom and rom~="" then
  local file = assert(io.open(rom,"rb"))
  local cart = require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()
  local function member(i) return cart:member(Stage.archive,i) end
  local counts = {293,237,246,255}
  for show=1,4 do
    local timeline = assert(Timeline.decode(cart:member("a/1/1/"..show,2)))
    T.eq(#timeline.moves, counts[show], "stage commands of show "..show)
    local solos, finales = {}, 0
    for _, move in ipairs(timeline.moves) do
      if move.name=="solo" then solos[move[1]]=(solos[move[1]] or 0)+1
      elseif move.name=="finale" then finales=finales+1 end
    end
    T.check(solos[0]==2 and solos[1]==2 and solos[2]==2 and solos[3]==2 and finales==5,
      "every performer gets two solos in show "..show)
    local stage = Stage.new(timeline,member,actors,2)
    local top, low, upsideDown = 0, 512, false
    local inside = true
    for tick=0,timeline.endTick do
      stage:step()
      top, low = math.max(top,stage.scroll), math.min(low,stage.scroll)
      if stage.actors[2].angle==180 then upsideDown=true end
      inside = inside and stage.scroll>=0 and stage.scroll<=256
      if tick==60 then T.eq(stage.curtain,0,"the curtain waits in show "..show) end
      if tick==300 then T.eq(stage.curtain,224,"the curtain is open in show "..show) end
    end
    T.check(inside and top>low, "the camera pans within show "..show)
    T.check(stage.curtain<224, "the curtain closes show "..show)
  end
  for i=55,65 do
    for variant=0,2 do
      if not Timeline.scene(member(i),variant,1) then T.check(false,"solo "..i.."/"..variant) end
    end
  end

  local Body = require("src.core.game5.activities.MusicalBody")
  local newData, newImage, released = love.image.newImageData, love.graphics.newImage, 0
  local function releasing(make)
    return function(...)
      local object = make(...)
      object.release = function() released = released+1 end
      return object
    end
  end
  love.image.newImageData, love.graphics.newImage = releasing(newData), releasing(newImage)
  local body = Body.new(cart)
  local marks = body:markers(499,0,false)
  T.check(marks[4].x==0 and marks[4].y==0 and marks[5].y==-24, "Pignite turns around its middle")
  T.check(marks[14] and marks[15] and marks[14].x<0 and marks[15].x>0, "Pignite holds a Prop on each side")
  marks = body:markers(499,0,true)
  T.check(marks[4] and marks[5] and not marks[14], "Props are hidden behind the back")
  local drawn, images = {}, {}
  local draw = love.graphics.draw
  love.graphics.draw = function(image,...) images[#images+1]=image drawn[#drawn+1]={...} end
  local mon = {id=499,form=0,shiny=true}
  body:draw(mon,0,false,0,false,{[7]={id=28},[2]={id=8}})
  local worn = #drawn
  drawn = {}
  body:draw(mon,0,false,0,false,{[7]={id=28,kind=2,spent=true},[2]={id=8}})
  local left = #drawn
  drawn = {}
  body:draw(mon,0,false,0,false,{[7]={id=63,kind=0,spent=true},[2]={id=8}},{[7]={angle=1,sx=2,sy=1}})
  love.graphics.draw = draw
  T.eq(worn, 3, "the sprite and both Props are drawn")
  T.eq(left, 2, "a used parasol leaves the hand")
  T.check(#drawn==3 and drawn[3][3]>0.9, "a used cane stays and turns in the hand")
  T.check(next(body.art.atlases)~=nil, "the performer keeps its own colors and form")
  released = 0
  body:release()
  love.image.newImageData, love.graphics.newImage = newData, newImage
  T.check(released>=3, "images are freed")
  T.check(next(body.props)==nil and next(body.art.atlases)==nil, "Props and sprites are released")
end
T.finish()
