-- Optional cartridge activities have their own page. Keep all of the
-- shared settings, including their order, identical to HeartGold.
local OptionsMenu=require("src.ui.OptionsMenu")
local ChoiceBox=require("src.ui.ChoiceBox")
local Transfer=require("src.core.game5.native.Transfer")
local C=require("src.core.game5.native.Client").bind()
local Unova={}

function Unova.attach(game,menu)
  local root=menu:top()
  local rows={}
  local function add(id,label,right,activate)
    rows[#rows+1]={id=id,label=label,right=right,activate=activate}
  end
  -- Inspect the field before the overlay pauses it. Game:closeRecomp
  -- releases it again before handing a request to the native worker.
  local field=game:quickSaveAllowed()
  if Transfer.ready(game) then
    add("localDonor","LOCAL DONOR","Connect",function()
      game:closeRecomp()
      Transfer.request(game)
    end)
  end
  if field then
    add("localEvents","LOCAL EVENTS","Cards",function()
      require("src.core.game5.native.Gifts").open(game,menu)
    end)
  end
  if game.peer or field or game:atTitleMenu() then
    add("localPlay","LOCAL PLAY",game.peer and "Switch" or "Start",function()
      game:closeRecomp()
      require("src.core.game5.native.Local").request(game)
    end)
  end
  if field and require("bit").band(game.native.frame.flags,C.BLACK_CGEAR)~=0 then
    add("dreamWorld","DREAM WORLD","Local",function()
      require("src.core.game5.native.Dream").open(game,menu)
    end)
    add("skins","SKINS","Local",function()
      require("src.core.game5.native.Skins").open(game,menu)
    end)
  end
  add("returnToLauncher","RETURN TO LAUNCHER",game.android and "" or "F10",function(host)
    local page=menu:top()
    page.footer=game.peer and "Leave both without saving?" or "Leave without saving?"
    menu:push(ChoiceBox.new(host,function(yes)
      page.footer=nil
      if yes then game:leave(true) end
    end,{defaultNo=true}))
  end)
  root.shortcut=function()
    local page=OptionsMenu.new(root.game,{rows=rows})
    page.title="UNOVA"
    menu:push(page)
  end
end

return Unova
