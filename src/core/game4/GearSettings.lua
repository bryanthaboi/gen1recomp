-- The Pokégear's settings (application/pokegear/configure, a/1/4/5): the six
-- backgrounds. Gear.lua has the strip below it, and hands over the keys and
-- the stylus once the player is in here. p.gearSkin keeps the choice.
local Art=require("src.core.game4.UiArt")
local Screen=require("src.core.game4.mail.Screen")
local Ui=require("src.core.game4.dressup.Ui")
local Settings=Screen.class()
local g=love and love.graphics
local path,bank="a/1/4/5",270
local cursor,decide,cancel=2367,2369,2368
local yield=coroutine.yield

Settings.count=6
-- Both players begin with the first one.
function Settings.skin(p)
  local skin=p.gearSkin
  return type(skin)=="number" and skin>=0 and skin<Settings.count and skin%1==0 and skin or 0
end

-- From 0, in two rows of three: where a button is.
local function place(at) return at%3,math.floor(at/3) end
local function under(touch)
  for at=0,Settings.count-1 do
    local column,row=place(at)
    if Screen.inside(touch,24+80*column,24+72*row,48,40) then return at end
  end
end
local steps={left={-1,0},right={1,0},up={0,1},down={0,1}}

-- CHANGE and QUIT beside a button. Only the menu and that button stay lit.
local function choose(self)
  local items={self.text:message(bank,0),self.text:message(bank,1)}
  local width=0
  for _,item in ipairs(items) do width=math.max(width,math.ceil((self:font(4):width(item)+8)/8)) end
  local column,row=place(self.at)
  local x=column==0 and 10 or column==1 and 20 or 22-(width+2)
  self:effect(decide)
  self.lit=self.tick
  local picked=self:menu(items,x,2+9*row,width)
  self.lit=nil
  if picked~=1 then return end
  Ui.wipe(self,true,2)
  self.player.gearSkin=self.at
  self.changed()
  Ui.wipe(self,false,1)
end

function Settings:run()
  self.dark=0
  while true do
    yield()
    local at=under(self.touch)
    if at then
      self.at,self.inside=at,true
      choose(self)
    elseif self.inside then
      local key=self.key
      if key=="x" or key=="escape" then
        self:effect(cancel)
        self.inside=false
      elseif key=="z" then choose(self)
      elseif steps[key] then
        local column,row=place(self.at)
        self.at=(column+steps[key][1])%3+3*((row+steps[key][2])%2)
        self:effect(cursor)
      end
    end
  end
end

-- changed is called when the Pokégear has to be drawn anew. inside is whether
-- the cursor is on the buttons and not on the strip, at which one it is on.
function Settings.new(game,changed)
  return Screen.begin(Settings,game,{at=0,inside=false,changed=changed},function() end)
end
function Settings:enter() self.at,self.inside=0,true end
-- While it asks or changes, nothing else may be touched.
function Settings:busy() return self.lit~=nil or self.uncovered~=nil and self.uncovered[1]+self.uncovered[2]<384 end

-- ------- drawing

local corners={path=path,tiles=1,cells=2,anims=3,colors=0,palette=2}
function Settings:drawLower()
  local skin=Settings.skin(self.player)
  local function part(first,opts) return Art.screen(self.cart,path,10+skin,first+skin,4+skin,opts) end
  g.setColor(1,1,1)
  g.draw(self:picture("page"..skin,function() return part(16,{opaque=true}) end))
  -- The frame of the one in use is 9 by 7 tiles.
  self.frame=self.frame or g.newQuad(0,0,72,56,136,64)
  local column,row=place(skin)
  g.draw(self:picture("chosen"..skin,function() return part(22) end),self.frame,80*column+16,72*row+16)
end

-- What lies over the strip as well.
function Settings:drawOver()
  if self.inside then
    local column,row=place(self.at)
    local x,y=48+80*column,44+72*row
    for i,by in ipairs({{-22,-18},{-22,18},{22,-18},{22,18}}) do
      self:sprite(corners,i-1,x+by[1],y+by[2],self.lit)
    end
  end
  local menu=self.list
  if menu then
    local column,row=place(self.at)
    local shut={{menu.x,menu.y,menu.width+16,56},{24+80*column,24+72*row,48,40}}
    -- Row by row, all but these two are half as bright.
    g.setColor(0,0,0,0.5)
    local edges={0,192}
    for _,r in ipairs(shut) do edges[#edges+1],edges[#edges+2]=r[2],r[2]+r[4] end
    table.sort(edges)
    for i=1,#edges-1 do
      local top,bottom=edges[i],edges[i+1]
      local from,holes=0,{}
      for _,r in ipairs(shut) do if top>=r[2] and top<r[2]+r[4] then holes[#holes+1]=r end end
      table.sort(holes,function(a,b) return a[1]<b[1] end)
      for _,r in ipairs(holes) do
        g.rectangle("fill",from,top,math.max(0,r[1]-from),bottom-top)
        from=math.max(from,r[1]+r[3])
      end
      g.rectangle("fill",from,top,256-from,bottom-top)
    end
    g.setColor(1,1,1)
    self:drawMenu()
  end
end

return Settings
