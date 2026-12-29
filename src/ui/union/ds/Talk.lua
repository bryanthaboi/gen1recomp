local Participant = require("src.online.union.Participant")
local Text = require("src.ui.union.ds.Text")

local Talk = {}

Talk.ACTIVITIES = { "xg_battle", "xg_trade" }
Talk.LINK_SECONDS = 15

local function now()
  local t = love and love.timer and love.timer.getTime
  return t and t() or os.clock()
end

function Talk.say(session, text, after)
  session.ui:say(text, after or function() session:uiDone() end)
end

function Talk.wait(session, p, handle)
  local skin = session.ui.skin
  session.ui:hold(Text.say("waiting", p.name), function(w, key)
    if handle.state == "accepted" or handle.why == "crossed" then
      w:close()
      session:uiDone()
    elseif handle.state == "closed" then
      w:close()
      skin:sfx("wrong")
      Talk.say(session, Text.closed(handle.why, p.name))
    elseif key == "b" then
      session.abandoned[handle] = true
      w:close()
      skin:sfx("cancel")
      Talk.say(session, Text.say("cancelled"))
    end
  end)
end

function Talk.invite(session, p, activity)
  local handle, why = session.room:invite(p, activity)
  if not handle then return Talk.say(session, Text.closed(why, p.name)) end
  if handle.state == "closed" then return Talk.say(session, Text.closed(handle.why, p.name)) end
  Talk.wait(session, p, handle)
end

function Talk.menu(session, p)
  session.ui:menu(Text.say("what", p.name), Text.MENU, function(index)
    local activity = Talk.ACTIVITIES[index]
    if not activity then return session:uiDone() end
    local live = session.room:member(p.id) or p
    if Participant.busy(live) then return Talk.say(session, Text.say("busy", p.name)) end
    Talk.invite(session, live, activity)
  end)
end

function Talk.open(session, e)
  local p, entry = e.participant, e.avatar
  session:uiOpen("talk")
  session.ui.skin:sfx("select")
  local function body()
    if Participant.busy(session.room:member(p.id) or p) then
      return Talk.say(session, Text.say("busy", p.name))
    end
    Talk.menu(session, p)
  end
  if entry.standin or entry.hostStandin then
    return Talk.say(session, Text.say("standin", p.name, Text.gameName(p.game), Text.needName(entry.need)), body)
  end
  body()
end

function Talk.linking(session, name)
  local started = now()
  session.ui:hold(Text.say("linking", name), function(w)
    if session.room:xgRoom() then
      w:close()
      session:uiDone()
    elseif now() - started > Talk.LINK_SECONDS or session.state ~= "joined" then
      w:close()
      Talk.say(session, Text.say("cancelled"))
    end
  end)
end

function Talk.prompt(session, inv)
  local from = inv.from or {}
  local name = from.name or "?"
  session:uiOpen("prompt")
  local e = from.slot and session:entity(from.slot)
  if e and e.participant.id == inv.fromId then session:face(e) end
  session.ui.skin:sfx("call")
  session.ui:ask(Text.say(inv.mode == "trade" and "askTrade" or "askBattle", name), function(yes)
    local sent = session.room:reply(inv.id, yes)
    if not yes then return session:uiDone() end
    if not sent then return Talk.say(session, Text.say("gone", name)) end
    Talk.linking(session, name)
  end)
end

local HOLDS = {
  connecting = function(session) return session.state ~= "connecting" end,
  lost = function(session) return not session.lost end,
}

function Talk.notice(session, n)
  session:uiOpen("notice")
  local over = HOLDS[n.kind]
  if not over then return Talk.say(session, Text.error(n.code)) end
  session.ui:hold(Text.say(n.kind), function(w, key)
    if over(session) or key == "b" then
      w:close()
      session:uiDone()
    end
  end)
end

return Talk
