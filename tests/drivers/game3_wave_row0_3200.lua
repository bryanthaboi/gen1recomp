local U = require("tests.drivers.util")
local X = require("tests.drivers.em_xa_util")

local d = X.new("game3_wave_row0_3200", "/tmp/game3_wave_row0_3200")

return function(game)
  local session = X.newGame(d, game, 0)
  if not session then return d.finish() end
  require("src.core.game3.encounters").onStep = function() return nil end
  require("src.core.game3.trainer_sight").check = function() return false end

  local Runtime = require("src.core.game3.runtime")
  local Party = require("src.core.game3.party")
  local BattleBridge = require("src.core.game3.battle_bridge")
  local Battle = require("src.core.game3.battle")
  local BattleTransition = require("src.core.game3.battle_transition")
  local C = require("src.core.game3.constants").of(session.version)
  local H = BattleTransition.H

  local prefix = X.session().map:match("^(%u+_)") or "SA_"
  d.check(X.goTo(d, game, prefix .. "ROUTE105", 20, 40, "up"), "loaded " .. prefix .. "ROUTE105")
  U.wait(60)
  session.party = {}
  Party.giveMon(session, C.species.byName.SPECIES_WAILMER, 30, "WAILMER")

  local function waveX(w, y)
    local x = w.x + H.Sin(H.u8(w.idx + 4 * y), 40)
    if x < 0 then x = 0 end
    if x > 240 then x = 240 end
    return x
  end

  local checked, bad, row0Bad, worst = 0, 0, 0, 0
  local view = {}
  local G = love.graphics
  local origDraw, origRect, origColor = BattleTransition.drawWorld, G.rectangle, G.setColor
  BattleTransition.drawWorld = function(canvas, vw, vh)
    view.w, view.h = vw, vh
    local rows, color = {}, nil
    G.setColor = function(r, g, b, a)
      color = (r == 0 and g == 0 and b == 0 and (a or 1) == 1)
      return origColor(r, g, b, a)
    end
    G.rectangle = function(mode, x, y, w, h)
      if color then
        for row = y, y + h - 1 do
          local s = rows[row] or {}
          s[#s + 1], s[#s + 2] = x, x + w
          rows[row] = s
        end
      end
      return origRect(mode, x, y, w, h)
    end
    local ok, a, b = pcall(origDraw, canvas, vw, vh)
    G.rectangle, G.setColor = origRect, origColor
    if not ok then error(a) end
    local fx = BattleTransition._fx
    if fx and fx.wv1 and fx.pal.slots[0].y == 0 then
      local gx, gy = math.floor((vw - 240) / 2), math.floor((vh - 160) / 2)
      local X0, X1 = -gx, vw - gx
      local function hmapR(x)
        if x >= 240 then return X1 end
        return X0 + math.floor(x * (X1 - X0) / 240 + 0.5)
      end
      for y = -gy, vh - gy - 1 do
        local x = waveX(fx.wv1, y - 1)
        local s = rows[y] or {}
        local want = x > 0 and hmapR(x) or nil
        checked = checked + 1
        if s[2] ~= want then
          bad = bad + 1
          if y == 0 then row0Bad = row0Bad + 1 end
          worst = math.max(worst, math.abs((s[2] or X0) - (want or X0)))
        end
      end
    end
    return a, b
  end

  local tid = BattleTransition.ids().ID.WAVE
  local okS, serr = BattleBridge.startWild(Runtime._mod, game,
    { species = C.species.byName.SPECIES_TENTACOOL, level = 5 }, { transitionId = tid })
  d.check(okS == true, "wild battle started with WAVE " .. tostring(serr or ""))

  local mainAt, frames = nil, 0
  local shots = {}
  while frames < 600 do
    U.wait(1)
    frames = frames + 1
    local fx = BattleTransition._fx
    if BattleTransition._phase == "main" and not mainAt then mainAt = frames end
    if mainAt and fx and fx.wv1 then
      local k = frames - mainAt
      if (k == 6 or k == 12 or k == 18 or k == 24) and not shots[k] then
        shots[k] = d.still(game, string.format("3200_%02d_wave_mid_transition.png", k))
      end
    end
    if Battle.isActive() then break end
  end

  d.check(view.h ~= nil and view.h > 160,
    string.format("world view %sx%s is taller than the GBA screen, so GBA row 0 is an interior row",
      tostring(view.w), tostring(view.h)))
  d.check(checked > 0 and bad == 0, string.format(
    "WAVE black edge follows waveX(y-1) on every view row (%d of %d wrong, %d on GBA row 0, worst %d px)",
    bad, checked, row0Bad, worst))
  local n = 0
  for _, ok in pairs(shots) do if ok then n = n + 1 end end
  d.check(n == 4, "captured 4 mid-transition stills (" .. n .. ")")
  d.check(Battle.isActive(), "battle opened after the transition")
  d.finish()
end
