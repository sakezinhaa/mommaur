-- Reusable motion curves. All functions accept and return normalized values.
local M={}
function M.linear(t) return math.max(0,math.min(1,t)) end
function M.ease_in(t) t=math.max(0,math.min(1,t)); return t*t end
function M.ease_out(t) t=math.max(0,math.min(1,t)); return 1-(1-t)*(1-t) end
function M.ease_in_out(t) t=math.max(0,math.min(1,t)); if t<.5 then return 2*t*t else return 1-(-2*t+2)^2/2 end end
function M.cubic(t) t=math.max(0,math.min(1,t)); return t*t*t end
function M.exponential(t) t=math.max(0,math.min(1,t)); if t==0 then return 0 elseif t==1 then return 1 end; return t<.5 and 2^(20*t-10)/2 or (2-2^(-20*t+10))/2 end
function M.smoothstep(t) t=math.max(0,math.min(1,t)); return t*t*(3-2*t) end
function M.spring(t,damping)
 t=math.max(0,math.min(1,t)); damping=damping or .72
 return 1-math.exp(-6*t)*math.cos((1-damping)*12*t)
end
function M.damped_spring(t,damping)
 t=math.max(0,math.min(1,t)); damping=damping or .82
 return 1-math.exp(-5*t)*math.cos(damping*10*t)
end
return M
