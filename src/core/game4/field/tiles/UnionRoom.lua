-- The panel in the Union Room. It has no warp of its own: whoever comes back
-- to it leaves for the place they came from.
local Movement=require("src.core.game4.field.Movement")
local UnionRoom=require("src.core.game4.field.UnionRoom")
local panel=103

local function walking(hero,ticks) hero.frame=Movement.pose(ticks,8,1) end

return {
  step=function(world,p,dir,attr)
    if p.map~=UnionRoom.map or attr%256~=panel then return end
    local x=p.x+(dir=="left" and -1 or dir=="right" and 1 or 0)
    local z=p.z+(dir=="up" and -1 or dir=="down" and 1 or 0)
    return {x=x,z=z,ticks=8,pose=walking}
  end,
  arrive=function(game,dest)
    if dest.map~=UnionRoom.map then return end
    -- Nobody brings their partner along.
    game.follower=nil
    if dest.x==UnionRoom.x and dest.z==UnionRoom.z then UnionRoom.leave(game) end
  end,
}
