-- src/application/vs_recorder/vs_recorder_video_transfer.c:1241
local Info = require("src.core.game4.recorder.Info")
local Net = require("src.core.game4.recorder.Net")
local Save = require("src.core.game4.recorder.Save")
local Send = {}

function Send.run(self)
  local Menu=require("src.core.game4.recorder.Menu")
  local p,sub=self.p,self.sub
  Menu.away(self,true)
  self.menu=table.remove(self.menus)
  self.hidden[#self.hidden]=nil
  local mon=p.favourite
  local card={greeting=Info.greeting(p)}
  if mon and mon.species>0 and not mon.egg then card.favourite={species=mon.species,form=mon.form or 0} end
  local number,why=Net.wait(self,sub,119,function(videos) return videos:send(Save.video(p),card,Net.breath()) end)
  if number then Net.tell(self,sub,self:text(295,number:sub(1,2),number:sub(3,7),number:sub(8,12)))
  else Net.trouble(self,sub,why) end
  Menu.home(self)
end

return Send
