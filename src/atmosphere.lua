-- Layered lavender atmosphere: volumetric light approximation, depth particles and parallax.
local Atmosphere={}; Atmosphere.__index=Atmosphere
local function rnd(seed) local x=math.sin(seed*12.9898)*43758.5453 return x-math.floor(x) end
local function quantize(c)
 local average=(c[1]+c[2]+c[3])/3; if average<=0 then return {0,0,0} end
 local level=math.max(0,math.min(255,math.floor(average/16+0.5)*16)); local scale=level/average
 local function channel(v) return math.max(0,math.min(255,math.floor(v*scale+.5))) end
 return {channel(c[1]),channel(c[2]),channel(c[3])}
end
local function make_particles(count,layer,unicode)
 local p={}
 for i=1,count do
  local depth=(layer==1 and 0.25 or (layer==2 and 0.55 or 0.85)) + rnd(i+layer*31)*0.18
  p[i]={x=rnd(i*3+layer),y=rnd(i*7+layer*13),depth=depth,phase=rnd(i*11+layer)*math.pi*2,
   speed=0.08+depth*0.16,size=layer==1 and 1 or (layer==2 and (rnd(i*17)>0.65 and 2 or 1) or 1),
   kind=layer==1 and (unicode and "·" or ".") or (rnd(i*19)>0.72 and (unicode and "○" or "o") or (unicode and "·" or "."))}
 end
 return p
end
function Atmosphere.new(w,h,theme,config)
 config=config or {}; local unicode=theme.unicode
 local density=config.particles or 30; local reduced=config.reduced_motion
 local far=density<=0 and 0 or math.max(8,math.floor(density*0.55)); local mid=density<=0 and 0 or math.max(5,math.floor(density*0.32)); local fore=density<=0 and 0 or math.max(2,math.floor(density*0.13))
 return setmetatable({w=w,h=h,theme=theme,layers={make_particles(far,1,unicode),make_particles(mid,2,unicode),make_particles(fore,3,unicode)},
  time=0,parallax_x=0,parallax_y=0,reduced=reduced,base_bg={},bg_styles={},cache_time=-1},Atmosphere)
end
function Atmosphere:set_size(w,h) self.w=w; self.h=h; self.cache_time=-1 end
function Atmosphere:set_parallax(x,y) self.parallax_x=x or 0; self.parallax_y=y or 0 end
function Atmosphere:update(dt)
 if self.reduced then return end
 self.time=self.time+dt
end
function Atmosphere:rebuild()
 local T=self.theme; local w,h=self.w,self.h; self.base_bg={}
 local lights={{x=0.18+math.sin(self.time*0.07)*0.04,y=0.22+math.cos(self.time*0.05)*0.03,r=0.52,c=T.colors.royal_lavender,i=0.32},
  {x=0.82+math.cos(self.time*0.06)*0.05,y=0.68+math.sin(self.time*0.04)*0.04,r=0.46,c=T.colors.pastel_pink,i=0.20},
  {x=0.52+math.sin(self.time*0.03)*0.08,y=0.46,r=0.72,c=T.colors.soft_lilac,i=0.12}}
 for y=1,h do for x=1,w do
  local nx=(x-1)/math.max(1,w-1); local ny=(y-1)/math.max(1,h-1); local light=0; local tint=T.colors.deep_aubergine
  for _,l in ipairs(lights) do local dx=nx-l.x; local dy=ny-l.y; local d=math.sqrt(dx*dx+dy*dy); local v=math.max(0,1-d/l.r); light=light+v*v*l.i; tint=T:mix(tint,l.c,v*l.i) end
  local base=T.colors.midnight_violet
  if light>0.01 then base=T:mix(base,tint,math.min(0.72,light)) end
  base=quantize(base); local key=table.concat(base,",")
  self.base_bg[(y-1)*w+x]=self.bg_styles[key] or T:bg(base); self.bg_styles[key]=self.base_bg[(y-1)*w+x]
 end end
 self.cache_time=self.time
end
function Atmosphere:draw(canvas)
 if self.cache_time<0 or math.abs(self.cache_time-self.time)>0.12 then self:rebuild() end
 local T=self.theme
 for y=1,self.h do for x=1,self.w do canvas:set(x,y," ","",self.base_bg[(y-1)*self.w+x] or T:bg(T.colors.midnight_violet)) end end
 for li,layer in ipairs(self.layers) do
  for _,p in ipairs(layer) do
   local t=self.time*(self.reduced and 0 or 1); local depth=p.depth
   local px=p.x+math.sin(t*p.speed+p.phase)*0.025*depth+self.parallax_x*depth*0.012
   local py=p.y+math.cos(t*p.speed*0.73+p.phase)*0.018*depth+self.parallax_y*depth*0.008
   px=px-math.floor(px); py=py-math.floor(py)
   local x=1+math.floor(px*(self.w-1)); local y=1+math.floor(py*(self.h-1))
   local pulse=self.reduced and 0.65 or (0.58+0.22*math.sin(t*0.8+p.phase))
   local col=li==1 and T.colors.muted_purple or (li==2 and T.colors.soft_lilac or T.colors.pastel_pink)
   col=T:mix(T.colors.midnight_violet,col,pulse)
   local ch=p.kind; if p.size>1 and unicode and li>1 then ch=(p.kind=="○" and "◌" or "•") end
   canvas:set(x,y,ch,T:fg(col),nil)
   if li==3 and unicode and p.size>1 then canvas:set(x+1,y,"·",T:fg(T:mix(T.colors.midnight_violet,T.colors.blush,0.35)),nil) end
  end
 end
end
return Atmosphere
