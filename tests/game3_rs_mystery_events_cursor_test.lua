#!/usr/bin/env luajit

package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.harness")
local check, eq = T.check, T.eq

local ran = 0
for _, id in ipairs({ "ruby", "sapphire" }) do
  local root = require("tests.game3_cache").root(id, "rse/common_ui/manifest.lua")
  if not root then
    print("[skip] " .. id .. ": no cache")
  else
    ran = ran + 1
    require("src.core.GameVersion").set(id)
    require("src.import.gba.versions").select(id)
    local Dataset = require("src.core.game3.dataset")
    Dataset.cacheRootOverride = root
    Dataset.mountExtractRoots()
    local Space = require("src.core.game3.scripting.space")
    Space.bundle = nil
    Space.ensureBundle(nil)
    local CacheBlob = require("src.import.CacheBlob")
    for _, name in ipairs({ "manifest.lua", "cursor_left.png", "cursor_middle.png", "cursor_right.png", "cursor_wide.png" }) do
      local rel = "rse/common_ui/" .. name
      local f = assert(io.open(root .. "/" .. rel, "rb"))
      local bytes = f:read("*a")
      f:close()
      love.filesystem.write("data/generated/gba/" .. rel, CacheBlob.decode(rel, bytes))
    end
    require("src.ui.game3.rse.scene_kit").resetCaches()
    package.loaded["src.ui.game3.rs.mystery_events"] = nil
    local Chrome = require("src.ui.game3.chrome")
    Chrome.stdFrame = function() end
    local Font = require("src.ui.game3.frlg_font")
    local texts = {}
    Font.draw = function(text, x, y) texts[#texts + 1] = { text = text, x = x, y = y } end
    local Cursor = require("src.ui.game3.rs.menu_cursor")
    local real, calls = Cursor.draw, {}
    Cursor.draw = function(x, y, w, fx)
      calls[#calls + 1] = { x = x, y = y, w = w }
      return real(x, y, w, fx)
    end
    local Events = require("src.ui.game3.rs.mystery_events")
    local ui = Events.new({ session = { version = id, flags = {}, vars = {} } })
    ui.rows = {}
    for i = 1, 6 do ui.rows[i] = { kind = "event", label = "EVENT " .. i, bytes = "" } end
    ui.state, ui.cursor, ui.scroll = "list", 3, 1
    ui.pal = require("src.core.game3.pal_fade").new()
    local ok, err = pcall(function() ui:draw() end)
    check(ok, id .. " Mystery Events list draws: " .. tostring(err))
    eq(#calls, 1, id .. " list draws the RS menu cursor once")
    if calls[1] then
      eq(calls[1].x, 8, id .. " cursor starts at the item column")
      eq(calls[1].y, 8 + (ui.cursor - ui.scroll - 1) * 16, id .. " cursor sits on the selected row")
      eq(calls[1].w, 224, id .. " cursor spans the list window")
    end
    eq(#texts, 4, id .. " only the visible labels print")
    for i, t in ipairs(texts) do
      eq(t.text, "EVENT " .. (i + ui.scroll), id .. " row " .. i .. " label")
      eq(t.x, calls[1] and calls[1].x, id .. " row " .. i .. " label shares the cursor column")
    end
    Cursor.draw = real
  end
end

if ran == 0 then print("[skip] game3_rs_mystery_events_cursor_test: no Ruby/Sapphire cache") end
T.finish()
