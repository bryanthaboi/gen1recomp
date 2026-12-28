-- Focused guest LÖVE driver for OrbStack background comparison against melonDS.
-- Runs in an isolated heartgold-test-* identity with real keyboard inputs, fixed
-- noon clock (matching melonDS), dual 256x192 screens, and local private
-- captures under ORB_LOVE_OUT (e.g. /out/love). Never modifies live player
-- saves or repo files.
return function(game)
  local SaveData = require("src.core.SaveData")
  local identity = os.getenv("POKEPORT_IDENTITY") or ""
  assert(identity:match("^heartgold%-test%-")
      and love.filesystem.getIdentity() == identity
      and not SaveData.isPortable(),
    "heartgold_orb_compare requires an isolated heartgold-test-* identity (not portable mode)")

  local outDir = assert(os.getenv("ORB_LOVE_OUT"),
    "ORB_LOVE_OUT must point to the writable capture directory (e.g. /out/love)")
  assert(outDir ~= "" and (outDir:match("^/out") or outDir:match("/%.build/") or outDir:match("^/tmp/")),
    "Refusing to write captures outside /out, .build/, or /tmp/: " .. tostring(outDir))

  local trainerOpt = (os.getenv("ORB_TRAINER") or "ethan"):lower()
  local isLyra = trainerOpt == "lyra" or trainerOpt == "female" or trainerOpt == "girl"
  local trainerName = os.getenv("ORB_NAME") or (isLyra and "LYRA" or "ETHAN")
  local walkSeq = os.getenv("ORB_WALK_SEQ") or "left left down"
  local extraScene = (os.getenv("ORB_EXTRA_SCENE") or ""):lower()
  local clockHour = tonumber(os.getenv("ORB_CLOCK_HOUR") or "12") or 12
  local clockMinute = tonumber(os.getenv("ORB_CLOCK_MINUTE") or "0") or 0
  local clockSeconds = clockHour * 3600 + clockMinute * 60
  local clockLabel = string.format("%02d:%02d", clockHour, clockMinute)

  -- Lock field lighting to the shared comparison clock (default 12:00 noon) so
  -- melonDS and LÖVE use the exact same time-of-day lighting.
  local origLightingAt = game.scene and game.scene.lighting and game.scene.lighting.at
  if origLightingAt then
    function game.scene.lighting:at(kind)
      return origLightingAt(self, kind, clockSeconds)
    end
  end

  -- Force dual-screen mode so both upper (game.canvas) and lower (game.bottom)
  -- screens render at native 2x scale (512x384 each -> 512x768 stacked).
  game.options.dualScreen = true
  game:applyOptions()
  game.strict = true
  game.driverSpeed = 1

  local function tick(n)
    for _ = 1, (n or 1) do
      coroutine.yield()
    end
  end

  local function tap(key, holdTicks)
    game:keypressed(key)
    tick(holdTicks or 1)
    game:keyreleased(key)
    tick(1)
  end

  local function writeFile(path, bytes)
    local f, err = io.open(path, "wb")
    assert(f, "Failed to open " .. tostring(path) .. ": " .. tostring(err))
    assert(f:write(bytes))
    f:close()
  end

  local function saveImageData(imgData, path)
    local encoded = imgData:encode("png")
    writeFile(path, encoded:getString())
    encoded:release()
  end

  -- Downsample an exact 2x nearest-neighbor canvas (512x768) to 1x DS native
  -- (256x384) by sampling every (2x, 2y) pixel without filtering.
  local function downsample2x(src)
    local w, h = src:getDimensions()
    local nw, nh = math.floor(w / 2), math.floor(h / 2)
    local dst = love.image.newImageData(nw, nh)
    dst:mapPixel(function(x, y)
      return src:getPixel(x * 2, y * 2)
    end)
    return dst
  end

  local scenes = {}

  local function capture(id, label, inputs, notes)
    game:draw()
    assert(game.canvas and game.bottom, "Dual-screen canvases unavailable for capture")
    local top = game.canvas:newImageData()
    local bottom = game.bottom:newImageData()
    local w, h = top:getDimensions()
    local bw, bh = bottom:getDimensions()
    assert(w == bw and h == bh, "Mismatched dual canvas dimensions")

    local combined2x = love.image.newImageData(w, h + bh)
    combined2x:paste(top, 0, 0, 0, 0, w, h)
    combined2x:paste(bottom, 0, h, 0, 0, bw, bh)

    local combined1x = downsample2x(combined2x)
    local nw, nh = combined1x:getDimensions()

    local rawTop = "raw/" .. id .. "_top.png"
    local rawBottom = "raw/" .. id .. "_bottom.png"
    local rawPath = "raw/" .. id .. ".png"
    local dual1xPath = id .. ".png"

    saveImageData(top, outDir .. "/" .. rawTop)
    saveImageData(bottom, outDir .. "/" .. rawBottom)
    saveImageData(combined2x, outDir .. "/" .. rawPath)
    saveImageData(combined1x, outDir .. "/" .. dual1xPath)

    top:release()
    bottom:release()
    combined2x:release()
    combined1x:release()

    local p = game.player
    scenes[#scenes + 1] = {
      id = id,
      label = label,
      image = dual1xPath,
      dual_image = dual1xPath,
      raw_image = rawPath,
      raw_top = rawTop,
      raw_bottom = rawBottom,
      top_rect = {0, 0, nw, math.floor(nh / 2)},
      bottom_rect = {0, math.floor(nh / 2), nw, math.floor(nh / 2)},
      width = nw,
      height = nh,
      raw_width = w,
      raw_height = h + bh,
      inputs = inputs,
      clock = clockLabel,
      map = p and p.map or nil,
      x = p and p.x or nil,
      z = p and p.z or nil,
      dir = p and p.dir or nil,
      facing = p and p.dir or nil,
      game_time = math.floor((game.time or 0) * 1000 + 0.5) / 1000,
      notes = notes or "",
    }
    print(string.format("orb_love: captured %s (1x=%dx%d raw=%dx%d) map=%s pos=%s,%s dir=%s clock=%s",
      id, nw, nh, w, h + bh, tostring(p and p.map or "title"),
      tostring(p and p.x or "-"), tostring(p and p.z or "-"),
      tostring(p and p.dir or "-"), clockLabel))
  end

  -- Map characters on Naming.lua pages 1 (UPPER) and 2 (lower) to (page, row, col).
  local charMap = {}
  local upperRows = {"ABCDEFGHIJ ,.", "KLMNOPQRST", "UVWXYZ", "", "0123456789"}
  local lowerRows = {"abcdefghij", "klmnopqrst", "uvwxyz", "", "0123456789"}
  for r, s in ipairs(upperRows) do
    for c = 1, #s do
      charMap[s:sub(c, c)] = {page = 1, row = r, col = c}
    end
  end
  for r, s in ipairs(lowerRows) do
    for c = 1, #s do
      local ch = s:sub(c, c)
      if not charMap[ch] then
        charMap[ch] = {page = 2, row = r, col = c}
      end
    end
  end

  local function enterName(target)
    local ns = assert(game.namingScreen, "Expected naming screen")
    local count = 0
    for i = 1, #target do
      if count >= ns.max then break end
      local ch = target:sub(i, i)
      local pos = assert(charMap[ch], "Unsupported character in ORB_NAME: " .. tostring(ch))
      local guard = 0
      while ns.page ~= pos.page do
        tap("select")
        guard = guard + 1
        assert(guard <= 6, "Failed to switch naming page")
      end
      guard = 0
      while ns.row ~= pos.row do
        tap(ns.row < pos.row and "down" or "up")
        guard = guard + 1
        assert(guard <= 16, "Failed to reach naming row")
      end
      guard = 0
      while ns.col ~= pos.col do
        tap(ns.col < pos.col and "right" or "left")
        guard = guard + 1
        assert(guard <= 20, "Failed to reach naming col")
      end
      tap("z")
      count = count + 1
    end
    tap("escape")
    tap("z")
  end

  local function settleField(maxTicks)
    for _ = 1, (maxTicks or 600) do
      local ev = game.events
      local busy = game.fade or game.motion or game.dialog
        or (ev and (ev.thread or ev.checkFrame))
      if not busy then
        return true
      end
      tick(1)
    end
    return false
  end

  -- 1) Title screen: skip opening movie, then wait until logo is opaque and
  -- "Touch to Start" is visible (Flight.overlay: tick ~100 at 30 Hz).
  assert(game.title, "Expected HeartGold title at boot")
  if game.title.opening then
    tap("z")
  end
  assert(not game.title.opening and game.title.mode == "title", "Expected title flight after skip")
  tick(200)
  capture("title", "Title Screen (Ho-Oh / Touch to Start)",
    "z (skip opening), wait 200 frames (60Hz)",
    "Dual-screen title with upper logo/credits and lower Ho-Oh + Touch to Start")

  -- 2) Start New Game through genuine Oak intro, trainer choice, and naming.
  game.driverSpeed = 12
  local enteredIntro = false
  for _ = 1, 2500 do
    if game.namingScreen then
      enterName(trainerName)
    elseif game.title then
      local mode = game.title.mode
      if mode == "title" then
        if not game.title.exitAt then tap("z") else tick(2) end
      elseif mode == "menu" then
        tap("down")
        tap("z")
      elseif mode == "tutorial" then
        enteredIntro = true
        tap("down")
        tap("down")
        tap("z")
      elseif mode == "trainer" then
        if isLyra and game.title.index == 1 then
          tap("right")
        end
        tap("z")
      else
        tap("z")
      end
    else
      break
    end
  end

  game.driverSpeed = 1
  local p = assert(game.player, "New Game did not reach playable field")
  assert(enteredIntro, "Expected tutorial/Oak intro flow")
  assert(p.map == 64, "Expected Your Room (map 64), got map " .. tostring(p.map))
  assert(settleField(600), "Field did not settle on bedroom arrival")
  tick(4)

  local startMap, startX, startZ, startDir = p.map, p.x, p.z, p.dir
  capture("bedroom_start", "Your Room (Initial Playable Spawn)",
    string.format("New Game -> skip tutorial -> Oak intro -> %s (%s)",
      isLyra and "Lyra" or "Ethan", p.name),
    string.format("Map 64 (Your Room) spawn at (%d,%d) facing %s", p.x, p.z, p.dir))

  -- 3) Real directional walking in Your Room. Every token must be a valid
  -- direction and must actually advance onto a new tile (no silent wall bump).
  local validDirs = {up = true, down = true, left = true, right = true}
  local walkedDirs, walkSteps = {}, {}
  for token in walkSeq:gmatch("[^,%s]+") do
    local dir = token:lower()
    assert(validDirs[dir], "Unknown direction in ORB_WALK_SEQ: " .. tostring(token))
    local prevX, prevZ, prevDir = p.x, p.z, p.dir
    tap(dir, 3)
    assert(settleField(240), "Walk animation stalled on " .. dir)
    if p.x == prevX and p.z == prevZ and p.dir ~= prevDir then
      tap(dir, 3)
      assert(settleField(240), "Second step stalled on " .. dir)
    end
    local moved = p.x ~= prevX or p.z ~= prevZ
    walkSteps[#walkSteps + 1] = {
      dir = dir,
      from_x = prevX,
      from_z = prevZ,
      to_x = p.x,
      to_z = p.z,
      moved = moved,
    }
    assert(moved, string.format("Walk step %d (%s) hit a wall at (%d,%d)",
      #walkSteps, dir, prevX, prevZ))
    walkedDirs[#walkedDirs + 1] = dir
  end
  assert(#walkedDirs > 0, "ORB_WALK_SEQ produced zero valid directions")
  assert(p.map == 64, "Expected to remain in Your Room (map 64), got " .. tostring(p.map))
  assert(p.x ~= startX or p.z ~= startZ,
    string.format("Player did not move from (%d,%d)", startX, startZ))
  tick(4)
  local endMap, endX, endZ, endDir = p.map, p.x, p.z, p.dir

  capture("bedroom_walk", "Your Room (After Directional Walking)",
    "walk: " .. table.concat(walkedDirs, " -> "),
    string.format("Moved from (%d,%d) to (%d,%d) facing %s in Your Room",
      startX, startZ, p.x, p.z, p.dir))

  -- 4) Optional extra scene if requested (e.g., field menu open).
  if extraScene == "menu" then
    tap("escape")
    tick(20)
    assert(game.menu, "Field menu did not open")
    capture("bedroom_menu", "Your Room (Field Menu Open)",
      "Esc/Start", "Field menu open on lower touch screen")
    tap("x")
    tick(10)
  end

  local function jsonEscape(s)
    return tostring(s):gsub("\\", "\\\\"):gsub('"', '\\"'):gsub("\n", "\\n"):gsub("\r", "\\r"):gsub("\t", "\\t")
  end
  local function jsonVal(v)
    local t = type(v)
    if t == "nil" then return "null"
    elseif t == "boolean" then return v and "true" or "false"
    elseif t == "number" then return tostring(v)
    elseif t == "string" then return '"' .. jsonEscape(v) .. '"'
    elseif t == "table" then
      local isArray = #v > 0
      local parts = {}
      if isArray then
        for i = 1, #v do parts[i] = jsonVal(v[i]) end
        return "[" .. table.concat(parts, ", ") .. "]"
      else
        local keys = {}
        for k in pairs(v) do keys[#keys + 1] = k end
        table.sort(keys)
        for _, k in ipairs(keys) do
          parts[#parts + 1] = '"' .. jsonEscape(k) .. '": ' .. jsonVal(v[k])
        end
        return "{" .. table.concat(parts, ", ") .. "}"
      end
    end
    return "null"
  end

  local major, minor, rev = love.getVersion()
  local manifest = {
    engine = "love",
    engine_label = "Gen1Recomp Lua (LÖVE)",
    version = string.format("%d.%d.%d", major, minor, rev),
    renderer = "software_gl",
    dual_screen = true,
    orientation = "vertical_top_bottom",
    native_width = 256,
    native_height = 384,
    clock = clockLabel,
    trainer = isLyra and "lyra" or "ethan",
    name = p.name,
    walk_seq = table.concat(walkedDirs, " "),
    start_tile = {map = startMap, x = startX, z = startZ, dir = startDir},
    end_tile = {map = endMap, x = endX, z = endZ, dir = endDir},
    walk_steps = walkSteps,
    scenes = scenes,
  }
  local encoded = jsonVal(manifest) .. "\n"
  writeFile(outDir .. "/milestones.json", encoded)
  print("orb_love: wrote milestones.json with " .. tostring(#scenes) .. " scenes to " .. outDir)
end
