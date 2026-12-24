-- Fixed-step animation clock. update(now) accepts an absolute monotonic timestamp;
-- step(dt) advances deterministic simulation time directly for tests/replayers.
local M={}; M.__index=M
local MAX_FRAME_DELTA=0.1
local DEFAULT_STEP=1/60
local function advance(self,delta)
 if delta<0 then delta=0 end
 self.raw_delta=delta
 self.delta=math.min(delta,MAX_FRAME_DELTA)
 -- Retain all admitted time; no elapsed simulation time is thrown away.
 self.accumulator=self.accumulator+delta
 self.frame=self.frame+1
 -- Process at most 100 ms of backlog per rendered update; preserve the rest.
 local budget=math.min(self.accumulator,MAX_FRAME_DELTA)
 local steps=0
 while budget+1e-12>=self.step_size do
  local dt=self.step_size
  self.accumulator=self.accumulator-dt
  budget=budget-dt
  self.time=self.time+dt
  steps=steps+1
  for id,e in pairs(self.effects) do
   if self.effects[id]==e then
    local before=e.elapsed
    e.elapsed=e.elapsed+dt
    if e.update then e.update(e,dt,self.time) end
    if e.duration and e.elapsed+1e-12>=e.duration then
     if e.finish then e.finish(e) end
     if self.effects[id]==e then self.effects[id]=nil end
    elseif e.elapsed<before then error("animation effect elapsed time moved backwards") end
   end
  end
 end
 self.last_steps=steps
 return steps
end
function M.new(fps,opts)
 opts=opts or {}; fps=tonumber(fps) or 45
 assert(fps>0 and fps<=1000,"fps must be in (0, 1000]")
 local clock=opts.clock or require("util").monotonic
 return setmetatable({fps=fps,step_size=opts.step_size or DEFAULT_STEP,time=0,delta=0,dt=0,raw_delta=0,
  accumulator=0,effects={},last=opts.now or clock(),clock=clock,frame=0,last_steps=0},M)
end
function M:update(now)
 now=now or self.clock(); local delta=now-self.last; self.last=now
 self.dt=math.min(math.max(delta,0),MAX_FRAME_DELTA)
 return advance(self,delta)
end
-- Deterministic explicit elapsed-time advancement; large durations are processed
-- in bounded chunks, matching the production frame-delta safety cap.
function M:step(seconds)
 assert(type(seconds)=="number" and seconds>=0,"step duration must be non-negative")
 local total=0
 while seconds>0 do local chunk=math.min(seconds,MAX_FRAME_DELTA); total=total+advance(self,chunk); seconds=seconds-chunk end
 self.dt=0
 return total
end
function M:add(id,duration,update,finish)
 assert(id~=nil,"effect id required")
 self.effects[id]={elapsed=0,duration=duration,update=update,finish=finish}
 return self.effects[id]
end
function M:cancel(id) local e=self.effects[id]; self.effects[id]=nil; return e~=nil end
function M:ease(t) t=math.max(0,math.min(1,t)); return t*t*(3-2*t) end
function M:interpolate(a,b,t) return a+(b-a)*self:ease(t) end
function M:rgb(phase) local h=(self.time*.12+(phase or 0))%1*6; local x=1-math.abs(h%2-1); local r,g,b=0,0,0; if h<1 then r,g=x,0 elseif h<2 then r,g=1,x elseif h<3 then g,b=1,x elseif h<4 then g,b=x,1 elseif h<5 then r,b=x,1 else r,b=1,x end; return math.floor(r*255),math.floor(g*255),math.floor(b*255) end
function M:fg(phase)
 local r,g,b=self:rgb(phase)
 if require("config").truecolor then return string.format("\27[38;2;%d;%d;%dm",r,g,b) end
 local ri,gi,bi=math.floor(r*5/255+.5),math.floor(g*5/255+.5),math.floor(b*5/255+.5)
 return string.format("\27[38;5;%dm",16+36*ri+6*gi+bi)
end
function M:bg(phase)
 local r,g,b=self:rgb(phase)
 if require("config").truecolor then return string.format("\27[48;2;%d;%d;%dm",r,g,b) end
 local ri,gi,bi=math.floor(r*5/255+.5),math.floor(g*5/255+.5),math.floor(b*5/255+.5)
 return string.format("\27[48;5;%dm",16+36*ri+6*gi+bi)
end
return M
