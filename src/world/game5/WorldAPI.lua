-- Both Black hosts expose detached snapshots of the active adventure.
local UnifiedWorld=require("src.mods.UnifiedWorld")
local WorldAPI={}

function WorldAPI.supports(name)
  if name=="current" or name=="party" then return true end
  return false,"not available on Black"
end

function WorldAPI.new(source)
  local facade={}
  for _,name in ipairs(UnifiedWorld.METHODS) do
    facade[name]=function()
      local supported,why=WorldAPI.supports(name)
      if not supported then return nil,name.." is "..why end
      local game=source
      if type(source)=="function" then game=source() end
      if not game then return nil,"no game" end
      if name=="party" then return require("src.world.game5.Records").party(game) end
      return require("src.core.game5.Lifecycle").current(game)
    end
  end
  return facade
end

return WorldAPI
