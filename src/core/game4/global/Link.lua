local Terminal = require("src.online.global.Terminal")
local GameVersion = require("src.core.GameVersion")
local Link = {}

local FEMALE_SPRITE = 97

function Link.write(game)
  local before=game.saveDesk
  game.saveDesk=true
  local ran,ok=pcall(game.write,game)
  game.saveDesk=before
  return ran and ok==true
end

function Link.terminal(game)
  local p=game.player
  local version=game.version or (game.cart and game.cart.version) or GameVersion.get()
  return Terminal.new({version=version,transport=Link.transport,
    save=function() return game.player end,write=function() return Link.write(game) end,
    name=function() return p.name end,gender=function() return p.sprite==FEMALE_SPRITE and 1 or 0 end})
end

-- Runs work in a coroutine that is resumed by the answered function, once a
-- frame, until that gives true and what work returned.
function Link.job(work)
  local thread=coroutine.create(work)
  return function()
    local ok,value=coroutine.resume(thread)
    if not ok then error(debug.traceback(thread,value),0) end
    if coroutine.status(thread)=="dead" then return true,value end
  end
end

return Link
