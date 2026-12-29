local Film = {}
local MUSIC, SHRINK, APART = 1011, 32, 40

function Film:stage(scene)
  self:backdrop("empty")
  if scene.size > 0 then
    self.game.battle:sprite(scene.mon, 128, 80 - scene.lift, scene.size, self.game.time)
    love.graphics.setColor(1, 1, 1)
  end
end

function Film:watch(out)
  local game, trainer = self.game, out.with and out.with.name or self:text(39)
  local scene = { lower = self.stage, size = 0, lift = 0 }
  local before = game.track
  game:music(MUSIC)
  self.view = 2
  if out.kind ~= "deposit" then
    scene.mon, scene.size = out.sent, 1
    self:turn(scene)
    self.audio:cry(out.sent.id)
    self:write(self:line(10, 4, { self:called(out.sent) }))
    self:pause()
    self:effect("logoff")
    self:wait(SHRINK, function(i) scene.size, scene.lift = 1 - i / SHRINK, 2 * i end)
    self:write(self:line(159, 48, { self.player.name, self:called(out.sent) }))
    self:wait(APART)
    self:hush()
  else self:turn(scene) end
  local mon = out.came or out.mon
  scene.mon = mon
  self:effect("login")
  self:wait(SHRINK, function(i) scene.size, scene.lift = i / SHRINK, 2 * (SHRINK - i) end)
  self.audio:cry(mon.id)
  self:write(self:line(159, 48, { trainer, self:called(mon) }))
  self:pause()
  self:write(self:line(159, 49, { trainer, self:called(mon) }))
  self:pause()
  self:fade(16, 3)
  self.scene = nil
  game:music(before)
  self:fade(0, 3)
end

return Film
