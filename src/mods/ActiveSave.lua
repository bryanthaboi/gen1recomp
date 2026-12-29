-- The save table of the adventure being played, or nil. On Gen 1 to 3 that is
-- game.save. On HeartGold game.save is the method that writes the save, and
-- src/core/game4/State.lua says which adventure is open. There is none on the
-- title. Full Black exposes only the mod companion for the active console.
return function(game)
  if type(game) ~= "table" then return nil end
  if type(game.save) == "table" then return game.save end
  if type(game.modSaveContext) == "function" then return game:modSaveContext() end
  local adopted = game.adopted
  return type(adopted) == "table" and adopted.player or nil
end
