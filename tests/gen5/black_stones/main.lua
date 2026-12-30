-- Prepared snapshots. Compare each frame to the same scene without the
-- selected effect, keeping the player, walls and all other actors intact.
local function verify()
  local file=assert(io.open(assert(os.getenv("BLACK_ROM")),"rb"))
  local field=require("src.core.game5.Field").new(require("src.import.gen5.Cart").open(file:read("*a")))
  file:close()
  local Route=require("src.core.game5.field.Route")
  local color=love.graphics.newCanvas(256,192)
  local depth=love.graphics.newCanvas(256,192,{format="depth24",readable=false})
  local p={map="zone:195",x=16,y=39,season=1,dir="left",stage=5,vars={},flags={}}
  local actors=field.actors
  local function render(label,index,time,x,y,level)
    local function draw(hidden)
      function field:actors(player)
        local list=actors(self,player)
        if hidden then
          for i,a in ipairs(list) do
            if a.stone==index then table.remove(list,i) break end
          end
        end
        return list
      end
      love.graphics.setCanvas({color,depthstencil=depth})
      love.graphics.clear(0,0,0,1,0,1)
      field:draw(p,time)
      love.graphics.setCanvas()
      return color:newImageData()
    end
    local land,frame=draw(true),draw(false)
    assert(require("src.core.game5.field.StoneView").height(field,p,x,y)==level*16)
    local sx,sy,k=Route.project({player=p,field=field},x,y,0)
    local body,shadow=0,0
    for py=0,191 do for px=0,255 do
      local r,g,b=land:getPixel(px,py)
      local a,c,d=frame:getPixel(px,py)
      if math.abs(px-sx)<9*k and math.abs(r-a)+math.abs(g-c)+math.abs(b-d)>0.05 then
        if py<sy-9*k and py>sy-39*k then body=body+1 end
        if py>sy and py<sy+7*k then shadow=shadow+1 end
      end
    end end
    if os.getenv("BLACK_FRAMES") then
      local out=assert(io.open(os.getenv("BLACK_FRAMES").."/"..label..".png","wb"))
      out:write(frame:encode("png"):getString())
      out:close()
    end
    print(label,body,shadow)
    land:release()
    frame:release()
    assert(body>25 and shadow>5,"missing stone or shadow on "..label)
  end
  render("static",0,0,15,39,0)
  field.stoneMotion={index=0,map=p.map,started=0,duration=16/60,failed=false,x=15,y=39,dx=-1,dy=0,count=3}
  render("moving",0,8/60,14,39,0)
  field.stoneMotion.failed,field.stoneMotion.duration=true,45/60
  render("shake",0,23/60,15,39,0)
  field.stoneMotion=nil
  p.x,p.y=25,16
  render("raised",5,0,24,16,1)
end

function love.load()
  local ok,err=xpcall(verify,debug.traceback)
  love.graphics.setCanvas()
  print(ok and "Black stone scenes passed" or err)
  love.event.quit(ok and 0 or 1)
end
