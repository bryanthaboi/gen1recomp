-- field_camera.c. angle is the pitch, inv the reciprocal distance (zero for
-- the orthographic indoor camera), fov the half angle, y and z the offset of
-- the look-at point from the player. All angles are out of 65536. Preset 1
-- has no fov because its scale at the look-at point is already 0.999. far is
-- the far plane where it isn't 1200. No map uses presets 6 and 11.
local ortho = {distance=1563.537841796875, far=1735}
return {
  [0] = {angle=0xDD62, inv=1/666.922119, near=150, fov=0x5C1},
  [1] = {angle=0xE383, inv=1/404.39746, near=134, y=37, z=-15},
  [2] = {angle=0xE3C2, inv=1/666.922119, near=150, fov=0x5C1},
  [3] = {angle=0xF242, inv=1/666.922119, near=150, fov=0x5C1, y=30.61, z=-12.05},
  [4] = {angle=0xDC82, inv=0, near=150, ortho=ortho},
  [5] = {angle=0xDDA2, inv=1/465.622559, near=150, fov=0x881, z=-24, far=1160},
  [7] = {angle=0xE1E2, inv=1/666.922119, near=150, fov=0x5C1, y=23.77, z=-22.63},
  [8] = {angle=0xD922, inv=1/515.456, near=150, fov=0x770, far=900},
  [9] = {angle=0xD582, inv=1/667.922119, near=150, fov=0x5C1},
  [10] = {angle=0xDF42, inv=1/316.50122, near=150, fov=0xC81, y=12.37, z=-37.78, far=1700},
  [12] = {angle=0xDFE2, inv=1/666.922119, near=150, fov=0x5C1, z=-32, far=1700},
  [13] = {angle=0xF242, inv=1/666.922119, near=150, fov=0x5C1, y=30.61, z=-30.05, far=1700},
  [14] = {angle=0xD4C2, inv=1/666.922119, near=150, fov=0x5C1},
  [15] = {angle=0xDC82, inv=0, near=150, z=-46, ortho=ortho},
  [16] = {angle=0xD602, inv=1/666.922119, near=150, fov=0x5C1, far=900},
}
