return function(mod)
  local journal = mod.exports
  journal.generation, journal.ready = mod.generation, false
  journal.entries, journal.steps, journal.draws = 0, 0, 0

  mod.events:on("game.ready", function()
    journal.ready = true
  end)
  mod.events:on("map.entered", function(event)
    journal.entries = journal.entries + 1
    journal.mapId = event.mapId
  end)
  mod.events:on("world.stepped", function(event)
    journal.steps = journal.steps + 1
    journal.mapId = event.mapId
  end)

  -- Keep counting even if a host cannot draw the journal.
  if not mod:supports("world", "current") or not mod:supports("hooks", "render.hud") then return end

  local font, fontSize
  local function draw(view)
    local g = love.graphics
    local size = math.max(10, math.floor(8 * view.scale + 0.5))
    if size ~= fontSize then font, fontSize = g.newFont(size), size end
    local text = "Steps " .. journal.steps
    local pad = math.ceil(size / 4)
    local w, h = font:getWidth(text) + 4 * pad, font:getHeight() + 2 * pad
    if w + 2 * pad > view.gameWidth or h + 2 * pad > view.gameHeight then return end

    -- The primary LCD rectangle already accounts for letterboxing and DPI.
    local x = math.floor(view.gameX + view.gameWidth - w - pad)
    local y = math.floor(view.gameY + pad)
    g.push("all")
    g.setColor(0.04, 0.10, 0.17, 0.82)
    g.rectangle("fill", x, y, w, h, pad, pad)
    g.setColor(0.85, 1, 0.97, 1)
    g.setFont(font)
    g.print(text, x + 2 * pad, y + pad)
    g.pop()
    journal.draws = journal.draws + 1
  end

  mod.hooks:wrap("render.hud", function(next, game, view)
    -- HeartGold can still report a location beneath a menu or battle.
    local roaming = mod.generation ~= 4 or game:roaming()
    local menu = mod.generation == 5 and game.menu and game.menu.recomp
    if journal.ready and roaming and not menu then
      local position = mod.world:current()
      if position then
        journal.mapId = position.mapId
        draw(view)
      end
    end
    return next(game, view)
  end)
end
