-- Slot-local background overrides. Files are fixed-size Nintendo DS graphics.
-- The cartridge still draws both the C-Gear and the Pokédex, and owns its
-- own settings. Nothing here opens the .sav for writing.
local Skins={}
local bit=require("bit")
local C=require("src.core.game5.native.Client").bind()
local band,bxor,floor=bit.band,bit.bxor,math.floor
local formats={
  gear={name="C-Gear",ext=".cgb",size=0x2600,palette=0x1fe0,colors=16},
  dex={name="Pokédex",ext=".pds",size=0x6200,palette=0x6000,colors=256},
}
local extensions={cgb="gear",cgbw="gear",cgb2="gear",pds="dex",psk="dex"}

local function word(s,i)
  local a,b=s:byte(i+1,i+2)
  return a+256*b
end

local function pack(v)
  return string.char(v%256,floor(v/256))
end

-- Matches GF_STANDARD_CalcCrc16 in the cartridge.
local function checksum(s)
  local crc=0xffff
  for i=1,#s do
    crc=bxor(crc,s:byte(i)*256)
    for _=1,8 do
      crc=band(bxor(crc*2,crc>=0x8000 and 0x1021 or 0),0xffff)
    end
  end
  return pack(crc)
end

-- In BW the C-Gear allocates fifteen rows of seventeen adjacent tiles
-- starting at row five, and uses palette 10. A compact, zero-based
-- tilemap can also be converted without changing any pixel or flip bits.
local function gearMap(s)
  local compact=true
  local native=true
  for i=0x2000,0x25fe,2 do
    local entry=word(s,i)
    local tile=entry%1024
    local palette=floor(entry/4096)
    if palette~=10 and palette~=0 then return end
    if palette~=10 or tile%32>=17 or tile<160 or tile>=640 then native=false end
    if tile>=255 then compact=false end
  end
  if native then return s end
  if not compact then return end
  local out={s:sub(1,0x2000)}
  for i=0x2000,0x25fe,2 do
    local entry=word(s,i)
    local t=entry%1024
    out[#out+1]=pack(0xa0a0+band(entry,0xc00)+floor(t/17)*32+t%17)
  end
  return table.concat(out)
end

function Skins.prepare(kind,raw)
  local f=formats[kind]
  if not f or type(raw)~="string" then return end
  local size=f.size
  if #raw==size+2 then
    if raw:sub(-2)~=checksum(raw:sub(1,size)) then return end
  elseif kind=="dex" and #raw==size+4 then
    if raw:sub(-4)~="\1\0\0\0" then return end
  elseif #raw~=size then return end
  local s=raw:sub(1,size)
  local nonzero=false
  for i=0,f.colors-1 do
    local v=word(s,f.palette+2*i)
    if v>=0x8000 then return end
    if v>0 then nonzero=true end
  end
  if not nonzero then return end
  if kind=="gear" then s=gearMap(s) end
  return s and s..checksum(s)
end

local function target(player,kind)
  local n=player.frame.slot
  if n<1 then return end
  local path=player.paths.profile.."/saves/"..(n==1 and "pokeblack.sav" or "slots/save"..n..".sav")
  local save=io.open(path,"rb")
  if not save then return end
  save:close()
  return path..formats[kind].ext
end

local function replace(path,bytes)
  if not bytes then return os.remove(path) end
  -- Same-directory rename preserves the existing override on a failed write.
  local tmp=path..".new"
  local file=io.open(tmp,"wbx")
  if not file then return nil end
  local written=file:write(bytes)
  local closed=file:close()
  if written and closed and os.rename(tmp,path) then return true end
  os.remove(tmp)
end

local function install(game,change)
  game:closeRecomp()
  if game.native~=change.player or not game:quickSaveAllowed() or
     target(game.native,change.kind)~=change.path then
    return game:notice("Return to the same save first.")
  end
  if not replace(change.path,change.bytes) then return game:notice("Skin change failed.") end
  game:notice(change.kind=="gear" and "Reopen the field to see the C-Gear." or "Reopen the Pokédex to see the skin.")
end

local ink={color={1,1,1},shadow={0.12,0.12,0.18},align="center"}

-- Render only the background layer, before the game adds panels or text.
local function image(change)
  local f,s=formats[change.kind],change.bytes
  local colors={}
  for i=0,f.colors-1 do
    local v=word(s,f.palette+2*i)
    colors[i]={v%32/31,floor(v/32)%32/31,floor(v/1024)%32/31,1}
  end
  local pixels=love.image.newImageData(256,192)
  for t=0,767 do
    local tile,h,v=t,false,false
    if change.kind=="gear" then
      local entry=word(s,0x2000+2*t)
      tile=(floor((entry%1024)/32)-5)*17+entry%32
      h,v=band(entry,1024)~=0,band(entry,2048)~=0
    end
    for y=0,7 do
      for x=0,7 do
        local u,w=h and 7-x or x,v and 7-y or y
        local pair=s:byte(tile*32+4*w+floor(u/2)+1)
        local p=u%2==0 and pair%16 or floor(pair/16)
        pixels:setPixel(t%32*8+x,floor(t/32)*8+y,unpack(colors[p]))
      end
    end
  end
  local img=love.graphics.newImage(pixels)
  pixels:release()
  img:setFilter("nearest","nearest")
  return img
end

function Skins.preview(game,menu)
  local change=game.pendingSkin
  game.pendingSkin=nil
  if not change or game.native~=change.player or target(game.native,change.kind)~=change.path then return end
  local page={title=formats[change.kind].name.." SKIN",index=2,view={{label="Yes"},{label="No"}}}
  function page:update()
    local key=menu.key
    if key=="left" or key=="up" then self.index=1
    elseif key=="right" or key=="down" then self.index=2
    elseif key=="b" or key=="a" and self.index==2 then game:closeRecomp()
    elseif key=="a" then install(game,change) end
  end
  function page:dreamTap(x,y)
    if y<168 then return end
    if x<80 then self.index=1 elseif x>=176 then self.index=2 else return end
    menu:action("z")
  end
  function page:drawDream()
    local ui=game.options
    ui:drawHeader(self.title)
    game.small:draw("Save "..change.player.frame.slot,220,6,ink)
    self.picture=self.picture or image(change)
    love.graphics.setColor(1,1,1,1)
    love.graphics.draw(self.picture,32,24,0,0.75,0.75)
    ui.buttons:draw("Yes",0,168,80,self.index==1)
    ui.buttons:draw("No",176,168,80,self.index==2)
    game.small:draw("Use skin?",128,174,ink)
  end
  menu:push(page)
end

local function readDrop(file,kind)
  local size=file:getSize()
  if size<formats[kind].size or size>formats[kind].size+4 then return end
  local bytes=file:read(size)
  if type(bytes)=="string" and #bytes==size then return Skins.prepare(kind,bytes) end
end

function Skins.drop(game,file)
  local name=file:getFilename() or ""
  local kind=extensions[name:lower():match("%.([%w]+)$")]
  if not kind then return false end
  if not game:quickSaveAllowed() or game.pendingSkin or game.pendingMenu or
     band(game.native.frame.flags,C.BLACK_CGEAR)==0 then
    game:notice("Stand in the field with the C-Gear.")
    return true
  end
  local path=target(game.native,kind)
  if not path then game:notice("Save the game first.") return true end
  local ok,bytes=pcall(readDrop,file,kind)
  if not ok or not bytes then game:notice("Invalid "..formats[kind].name.." skin.") return true end
  game.pendingSkin={kind=kind,path=path,player=game.native,bytes=bytes}
  game:openRecomp()
  if not game.pendingMenu then game.pendingSkin=nil end
  return true
end

function Skins.open(game,menu)
  local page={title="LOCAL SKINS",index=1,view={}}
  for i,kind in ipairs({"gear","dex"}) do
    local path=target(game.native,kind)
    local file=path and io.open(path,"rb")
    if file then file:close() end
    page.view[i]={label=formats[kind].name,right=file and "Restore" or "Original",kind=kind,path=path,exists=file~=nil}
  end
  function page:drawDream()
    menu.skin.draw(menu,{title=self.title,index=self.index,footer="Tap the C-Gear logo to change shapes."},self.view,1)
    game.small:draw("Drop a .cgb or .pds in the field.",128,82,ink)
    game.small:draw("Choose Restore for the original.",128,100,ink)
    game.small:draw("Applies to this save slot only.",128,118,ink)
  end
  function page:update()
    local key=menu.key
    if key=="b" or key=="a" and self.index==3 then return menu:pop() end
    if key=="up" then self.index=(self.index-2)%3+1
    elseif key=="down" then self.index=self.index%3+1
    elseif key=="a" then
      local row=self.view[self.index]
      if not row.exists then return end
      self.footer="Restore "..row.label.."?"
      local change={path=row.path,kind=row.kind,player=game.native}
      menu:push(require("src.ui.ChoiceBox").new(menu.pages[1].game,function(yes)
        if yes then install(game,change) end
      end,{defaultNo=true}))
    end
  end
  menu:push(page)
end

return Skins
