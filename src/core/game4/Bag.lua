-- The Bag (src/application/bag). It is walked as a grid, with the eight tabs
-- above it and CANCEL below. With one screen two of the three rows fit above
-- the description, and the trainer is only there for empty pockets.
local ItemList = require("src.core.game4.ItemList")
local DSMenus = require("src.mods.DSMenus")
local DSMechanics = require("src.mods.DSMechanics")
local Inventory = require("src.core.game4.Inventory")
local Actors = require("src.core.game4.Actors")
local Art = require("src.core.game4.UiArt")
local Joints = require("src.core.game4.title.Joints")
local Materials = require("src.core.game4.title.Materials")
local Dialogue = require("src.core.game4.Dialogue")
local Font = require("src.core.game4.Font")
local Forms = require("src.core.game4.Forms")
local FormChange = require("src.core.game4.FormChange")
local Nitro = require("src.core.game4.Nitro")
local Hud = require("src.core.game4.Hud")
local Input = require("src.core.Input")
local TextSpeed = require("src.core.game4.TextSpeed")
local Screen = require("src.core.game4.mail.Screen")
local SweetScent = require("src.core.game4.field.SweetScent")
local Treat = require("src.core.game4.field.Treat")
local Widgets = require("src.core.game4.battle.Widgets")
local Bag = {}
local Sound = require("src.core.game4.field.Sound")
local Travel = require("src.core.game4.field.Travel")
local Fishing = require("src.core.game4.field.Fishing")
local Unown = require("src.core.game4.Unown")
local Handing = require("src.core.game4.mail.Handing")
local Letter = require("src.core.game4.mail.Letter")
local Roster = require("src.core.game4.battle.Roster")
local Rules = require("src.core.game4.battle.Rules")
local Pots = require("src.core.game4.mail.Pots")
local Registered = require("src.core.game4.field.Registered")
local Aprijuice = require("src.core.game4.Aprijuice")
local Toss = require("src.core.game4.Toss")
Bag.__index = Bag
local path = "a/0/1/5"
-- The Bag goes on once for every other frame of the screen.
local rate = 30
-- SEQ_SE_DP_CARD2, _BOX03 and _REGI.
local sprayed, stuck, register = 1535, 1523, 1603
local honey, box, lookup = 94, 468, 502
-- What the items do: the numbers of the labels in the message bank.
-- L and R turn the pockets, see Game4:update.
Bag.allKeys = true
local USE, TRASH, REGISTER, GIVE, WALK, CANCEL, CHECK, DESELECT, MOVE, STOP = 0, 1, 2, 3, 6, 8, 16, 18, 75, 128
local format = {
  {"VertexPosition","float",3}, {"VertexTexCoord","float",2}, {"VertexColor","byte",4},
}
local shader = [[
  #ifdef VERTEX
  uniform vec4 angles;
  uniform vec2 camera;
  uniform vec4 glow;
  vec4 position(mat4 tp, vec4 p) {
    p.xyz = (p.xyz - glow.xyz) * glow.w + glow.xyz;
    float x = p.x*angles.w - p.z*angles.z;
    float y = p.y + camera.y;
    float z = p.x*angles.z + p.z*angles.w;
    float d = camera.x - z*angles.y - y*angles.x;
    vec2 screen = vec2(x, z*angles.x - y*angles.y);
    // gCameraSetup uses a 0x0A01 half angle in DS angular units.
    vec4 clip = tp * vec4(vec2(128.0,96.0)*d + screen*(96.0/tan(2561.0*3.14159265/32768.0)), 0.0, d);
    clip.z = d - 120.0;
    return clip;
  }
  #endif
  #ifdef PIXEL
  uniform float scrollU;
  vec4 effect(vec4 color, Image tex, vec2 uv, vec2 px) {
    vec4 pixel = Texel(tex,uv+vec2(scrollU,0.0))*color;
    if (pixel.a == 0.0) discard;
    return pixel;
  }
  #endif
]]

-- gCameraTweenKeys. Pitch and yaw use DS angle units. Distance and
-- vertical placement are in model units. Each turn takes seven frames.
local male = {
  {4478,26393,340,-37}, {8057,18472,228,-46}, {3969,30742,335,-48}, {-885,22050,182,-69},
  {6271,29991,203,-60}, {6018,29722,297,-54}, {5248,37403,210,-70}, {-1415,35871,340,-32},
}
local female = {
  {4990,14368,294,-45}, {5758,7968,268,-40}, {5758,24088,212,-48}, {3716,6686,340,-40},
  {-384,12834,198,-51}, {4997,33046,200,-61}, {3715,29215,214,-42}, {-1415,20509,340,-32},
}

-- Bake the first pose for Lyra's bag, the ground shadow, and each
-- pocket's highlight. Repeated vertices share the original position.
local function transform(m, vertices)
  for i, p in ipairs(vertices) do
    local v = {0,0,0,p[4],p[5],p[6],p[7],p[8],1}
    for j = 0,2 do
      local k=4*j
      v[j+1] = p[1]*m[k+1] + p[2]*m[k+2] + p[3]*m[k+3] + m[k+4]
    end
    vertices[i] = v
  end
end

local function trainer(cart, lyra)
  local data = cart:member(path, lyra and 74 or 55)
  local set = Nitro.textures(data)
  local tracks, effects = {}, {}
  for i=1,8 do tracks[i]=Joints.new(cart:member(path,(lyra and 83 or 64)+i)) end
  effects.uv=Materials.textureAnimation(cart:member(path,lyra and 92 or 73))
  -- The model draws the eight pocket materials in mesh order. The
  -- texture-pattern tracks (57..64 and 76..83) switch just one material
  -- from texture 1 to 2 for the current pocket.
  local pockets = lyra and {0,3,1,6,2,5,7,4,8} or {1,6,3,5,7,4,2,8}
  local meshes, selections = {}, {}
  local function texture(name,tex,palette)
    local image = set.images[name]
    if not image then
      local pixels = love.image.newImageData(tex.width,tex.height,"rgba8",Nitro.pixels(set,tex,palette))
      image = love.graphics.newImage(pixels)
      pixels:release()
      image:setFilter("nearest","nearest")
      image:setWrap("repeat","repeat")
      set.images[name] = image
    end
    return image
  end
  Nitro.model(data, set, function(mat, tex, palette, vertices, node)
    local id=node.index
    local effect=id>=1 and id<=8
    if node.index ~= 0 then
      transform(tracks[effect and id or 1]:sample(0,id),vertices)
    end
    local image = texture(mat.texture,tex,palette)
    local mesh = love.graphics.newMesh(format,vertices,"triangles","static")
    mesh:setTexture(image)
    if effect then
      effects[id]={mesh=mesh,track=tracks[id]}
      return
    end
    meshes[#meshes+1] = mesh
    local p = pockets[#meshes]
    if p and p~=0 then
      local name = mat.texture:gsub("%.1$", ".2")
      selections[p] = {mesh=mesh, normal=image, active=texture(name,set.textures[name],set.palettes[name.."_pl"])}
    end
  end, {nodes=true})
  selections[1].mesh:setTexture(selections[1].active)
  return meshes, selections, effects
end

-- src/application/bag/bag_app_display.c:127,407,448
local function inks(cart)
  local c=Widgets.colors(cart,path,8)
  local function ink(color,shadow,align) return {color=c[48+color],shadow=c[48+shadow],align=align} end
  return {item=ink(1,2),price=ink(1,2,"right"),white=ink(15,14),centered=ink(15,14,"center"),number=ink(15,14,"right"),
    page=ink(15,1),right=ink(15,1,"right")}
end
function Bag.new(cart, player, onClose, recipient)
  local g, lyra = love.graphics, player.sprite == Actors.female
  local messages = Dialogue.new(cart)
  local self = setmetatable({
    cart=cart, player=player, onClose=onClose, pocket=1, elapsed=0, font=Font.new(cart), inks=inks(cart),
    tabs={}, labels={}, footer={}, views=lyra and female or male,
    recipient=recipient, messages=messages, items=Inventory.list(player,1), selection=1,
    grid=g.newQuad(0,36,256,77,256,192),
    slots={}, hud=Hud.new(cart), places={}, ui=Widgets.new(cart),
    words=setmetatable({cart=cart,player=player,hud={},art={},fonts={}},Screen),
    card=g.newQuad(0,36,128,40,256,192),
    highlight=Art.cell(cart,path,51,49,10,47,9), target=Art.cell(cart,path,51,49,20,47,9),
    vacant=Art.cell(cart,path,51,49,40,47,9), dropped=Art.cell(cart,path,51,49,41,47,9),
    handle=Art.cell(cart,path,51,49,19,47,9),
    actionButton=Art.cell(cart,path,51,49,22,47,8), actionLit=Art.cell(cart,path,51,49,22,47,9),
    lastPage=Art.cell(cart,path,51,49,12,47,8), lastLit=Art.cell(cart,path,51,49,12,47,9),
    nextPage=Art.cell(cart,path,51,49,13,47,8), nextLit=Art.cell(cart,path,51,49,13,47,9),
    actionCursor=Art.cell(cart,path,51,49,23,47,9),
    shader=g.newShader(shader),
    backdrop=Art.screen(cart,path,7,lyra and 93 or 94,8,{opaque=true}),
    panel=Art.screen(cart,path,7,54,8),
    description=g.newQuad(0,141,256,51,256,192),
    top=g.newQuad(0,0,256,32,256,192),
    bottom=g.newQuad(0,160,256,32,256,192),
    cancel=Art.cell(cart,path,51,49,16,47,8), cancelLit=Art.cell(cart,path,51,49,16,47,9), cancelText=messages:message(10,8),
    cursor=Art.cell(cart,path,51,49,8,47,9), cancelCursor=Art.cell(cart,path,51,49,17,47,9),
  },Bag)
  for i=1,8 do
    self.labels[i] = messages:message(10,119+i,nil,true)
    self.tabs[i] = {
      Art.cell(cart,path,51,49,i-1,48,i-1),
      Art.cell(cart,path,51,49,i-1,48,i+7),
    }
  end
  self.model, self.selections, self.effects = trainer(cart, lyra)
  self.camera = self.views[1]
  return self
end

-- The Bag of the PC has no letters: nothing stored can hold one.
local function hidden(self,i)
  return self.picked and i~=self.pocket or i==6 and self.recipient and not self.owner
end

-- Six slots make a page, or four with one screen.
local function pageSize(self) return self.game and self.game.dualScreen and 6 or 4 end
local function slotOf(self)
  local size=pageSize(self)
  local at=(self.selection or 1)-1
  return at%size+1, math.floor(at/size), size
end
local function pages(self) return math.max(1,math.ceil(#(self.items or {})/pageSize(self))) end

-- Every pocket stays at its page. The cursor keeps the slot it is on, even if
-- there is nothing.
local function land(self,page,slot)
  self.selection=math.max(0,math.min(page,pages(self)-1))*pageSize(self)+slot
end
local function remember(self)
  self.places=self.places or {}
  self.places[self.pocket]=self.selection
  if self.place then self.place.pocket=self.pocket end
end

function Bag:select(i)
  if hidden(self,i) then return end
  if i ~= self.pocket then
    remember(self)
    local slot,_,size=slotOf(self)
    Sound.effect(self,Sound.select)
    local old, new = self.selections[self.pocket], self.selections[i]
    old.mesh:setTexture(old.normal)
    new.mesh:setTexture(new.active)
    self.from, self.pocket, self.elapsed = self.camera, i, 0
    self.items = Inventory.list(self.player or {},i)
    land(self,math.floor(((self.places[i] or 1)-1)/size),slot)
    remember(self)
  end
end

-- Opens at a pocket, where that one was left.
local function enter(self,pocket)
  if pocket~=self.pocket then
    local old,new=self.selections[self.pocket],self.selections[pocket]
    old.mesh:setTexture(old.normal)
    new.mesh:setTexture(new.active)
    self.pocket,self.items,self.camera=pocket,Inventory.list(self.player,pocket),self.views[pocket]
  end
  local size,at=pageSize(self),self.places[pocket] or 1
  land(self,math.floor((at-1)/size),(at-1)%size+1)
end

-- All the pockets are remembered as long as the game runs. The Bag has to know
-- the game for that.
function Bag:recall()
  local place=self.game.bagPlace or {pocket=1,at={}}
  self.game.bagPlace=place
  self.places,self.place=place.at,place
  enter(self,place.pocket)
end

-- The Berry Pots show one pocket alone. picked gets the item that is chosen.
function Bag:pick(pocket, picked)
  enter(self,pocket)
  self.picked=picked
end

-- After something is used up, the last page may be another one.
local function refresh(self)
  self.items = Inventory.list(self.player,self.pocket)
  local slot,page=slotOf(self)
  land(self,page,slot)
end

local function name(self,record)
  return record.nickname or self.messages:message(237,record.species)
end

-- Out of the menu of an item and back to the list.
local function leave(self)
  self.actions,self.question,self.resolve,self.notice,self.chosen,self.toss=nil,nil,nil,nil,nil,nil
  self.narrow,self.words.prompt=nil,nil
  self.words:show()
end

-- A message is up letter by letter, and a page more after each button. Before
-- the Bag has run for a frame nothing waits.
local function typing(self)
  local message=self.running and self.words.message
  return message and message.shown and message.shown<#message.text
end
local function turn(self)
  local page=table.remove(self.pages,1)
  local text=page.text
  self.words:show(text,self.narrow and 18 or 27)
  self.words.message.shown=page.from
  text=text:gsub("%s+"," "):gsub("^ ",""):gsub(" $","")
  if self.resolve and #self.pages==0 then
    self.notice,self.question=nil,text
    self.words.prompt={x=200,y=48,no=false,lit=true}
  else self.notice=text end
end
local function speak(self,bank,id,values)
  self.pages={}
  local kept=""
  for text,stop in self.messages:message(bank,id,values,true):gmatch("([^\r\f]+)([\r\f]?)") do
    self.pages[#self.pages+1]={text=kept..text,from=#kept}
    -- Some only scroll up by a line.
    kept=stop=="\f" and text:match("[^\n]*$").."\n" or ""
  end
  turn(self)
end

-- after comes once the player has read it, instead of the list.
function Bag:tell(bank,id,values,after)
  self.actions,self.after=nil,after
  speak(self,bank,id,values)
end
local tell=Bag.tell
local function own(self,id,record)
  if record.field==false then return tell(self,40,37,self.player.name) end
  local result,texts=DSMechanics.useItem(id,{})
  if result=="consumed" then Inventory.remove(self.player,id,1) end
  if result then Roster.sync(self.player) end
  if #texts==0 then
    if not result then return tell(self,40,37,self.player.name) end
    leave(self)
    return refresh(self)
  end
  self.actions,self.after,self.pages=nil,result and function()
    leave(self)
    refresh(self)
  end or nil,{}
  for i,text in ipairs(texts) do self.pages[i]={text=text,from=0} end
  turn(self)
end
local function ask(self,bank,id,values,resolve)
  self.actions,self.resolve=nil,resolve
  speak(self,bank,id,values)
end

-- A touched or chosen button lights up for four frames, and two more pass.
local lit,lasts=4,6
function Bag:flashing(button,action,length)
  if not self.running then return action() end
  self.flash={button=button,ticks=0,action=action,lasts=length}
end
local flash=Bag.flashing
function Bag:glows(button) return self.flash and self.flash.button==button and self.flash.ticks<lit end
local glows=Bag.glows

-- From a Box, whose Pokémon get it right here. The party menu has scenes for
-- it (Handing.lua, FormChange.lua).
local function give(self,id,record)
  local function done() return self.onClose() end
  if record.egg then return tell(self,300,120) end
  if id==Forms.GRISEOUS_ORB and record.species~=487 then
    return tell(self,25,55,Inventory.name(self.cart,id),done)
  end
  local mon,item=name(self,record),Inventory.name(self.cart,id)
  local function transfer()
    local old=record.item
    if old and Inventory.space(self.player,old)<1 then return tell(self,300,84) end
    if not Inventory.remove(self.player,id) then return leave(self) end
    if old then Inventory.add(self.player,old) end
    record.item=id
    Forms.held(self.cart,record)
    refresh(self)
    if old then return tell(self,300,85,{mon,Inventory.name(self.cart,old),item},done) end
    tell(self,300,107,{mon,item},done)
  end
  if not record.item then return transfer() end
  ask(self,300,79,{mon,Inventory.name(self.cart,record.item)},function(yes)
    if yes then transfer() else leave(self) end
  end)
end

-- One goes at once, more after the player has said how many. Then the Bag asks.
local function toss(self,id)
  local text,have=self.messages,Inventory.count(self.player,id)
  local function throw(count)
    local words={text:message(count>1 and 224 or 222,id),tostring(count)}
    ask(self,10,55,words,function(yes)
      if not yes then return leave(self) end
      tell(self,10,54,words,function()
        Inventory.remove(self.player,id,count)
        leave(self)
        refresh(self)
      end)
    end)
  end
  self.actions=nil
  if have==1 then return throw(1) end
  self.toss=Toss.new(self,have,function(count)
    if count then return throw(count) end
    leave(self)
  end)
end

-- For half of what a shop takes. The money is there when all is said.
local function sell(self,id)
  local text,p,have=self.messages,self.player,Inventory.count(self.player,id)
  local each=math.floor(Inventory.price(self.cart,id)/2)
  self.chosen=id
  if each==0 or Inventory.kept(self.cart,id) then return tell(self,10,76,Inventory.name(self.cart,id)) end
  self.narrow=true
  local function offer(count)
    ask(self,10,78,tostring(count*each),function(yes)
      self.narrow=nil
      if not yes then return leave(self) end
      tell(self,10,79,{text:message(count>1 and 224 or 222,id),tostring(count*each)},function()
        leave(self)
        refresh(self)
      end)
      self.finish=function()
        Sound.effect(self,register)
        p.money=math.min(999999,(p.money or 3000)+count*each)
        Inventory.remove(p,id,count)
      end
      if not self.running then self:finished() end
    end)
  end
  self.toss=Toss.new(self,math.min(99,have),function(count)
    if count then return offer(count) end
    self.narrow=nil
    leave(self)
  end,each)
  if have==1 then
    self.toss.over=true
    return offer(1)
  end
  -- It stays up while the player chooses how many.
  tell(self,10,77,Inventory.name(self.cart,id))
  self.notice=nil
end
function Bag:finished()
  local finish=self.finish
  self.finish=nil
  if finish then finish() end
end

local function drop(self)
  Inventory.place(self.player,self.moving,self.selection)
  self.moving=nil
  leave(self)
  refresh(self)
end
local function putBack(self)
  for i,id in ipairs(self.items) do if id==self.moving then self.selection=i end end
  self.moving=nil
  leave(self)
end

-- Everybody is shown to pick who it is for. The next time the cursor is on
-- the same one, as long as the Bag is open.
local function toParty(self,action,id)
  local p=self.player
  if not p.party or #p.party==0 then return tell(self,300,101) end
  local function close() self.party=nil end
  local function done()
    refresh(self)
    remember(self)
  end
  leave(self)
  local party
  party=require("src.core.game4.Party").new(self.cart,p,function()
    self.partySlot=nil
    close()
  end,function(index)
    self.partySlot=index
    if action==USE then return Treat.start(party,id,close,done) end
    local by=FormChange.concerns(id,p.party[index]) and FormChange or Handing
    by.give(party,id,function() close();done() end)
  end,action==GIVE and 32 or Inventory.move(id) and not DSMechanics.itemEffect(id) and 34 or 33,action==USE and id or nil)
  party.audio,party.game,party.refuseEggs=self.audio,self.game,true
  if self.partySlot and p.party[self.partySlot] then party.cursor=self.partySlot end
  self.party=party
  if action==USE and Treat.alone(id) then return Treat.start(party,id,close,done) end
  if self.single and p.party[self.single.slot] then
    party.cursor=self.single.slot
    party.onTarget(party.cursor)
  end
end

-- A machine says what is in it first.
local function boot(self,id)
  tell(self,10,Inventory.hidden(id) and 60 or 59,nil,function()
    ask(self,10,61,self.messages:message(750,Inventory.move(id)),function(yes)
      if yes then toParty(self,USE,id) else leave(self) end
    end)
  end)
end

-- The menus are put away for something in the field.
local function outside(self)
  self.onClose()
  self.game.menu=nil
end

local function run(self,id)
  local p,game=self.player,self.game
  local record=DSMechanics.itemEffect(id)
  if record then
    if record.needsTarget and record.field~=false then return toParty(self,USE,id) end
    return own(self,id,record)
  end
  local kind=ItemList.base(id)
  -- A key item does what its base does.
  if Inventory.pocket(id)==8 then id=kind end
  if game then
    -- These come back to the Bag.
    if id==470 then leave(self);return Pots.open(game,function() refresh(self) end) end
    if id==437 then leave(self);return require("src.core.game4.PalPad").open(game) end
    if id==465 then leave(self);return require("src.core.game4.recorder.App").open(game) end
    if id==471 then leave(self);return require("src.core.game4.field.Dowsing").start(game) end
    if id==box then leave(self);return Aprijuice.open(game) end
    if id==466 then
      leave(self)
      self.party=FormChange.flower(game,function() self.party=nil end)
      return
    end
  end
  if Unown.use(self,kind) then
    if not self.notice then leave(self) end
    return
  end
  if Inventory.move(id) then return boot(self,id) end
  if Inventory.forParty(self.cart,id) then return toParty(self,USE,id) end
  if id==lookup then return tell(self,10,Registered.gameBoy(self.audio,self.cart) and 104 or 105) end
  local bank,line,values=Registered.inside(p,id)
  if bank then return tell(self,bank,line,values) end
  local rod=Fishing.rods[id]
  if (id==Travel.item or rod) and game then
    bank,line=(rod and Fishing or Travel).refusal(game)
    if bank then return tell(self,bank,line,p.name) end
    outside(self)
    if rod then return Fishing.start(game,id) end
    return Travel.set(game,not Travel.riding(p) and "bike" or nil)
  end
  -- Honey works like Sweet Scent, without anybody who has the scent.
  if kind==honey and game then
    Inventory.remove(p,id)
    outside(self)
    return SweetScent.start(game)
  end
  local words={p.name,Inventory.name(self.cart,id)}
  -- The Black and the White Flute are heard until the next map, and stay.
  if kind==68 or kind==69 then
    p.flute=kind-67
    return tell(self,10,kind==68 and 65 or 64,words)
  end
  -- The Escape Rope: not with someone walking along, or dressed up as a Rocket.
  local flags=kind==78 and p.flags
  if flags and (flags["2401"] or flags["2409"]) then return tell(self,10,flags["2401"] and 118 or 119,p.name) end
  if Inventory.use(p,id,nil,self.cart) then
    if p.escapeRope then return self.onClose() end
    if kind==76 or kind==77 or kind==79 then Sound.effect(self,sprayed) end
    return tell(self,10,62,words,function()
      leave(self)
      refresh(self)
    end)
  end
  if (kind==76 or kind==77 or kind==79) and (p.repel or 0)>0 then return tell(self,10,63) end
  tell(self,40,37,p.name)
end

function Bag.usable(cart,id)
  local record=DSMechanics.itemEffect(id)
  if record then return record.field~=false end
  return Inventory.fieldUse(cart,id)~=0
end

local function use(self,id)
  local _,claimed=DSMenus.useItem(self.game,nil,id,self.player.party and self.player.party[self.partySlot],
    function(item) return run(self,item) end)
  if claimed then
    leave(self)
    refresh(self)
  end
end

local function activate(self,action)
  local id=self.chosen
  if not action then return end
  if action==CANCEL then return leave(self) end
  if self.picked then return self.picked(id) end
  if action==REGISTER then
    if not Registered.add(self.player,id) then return tell(self,10,103) end
    return leave(self)
  elseif action==DESELECT then
    Registered.remove(self.player,id)
    return leave(self)
  elseif action==TRASH then return toss(self,id)
  elseif action==MOVE then
    leave(self)
    self.moving=id
    return
  elseif action==CHECK then
    leave(self)
    return Letter.preview(self.game,id)
  elseif action==GIVE then return toParty(self,GIVE,id) end
  use(self,id)
end

-- The buttons are always in the same places: 1 is what the item does, 2
-- throws it away or gives it a button, 3 gives, 4 moves and 5 cancels
-- (gBagAppItemMenuNavTable). The cursor also goes to places with nothing.
local ways={{up=3,down=3,left=2,right=2},{up=4,down=4,left=1,right=1},{up=1,down=1,left=5,right=4},
  {up=2,down=2,left=3,right=5},{up=5,down=5,left=4,right=3}}
local spots={{48,144},{144,144},{48,176},{144,176}}
-- The left edge, the top, and the right and the lower one.
local touches={{0,128,94,160},{96,128,192,160},{0,160,94,192},{96,160,192,192},{192,168,256,192}}

local function open(self)
  local id=self.items and self.items[self.selection]
  if not id then return end
  Sound.effect(self,Sound.select)
  local cart=self.cart
  if self.selling then return sell(self,id) end
  if self.recipient then
    if not Inventory.holdable(cart,id) then return tell(self,10,47,Inventory.name(cart,id)) end
    -- The Boxes only want to know which one, and give it themselves.
    if self.taker then return self.taker(id) end
    if not self.owner then return give(self,id,self.recipient) end
    self.onClose()
    local by=FormChange.concerns(id,self.recipient) and FormChange or Handing
    return by.give(self.owner,id)
  end
  self.chosen,self.choice=id,1
  local line=43
  if self.picked then
    local fits=id>=95 and id<=98 or id>=149 and id<=212
    self.actions={fits and USE,false,false,false,CANCEL}
    if not fits then line=106 end
  else
    local first=(Inventory.fieldUse(cart,id)~=0 or DSMechanics.itemEffect(id)~=nil) and USE
    if first and ItemList.base(id)==Travel.item and Travel.riding(self.player) then first=WALK end
    if first and ItemList.base(id)==lookup and self.audio and self.audio.gameBoy then first=STOP end
    if self.pocket==6 then first=CHECK end
    local second=Inventory.disposable(cart,id) and TRASH
    if Registered.can(cart,id) then second=Registered.slot(self.player,id) and DESELECT or REGISTER end
    self.actions={first,second,Inventory.holdable(cart,id) and GIVE,Inventory.movable(id) and MOVE,CANCEL}
  end
  self.words:show(self.messages:message(10,line,Inventory.name(cart,id),true))
end

-- The way to the next page or the one before, round and round.
local function leaf(self,by)
  local n=pages(self)
  if n<2 then return end
  Sound.effect(self,Sound.select)
  local slot,page=slotOf(self)
  flash(self,by<0 and "before" or "after",function()
    land(self,(page+by)%n,slot)
    remember(self)
  end)
end

local function neighbor(self,to,by)
  repeat to=(to-1+by)%8+1 until not hidden(self,to)
  return to
end

-- Where the cursor goes from a slot, a tab (its number) or CANCEL.
local function walk(self,key)
  local slot,page,size=slotOf(self)
  local at,to=self.at,nil
  if at=="cancel" then
    if key=="up" then slot=size elseif key=="down" then to=self.pocket else return end
  elseif at then
    if key=="left" or key=="right" then
      to=neighbor(self,at,key=="left" and -1 or 1)
      if to==at then return end
    elseif at<=4 then slot=key=="up" and size-1 or 1
    elseif key=="up" then to="cancel" else slot=2 end
  elseif key=="up" then
    if slot>2 then slot=slot-2 else to=self.pocket end
  elseif key=="down" then
    if slot<=size-2 then slot=slot+2 else to=slot%2==1 and self.pocket or "cancel" end
  elseif key=="left" then
    if slot%2==1 then return leaf(self,-1) end
    slot=slot-1
  else
    if slot%2==0 then return leaf(self,1) end
    slot=slot+1
  end
  Sound.effect(self,Sound.select)
  self.at=to
  land(self,page,slot)
end

-- While an item is moved the tabs are gone, and the cursor turns the pages.
local function carry(self,key)
  local slot,page,size=slotOf(self)
  local to
  if self.at=="cancel" then
    if key=="up" then slot=size elseif key=="down" then slot=2 else return end
  elseif key=="up" then
    if slot>2 then slot=slot-2 elseif slot==1 then slot=size-1 else to="cancel" end
  elseif key=="down" then
    if slot<=size-2 then slot=slot+2 elseif slot%2==1 then slot=1 else to="cancel" end
  elseif key=="left" then
    if slot%2==1 then return leaf(self,-1) end
    slot=slot-1
  else
    if slot%2==0 then return leaf(self,1) end
    slot=slot+1
  end
  Sound.effect(self,Sound.select)
  self.at=to
  land(self,page,slot)
end

local function put(self)
  if not self.items[self.selection] then return Sound.effect(self,stuck) end
  Sound.effect(self,Sound.select)
  flash(self,"drop",function() drop(self) end,12)
end

local function cancel(self,action)
  Sound.effect(self,Sound.cancel)
  flash(self,"cancel",action)
end
local function close(self) return self.onClose() end

local function answer(self,yes)
  local prompt=self.words.prompt
  prompt.no=not yes
  Sound.effect(self,Screen.button)
  local resolve=self.resolve
  local function go()
    self.words.prompt,self.question,self.resolve=nil,nil,nil
    resolve(yes)
  end
  if not self.running then return go() end
  self.flash={button="answer",ticks=0,action=go}
end

local moves={up=true,down=true,left=true,right=true}
function Bag:keypressed(key)
  if self.party then return self.party:keypressed(key) end
  if self.flash or typing(self) then return end
  local back = key=="x" or key=="escape" or key=="backspace"
  local confirm = key=="z" or key=="return" or key=="space"
  if self.toss and not self.toss.over then return self.toss:keypressed(key) end
  if self.notice then
    if not (back or confirm) then return end
    if #(self.pages or {})>0 then return turn(self) end
    local after=self.after
    self.after=nil
    if after then return after() end
    return leave(self)
  elseif self.question then
    if back then answer(self,false)
    elseif confirm then answer(self,not self.words.prompt.no)
    elseif key=="up" or key=="down" then
      Sound.effect(self,Sound.select)
      self.words.prompt.no=not self.words.prompt.no
    end
  elseif self.actions then
    if back or confirm and self.choice==5 then cancel(self,function() leave(self) end)
    elseif confirm then
      local action=self.actions[self.choice]
      if not action then return end
      Sound.effect(self,Sound.select)
      flash(self,self.choice,function() activate(self,action) end)
    elseif moves[key] then
      local to=ways[self.choice][key]
      if to==self.choice then return end
      Sound.effect(self,Sound.select)
      self.choice=to
    end
  elseif self.moving then
    if back or confirm and self.at=="cancel" then
      self.at=nil
      cancel(self,function() putBack(self) end)
    elseif confirm then put(self)
    elseif moves[key] then carry(self,key) end
  elseif back or confirm and self.at=="cancel" then cancel(self,function() return close(self) end)
  elseif confirm then
    if self.at then return self:select(self.at) end
    open(self)
  elseif key=="l" or key=="r" then
    local to=neighbor(self,self.pocket,key=="l" and -1 or 1)
    if to==self.pocket then return end
    self:select(to)
    if type(self.at)=="number" and not self.recipient then self.at=to end
  elseif moves[key] then
    walk(self,key)
    remember(self)
  end
end

function Bag:mousepressed(x,y,button)
  if button ~= 1 or x<0 or y<0 or x>=512 or y>=384 then return end
  if self.party then return self.party:mousepressed(x,y,button) end
  if self.flash or typing(self) then return end
  x,y=x/2,y/2
  if self.toss and not self.toss.over then return self.toss:touch(x,y) end
  if self.notice then return self:keypressed("z") end
  if self.question then
    if x>=200 and x<248 and y>=48 and y<112 then answer(self,y<80) end
    return
  elseif self.actions then
    for i,spot in ipairs(touches) do
      if self.actions[i] and x>=spot[1] and x<spot[3] and y>=spot[2] and y<spot[4] then
        self.choice=i
        return self:keypressed("z")
      end
    end
    return
  end
  local _,page,size=slotOf(self)
  local top=size==6 and 36 or 32
  if y<32 then
    local to=math.floor(x/32)+1
    if self.moving or hidden(self,to) then return end
    if to==self.pocket then Sound.effect(self,Sound.select) else self:select(to) end
    if self.at then self.at=to end
  elseif y>=168 and x>=192 then
    return self:keypressed("x")
  elseif y>=168 then
    if x<80 then leaf(self,x<40 and -1 or 1) end
  elseif y>=top and y<top+20*size then
    local slot=math.floor(x/128)+2*math.floor((y-top)/40)+1
    if not self.items or not self.items[page*size+slot] then return end
    self.at,self.selection=nil,page*size+slot
    remember(self)
    if self.moving then put(self) else open(self) end
  end
end

function Bag.useOne(game,id,slot)
  local bag
  bag=Bag.new(game.cart,game.player,function()
    if game.menu==bag then game.menu,game.fieldPanel=nil,nil end
  end)
  bag.game,bag.audio,bag.single,bag.partySlot=game,game.audio,{slot=slot},slot
  enter(bag,Inventory.pocket(id))
  for i,one in ipairs(bag.items) do if one==id then bag.selection=i end end
  game.menu,game.fieldPanel=bag,true
  use(bag,id)
end

function Bag:update(dt)
  if self.party then return self.party:update(dt) end
  if self.single and not (self.actions or self.notice or self.question or self.game.battle) then return self.onClose() end
  self.running=true
  self.elapsed = self.elapsed + dt
  local message=self.words and self.words.message
  if message and message.shown then
    local quick=Input:isDown("a") or Input:isDown("b")
    local speed=quick and 180 or TextSpeed(self.player.settings)
    message.shown=math.min(#message.text,message.shown+speed*dt)
    if message.shown==#message.text then
      if self.finish then self:finished() end
    end
  end
  local spark=self.flash
  if spark then
    spark.ticks=spark.ticks+dt*rate
    if spark.button=="answer" then self.words.prompt.lit=math.floor(spark.ticks)%2==0 end
    if spark.ticks+1e-6>=(spark.button=="answer" and 4.5 or spark.lasts or lasts) then
      self.flash=nil
      if spark.action() then return end
    end
  end
  if not self.from then return end
  local t = math.min(1,self.elapsed*rate/7)
  local target = self.views[self.pocket]
  self.camera = {}
  for i=1,4 do self.camera[i] = self.from[i] + (target[i]-self.from[i])*t end
  if t==1 then self.from = nil end
end

-- The sheet with "HM" and the marks for the two buttons of key items.
local function marks(self)
  local g = love.graphics
  self.marks=self.marks or Art.tiles(self.cart,path,37,8,13,2,{palette=3})
  self.mark=self.mark or {g.newQuad(24,0,40,16,104,16),g.newQuad(64,0,40,16,104,16),[0]=g.newQuad(0,0,24,16,104,16)}
end
-- A TM has its number under the name, and an HM that and no count.
function Bag:drawNumber(id,x,y)
  local g = love.graphics
  local machine=Inventory.move(id)
  if not machine then return end
  local digits=self.ui.digits
  self.numbers=self.numbers or Art.tiles(self.cart,"a/0/1/6",5,Art.member(self.cart,path,8),23,1,{palette=3})
  local n=id-327
  if Inventory.hidden(id) then
    marks(self)
    g.draw(self.marks,self.mark[0],x,y)
    return g.draw(self.numbers,digits[id-419],x+24,y+5)
  end
  g.draw(self.numbers,digits[13],x,y+5)
  g.draw(self.numbers,digits[14],x+8,y+5)
  g.draw(self.numbers,digits[math.floor(n/10)],x+16,y+5)
  g.draw(self.numbers,digits[n%10],x+24,y+5)
end
-- asm/bag_app_data.s:346
local iconLeft,iconTop={[0]=6,8},{[0]=7,8,7}
-- src/application/bag/bag_app.c:681
local function label(self,id)
  local move=Inventory.move(id)
  return move and self.messages:message(750,move) or Inventory.name(self.cart,id)
end
-- src/application/bag/bag_app.c:2697
function Bag:moveFrames(count,held)
  local key=self.pocket*64+count*8+held
  self.frames=self.frames or {}
  self.frames[key]=self.frames[key] or Art.screen(self.cart,path,46,44,41,{bank=1-self.pocket,at=function(col,row)
    local slot=math.floor(col/16)+2*math.floor((row-6)/5)
    if held>=0 then
      local left,top=16*(held%2),4+5*math.floor(held/2)
      if col>=left and col<left+16 and row>=top and row<top+6 then
        return (held<2 and 24 or 27)*32+(row-top)*16+col-left
      end
    end
    return row>=6 and row<21 and slot>=count and 0 or nil
  end})
  return self.frames[key]
end
-- src/application/bag/bag_app_display.c:648
local function drawCursor(self,id,x,y)
  if not self.moving then return self.highlight(x,y) end
  local cell=id==nil and self.vacant or id==self.moving and self.highlight or self.target
  local spark=self.flash
  if spark and spark.button=="drop" and math.floor(spark.ticks/3)%2==0 then cell=self.dropped end
  cell(x,y)
end
function Bag:drawGrid(rows,y,caption)
  local g, font = love.graphics, self.font
  local first = math.floor((self.selection-1)/(2*rows))*2*rows+1
  -- src/application/bag/bag_app.c:2672
  self.slots[self.pocket]=self.slots[self.pocket] or Art.screen(self.cart,path,46,43,41,{bank=1-self.pocket})
  if self.moving then
    local held=-1
    for i=0,2*rows-1 do if self.items[first+i]==self.moving then held=i end end
    g.draw(self:moveFrames(math.min(2*rows,#self.items-first+1),held),g.newQuad(0,32,256,40*rows+8,256,192),0,y-4)
    for i=0,math.min(2*rows,#self.items-first+1)-1 do
      -- asm/bag_app_data.s:346
      if i~=held then self.handle(16+128*(i%2),y+12+40*math.floor(i/2)) end
    end
  end
  for i=0,2*rows-1 do
    local id = self.items[first+i]
    if id then
      local x,top = 128*(i%2), y+40*math.floor(i/2)
      if not self.moving then g.draw(self.slots[self.pocket],self.card,x,top) end
      local icon = Inventory.icon(self.cart,id)
      local column,row=i%2,math.floor(i/2)
      local moved=self.moving==nil or self.moving==id
      if icon and moved then g.draw(icon,x+iconLeft[column],top+iconTop[row]) end
      -- src/application/bag/bag_app_display.c:367
      font:draw(label(self,id),x+32,top+(moved and 4 or 20),self.inks.item)
      if moved then
        font:draw(caption(id),x+80,top+20,self.inks.item)
        g.setColor(1,1,1)
        self:drawNumber(id,x+32,top+20)
        local slot=self.pocket==8 and self.player and Registered.slot(self.player,id)
        if slot then
          marks(self)
          g.draw(self.marks,self.mark[slot],x+32,top+20)
        end
      end
      g.setColor(1,1,1)
      if first+i==self.selection and not self.at then drawCursor(self,id,x+48,top+20) end
    elseif first+i==self.selection and not self.at then
      drawCursor(self,nil,128*(i%2)+48,y+40*math.floor(i/2)+20)
    end
  end
end

-- What the upper screen says: about the chosen item, or about the pocket the
-- cursor points at. The item bank has the lines as they are meant to be.
function Bag:descriptionLines()
  if type(self.at)=="number" and not self.chosen then return self.labels[self.at] end
  local id=self.chosen or self.moving or self.at~="cancel" and self.items[self.selection]
  if not id then return "" end
  local lines=self.font:wrap(self.messages:message(221,id,nil,true) or "",232)
  return table.concat(lines,"\n",1,math.min(#lines,3))
end

-- While a machine is selected, its move stands above the description.
local band=104
local function drawMove(self,down)
  local g = love.graphics
  local text,font,ui,cart=self.messages,self.font,self.ui,self.cart
  local move=Rules.move(cart,Inventory.move(self.chosen),{})
  local function say(id,x,y,values) font:draw(text:message(10,id,values),x,band+y+down,self.inks.white) end
  local function number(n,least,x,y)
    if n<=least then say(25,x,y) else font:draw(tostring(n),x,band+y+down,self.inks.white) end
  end
  say(101,0,0)
  say(89,0,16)
  say(92,72,0)
  say(90,168,0)
  say(91,168,16)
  font:draw(tostring(cart:member("a/0/1/1",Inventory.move(self.chosen)):byte(7)),48+2*font:width("0"),band+16+down,self.inks.number)
  number(move.power,1,232,0)
  number(move.accuracy,0,232,16)
  g.setColor(1,1,1)
  ui:typeIcon(move.type,32,band+down)
  ui:categoryIcon(move.category,128,band+down)
end

local function drawPanel(self,down)
  local g = love.graphics
  local machine=self.chosen and not self.selling and Inventory.move(self.chosen)
  if machine then
    self.moveBand=self.moveBand or {Art.screen(self.cart,path,7,9,8),g.newQuad(0,100,256,41,256,192)}
    g.draw(self.moveBand[1],self.moveBand[2],0,100+(down and down+23 or 0))
    drawMove(self,down and down+23 or 0)
    if down then return end
  end
  g.draw(self.panel,self.description,0,141+(down or 0))
  self.font:draw(self:descriptionLines(),20,144+(down or 0),self.inks.white)
end

-- The sign stands in front of six places, whatever the number is.
function Bag:amount(id,n,x,y)
  local font,sign=self.font,self.messages:message(10,id,"",true)
  font:draw(sign,x,y,self.inks.item)
  font:draw(tostring(n),x+font:width(sign.."000000"),y,self.inks.price)
end

-- The one item that something is done with. Behind it are places for the menu,
-- for the number to throw away, or for the number and the price.
local function drawChosen(self)
  local g = love.graphics
  local id,p=self.chosen,self.pocket
  local member=self.selling and 53 or self.toss and 52 or 45
  local key=member*8+p
  self.backs=self.backs or {}
  self.backs[key]=self.backs[key] or Art.screen(self.cart,path,46,member,41,{bank=1-p,opaque=true})
  g.draw(self.backs[key])
  local icon=Inventory.icon(self.cart,id)
  if icon then g.draw(icon,70,60) end
  self.font:draw(label(self,id),96,56,self.inks.item)
  if not Inventory.hidden(id) and self.pocket~=8 then
    self.font:draw(self.messages:message(10,87,tostring(Inventory.count(self.player,id))),144,72,self.inks.item)
  end
  g.setColor(1,1,1)
  self:drawNumber(id,96,72)
  if self.toss then self.toss:draw() end
  if self.selling and self.toss then
    self.font:draw(self.messages:message(10,80),4,0,self.inks.item)
    self:amount(81,self.player.money or 3000,60-self.font:width("$000000"),16)
  end
  if not self.actions then return end
  g.setColor(1,1,1)
  for i,spot in ipairs(spots) do
    local action=self.actions[i]
    if action then (glows(self,i) and self.actionLit or self.actionButton)(unpack(spot)) end
    if self.choice==i and not self.flash then self.actionCursor(unpack(spot)) end
    if action then self.font:draw(self.messages:message(10,action),spot[1],spot[2]-8,self.inks.centered) end
  end
end

local function drawCancel(self,chosen)
  local g = love.graphics
  g.setColor(1,1,1);
  (glows(self,"cancel") and self.cancelLit or self.cancel)(224,176)
  if chosen and not self.flash then self.cancelCursor(224,176) end
  self.font:draw(self.cancelText,224,168,self.inks.centered)
end

-- The messages are at the top, in the frame of the player, and hide the tabs.
local function drawWords(self)
  local g = love.graphics
  local text=self.notice or self.question
  if text and not self.words.message then self.words:show(text) end
  if self.moving and not self.words.message then
    self.words:show(self.messages:message(10,46,Inventory.name(self.cart,self.moving),true))
  end
  local message=self.words.message
  if not message then return end
  local tall=(self.notice or self.question or self.selling) and 4 or 2
  g.push()
  g.translate(self.narrow and 72 or 0,8-(184-8*tall))
  self.words:drawMessage(tall,self.inks.item)
  g.pop()
  if self.question and not typing(self) then self.words:drawPrompt() end
end

function Bag:draw()
  local g = love.graphics
  if self.party then return self.party:draw() end
  local p = self.pocket
  local dual=self.game and self.game.dualScreen
  local rows=dual and 3 or 2
  local view = self.camera
  local pitch,yaw = view[1]*math.pi/32768,view[2]*math.pi/32768
  -- src/application/bag/bag_app.c:2748
  local place = self.moving and p+8 or p
  if not self.footer[place] then
    self.footer[place] = Art.screen(self.cart,path,46,self.moving and 42 or 39,41,{bank=1-p,opaque=true})
  end
  local ground = self.footer[place]
  g.push("all")
  if dual then self.game:screen(1) end
  g.clear(0,0,0,1,0,1)
  g.setColor(1,1,1,1)
  g.draw(self.backdrop)
  if dual or #self.items==0 then
    g.push("all")
    g.setDepthMode("lequal",true)
    g.setShader(self.shader)
    self.shader:send("angles",{math.sin(pitch),math.cos(pitch),math.sin(yaw),math.cos(yaw)})
    self.shader:send("camera",{view[3],view[4]})
    self.shader:send("glow",{0,0,0,1})
    self.shader:send("scrollU",0)
    for _,mesh in ipairs(self.model) do g.draw(mesh) end
    local effect=self.effects[p]
    local tick=math.floor(self.elapsed*30)
    local m,scale=effect.track:sample(tick,p)
    self.shader:send("glow",{m[4],m[8],m[12],scale})
    self.shader:send("scrollU",self.effects.uv:sample(tick,"ef").offsetU)
    g.draw(effect.mesh)
    g.pop()
  end
  if dual then
    drawPanel(self)
    self.game:screen(2)
    g.setColor(1,1,1)
  end
  if self.chosen then
    drawChosen(self)
    if not dual and Inventory.move(self.chosen) and self.actions then drawPanel(self,-32) end
    if self.actions then drawCancel(self,self.choice==5) end
    drawWords(self)
    return g.pop()
  end
  if dual then g.draw(ground) else g.draw(ground,self.top,0,0) end
  if #self.items>0 or dual then
    if not dual then g.draw(ground,self.grid,0,32) end
    self:drawGrid(rows,dual and 36 or 32,function(id)
      return (self.pocket==8 or Inventory.hidden(id)) and "" or self.messages:message(10,87,Inventory.count(self.player,id))
    end)
  end
  if not dual then drawPanel(self,-32) end
  g.setColor(1,1,1)
  g.draw(ground,self.bottom,0,160)
  if not self.moving and not self.notice then
    for i=1,8 do
      if not hidden(self,i) then self.tabs[i][i==p and 1 or 2](i*32-16,16) end
    end
    if type(self.at)=="number" then self.cursor(self.at*32-16,16) end
  end
  drawCancel(self,self.at=="cancel")
  local count=pages(self)
  if count>1 then
    (glows(self,"before") and self.lastLit or self.lastPage)(24,176);
    (glows(self,"after") and self.nextLit or self.nextPage)(64,176)
  end
  -- Right alignment in the DS formatter pads with digit-width blanks.
  local _,page=slotOf(self)
  local digits=self.font:width("000")
  local separator=self.messages:message(10,22,{"",""},true)
  self.font:draw(tostring(page+1),80+digits,168,self.inks.right)
  self.font:draw(separator,80+digits,168,self.inks.page)
  self.font:draw(tostring(count),80+digits*2+self.font:width(separator),168,self.inks.right)
  drawWords(self)
  g.pop()
end

return Bag
