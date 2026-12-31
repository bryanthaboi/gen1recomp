-- src/gts/gts_main_menu.c:475, src/gts/gts_transaction.c:240
local Film = require("src.core.game4.field.TradeFilm")
local Forms = require("src.core.game4.Forms")
local Desk = {}

-- src/gts/gts_transaction.c:883
local troubles={not_saved=38,rate_limited=151,refused=26,bad_record=26,bad_name=26,offline=154}

local function busy(self,id,run)
  self:say(id)
  self.busy=true
  local out={run()}
  self.busy=nil
  self.key,self.tap=nil,nil
  self:hush()
  return unpack(out,1,4)
end

function Desk:watch(out)
  local with=out.with or {name=self:text(233)}
  self:both(16)
  self.detail=Film.show(self.game,out.sent,out.came or out.mon,with.name,out.kind=="deposit",function() self.detail=nil end)
  repeat self:wait() until not self.detail
  self.key,self.tap=nil,nil
  self.scene=nil
  self.high=0
  self:fade(0,3)
end

function Desk:evolvedText(out)
  local text=self.game.dialogue:message(197,918,{self:called(out.came),self:species(out.evolved)},true) or ""
  return (text:gsub("[\r\f]",""))
end
function Desk:returnedText(out)
  local text=self.game.dialogue:message(179,5,{"",self:called(out.mon)},true) or ""
  return (text:gsub("[\r\n\f]+$",""))
end

-- What became of the Pokémon that was at the GTS.
local function report(self,out,quiet)
  self.waiting=out.what=="waiting" and out or nil
  self.stuck=out.what=="offline" or out.what=="full" or out.what=="not_saved"
  if out.what=="received" then
    self:watch(out)
    if out.evolved then
      self:write(self:evolvedText(out))
      self:pause()
    end
    if out.unsaved then self:tell(38) end
  elseif out.what=="returned" then
    if out.refusal=="gone" then self:tell(147)
    elseif out.refusal then self:tell(troubles[out.refusal] or 26) end
    if not quiet or out.refusal or out.why~="void" then
      self:write(self:returnedText(out))
      self:pause()
    end
  elseif out.what=="refused" then
    if out.why~="busy" then self:tell(troubles[out.why] or 26) end
  elseif out.what=="offline" then self:tell(154)
  elseif out.what=="full" then self:tell(out.why=="mail" and 35 or 29)
  elseif out.what=="not_saved" then self:tell(38) end
end

Desk.during,Desk.report=busy,report

local function lines(page,n,key)
  if key=="up" then return math.max(1,page.at-1) elseif key=="down" then return math.min(n,page.at+1) end
  return page.at
end

local function deposit(self)
  local ref,mon=self:pick()
  while ref do
    local want={}
    local page={lower=self.offer,caption=236,wanted=want,mon=self:own(mon)}
    self:turn(page)
    self:say(9)
    want.species=self:chooseSpecies()
    if want.species then
      if not self:decide(want,true) then want.species=nil end
    end
    if not want.species then ref,mon=self:pick()
    elseif self:ask(23) then
      return report(self,busy(self,148,function() return self.gts:deposit(ref,want) end),true)
    end
  end
end

function Desk:ratio(species) return self.cart:member("a/0/0/2",Forms.index(species,0)):byte(17) end
-- src/gts/gts_wanted.c:340. A species of only one kind has no choice of it.
function Desk:decide(want,depositing)
  local ratio=self:ratio(want.species)
  want.gender=ratio==255 and 3 or ratio==254 and 2 or ratio==0 and 1 or nil
  if not want.gender then
    self:say(10)
    want.gender=self:chooseGender()
    if not want.gender then return end
  end
  if depositing then
    self:say(11)
    local range=self:chooseLevel(true)
    if not range then return end
    want.min,want.max=range.min,range.max
  end
  return true
end

-- src/gts/gts_summary.c:330
local function summary(self)
  local held=self.gts:holding()
  if not held then return end
  self:turn({lower=self.detail4,caption=235,mon=self:own(held.mon),wanted=held.wanted,trainer=self.player.name})
  self:say(5,{self:called(held.mon)})
  if self:choice({55,56})~=1 then return end
  -- src/gts/gts_summary.c:393
  local _,why=self.cargo:space(held.mon.item)
  if why=="mail" then return self:tell(35) end
  if self:ask(6,{self:called(held.mon)}) then
    report(self,busy(self,24,function() return self.gts:settle(true) end))
  end
end

local around={{2,3},{4,1},{1,5},{6,2},{3,7},{6,4},{5,7}}

-- src/gts/gts_search_result.c:360
local function results(self,rows)
  self.room.people={}
  for i,row in ipairs(rows) do self.room.people[i]=row.trainer end
  local at=1
  while true do
    local row=rows[at]
    local page={swap=true,upper=self.detail4,lower=self.counter,at=at,mon=self:sheet(row.mon),wanted=row.wanted,trainer=row.trainer.name}
    if self.scene.swap then self.scene=page else self:turn(page) end
    if not self:dual() then self.view=1 end
    local key,x,y=self:poll()
    local to
    if key=="left" then to=around[at][1] elseif key=="right" then to=around[at][2]
    elseif x then
      for i,place in ipairs(self.places) do
        if math.abs(x-place[1])<=16 and y>=place[2]+16 and y<=place[2]+48 then to=i end
      end
    end
    if to and rows[to] and to~=at then
      at=to
      self:effect("select")
    elseif key=="x" or x and y>=162 and x>=130 then
      self:effect("select")
      break
    elseif key=="z" or x and y>=162 and x<=125 then
      self:effect("select")
      self.view=2
      if self:ask(16) then
        local ref=self:pick(true)
        -- src/gts/gts_select_mon.c:1153
        local _,why=self.cargo:space(row.mon.item)
        if ref and ref.where=="box" and why=="mail" then self:tell(28)
        elseif ref then
          self.room.people={}
          self.view=2
          report(self,busy(self,148,function() return self.gts:exchange(ref,row.id) end),true)
          return true
        end
      end
    end
  end
  self.view=2
  self.room.people={}
end

local moves={{1,2,1,5},{1,3,2,5},{2,4,3,6},{3,4,4,6},{5,6,1,5},{5,7,2,6},{6,7,3,7}}
local touch={{3,41,2,99},{43,81,2,99},{83,121,2,99},{19,45,145,255},{58,85,145,255},{98,125,145,255}}

-- src/gts/gts_search.c:500
local function search(self)
  local want=self.wish or {gender=0,min=1,max=100}
  self.wish=want
  local found
  local page={lower=self.form,caption=237,wanted=want,at=1}
  self:turn(page)
  self:say(8)
  while true do
    local key,x,y=self:poll()
    local hit
    if x then
      hit=self.hit(touch,x,y)
      if hit and hit>3 then hit=hit+1 end
    elseif key=="z" then hit=page.at elseif key=="x" then hit=7
    elseif key=="up" or key=="down" or key=="left" or key=="right" then
      local to=moves[page.at][({up=1,down=2,left=3,right=4})[key]]
      if to==4 then to=page.at end
      if to~=page.at then
        page.at=to
        self:effect("select")
      end
    end
    if hit then
      page.at=hit
      self:effect("select")
    end
    if hit==1 then
      self:say(9)
      local species=self:chooseSpecies()
      if species then
        want.species,found,page.found=species,nil,nil
        local ratio=self:ratio(species)
        want.gender=ratio==255 and 3 or ratio==254 and 2 or ratio==0 and 1 or 0
      end
      self:say(8)
    elseif hit==2 then
      if not want.species then self:say(12)
      else
        local ratio=self:ratio(want.species)
        if ratio>0 and ratio<254 then
          self:say(10)
          local gender=self:chooseGender()
          if gender then want.gender,found,page.found=gender,nil,nil end
        end
        self:say(8)
      end
    elseif hit==3 then
      self:say(11)
      local range=self:chooseLevel()
      if range then want.min,want.max,found,page.found=range.min,range.max,nil,nil end
      self:say(8)
    elseif hit==6 then
      if not want.species then self:say(12)
      else
        local rows,why=busy(self,13,function() return self.gts:search(want) end)
        if not rows then self:say(why=="rate_limited" and 151 or 152)
        elseif #rows==0 then self:say(14)
        else
          found,page.found=rows,rows
          self.room.people={}
          for i,row in ipairs(rows) do self.room.people[i]=row.trainer end
          self:effect("arrive")
          self:say(30)
          -- src/gts/gts_search.c:679
          self:wait(46)
          self:say(32)
        end
      end
    elseif hit==5 and found then
      if self.gts:holding() then self:say(26)
      else
        if results(self,found) then return end
        self:turn(page)
        for i,row in ipairs(found) do self.room.people[i]=row.trainer end
        self:say(32)
      end
    elseif hit==7 then
      if self:ask(15) then
        self.room.people={}
        return
      end
      self:say(8)
    end
  end
end

function Desk:main()
  self:both(0)
  self:enter()
  local features=busy(self,24,function() return self.gts.terminal:features() end)
  if not (features and features.gts) then
    self:tell(155)
    self:walkOut()
    self:both(16)
    return self:close()
  end
  report(self,busy(self,24,function() return self.gts:settle() end))
  local buttons={{40,71,24,231},{80,111,24,231},{120,151,24,231}}
  local at=1
  while true do
    local held=self.gts:holding()
    local page={lower=self.menuPage,caption=234,at=at,rows={held and 40 or 41,42,43}}
    self:turn(page)
    self:say(4)
    local hit
    repeat
      local key,x,y=self:poll()
      if x then hit=self.hit(buttons,x,y)
      elseif key=="z" then hit=page.at elseif key=="x" then hit=3
      elseif key=="up" or key=="down" then
        local before=page.at
        page.at=lines(page,3,key)
        if page.at~=before then self:effect("select") end
      end
    until hit
    page.at,at=hit,hit
    self:effect("select")
    if hit==1 and self.stuck then
      report(self,busy(self,24,function() return self.gts:settle() end))
    elseif hit==1 and held then summary(self)
    elseif hit==1 then deposit(self)
    elseif hit==2 then search(self)
    elseif self:ask(7) then
      self.scene=nil
      self:walkOut()
      self:both(16)
      return self:close()
    end
  end
end

return Desk
