-- Large circular block/Braille progress instrument. Percentages use real measurements
-- and are interpolated between them; unknown totals remain indeterminate.
local CircularProgress={}; CircularProgress.__index=CircularProgress
local BlockRenderer=require("block_renderer"); local Braille=require("braille")
local function clamp(v,a,b) return math.max(a,math.min(b,v)) end
local function percent_text(value) value=tonumber(value) or 0; return string.format("%07.3f%%",clamp(value,0,100)) end
local function clean(s) return tostring(s or ""):gsub("[%z\1-\31\127]","?") end
function CircularProgress.new(theme) return setmetatable({theme=theme,blocks=BlockRenderer.new(theme)},CircularProgress) end
function CircularProgress.draw(self,canvas,cx,cy,rx,state)
 state=state or {}; local T=self.theme; local known=state.known==true; local total=tonumber(state.total) or 0; local current=tonumber(state.current) or 0
 local measured=known and total>0 and (current/total*100) or 0
 local value=state.value~=nil and clamp(tonumber(state.value) or measured,0,100) or clamp(measured,0,100); local progress=known and value/100 or 0
 local entrance=state.reduced and 1 or (state.entrance or 1); rx=math.max(3,rx*(0.82+0.18*clamp(entrance,0,1))); local ry=math.max(3,math.floor(rx*0.48)); local t=state.time or 0; local status=state.status or "running"; local unicode=T.unicode
 local bg=state.background
 -- Sparse Braille points make a fine orbit without competing with the block ring.
 if unicode then
  local b=Braille.new(canvas.w,canvas.h); local dotcx=(cx-1)*2+1; local dotcy=(cy-1)*4+2
  for i=0,47 do if i%3==0 then local a=i/48*math.pi*2; b:set(dotcx+math.cos(a)*(rx*2+4),dotcy+math.sin(a)*(ry*4+4),true) end end
  b:render(canvas,1,1,T:fg(T:mix(T.colors.midnight_violet,T.colors.muted_purple,0.45)),bg,true)
 end
 -- Preserve negative space around the percentage and label.
 for y=math.max(1,math.floor(cy-ry+2)),math.min(canvas.h,math.ceil(cy+ry-2)) do for x=math.max(1,math.floor(cx-rx+2)),math.min(canvas.w,math.ceil(cx+rx-2)) do
  local dx=(x-cx)/math.max(1,rx-2); local dy=(y-cy)/math.max(1,ry-2); if dx*dx+dy*dy<0.90 then canvas:set(x,y," ","",bg) end
 end end
 local ring_progress=progress
 self.blocks:ring(canvas,cx,cy,rx,ry,1.25,ring_progress,{time=t,indeterminate=not known and status~="error",active=state.active==true,secondary=true,particles=true,reduced=state.reduced,background=bg,
  base_color=status=="error" and T.colors.pastel_pink or T.colors.muted_purple})
 local center=status=="error" and "ERROR" or (known and percent_text(value) or "---.---%")
 local center_color=status=="error" and T.colors.pastel_pink or (status=="done" and T.colors.blush or T.colors.light_lavender)
 canvas:text(cx-math.floor(#center/2),cy,center,T:fg(center_color),bg,#center)
 local label=state.label or (status=="done" and "COMPLETE" or (status=="error" and "TRANSFER FAILED" or (known and "TRANSFERRED BYTES" or "WAITING FOR SIZE")))
 canvas:text(cx-math.floor(#label/2),cy+2,label,T:fg(T.colors.mist),bg,#label)
 if state.detail then local detail_y=state.detail_y or (cy+3); local detail=clean(state.detail); canvas:text(cx-math.floor(#detail/2),detail_y,detail,T:fg(T.colors.soft_lilac),bg,#detail) end
 return value
end
function CircularProgress.percent_text(value) return percent_text(value) end
return CircularProgress
