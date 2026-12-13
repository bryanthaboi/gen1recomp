local Fade = {}

Fade.CROSSFADE_FRAMES = 20

function Fade.crossfade(owner, image, key, advance)
  if not owner or key == nil then return nil, 1 end
  if owner.borderKey ~= key then
    owner.borderFrom = (owner.borderKey ~= nil) and owner.borderLast or nil
    owner.borderKey = key
    owner.borderFade = owner.borderFrom and 0 or nil
    if advance and advance > 1 then advance = 1 end
  end
  owner.borderLast = image
  if not owner.borderFade then return nil, 1 end
  owner.borderFade = owner.borderFade + (advance or 1)
  if owner.borderFade >= Fade.CROSSFADE_FRAMES then
    owner.borderFade, owner.borderFrom = nil, nil
    return nil, 1
  end
  return owner.borderFrom, owner.borderFade / Fade.CROSSFADE_FRAMES
end

function Fade.tick(owner)
  owner.borderTicks = math.min((owner.borderTicks or 0) + 1, Fade.CROSSFADE_FRAMES)
end

function Fade.consume(owner)
  local ticks = owner.borderTicks
  if ticks ~= nil then owner.borderTicks = 0 end
  return ticks
end

return Fade
