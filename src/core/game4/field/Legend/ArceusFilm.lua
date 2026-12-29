-- The film in which Arceus makes a Pokémon: still pictures that fade into one
-- another on three layers, with Arceus itself in front of some of them. The
-- cartridge has it as a list of commands, and so it is played here. The lower
-- screen stays dark.
-- Reference: pokeheartgold's arceus_cinematic.c.
local Actors = require("src.core.game4.Actors")
local Binary = require("src.import.gen5.Binary")
local Movement = require("src.core.game4.field.Movement")
local Nitro = require("src.core.game4.Nitro")
local Shiny = require("src.core.game4.battle.Shiny")
local ArceusFilm = {}
ArceusFilm.__index = ArceusFilm

local archive, ARCEUS = "a/2/4/5", 493
-- A picture is a member with its tiles and colors that far behind it.
local toTiles, toColors = 68, 136
-- The words each command takes, from 0 on, and the last one ends the film.
local sizes = {[0]=2,3,3,3,3,1,3,3,3,4,3,1,1,1,2,2,3,2,2,1}
local final = 19
ArceusFilm.sizes, ArceusFilm.final = sizes, final

function ArceusFilm.start(game)
  local self = setmetatable({game=game, words=Binary.reader(game.cart:table("cinematic.arceus")), at=0,
    time=0, n=0, count=0, mode="run", images={}, pictures={}, on={[0]=true,true,true}, order={[0]=0,1,2},
    shade={from=1,to=1,ticks=1,n=0}, planes={[0]=0,0}, x=0, y=0}, ArceusFilm)
  game.pc = self
  return true
end

local function finish(self)
  local game = self.game
  for _, image in pairs(self.images) do image:release() end
  if self.sprite then self.sprite:release() end
  -- The field comes back as after a battle, but in the dark: the script
  -- itself brings back the light.
  game.pc = nil
  game.shade = {time=1, length=1, out=true}
  local shown = game.world.legend
  if shown and shown.clear then shown:clear() end
  game.events:resume()
end

local function fade(to, white)
  return function(self, steps, each)
    self.shade = {from=1-to, to=to, white=white, ticks=steps, each=each, n=0}
  end
end

-- What a command does. False keeps it for the next tick, and true goes on
-- there with the one after it.
local commands = {
  [0]=function(self, ticks)
    if self.count == ticks then
      self.count = 0
      return true
    end
    self.count = self.count+1
    return false
  end,
  fade(0), fade(1), fade(0,true), fade(1,true),
  function(self) self.mode = "fade" return true end,
  function(self, layer, picture) self.pictures[layer] = picture end,
  function(self, layer, on) self.on[layer] = on ~= 0 end,
  function(self, layer, order) self.order[layer] = order end,
  -- The layers that fade away and those that come up behind them, as bits,
  -- and how strong they start. Only the first of the two counts.
  function(self, which, planes, strength)
    self.planes[which] = planes
    if which == 0 then self.strength = strength end
  end,
  function(self, target, ticks)
    self.mode, self.target, self.duration, self.count = "blend", target, ticks, 0
    return true
  end,
  function(self) self.planes, self.strength, self.mix = {[0]=0,0}, 0, nil end,
  function() end, -- the song of the field starts again by itself
  function(self) if self.game.audio.stopMusic then self.game.audio:stopMusic() end end,
  function(self, song) if song >= 0 then self.game.audio:play(song) end end,
  function(self, shown) self.arceus = shown ~= 0 end,
  function(self, x, y) self.x, self.y = x, y end,
  function() end, -- there is only one to put in order
  function() end,
}

local function word(self, i) return self.words.s32((self.at+i)*4) end

local function run(self)
  while true do
    local id = word(self,0)
    if id == final then return finish(self) end
    local size, args = sizes[id], {}
    for i = 1, size-1 do args[i] = word(self,i) end
    local answer = commands[id](self, unpack(args))
    if answer == false then return end
    self.at = self.at+size
    if answer then return end
  end
end

-- A fade takes one tick more than it has steps to be over.
local function faded(self) return self.shade.n > self.shade.ticks*(self.shade.each or 1) end

local function blend(self)
  local from, to = self.strength or 0, self.target
  local strength = to
  if self.count == self.duration then
    self.mode, self.count = "run", 0
  else
    local moved = math.floor(self.count*math.floor(math.abs(from-to)*256/self.duration)/256)
    strength = from > to and from-moved or from+moved
    self.count = self.count+1
  end
  -- The planes as they are now, since a command can name others before the
  -- picture changes.
  self.mix = {strength, math.abs(15-strength), first=self.planes[0], second=self.planes[1]}
end

function ArceusFilm:advance()
  if self.mode == "fade" then
    if faded(self) then self.mode = "run" end
  elseif self.mode == "blend" then blend(self)
  else run(self) end
  self.shade.n = self.shade.n+1
end

function ArceusFilm:update(dt)
  self.time = self.time+dt*Movement.rate
  while self.n < math.floor(self.time+1e-6) and self.game.pc == self do
    self.n = self.n+1
    self:advance()
  end
end

-- Nothing can be pressed.
function ArceusFilm:action() end
function ArceusFilm:pointer() end

-- The layers from the one in front to the back. The lower number wins when
-- two are in the same place.
function ArceusFilm:layers()
  local list = {}
  for layer = 0, 2 do if self.on[layer] and self.pictures[layer] then list[#list+1] = layer end end
  table.sort(list, function(a,b)
    if self.order[a] ~= self.order[b] then return self.order[a] < self.order[b] end
    return a < b
  end)
  return list
end

local function picture(self, id)
  if not self.images[id] then
    -- Loading one takes a moment, and few of them come back.
    for old, image in pairs(self.images) do
      local used = false
      for _, shown in pairs(self.pictures) do used = used or shown == old end
      if not used then
        image:release()
        self.images[old] = nil
      end
    end
    self.images[id] = require("src.core.game4.UiArt").screen(self.game.cart, archive, id+toTiles, id, id+toColors,
      {wide=true})
  end
  return self.images[id]
end

-- The first pose in the file of the partner that walks behind the player.
-- Anyone but an Arceus at the front of the party leaves an ordinary one.
local function pose(self)
  if not self.sprite then
    local p = self.game.player
    local lead = p.party[1]
    if not lead or lead.species ~= ARCEUS then lead = {species=ARCEUS} end
    local actors = Actors.new(self.game.cart)
    actors:frame(Actors.follower(ARCEUS,lead.form),"down")
    local set, first = select(2,next(actors.textures)).set, nil
    for _, texture in pairs(set.textureByIndex) do
      if not first or texture.offset < first.offset then first = texture end
    end
    local colors = set.paletteByIndex[Shiny.of(p,lead) and 1 or 0]
    local data = love.image.newImageData(first.width,first.height,"rgba8",Nitro.pixels(set,first,colors))
    self.sprite = love.graphics.newImage(data)
    self.sprite:setFilter("nearest","nearest")
    data:release()
  end
  return self.sprite
end

local function cover(g, f)
  local alpha = f.from+(f.to-f.from)*math.min(1,math.floor(f.n/(f.each or 1))/f.ticks)
  if alpha <= 0 then return end
  local c = f.white and 1 or 0
  g.setColor(c,c,c,alpha)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
end

local shader = [[
  extern Image back;
  extern vec2 parts;
  vec4 effect(vec4 color, Image image, vec2 at, vec2 screen) {
    vec4 above = Texel(image,at), below = Texel(back,at);
    if (above.a < 0.5) return below;
    if (below.a < 0.5) return above;
    return vec4(min(above.rgb*parts.x+below.rgb*parts.y,vec3(1.0)),1.0);
  }
]]

function ArceusFilm:draw()
  local g, game = love.graphics, self.game
  if game.dualScreen then
    g.setColor(0,0,0)
    g.rectangle("fill",0,0,256,192)
    game:screen(1)
  end
  g.setColor(0,0,0)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
  local list, mix = self:layers(), self.mix
  local i = #list
  while i > 0 do
    local layer, above = list[i], list[i-1]
    -- The DS mixes a layer with the one right behind it, and only if it is
    -- one of the first kind and that is one of the second.
    if mix and above and math.floor(mix.first/2^above)%2 == 1 and math.floor(mix.second/2^layer)%2 == 1 then
      self.shader = self.shader or g.newShader(shader)
      self.shader:send("back",picture(self,self.pictures[layer]))
      self.shader:send("parts",{mix[1]/16,mix[2]/16})
      g.setShader(self.shader)
      g.draw(picture(self,self.pictures[above]))
      g.setShader()
      i = i-2
    else
      g.draw(picture(self,self.pictures[layer]))
      i = i-1
    end
  end
  if self.arceus then g.draw(pose(self),self.x-32,self.y-32) end
  cover(g, self.shade)
end

return ArceusFilm
