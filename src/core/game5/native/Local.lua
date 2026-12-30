-- Two independent Black cartridges share one local DS wireless channel.
-- One receives the player's input. Both advance once per tick, including
-- while a dialogue on the other console is awaiting a response.
local Client=require("src.core.game5.native.Client")
local ModSave=require("src.core.game5.ModSave")
local bit=require("bit")
local C=Client.bind()
local Local={}

local function release(core)
  core:close()
  for _,image in ipairs(core.screens) do image:release() end
end

local function partner(game)
  local fs=love.filesystem
  local path="saves/black/partner"
  assert(fs.createDirectory(path),"Could not create the partner profile.")
  local p=game.native.paths
  local root=fs.getSaveDirectory().."/"..path
  return Client.new({core=p.core,lib=p.lib,profile=root,data=p.data,log=root.."/session.log"},
    {love.image.newImageData(256,192),love.image.newImageData(256,192)})
end

local function exchange(game)
  game.native,game.peer=game.peer,game.native
  game.player=3-game.player
  ModSave.switch(game)
  game.paths,game.screens=game.native.paths,game.native.screens
  game.slot=game.native.frame.slot
  game.dirty=true
  game:clearInput()
  game.audio:flush()
  game:applyAudio()
  game:syncMode()
  game.loading=game.native.frame.frame==0
  game:notice(("Player %d    F8 to switch"):format(game.player))
end

function Local.request(game)
  if game.localAction or Local.saving(game) or game.request or game.loading then return end
  if not game.peer and not (game:quickSaveAllowed() or game:atTitleMenu()) then
    game:notice("Start local play in the field or title menu.")
    return
  end
  game.localAction="switch"
  game:clearInput()
end

local function safe(f)
  if bit.band(f.flags,C.BLACK_WRITING)~=0 or f.save_status==1 then return false end
  if bit.band(f.flags,C.BLACK_IN_GAME)==0 then return true end
  return bit.band(f.flags,C.BLACK_FREE)~=0 and bit.band(f.flags,
    bit.bor(C.BLACK_SPECIAL_MAP,C.BLACK_EVENT,C.BLACK_WRITING,C.BLACK_MOVING,C.BLACK_X_MENU))==0
end

function Local.finish(game)
  if not game.peer or game.localAction or Local.saving(game) or game.request or game.loading then
    game.closeTime=nil
    return
  end
  if not safe(game.native.frame) or not safe(game.peer.frame) then
    game.closeTime=nil
    return game:notice("Leave the activity on both screens first.")
  end
  if not game.closeTime then
    game:notice("F9 again to close Player 2 without saving.")
    game.hintTime,game.closeTime=3,3
    return
  end
  game.localAction="close"
  game:clearInput()
end

function Local.apply(game)
  local action=game.localAction
  game.localAction=nil
  if not action or Local.saving(game) or game.request or game.loading then return end
  if action=="close" then
    if not safe(game.native.frame) or not safe(game.peer.frame) then return end
    if game.player==2 then exchange(game) end
    Local.release(game)
    game.native.input.radio_size=0
    game:notice("Player 2 closed.")
    return
  end
  if not game.peer then
    local ok,other=pcall(partner,game)
    if not ok then
      print("Black local play: "..tostring(other))
      return game:notice("Cannot open the Player 2 profile.")
    end
    game.peer,game.player=other,1
  end
  exchange(game)
end

function Local.release(game)
  if game.peer then release(game.peer) end
  game.peer,game.player=nil,nil
end

function Local.send(game,draw)
  local active,other=game.native,game.peer
  other.input.flags=draw and C.BLACK_VIDEO or 0
  other.input.buttons=0
  other.input.zoom=active.input.zoom
  other:link(active)
  active:link(other)
  return other:send()
end

function Local.saving(game)
  local f=game.peer and game.peer.frame
  return game.saving or f and (f.save_status==1 or bit.band(f.flags,C.BLACK_WRITING)~=0)
end

return Local
