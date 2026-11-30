local U = require("tests.drivers.util")
local F = require("tests.drivers.em_fc_util").new("game3_pokenav_map_cursor_3163")
local shotDir = os.getenv("POKEPORT_SHOT_DIR")

return function(game)
  if not F.boot(game) then return F.finish() end
  local session = require("src.core.game3.runtime").getSession()
  local version = session.version
  local emerald = version == "emerald"
  local prefix = ({ emerald = "EM", ruby = "RU", sapphire = "SA" })[version]
  if not F.check(prefix ~= nil, "RSE version") then return F.finish() end
  if not F.check(F.goTo(game, prefix .. "_LAVARIDGE_TOWN", 10, 6, "down"), "field in Lavaridge Town") then
    return F.finish()
  end
  local C = require("src.core.game3.constants").of(version)
  local Flags = require("src.core.game3.scripting.flags")
  local store = require("src.core.game3.scripting.space").store
  Flags.setFlag(store, nil, C:require("flags", "FLAG_SYS_POKENAV_GET"), true)
  Flags.setFlag(store, nil, C:require("flags", "FLAG_VISITED_LAVARIDGE_TOWN"), true)
  session.regionMapZoom = false
  if shotDir and not F.check(love.window.updateMode(720, 480), "3:2 capture window") then return F.finish() end

  local Pokenav = require("src.ui.game3.screens").get("pokenav", session)
  local mapMenu = emerald and "region_map" or "map"
  local function settled(menu)
    local s = Pokenav.active()
    if not s then return end
    if emerald then
      if s.phase == "menu" and s.menuId == menu and not s:busy(s.screenTask) and not s:busy(s.loopTask)
          and (menu ~= mapMenu or s.screen.inputFn == (s.screen.zoomed and "zoomed" or "full")) then
        return s, s.screen
      end
    elseif s.phase == "active" and s.menu == menu and s.busy == 0 and s.slide == 0
        and s.headerScroll == s.headerTarget
        and (menu ~= mapMenu or (not s.feature.zoomFrame and s.feature.moveFrames == 0)) then
      return s, s.feature
    end
  end
  local function waitFor(menu)
    for _ = 1, 300 do
      local shell, map = settled(menu)
      if shell then return shell, map end
      U.wait(1)
    end
  end
  local function press(key)
    U.tap(game, key)
    U.wait(2)
  end

  Pokenav.show({ session = session, game = game })
  if not F.check(waitFor(emerald and "main_menu" or "main") ~= nil, "PokeNav main menu settles") then
    return F.finish()
  end
  press("a")
  local shell, map = waitFor(mapMenu)
  if not F.check(map ~= nil, "Hoenn Map opens") then return F.finish() end

  local mapImage, smallCursor, largeCursor
  if emerald then
    local Gfx = require("src.ui.game3.rse.pokenav.gfx")
    local man = require("src.ui.game3.rse.region_map").manifest()
    mapImage, smallCursor = Gfx.image(man.layers.map), Gfx.image(man.sprites.cursor)
    largeCursor = Gfx.image(Gfx.manifest().sprites.cursorLarge)
  else
    local Gfx = require("src.ui.game3.rs.pokenav.gfx")
    mapImage, smallCursor, largeCursor = Gfx.image(shell.region.map),
      Gfx.image(shell.region.cursors.small), Gfx.image(shell.region.cursors.large)
  end
  if not F.check(mapImage and smallCursor and largeCursor, "native map and cursor textures") then return F.finish() end

  local Font = require("src.ui.game3.frlg_font")
  local realDraw, realFontDraw = love.graphics.draw, Font.draw
  local function sample(tag, zoomed, gridX, section, name, capture)
    local _, state = waitFor(mapMenu)
    if not F.check(state and state.zoomed == zoomed, tag .. " settled") then return end
    local mapDraw, cursor, label
    local cursorImage = zoomed and largeCursor or smallCursor
    love.graphics.draw = function(img, ...)
      local a, b, c, d, e, f, g, h = ...
      if img == mapImage then
        mapDraw = { x = a, y = b, sx = d, sy = e }
        cursor, label = nil, nil
      elseif img == cursorImage and type(a) == "userdata" and a:typeOf("Quad") then
        local _, _, qw, qh = a:getViewport()
        cursor = { x = b + (qw / 2 - (g or 0)) * e, y = c + (qh / 2 - (h or 0)) * f }
      end
      return realDraw(img, ...)
    end
    Font.draw = function(text, x, y, ...)
      if zoomed and x == (emerald and 136 or 112) and y == (emerald and 33 or 32) then label = text end
      return realFontDraw(text, x, y, ...)
    end
    local captured
    if capture and shotDir then
      captured = U.still(game, shotDir .. "/3163_" .. version .. "_" .. tag .. ".png")
    else
      for _ = 1, 600 do
        if cursor then break end
        U.wait(1)
      end
    end
    love.graphics.draw, Font.draw = realDraw, realFontDraw

    F.check((emerald and state.rm.mapSecId or state.section) == section, tag .. " section " .. section)
    if zoomed then F.check(label == name, tag .. " label " .. (label or "<blank>")) end
    if F.check(mapDraw and cursor, tag .. " map and cursor draws") then
      local x, y = mapDraw.x + (gridX * 8 + 4) * mapDraw.sx, mapDraw.y + 44 * mapDraw.sy
      local wantX, wantY = zoomed and 56 or gridX * 8 + 4, zoomed and 72 or 44
      F.check(x == wantX and y == wantY, ("%s tile center (%g,%g)"):format(tag, x, y))
      local dx, dy = cursor.x - x, cursor.y - y
      F.check(dx == 0 and dy == 0, ("%s cursor offset (%g,%g)"):format(tag, dx, dy))
    end
    if capture and shotDir then F.check(captured, tag .. " U.still capture") end
  end

  local none = emerald and 213 or 88
  sample("full_lavaridge", false, 6, 3)
  press("a")
  sample("zoom_lavaridge", true, 6, 3, "LAVARIDGE TOWN", true)
  press("left")
  sample("zoom_unnamed", true, 5, none)
  press("right")
  sample("zoom_return_lavaridge", true, 6, 3, "LAVARIDGE TOWN")
  press("right")
  sample("zoom_route_112", true, 7, 27, "ROUTE 112", true)
  press("a")
  sample("full_route_112", false, 7, 27)
  press("a")
  local _, zoomedMap = waitFor(mapMenu)
  if not F.check(zoomedMap and zoomedMap.zoomed, "Zoom View settles before exit") then return F.finish() end
  press("b")
  if F.check(waitFor(emerald and "main_menu_cursor_on_map" or "main") ~= nil
      and session.regionMapZoom == true, "B stores Zoom View and returns to menu") then
    press("a")
    sample("reopened_zoom_lavaridge", true, 6, 3, "LAVARIDGE TOWN")
  end
  F.finish()
end
