local M={}; M.__index=M
function M.new(opts) return setmetatable({active=false,old=nil,seq="",seq_at=0,clock=(opts and opts.clock) or require("util").monotonic,kitty=false},M) end
function M:enter()
 if not os.getenv("TERM") then return nil,"TERM is unset" end
 local p=io.popen("stty -g 2>/dev/null","r"); if not p then return nil,"stty unavailable" end
 self.old=p:read("*l"); p:close(); if not self.old then return nil,"not a TTY" end
 -- VMIN=0/VTIME=0 makes reads nonblocking. The application owns frame pacing;
 -- a decisecond TTY timeout would cap idle redraw at 10 FPS.
 local changed=os.execute("stty -echo -icanon -isig -ixon min 0 time 0"); if changed~=true and changed~=0 then return nil,"could not configure terminal input" end
 local term=(os.getenv("TERM") or ""):lower(); self.kitty=term:find("kitty",1,true) or term:find("foot",1,true) or term:find("wezterm",1,true) or term:find("ghostty",1,true)
 io.write("\27[?1049h\27[?25l\27[?2004h"..(self.kitty and "\27[>1u" or "")); io.flush(); self.active=true; return true
end
function M:leave() if self.active then io.write((self.kitty and "\27[<u" or "").."\27[0m\27[?2004l\27[?25h\27[?1049l"); io.flush(); os.execute("stty "..require("util").quote(self.old)); self.active=false end end
function M:size()
 local now=self.clock(); if self.cached_size and now-(self.size_at or 0)<.5 then return self.cached_size[1],self.cached_size[2] end
 local p=io.popen("stty size 2>/dev/null","r"); if not p then return 24,80 end; local s=p:read("*l") or "24 80"; p:close(); local h,w=s:match("(%d+) (%d+)")
 self.cached_size={tonumber(h) or 24,tonumber(w) or 80}; self.size_at=now; return self.cached_size[1],self.cached_size[2]
end
function M:read()
 local c=io.read(1)
 if self.seq~="" then
  if c then self.seq=self.seq..c; self.seq_at=self.clock() end
  local seq=self.seq:sub(5)
  if seq:match("[A-D~u]$") then
   self.seq=""
   if seq=="[A" then return "UP" elseif seq=="[B" then return "DOWN" end
   if seq:match("^%[[0-9]+;[0-9]+u$") or seq:match("^%[1;[0-9]+[A-D]$") then return "MODIFIED",require("input").modified(seq) end
   return "ESCSEQ",seq
  end
  if self.clock()-self.seq_at>.035 then self.seq=""; return "ESC" end
  return nil
 end
 if not c then return nil end; local b=c:byte()
 if b==17 then return "QUIT" elseif b==9 then return "TAB" elseif b==27 then self.seq="ESC:"; self.seq_at=self.clock(); return "ESC_PENDING"
 elseif c=="\r" or c=="\n" then return "ENTER" elseif b==127 then return "BACKSPACE" elseif b<32 then return "CTRL",b elseif c then return c end
end
return M
