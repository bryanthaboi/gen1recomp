-- What Chatter does in the field (script 8900): Chatot learns a saying.
local Animation=require("src.import.gen5.Animation")
local Art=require("src.core.game4.UiArt")
local Boxes=require("src.core.game4.field.Boxes")
local Chatot=require("src.core.game4.Chatot")
local Movement=require("src.core.game4.field.Movement")
local Notice=require("src.core.game4.field.Notice")
local Portrait=require("src.core.game4.battle.Portrait")
local Shiny=require("src.core.game4.battle.Shiny")

-- The message has been read but stays on the screen until the next one.
local function linger(s)
  if not s.pending then return end
  local text=s.pending:gsub("[\r\n\f]+$","")
  s:flush()
  local view=Notice.of(s.game)
  view.text,view.shown=text,#text
  s.flush=function(self,prompt)
    if not (self.pending or prompt) then return end
    self.flush,view.text=nil,nil
    return self:flush(prompt)
  end
end

-- How long the system may take to say yes, or somebody to speak.
local patience=10

return {ops={
  [89]={"ChatotHasCry","h",run=function(s,to) s:set(to,Chatot.valid(s.p.chatot)) end},
  [90]={"ChatotStartRecording","h",run=function(s,to)
    linger(s)
    local recorder=Chatot.recorder()
    if recorder then
      local left=patience
      coroutine.yield("task",{update=function(_,dt)
        left=left-dt
        return recorder:poll() or left<=0
      end})
      if not recorder.heard then recorder:finish();recorder=nil end
    end
    s.recorder=recorder
    s:set(to,recorder~=nil)
  end},
  [91]={"ChatotStopRecording","",run=function(s)
    s.saying=s.recorder and s.recorder:finish()
    s.recorder=nil
  end},
  [92]={"ChatotSaveRecording","",run=function(s) s.p.chatot=s.saying or s.p.chatot end},
  -- The picture of one from the party, which can move (render_window_icons.c).
  [547]={"ShowPartyMonPic","h",run=function(s,slot)
    local mon=s.p.party[s:get(slot)+1]
    Boxes.set(s.game,"picture",{species=Portrait.of(mon),female=mon.gender==1,shiny=Shiny.of(s.p,mon)})
  end},
  [548]={"AnimateMonPic","",run=function(s)
    local picture=Boxes.get(s.game,"picture")
    if picture then
      picture.moves=assert(Animation.nanr(Art.member(s.cart,"a/0/3/8",47)))
      picture.at=s.game.time
    end
  end},
  [549]={"WaitMonPicAnim","h",run=function(s)
    linger(s)
    local picture=Boxes.get(s.game,"picture")
    if not (picture and picture.at) then return end
    -- It takes 53 updates. This may only wait for what is left of them.
    local left=53/Movement.rate
    coroutine.yield("task",{update=function(_,dt)
      left=left-dt
      return Boxes.frame(s.game,picture)==6 or left<=0
    end})
  end},
}}
