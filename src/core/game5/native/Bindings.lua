-- Black adds three physical DS buttons to the shared controls. The usual
-- Start shortcut is context-sensitive and remains available as Menu.
local Input=require("src.core.Input")
local BindingsMenu=require("src.ui.BindingsMenu")
local Bindings={}

local ds={
  {id="dsx",label="DS X",key="c",pad="x"},
  {id="dsy",label="DS Y",key="v",pad="y"},
  {id="dsstart",label="DS START",key="p",pad="rightstick"},
}
local buttons={}
for _,row in ipairs(BindingsMenu.GEN3_BUTTONS) do
  if row.id=="start" then
    for _,extra in ipairs(ds) do buttons[#buttons+1]=extra end
    row={id="start",label="MENU",key=row.key,pad=row.pad}
  end
  buttons[#buttons+1]=row
end

-- Inherit the machine's controls until the first Black-specific edit.
-- BindingsMenu swaps entries in place, so copy the individual rows too.
local function bindings(options)
  local source=type(options.game5)=="table" and options.game5.bindings or options.bindings
  local copy={}
  for id,b in pairs(source or {}) do
    copy[id]=type(b)=="table" and {key=b.key,pad=b.pad} or b
  end
  return copy
end

function Bindings.apply(options)
  local map=bindings(options)
  local keys,pads={},{}
  for _,b in pairs(map) do
    if type(b)=="string" then keys[b]=true
    elseif type(b)=="table" then
      if b.key then keys[b.key]=true end
      if b.pad then pads[b.pad]=true end
    end
  end
  -- Install the DS defaults before building the polling table. Explicit
  -- assignments (including a global remap to C or pad X) take priority.
  for _,row in ipairs(ds) do
    local b=map[row.id]
    if type(b)~="table" then b={key=b} end
    if not keys[row.key] then b.key=b.key or row.key end
    if not pads[row.pad] then b.pad=b.pad or row.pad end
    map[row.id]=b
  end
  Input:applyBindings(map)
end

function Bindings.configure(game,rows,menu)
  for _,row in ipairs(rows) do
    if row.id=="controls" then
      row.value=function() return #buttons.." OPTIONS" end
      row.activate=function(host)
        local options={bindings=bindings(game.host)}
        local proxy={
          input=host.input,stack=menu,save={options=options},
          writeOptions=function()
            if type(game.host.game5)~="table" then game.host.game5={} end
            game.host.game5.bindings=options.bindings or {}
            host:writeOptions()
          end,
        }
        local page=BindingsMenu.new(proxy,{buttons=buttons})
        page.commitBindings=function() Bindings.apply(game.host) end
        menu:push(page)
      end
      break
    end
  end
end

return Bindings
