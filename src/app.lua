local C=require("config"); local u=require("util"); local progress=require("progress"); local aur=require("aur"); local termmod=require("terminal"); local Anim=require("animation"); local Part=require("particles"); local tr=require("i18n"); local history=require("history"); local installer=require("installer"); local Jobs=require("jobs")
local App={}; App.__index=App
local function utf8_backspace(s) local i=#s; while i>1 do local b=s:byte(i); if b<128 or b>191 then break end; i=i-1 end; return s:sub(1,i-1) end
local pacman_actions={install=true,["install-package"]=true,["install-deps"]=true,remove=true,["remove-many"]=true,["clean-cache"]=true}
local function update_pacman_progress(job,result)
 if not job or not result or not pacman_actions[job.action] then return end
 local parsed=progress.pacman(result.stdout)
 if not parsed then return end
 job.sudo_approved=parsed.started==true
 job.progress_stage=parsed.stage
 if parsed.total then
  job.progress_total=parsed.total
  job.progress_current=parsed.current
  job.progress_kind="packages"
  job.progress_active=parsed.active
  job.progress_package=parsed.current_package
 end
end
local function update_git_progress(job,result)
 if not job or not result or job.action~="prepare" then return end
 local parsed=progress.git((result.stdout or "").."\n"..(result.stderr or ""))
 if not parsed then return end
 job.git_progress=true; job.progress_total=parsed.total; job.progress_current=parsed.current
 job.progress_kind="git_objects"; job.progress_active=parsed.active
end
function App.new() return setmetatable({tab=1,rows={},idx=1,selected={},query="",searchmode=false,notice=tr(C.language,"idle"),anim=Anim.new(C.reduce_motion and 15 or C.fps),particles=Part.new(C.reduce_motion and 0 or C.particles),lasttab=0,scroll=0,jobs=Jobs.new(),orphans={},activejob=nil,searchjob=nil,viewjob=nil,review=nil,confirm=nil},App) end
function App:transition(kind)
 if C.reduce_motion then return end
 self.anim:cancel("ui-transition"); self.transition_kind=kind; self.transition_progress=0
 self.anim:add("ui-transition",.32,function(effect) self.transition_progress=self.anim:ease(effect.elapsed/effect.duration) end,function() self.transition_kind=nil; self.transition_progress=nil end)
end
function App:search(q,kind)
 self.notice=tr(C.language,"search")
 if self.searchjob then self.jobs:cancel(self.searchjob); self.orphans[#self.orphans+1]=self.searchjob; self.searchjob=nil end
 if q=="" then
  if self.tab==1 or self.tab==3 or self.tab==4 then self:loadtab() else self.rows={}; self.notice=tr(C.language,"empty") end
  return
 end
 local term=q:gsub("([^%w%-_%.~])",function(c)return string.format("%%%02X",c:byte())end)
 local url=C.aur.."/search/"..term
 local id,e=self.jobs:start("curl -fsSL --connect-timeout 8 --max-time 20 "..u.quote(url),{label="AUR search"})
 if not id then self.notice=tr(C.language,"error").." "..tostring(e); return end
 self.searchjob=id; self.searchkind=kind; self.searchtab=self.tab; self.notice=tr(C.language,"search")
end
function App:poll()
 for i=#self.orphans,1,-1 do local r=self.jobs:poll(self.orphans[i]); if r and not r.running and self.jobs:cleanup(self.orphans[i]) then table.remove(self.orphans,i) end end
 if self.viewjob then
  local r=self.jobs:poll(self.viewjob.id)
  if r and not r.running then
   local view=self.viewjob; local kind=view.kind; local view_tab=view.tab
   if not self.jobs:cleanup(view.id) then self.orphans[#self.orphans+1]=view.id end; self.viewjob=nil
   if not view_tab or view_tab==self.tab then
    self.rows={}
    if r.code~=0 then self.notice=tr(C.language,"error").." "..tostring(r.stderr):sub(1,180)
    elseif kind=="home_aur" then
     local rows,parse_err=aur.parse_index(r.stdout)
     if not rows then self.notice=tr(C.language,"error").." "..tostring(parse_err):sub(1,180)
     else
      self.aur_index=rows; self.aur_index_at=u.monotonic(); self.scroll=0
      if view.filter then
       self.rows=aur.filter(rows,view.filter); self.notice=view.filter.." packages: "..#self.rows
      else
       self.rows=rows; self.notice="AUR packages: "..#rows
      end
     end
    elseif kind=="installed" then for line in (r.stdout.."\n"):gmatch("(.-)\n") do local name,ver=line:match("^(%S+)%s+(%S+)"); if name then self.rows[#self.rows+1]={Name=name,Version=ver,Description="Installed package"} end end; self.notice="Installed packages: "..#self.rows
    else for line in (r.stdout.."\n"):gmatch("(.-)\n") do if line~="" then self.rows[#self.rows+1]={Name=line,Description=(kind=="home" and "System status" or "Pacman cache")} end end; self.notice=#self.rows>0 and tr(C.language,"found") or tr(C.language,"empty") end
    self.idx=1
   end
  end
 end
 if self.searchjob then
  local r=self.jobs:poll(self.searchjob)
  if r and not r.running then
   local id=self.searchjob; if not self.jobs:cleanup(id) then self.orphans[#self.orphans+1]=id end; self.searchjob=nil
   if self.searchtab~=self.tab then
   elseif r.code~=0 then self.notice=tr(C.language,"error").." (curl exit "..tostring(r.code)..")"; self.rows={}
   else local obj,e=aur.decode(r.stdout); if not obj then self.notice=tostring(e); self.rows={} else self.rows=obj.results or {}; if self.searchkind then self.rows=aur.filter(self.rows,self.searchkind) end; self.notice=#self.rows>0 and tr(C.language,"found") or tr(C.language,"empty") end end
   self.idx=1
  end
 end
 if self.activejob then
  if self.activejob.total_path and not self.activejob.git_progress and u.monotonic()-(self.activejob.progress_checked or 0)>=.05 then
   self.activejob.progress_checked=u.monotonic()
   local total=tonumber(u.read(self.activejob.total_path) or "")
   local bytes=tonumber(u.trim(u.run("stat -c %s -- "..u.quote(self.activejob.archive_path)) or "")) or 0
   self.activejob.progress_bytes=bytes; self.activejob.progress_current=bytes; self.activejob.progress_total=total
   self.activejob.progress=progress.percent(bytes,total)
  end
  local result=self.jobs:poll(self.activejob.id)
  update_pacman_progress(self.activejob,result)
  update_git_progress(self.activejob,result)
  if result and not result.running then
   local completed=self.activejob; self.activejob=nil
   if not self.jobs:cleanup(completed.id) then self.orphans[#self.orphans+1]=completed.id end
   if completed.action=="build" or completed.action=="install-deps" then
    if result.code~=0 then self:phase_error(completed,result)
    elseif completed.action=="install-deps" then self:start_build(completed.name)
    else
     local phase=self.install_phase; self.install_phase=nil
     if phase and phase.password then self:start_final_install(completed.name,phase.password)
     else self:prompt_sudo({action="install-package",name=completed.name,job_action="install"}) end
    end
   else
    local ok,msg=installer.finish(completed.action,completed.name,result)
    if completed.action=="prepare" and ok then
     self.review={name=completed.name,text=result.stdout}; self.review_scroll=1; self.confirm={action="install",name=completed.name}; self.notice=tr(C.language,"review_hint")
     local download_total=tonumber(completed.progress_total)
     if not download_total or download_total<=0 then download_total=1 end
     self.completed_operation={state="COMPLETE",name=completed.name,known=true,current=download_total,total=download_total}
    else self.notice=(ok and tr(C.language,"done") or tr(C.language,"error")).." "..tostring(msg):sub(1,180); if not C.reduce_motion then self.particles:burst(.5,.45,14,ok and "success" or "error") end; self.review=nil
     local completed_total=tonumber(completed.progress_total)
     if ok and (not completed_total or completed_total<=0) then completed_total=1 end
     self.completed_operation={state=ok and "COMPLETE" or "FAILED",name=completed.name,
      known=ok or (completed_total~=nil and completed_total>0),
      current=ok and completed_total or (completed.progress_current or completed.progress_bytes),total=completed_total}
     if completed.action=="prepare" then self.install_queue=nil end
     if completed.action=="remove" or completed.action=="remove-many" then self.selected={}; if ok and self.tab==5 then self:loadtab() end end
     if ok and self.tab==6 and completed.action~="prepare" then self:loadtab() end
     if completed.action=="clean-cache" then self:loadtab() end
     if completed.action=="install" and ok and self.install_queue and #self.install_queue>0 then local nextname=table.remove(self.install_queue,1); self.confirm={action="prepare",name=nextname}; self.notice="Next selected package: inspect "..nextname.."? Y/N" elseif completed.action=="install" then self.install_queue=nil end
    end
   end
  elseif result and result.running then self.notice=self.activejob.action.." "..self.activejob.name.." … (C cancels)" end
 end
end
function App:loadtab()
 local name=C.tabs[self.tab]
 if self.loaded_tab and self.loaded_tab~=self.tab then self:transition("tab") end; self.loaded_tab=self.tab
 if self.viewjob then self.jobs:cancel(self.viewjob.id); self.orphans[#self.orphans+1]=self.viewjob.id; self.viewjob=nil end
 if self.searchjob then self.jobs:cancel(self.searchjob); self.orphans[#self.orphans+1]=self.searchjob; self.searchjob=nil end
 self.rows={}
 if name=="Home" or name=="Anime" or name=="Streaming" then
  local filter=(name=="Anime" or name=="Streaming") and name or nil
  self.idx=1
  if self.aur_index and u.monotonic()-(self.aur_index_at or 0)<300 then
   self.rows=filter and aur.filter(self.aur_index,filter) or self.aur_index
   self.notice=(filter and (filter.." packages: ") or "AUR packages: ")..#self.rows; self.scroll=0
  else
   local cmd,cmd_err=aur.index_command(C.aur_packages)
   if not cmd then self.notice=tr(C.language,"error").." "..tostring(cmd_err)
   else
    local id,e=self.jobs:start(cmd,{label="AUR package index",max_output=aur.index_max_output})
    self.viewjob=id and {id=id,kind="home_aur",tab=self.tab,filter=filter} or nil
    local loading=filter and ("Mommy is loading "..name.." packages…") or "Mommy is loading all AUR packages…"
    self.notice=id and loading or tostring(e)
   end
  end
 elseif name=="Installed" then local id,e=self.jobs:start("pacman -Q",{label="installed packages"}); self.viewjob=id and {id=id,kind="installed"} or nil; self.notice=id and "Loading installed packages…" or tostring(e)
 elseif name=="History" then self.rows={}; for _,line in ipairs(history.list()) do if line~="" then local d,a,n,r,detail=line:match("^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t?(.*)$"); self.rows[#self.rows+1]={Name=n or line,Version=r or "",Description=(d or "").." · "..(a or "").." · "..(detail or "")} end end; self.notice="Operation history"
 elseif name=="Cache" then local id,e=self.jobs:start("du -sh /var/cache/pacman/pkg 2>/dev/null || true; printf 'Cached package files: '; find /var/cache/pacman/pkg -maxdepth 1 -type f -name '*.pkg.tar.*' 2>/dev/null | wc -l",{label="pacman cache"}); self.viewjob=id and {id=id,kind="cache"} or nil; self.notice=id and "Inspecting pacman cache…" or tostring(e)
 elseif name=="AUR" then self.notice=tr(C.language,"search_hint") else self.notice=tr(C.language,"idle") end
 self.idx=math.max(1,math.min(self.idx,math.max(1,#self.rows)))
end
function App:render()
 if not self.renderer then self.renderer=require("renderer").new(self,C) end
 self.renderer:draw(self)
end
function App:phase_error(completed,result)
 local action=completed.action; if not action or action=="build" or action=="install-deps" or action=="install-package" then action="install" end
 local _,msg=installer.finish(action,completed.name,result); self.install_phase=nil
 self.notice=tr(C.language,"error").." "..tostring(msg):sub(1,180)
 self.completed_operation={state="FAILED",name=completed.name,known=false,current=0,total=0}
end
function App:start_build(name)
 local cmd,err=installer.command("build",name,nil,true)
 if not cmd then self:phase_error({name=name},{code=1,stderr=err}); return end
 local id,e=self.jobs:start(cmd,{label="build "..name,max_output=installer.review_max_output})
 if not id then self:phase_error({name=name},{code=1,stderr=e}); return end
 self.activejob={id=id,action="build",name=name,started_at=u.monotonic()}; self.notice="build "..name.." started"
end
function App:start_final_install(name,password)
 local cmd,err=installer.command("install-package",name,nil,true)
 if not cmd then self:phase_error({name=name},{code=1,stderr=err}); return end
 local id,e=self.jobs:start(cmd,{label="install "..name,sudo_password=password,sudo_selective=true,max_output=installer.review_max_output})
 if not id then self:phase_error({name=name},{code=1,stderr=e}); return end
 self.install_phase=nil; self.activejob={id=id,action="install",name=name,started_at=u.monotonic()}; self.notice="install "..name.." started"
end
function App:begin_install(item)
 local deps,err=installer.dependencies(item.name,true)
 if not deps then self.notice=tr(C.language,"error").." "..tostring(err):sub(1,180); self.install_phase=nil; return end
 self.review=nil; self.install_phase={deps=deps}
 if #deps>0 then self:prompt_sudo({action="install-deps",name=item.name,deps=deps}) else self:start_build(item.name) end
end
function App:prompt_sudo(item)
 self.completed_operation=nil; if item.action~="install-deps" then self.install_phase=nil end
 self.sudo_prompt={action=item.action,name=item.name,deps=item.deps,job_action=item.job_action,password=""}
 self.notice="Sudo password: [hidden]"
end
function App:start_sudo_prompt(password)
 local prompt=self.sudo_prompt; if not prompt then return end
 if password=="" then self.notice="Enter your sudo password"; return end
 self.sudo_prompt=nil
 local action=prompt.action; local job_action=prompt.job_action or action
 local cmd,err=installer.command(action,prompt.name,prompt.deps,true)
 if not cmd then self:phase_error({name=prompt.name,action=action},{code=1,stderr=err}); return end
 local id,e=self.jobs:start(cmd,{label=job_action.." "..prompt.name,sudo_password=password,sudo_selective=(action=="install-package"),max_output=installer.review_max_output})
 if not id then self:phase_error({name=prompt.name,action=action},{code=1,stderr=e}); return end
 if action=="install-deps" and self.install_phase then self.install_phase.password=password end
 self.activejob={id=id,action=job_action,name=prompt.name,started_at=u.monotonic()}; self.notice=job_action.." "..prompt.name.." started"
end
function App:action(key,meta)
 if key=="MODIFIED" and meta then
  if meta.ctrl and not meta.shift and (meta.key=="q" or meta.key=="Q") then key="QUIT"
  elseif meta.ctrl and meta.shift and meta.key=="TAB" then key="BACKSPACE"
  elseif meta.ctrl and meta.shift and meta.alt and meta.key=="ENTER" then key="ENTER"
  elseif meta.ctrl and meta.shift and (meta.key=="ENTER" or meta.key=="SPACE") then key=meta.key=="SPACE" and " " or "ENTER"
  else key=meta.key=="SPACE" and " " or meta.key end
 end
 if key=="QUIT" then return false end
 -- A finished operation stays visible until the user explicitly returns.
 -- Consume that key so it cannot accidentally trigger another operation.
 if self.completed_operation then self.completed_operation=nil; return true end
 if self.sudo_prompt then
  if key=="ESC" then self.sudo_prompt=nil; self.install_phase=nil; self.review=nil; self.install_queue=nil; self.notice=tr(C.language,"cancelled")
  elseif key=="ENTER" then self:start_sudo_prompt(self.sudo_prompt.password)
  elseif key=="BACKSPACE" then self.sudo_prompt.password=utf8_backspace(self.sudo_prompt.password)
  elseif #key==1 then self.sudo_prompt.password=self.sudo_prompt.password..key end
  return true
 end
 if self.confirm then
  if self.review and (key=="w" or key=="W" or key=="UP") then self.review_scroll=math.max(1,(self.review_scroll or 1)-1)
  elseif self.review and (key=="s" or key=="S" or key=="DOWN") then self.review_scroll=(self.review_scroll or 1)+1
  elseif key=="ESC" or key=="n" or key=="N" then self.notice=tr(C.language,"cancelled"); self.confirm=nil; self.review=nil; self.install_queue=nil
  elseif key=="y" or key=="Y" or key=="s" or key=="S" then
   local item=self.confirm; self.confirm=nil
   if item.action=="install" then self:begin_install(item)
   elseif item.action~="prepare" then self:prompt_sudo(item)
   else
    local cmd,err=installer.command("prepare",item.name)
    if not cmd then self.notice=tostring(err) else
     local job_opts={label=item.action.." "..item.name,max_output=installer.review_max_output}; local id,e=self.jobs:start(cmd,job_opts)
     if id then self.activejob={id=id,action=item.action,name=item.name,started_at=u.monotonic(),total_path=installer.progress_paths(item.name),archive_path=installer.archive_path(item.name)}; self.notice=item.action.." "..item.name.." started" else self.notice=tostring(e) end
    end
   end
  end; return true
 end
 if self.activejob and (key=="c" or key=="C") then self.jobs:cancel(self.activejob.id); self.notice="Cancellation requested"; return true end
 if self.searchmode then
  if key=="ESC" then self.searchmode=false; self:transition("search-close"); self:loadtab() elseif key=="ENTER" then self.searchmode=false; self:transition("search-results"); local kind=(self.tab==3 and "Anime" or self.tab==4 and "Streaming" or nil); self:search(self.query,kind) elseif key=="BACKSPACE" then self.query=utf8_backspace(self.query) elseif #key==1 then self.query=self.query..key end; return true
 end
 if key=="UP" or key:lower()==C.keys.up then self.idx=math.max(1,self.idx-1) elseif key=="DOWN" or key:lower()==C.keys.down then self.idx=math.min(math.max(#self.rows,1),self.idx+1)
 elseif key:lower()==C.keys.previous_tab then self.tab=(self.tab-2)%#C.tabs+1; self:loadtab() elseif key:lower()==C.keys.next_tab then self.tab=self.tab%#C.tabs+1; self:loadtab()
 elseif key=="1" then self.tab=3; self:loadtab() elseif key=="2" then self.tab=4; self:loadtab() elseif key=="0" then self.tab=1; self:loadtab()
 elseif key=="TAB" then if u.monotonic()-self.lasttab<.75 then self.searchmode=true; self:transition("search-open"); self.query=""; self.notice=tr(C.language,"search_hint") end; self.lasttab=u.monotonic()
 elseif key==" " then local p=self.rows[self.idx]; if p then self.selected[p.Name]=not self.selected[p.Name]; self:transition("selection") end
 elseif key=="ENTER" then local p=self.rows[self.idx]; if p and self.tab>=1 and self.tab<=4 and not self.activejob then
  local names={}; for _,row in ipairs(self.rows) do if self.selected[row.Name] then names[#names+1]=row.Name end end
  if #names>0 then self.install_queue=names; local first=table.remove(self.install_queue,1); self.confirm={action="prepare",name=first}; self.notice=string.format(tr(C.language,"fetch_review"),first)
  else self.install_queue=nil; self.confirm={action="prepare",name=p.Name}; self.notice=string.format(tr(C.language,"fetch_review"),p.Name) end
 end
 elseif key=="BACKSPACE" then local p=self.rows[self.idx]; if p and self.tab==5 and not self.activejob then local names={}; for _,row in ipairs(self.rows) do if self.selected[row.Name] then names[#names+1]=row.Name end end; if #names>0 then self.confirm={action="remove-many",name=table.concat(names,",")} else self.confirm={action="remove",name=p.Name} end; self.notice=tr(C.language,"remove_hint") end
 elseif (key=="c" or key=="C") and self.tab==7 and not self.activejob then self.confirm={action="clean-cache",name="pacman cache"}; self.notice=tr(C.language,"cache_hint")
 elseif key=="CTRL" and meta==3 then
  if self.activejob then self.jobs:cancel(self.activejob.id); self.notice="Cancellation requested"
  elseif self.searchjob then self.jobs:cancel(self.searchjob); self.notice="Search cancelled"
  elseif self.viewjob then self.jobs:cancel(self.viewjob.id); self.notice="System query cancelled"
  else self.notice="Use Ctrl-Q to leave MOMMAUR" end
 elseif key=="CTRL" then end
 return true
end
function App:run()
 local uid_probe=u.run("id -u"); if not uid_probe then io.stderr:write("MOMMAUR could not determine the invoking UID; refusing to continue.\n"); return end
 if u.trim(uid_probe)=="0" then io.stderr:write(tr(C.language,"root").."\n"); return end
 local t=termmod.new(); local ok,e=t:enter(); if not ok then io.stderr:write("MOMMAUR needs an interactive terminal: "..tostring(e).."\n"); return end; self.terminal=t
 local success,err=xpcall(function() self:loadtab(); local alive=true; while alive do local before=u.monotonic(); if not C.reduce_motion then self.anim:update(before); self.particles:update(self.anim.dt) end; local poll_interval=self.activejob and .05 or .1; if not self.last_poll or before-self.last_poll>=poll_interval then self.last_poll=before; self:poll() end; self:render(); local key,meta=t:read(); if key then alive=self:action(key,meta) end; local wait=1/(self.anim.fps or 30)-(u.monotonic()-before); if wait>0 then u.sleep(wait) end end end,debug.traceback)
 self.sudo_prompt=nil; self.install_phase=nil; self.jobs:shutdown(); t:leave(); if not success then io.stderr:write("\nMOMMAUR error: "..tostring(err).."\n") end
end
return App
