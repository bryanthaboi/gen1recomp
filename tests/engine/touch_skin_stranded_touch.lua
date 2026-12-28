-- Repro: a finger held on a skin control while the screen rotates.
-- Android cancels the touch (no touchreleased) and reuses the pointer id.
package.path = "./?.lua;./?/init.lua;" .. package.path
if not _G.love then _G.love = require("tests.love_stub") end
local T = require("tests.harness")
local check, eq = T.check, T.eq
local TouchSkin = require("src.core.TouchSkin")
local TouchControls = require("src.core.TouchControls")
local Input = require("src.core.Input")
local CFG = [[
overlays = 2

overlay0_name = "portrait"
overlay0_full_screen = true
overlay0_normalized = true
overlay0_range_mod = 1.5
overlay0_alpha_mod = 1
overlay0_aspect_ratio = 0.45
overlay0_descs = 13
overlay0_desc0 = "select,0.41944,0.58793,radial,0.06667,0.03"
overlay0_desc0_overlay = p-btn-select.png
overlay0_desc0_reach_x = 1.25
overlay0_desc0_reach_y = 1.25
overlay0_desc1 = "start,0.58056,0.58793,radial,0.06667,0.03"
overlay0_desc1_overlay = p-btn-start.png
overlay0_desc1_reach_x = 1.25
overlay0_desc1_reach_y = 1.25
overlay0_desc2 = "up,0.25,0.6625,radial,0.07778,0.035"
overlay0_desc2_overlay = p-btn-dpad-up.png
overlay0_desc2_reach_x = 0
overlay0_desc3 = "left,0.12222,0.72,radial,0.07778,0.035"
overlay0_desc3_overlay = p-btn-dpad-left.png
overlay0_desc3_reach_x = 0
overlay0_desc4 = "right,0.37778,0.72,radial,0.07778,0.035"
overlay0_desc4_overlay = p-btn-dpad-right.png
overlay0_desc4_reach_x = 0
overlay0_desc5 = "down,0.25,0.7775,radial,0.07778,0.035"
overlay0_desc5_overlay = p-btn-dpad-down.png
overlay0_desc5_reach_x = 0
overlay0_desc6 = "up|left,0.11644,0.6599,radial,0.01667,0.0075"
overlay0_desc6_overlay = p-btn-corner.png
overlay0_desc6_reach_x = 0
overlay0_desc7 = "up|right,0.38356,0.6599,radial,0.01667,0.0075"
overlay0_desc7_overlay = p-btn-corner.png
overlay0_desc7_reach_x = 0
overlay0_desc8 = "down|left,0.11644,0.7801,radial,0.01667,0.0075"
overlay0_desc8_overlay = p-btn-corner.png
overlay0_desc8_reach_x = 0
overlay0_desc9 = "down|right,0.38356,0.7801,radial,0.01667,0.0075"
overlay0_desc9_overlay = p-btn-corner.png
overlay0_desc9_reach_x = 0
overlay0_desc10 = "dpad_area,0.25,0.72,radial,0.22778,0.1025"
overlay0_desc10_overlay = p-area-dpad.png
overlay0_desc10_reach_x = 1.25
overlay0_desc10_reach_y = 1.25
overlay0_desc11 = "a,0.84382,0.69563,radial,0.09722,0.04375"
overlay0_desc11_overlay = p-btn-act2-a.png
overlay0_desc11_reach_x = 1.25
overlay0_desc11_reach_y = 1.25
overlay0_desc12 = "b,0.65618,0.74438,radial,0.09722,0.04375"
overlay0_desc12_overlay = p-btn-act2-b.png
overlay0_desc12_reach_x = 1.25
overlay0_desc12_reach_y = 1.25

overlay1_name = "areas"
overlay1_full_screen = true
overlay1_normalized = true
overlay1_descs = 2
overlay1_desc0 = "dpad_area,0.25,0.5,rect,0.2,0.2"
overlay1_desc0_up = "start"
overlay1_desc0_down = "select"
overlay1_desc0_left = "nul"
overlay1_desc1 = "abxy_area,0.75,0.5,rect,0.2,0.2"
]]
local skin = assert(TouchSkin.parse(CFG))
TouchControls:init()
TouchControls.active = true
TouchControls.enabled = true
TouchSkin.setOverlayLive(true)
TouchSkin.setActive(skin)
Input:init()
local W, H = 720, 1600
TouchSkin.setSurface(0, 0, W, H)

-- finger 0 holds RIGHT (e.g. cycling ORIENTATION in the options menu)
TouchControls:touchpressed(0, 0.37778 * W, 0.72 * H)
check(Input:isDown("right"), "right held")

-- rotation: the OS cancels finger 0, no touchreleased arrives
W, H = 1600, 720
TouchSkin.setSurface(0, 0, W, H)

-- next tap reuses pointer id 0, somewhere with no control
TouchControls:touchpressed(0, 5, 5)
TouchControls:touchreleased(0, 5, 5)
check(not Input:isDown("right"), "RIGHT is released once pointer 0 is reused")


-- again, but the next tap lands on a control (A in the landscape frame)
W, H = 720, 1600
TouchSkin.setSurface(0, 0, W, H)
TouchControls:touchpressed(0, 0.37778 * W, 0.72 * H)
check(Input:isDown("right"), "right held (2)")
W, H = 1600, 720
TouchSkin.setSurface(0, 0, W, H)
local ax, ay
for _, ctl in ipairs(TouchSkin.page().controls) do
  if ctl.spec == "a" then
    local bx, by, bw, bh = TouchSkin.pageBox(TouchSkin.page(), W, H, 0, 0)
    ax, ay = bx + ctl.x * bw, by + ctl.y * bh
  end
end
TouchControls:touchpressed(0, ax, ay)
check(Input:isDown("a"), "A pressed by the reused pointer")
TouchControls:touchreleased(0, ax, ay)
check(not Input:isDown("a"), "A released")
check(not Input:isDown("right"), "RIGHT released too (was stranded by the overwrite)")

-- rotation alone: the next frame's draw sees the new surface and releases
W, H = 720, 1600
TouchSkin.setSurface(0, 0, W, H)
TouchControls:checkSurface()
TouchControls:touchpressed(0, 0.37778 * W, 0.72 * H)
check(Input:isDown("right"), "right held (3)")
W, H = 1600, 720
TouchSkin.setSurface(0, 0, W, H)
TouchControls:checkSurface()
check(not Input:isDown("right"), "a surface resize releases held controls")

T.finish("touch_skin_stranded_touch")
