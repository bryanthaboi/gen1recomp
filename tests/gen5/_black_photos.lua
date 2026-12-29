-- Musical Photos for tests, by a number.
local Photos={}
function Photos.make(n)
  local cast={}
  for i=1,4 do
    local id=i==1 and 495 or ({501,498,16,25,133,519,590})[(n+i)%7+1]
    cast[i]={id=id,form=0,gender=(n+i)%2,top=i==2,worn={{slot=0,id=(n*7+i)%30},{slot=3,id=(n*3+i)%30+30,angle=i==1 and -910 or nil}}}
  end
  return {show=n%4+1,year=2010+n%20,month=n%12+1,day=n%28+1,cast=cast}
end
return Photos
