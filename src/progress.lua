local M={}
function M.percent(received,total) if not total or total<=0 then return nil end; return math.max(0,math.min(100,received/total*100)) end
function M.format(received,total) local p=M.percent(received,total); return p and string.format("%07.3f%%",p) or nil end
-- Pacman reports the package currently starting as (n/m).  The previous
-- package is complete at that point; post-transaction hooks mean all packages
-- are complete.  Keep that distinction so a running package never gets a
-- fabricated 100%.
function M.pacman(output)
 if type(output)~="string" or not output:find("%S") then return nil end
 local total,current_package,stage,finished
 for line in (output.."\n"):gmatch("(.-)\n") do
  local clean=(line:gsub("\27%[[%d;?]*[ -/]*[@-~]",""))
  local n,m,label=clean:match("^%s*%((%d+)/(%d+)%)%s+(.+)$")
  if n and m then
   n=tonumber(n); m=tonumber(m)
   if n and m and n>=1 and m>=n then total=m; current_package=n; stage=label end
  end
  if clean:lower():find("running post-transaction hooks",1,true) then finished=true end
 end
 if not total then return {started=true,finished=finished} end
 local current=finished and total or math.max(0,(current_package or 1)-1)
 return {started=true,current=current,total=total,current_package=current_package,stage=stage,finished=finished,active=not finished,kind="packages"}
end
-- Git's sideband progress is a real measurement of received objects.  It is
-- used when the AUR snapshot endpoint returns an empty body and clone is the
-- fallback; no byte total is invented in that case.
function M.git(output)
 if type(output)~="string" or not output:find("%S") then return nil end
 local normalized=(output:gsub("\r","\n")); local total,done
 for line in (normalized.."\n"):gmatch("(.-)\n") do
  local n,m=line:match("Receiving objects:%s+%d+%%%s+%((%d+)/(%d+)%)")
  if n and m then
   n=tonumber(n); m=tonumber(m)
   if n and m and m>0 and n>=0 then done=n; total=m end
  end
 end
 if not total then return nil end
 done=math.min(done,total)
 return {started=true,current=done,total=total,active=done<total,finished=done>=total,kind="git_objects"}
end
return M
