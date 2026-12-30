-- Easy Chat (ov110) runs directly or as a child of the Mail editor.
-- Its sentence panel slides from the touch LCD to the upper LCD once
-- a blank has been picked. Keep it visible throughout word selection.
local M={}

-- Group buttons are disabled while choosing a slot. The instruction
-- window fits over them, clear of the editable text and footer.
local edit={base=2,
  {screen=1,x=16,y=32,w=224,h=72,dx=16,dy=60,action="none"},
}

-- In Group Mode the original grid fits between the sentence and the
-- instructions. Keep Select and Back live in the two bottom corners.
local groups={base=2,
  {screen=1,y=144,h=48,action="other"},
  {screen=1,x=24,y=44,w=208,h=48,dx=40,dy=144,dw=190,action="other"},
}

-- The alphabet and scrollable list need the entire lower LCD. A single
-- transform keeps scrollbar drags continuous. Tap the sentence to read
-- the original full-size instructions, then tap again to return.
local words={base=2,
  {screen=1,y=146,h=44,action="other"},
  {screen=2,dy=44,dh=148},
}

local function editor(view)
  -- The stationary grid surrounds the instruction panel even when the
  -- sentence moves. Never interpret another anonymous child as Easy Chat.
  return view:pixel(1,0,0)==65 and view:pixel(1,1,1)==40
      and view:pixel(1,8,8)==65 and view:pixel(1,23,59)==251
end

function M.layout(game,f,view)
  local child=f.overlay==-1 and f.root==-1
  if f.overlay==110 or (child and (f.sub==110 or f.sub==4)) then
    if not editor(view) then return end
    -- Orange left edge of the sentence window, above the LCD hinge.
    local r,g,b=view:pixel(1,3,165)
    if r==219 and g==56 and b==8 then
      if view:pixel(2,8,8)==56 and view:pixel(2,16,32)==56 and
         view:pixel(2,20,35)==32 then return groups end
      return words
    end
    return edit
  end
  if f.overlay==136 or (child and f.sub==136) then return 2 end
end

return M
