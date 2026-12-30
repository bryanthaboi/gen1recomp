-- A battle in the Safari Zone. No Pokémon is sent out: the player stays and
-- throws a Safari Ball, bait or mud, and the wild one watches or runs away.
-- battle.safari is what View.lua asks for: the player, their box and buttons.
local Species = require("src.core.game4.Species")
local Records = require("src.core.game4.Records")
local Animation = require("src.core.game4.battle.Animation")
local Art = require("src.core.game4.UiArt")
local Battle = require("src.core.game4.battle.Battle")
local Binary = require("src.import.gen5.Binary")
local Clips = require("src.import.gen5.Animation")
local Capture = require("src.core.game4.battle.Capture")
local BugContest = require("src.core.game4.field.BugContest")
local Phone = require("src.core.game4.field.Phone")
local Roster = require("src.core.game4.battle.Roster")
local Rules = require("src.core.game4.battle.Rules")
local MovePictures = require("src.core.game4.battle.anim.Show")
local DSHooks = require("src.mods.DSHooks")
local Show = require("src.core.game4.field.Show")
local Sound = require("src.core.game4.field.Sound")
local Theme = require("src.core.game4.battle.Theme")
local Trainer = require("src.core.game4.battle.Trainer")
local Zone = require("src.core.game4.safari.Zone")
local Safari = {}
local floor, min, max = math.floor, math.min, math.max
local obj = "a/0/0/8"
local happy, eating, angry = 27, 28, 29 -- members of a/0/6/1

-- ------- the throw

-- The hand of the trainer on their own ticks (gBallThrowOffsets), who lets go
-- at the end. The first place is below the screen.
local letGo = 16
local function hand(tick)
  if tick < 4 then return end
  if tick < 12 then return 30, 116 end
  if tick < letGo-1 then return 36, 101 end
  return 114, 100
end

-- BallThrow_InitThrowTarget: where each lands, how high and how long it flies,
-- its pictures and the sound it makes there.
local things = {
  bait={x=192, y=64, height=16, ticks=12, char=0x150, pal=0x6C, anim=0x14E, sound=2024}, -- SEQ_SE_DP_W202B
  mud={x=172, y=86, height=32, ticks=16, char=0x153, pal=0x6D, anim=0x151},
}

-- battle.anim with nothing in it but what is passed on.
local function clip(length, fields)
  fields.kind, fields.length, fields.frame = fields.kind or "safari", length, 0
  fields.clouds, fields.sounds = fields.clouds or {}, fields.sounds or {}
  return fields
end

-- Plays it behind the message that is on screen, and goes on.
local function play(battle, anim, after)
  battle.phase, battle.resume, battle.timer = "action", after, 0
  if battle.animated then battle.anim = anim end
end

local function throwThing(battle, name, after)
  local thing = things[name]
  local land = letGo+thing.ticks
  local sounds = {{at=letGo-1, id=1802}} -- SEQ_SE_DP_THROW
  if thing.sound then sounds[2] = {at=land, id=thing.sound} end
  play(battle, clip(land+18, {trainer=0, thing=thing, land=land, sounds=sounds, turn=floor(battle.time*60)%8}), after)
end

-- What the wild Pokémon makes of it. The pictures of an effect show both
-- sides, and nobody stands on this one.
local function effect(battle, number, after)
  local ally = battle.ally
  local volatile, show = ally.volatile, nil
  if battle.animated and Animation.enabled(battle) then
    ally.volatile = {unseen=true, rolling={away=true}}
    show = MovePictures.new(battle, battle.foe, battle.foe, nil, 0, number)
    ally.volatile = volatile
  end
  if not show then return after() end
  show.at = 0
  local sounds = {}
  for i, s in ipairs(show.sounds) do sounds[i] = {at=s.at-1, id=s.id, kind=s.kind, mon=show.user, pan=s.pan, volume=s.param} end
  play(battle, clip(show.length, {kind="move", mon=battle.foe, bars={}, dolls={}, shows={show}, sounds=sounds}), after)
end

-- ------- a turn

-- Task_SafariSelectCommand, which makes up its mind along with the player.
local function flees(battle)
  local rates, stage = Binary.reader(battle.cart:table("safari.fleeRates")), battle.safari.wary
  local rate = battle.cart:member("a/0/0/2", battle.foe.species):byte(25)
  return battle.random(255)-1 <= floor(rates.u8(2*stage)*rate/rates.u8(2*stage+1))
end

local function foeTurn(battle, away)
  local name = battle.foe.name
  if away then return battle:_finish("fled", battle:_text(784, name, "The wild "..name.." fled!"), nil, battle.foe) end
  battle:_display(battle:_text(849, name, name.." is watching carefully!"), function() battle:_choose() end, 1)
end

local function feed(battle, away)
  local safari, name = battle.safari, battle.foe.name
  local roll = battle.random(10)-1
  safari.wary = max(0, safari.wary-1)
  if roll ~= 0 then safari.grip = max(0, safari.grip-1) end
  battle:_display(battle:_text(851, {battle.player.name or "Trainer", name}, "Threw some bait."), function()
    throwThing(battle, "bait", function()
      effect(battle, happy, function()
        effect(battle, eating, function()
          battle:_display(battle:_text(roll == 0 and 853 or 852, name, name.." is eating!"),
            function() foeTurn(battle, away) end, 1)
        end)
      end)
    end)
  end, 1)
end

local function anger(battle, away)
  local safari, name = battle.safari, battle.foe.name
  local roll = battle.random(10)-1
  safari.grip = min(12, safari.grip+1)
  if roll ~= 0 then safari.wary = min(12, safari.wary+1) end
  battle:_display(battle:_text(854, {battle.player.name or "Trainer", name}, "Threw mud."), function()
    throwThing(battle, "mud", function()
      effect(battle, angry, function()
        battle:_display(battle:_text(roll == 0 and 856 or 855, name, name.." is angry!"),
          function() foeTurn(battle, away) end, 1)
      end)
    end)
  end, 1)
end

-- It counts as running away, but without the sound of it.
local function over(battle)
  local animated = battle.animated
  battle.animated = false
  battle:_finish("fled", battle.message, true)
  battle.animated = animated
end

local function throwBall(battle, away)
  local p, id = battle.player, Zone.ball
  if Zone.balls(p) < 1 then return battle:_choose() end
  p.safari.balls = p.safari.balls-1
  if not Roster.hasSpace(p) then
    return battle:_display(battle:_text(874, nil, "There is no room left in the PC!"), function() over(battle) end, 1)
  end
  local name = Rules.message(battle.cart, 222, id) or "Safari Ball"
  local shakes = Capture.roll(battle, id)
  battle.ball = {id=id, shakes=shakes, start=battle.time}
  battle:_display(battle:_text(857, {p.name or "Trainer", name}, "Threw a "..name.."!"), function()
    battle.ball = nil
    if shakes == 4 then
      battle.caughtBall = id
      if battle.audio and battle.audio.play then battle.audio:play(1129, true) end
      battle.captured = Roster.keep(battle, id)
      return battle:_finish("caught", battle:_rewardLine({fanfare=1187,
        text=battle:_text(867, battle.foe.name, "Caught "..battle.foe.name.."!")}))
    end
    battle:_display(battle:_text(863+shakes, nil, "The Pokémon escaped."), function()
      if p.safari.balls > 0 then return foeTurn(battle, away) end
      if battle.audio then battle.audio:effect(1521, nil, nil, {{at=0, side=-117}}) end -- SEQ_SE_DP_PINPON
      battle:_display(battle:_text(850, nil, "You're out of Safari Balls! Game over!"), function() over(battle) end, 1)
    end)
  end, 0.8+min(3, shakes)*0.45)
  Animation.throw(battle, id, shakes)
  -- The flight begins in the trainer's hand once they let go.
  local a = battle.anim
  if a then a.trainer, a.fromX, a.fromY, a.frame = letGo, 114, 100, a.frame-letGo end
end

-- BattleTryRun with the first Pokémon that can fight. Nothing it holds and no
-- ability matters here.
local function run(battle, away)
  local speed, other = Rules.stat(battle.ally, "speed"), Rules.stat(battle.foe, "speed")
  battle.escapes = battle.escapes+1
  local away = DSHooks.run(battle, speed, other, battle.escapes, function()
    return speed >= other or battle.random(256) <= floor(128*speed/other)+30*battle.escapes
  end)
  if away then
    return battle:_finish("fled", battle:_text(781, nil, "You slipped away safely."))
  end
  battle:_display(battle:_text(794, nil, "Can't escape!"), function() foeTurn(battle, away) end, 1)
end

local actions = {throwBall, feed, run, anger}

-- ------- what is on the screens

-- Their pose, and what they hold or have thrown.
local function back(battle, slide)
  local a, g = battle.anim, love.graphics
  local tick = a and a.trainer and floor(a.frame+a.trainer+1e-6)
  local pose = battle.playerPose
  local ticks = max(0, tick or 0)
  pose.throw = tick and tick >= 0 or nil
  Trainer.back(battle.cart, pose, ticks/30, slide+5*ticks, false)
  pose.throw = nil
  if not tick or tick < 0 then return end
  local safari, x, y = battle.safari, hand(tick)
  local thing = a.thing
  if not thing then
    if not x or tick >= letGo then return end
    safari.held = safari.held or Art.tiles(battle.cart, obj, 261+3*(Zone.ball-1), 83+Zone.ball-1, 2, 2)
    return g.draw(safari.held, x-8, y-8)
  end
  if not x then return end
  local list, turn = 0, 0
  local age = tick-letGo
  if age >= thing.ticks then x, y, list, age = thing.x, thing.y, 1, age-thing.ticks
  elseif age >= 0 then
    local f = age/thing.ticks
    x = floor(114+(thing.x-114)*f)
    y = floor(100+(thing.y-100)*f-thing.height*math.sin(math.pi*f))
    turn = (a.turn+age)%8*math.pi/4
  else age = 0 end
  if list == 1 and age > 17 then return end
  safari.clips = safari.clips or {}
  safari.clips[thing] = safari.clips[thing] or assert(Clips.nanr(Art.member(battle.cart, obj, thing.anim)))
  local cell = Clips.frame(safari.clips[thing], list, 2*age).cell_id
  safari.cells = safari.cells or {}
  local key = thing.char*32+cell
  safari.cells[key] = safari.cells[key] or Art.tiles(battle.cart, obj, thing.char, thing.pal, 2, 2, {first=4*cell})
  g.draw(safari.cells[key], x, y, turn, 1, 1, 8, 8)
end

-- HP_BAR_TYPE_SAFARI. It slides in 24 pixels a tick and doesn't bob.
local function box(battle, ui)
  local safari = battle.safari
  if not safari.boxAt then return end
  local age = battle.animated and floor((battle.time-safari.boxAt)*30+1e-6) or 9
  local x = 128+max(0, 160-24*(age+1))
  if x >= 256 then return end
  if not safari.panel then
    safari.panel = {}
    for i = 1, 2 do safari.panel[i] = Art.tiles(battle.cart, obj, 0xFD, 71, 8, 8, {first=64*(i-1)}) end
  end
  love.graphics.setColor(1, 1, 1)
  love.graphics.draw(safari.panel[1], x, 84)
  love.graphics.draw(safari.panel[2], x+64, 84)
  local ink = {color=ui.hp[14], shadow=ui.hp[2]}
  ui.normal:draw(ui.text:message(197, 950), x+16, 100, ink)
  ui.normal:draw(ui.text:message(197, 951, {("%2d"):format(Zone.balls(battle.player))}, true), x+16, 116, ink)
  love.graphics.setColor(1, 1, 1)
end

-- BALL, BAIT, RUN and MUD by cursor: message, place and first color.
Safari.buttons = {{931,128,83,1},{932,40,169,4},{927,128,176,10},{933,216,168,7}}

-- ------- before and after it

-- Its message goes away by itself, then comes the box with the Balls.
local function intro(battle)
  battle.animated = true
  battle:_display(battle.message, function()
    battle.safari.boxAt = battle.time
    battle.phase, battle.timer, battle.resume = "action", 9/30, function() battle:_choose() end
  end)
  Animation.open(battle)
  require("src.core.game4.battle.Printer").start(battle, battle.anim.length+5)
  battle.timer = 1/30
end

function Safari.new(cart, player, species, level, onEnd, random)
  local battle = Battle.new(cart, player, species, level, onEnd, {id=BugContest.identity(cart, species, random, player)})
  battle.playerPose = {class=player.sprite == 97 and 1 or 0}
  -- grip and wary: how easily it is caught and how soon it runs, 0 to 12.
  battle.safari = {grip=6, wary=6, back=back, box=box, buttons=Safari.buttons}
  battle.intro = intro
  local rate, stages = battle.foe.catchRate, Binary.reader(cart:table("safari.catchStages"))
  function battle:_choose()
    local pose = self.playerPose
    Battle._choose(self)
    self.playerPose = pose
    self.safari.boxAt = self.safari.boxAt or self.time
    local stage = self.safari.grip
    self.foe.catchRate = floor(stages.u8(2*stage)*rate/stages.u8(2*stage+1))
    self.message = self:_text(922, player.name or "Trainer", "What will you throw?")
  end
  function battle:_select()
    if self.menu ~= "command" then return Battle._select(self) end
    self.turns = self.turns+1
    return actions[self.cursor](self, flees(self))
  end
  return battle
end

-- Task_SafariEncounter. Without Balls it is over: at once and at the gate, or
-- where the player stands after catching something with the last one.
local function finished(game, first, box, savings, result, mon)
  local p = game.player
  Phone.fought(game, savings, true)
  if result ~= "caught" and Zone.balls(p) == 0 then
    game.battle, game.menu, game.fieldPanel = nil, nil, nil
    return Show.start(game, function(show)
      show.shade = {out=true, time=1, length=1}
      game.shade = show.shade
      if not show:warp(p.dynamicWarp or {map=Zone.gate, x=5, z=2, dir="down"}) then return end
      show:fadeIn()
      repeat show:wait(1) until show:faded()
      game.motion.after = function() game.events:begin(8805) end
    end)
  end
  local function field()
    game.battle, game.fade = nil, 0.22
    game.audio:play(p.map)
    Sound.ambient(game)
    Show.start(game, function(show)
      show:fadeIn()
      repeat show:wait(1) until show:faded()
    end)
    game.motion.after = function()
      if Zone.balls(p) == 0 then game.events:begin(8803)
      elseif not Roster.hasSpace(p) then game.events:begin(8804) end
    end
  end
  if result == "caught" and mon then return game:capture(mon, first, box, field) end
  field()
end

-- What Game4:startBattle does for the rest.
function Safari.start(game, species, level)
  local p = game.player
  Records.add(p, 8) -- src/encounter.c:410
  if game.audio.ambient then game.audio:ambient(nil) end
  Phone.stop(game)
  local first, savings = not p.caught[Species.key(species)], p.savings
  local box = #p.party == 6 and (p.activeBox or 1)
  game.battle = Safari.new(game.cart, p, species, level, function(result, mon)
    finished(game, first, box, savings, result, mon)
  end)
  Theme.start(game.audio, Theme.wild(p, species))
  game.battle:start(game)
end

return Safari
