-- POSIX process-group supervisor using one private, user-owned 0700 directory.
local u=require("util"); local M={}; M.__index=M
local DEFAULT_MAX_OUTPUT=262144; local MAX_OUTPUT_LIMIT=16*1024*1024; local RUNNING_LOG_LIMIT=4096
local function output_limit(value)
 local n=tonumber(value); if not n then return DEFAULT_MAX_OUTPUT end; n=math.floor(n)
 if n<1 then return DEFAULT_MAX_OUTPUT end
 return math.min(n,MAX_OUTPUT_LIMIT)
end
local function read_log(path,limit)
 limit=output_limit(limit); local f=io.open(path,"r"); if not f then return "" end
 local size=f:seek("end") or 0; local truncated=size>limit; f:seek("set",math.max(0,size-limit)); local data=f:read("*a") or ""; f:close()
 return (truncated and "[earlier output trimmed]\n" or "")..data
end
local function numeric_uid(value)
 local n
 if type(value)=="number" then n=value
 elseif type(value)=="string" and value:match("^%d+$") then n=tonumber(value)
 else return nil end
 if not n or n<0 or n%1~=0 or n>4294967294 then return nil end
 return math.floor(n)
end
local function current_uid()
 local p=io.popen("id -u 2>/dev/null","r"); if not p then return nil,"cannot determine numeric UID" end
 local n=numeric_uid(p:read("*l")); p:close(); if not n then return nil,"id -u did not return a numeric UID" end; return n
end
function M.default_root(uid,tmpdir)
 uid=numeric_uid(uid); assert(uid,"numeric UID required")
 if not tmpdir or tmpdir=="" then tmpdir=os.getenv("TMPDIR") end
 if not tmpdir or tmpdir=="" then tmpdir="/tmp" end
 return tmpdir.."/mommaur-jobs-"..uid
end
function M.inspect_root(root,uid)
 uid=numeric_uid(uid); if not uid then return nil,"expected UID must be numeric" end
 local q=u.quote(root)
 local link=os.execute("test -L "..q.." 2>/dev/null"); if link==true or link==0 then return nil,"job directory may not be a symbolic link" end
 local dir=os.execute("test -d "..q.." 2>/dev/null"); if dir~=true and dir~=0 then return nil,"job directory does not exist" end
 local stat=u.run("stat -c '%u %a' -- "..q.." 2>/dev/null"); if not stat then return nil,"cannot inspect job directory owner and mode" end
 local owner,mode=stat:match("^(%d+)%s+(%d+)"); if tonumber(owner)~=uid then return nil,"job directory is owned by another UID" end
 if mode~="700" then return nil,"job directory permissions must be 0700 (found "..tostring(mode)..")" end
 return true
end
-- Validate a job file without following a symbolic link.  The optional
-- third argument is used only for files which have not been created yet.
function M.inspect_file(path,uid,optional)
 uid=numeric_uid(uid); if not uid then return nil,"expected UID must be numeric" end
 if type(path)~="string" or path=="" then return nil,"job file path is required" end
 local q=u.quote(path)
 local link=os.execute("test -L "..q.." 2>/dev/null"); if link==true or link==0 then return nil,"symbolic link rejected in job directory: "..path end
 local exists=os.execute("test -e "..q.." 2>/dev/null"); if not (exists==true or exists==0) then
  if optional then return true end
  return nil,"job file does not exist: "..path
 end
 local regular=os.execute("test -f "..q.." 2>/dev/null"); if not (regular==true or regular==0) then return nil,"job path is not a regular file: "..path end
 local stat=u.run("stat -c '%u' -- "..q.." 2>/dev/null"); if not stat then return nil,"cannot inspect job file owner: "..path end
 local owner=u.trim(stat):match("^(%d+)$"); if not owner or tonumber(owner)~=uid then return nil,"job file is owned by another UID: "..path end
 return true
end
function M.ensure_root(root,uid)
 local existing=os.execute("test -e "..u.quote(root).." 2>/dev/null || test -L "..u.quote(root).." 2>/dev/null")
 if existing==true or existing==0 then return M.inspect_root(root,uid) end
 local made=os.execute("mkdir -m 700 -- "..u.quote(root).." 2>/dev/null")
 if made~=true and made~=0 then
  -- A simultaneous creator is acceptable only after all ownership checks pass.
  return M.inspect_root(root,uid)
 end
 return M.inspect_root(root,uid)
end
function M.cleanup_old(root,uid,age_minutes)
 local valid,e=M.inspect_root(root,uid); if not valid then return nil,e end
 age_minutes=math.max(1,math.floor(tonumber(age_minutes) or 1440))
 local command="find "..u.quote(root).." -mindepth 1 -maxdepth 1 -type f -user "..tostring(uid).." -name 'job-*' -mmin +"..age_minutes.." -delete"
 local out,why=u.run(command); if not out then return nil,why end; return true
end
function M.new(opts)
 opts=opts or {}; local uid,err
 if opts.uid~=nil then uid=numeric_uid(opts.uid); if not uid then error("Jobs.new uid must be numeric",2) end else uid,err=current_uid(); if not uid then error(err,2) end end
 local root=opts.root or M.default_root(uid,opts.tmpdir)
 if type(root)~="string" or root:sub(1,1)~="/" or root=="/" or root:sub(-1)=="/" or root:find("//",1,true) then error("job directory must be an absolute normalized path",2) end
 for part in root:gmatch("[^/]+") do if part=="." or part==".." then error("job directory must be an absolute normalized path",2) end end
 return setmetatable({jobs={},by_pid={},seq=0,uid=uid,root=root},M)
end
local function process_owned(pid,uid)
 local stat=u.run("stat -c '%u' -- /proc/"..tostring(pid).." 2>/dev/null"); if not stat then return false end
 local owner=u.trim(stat):match("^(%d+)$"); return owner and tonumber(owner)==uid
end
function M:start(command,opts)
 assert(type(command)=="string" and command~="","command required"); opts=opts or {}
 local password=opts.sudo_password; opts.sudo_password=nil
 local selective=opts.sudo_selective; opts.sudo_selective=nil
 if password~=nil and type(password)~="string" then return nil,"sudo password must be text" end
 local valid,e=M.ensure_root(self.root,self.uid); if not valid then return nil,"unsafe job directory: "..tostring(e) end
 local clean,ce=M.cleanup_old(self.root,self.uid,1440); if not clean then return nil,"cannot clean stale jobs: "..tostring(ce) end
 self.seq=self.seq+1
 local nonce=table.concat({os.time(),math.floor(u.monotonic()*1000000),self.seq,math.random(100000000,999999999)},"-")
 local id=self.seq; local base=self.root.."/job-"..nonce; local ready=base..".ready"; local out=base..".out"; local errpath=base..".err"; local status=base..".status"; local cancel=base..".cancel"
 local fifo,run_command; local read_password=""; local sudo_function=""
 if password~=nil then
  fifo=base..".password"; run_command=command
  local made=os.execute("mkfifo -m 600 "..u.quote(fifo).." 2>/dev/null")
  if made~=true and made~=0 then return nil,"could not create private sudo pipe" end
  read_password="IFS= read -r mommaur_password < "..u.quote(fifo).." || exit 125; rm -f "..u.quote(fifo).."; "
  sudo_function="mommaur_sudo() { printf '%s\\n' \"$mommaur_password\" | sudo -S -- \"$@\"; }; "
  if not selective then run_command="mommaur_sudo sh -c "..u.quote(command) end
 else run_command=command end
 -- Create output files before announcing readiness. Noclobber makes
 -- pre-existing files and symlinks fail closed; append mode then lets the
 -- command write to the files created by this worker.
 local worker="set -C; umask 077; : >"..u.quote(out).." || exit 125; : >"..u.quote(errpath).." || exit 125; printf '%s\\n' \"$$\" >"..u.quote(ready).." || exit 125; trap 'rc=$?; printf \"%s\\n\" \"$rc\" >"..u.quote(status).."; exit' EXIT HUP INT TERM; "..read_password..sudo_function.."( "..run_command.." ) >>"..u.quote(out).." 2>>"..u.quote(errpath).."; rc=$?; trap - EXIT; printf '%s\\n' \"$rc\" >"..u.quote(status).." || exit 125; exit \"$rc\""
 local launch="setsid sh -c "..u.quote(worker).." </dev/null >/dev/null 2>&1 &"
 local ok=os.execute("sh -c "..u.quote(launch)); if ok==nil or ok==false then if fifo then os.remove(fifo) end; return nil,"failed to launch setsid worker" end
 local pid_text
 for _=1,50 do
  local inspected,inspect_err=M.inspect_file(ready,self.uid,true); if not inspected then if fifo then os.remove(fifo) end; return nil,"unsafe worker handshake: "..tostring(inspect_err) end
  pid_text=u.trim(u.read(ready) or ""); if pid_text~="" then break end
  os.execute("sleep 0.01")
 end
 if not pid_text or not pid_text:match("^%d+$") then if fifo then os.remove(fifo) end; return nil,"worker PID handshake failed" end
 local pid=tonumber(pid_text); if not pid or pid<=1 then if fifo then os.remove(fifo) end; return nil,"worker PID handshake failed" end
 local alive=os.execute("kill -0 "..tostring(pid).." 2>/dev/null")
 if (alive==true or alive==0) and not process_owned(pid,self.uid) then
  local status_safe,status_err=M.inspect_file(status,self.uid,true); if not status_safe then if fifo then os.remove(fifo) end; return nil,"unsafe worker status: "..tostring(status_err) end
  local status_text=u.read(status); local finished=status_text and status_text:match("^(%d+)$")~=nil
  local still_alive=os.execute("kill -0 "..tostring(pid).." 2>/dev/null")
  if not finished and (still_alive==true or still_alive==0) then if fifo then os.remove(fifo) end; return nil,"worker PID is owned by another UID" end
 end
 for _,path in ipairs({out,errpath}) do
  local inspected,inspect_err=M.inspect_file(path,self.uid); if not inspected then
   os.execute("kill -TERM -"..tostring(pid).." 2>/dev/null"); if fifo then os.remove(fifo) end
   return nil,"unsafe worker output: "..tostring(inspect_err)
  end
 end
 if password~=nil then
  local writer,writer_err=io.open(fifo,"w")
  if not writer then
   os.execute("kill -TERM -"..tostring(pid).." 2>/dev/null"); os.remove(fifo)
   return nil,"could not provide sudo credentials: "..tostring(writer_err)
  end
  local written=writer:write(password.."\n"); local closed=writer:close(); os.remove(fifo)
  if not written or closed==nil then
   os.execute("kill -TERM -"..tostring(pid).." 2>/dev/null")
   return nil,"could not provide sudo credentials"
  end
 end
 local job={id=id,pid=pid,pgid=pid,base=base,out=out,err=errpath,status=status,cancel_file=cancel,label=opts.label or "operation",started=os.time(),cleaned=false,max_output=output_limit(opts.max_output)}
 self.jobs[id]=job; self.by_pid[pid]=id; return id,pid
end
local function proc_info(pid)
 local text=u.read("/proc/"..tostring(pid).."/stat"); if not text then return nil end
 local rest=text:match("^%d+%s+.*%)%s+(.*)$"); if not rest then return nil end
 local state,ppid,pgrp=rest:match("^(%S+)%s+(%S+)%s+(%S+)")
 return {state=state,ppid=tonumber(ppid),pgrp=tonumber(pgrp)}
end
local function pid_alive(pid)
 pid=tonumber(pid); if not pid then return false end
 local info=proc_info(pid); if info and info.state=="Z" then return false end
 local ok=os.execute("kill -0 "..pid.." 2>/dev/null"); return ok==true or ok==0
end
local function group_alive(pgid)
 pgid=tonumber(pgid); if not pgid then return false end
 if pid_alive(pgid) then return true end
 local ok=os.execute("kill -0 -"..pgid.." 2>/dev/null"); if not (ok==true or ok==0) then return false end
 -- A zombie leader can keep kill(-pgid) successful after the worker exits.
 -- Only a non-zombie member keeps the group alive; fail closed if /proc is unreadable.
 local paths=u.run("printf '%s\\n' /proc/[0-9]*"); if not paths then return true end
 local saw_info=false
 for path in paths:gmatch("[^\n]+") do
  local pid=path:match("([%d]+)$"); local info=pid and proc_info(pid)
  if info then saw_info=true; if info.pgrp==pgid and info.state~="Z" then return true end end
 end
 return not saw_info
end
local function unsafe_poll(j,why)
 return {running=false,id=j.id,pid=j.pid,code=125,stdout="",stderr=why,unexpected=true}
end
local function status_result(j,id,s)
 if not s then return nil end
 local text=u.trim(s); local code=text:match("^(%d+)$") and tonumber(text)
 if not code or code<0 or code>255 then return unsafe_poll(j,"job status is not a valid numeric exit code") end
 return {running=false,id=id,pid=j.pid,code=code,stdout=read_log(j.out,j.max_output),stderr=read_log(j.err,j.max_output),label=j.label}
end
local function exited_result(j,id)
 -- The worker writes status immediately before exiting.  A poll can observe
 -- the dead PID just before that small write becomes visible; wait briefly
 -- for the real status instead of reporting a false worker crash.
 for attempt=1,50 do
  local completed=status_result(j,id,u.read(j.status)); if completed then return completed end
  if attempt<50 then os.execute("sleep 0.01") end
 end
 return {running=false,id=id,pid=j.pid,code=128,stdout=read_log(j.out,j.max_output),stderr=read_log(j.err,j.max_output).."\nworker exited without status",label=j.label,unexpected=true}
end
local function check_job_files(j,uid)
 for _,path in ipairs({j.out,j.err,j.base..".ready"}) do
  local ok,e=M.inspect_file(path,uid); if not ok then return nil,e end
 end
 return M.inspect_file(j.status,uid,true)
end
function M:poll(id)
 local j=self.jobs[id]; if not j then return nil,"unknown job" end
 local safe,e=M.inspect_root(self.root,self.uid); if not safe then return unsafe_poll(j,"unsafe job directory: "..tostring(e)) end
 local clean,why=check_job_files(j,self.uid); if not clean then return unsafe_poll(j,why) end
 local completed=status_result(j,id,u.read(j.status)); if completed then return completed end
 if pid_alive(j.pid) and not process_owned(j.pid,self.uid) then
  -- The worker may have exited between the first status read and this
  -- ownership check. Revalidate the files and status before calling it unsafe.
  local safe_again,why=check_job_files(j,self.uid); if not safe_again then return unsafe_poll(j,why) end
  completed=status_result(j,id,u.read(j.status)); if completed then return completed end
  if not pid_alive(j.pid) then return exited_result(j,id) end
  return unsafe_poll(j,"worker process is owned by another UID")
 end
 if j.cancel_at and group_alive(j.pgid) and u.monotonic()-j.cancel_at>=(j.grace or 1) then os.execute("kill -KILL -"..j.pgid.." 2>/dev/null") end
 if not pid_alive(j.pid) and group_alive(j.pgid) then
  j.orphaned_at=j.orphaned_at or j.cancel_at or u.monotonic(); os.execute("kill -TERM -"..j.pgid.." 2>/dev/null")
  if u.monotonic()-j.orphaned_at>(j.grace or 1) then os.execute("kill -KILL -"..j.pgid.." 2>/dev/null") end
  return {running=true,id=id,pid=j.pid,label=j.label,cancelling=true,stdout=read_log(j.out,math.min(output_limit(j.max_output),RUNNING_LOG_LIMIT)),stderr=read_log(j.err,math.min(output_limit(j.max_output),RUNNING_LOG_LIMIT))}
 end
 if not pid_alive(j.pid) then return exited_result(j,id) end
 return {running=true,id=id,pid=j.pid,label=j.label,stdout=read_log(j.out,math.min(output_limit(j.max_output),RUNNING_LOG_LIMIT)),stderr=read_log(j.err,math.min(output_limit(j.max_output),RUNNING_LOG_LIMIT))}
end
function M:cleanup(id)
 local j=self.jobs[id]; if not j then return false end
 local safe,e=M.inspect_root(self.root,self.uid); if not safe then return nil,"unsafe job directory: "..tostring(e) end
 if group_alive(j.pgid) then return nil,"refusing cleanup while process group is alive" end
 for _,path in ipairs({j.out,j.err,j.status,j.cancel_file,j.base..".ready"}) do
  local inspected,inspect_err=M.inspect_file(path,self.uid,true); if not inspected then return nil,"refusing to remove unsafe job file: "..tostring(inspect_err) end
  local exists=os.execute("test -e "..u.quote(path).." 2>/dev/null"); if exists==true or exists==0 then
   local removed,remove_err=os.remove(path); if not removed then return nil,"cannot remove job file: "..tostring(remove_err) end
  end
 end
 self.jobs[id]=nil; self.by_pid[j.pid]=nil; j.cleaned=true; return true
end
function M:cancel(id,grace)
 local j=self.jobs[id]; if not j then return nil,"unknown job" end
 local safe,e=M.inspect_root(self.root,self.uid); if not safe then return nil,"unsafe job directory: "..tostring(e) end
 if not pid_alive(j.pid) then return false,"process already exited" end
 if not process_owned(j.pid,self.uid) then return nil,"refusing to signal a process owned by another UID" end
 os.execute("kill -TERM -"..j.pgid.." 2>/dev/null"); j.cancel_requested=os.time(); j.cancel_at=j.cancel_at or u.monotonic(); j.grace=tonumber(grace) or 1; return true
end
function M:cancel_all() for id in pairs(self.jobs) do self:cancel(id) end end
function M:active_count() local n=0; for _ in pairs(self.jobs) do n=n+1 end; return n end
function M:shutdown()
 self:cancel_all()
 for _=1,20 do local alive=false; for _,j in pairs(self.jobs) do if group_alive(j.pgid) then alive=true end end; if not alive then break end; os.execute("sleep 0.05") end
 for _,j in pairs(self.jobs) do if group_alive(j.pgid) then os.execute("kill -KILL -"..j.pgid.." 2>/dev/null") end end
 os.execute("sleep 0.05")
 for id in pairs(self.jobs) do self:cleanup(id) end
end
M.current_uid=current_uid
return M
