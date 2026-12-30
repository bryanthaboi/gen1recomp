-- Android's document picker shares a private staging directory with
-- the launcher. Only the native Black core reads or writes save slots.
local Preferences=require("src.core.game4.Preferences")
local SafeArea=require("src.core.SafeArea")
local Android={}
local picked,pickError="picked_save.sav","pick_error.flag"
local staged,done="pending_export.sav","export_done.flag"

local function pickFailure()
  local fs=love.filesystem
  local text=fs.read(pickError)
  if text==picked or text=="cancelled:"..picked then
    fs.remove(pickError)
    return text==picked and "Could not read the file." or "Import cancelled."
  end
end

local function import(game)
  local fs=love.filesystem
  -- The picker replaces this scratch copy. Never submit a result left by
  -- an earlier activity, including when opening the picker fails.
  pickFailure()
  if fs.getInfo(picked) and not fs.remove(picked) then
    return game:notice("Cannot prepare the save picker.")
  end
  if love.system.pickFile and love.system.pickFile("sav") then
    game.androidFile={phase="picker",timeout=10}
  else game:notice("Save picker unavailable.") end
end

local function export(game)
  local f=game.native.frame
  if f.slot_count==0 then return game:notice("Save your game first.") end
  local profile=game.player==2 and "partner" or "full"
  local dir="saves/black/"..profile.."/saves/exports/"
  local stem="Pokemon Black - Slot "..f.slot
  -- Match the core's collision convention. Never offer an earlier copy
  -- or start a document before the worker validates and flushes the slot.
  for i=1,999 do
    local name=stem..(i==1 and "" or " ("..i..")")..".sav"
    if not love.filesystem.getInfo(dir..name) then
      game:exportSave()
      if game.request then
        game.androidFile={phase="export",path=dir..name,name=name,slot=f.slot}
      end
      return
    end
  end
  game:notice("Export folder is full.")
end

function Android.result(game,result)
  local job=game.androidFile
  local fs=love.filesystem
  game.androidFile=nil
  if job.phase=="import" then fs.remove(picked) return end
  if result~=2 or job.phase~="export" or job.slot~=game.native.frame.slot then return end
  local data=fs.read(job.path)
  fs.remove(done)
  if data and #data==524288 and love.system.createFile and fs.write(staged,data)
      and love.system.createFile(job.name,fs.getSaveDirectory()) then
    game.androidFile={phase="destination",timeout=2}
    game.hint,game.hintTime=nil,nil
  else game:notice("Export kept in app storage.") end
end

-- A paused game never ticks these timers. Import reports cancellation
-- explicitly. Create Document only sets a marker for a successful write.
function Android.poll(game,dt)
  local job=game.androidFile
  if not job.timeout then return false end -- drain the native transfer
  local fs=love.filesystem
  job.timeout=job.timeout-dt
  local message
  if job.phase=="picker" then
    message=pickFailure()
    local info=fs.getInfo(picked,"file")
    if info and not message then
      game:importSavePath(fs.getSaveDirectory().."/"..picked,info.size)
      if game.request then
        job.phase,job.timeout="import",nil
        return false
      end
      fs.remove(picked)
    elseif not message and job.timeout>0 then return true
    elseif not message then message="No save selected." end
  else
    if fs.read(done)=="ok" then
      fs.remove(done)
      fs.remove(staged)
      message="Save exported."
    elseif job.timeout>0 then return true
    else message="Export kept in app storage." end
  end
  game.androidFile=nil
  if message then game:notice(message) end
  return true
end

-- Keep the default controls outside both LCDs. A centered lower screen
-- can otherwise disable the whole pad in portrait, or cover Start/Select
-- in landscape. Respect the player's skin cutout and custom positions.
function Android.fit(game)
  local pad=game.touchControls
  local x,y,s,across,down=Preferences.viewport(game.dualScreen)
  if not game.dualScreen then across,down=0,0 end
  local w,h=(512+across)*s,(384+down)*s
  if s<=0 then return end
  local l,t,sw,sh=SafeArea.windowRect()
  if pad:skin() then l,t,sw,sh=x,y,w,h
  elseif pad:visible() then
    local p=pad:layout()
    if not pad.positions then
      local bottom=math.min(p.start.cy,p.select.cy)-p.start.w*0.7
      local side=p.dpad.cx-l+p.dpad.w*0.65
      if sw>sh and sw-2*side>=sh*0.65 then
        l,sw=l+side,sw-2*side
      else
        bottom=math.min(bottom,p.dpad.cy-0.65*p.dpad.w,p.a.cy-0.65*p.a.w)
        if pad.shoulders then bottom=math.min(bottom,p.l.cy-0.65*p.l.w) end
        if pad:hotbarShown() then t=p.hotbar.cy+0.7*p.hotbar.w end
      end
      sh=bottom-t
    end
  end
  if sw<=0 or sh<=0 then return end
  local bar=game:atTitleMenu() and math.min(sw/256,sh/144) or 0
  local top=t+24*bar
  local k=math.min(1,sw/w,(sh-24*bar)/h)
  local left=l+(sw-k*w)/2
  local ty=math.max(top,math.min(y,t+sh-k*h))
  if pad.positions then pad:keepClear()
  else pad:keepClear(left,ty,k*w,k*h) end
  return {x=left-k*x,y=ty-k*y,k=k,bar=bar,bx=l+sw/2-128*bar,by=ty-24*bar}
end

function Android.toolbar(game,v)
  if v.bar==0 then return end
  local g=love.graphics
  g.origin()
  g.translate(v.bx,v.by)
  g.scale(v.bar)
  local b=game.options.buttons
  b:draw("Import .sav",0,0,96,false)
  b:draw("Export",96,0,80,false)
  b:draw("Settings",176,0,80,false)
end

function Android.point(game,v,x,y,drag)
  if v.bar>0 and y>=v.by and y<v.by+24*v.bar then
    local px=(x-v.bx)/v.bar
    if not drag and px>=0 and px<256 and game:atTitleMenu() then
      game:clearInput()
      if px<96 then import(game)
      elseif px<176 then export(game)
      else game:openRecomp() end
    end
    return
  end
  return (x-v.x)/v.k,(y-v.y)/v.k
end

return Android
