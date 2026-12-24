package.path="./src/?.lua;"..package.path
local Jobs=require("jobs"); local j=Jobs.new({root=(os.getenv("TMPDIR") or "/tmp").."/mommaur-job-test-"..tostring(os.time())})
local uid=tonumber(assert(require("util").trim(require("util").run("id -u")))); assert(j.uid==uid,"UID comes from id -u, not the optional UID environment variable")
local simulated=uid+1234; assert(Jobs.default_root(uid,"/tmp")~=Jobs.default_root(simulated,"/tmp"),"each numeric UID needs a distinct job directory")
local security_root=(os.getenv("TMPDIR") or "/tmp").."/mommaur-jobs-security-"..uid.."-"..tostring(os.time())
assert(Jobs.ensure_root(security_root,uid)); assert(Jobs.inspect_root(security_root,uid))
local mode=assert(require("util").trim(require("util").run("stat -c %a -- "..require("util").quote(security_root)))); assert(mode=="700","private job directory must have mode 0700")
assert(os.execute("chmod 755 "..require("util").quote(security_root))); assert(not Jobs.inspect_root(security_root,uid),"permissive pre-existing directory must be refused"); assert(not Jobs.ensure_root(security_root,simulated),"foreign UID must not adopt another user's directory"); assert(os.execute("chmod 700 "..require("util").quote(security_root)))
local link_root=security_root.."-link"; assert(os.execute("ln -s "..require("util").quote(security_root).." "..require("util").quote(link_root))); assert(not Jobs.inspect_root(link_root,uid),"symlink job root must be refused"); os.remove(link_root)
local old=security_root.."/job-stale.out"; local fresh=security_root.."/job-fresh.out"; assert(require("util").write(old,"stale")); assert(require("util").write(fresh,"fresh")); assert(Jobs.inspect_file(fresh,uid)); assert(not Jobs.inspect_file(security_root.."/job-missing.out",uid),"missing job files must be rejected by default"); local file_link=security_root.."/job-link.out"; assert(os.execute("ln -s "..require("util").quote(fresh).." "..require("util").quote(file_link))); assert(not Jobs.inspect_file(file_link,uid),"file symlink must be rejected"); os.remove(file_link); local file_dir=security_root.."/job-directory.out"; assert(os.execute("mkdir "..require("util").quote(file_dir))); assert(not Jobs.inspect_file(file_dir,uid),"non-regular job path must be rejected"); assert(os.execute("rmdir "..require("util").quote(file_dir))); assert(os.execute("touch -d '2 days ago' "..require("util").quote(old))); assert(Jobs.cleanup_old(security_root,uid,1440)); assert(not require("util").read(old) and require("util").read(fresh)=="fresh","stale cleanup must only remove aged regular files owned by this UID"); os.remove(fresh); assert(os.execute("rmdir "..require("util").quote(security_root)))
assert(not pcall(Jobs.new,{uid="not-a-uid",root="/tmp/mommaur-bad-uid"}),"UID must be numeric")
assert(not pcall(Jobs.new,{uid="1e3",root="/tmp/mommaur-bad-uid"}),"UID must be a decimal numeric value, not an expression")
assert(not pcall(Jobs.new,{uid=uid,root="/tmp/../mommaur-bad-path"}),"unnormalized parent traversal must be refused")
assert(not pcall(Jobs.new,{uid=uid,root="/tmp/mommaur-bad-path/"}),"trailing slash must not hide a symlink root")
local function wait(id,timeout)
 local deadline=os.time()+timeout
 repeat local r=assert(j:poll(id)); if not r.running then return r end; os.execute("sleep 0.02") until os.time()>deadline
 error("job did not finish")
end
local function clean(id)
 local deadline=os.time()+2
 repeat local ok=j:cleanup(id); if ok then return true end; os.execute("sleep 0.02") until os.time()>deadline
 error("job process group did not become cleanable")
end
local id,pid=assert(j:start("sleep 1; printf 'hello-out'; printf 'hello-err' >&2; exit 7")); assert(type(pid)=="number" and pid>1); local running=j:poll(id); assert(running.running and running.pid==pid,"first job must be running at first poll")
local done=wait(id,3); assert(done.code==7,"first job exit code"); assert(done.stdout=="hello-out","first job stdout"); assert(done.stderr=="hello-err","first job stderr"); clean(id)
local child,cpid=assert(j:start("sleep 0.5 & wait; echo child-finished")); assert(cpid~=pid); local cdone=wait(child,3); assert(cdone.code==0 and cdone.stdout:match("child%-finished"),"child job output and exit code"); clean(child)
local failed=assert(j:start("printf problem >&2; exit 23")); local ferr=wait(failed,2); assert(ferr.code==23 and ferr.stderr=="problem"); clean(failed)
local a=assert(j:start("sleep 1; echo A")); local b=assert(j:start("sleep 0.4; echo B")); assert(j:active_count()==2,"concurrent jobs must both be active"); assert(wait(b,3).stdout=="B\n"); assert(wait(a,3).stdout=="A\n"); clean(a); clean(b)
local cancelled,cp=assert(j:start("sleep 10")); assert(j:cancel(cancelled)); local endres=wait(cancelled,2); assert(not endres.running and endres.code~=0); clean(cancelled)
local victim=(os.getenv("TMPDIR") or "/tmp").."/mommaur-job-victim-"..tostring(os.time()); assert(require("util").write(victim,"protected")); local linked_job,linked_pid=assert(j:start("sleep 10")); local job=j.jobs[linked_job]; local ready_deadline=os.time()+2; while not require("util").read(job.out) and os.time()<=ready_deadline do os.execute("sleep 0.01") end; os.remove(job.out); assert(os.execute("ln -s "..require("util").quote(victim).." "..require("util").quote(job.out))); local unsafe=j:poll(linked_job); assert(unsafe and unsafe.unexpected and unsafe.code==125,"job poll must reject a symlinked output path"); assert(not j:cleanup(linked_job),"cleanup must not follow or remove symlink target"); assert(require("util").read(victim)=="protected"); os.remove(job.out); assert(os.execute("ln -s "..require("util").quote(victim).." "..require("util").quote(job.status))); local unsafe_status=j:poll(linked_job); assert(unsafe_status and unsafe_status.unexpected and unsafe_status.code==125,"job poll must reject a symlinked status path"); assert(not j:cleanup(linked_job),"cleanup must reject a symlinked status path"); assert(require("util").read(victim)=="protected"); os.remove(job.status); j:cancel(linked_job); local stopped=wait(linked_job,2); assert(not stopped.running); clean(linked_job); os.remove(victim)
local orphan,opid=assert(j:start("sleep 10 & wait")); os.execute("kill -KILL "..opid.." 2>/dev/null"); local recovered=wait(orphan,3); assert(not recovered.running and recovered.unexpected,"orphaned process group was not recovered"); clean(orphan)
local large=assert(j:start("head -c 300000 /dev/zero | tr '\\000' x")); local tail=wait(large,3); assert(tail.code==0 and tail.stdout:find("earlier output trimmed",1,true) and #tail.stdout<270000,"job output must be bounded"); clean(large)
local large_allowed=assert(j:start("head -c 300000 /dev/zero | tr '\\000' x",{max_output=400000})); local allowed=wait(large_allowed,3); assert(allowed.code==0 and #allowed.stdout==300000 and not allowed.stdout:find("earlier output trimmed",1,true),"trusted jobs may request a larger bounded output"); clean(large_allowed)
-- Simulate the status file becoming visible just after the worker PID dies.
-- The supervisor must re-read it instead of reporting a false worker crash.
local raced=assert(j:start("exit 0")); local raced_job=j.jobs[raced]; local race_deadline=os.time()+3
repeat
 local alive=os.execute("kill -0 "..tostring(raced_job.pid).." 2>/dev/null"); local status=require("util").read(raced_job.status)
 if (not alive or alive==false) and status then break end
 os.execute("sleep 0.01")
until os.time()>race_deadline
assert(require("util").read(raced_job.status),"worker status did not appear")
local util=require("util"); local original_read=util.read; local first_status_read=true
util.read=function(path) if path==raced_job.status and first_status_read then first_status_read=false; return nil end; return original_read(path) end
local raced_result=j:poll(raced); util.read=original_read
assert(raced_result and not raced_result.running and raced_result.code==0 and not raced_result.unexpected,"delayed worker status must be recovered"); clean(raced)
print("Background job tests passed")
