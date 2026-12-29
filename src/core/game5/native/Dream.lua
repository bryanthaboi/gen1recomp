-- Optional local activity. The grid and its rules are specific to this
-- port. The cartridge provides the names, Dream Ball, icons, menus and
-- sounds, and runs the actual encounter in the Entree Forest.
local Dream={}
local C=require("src.core.game5.native.Client").bind()
local bit=require("bit")

local Match=require("src.core.game5.offline.Dream")
local name,beds=Match.name,Match.beds
Dream.areas=Match.areas

local function navigate(page,menu)
  local key=menu.key
  local count=#page.view+1
  if key=="b" or key=="a" and page.index==count then menu:pop()
  elseif key=="up" then page.index=(page.index-2)%count+1
  elseif key=="down" then page.index=page.index%count+1
  elseif key=="a" then return page.index end
end

local function choose(game,menu,ids)
  local garden=ids[1]<0
  local page={title=garden and "PICK BERRIES" or "INVITE ONE",index=1,view={}}
  for i,id in ipairs(ids) do
    page.view[i]={label=name(game,id),right=garden and "× 3" or "Invite"}
  end
  function page:update()
    local pick=navigate(self,menu)
    if not pick then return end
    self.footer=garden and ("Send 3 "..game.text:get(280,-ids[pick]).."?")
      or ("Invite "..self.view[pick].label.."?")
    local ChoiceBox=require("src.ui.ChoiceBox")
    menu:push(ChoiceBox.new(menu.pages[1].game,function(yes)
      if not yes then return end
      game:closeRecomp()
      if not game:quickSaveAllowed() then return game:notice("Return to the field first.") end
      local player=game.native
      player.dreamChoice={ids=ids,slot=player.frame.slot,connection=player.handle}
      player.input.dream_species=ids[pick]
      game.request=C.BLACK_DREAM
    end,{defaultNo=true}))
  end
  menu:push(page)
end

-- arm9/poke_tool_ext.c POKE_TOOL_CalcIconPalette selects the low nibble
-- per default icon in the IRBO table at 0x0209E474 (ARM9 at 0x02004000).
-- The full runtime already extracts the image from the player's dump.
local function tables(game)
  local rom=assert(io.open(game.native.paths.data.."/arm9_dec.bin","rb"))
  rom:seek("set",0x9a474)
  local palettes=rom:read(494)
  -- arm9/file_util.c item_gfx_member on IRBO, up to Dream Ball #576.
  rom:seek("set",0x9ab6c)
  local tableData=rom:read(577*4)
  rom:close()
  return palettes,tableData
end

local center={color={1,1,1},shadow={0.12,0.12,0.18},align="center"}
function Dream.board(game,menu,area,random)
  return Match.board(game,menu,area,random,choose,tables)
end

local function selectArea(game,menu,garden)
  local areas=garden and beds(game) or Dream.areas
  local page={title=garden and "BERRY GARDEN" or "HABITATS",index=1,view={}}
  for i,area in ipairs(areas) do page.view[i]={label=area.name,right="Play"} end
  function page:update()
    local pick=navigate(self,menu)
    if pick then menu:push(Dream.board(game,menu,areas[pick])) end
  end
  menu:push(page)
end

local directions={
  {"Match six pairs. Invite one Pokémon.",
   "Save and open Wireless on the C-Gear.",
   "Walk north from the Entralink.",
   "Use the Dream Ball in the forest."},
  {"Match six pairs. Send three Berries.",
   "Save and open Wireless on the C-Gear.",
   "Enter the Entralink. Talk to the boy",
   "left of the forest entrance."},
}

function Dream.open(game,menu)
  local player=game.native
  if bit.band(player.frame.flags,C.BLACK_CGEAR)==0 then
    game:closeRecomp()
    return game:notice("Get the C-Gear from Fennel first.")
  end
  local retry=player.dreamChoice
  player.dreamChoice=nil
  if retry and retry.slot==player.frame.slot and rawequal(retry.connection,player.handle) then
    return choose(game,menu,retry.ids)
  end
  local page={title="DREAM WORLD",index=1,view={
    {label="Forest visitor",right="Invite"},
    {label="Berry Garden",right="Harvest"},
  }}
  function page:drawDream()
    -- Let the normal Options page draw the two buttons and the Back key.
    -- The unoccupied three rows hold pickup directions for this activity.
    local help=directions[self.index]
    menu.skin.draw(menu,{title=self.title,index=self.index,footer=help and help[1]},self.view,1)
    if help then
      for i=2,4 do game.small:draw(help[i],128,82+18*(i-2),center) end
    end
  end
  function page:update()
    local pick=navigate(self,menu)
    if pick then selectArea(game,menu,pick==2) end
  end
  menu:push(page)
end

local errors={
  [-1]="That visitor is unavailable.",
  [-2]="Get the C-Gear from Fennel first.",
  [-3]="Save first, then reopen Dream World.",
  [-4]="Dream World unavailable here.",
  [-5]="A Game Sync session is in progress.",
  [-6]="Already there. Reopen to choose again.",
  [-7]="Make room in the Entree Forest first.",
  [-8]="Already sent. Pick another Berry.",
  [-9]="Collect your Berries in Entralink.",
}
function Dream.result(game,status)
  if status~=-3 and status~=-6 and status~=-7 and status~=-8 and status~=-9 then game.native.dreamChoice=nil end
  if status>0x10000 then game:notice("Save, then see the Entralink boy.")
  elseif status>0 then game:notice("Save, then visit the Entree Forest.")
  else game:notice(errors[status] or "Invitation failed.") end
  game.hintTime=5
end

return Dream
