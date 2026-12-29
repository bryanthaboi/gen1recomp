-- One mod for both DS games with sprites, colors and letters of its own.
local Support={}

local Pixels={}
Pixels.__index=Pixels
function Pixels:getWidth() return self.w end
function Pixels:getHeight() return self.h end
function Pixels:getDimensions() return self.w,self.h end
function Pixels:getPixel(x,y)
  local p=self.p[y*self.w+x]
  if p then return p[1],p[2],p[3],p[4] end
  return 0,0,0,0
end
function Pixels:setPixel(x,y,r,g,b,a)
  assert(x>=0 and x<self.w and y>=0 and y<self.h,"outside the picture")
  self.p[y*self.w+x]={r,g,b,a or 1}
end
function Pixels:release() end
function Pixels:setFilter() end
function Pixels:setWrap() end

local function blank(w,h) return setmetatable({w=w,h=h,p={}},Pixels) end

-- Every frame of the sheet has its number in the red of its left half.
local function sheet(path)
  if path:find("letters.png",1,true) then
    local out=blank(16,8)
    for x=0,2 do out:setPixel(x,0,1,1,1) end
    return out
  end
  assert(path:find("sheet.png",1,true),path)
  local out=blank(20,24*7)
  for y=0,24*7-1 do for x=0,9 do out:setPixel(x,y,math.floor(y/24)/10,0,0) end end
  return out
end

function Support.install()
  love.image={newImageData=function(w,h,_,bytes)
    if type(w)=="string" then return sheet(w) end
    local out=blank(w,h)
    if bytes then
      for i=0,w*h-1 do
        local r,g,b,a=bytes:byte(i*4+1,i*4+4)
        if a>0 then out.p[i]={r/255,g/255,b/255,a/255} end
      end
    end
    return out
  end}
  love.graphics.newImage=function(source) return source end
end

Support.entry=[[
  local mod=...
  local out,c=mod.exports,mod.content
  out.world,out.supports=mod.world,{}
  for _,name in ipairs({"sprites","palettes","font"}) do out.supports[name]=mod:supports("content",name) end
  local art={image=mod.assets:path("sheet.png"),frames=6,walker=true,frameWidth=20,frameHeight=24,frameOffset=1}
  c.sprites:register("SPRITE_HERO",art)
  c.sprites:register("SPRITE_SIGN",{image=mod.assets:path("sheet.png"),frames=1,frameWidth=20,frameHeight=24,anchorX=4,anchorY=20})
  c.sprites:register("SPRITE_PARTS",{image=mod.assets:path("sheet.png"),frames=1,frameWidth=16,frameHeight=16,
    cellWidth=5,cellHeight=8,cells={{{tile=12},{tile=24,dx=8,dy=4,flipX=true}}}})
  c.sprites:register("SPRITE_LOST",{image=mod.assets:path("missing.png"),frames=1})
  c.sprites:register("REPLACED",art)
  local ramp={{255,255,255},{255,0,0},{128,0,0},{0,0,0}}
  c.palettes:register("PIKACHUMON",ramp)
  c.palettes:register("OBJ_EVENT_GFX_RECOLORED",ramp)
  c.palettes:register("PAL_ROUTE",ramp)
  c.font:register("letters",{image=mod.assets:path("letters.png"),base=TILDE,advance=5,glyphsPerRow=2})
  c.font:register("charmap:heart",{seq="\226\153\165",code=TILDE+1})
]]

function Support.write(version,replaced,recolored,tilde)
  love.filesystem.write("mods/probe/manifest.json",[[{"id":"probe","name":"Graphics","version":"1.0",
    "api":3,"games":["]]..version..[["],"entry":"main.lua"}]])
  local entry=Support.entry:gsub("REPLACED",replaced):gsub("RECOLORED",recolored):gsub("TILDE",tilde)
  love.filesystem.write("mods/probe/main.lua",entry)
end

local function red(pose,x,y) return math.floor(pose.image:getPixel(x,y)*10+0.5) end
local function solid(pose,x,y) return select(4,pose.image:getPixel(x,y))>0 end

-- on.map, on.x, on.y: a free tile; on.object(id): the live object;
-- on.replaced(): the picture of the replaced sprite; on.font: a font
function Support.run(T,game,on)
  local DSSprites=require("src.mods.DSSprites")
  local DSFont=require("src.mods.DSFont")
  local probe=assert(game.mods and game.mods.exports.probe,"the mod did not load")
  for _,name in ipairs({"sprites","palettes","font"}) do T.eq(probe.supports[name],true,"content."..name) end

  local function pose(...) return DSSprites.picture("SPRITE_HERO",...) end
  T.eq(red(pose("down",0),2,2),1,"facing down")
  T.eq(red(pose("up",0),2,2),2,"facing up")
  T.eq(red(pose("left",0),2,2),3,"facing left")
  T.check(solid(pose("left",0),2,2) and not solid(pose("left",0),17,2),"left is as drawn")
  T.check(not solid(pose("right",0),2,2) and solid(pose("right",0),17,2),"right is mirrored")
  T.eq(red(pose("down",1),2,2),4,"a step")
  T.check(solid(pose("down",1),2,2) and solid(pose("down",2),17,2),"the other foot is mirrored")
  T.eq(red(pose("left",2),2,2),6,"a step to the side")
  T.eq(red(pose("up",nil,5),2,2),5,"a running step")
  T.eq(pose("down",0).height,24,"frame height")
  T.eq(pose("down",0).feet,24,"feet at the bottom")
  T.check(pose("down",0)==pose("down",0),"a picture is built once")
  local sign=DSSprites.picture("SPRITE_SIGN","up",1)
  T.eq(red(sign,14,2),0,"a single frame for every direction")
  T.eq(sign.width/2-4,12,"the anchor is in the middle")
  T.eq(sign.feet,20,"the feet are at the anchor")
  T.check(not solid(sign,11,2) and solid(sign,12,2),"moved over to the anchor")
  local parts=DSSprites.picture("SPRITE_PARTS","down",0)
  T.check(solid(parts,0,0) and not solid(parts,6,0) and solid(parts,8,4) and not solid(parts,8,3),"parts at their places")
  T.eq(DSSprites.picture("SPRITE_LOST","down",0),nil,"a missing picture is left out")
  T.eq(DSSprites.picture("NOBODY","down",0),nil,"an unknown name")

  local id=assert(probe.world:spawnNpc(on.map,{x=on.x,y=on.y,sprite="SPRITE_HERO",facing="down"}))
  T.eq(on.object(id).look,"SPRITE_HERO","an NPC by name")
  if on.scripted then T.eq(on.scripted(id).look,"SPRITE_HERO","a script's copy keeps the look") end
  local refused,why=probe.world:spawnNpc(on.map,{x=on.x,y=on.y,sprite="NOBODY",facing="down"})
  T.eq(refused,nil,"an unknown name is refused")
  T.eq(why,"invalid NPC sprite","with a reason")
  local npc=assert(probe.world:npc(on.map,id))
  T.check(npc:setAppearance("SPRITE_SIGN"),"another look")
  T.eq(on.object(id).look,"SPRITE_SIGN","is kept")
  T.check(npc:setAppearance(on.sprite),"a sprite of the cartridge")
  T.eq(on.object(id).look,nil,"replaces it")
  T.eq(npc:setAppearance("NOBODY"),nil,"an unknown look is refused")
  T.eq(red(on.replaced(),2,2),1,"a cartridge sprite is replaced by its number")

  local plain,ramp=on.portrait(25,false)
  T.check(ramp~=plain,"a Pokemon's colors change")
  local shiny,same=on.portrait(25,true)
  T.eq(same,shiny,"its shiny colors stay")
  local other,kept=on.portrait(26,false)
  T.eq(kept,other,"other Pokemon stay")
  local native,recolored=on.recolored()
  T.check(native~=recolored,"a sprite's colors change")

  local font,drawn=on.font,{}
  local tilde=font:width("~")
  T.eq(tilde,5,"a replaced letter's width")
  T.eq(font:width("A"),on.widthA,"other letters keep theirs")
  T.eq(font:width("~A\226\153\165"),10+on.widthA,"a new letter")
  love.graphics.draw=function(image) drawn[#drawn+1]=image end
  font:draw("~",0,0)
  T.check(#drawn==2 and drawn[1]~=drawn[2] and drawn[1].w==16,"letter and shadow come from the page")
  require("src.mods.DSHost").close(game)
  T.eq(DSFont.active(),false,"the letters go with the mod")
  T.check(font:width("~")==on.widthTilde,"the cartridge's width is back")
  T.eq(DSSprites.picture("SPRITE_HERO","down",0),nil,"and the sprites")
end

return Support
