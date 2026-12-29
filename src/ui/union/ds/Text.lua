local GameVersion = require("src.core.GameVersion")
local Strings = require("src.core.Strings")

local Text = {}

Text.MENU = { Strings.source("Battle"), Strings.source("Trade"), Strings.source("Cancel") }
Text.BOARD_MENU = { Strings.source("Register"), Strings.source("Info"), Strings.source("Exit") }
Text.CANCEL = Strings.source("Cancel")
Text.BOARD = Strings.source("Trading Board")

local S = {
  what = Strings.source("What will you do with %s?"),
  busy = Strings.source("%s is busy right now."),
  waiting = Strings.source("Waiting for %s to answer…"),
  declined = Strings.source("%s said no."),
  timeout = Strings.source("%s didn't answer."),
  gone = Strings.source("%s left the Union Room."),
  refused = Strings.source("%s can't do that right now."),
  cancelled = Strings.source("The link has been canceled."),
  askBattle = Strings.source("%s wants to battle. Is that OK?"),
  askTrade = Strings.source("%s wants to trade. Is that OK?"),
  linking = Strings.source("Linking up with %s…"),
  readyBattle = Strings.source("Getting ready to battle %s…"),
  readyTrade = Strings.source("Getting ready to trade with %s…"),
  peerCancel = Strings.source("%s canceled."),
  standin = Strings.source("%s is playing %s.\fImport %s to see how they really look."),
  connecting = Strings.source("Connecting to the Union Room…"),
  offline = Strings.source("Couldn't connect.\fNo other Trainers can be seen now."),
  serverOld = Strings.source("The Union Room server is too old.\fNo other Trainers can be seen now."),
  clientOld = Strings.source("This game is too old to link up.\fUpdate it to meet other Trainers."),
  joinFailed = Strings.source("Couldn't enter the Union Room.\fNo other Trainers can be seen now."),
  lost = Strings.source("The link was lost. Reconnecting…"),
  lostForGood = Strings.source("Couldn't link up again.\fNo other Trainers can be seen now."),
  mismatch = Strings.source("Your games can't link up for this."),
  welcome = Strings.source("Welcome to the Trading Board. You may register your Pokémon and offer it up for a trade.\fWould you like to register one of your Pokémon?"),
  info = Strings.source("This Trading Board is used for offering a Pokémon for a trade.\fAll you need to do is register a Pokémon for a trade.\fAnother Trainer may offer a party Pokémon in return for the trade."),
  whichMon = Strings.source("Which of your party Pokémon will you offer in trade?"),
  chooseType = Strings.source("Please choose the type of Pokémon that you would like in the trade."),
  regCanceled = Strings.source("Registration has been canceled."),
  completed = Strings.source("Registration has been completed."),
  cancelReg = Strings.source("Cancel the registration of your Lv. %s %s?"),
  regCanceled2 = Strings.source("The registration has been canceled."),
  checked = Strings.source("%s checked the Trading Board."),
  noType = Strings.source("You don't have a %s-type Pokémon that %s wants."),
  askBoard = Strings.source("Would you like to ask %s to make a trade?"),
}
Text.S = S

function Text.clean(name)
  name = tostring(name or ""):gsub("[{}%c]", "")
  return name ~= "" and name or "?"
end

function Text.say(key, ...)
  local n = select("#", ...)
  local args = { ... }
  for i = 1, n do args[i] = Text.clean(args[i]) end
  return Strings(S[key], unpack(args, 1, n))
end

function Text.gameName(version)
  local info = GameVersion.VERSIONS[version or ""]
  return "Pokémon " .. tostring(info and info.label or version or "?")
end

function Text.needName(need)
  return type(need) == "table" and need[1] and Text.gameName(need[1]) or "?"
end

local CLOSED = { declined = "declined", timeout = "timeout", busy = "busy",
  offline = "gone", target_left = "gone", sender_left = "gone" }

function Text.closed(why, name) return Text.say(CLOSED[why or ""] or "refused", name) end

local ERRORS = { server_outdated = "serverOld", client_outdated = "clientOld", offline = "offline",
  lost = "lostForGood" }

function Text.error(code) return Text.say(ERRORS[code or ""] or "joinFailed") end

return Text
