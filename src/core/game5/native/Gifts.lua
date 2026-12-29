-- Optional, locally generated event cards. These enter the same album
-- and use the same deliveryman as a dropped .pgf. No plot flags, party
-- slots, PC boxes or inventory entries are written by this module.
local Gifts={}

-- Aletheia: ov021/scrcmd_pokemon_fld_types.h names the Liberty Pass
-- item and event. arm9/save_event.c defines the encounter conditions
-- for the other events. The local Pokémon card numbers are our own.
Gifts.events={
  {name="Liberty Pass",place="Liberty Pier",id=0x7fe,item=574},
  {name="Celebi",place="Castelia",id=0x7c0,species=251,level=50,met=30010,origin=7},
  {name="Raikou",place="Lostlorn",id=0x7c1,species=243,level=30,met=30012,origin=7,shiny=true},
  {name="Entei",place="Lostlorn",id=0x7c2,species=244,level=30,met=30012,origin=7,shiny=true},
  {name="Suicune",place="Lostlorn",id=0x7c3,species=245,level=30,met=30012,origin=7,shiny=true},
  {name="Keldeo",place="Moor of Icirrus",id=0x7c4,species=647,level=15},
  {name="Meloetta",place="Castelia",id=0x7c5,species=648,level=15},
  {name="Genesect",place="P2 Laboratory",id=0x7c6,species=649,level=15},
  {name="Shaymin",place="Lacunosa",id=0x7c7,species=492,level=30},
  -- The shrine requires both roamers. Offer only the other edition's partner.
  {name="Thundurus",place="Abundant Shrine",id=0x7c8,species=642,level=40,origin=20},
}
local tornadus={name="Tornadus",place="Abundant Shrine",id=0x7c8,species=641,level=40,origin=21}

local function eventFor(index,version)
  local event=assert(Gifts.events[index])
  if version=="white" and event.species==642 then return tornadus end
  return event
end

-- The first 0x5D bytes of a Pokémon card match ov010/GiftMon.
-- Leave names, moves, IVs, nature and owner to the game.
function Gifts.card(index,version)
  local event=eventFor(index,version)
  local data={}
  for i=1,204 do data[i]=0 end
  local function byte(at,v) data[at+1]=v end
  local function word(at,v)
    byte(at,v%256)
    byte(at+1,math.floor(v/256))
  end
  if event.item then
    word(0,event.item)
    byte(0xb3,2)
  else
    byte(0x04,event.origin or 0)
    word(0x0e,16) -- Cherish Ball
    word(0x1a,event.species)
    word(0x1e,0xffff)
    byte(0x34,255)
    -- Same value the courier uses for random gender. The album also
    -- reads this byte directly when choosing an icon on the cartridge.
    byte(0x35,2)
    byte(0x37,event.shiny and 2 or 0)
    word(0x3a,event.met or 30001)
    for i=0x43,0x48 do byte(i,255) end
    word(0x4a,0xffff)
    byte(0x5a,255)
    byte(0x5b,event.level)
    byte(0xb3,1)
  end
  local title="Local event - "..event.name
  for i=1,#title do word(0x60+2*(i-1),title:byte(i)) end
  word(0x60+2*#title,0xffff)
  word(0xb0,event.id)
  return string.char(unpack(data))
end

local function number(s,i)
  return s:byte(i+1)+256*s:byte(i+2)
end
function Gifts.valid(s)
  if type(s)~="string" or #s~=204 or number(s,0xb0)>=2048 then return false end
  local kind=s:byte(0xb4)
  if kind==1 then
    local species=number(s,0x1a)
    -- Both the album preview and the courier build a Pokémon from the
    -- card. Reject bad archive indices before adding it to the save.
    for offset=0x12,0x18,2 do
      if number(s,offset)>559 then return false end
    end
    local nature,gender=s:byte(0x35,0x36)
    if (nature>24 and nature~=255) or (gender>2 and gender~=255) then return false end
    return species>0 and species<=649 and s:byte(0x5c)<=100 and number(s,0x10)<=626
      and number(s,0x1e)~=0 and number(s,0x4a)~=0 and s:byte(0x37)<=4
      and (s:byte(0x38)<=2 or number(s,8)~=0 or number(s,10)~=0)
  elseif kind==2 or kind==3 then
    local n=number(s,0)
    return kind==2 and n>=1 and n<=626 or kind==3 and n>=0x21 and n<=0x26
  end
  return false
end

function Gifts.open(game,menu)
  local page={title="LOCAL EVENTS",index=1,view={}}
  local version=game.version or game.cart and game.cart.version
  for i=1,#Gifts.events do
    local event=eventFor(i,version)
    page.view[i]={label=event.name,right=event.place}
  end
  function page:update()
    local key=menu.key
    local count=#self.view+1
    if key=="b" or key=="a" and self.index==count then return menu:pop() end
    if key=="up" then self.index=(self.index-2)%count+1
    elseif key=="down" then self.index=self.index%count+1
    elseif key=="a" then
      local choice=self.index
      self.footer="Add "..self.view[choice].label.." card?"
      local ChoiceBox=require("src.ui.ChoiceBox")
      menu:push(ChoiceBox.new(menu.pages[1].game,function(yes)
        if not yes then return end
        game:closeRecomp()
        game:receiveCard(Gifts.card(choice,version))
      end,{defaultNo=true}))
    end
  end
  menu:push(page)
end

return Gifts
