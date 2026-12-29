package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.harness")
local eq, check = T.eq, T.check
love = love or require("tests.love_stub")

local Chrome = require("src.ui.gen2.Chrome")
local ForgetMoveList = require("src.ui.gen2.ForgetMoveList")
local WideBattle = require("src.ui.gen2.WideBattle")

local clips = {}
Chrome.clipTo = function(x, y, w, h) clips[#clips + 1] = { x = x, y = y, w = w, h = h } end

local function bottomClip(phase)
  clips = {}
  local battle = {
    phase = phase,
    hasBattleSides = function() return true end,
    drawSceneBody = function() end,
    drawPics = function() end,
    drawEnemyHud = function() end,
    drawPlayerHud = function() end,
    drawBottom = function() end,
  }
  WideBattle.drawDocked(battle, 1, 0, 0, WideBattle.HEIGHT)
  return clips[#clips]
end

local listTop = ForgetMoveList.y * 8
local forget = bottomClip("choose-forget")
check(forget.y <= listTop, ("the clip starts at %d, the list at %d"):format(forget.y, listTop))
eq(forget.y + forget.h, WideBattle.HEIGHT, "the clip still ends at the message box")
eq(bottomClip("menu").y, 56, "other phases keep the HUD clip")

T.finish("wide battle forget list (#3220)")
