local DSHooks = require("src.mods.DSHooks")
local Runtime = require("src.mods.Runtime")
local clip = require("src.core.TextClip").clip
local DSSpeech = {}
DSSpeech.__index = DSSpeech

function DSSpeech.start(game)
  local self = setmetatable({ game = game, index = 0, answers = {} }, DSSpeech)
  if DSHooks.live(game) and Runtime.wants("intro.oak_speech.started") then
    Runtime.emit("intro.oak_speech.started", { speech = self, steps = {} })
  end
  return self
end

function DSSpeech:step(id, text)
  self.index = self.index + 1
  if not (DSHooks.live(self.game) and Runtime.wants("intro.oak_speech.step")) then return end
  Runtime.emit("intro.oak_speech.step", { speech = self, step = { id = id, text = text }, index = self.index })
end

function DSSpeech:answer(label, value)
  self.answers[label] = value
  if not (DSHooks.live(self.game) and Runtime.wants("intro.oak_speech.answered")) then return end
  Runtime.emit("intro.oak_speech.answered", { speech = self, step = { id = label }, index = self.index,
    label = label, value = value, saveKey = label })
end

function DSSpeech:finish()
  local name, gender = self.answers.name, self.answers.gender
  if DSHooks.live(self.game) and Runtime.wants("intro.oak_speech.finished") then
    Runtime.emit("intro.oak_speech.finished", { speech = self, answers = self.answers })
    local answers = self.answers
    local changed = type(answers.name) == "string" and clip(answers.name, 7) or ""
    if changed ~= "" then name = changed end
    if answers.gender == 0 or answers.gender == 1 then gender = answers.gender end
  end
  return name, gender
end

return DSSpeech
