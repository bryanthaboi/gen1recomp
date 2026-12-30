-- Columns are in ../Maps.lua. tools/heartgold_maps.py wrote the rows.
return {
  open=true,
  -- The six areas are the player's own choice, and so is what stands on them.
  edit=function(world,p)
    if type(p.safari)=="table" then require("src.core.game4.safari.Zone").arrange(world,p) end
  end,
  rows={
    [173]={"Safari Zone Gate",227,39,167,119,380,135,1158,227,7,4,6,false,"ios",0,4,2,8,8},
    [174]={"Safari Zone Gate",0,19,168,116,377,133,1158,227,3,0,0,false,"bftios",0,2,0,0,8},
    [343]={"Safari Zone",197,75,0,139,399,3,1034,202,7,4,0,false,"t",0,3,0,0,8},
    [344]={"Safari Zone",198,75,0,139,399,3,1034,202,7,4,0,false,"t",0,3,0,0,8},
    [345]={"Safari Zone",199,75,0,139,399,3,1034,202,7,4,0,false,"t",0,3,0,0,8},
    [346]={"Safari Zone",200,75,0,139,399,3,1034,202,7,4,0,false,"t",0,3,0,0,8},
    [347]={"Safari Zone",201,75,0,139,399,3,1034,202,7,4,0,false,"t",0,3,0,0,8},
    [348]={"Safari Zone",202,75,0,139,399,3,1034,202,7,4,0,false,"t",0,3,0,0,8},
    [349]={"Safari Zone",203,75,0,139,399,3,1034,202,7,4,0,false,"t",0,3,0,0,8},
    [350]={"Safari Zone",204,75,0,139,399,3,1034,202,7,4,0,false,"t",0,3,0,0,8},
    [351]={"Safari Zone",205,75,0,139,399,3,1034,202,7,4,0,false,"t",0,3,0,0,8},
    [352]={"Safari Zone",206,75,0,139,399,3,1034,202,7,4,0,false,"t",0,3,0,0,8},
    [353]={"Safari Zone",207,75,0,139,399,3,1034,202,7,4,0,false,"t",0,3,0,0,8},
    [354]={"Safari Zone",208,75,0,139,399,3,1034,202,7,4,0,false,"t",0,3,0,0,8},
    [355]={"Safari Zone",209,75,0,139,399,3,1034,202,7,4,0,false,"t",0,3,0,0,8},
    [356]={"Safari Zone",210,75,0,139,399,3,1034,202,7,4,0,false,"t",0,3,0,0,8},
    [357]={"Safari Zone Entrance",212,75,314,120,381,3,1159,202,9,0,0,91,"btos",0,2,0,0,8},
    [534]={"Safari Zone Gate Pokémon Center 1F",73,26,486,117,378,134,1063,227,9,4,6,false,"ios",0,4,2,9,8},
    [535]={"Safari Zone Gate Pokémon Center B1F",77,26,487,118,379,3,1063,227,9,4,6,false,"ios",0,4,2,9,8},
  },
}
