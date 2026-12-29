-- Optional local activity. The grid and its rules are specific to this
-- port. The cartridge provides the names, Dream Ball, icons, menus and
-- sounds, and runs the actual encounter in the Entree Forest.
local Dream={}
local C=require("src.core.game5.native.Client").bind()
local bit=require("bit")
local floor=math.floor

-- A local selection from the game's forest table, a/2/2/7. Each is a
-- base form with its own field figure. The core validates invitations
-- independently in native/black/dream.inc.
Dream.areas={
  {name="Pleasant Forest",ids={19,29,32,43,69,102,114,133,161,179,187,234,261,263,270,273,300,399,403,417}},
  {name="Windswept Sky",ids={16,21,41,83,84,142,163,165,177,193,198,207,225,227,276,278,333,396,425,441}},
  {name="Sparkling Sea",ids={72,79,86,90,98,116,118,120,129,131,138,140,147,170,194,211,222,223,341,418}},
  {name="Spooky Manor",ids={52,63,92,96,122,167,200,202,209,228,238,280,302,303,315,353,355,358,434,442}},
  {name="Rugged Mountain",ids={27,37,56,66,74,77,81,104,111,218,231,236,240,246,304,307,328,331,359,449}},
  {name="Icy Cave",ids={50,95,100,124,215,220,299,337,338,343,345,347,361,363,374,408,410,436,443,459}},
  {name="Dream Park",ids={10,13,23,25,35,39,46,48,54,58,60,108,113,115,123,127,128,175,190,216}},
}

local function shuffle(list,random)
  for i=#list,2,-1 do
    local j=random(i)
    list[i],list[j]=list[j],list[i]
  end
end

local function navigate(page,menu)
  local key=menu.key
  local count=#page.view+1
  if key=="b" or key=="a" and page.index==count then menu:pop()
  elseif key=="up" then page.index=(page.index-2)%count+1
  elseif key=="down" then page.index=page.index%count+1
  elseif key=="a" then return page.index end
end

-- Negative choices identify Berries in the native request. Each of the
-- eight garden beds draws six of eight cards from the Bag's berry pocket.
local function name(game,id)
  return id<0 and game.text:get(54,-id) or game.text:get(70,id)
end

local function beds(game)
  local list={}
  for first=149,212,8 do
    local ids={}
    for i=1,8 do ids[i]=-(first+i-1) end
    local left=name(game,ids[1]):gsub(" Berry$","")
    local right=name(game,ids[8]):gsub(" Berry$","")
    list[#list+1]={name=left.." - "..right,ids=ids}
  end
  return list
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

local Board={}
Board.__index=Board

function Dream.board(game,menu,area,random)
  random=random or love.math.random
  local pool={unpack(area.ids)}
  shuffle(pool,random)
  local cards,ids={},{}
  for i=1,6 do
    ids[i]=pool[i]
    cards[i],cards[i+6]=pool[i],pool[i]
  end
  shuffle(cards,random)
  return setmetatable({game=game,menu=menu,title="DREAM MATCH",view=cards,garden=ids[1]<0,
    ids=ids,index=1,matched={},pairs=0,turns=0},Board)
end

function Board:clearMiss()
  if self.missUntil and self.game.time>=self.missUntil then
    self.first,self.second,self.missUntil=nil,nil,nil
  end
end

function Board:update()
  local menu,key=self.menu,self.menu.key
  if key=="b" then return menu:pop() end
  if self.pairs==6 then
    if key=="a" then
      menu:pop()
      choose(self.game,menu,self.ids)
    end
    return
  end
  self:clearMiss()
  local index=self.index
  if key=="left" or key=="right" then
    local row=4*floor((index-1)/4)
    self.index=row+(index-1+(key=="left" and -1 or 1))%4+1
  elseif key=="up" or key=="down" then
    self.index=(index-1+(key=="up" and -4 or 4))%12+1
  elseif key=="a" and not self.missUntil and not self.matched[index] and self.first~=index then
    if not self.first then
      self.first=index
    else
      self.turns=self.turns+1
      if self.view[self.first]==self.view[index] then
        self.matched[self.first],self.matched[index]=true,true
        self.pairs=self.pairs+1
        self.first=nil
      else
        self.second=index
        self.missUntil=self.game.time+0.85
      end
    end
  end
end

function Board:dreamTap(x,y)
  if y>=168 and x>=184 then return self.menu:action("x") end
  if self.pairs==6 then
    if y>=168 and x<112 then self.menu:action("z") end
  elseif x>=0 and x<256 and y>=24 and y<144 then
    self.index=floor((y-24)/40)*4+floor(x/64)+1
    self.menu:action("z")
  end
end

-- arm9/poke_tool_ext.c POKE_TOOL_CalcIconPalette selects the low nibble
-- per default icon in the IRBO table at 0x0209E474 (ARM9 at 0x02004000).
-- The full runtime already extracts the image from the player's dump.
local function loadArt(game,ids)
  local Art=require("src.core.game4.UiArt")
  local rom=assert(io.open(game.native.paths.data.."/arm9_dec.bin","rb"))
  rom:seek("set",0x9a474)
  local palettes=rom:read(494)
  -- arm9/file_util.c item_gfx_member on IRBO, up to Dream Ball #576.
  rom:seek("set",0x9ab6c)
  local tableData=rom:read(577*4)
  rom:close()
  local function item(id)
    local a,b,c,d=tableData:byte(4*id+1,4*id+4)
    return Art.tiles(game.cart,"a/0/2/5",a+256*b,c+256*d,4,4)
  end
  local images={icons={},cards={}}
  for _,id in ipairs(ids) do
    local frames={}
    if id<0 then
      frames[0]=item(-id)
    else
      for k=0,1 do
        frames[k]=Art.tiles(game.cart,"a/0/0/7",id*2+7,0,4,4,
          {palette=palettes:byte(id+1)%16,first=k*16})
      end
    end
    images.icons[id]=frames
  end
  images.ball=item(576)
  for bank=0,1 do
    local tiles={}
    for i=0,8 do tiles[i]=Art.tiles(game.cart,"a/0/8/3",32,31,1,1,{first=i,palette=bank}) end
    local canvas=love.graphics.newCanvas(64,40,{dpiscale=1})
    canvas:setFilter("nearest","nearest")
    love.graphics.push("all")
    love.graphics.setCanvas(canvas)
    love.graphics.origin()
    love.graphics.clear(0,0,0,0)
    love.graphics.setColor(1,1,1,1)
    for y=0,4 do
      for x=0,7 do
        local tile=(y==0 and 0 or y==4 and 6 or 3)+(x==0 and 0 or x==7 and 2 or 1)
        love.graphics.draw(tiles[tile],8*x,8*y)
      end
    end
    love.graphics.pop()
    images.cards[bank]=canvas
  end
  return images
end

local text={color={1,1,1},shadow={0.12,0.12,0.18}}
local center={color=text.color,shadow=text.shadow,align="center"}
function Board:drawDream()
  self:clearMiss()
  local game,g=self.game,love.graphics
  local ui,small=game.options,game.small
  ui:drawHeader(self.title)
  if not self.images then self.images=loadArt(game,self.ids) end
  local a=self.images
  local complete=self.pairs==6
  small:draw("Pairs   "..self.pairs.." / 6",190,6,text)
  for i,id in ipairs(self.view) do
    local x,y=(i-1)%4*64,24+floor((i-1)/4)*40
    local selected=not complete and i==self.index
    local matched=self.matched[i]
    local open=matched or i==self.first or i==self.second
    g.setColor(1,1,1,1)
    g.draw(a.cards[selected and 0 or 1],x,y)
    if open then
      if self.garden then g.draw(a.icons[id][0],x+20,y+8)
      else
        local frame=(selected or complete) and floor(game.time*3)%2 or 0
        g.draw(a.icons[id][frame],x+16,y+2)
      end
      if matched then small:draw("♪",x+46,y+6,text) end
    else
      g.draw(a.ball,x+20,y+8)
    end
  end
  g.draw(ui.blurb,0,144)
  local hint=complete and (self.garden and "All six pairs! Pick a Berry." or "All six pairs! Choose one visitor.")
    or self.missUntil and "Try again!"
    or self.first and "Find a match for "..name(game,self.view[self.first]).."."
    or "Turn over two cards to find a pair."
  small:draw(hint,128,150,center)
  if complete then ui.buttons:draw(self.garden and "Pick" or "Invite",0,168,112,true)
  else small:draw("Turns   "..self.turns,8,174,text) end
  ui.buttons:draw(game.text:get(9,66),184,168,72,false,true)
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
