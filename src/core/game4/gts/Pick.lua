-- src/gts/gts_select_mon.c
local Forms = require("src.core.game4.Forms")
local Mail = require("src.core.game4.Mail")
local Summary = require("src.core.game4.Summary")
local Pick = {}
local floor = math.floor
local perBox, cancel, title = 30, 31, 32

-- src/gts/gts_select_mon.c:1384
local reasons={egg=27,last=26,ribbon=37,form=177,pichu=178,item=179,missing=26}

local function spot(i)
  if i==cancel then return 224,135 elseif i==title then return 82,16 end
  return 19+(i-1)%6*26,36+floor((i-1)/6)*23
end

Pick.boxCount=18
function Pick:slots(box)
  local out={}
  for i=1,perBox do
    if box==0 then out[i]=self.player.party[i] else out[i]=self.store:inBox(box-1,i-1) end
  end
  return out
end

function Pick:reference(box,slot)
  if box==0 then return {where="party",index=slot} end
  local mon=self.store:inBox(box-1,slot-1)
  for i,other in ipairs(self.player.box) do if other==mon then return {where="box",index=i} end end
end

function Pick:grid(page)
  local g,kit=love.graphics,self.kit
  self:backdrop("grid")
  self:put(page.box==0 and self:text(92) or self:boxName(page.box),84,5,false,"center")
  kit:print(self:text(238),216,129,2,0,1,3,"center")
  kit:sprite("main",39,14,12)
  kit:sprite("main",38,154,12)
  local x,y=spot(page.at)
  if page.at<=perBox then kit:sprite("main",4,x,y,{tick=self.tick/2}) end
  for i=1,perBox do
    local mon=page.slots[i]
    if mon then
      x,y=spot(i)
      g.setColor(1,1,1)
      self:small(mon,x-16,y-16)
      if (mon.item or 0)>0 then kit:sprite("main",Mail.is(mon.item) and 41 or 40,x,y+6) end
    end
  end
  if page.at>perBox then
    x,y=spot(page.at)
    g.setColor(1,.35,.2)
    if page.at==cancel then g.rectangle("line",190.5,125.5,53,21) else g.rectangle("line",31.5,1.5,105,22) end
    g.setColor(1,1,1)
  end
end

function Pick:boxName(box) return self.store:name(box-1,self.game.dialogue) end
function Pick:small(mon,x,y)
  if mon.egg then self.kit.ui:icon(mon,x,y,0) else self.kit:icon(mon.species,Forms.of(mon),x,y) end
end

local function touched(x,y)
  if y>=4 and y<=28 then
    if x>=146 and x<=162 then return "next" elseif x>=2 and x<=18 then return "before" end
  end
  if x>=190 and x<=244 and y>=124 and y<=148 then return cancel end
  for i=1,perBox do
    local left,top=spot(i)
    if math.abs(x-left)<=12 and math.abs(y-top)<=11 then return i end
  end
end

local function move(at,key)
  if at==cancel then return key=="left" and 30 or key=="right" and 25 or 30 end
  if at==title then return key=="up" and 27 or 3 end
  local col,row=(at-1)%6,floor((at-1)/6)
  if key=="up" then return row==0 and title or at-6
  elseif key=="down" then return row==4 and title or at+6
  elseif key=="left" then return row==4 and col==0 and cancel or col==0 and at+5 or at-1
  else return row==4 and col==5 and cancel or col==5 and at-5 or at+1 end
end

function Pick:look(page)
  local list,at,places={},1,{}
  for i=1,perBox do
    if page.slots[i] then
      list[#list+1],places[#places+1]=page.slots[i],i
      if i==page.at then at=#list end
    end
  end
  self:visit(function(done)
    return Summary.new(self.cart,self.player,list,at,function(slot)
      page.at=places[slot] or page.at
      done()
    end,{boxed=page.box>0})
  end)
  self:fade(0,3)
  self.high=0
end

-- Answers which Pokémon was chosen for a deposit or for a trade.
function Pick:pick(trading)
  local before=self.picked or {box=0,at=1}
  local page={lower=self.grid,caption=trading and 234 or 236,box=before.box,at=before.at}
  page.slots=self:slots(page.box)
  self:turn(page)
  self:say(trading and 17 or 21)
  while true do
    local key,x,y=self:poll()
    local hit=x and touched(x,y)
    local way=hit=="next" and 1 or hit=="before" and -1 or key=="r" and 1 or key=="l" and -1
      or page.at==title and (key=="right" and 1 or key=="left" and -1)
    if way then
      page.box=(page.box+way)%(self.boxCount+1)
      page.slots=self:slots(page.box)
      self:effect("page")
      hit=nil
    elseif key=="up" or key=="down" or key=="left" or key=="right" then
      page.at=move(page.at,key)
      self:effect("select")
    elseif key=="x" then hit=cancel
    elseif key=="z" then hit=page.at end
    if hit==cancel then
      self:effect("select")
      return
    elseif hit and hit<=perBox then
      page.at=hit
      local mon=page.slots[hit]
      if mon then
        self:effect("select")
        self.picked={box=page.box,at=hit}
        if mon.egg then self:tell(27)
        else
          self:say(18,{self:called(mon)})
          local what=self:choice(trading and {87,88,89} or {98,99,100})
          if what==1 then
            self:look(page)
            self.picked.at=page.at
          elseif what==2 then
            local ref=self:reference(page.box,page.at)
            local why=self.cargo:refusal(ref)
            if why then
              self:effect("refuse")
              self:tell(reasons[why] or 26)
            elseif page.box>0 or not mon.capsule or self:ask(25) then return ref,mon end
          end
        end
        self:say(trading and 17 or 21)
      end
    end
  end
end

return Pick
