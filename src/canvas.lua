-- Cell canvas with layered foreground/background composition and UTF-8 output.
local Canvas={}; Canvas.__index=Canvas
local function chars(s)
 local i=1
 return function()
  if i>#s then return nil end
  local b=s:byte(i); local len=b<128 and 1 or (b<224 and 2 or (b<240 and 3 or 4))
  local ch=s:sub(i,i+len-1); i=i+len; return ch
 end
end
function Canvas.new(w,h,theme) return setmetatable({w=w,h=h,theme=theme,cells={}},Canvas) end
function Canvas:set(x,y,ch,fg,bg)
 x=math.floor(x); y=math.floor(y)
 if x<1 or y<1 or x>self.w or y>self.h then return end
 local key=(y-1)*self.w+x; local cell=self.cells[key]
 if not cell then cell={}; self.cells[key]=cell end
 cell.ch=ch or " "; cell.fg=fg or ""; cell.bg=bg or ""
end
function Canvas:get(x,y) return self.cells[(math.floor(y)-1)*self.w+math.floor(x)] end
function Canvas:fill(x,y,w,h,ch,fg,bg)
 for yy=y,y+h-1 do for xx=x,x+w-1 do self:set(xx,yy,ch,fg,bg) end end
end
function Canvas:text(x,y,text,fg,bg,maxw)
 text=tostring(text or ""); if maxw then text=self.theme:take(text,maxw) end
 local xx=x
 for ch in chars(text) do self:set(xx,y,ch,fg,bg); xx=xx+1 end
end
function Canvas:box(x,y,w,h,fg,bg,title)
 if w<2 or h<2 then return end
 for yy=y+1,y+h-1 do for xx=x+1,x+w-1 do self:set(xx,yy," ","",bg) end end
 local unicode=self.theme.unicode; local tl,tr,bl,br,horizontal,vertical
 if unicode then tl,tr,bl,br,horizontal,vertical="╭","╮","╰","╯","─","│" else tl,tr,bl,br,horizontal,vertical="+","+","+","+","-","|" end
 for xx=x+1,x+w-1 do self:set(xx,y,horizontal,fg,bg); self:set(xx,y+h-1,horizontal,fg,bg) end
 for yy=y+1,y+h-1 do self:set(x,yy,vertical,fg,bg); self:set(x+w-1,yy,vertical,fg,bg) end
 self:set(x,y,tl,fg,bg); self:set(x+w-1,y,tr,fg,bg); self:set(x,y+h-1,bl,fg,bg); self:set(x+w-1,y+h-1,br,fg,bg)
 if title then self:text(x+2,y," "..title.." ",fg,bg,math.max(0,w-4)) end
end
function Canvas:render()
 local out={"\27[H\27[2J"}
 for y=1,self.h do
  out[#out+1]=string.format("\27[%d;1H",y); local current_fg,current_bg=nil,nil; local row={}
  for x=1,self.w do
   local cell=self.cells[(y-1)*self.w+x]; local ch,fg,bg=" ","",""
   if cell then ch=cell.ch or " "; fg=cell.fg or ""; bg=cell.bg or "" end
   if fg~=current_fg or bg~=current_bg then row[#row+1]=fg..bg; current_fg=fg; current_bg=bg end
   row[#row+1]=ch
  end
  local reset=self.theme.opts and self.theme.opts.no_color and "" or "\27[0m"; out[#out+1]=table.concat(row)..reset
 end
 return table.concat(out)
end
return Canvas
