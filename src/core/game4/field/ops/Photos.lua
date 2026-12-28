-- Cameron and the photo album: 615 to 618. The scripts are black already when
-- the camera starts, and show the field again themselves.
-- Reference: pokeheartgold's field_take_photo.c.
local Travel = require("src.core.game4.field.Travel")
-- Loaded when needed: a whole screen, with everything it draws with.
local function album() return require("src.core.game4.PhotoAlbum") end

-- FieldTask_TakePhoto ends with a warp to where the player stood. The people
-- of the map start afresh, and its transition script runs again.
local function comeBack(s)
  local p, game, partner = s.p, s.game, s.game.follower
  local surfing, id = p.travel == "surf", s.object and s.object.id
  p.y = nil
  game:place()
  -- The original leaves a swimmer on foot in the water. Nobody would get out.
  -- As with every warp, only the song of the water goes on, not a ride's.
  if surfing then p.travel = "surf"; Travel.music(game) end
  -- The one who was spoken to is another record now.
  s.object = id and game.world:object(p.map, id) or nil
  -- The Pokémon is back in its place beside the player, and no banner names
  -- a map that was never left.
  if partner and not p.travel then
    game.follower = {x=partner.x, z=partner.z, y=partner.y, dir=partner.dir,
      facing=partner.facing, turned=partner.turned, hidden=partner.hidden}
  end
  game.areaTimer = 0
end

return {ops={
  [615]={"CameronPhoto", "h", run=function(s, id)
    s:flush()
    if not album().take(s.game, id) then return end
    coroutine.yield("wait", 0)
    comeBack(s)
  end},
  [616]={"CountSavedPhotos", "h", run=function(s, var) s:set(var, album().count(s.p)) end},
  [617]={"OpenPhotoAlbum", "", run=function(s)
    s:flush()
    album().open(s.game)
    coroutine.yield("wait", 0)
    Travel.music(s.game)
  end},
  [618]={"PhotoAlbumIsFull", "h", run=function(s, var) s:set(var, album().full(s.p)) end},
}}
