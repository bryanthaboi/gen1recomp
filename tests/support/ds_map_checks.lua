return function(T, D, S, version, edit)
  local Maps = require("DSMaps")
  local DSSave = require("src.save_convert.ds.DSSave")
  local SaveData = require("src.core.SaveData")
  local four = D.gen4(S)
  local kept = S.save
  local function replace(save) S.save, S.revision, S.dsCheck = save, S.revision + 1, nil end
  replace(assert(DSSave.import(assert(DSSave.export(SaveData.decode(SaveData.encode(S.save)), version)), version)))
  local list = Maps.list(S)
  T.check(#list > 400, "every map with a walking grid is listed")
  local center = list.byId[four and 158 or 8]
  S.mapId = center.label
  local ok, map = Maps.preview(S)
  T.check(ok, "a Pokémon Center has a grid")
  local spot
  for y = 0, map.heightCells - 1 do
    for x = 0, map.widthCells - 1 do
      if not spot and map:kindAt(x, y) == "floor" and not map:warpAtCell(x, y) then spot = { cx = x, cy = y } end
    end
  end
  S.mapClickCell = { cx = 0, cy = 0 }
  T.check(not Maps.setPlayer(S), "nobody can be put in a wall")
  S.mapClickCell = spot
  S.undoStack = {}
  edit("moving the player", function() return Maps.setPlayer(S) end)
  T.eq(#S.undoStack, 1, "in one step")
  local label, x, y = Maps.player(S)
  T.check(label == center.label and x == spot.cx and y == spot.cy, "the player is where the cell was")
  edit("the heal spot", function() return Maps.setHeal(S) end)
  T.eq(Maps.actions(S)[2].value, center.label, "the last heal is that Center")
  local back = assert(DSSave.import(assert(DSSave.export(S.save, version)), version))
  replace(back)
  local again, bx, by = Maps.player(S)
  T.check(again == label and bx == x and by == y, "a cartridge save keeps the place")
  T.eq(Maps.actions(S)[2].value, center.label, "and the heal spot")
  local door
  for _, warp in ipairs(map.def.warps) do door = door or Maps.follow(S, { def = warp }) end
  T.check(door and list.byLabel[door], "a door leads to a listed map")
  S.mapId, S.mapClickCell = nil, nil
  replace(kept)
end
