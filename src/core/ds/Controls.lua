-- Both DS engines reserve the shoulders for L/R and route trigger edges
-- and captured bindings through the same input paths.
local Input = require("src.core.Input")
local Controls = {}

-- A controller puts the buttons away until the next touch.
local function usingPad(game)
  if game.touchControls then game.touchControls:noteGamepad() end
end

-- Select held and B tilt the field, as in the other games.
function Controls.tilts(game,button,select)
  return select and not Input.captureArmed
    and require("src.core.GamepadMap").displayChordDigit(button)=="3" and game:tiltStep()==true
end

function Controls:gamepadpressed(joystick,button)
  usingPad(self)
  Input:padEventSeen(button)
  if Controls.tilts(self,button,Input:isDown("select")) then return end
  local action=not Input.captureArmed and Input:padAction(button,true)
  if action then return self:_cycleSpeed(action=="speedUp" and 1 or -1) end
  Input:gamepadpressed(joystick,button)
end

function Controls:gamepadaxis(joystick,axis,value)
  if math.abs(value)>0.5 then usingPad(self) end
  local trigger,phase=Input:triggerAxis(axis,value)
  if trigger then
    if phase=="pressed" then self:gamepadpressed(joystick,trigger)
    elseif phase=="released" then self:gamepadreleased(joystick,trigger) end
    return
  end
  local events=Input:stickAxisEvents(axis,value,joystick)
  if events then
    for _,event in ipairs(events) do
      if event.phase=="pressed" then self:gamepadpressed(joystick,event.button)
      else self:gamepadreleased(joystick,event.button) end
    end
  end
end

function Controls:joystickpressed(joystick,button)
  local map=require("src.core.GamepadMap")
  if map.ignoreRawForJoystick(joystick) or map.isAccelerometer(joystick) then return end
  usingPad(self)
  local action=not Input.captureArmed and Input:joyAction(button)
  if action then return self:_cycleSpeed(action=="speedUp" and 1 or -1) end
  Input:joystickpressed(joystick,button)
end

for _, name in ipairs({"keyreleased","gamepadreleased","joystickreleased"}) do
  Controls[name] = function(_, ...) Input[name](Input, ...) end
end
function Controls:joystickaxis(joystick,axis,value)
  -- A phone's motion sensor can be listed as a joystick.
  if math.abs(value)>0.5 and not require("src.core.GamepadMap").isAccelerometer(joystick) then usingPad(self) end
  Input:joystickaxis(joystick,axis,value)
end
function Controls:joystickhat(joystick,hat,direction)
  if direction~="c" then usingPad(self) end
  Input:joystickhat(joystick,hat,direction)
end

return Controls
