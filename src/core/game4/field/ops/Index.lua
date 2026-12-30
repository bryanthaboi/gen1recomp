-- Field commands, one file for each part of the game. A file returns
--   {ops={[240]={"SetDynamicWarp","hhhhh",run=function(s,map,warp,x,z,dir) end}}}
-- with the name, the argument widths as in Opcodes.lua, and what to do. run
-- gets the script object and the arguments as they are in the script: s:get
-- turns a variable into its value, s.bank is the running script's message
-- bank, and coroutine.yield waits, as in Commands.lua. When the length of a
-- command varies, read=function(reader) returns the arguments instead, from
-- reader.b(), reader.h() and reader.w().
-- A command in one of these files comes before the same one in Commands.lua.
local Index={modules={
  "Common","Money","Lift","Lighthouse","CianwoodGym","Seals","Lake","Hideout","Partner","Costume",
  "Fashion","Buena","Phone","Roamers","FieldMoves","Flash","BlackthornGym","Services","Legend",
  "League","Ship","Train","VermilionGym","Celadon","FuchsiaGym","KantoRadio","Fossils","Oak",
  "ViridianGym","Rotom","Casino","Alph","Safari","BugContest","Photos","TrainerHouse","Mail",
  "Online","PalPark","Pokeathlon","Frontier","Apricorns","Sinjoh","MysteryGift","Chatter","Marts",
}}

-- Commands that are right to do nothing here.
Index.nothing={
  [0]="empty in the original",[1]="empty in the original",[247]="empty in the original",
  [437]="empty in the original",[486]="empty in the original",[490]="empty in the original",
  [491]="empty in the original",
  [93]="no script has it",[577]="no script has it",[578]="no script has it",
  [784]="loads program code",
  [52]="a message opens its own window",[56]="the sign's message opens it",
  [57]="the sign's message opens it",[58]="the sign's message opens it",[60]="the sign's message opens it",
  [96]="nobody walks during a script",[97]="nobody walks during a script",
  [98]="nobody walks during a script",[99]="nobody walks during a script",
  [150]="screens open over the field",[436]="screens open over the field",
  [315]="a light belongs to a person's number",[316]="a light belongs to a person's number",
  [324]="the lift is part of World.lua",[325]="the lift is part of World.lua",
  [474]="the trade keeps nothing open",
  [505]="the day decides the lottery number",
  [603]="the partner's movement ends at once",
  [815]="the lower screen follows the menu",
}

-- Commands that can be read, but have no effect yet. A file above that adds
-- one doesn't have to take it out of this list.
Index.waiting={}
for _,op in ipairs({156,164,188,189,376,377,425,493,615,616,617,706}) do
  Index.waiting[op]=true
end

-- modules maps a file name to what the file returned.
function Index.collect(modules)
  local ops,owner={},{}
  for name,module in pairs(modules) do
    for op,entry in pairs(module.ops) do
      if owner[op] then error(("Field command %d is in both %s and %s"):format(op,owner[op],name)) end
      assert(type(entry.run)=="function" and (entry.read or entry[2]),"Incomplete field command "..op)
      ops[op],owner[op]=entry,name
    end
  end
  return ops
end

local modules={}
for _,name in ipairs(Index.modules) do modules[name]=require("src.core.game4.field.ops."..name) end
Index.ops=Index.collect(modules)

return Index
