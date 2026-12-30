-- Pictures that can be released, for tests that open a screen with sprites.
for _,object in ipairs({love.graphics.newImage("x"),love.image.newImageData(1,1)}) do
  getmetatable(object).release=getmetatable(object).release or function() end
end
