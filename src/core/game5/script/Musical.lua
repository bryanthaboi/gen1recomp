-- The lobby script selects the performer and branches on the result.
-- Only the activity knows which outfits are available in the cartridge.
local Musical={}
local function activity()
  return require("src.core.game5.activities.Musical")
end
local function checked(value,err)
  assert(value~=nil,err or "missing Musical data")
  return value
end
function Musical.prepare(s)
  local api=activity()
  assert(api.available and api.select and api.dress,"missing Musical activity")
  s.canDress=checked(api.available(s.g.cart,s.g.player))
end

function Musical.install(C)
  C[0x16b]=function(s)
    local mode,a,b,c=s:word(),s:word(),s:word(),s:word()
    assert(s.canDress~=nil and a==0 and b==0 and c==0,"unsupported Musical setup")
    if mode==0 then s.practice=true
    elseif mode==1 and s.practice then s.practice=nil
    else error("unsupported Musical mode "..mode) end
  end
  C[0x169]=function(s)
    local kind,arg,dest=s:byte(),s:word(),s:word()
    assert(s.practice and arg==0,"unsupported Musical query "..kind)
    if kind==11 then s:write(dest,s.canDress and 1 or 0)
    elseif kind==13 then s:write(dest,assert(s.dressed,"missing dress result"))
    else error("unsupported Musical query "..kind) end
  end
  C[0x16e]=function(s)
    local accepted,slot=s:word(),s:word()
    assert(s.practice and s.canDress,"unexpected performer selection")
    local index=checked(activity().select(s.g))
    if index then
      assert(s.g.player.party[index],"invalid performer")
      s:write(slot,index-1)
    end
    s:write(accepted,index and 1 or 0)
  end
  C[0x168]=function(s)
    local index=s:value()+1
    assert(s.practice and s.app and s.g.player.party[index],"invalid performer")
    s.dressed=checked(activity().dress(s.g,index))
    assert(s.dressed==0 or s.dressed==1,"invalid dress result")
  end
end
return Musical
