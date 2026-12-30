-- Field party layout (party_menu.c, party_context_menu.c, party_menu_sprites.c).
local Inventory = require("src.core.game4.Inventory")
local Forms = require("src.core.game4.Forms")
local FormChange = require("src.core.game4.FormChange")
local Art = require("src.core.game4.UiArt")
local Widgets = require("src.core.game4.battle.Widgets")
local Panels = require("src.core.game4.battle.Panels")
local BallCapsules = require("src.core.game4.BallCapsules")
local Summary = require("src.core.game4.Summary")
local Sound = require("src.core.game4.field.Sound")
local MenuMoves = require("src.core.game4.field.MenuMoves")
local Mail = require("src.core.game4.Mail")
local DSArt = require("src.mods.DSArt")
local DSMenus = require("src.mods.DSMenus")
local Party = {}
Party.__index = Party
local path = "a/0/2/1"
-- The menu goes on once for every other frame of the screen.
local rate = 30
local hpInks = {3*16+9, 4*16+9, 5*16+9}
-- sButtonRects and sButtonWindowIDs in party_context_menu.c. The last
-- button is always Quit. The item sub-menu starts one tile higher. Moves for
-- the field have a column of their own on the left, after Quit.
local quit = {200,152,56,40,135}
local actions = {{128,24,128,32,129}, {128,56,128,32,128}, {128,88,128,32,130}, quit}
local eggActions = {{128,24,128,32,129}, {128,56,128,32,128}, quit}
-- The D-pad between the four actions and up to four moves: up, down and to the
-- other side for each button, by the number of moves.
local pad = {
  {{4,2,5},{1,3,5},{2,4,5},{3,1},{nil,nil,1}},
  {{4,2,5},{1,3,6},{2,4,6},{3,1},{6,6,1},{5,5,2}},
  {{4,2,5},{1,3,6},{2,4,7},{3,1},{7,6,1},{5,7,2},{6,5,3}},
  {{4,2,5},{1,3,6},{2,4,7},{3,1},{8,6,1},{5,7,2},{6,8,3},{7,5,3}},
}
local items = {{128,16,128,32,143}, {128,48,128,32,144}, quit}
-- A letter has a menu of its own.
local letters = {{128,16,128,32,132}, {128,48,128,32,133}, quit}
local mailed = {actions[1], actions[2], {128,88,128,32,131}, quit}

local function position(index)
  local col = (index-1)%2
  return col*128, math.floor((index-1)/2)*48+col*8
end

-- Under a machine or a stone each one says whether it is for them. Returns the
-- lines of the messages by place, or nil for other items.
local function compat(self, item)
  local machine = Inventory.move(item)
  if not machine and (not item or Inventory.growth(self.cart, item) ~= "stone") then return end
  local lines = {}
  for i, record in ipairs(self.player.party or {}) do
    if machine then
      local able, reason = Inventory.canTeach(self.cart, item, record)
      lines[i] = able and 158 or reason == 64 and 160 or 159
    else
      lines[i] = not record.egg
        and require("src.core.game4.Evolution").target(self.cart, self.player, record, item) and 161 or 162
    end
  end
  return lines
end

local function refresh(self)
  self.mons, self.panels = {}, {}
  for i, record in ipairs(self.player.party or {}) do
    self.mons[i] = require("src.core.game4.battle.Roster").mon(self.cart, record)
  end
end
Party.refresh = refresh

-- item is what onTarget wants to use, if it matters who can.
function Party.new(cart, player, onClose, onTarget, prompt, item)
  local lead = player.party and player.party[1] or player
  local details = Panels.new(cart, lead, "party", onClose)
  details.owner = player
  local self = setmetatable({cart=cart,player=player,details=details,onClose=onClose,
    onTarget=onTarget,targetPrompt=prompt or 33,cursor=1,first=1,time=0,ticks=0,rise=0},Party)
  self.compat=compat(self,item)
  refresh(self)
  if not self.mons[1] and not details.mon then self.cursor=2 end
  self.first=self.cursor
  return self
end

local function count(self)
  return math.max(#self.mons,self.details.mon and 1 or 0)
end

-- One HP every frame, first from the user and then to the other.
local function pour(self, dt)
  local flow, party = self.pour, self.player.party
  flow.time = flow.time + dt * rate
  while flow.time + 1e-6 >= 1 do
    flow.time = flow.time - 1
    local slot, change = flow.from, -1
    if flow.given > 0 then flow.given = flow.given - 1
    else
      slot, change, flow.taken = flow.to, 1, flow.taken - 1
    end
    self.mons[slot].hp = self.mons[slot].hp + change
    party[slot].hp = self.mons[slot].hp
    if flow.given == 0 and slot == flow.from then Sound.effect(self, 1516) end
    if flow.taken == 0 then
      local text = require("src.core.game4.Dialogue").new(self.cart)
      local to = party[flow.to]
      self.notice = text:message(300, 65, {to.nickname or text:message(237, to.species), tostring(flow.amount)})
      self.pour = nil
      return
    end
  end
end

-- Two that change places leave to their sides, 8 pixels a frame, and come back
-- as each other.
local away = 16
local function slideOn(self)
  local slide = self.slide
  slide.tick = slide.tick + 1
  if slide.tick == away then
    local party = self.player.party
    party[slide[1]], party[slide[2]] = party[slide[2]], party[slide[1]]
    refresh(self)
    Sound.effect(self, 1695)
  elseif slide.tick == 2*away then self.slide, self.switching = nil, nil end
end
local function shift(self, index)
  local slide = self.slide
  if not slide or index ~= slide[1] and index ~= slide[2] then return 0 end
  local far = 8 * (away - math.abs(away - slide.tick))
  return index%2 == 1 and -far or far
end

function Party:update(dt)
  if self.bag then return self.bag:update(dt) end
  self.time = self.time + dt
  if self.errand then self.errand:update(dt) end
  if self.summary then return self.summary:update(dt) end
  if self.pour then pour(self, dt) end
  self.ticks = self.ticks + dt * rate
  while self.ticks + 1e-6 >= 1 do
    self.ticks = self.ticks - 1
    -- The window with the chosen one's item is up along with the menu, and
    -- while someone to change places with is looked for.
    local up = not self.onTarget and (self.buttons or self.switching) and not self.slide
    self.rise = math.max(0, math.min(40, self.rise + (up and 12 or -12)))
    if self.slide then slideOn(self) end
  end
end

-- What the chosen Pokémon can do.
local function menu(self, record)
  if record and record.egg then return eggActions end
  local usual = record and Mail.is(record.item) and mailed or actions
  local moves = record and self.game and MenuMoves.of(record) or {}
  if not moves[1] then return usual end
  local list = {usual[1], usual[2], usual[3], quit, pad=pad[math.min(4,#moves)]}
  for i = 1, math.min(4, #moves) do
    list[4+i] = {0, 32*i-16, 128, 32, 138+i, field=moves[i]}
  end
  return list
end

local names = {[128]="SWITCH",[129]="SUMMARY",[130]="ITEM",[131]="MAIL",[135]="CANCEL"}

local function arrange(rows, egg)
  local list, close = {text=egg and 183 or 38}, nil
  local n = 0
  for _, row in ipairs(rows) do if not (row.native and row.native.button == quit) then n = n + 1 end end
  if n > 16 then return end
  local right = n <= 4 and n or math.ceil(n/2)
  local h = right <= 4 and 32 or right == 5 and 24 or 16
  local place = 0
  for _, row in ipairs(rows) do
    local native = row.native and row.native.button
    local button
    if native == quit then
      button = {unpack(quit)}
      close = button
    else
      local x, y = place < right and 128 or 0, 16 + h*(place < right and place or place-right)
      button = {x, y, 128, h, native and native[5] or 0}
      place = place + 1
      list[place] = button
    end
    button.label, button.onSelect = row.label, row.onSelect
    button.field = row.move and MenuMoves.field(row.move) or nil
  end
  if close then list[#list+1] = close end
  if not list[1] then return end
  local moves = {}
  for i = 1, #list do
    local column = i <= right and 1 or i <= n and 2 or 3
    local up, down = i-1, i+1
    if column == 3 then up, down = math.max(1, right), 1
    elseif column == 1 then
      if i == 1 then up = close and #list or right end
      if i == right then down = close and #list or 1 end
    else
      if i == right+1 then up = n end
      if i == n then down = right+1 end
    end
    local side = column == 1 and (n > right and math.min(n, i+right) or i)
      or column == 2 and i-right or n > right and n or 1
    moves[i] = {up, down, side}
  end
  list.pad = moves
  return list
end

local function customized(self, record, list)
  if not (record and DSMenus.wantsParty(self.game)) then return list end
  local rows, text = {}, self.game.dialogue
  local order = {}
  for _, button in ipairs(list) do if button ~= quit then order[#order+1] = button end end
  order[#order+1] = quit
  for i, button in ipairs(order) do
    local move = button.field and button.field.move
    rows[i] = {action=names[button[5]], move=move, button=button,
      label=text:message(300, button[5], move and {text:message(750, move)} or nil)}
  end
  local hooked = DSMenus.party(self.game, rows, record, MenuMoves.field)
  if not hooked then return list end
  local changed = #hooked ~= #rows
  for i, row in ipairs(hooked) do
    changed = changed or row.native ~= rows[i] or row.label ~= rows[i].label
  end
  return changed and arrange(hooked, record.egg) or list
end

-- Task_UseFieldMove: a refusal and back to the party, or the menu closes and
-- the field takes over. Softboiled and Milk Drink stay here: a fifth of the
-- user's HP goes to someone else.
local function useMove(self, field)
  local game, slot = self.game, self.cursor
  if field.heals then
    local mon = self.mons[slot]
    if mon.hp <= math.floor(mon.maxHp / 5) then self.notice = 127
    else self.healer = slot end
    return
  end
  local refusal = MenuMoves.refusal(game, field)
  if refusal then self.notice = refusal; return end
  -- The Fly map can come back to the party.
  local menu = game.menu
  if not field.stays then
    if self.onClose then self.onClose() end
    game.menu = nil
  end
  MenuMoves.use(game, field, slot, menu)
end

local function share(self)
  local at = self.cursor
  local from, to = self.mons[self.healer], self.mons[at]
  if to.egg then return Sound.effect(self, 1522) end
  if at == self.healer or to.hp == 0 or to.hp >= to.maxHp then
    Sound.effect(self, Sound.select)
    self.notice = 120
    return
  end
  Sound.effect(self, 1516)
  local amount = math.min(math.floor(from.maxHp / 5), to.maxHp - to.hp)
  self.pour = {from=self.healer, to=at, given=amount, taken=amount, amount=amount, time=0}
  self.healer = nil
end

local function choose(self)
  local button = self.buttons[self.choice]
  local selected = button[5]
  local record = self.player.party and self.player.party[self.cursor]
  self.buttons = nil
  if button.onSelect then
    Sound.effect(self,Sound.select)
    button.onSelect(record, self.game)
    return refresh(self)
  end
  Sound.effect(self,selected==135 and Sound.cancel or Sound.select)
  if selected == 129 then
    if record then
      self.summary=Summary.new(self.cart,self.player,self.player.party,self.cursor,function(slot)
        self.summary,self.cursor=nil,slot
        refresh(self)
      end)
      self.summary.audio,self.summary.game=self.audio,self.game
    end
  elseif selected == 128 then
    self.switching = self.cursor
  elseif selected == 130 then
    self.buttons, self.choice = items, 1
  elseif selected == 131 then self.buttons, self.choice = letters, 1
  elseif selected == 132 or selected == 133 then
    require("src.core.game4.mail.Handing").choose(self, selected)
  elseif button.field then useMove(self, button.field)
  elseif selected == 143 and record then
    self.bag = require("src.core.game4.Bag").new(self.cart,self.player,function()
      self.bag = nil
      refresh(self)
    end,record)
    self.bag.audio,self.bag.game,self.bag.owner=self.audio,self.game,self
    if self.game then self.bag:recall() end
  elseif selected == 144 then
    if not record or not record.item then self.notice = 82
    elseif FormChange.concerns(record.item) then FormChange.take(self)
    elseif Inventory.add(self.player,record.item) then
      local text = require("src.core.game4.Dialogue").new(self.cart)
      self.notice = text:message(300,83,{record.nickname or text:message(237,record.species),
        Inventory.name(self.cart,record.item)})
      record.item = nil
      Forms.held(self.cart,record)
      refresh(self)
    else self.notice = 84 end
  end
end

-- src/party_menu.c:158
local pad = {{8,3,8,2},{8,4,1,3},{1,5,2,4},{2,6,3,5},{3,8,4,6},{4,8,5,8},[8]={6,2,6,1}}
local ways = {up=1,down=2,left=3,right=4}
-- src/party_menu.c:1298
local back = {{5,3,1,6,4,2},{6,4,2,5,3,1}}

local function neighbor(self,key,n,cancel)
  local way,to = ways[key],self.cursor==cancel and 8 or self.cursor
  if not way then return self.cursor end
  if to==8 and way==1 then
    for _,slot in ipairs(back[self.first%2==1 and 1 or 2]) do if slot<=n then return slot end end
  end
  repeat to = pad[to][way] until to==8 or to<=n
  return to==8 and cancel or to
end

function Party:keypressed(key)
  if self.bag then return self.bag:keypressed(key) end
  if self.errand then return self.errand:action(key) end
  if self.summary then return self.summary:keypressed(key) end
  local back = key == "escape" or key == "x" or key == "backspace"
  local confirm = key == "z" or key == "return" or key == "space"
  local n = count(self)
  local cancel = math.max(n,1)+1
  if self.pour or self.slide then return end
  if self.notice then
    if back or confirm then self.notice = nil end
  elseif self.buttons then
    if back then self.buttons = nil;Sound.effect(self,Sound.cancel)
    elseif confirm then choose(self)
    elseif self.buttons.pad then
      local to = self.buttons.pad[self.choice][key == "up" and 1 or key == "down" and 2 or 3]
      if to and (key == "up" or key == "down" or key == "left" or key == "right") then
        self.choice = to
        Sound.effect(self,Sound.select)
      end
    elseif key == "up" or key == "down" then
      self.choice = (self.choice-1+(key == "up" and -1 or 1)) % #self.buttons + 1
      Sound.effect(self,Sound.select)
    end
  elseif back or (confirm and self.cursor==cancel) then
    Sound.effect(self,Sound.cancel)
    if self.switching then self.switching=nil
    elseif self.healer then self.cursor,self.healer=self.healer,nil
    elseif self.onClose then self.onClose() end
  elseif confirm then
    if self.switching then
      local a,b = self.switching,self.cursor
      if a ~= b then
        Sound.effect(self,1695)
        self.slide = {a,b,tick=0}
      else
        Sound.effect(self,Sound.select)
        self.switching = nil
      end
    elseif self.healer then share(self)
    elseif self.onTarget and self.refuseEggs and self.mons[self.cursor].egg then Sound.effect(self,1522)
    elseif self.onTarget then
      Sound.effect(self,Sound.select)
      self.onTarget(self.cursor)
    else
      Sound.effect(self,Sound.select)
      local record=self.player.party and self.player.party[self.cursor]
      self.buttons,self.choice = customized(self,record,menu(self,record)),1
    end
  elseif n > 0 then
    local old=self.cursor
    self.cursor = neighbor(self,key,n,cancel)
    if self.cursor~=old then Sound.effect(self,Sound.select) end
  end
end

function Party:mousepressed(x, y, button)
  if button ~= 1 then return end
  if self.bag then return self.bag:mousepressed(x,y,button) end
  if self.errand then return self.errand:pointer(x/2,y/2) end
  if self.summary then return self.summary:mousepressed(x,y,button) end
  if self.notice then return self:keypressed("z") end
  if self.buttons then
    local hit = Widgets.hit(self.buttons,x/2,y/2)
    if hit then self.choice = hit; self:keypressed("z") end
    return
  end
  if x>=400 and x<512 and y>=320 and y<384 then return self:keypressed("x") end
  for i=1,count(self) do
    local u,v=position(i)
    if x>=u*2 and x<u*2+256 and y>=v*2 and y<v*2+96 then
      self.cursor=i
      return self:keypressed("z")
    end
  end
end

local function roster(self,cursor)
  local map = Widgets.map(self.cart, path, 17)
  for i = 1, 6 do
    local mon = self.mons[i]
    -- src/party_menu.c:1266
    local held = self.switching or self.healer
    local bank = not mon and 1 or held and (i==held or i==cursor) and 10 or i==cursor and 7 or 3
    if mon and mon.hp==0 and bank~=10 then bank=bank+2 end
    local x,y=position(i)
    -- The first one's place looks different.
    map:copy(22,0,not mon and 12 or i==1 and 0 or 6,16,6,x/8,y/8,bank)
    -- Without HP its bar has no track either.
    if mon and (mon.egg or self.compat) then map:fill(0x4B+bank*4096,x/8+6,y/8+3,9,1) end
  end
  return map:render(15, 16)
end

local function load(self)
  local cart = self.cart
  local ui = Widgets.new(cart)
  self.ui = ui
  self.base = Art.screen(cart, path, 15, 17, 16, {opaque=true})
  if not self.mons[1] and self.details.mon then self.mons[1]=self.details.mon end
  self.panels[1], self.panels[2] = roster(self,1), roster(self,2)
  self.colors = Widgets.colors(cart,path,16)
  -- src/party_menu.c:1294
  self.outline, self.highlight, self.switchFrame = {}, {}, {}
  for i=0,1 do
    self.outline[i], self.highlight[i] = Art.cell(cart,path,7,6,i,8,0), Art.cell(cart,path,7,6,i,8,1)
    self.switchFrame[i] = Art.cell(cart,path,7,6,i+2,8,0)
  end
  self.buttonTiles = Art.tiles(cart,path,26,16,3,6,{palette=2})
  self.buttonQuads = {}
  for i=0,17 do
    self.buttonQuads[i] = love.graphics.newQuad(i%3*8, math.floor(i/3)*8, 8,8,24,48)
  end
  self.cancel, self.ball = {}, {}
  for i = 1, 2 do
    self.cancel[i] = Art.cell(cart,path,11,10,i-1,8,0)
    self.ball[i] = Art.cell(cart,path,2,1,2-i,8,0)
  end
  -- MessagePrinter_New(15,14,0) uses white numbers with a dark shadow.
  local pal = cart:member(path,16)
  pal = pal:sub(1,42)..pal:sub(71,72)..pal:sub(69,70)..pal:sub(47)
  ui.numbers = Art.tiles(cart,"a/0/1/6",5,pal,23,1)
end

local function drawPartner(self, mon, index)
  local g, ui, c = love.graphics, self.ui, self.colors
  local x,y=position(index)
  x=x+shift(self,index)
  local active = self.cursor == index and not self.slide
  local lead = index==1 and 1 or 0
  if active then (self.buttons and self.highlight or self.outline)[lead](x+64,y+25) end
  -- src/party_menu_list_items.c:335
  if self.switching==index and not self.slide or self.healer==index then self.switchFrame[lead](x+64,y+25) end
  self.ball[active and 1 or 2](x+16,y+14)
  local bounce = active and mon.hp>0 and (math.floor(self.time * 4)%2 == 0 and -1 or 3) or 0
  ui:icon(mon, x+(active and 16 or 14), y+bounce, self.time)
  ui.normal:draw(ui:species(mon),x+48,y+8,{color=c[15],shadow=c[14]})
  if mon.egg then return end
  local female = mon.gender=="female" or mon.gender==1
  if mon.gender~="none" and mon.gender~=2 then
    ui.normal:draw(female and "♀" or "♂",x+112,y+8,{color=c[female and 5 or 3],shadow=c[female and 6 or 4]})
  end
  local record = self.player.party and self.player.party[index]
  BallCapsules.held(self.cart,record,x+38,y+24)
  BallCapsules.mark(self.cart,record,x+46,y+24)
  if mon.status or mon.hp==0 then
    -- src/party_menu_sprites.c:14
    ui:status(mon,x+20,y+36)
  elseif DSArt.level(mon,"party") then
    for i=0,1 do g.draw(ui.numbers,ui.digits[11+i],x+5+i*8,y+34) end
    ui:number(mon.level,x+21,y+34)
  end
  if self.compat then
    return ui.normal:draw(ui.text:message(300,self.compat[index]),x+48,y+32,{color=c[15],shadow=c[14]})
  end
  ui:number(mon.hp,x+80,y+34,true)
  g.draw(ui.numbers,ui.digits[10],x+84,y+34)
  ui:number(mon.maxHp,x+92,y+34)
  Widgets.partyBar(x+64,y+26,mon,c,hpInks)
end

local function message(self, id, width, height)
  local mon=self.mons[self.cursor] or self.mons[1]
  local text=mon and (type(id)=="string" and id or self.ui.text:message(300,id,self.ui:species(mon),true))
  self.ui:partyMessage(text,self.player.settings and self.player.settings[6] or 0,width,height)
end

local function drawButtons(self)
  local g, ui, c = love.graphics, self.ui, self.colors
  g.setColor(1,1,1,0.5)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
  message(self,self.buttons.text or self.buttons == items and 39 or self.buttons == letters and 40 or self.buttons==eggActions and 183 or 38,13,4)
  for i, rect in ipairs(self.buttons) do
    local x,y,w,h,id = unpack(rect)
    local first = self.choice == i and 9 or 0
    for row=0,h-8,8 do
      local base = first + (row==0 and 0 or row==h-8 and 6 or 3)
      for col=0,w-8,8 do
        local tile = base + (col==0 and 0 or col==w-8 and 2 or 1)
        g.draw(self.buttonTiles,self.buttonQuads[tile],x+col,y+row)
      end
    end
    local field = rect.field
    local label = rect.label or ui.text:message(300,id,field and {ui.text:message(750,field.move)})
    local left = id == quit[5] and x+(w-ui.bold:width(label))/2 or x+8
    -- src/party_context_menu.c:996
    local ink = field and 41 or 46
    ui.bold:draw(label,left,y+(h-16)/2,{color=c[ink],shadow=c[ink+1]})
  end
end

-- The window that comes up on the upper screen: who was chosen and what it
-- holds.
function Party:drawHeld()
  local g, ui, up = love.graphics, self.ui, self.rise
  g.setColor(1,1,1)
  g.draw(self.upperFrame,0,-up)
  local mon = self.mons[self.switching or self.cursor] or self.held
  if up == 0 or not mon then return end
  self.held = mon
  local record = self.player.party[self.switching or self.cursor]
  -- src/party_menu.c:933
  self.heldInk = self.heldInk or Widgets.colors(self.cart,"a/0/1/6",8)
  local ink = {color=self.heldInk[15],shadow=self.heldInk[14]}
  ui.normal:draw(ui:species(mon),56,192-up,ink)
  ui.normal:draw(ui.text:message(300,130),138,192-up,ink)
  local item = not mon.egg and record and record.item or 0
  ui.normal:draw(Inventory.name(self.cart,item),138,212-up,ink)
  ui:icon(mon,14,184-up,self.time)
  if not mon.egg and (mon.status or mon.hp==0) then ui:status(mon,34,212-up) end
end

function Party:draw()
  if self.bag then return self.bag:draw() end
  if self.summary then return self.summary:draw() end
  if self.errand and self.errand.cover then return self.errand.cover:draw() end
  if not self.ui then load(self) end
  if self.game and self.game.dualScreen then
    self.upper=self.upper or Art.screen(self.cart,path,12,14,13,{opaque=true})
    self.upperFrame=self.upperFrame or Art.screen(self.cart,path,24,25,13,{height=256})
    self.game:screen(1)
    love.graphics.setColor(1,1,1)
    love.graphics.draw(self.upper)
    self:drawHeld()
    self.game:screen(2)
  end
  local g, ui = love.graphics, self.ui
  g.setColor(1,1,1)
  g.draw(self.base,0,0)
  local key = self.cursor+(self.switching or self.healer or 0)*8
  if not self.panels[key] then self.panels[key]=roster(self,self.cursor) end
  if self.slide then
    self.parts = self.parts or {}
    for i=1,6 do
      local x,y = position(i)
      self.parts[i] = self.parts[i] or g.newQuad(x,y,128,48,256,192)
      g.draw(self.panels[key],self.parts[i],x+shift(self,i),y)
    end
  else g.draw(self.panels[key],0,0) end
  for i,mon in ipairs(self.mons) do drawPartner(self,mon,i) end
  if self.buttons then return drawButtons(self) end
  if self.errand then return self.errand:draw() end
  if self.notice then return message(self,self.notice,27,4) end
  message(self,self.switching and 31 or self.healer and 37 or self.onTarget and self.targetPrompt or 29,20,2)
  self.cancel[self.cursor > #self.mons and 2 or 1](232,176)
  ui.normal:draw(ui.text:message(300,1),228,168,
    {align="center",color=self.colors[15],shadow=self.colors[14]})
end

return Party
