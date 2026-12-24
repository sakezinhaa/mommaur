-- Coordinate-based Unicode block renderer for rings, arcs and fractional coverage.
local BlockRenderer={}; BlockRenderer.__index=BlockRenderer
local function clamp(v,a,b) return math.max(a,math.min(b,v)) end
local atan2=math.atan2 or function(y,x) return math.atan(y,x) end
local function angle01(dx,dy) local a=atan2(dy,dx)+math.pi/2; if a<0 then a=a+math.pi*2 end; return a/(math.pi*2) end
function BlockRenderer.new(theme) return setmetatable({theme=theme},BlockRenderer) end
function BlockRenderer:fraction_char(coverage,dx,dy,unicode)
 coverage=clamp(coverage,0,1); if coverage<=0.04 then return nil end
 if not unicode then return coverage>0.45 and "#" or "." end
 if coverage>=0.82 then return "█" end
 if coverage>=0.58 then return "▓" end
 if coverage>=0.34 then return "▒" end
 if coverage>=0.16 then return "░" end
 if math.abs(dx)>math.abs(dy) then return dx<0 and "▌" or "▐" end
 return dy<0 and "▀" or "▄"
end
function BlockRenderer:ring(canvas,cx,cy,rx,ry,thickness,progress,opts)
 opts=opts or {}; local T=self.theme; local unicode=T.unicode; local t=opts.reduced and 0 or (opts.time or 0)
 local minr=math.max(1,math.min(rx,ry)); local band=math.min(0.28,math.max(0.035,thickness/(2*minr))); progress=clamp(progress or 0,0,1)
 local minx=math.max(1,math.floor(cx-rx-2)); local maxx=math.min(canvas.w,math.ceil(cx+rx+2)); local miny=math.max(1,math.floor(cy-ry-2)); local maxy=math.min(canvas.h,math.ceil(cy+ry+2))
 for y=miny,maxy do for x=minx,maxx do
  local dx=(x-cx)/rx; local dy=(y-cy)/ry; local d=math.sqrt(dx*dx+dy*dy); local dist=math.abs(d-1)
  if dist<=band then
   local a=angle01(dx,dy); local edge=clamp(1-dist/band,0,1); local active=progress>=1 or (progress>0 and a<=progress)
   local indeterminate=opts.indeterminate; local head=(t*0.32)%1; local active_head=false
   if indeterminate then local delta=(head-a+1)%1; active=delta<=0.22
   elseif opts.active then local delta=(head-a+1)%1; active_head=delta<=0.08; if active_head then active=true end end
   local col=opts.base_color or T.colors.muted_purple; local alpha=0.14
   if active then local mixv=opts.progress and (a/math.max(progress,0.001)) or a; col=T:mix(T.colors.royal_lavender,T.colors.soft_lilac,clamp(mixv,0,1)); alpha=0.88 end
   if active_head then col=T:mix(T.colors.soft_lilac,T.colors.blush,0.65); alpha=1 end
   if active and not indeterminate and not opts.active and progress<1 then local delta=(progress-a+1)%1; if delta<0.055 then col=T:mix(T.colors.soft_lilac,T.colors.blush,1-delta/0.055); alpha=1 end end
   if indeterminate and active then col=T:mix(T.colors.soft_lilac,T.colors.pastel_pink,0.45+0.35*math.sin(t*2+a*6)); alpha=1 end
   local ch=self:fraction_char(edge*alpha,dx,dy,unicode); if ch then canvas:set(x,y,ch,T:fg(col),opts.bg) end
  end
 end end
 -- A restrained secondary orbit and a traveling highlight.
 if opts.secondary then
  for i=0,71 do local a=i/72*math.pi*2; local x=math.floor(cx+math.cos(a)*(rx-2)); local y=math.floor(cy+math.sin(a)*(ry-1)); if (i/72)%1<=progress then canvas:set(x,y,T.unicode and "·" or ".",T:fg(T:mix(T.colors.muted_purple,T.colors.soft_lilac,0.35)),opts.bg) end end
 end
 if opts.particles and not opts.reduced then
  for i=1,5 do local a=(t*(0.12+i*0.015)+i/5)%1*math.pi*2; local x=math.floor(cx+math.cos(a)*(rx+2)); local y=math.floor(cy+math.sin(a)*(ry+1)); canvas:set(x,y,T.unicode and (i%2==0 and "·" or "•") or ".",T:fg(i%2==0 and T.colors.pastel_pink or T.colors.soft_lilac),opts.bg) end
 end
end
return BlockRenderer
