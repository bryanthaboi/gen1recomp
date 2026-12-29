-- Layouts for the opening movie, title demo, Juniper's introduction,
-- name entry and the starter gift.
local Demo=require("src.core.game5.native.SingleDemo")
local Title=require("src.core.game5.native.SingleTitle")
local M={}

local function hit(action,x,y,w,h)
  return {action=action,hidden=true,dx=x or 0,dy=y or 0,dw=w or 256,dh=h or 192}
end
local advance={base=1,hit("a")}

-- The title demo exchanges physical screens for the close-up sequence.
-- Two colors on the logo identify which texture contains it this frame.
local function logo(view,i)
  local r,g,b=view:pixel(i,53,60)
  local u,v,w=view:pixel(i,128,45)
  return r>g and g>b+8 and w>v and v>u
end

local titleShader,nameShader
local quads={}
local function sprite(game,screen,x,y,w,h,dx,dy,k,shader)
  local g=love.graphics
  local q=quads[y]
  if not q then
    q=g.newQuad(x,y,w,h,256,192)
    quads[y]=q
  end
  g.push("all")
  g.setColor(1,1,1,1)
  g.setShader(shader)
  g.draw(game.textures[screen],q,dx,dy,0,k,k)
  g.pop()
end

-- Preserve the black edge of the letters while removing the black
-- background. The logo draws at one output pixel per cartridge pixel.
local function drawTitle(game,f,view,layer)
  if not titleShader then
    titleShader=love.graphics.newShader([[
      float ink(vec3 c,vec2 p) {
        return step(0.16,max(c.r,max(c.g,c.b))) *
               max(step(0.28,p.y),step(0.04,abs(c.b-c.r)));
      }
      vec4 effect(vec4 tint,Image image,vec2 p,vec2 screen) {
        vec3 c=Texel(image,p).rgb;
        if (ink(c,p)>0.0) return vec4(c,1.0);
        vec2 x=vec2(1.0/256.0,0.0), y=vec2(0.0,1.0/192.0);
        float edge=ink(Texel(image,p-x).rgb,p-x)+ink(Texel(image,p+x).rgb,p+x)
                  +ink(Texel(image,p-y).rgb,p-y)+ink(Texel(image,p+y).rgb,p+y);
        return vec4(0.0,0.0,0.0,min(edge,1.0));
      }
    ]])
  end
  sprite(game,layer.logo,26,32,204,122,4,4,0.5,titleShader)
  sprite(game,layer.logo,82,161,92,14,158,177,1,titleShader)
end

local function title(view)
  local i=logo(view,1) and 1 or logo(view,2) and 2
  if not i then return advance end
  return {base=3-i,{draw=drawTitle,logo=i,dx=0,dy=0,dw=256,dh=192,action="a"}}
end

-- The first line of the prompt fits above the typed name. Preserve
-- letter shapes, including the empty-name warning, on the dark panel.
local function drawPrompt(game)
  if not nameShader then
    nameShader=love.graphics.newShader([[
      vec4 effect(vec4 tint,Image image,vec2 p,vec2 screen) {
        float v=Texel(image,p).r;
        return vec4(0.94,1.0,1.0,clamp((0.98-v)*1.6,0.0,1.0));
      }
    ]])
  end
  sprite(game,1,5,152,179,14,77,0,1,nameShader)
end

local function keyboard(view)
  if view:pixel(1,6,151)<218 then return 2 end
  return {base=2,{draw=drawPrompt,dx=77,dy=0,dw=179,dh=14,action="none"}}
end

local function story(view)
  -- The blue and pink bands are both visible only during selection.
  local r,_,b=view:pixel(1,8,34)
  local u,v,w=view:pixel(1,248,34)
  if b>r+55 and u>v+55 and u>w then
    local boy=b>175 and u<160
    local girl=u>175 and b<160
    if boy or girl then
      return {base=1,hit("a"),hit(boy and "a" or "left",0,0,128,146),
              hit(girl and "a" or "right",128,0,128,146)}
    end
  end
  -- Yes/No is a D-pad menu on the upper LCD. Tapping the unselected
  -- answer moves the cursor, a second tap confirms it.
  if view:pixel(1,252,98)<12 and view:pixel(1,237,117)>235 and
     view:pixel(1,252,137)>165 then
    local yes=view:pixel(1,180,112)<160
    return {base=1,hit("none"),hit(yes and "a" or "up",170,98,86,22),
            hit(yes and "down" or "a",170,120,86,22)}
  end
  return advance
end

-- Keep the Pokémon, type and name at native resolution. The left half
-- of the footer shows all three balls. The original prompt and Pick
-- button occupy the right half. Confirmation replaces both halves.
local function starter(view)
  local r,g,b=view:pixel(2,242,100)
  local u,v,w=view:pixel(2,242,123)
  local confirm=r==g and b>r and w>v+80 and v>u
  local a,c,d=view:pixel(1,10,146)
  local neutral=math.max(a,c,d)-math.min(a,c,d)<25
  local layers={base=0,{screen=1,y=neutral and 14 or 42,h=138,action="none"}}
  if confirm then
    layers[2]={screen=2,x=36,y=138,w=184,h=54,dy=138,action="none"}
    layers[3]={screen=2,x=184,y=84,w=72,h=54,dx=184,dy=138}
  else
    layers[2]={screen=2,y=30,h=108,dx=0,dy=138,dw=128,dh=54}
    layers[3]={screen=2,x=64,y=138,w=128,h=54,dx=128,dy=138}
    -- A tap on a silhouette selects the corresponding ball as well.
    for i=0,2 do
      layers[#layers+1]={screen=2,hidden=true,x=55+i*60,y=i==1 and 58 or 87,
                         w=20,h=20,dx=21+i*74,dy=0,dw=66,dh=64}
    end
  end
  return layers
end

function M.layout(game,f,view)
  local menu=Title.layout(f,view)
  if menu then return menu end
  if f.overlay==223 then return starter(view) end
  if f.overlay==194 or (f.overlay==215 and f.sub==194) then return keyboard(view) end
  if f.overlay==203 then return Demo.layout(game,f,view) end
  if f.root==179 then return advance end
  if f.root~=88 then return end
  if f.sub==1 then return title(view) end
  if f.sub==194 then return keyboard(view) end
  if f.sub==204 then return story(view) end
  return 1
end

return M
