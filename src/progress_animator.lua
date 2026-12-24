local Easing=require("easing")
local M={}; M.__index=M
local function clamp(v) return math.max(0,math.min(100,v)) end
function M.new() return setmetatable({known=false,value=nil,target=nil,from=0,started=nil,duration=.35},M) end
function M:reset() self.known=false; self.value=nil; self.target=nil; self.from=0; self.started=nil end
function M:update(key,known,target,now,reset,reduced)
 if not known or target==nil then self.key=key; self.known=false; self.value=nil; self.target=nil; self.started=nil; return nil end
 target=clamp(target)
 if reset or not self.known or self.value==nil then
  self.key=key; self.known=true; self.value=target; self.target=target; self.from=target; self.started=nil
  return target
 end
 if key~=self.key or target~=self.target then
  self.key=key; self.from=self.value; self.target=target; self.started=now
 end
 if reduced then self.value=target; self.started=nil; return target end
 if self.started then
  local t=Easing.smoothstep((now-self.started)/self.duration)
  self.value=self.from+(self.target-self.from)*t
  if t>=1 then self.value=target; self.started=nil end
 end
 return self.value
end
return M
