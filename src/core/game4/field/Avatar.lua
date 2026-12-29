-- src/union_room_avatar.c rotates the four choices by trainer ID.
local Avatar={}
local choices={"0123","1670","2345","3056","4127","5270","6341","7456"}
Avatar.classes={60,6,24,57,48,14,32,49,3,10,36,25,85,35,18,33}
Avatar.sprites={3,5,11,31,50,51,62,70,6,7,13,14,35,37,42,63}

-- A place in both lists.
function Avatar.choice(p,choice)
  local row=choices[p.trainerId%8+1]
  return tonumber(row:sub(choice+1,choice+1))+(p.sprite==97 and 9 or 1)
end

-- Which of the sixteen the player is, from 0.
function Avatar.type(p)
  for i,class in ipairs(Avatar.classes) do if class==p.avatarClass then return i-1 end end
  return Avatar.choice(p,0)-1
end

return Avatar
