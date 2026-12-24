-- Small damped-spring integrator used by selection and tab indicators.
local M={}; M.__index=M
function M.new(value) return setmetatable({value=value or 0,target=value or 0,velocity=0},M) end
function M:set(target) self.target=target; return self end
function M:update(dt,stiffness,damping)
 dt=math.max(0,math.min(dt or 0,.1)); stiffness=stiffness or 150; damping=damping or 20
 local steps=math.max(1,math.ceil(dt/(1/120))); local h=dt/steps
 for _=1,steps do
  local force=(self.target-self.value)*stiffness-self.velocity*damping
  self.velocity=self.velocity+force*h; self.value=self.value+self.velocity*h
 end
 return self.value
end
function M:snap(value) self.value=value or self.target; self.target=self.value; self.velocity=0; return self.value end
return M
