-- Run once per imported DS game with a throwaway POKEPORT_IDENTITY.
-- POKEPORT_SHOT_DIR optionally receives the two field frames at source size.
return function(game)
  local Save = require("src.core.SaveData")
  local identity = os.getenv("POKEPORT_IDENTITY")
  assert(identity and identity ~= "" and identity ~= "pokemon-love2d"
    and identity == love.filesystem.getIdentity() and Save.persistenceFs() == love.filesystem,
    "isolated LÖVE profile required")
  local gen = require("src.core.GameVersion").generation()
  assert(gen == 4 or gen == 5, "DS game required")
  local Preferences = require("src.core.game4.Preferences")
  local Recomp = require("src.core.game" .. gen .. ".Recomp")
  local options = gen == 5 and game.host or game.options
  options.pipelines, options.tilt, options.highResModels = {}, 0, false
  options[require("src.core.ds.Zoom").key()] = 0
  if gen == 4 then
    game.title = nil
    local p = require("src.core.game4.Profile").new(0, "Ethan", game.version)
    p.map, p.x, p.z, p.dir = 60, 694, 398, "down"
    p.starter, p.delivered, p.eggReturned = 155, true, true
    p.party = { { species = 155, level = 50, moves = { 33 }, pp = { ["33"] = 35 } } }
    require("src.core.game4.battle.Roster").prepare(game.cart, p)
    game.player = p
    game:place()
    game.fade, game.areaTimer = nil, 0
  else
    game.opening, game.fresh, game.banner = nil, nil, nil
    local p = game.player
    p.map, p.x, p.y, p.dir = "town", 786, 740, "down"
    p.gender, p.name, p.stage, p.season = "boy", "Hilbert", 4, 1
    game.background, game.mode, game.script = "field", "field", nil
  end
  Recomp.applyDisplay(game)
  local menu = Recomp.new(game)
  assert(menu:top():focusRow("group.graphics"))
  menu:action("z")
  assert(menu:top():focusRow("highResModels"))

  -- Look for sharp edges within the old pixel grid, away from the player
  -- and HUD. Enlarging a finished picture would repeat or blend its pixels.
  local function detail(image, units)
    local w,h=image:getDimensions()
    local function light(x, y)
      local r, g, b = image:getPixel(x, y)
      return r + g + b
    end
    local edges = 0
    for row = 12, 84 do
      local y = math.floor(row*h/96)
      for x = math.floor(w/32), math.floor(w*31/32) do
        if math.abs(x - w/2) > w/9 and math.floor((x+0.5)*units/w)==math.floor((x+1.5)*units/w) then
          local a, b = light(x, y), light(x + 1, y)
          if math.abs(a - b) > 0.1 and light(x - 1, y) == a and light(x + 2, y) == b then
            edges = edges + 1
          end
        end
      end
    end
    print(game.version, "field edges inside the original grid", edges)
    assert(edges > 10, "no additional detail in the 3D field")
  end

  local function dimensions(canvas, dpi, w, h)
    w, h = w or 512, h or 384
    assert(canvas:getWidth() == w and canvas:getHeight() == h, "logical size changed")
    assert(math.abs(canvas:getPixelWidth() - w * dpi) < 1 and math.abs(canvas:getPixelHeight() - h * dpi) < 1,
      "wrong render resolution")
  end
  -- Draw without advancing the simulation so the field and camera stay put.
  local dir = os.getenv("POKEPORT_SHOT_DIR")
  local function render(dual, high)
    if game.dualScreen ~= dual then game:toggleScreens() end
    game.shortcutHint, game.hint = nil, nil
    local left, top, scale = Preferences.viewport(dual)
    if options.highResModels ~= high then
      menu:action(high and "right" or "left")
      assert(Save.loadOptions().highResModels == high, "Graphics change was not saved")
    end
    assert(options.highResModels == high and game.dualScreen == dual, "wrong display mode")
    game:draw()
    local w,h = love.graphics.getDimensions()
    local pw,ph = love.graphics.getPixelDimensions()
    local dpi = game.canvas:getDPIScale()
    if high then
      local width = math.max(1024, 512*scale*math.max(pw/w,ph/h))
      assert(512*dpi >= width-1e-6 and 512*dpi < width+4, "model size does not match the display")
    else
      assert(dpi == 1, "original rendering was not restored")
    end
    print(game.version, "display",pw,ph,"per screen",game.canvas:getPixelDimensions())
    dimensions(game.canvas, dpi)
    if dual then dimensions(game.bottom, dpi) end
    dimensions(game.depth, dpi)
    local wide = game.layer
    if wide then
      local want = high and math.min(scale*math.max(pw/w,ph/h), math.sqrt(9e6/(wide.width*wide.height))) or 1
      assert(math.abs(wide.modelDpi - want) < 1/32, "field size does not match the display")
      dimensions(wide.canvas, wide.modelDpi, wide.width, wide.height)
      dimensions(wide.depth, wide.modelDpi, wide.width, wide.height)
    end
    if gen == 4 and game.scene.foggy then
      local depth = wide and wide.depth or game.depth
      assert(game.scene.foggy.depthstencil == depth and game.scene.targets.depthstencil == depth)
      for _, attachment in ipairs(game.scene.foggy) do
        dimensions(attachment, wide and wide.modelDpi or dpi, wide and wide.width, wide and wide.height)
      end
    end
    local x, y, s = Preferences.viewport(dual)
    assert(x == left and y == top and s == scale, "viewport moved")
    local u, v = Preferences.touch(x + 136*s, y + (84 + (dual and 384 or 0))*s, dual)
    assert(math.abs(u - 136) < 1e-6 and math.abs(v - 84) < 1e-6, "touch mapping moved")
    local canvas, bottom = game.canvas, game.bottom
    game:draw()
    assert(game.canvas == canvas and game.bottom == bottom, "unchanged viewport reallocated screens")
    if not dual and (high or dir) then
      local image = (wide and wide.canvas or game.canvas):newImageData()
      if dir then
        local file = assert(io.open(dir .. "/" .. game.version .. (high and "_high.png" or "_normal.png"), "wb"))
        assert(file:write(image:encode("png"):getString()))
        file:close()
      end
      if high then detail(image, wide and wide.width or 512) end
      image:release()
    end
  end
  render(false, false)
  render(false, true) -- enable on the existing field
  if not require("src.core.VideoMode").fixedDisplay() then
    local w,h,flags=love.window.getMode()
    if not flags.fullscreen and flags.resizable then
      assert(love.window.updateMode(1279,853,{}))
      render(false, true)
      assert(love.window.updateMode(w,h,{}))
      render(false, true)
    end
  end
  render(true, true)  -- allocate the second screen at the new density
  render(true, false) -- restore both screens live
  print("PASS", game.version, "High Res Models")
end
