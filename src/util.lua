local M={}
function M.monotonic()
 local f=io.open("/proc/uptime","r"); if f then local line=f:read("*l"); f:close(); local t=line and tonumber(line:match("^(%d+%.?%d*)")); if t then return t end end
 return os.clock()
end
function M.sleep(seconds)
 seconds=tonumber(seconds) or 0; if seconds<=0 then return end
 local deadline=M.monotonic()+seconds
 while M.monotonic()<deadline do end
end
function M.quote(s) return "'"..tostring(s):gsub("'", "'\\''").."'" end
function M.run(cmd) local p=io.popen(cmd.." 2>&1", "r"); if not p then return nil,"could not start command" end; local out=p:read("*a"); local ok,why,code=p:close(); if ok then return out end; return nil,out.."\n("..tostring(why).." "..tostring(code)..")" end
function M.trim(s) return (s or ""):match("^%s*(.-)%s*$") end
function M.lines(s) local t={}; for x in (s.."\n"):gmatch("(.-)\n") do t[#t+1]=x end; return t end
local function nonempty_env(name) local value=os.getenv(name); if value and value~="" then return value end return nil end
function M.data_dir() return nonempty_env("XDG_DATA_HOME") or ((nonempty_env("HOME") or ".").."/.local/share") end
function M.config_dir() return nonempty_env("XDG_CONFIG_HOME") or ((nonempty_env("HOME") or ".").."/.config") end
function M.mkdir(path) os.execute("mkdir -p "..M.quote(path)) end
function M.read(path) local f=io.open(path,"r"); if not f then return nil end; local s=f:read("*a"); f:close(); return s end
function M.write(path,s) local f,e=io.open(path,"w"); if not f then return nil,e end; f:write(s); f:close(); return true end
function M.now() return os.date("%Y-%m-%d %H:%M:%S") end
return M
