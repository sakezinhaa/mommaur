-- Braille sub-cell geometry renderer (2x4 dots per terminal cell).
local Braille={}; Braille.__index=Braille
-- Standard Braille dot mapping, indexed by [dx + 1][dy + 1].
local map={{0x01,0x02,0x04,0x40},{0x08,0x10,0x20,0x80}}
function Braille.new(w,h) return setmetatable({w=w or 80,h=h or 24,cells={}},Braille) end
function Braille:clear() self.cells={} end
function Braille:set(px,py,on)
 px=math.floor(px); py=math.floor(py)
 if px<0 or py<0 or px>=self.w*2 or py>=self.h*4 then return end
 local cx=math.floor(px/2)+1; local cy=math.floor(py/4)+1; local dx=px%2; local dy=py%4
 local key=(cy-1)*self.w+cx; local mask=self.cells[key] or 0; local bit=map[dx+1][dy+1]
 if on~=false then mask=mask|bit else mask=mask&~bit end
 self.cells[key]=mask
end
function Braille:line(x0,y0,x1,y1,on)
 x0=math.floor(x0);y0=math.floor(y0);x1=math.floor(x1);y1=math.floor(y1)
 local dx=math.abs(x1-x0); local sx=x0<x1 and 1 or -1; local dy=-math.abs(y1-y0); local sy=y0<y1 and 1 or -1; local err=dx+dy
 while true do self:set(x0,y0,on~=false); if x0==x1 and y0==y1 then break end; local e2=2*err; if e2>=dy then err=err+dy;x0=x0+sx end; if e2<=dx then err=err+dx;y0=y0+sy end end
end
function Braille:circle(cx,cy,r,from,to,on)
 from=from or 0; to=to or math.pi*2; local steps=math.max(12,math.floor(r*5))
 for i=0,steps do local a=from+(to-from)*(i/steps); self:set(math.floor(cx+math.cos(a)*r),math.floor(cy+math.sin(a)*r),on~=false) end
end
function Braille:render(canvas,ox,oy,fg,bg,unicode)
 ox=ox or 1;oy=oy or 1; unicode=unicode~=false
 for cy=1,self.h do for cx=1,self.w do local mask=self.cells[(cy-1)*self.w+cx] or 0
  if mask~=0 then local ch=unicode and utf8.char(0x2800+mask) or "#"; canvas:set(ox+cx-1,oy+cy-1,ch,fg,bg) end
 end end
end
return Braille
