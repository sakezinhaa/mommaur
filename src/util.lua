local M={}
function M.monotonic()
 local f=io.open("/proc/uptime","r"); if f then local line=f:read("*l"); f:close(); local t=line and tonumber(line:match("^(%d+%.?%d*)")); if t then return t end end
 return os.clock()
end
function M.quote(s) return "'"..tostring(s):gsub("'", "'\\''").."'" end
function M.run(cmd) local p=io.popen(cmd.." 2>&1", "r"); if not p then return nil,"could not start command" end; local out=p:read("*a"); local ok,why,code=p:close(); if ok then return out end; return nil,out.."\n("..tostring(why).." "..tostring(code)..")" end
function M.run_live(cmd)
 local p=io.popen(cmd.." 2>&1","r"); if not p then return nil,false,1 end
 local chunks={}; local total=0; local truncated=false; local limit=1024*1024
 while true do
  local chunk=p:read(4096); if not chunk then break end
  io.write(chunk); io.flush(); chunks[#chunks+1]=chunk; total=total+#chunk
  if total>limit then
   truncated=true; local excess=total-limit
   while excess>0 do
    local first=chunks[1]
    if #first<=excess then total=total-#first; table.remove(chunks,1); excess=excess-#first
    else chunks[1]=first:sub(excess+1); total=limit; excess=0 end
   end
  end
 end
 local ok,why,code=p:close(); local success=ok==true or ok==0; local output=table.concat(chunks)
 if truncated then output="[earlier output trimmed]\n"..output end
 return output,success,(success and 0 or (code or 1))
end
function M.trim(s) return (s or ""):match("^%s*(.-)%s*$") end
function M.lines(s) local t={}; for x in (s.."\n"):gmatch("(.-)\n") do t[#t+1]=x end; return t end
function M.data_dir() return os.getenv("XDG_DATA_HOME") or ((os.getenv("HOME") or ".").."/.local/share") end
function M.config_dir() return os.getenv("XDG_CONFIG_HOME") or ((os.getenv("HOME") or ".").."/.config") end
function M.mkdir(path) os.execute("mkdir -p "..M.quote(path)) end
function M.read(path) local f=io.open(path,"r"); if not f then return nil end; local s=f:read("*a"); f:close(); return s end
function M.write(path,s) local f,e=io.open(path,"w"); if not f then return nil,e end; f:write(s); f:close(); return true end
function M.now() return os.date("%Y-%m-%d %H:%M:%S") end
return M
