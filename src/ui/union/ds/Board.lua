local Board = require("src.online.union.Board")
local Participant = require("src.online.union.Participant")
local Strings = require("src.core.Strings")
local Talk = require("src.ui.union.ds.Talk")
local Text = require("src.ui.union.ds.Text")

local UI = {}

local function national(mon) return tonumber(mon.species or mon.id) end

local function isEgg(mon) return mon.egg and true or false end

local function typesOf(session, mon)
  local species = not isEgg(mon) and session.host:data().species[national(mon)]
  return species and species.types or {}
end

function UI.clear(session)
  if not session.boardEntry then return end
  session.boardEntry = nil
  if session.state == "joined" then session.room:setBoard(false) end
end

local function open(session)
  session:uiOpen("board")
  if session.state ~= "joined" then
    Talk.say(session, Text.error(session.err or "offline"))
    return
  end
  local e, here = session.boardEntry, false
  for _, mon in ipairs(session.host:party()) do here = here or e and e.mon == mon end
  if not here then UI.clear(session) end
  session.ui.skin:sfx("select")
  return true
end

function UI.pickType(session, onPick)
  local items = {}
  for i, name in ipairs(Board.types(session.host.gen)) do items[i] = { label = session.ui.skin:typeName(name), value = name } end
  items[#items + 1] = { label = Strings(Text.CANCEL) }
  session.ui:list(Strings(Text.BOARD), items, function(item) onPick(item and item.value) end)
end

-- pokefirered/src/union_room.c:3320
function UI.register(session)
  local function cancel() Talk.say(session, Text.say("regCanceled")) end
  Talk.say(session, Text.say("whichMon"), function()
    session.host:pickMon(function(mon)
      if not mon then return cancel() end
      Talk.say(session, Text.say("chooseType"), function()
        UI.pickType(session, function(typeName)
          local entry = typeName and Board.entry(national(mon), mon.level, typeName)
          if not entry then return cancel() end
          session.room:setBoard(entry)
          session.boardEntry = { mon = mon, board = entry }
          Talk.say(session, Text.say("completed"))
        end)
      end)
    end)
  end)
end

-- pokefirered/src/union_room.c:3264
function UI.attendant(session)
  if not open(session) then return end
  local e = session.boardEntry
  if e then
    local name = session.host:data().species[e.board.species].name
    return session.ui:ask(Text.say("cancelReg", tostring(e.board.level), name), function(yes)
      if not yes then return session:uiDone() end
      UI.clear(session)
      Talk.say(session, Text.say("regCanceled2"))
    end)
  end
  local function menu(text)
    session.ui:menu(text, Text.BOARD_MENU, function(i)
      if i == 1 then return UI.register(session) end
      if i == 2 then return menu(Text.say("info")) end
      session:uiDone()
    end)
  end
  menu(Text.say("welcome"))
end

-- pokefirered/src/union_room.c:3373
function UI.check(session)
  if not open(session) then return end
  local data = session.host:data()
  local function board()
    local items = {}
    for _, o in ipairs(Board.offers(session.room, data.dexMax)) do
      items[#items + 1] = { label = data.species[o.species].name, right = Strings("Lv. %d", o.level), value = o }
    end
    items[#items + 1] = { label = Strings(Text.CANCEL) }
    session.ui:list(Strings(Text.BOARD), items, function(item)
      if not (item and item.value) then return session:uiDone() end
      UI.pick(session, item.value, board)
    end)
  end
  Talk.say(session, Text.say("checked", session.host:ctx().name), board)
end

-- pokefirered/src/union_room.c:3404
function UI.pick(session, o, reopen)
  local p = session.room:member(o.p.id) or o.p
  local lists = {}
  for i, mon in ipairs(session.host:party()) do lists[i] = typesOf(session, mon) end
  if not Board.hasType(lists, o.typeName) then
    return Talk.say(session, Text.say("noType", session.ui.skin:typeName(o.typeName or "?"), p.name), reopen)
  end
  session.ui:ask(Text.say("askBoard", p.name), function(yes)
    if not yes then return session:uiDone() end
    if Participant.busy(p) then return Talk.say(session, Text.say("busy", p.name)) end
    session:uiOpen("talk")
    Talk.invite(session, p, "xg_trade")
  end)
end

return UI
