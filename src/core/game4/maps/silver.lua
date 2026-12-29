-- Columns are in ../Maps.lua. tools/heartgold_maps.py wrote the rows.
local Silver={
  open=true,
  rows={
    [32]={"Route 28",0,10,29,223,468,371,1085,176,3,0,0,105,"bftiosk",0,2,0,0,12},
    [90]={"Mt. Silver",0,10,87,949,722,636,1085,137,3,0,0,85,"bftios",0,1,0,0,9},
    [122]={"Mt. Silver Cave 1F",265,80,119,105,366,3,1078,219,4,0,9,86,"brtios",0,3,25,8,10},
    [459]={"Mt. Silver Cave",266,96,413,139,399,3,1078,219,4,0,5,89,"ftios",0,3,25,8,10},
    [460]={"Mt. Silver Cave",267,102,414,139,399,3,1078,219,4,0,4,87,"bftios",0,3,25,8,10},
    [461]={"Mt. Silver Cave",268,80,415,139,399,3,1078,219,4,0,10,88,"brtios",0,3,25,8,10},
    [462]={"Mt. Silver Cave",269,80,416,106,367,3,1078,219,4,0,10,79,"brtios",0,3,25,8,10},
    [463]={"Mt. Silver Cave 2F",270,80,417,139,399,3,1078,219,4,0,9,80,"brtios",0,3,25,8,10},
    [464]={"Mt. Silver Cave 3F",271,80,418,139,399,3,1078,219,4,0,9,81,"brtios",0,3,25,8,10},
    [465]={"Mt. Silver Cave",272,96,419,107,368,126,1001,219,4,0,5,false,"ftios",5,3,25,8,10},
    [510]={"Route 28 House",66,25,462,224,469,372,1085,176,9,4,6,false,"iosk",0,4,26,8,12},
    [514]={"Mt. Silver Pokémon Center 1F",73,26,466,950,723,637,1063,137,9,4,6,false,"ios",0,4,25,8,9},
    [515]={"Mt. Silver Pokémon Center B1F",77,26,467,951,724,3,1063,137,9,4,6,false,"ios",0,4,25,8,9},
  },
}

local SUMMIT,dust=465,8
local dates={["1/1"]=true,["1/31"]=true,["2/1"]=true,["2/29"]=true,["3/15"]=true,
  ["10/10"]=true,["12/3"]=true,["12/31"]=true}

-- On a few dates diamond dust glitters over the Summit instead of the snow
-- (DiamondDustDates). That is decided on the way in, and Red's battle then
-- goes without its hail.
function Silver.edit()
  local now=os.date("*t")
  require("src.core.game4.Maps").all[SUMMIT].weather=dates[now.month.."/"..now.day] and dust
    or Silver.rows[SUMMIT][15]
end

return Silver
