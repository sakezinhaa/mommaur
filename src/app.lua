local C=require("config"); local u=require("util"); local progress=require("progress"); local aur=require("aur"); local termmod=require("terminal"); local Anim=require("animation"); local Part=require("particles"); local Circle=require("circle"); local tr=require("i18n"); local history=require("history"); local installer=require("installer"); local Jobs=require("jobs")
local App={}; App.__index=App
local tab_i18n={"tab_home","tab_aur","tab_anime","tab_streaming","tab_installed","tab_history","tab_cache"}
local function esc(s) return tostring(s or ""):gsub("[%z\1-\8\11\12\14-\31\127]","?") end
local function utf8_backspace(s) local i=#s; while i>1 do local b=s:byte(i); if b<128 or b>191 then break end; i=i-1 end; return s:sub(1,i-1) end
function App.new() return setmetatable({tab=1,rows={},idx=1,selected={},query="",searchmode=false,notice=tr(C.language,"idle"),anim=Anim.new(C.reduce_motion and 15 or C.fps),particles=Part.new(C.reduce_motion and 0 or C.particles),lasttab=0,scroll=0,jobs=Jobs.new(),orphans={},activejob=nil,searchjob=nil,viewjob=nil,review=nil,confirm=nil},App) end
function App:transition(kind)
 if C.reduce_motion then return end
 self.anim:cancel("ui-transition"); self.transition_kind=kind; self.transition_progress=0
 self.anim:add("ui-transition",.32,function(effect) self.transition_progress=self.anim:ease(effect.elapsed/effect.duration) end,function() self.transition_kind=nil; self.transition_progress=nil end)
end
function App:search(q,kind)
 self.notice=tr(C.language,"search"); self.searchjob=nil
 if q=="" then self.rows={}; self.notice=tr(C.language,"empty"); return end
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
   if not self.jobs:cleanup(self.viewjob.id) then self.orphans[#self.orphans+1]=self.viewjob.id end; local kind=self.viewjob.kind; self.viewjob=nil; self.rows={}
   if r.code~=0 then self.notice=tr(C.language,"error").." "..tostring(r.stderr):sub(1,180)
   elseif kind=="installed" then for line in (r.stdout.."\n"):gmatch("(.-)\n") do local name,ver=line:match("^(%S+)%s+(%S+)"); if name then self.rows[#self.rows+1]={Name=name,Version=ver,Description="Installed package"} end end; self.notice="Installed packages: "..#self.rows
   else for line in (r.stdout.."\n"):gmatch("(.-)\n") do if line~="" then self.rows[#self.rows+1]={Name=line,Description=kind=="home" and "System status" or "Pacman cache"} end end; self.notice=#self.rows>0 and tr(C.language,"found") or tr(C.language,"empty") end
   self.idx=1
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
  if self.activejob.total_path and u.monotonic()-(self.activejob.progress_checked or 0)>=.12 then
   self.activejob.progress_checked=u.monotonic()
   local total=tonumber(u.read(self.activejob.total_path) or "")
   local bytes=tonumber(u.trim(u.run("stat -c %s -- "..u.quote(self.activejob.archive_path)) or ""))
   self.activejob.progress=progress.percent(bytes,total)
  end
  local result=self.jobs:poll(self.activejob.id)
  if result and not result.running then
   local completed=self.activejob; local ok,msg=installer.finish(completed.action,completed.name,result)
   if not self.jobs:cleanup(self.activejob.id) then self.orphans[#self.orphans+1]=self.activejob.id end
   if completed.action=="prepare" and ok then
    self.review={name=completed.name,text=result.stdout}; self.review_scroll=1; self.confirm={action="install",name=completed.name}; self.notice=tr(C.language,"review_hint")
   else self.notice=(ok and tr(C.language,"done") or tr(C.language,"error")).." "..tostring(msg):sub(1,180); if not C.reduce_motion then self.particles:burst(.5,.45,14,ok and "success" or "error") end; self.review=nil
    self.completed_operation={state=ok and "COMPLETE" or "FAILED",name=completed.name,until_at=u.monotonic()+1.1}
    if completed.action=="prepare" then self.install_queue=nil end
    if completed.action=="remove" or completed.action=="remove-many" then self.selected={}; if ok and self.tab==5 then self:loadtab() end end
    if ok and self.tab==6 and completed.action~="prepare" then self:loadtab() end
    if completed.action=="clean-cache" then self:loadtab() end
    if completed.action=="install" and ok and self.install_queue and #self.install_queue>0 then local nextname=table.remove(self.install_queue,1); self.confirm={action="prepare",name=nextname}; self.notice="Next selected package: inspect "..nextname.."? Y/N" elseif completed.action=="install" then self.install_queue=nil end
   end
   self.activejob=nil
  elseif result and result.running then self.notice=self.activejob.action.." "..self.activejob.name.." … (C cancels)" end
 end
end
function App:loadtab()
 local name=C.tabs[self.tab]
 if self.loaded_tab and self.loaded_tab~=self.tab then self:transition("tab") end; self.loaded_tab=self.tab
 if self.viewjob then self.jobs:cancel(self.viewjob.id); self.orphans[#self.orphans+1]=self.viewjob.id; self.viewjob=nil end
 if self.searchjob then self.jobs:cancel(self.searchjob); self.orphans[#self.orphans+1]=self.searchjob; self.searchjob=nil end
 self.rows={}
 if name=="Home" then
  local cmd="printf 'MOMMAUR version: "..C.version.."\\nProfile: "..C.profile.."\\nInstalled packages: '; pacman -Qq 2>/dev/null | wc -l; printf 'Available updates:'; pacman -Qu 2>/dev/null || true"
  local id,e=self.jobs:start(cmd,{label="system overview"}); self.viewjob=id and {id=id,kind="home"} or nil; self.notice=id and "Mommy is checking your system…" or tostring(e)
 elseif name=="Installed" then local id,e=self.jobs:start("pacman -Q",{label="installed packages"}); self.viewjob=id and {id=id,kind="installed"} or nil; self.notice=id and "Loading installed packages…" or tostring(e)
 elseif name=="History" then self.rows={}; for _,line in ipairs(history.list()) do if line~="" then local d,a,n,r,detail=line:match("^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t?(.*)$"); self.rows[#self.rows+1]={Name=n or line,Version=r or "",Description=(d or "").." · "..(a or "").." · "..(detail or "")} end end; self.notice="Operation history"
 elseif name=="Cache" then local id,e=self.jobs:start("du -sh /var/cache/pacman/pkg 2>/dev/null || true; printf 'Cached package files: '; find /var/cache/pacman/pkg -maxdepth 1 -type f -name '*.pkg.tar.*' 2>/dev/null | wc -l",{label="pacman cache"}); self.viewjob=id and {id=id,kind="cache"} or nil; self.notice=id and "Inspecting pacman cache…" or tostring(e)
 elseif name=="AUR" or name=="Anime" or name=="Streaming" then self.notice=tr(C.language,"search_hint") else self.notice=tr(C.language,"idle") end
 self.idx=math.max(1,math.min(self.idx,math.max(1,#self.rows)))
end
local function rgb(x) return "\27[38;2;"..x.."m" end
function App:render()
 local h,w=self.terminal:size(); local a=self.anim; local title=a:fg(.02); local border=a:fg(.31); local active=a:fg(.62); local reset="\27[0m"; local cyan=C.high_contrast and "\27[97;1m" or (C.truecolor and "\27[38;2;110;220;255m" or "\27[96m"); local dim=C.high_contrast and "\27[97m" or (C.truecolor and "\27[38;2;130;145;165m" or "\27[90m"); local bg=C.truecolor and "\27[48;2;20;23;34m" or "\27[40m"
 local out={"\27[H\27[2J",bg}; local function put(s) out[#out+1]=s end
 put(title.."╭─ MOMMAUR "..C.version.." ─ "..tr(C.language,"brandline").." "..string.rep("─",math.max(1,w-50)).."╮"..reset.."\n")
 put(dim.."  "); for i,n in ipairs(C.tabs) do local label=tr(C.language,tab_i18n[i]); put((self.tab==i and active.."["..label.."]" or " "..label.." ")..dim.." ") end; put(reset.."\n")
 if self.transition_progress then local width=math.max(1,w-4); local filled=math.floor(width*self.transition_progress); put(active..string.rep("━",filled)..dim..string.rep("─",math.max(0,width-filled))..reset.."\n") end
 local inner=w-4; local left=math.floor(inner*.52); local right=inner-left-1
 local package_label=tr(C.language,"packages"); local details_label=tr(C.language,"details")
 put(dim.."  "..package_label..string.rep(" ",math.max(1,left-#package_label-2))..details_label..reset.."\n")
 put(border.."╭"..string.rep("─",left).."┬"..string.rep("─",right).."╮"..reset.."\n")
 local maxrows=math.max(3,h-11); if self.idx>self.scroll+maxrows then self.scroll=self.idx-maxrows elseif self.idx<=self.scroll then self.scroll=self.idx-1 end
 local review_lines=self.review and u.lines(self.review.text or "") or nil; local detail_width=math.max(1,right-3); local preview_lines={}; local details={}; local selected=self.rows[self.idx]
 if review_lines then preview_lines[1]="PKGBUILD · "..self.review.name; for _,line in ipairs(review_lines) do local clean=esc(line); if #clean==0 then preview_lines[#preview_lines+1]="" else while #clean>detail_width do preview_lines[#preview_lines+1]=clean:sub(1,detail_width); clean=clean:sub(detail_width+1) end; preview_lines[#preview_lines+1]=clean end end end
 if selected and not review_lines then local p=selected
  local function join(t) if type(t)~="table" then return "" end; return table.concat(t,", ") end
  local raw={p.Description or "", tr(C.language,"version")..": "..tostring(p.Version or "—"), tr(C.language,"url")..": "..tostring(p.URL or "—"), tr(C.language,"depends")..": "..(join(p.Depends)~="" and join(p.Depends) or tr(C.language,"none")), tr(C.language,"build_depends")..": "..(join(p.MakeDepends)~="" and join(p.MakeDepends) or tr(C.language,"none")), tr(C.language,"check_depends")..": "..(join(p.CheckDepends)~="" and join(p.CheckDepends) or tr(C.language,"none")), tr(C.language,"conflicts")..": "..(join(p.Conflicts)~="" and join(p.Conflicts) or tr(C.language,"none")), tr(C.language,"provides")..": "..(join(p.Provides)~="" and join(p.Provides) or tr(C.language,"none")), tr(C.language,"license")..": "..(join(p.License)~="" and join(p.License) or tr(C.language,"unknown")), tr(C.language,"maintainer")..": "..tostring(p.Maintainer or tr(C.language,"orphan")), tr(C.language,"votes")..": "..tostring(p.NumVotes or 0).." · "..tr(C.language,"popularity")..": "..tostring(p.Popularity or 0), tr(C.language,"out_of_date")..": "..tostring(p.OutOfDate or tr(C.language,"no"))}
  for _,line in ipairs(raw) do local clean=esc(line); while #clean>detail_width do details[#details+1]=clean:sub(1,detail_width); clean=clean:sub(detail_width+1) end; details[#details+1]=clean end
 end
 for j=1,maxrows do local n=j+self.scroll; local p=self.rows[n]; local ln=""; if p then local mark=self.selected[p.Name] and "◆ " or "  "; ln=mark..(p.Name or "?")..(p.Version and p.Version~="" and "  "..p.Version or "") end
  local c=(n==self.idx and p) and (C.high_contrast and "\27[30;103m\27[1m" or a:bg(.43)..active) or dim
  put(c.."│ "..ln:sub(1,math.max(1,left-2))..string.rep(" ",math.max(0,left-#ln-1))..reset..border.."│"..reset)
  local detail=review_lines and preview_lines[(self.review_scroll or 1)+j-1] or details[j] or ""
  put(" "..cyan..detail..reset..string.rep(" ",math.max(0,right-#detail-1))..border.."│"..reset.."\n")
 end
 put(border.."╰"..string.rep("─",left).."┴"..string.rep("─",right).."╯"..reset.."\n")
 local p=self.rows[self.idx]; if p then put(cyan.."  "..esc(p.Name)..reset.."  "); put(dim.."Version "..esc(p.Version).."  Votes "..esc(p.NumVotes).."  Popularity "..esc(p.Popularity)..reset.."\n") else put("\n") end
 if self.searchmode then put(active.."  Search › "..esc(self.query).."_"..reset.."\n") else put(dim.."  "..esc(self.notice)..reset.."\n") end
 local pulse=C.reduce_motion and 1 or math.floor((math.sin(a.time*3)+1)*2); local decoration={"✦","✧","·","˚"}; local stars={"·","✧","˚","✦"}; local particles={}
 local first_particle=math.max(1,#self.particles.items-C.particles+1)
 for i=first_particle,#self.particles.items do local p=self.particles.items[i]; local x=math.max(1,math.min(w-4,math.floor(p.x*(w-4))+1)); local pc=p.kind=="error" and "\27[91m" or (p.kind=="success" and "\27[92m" or active); particles[#particles+1]=string.format("\27[%d;%dH%s%s",math.max(1,math.min(h-1,math.floor(p.y*(h-2))+1)),x,pc,stars[(i%#stars)+1]) end
 put(table.concat(particles).."\27[H")
 if self.activejob then
  local ring={"◜","◠","◝","◞","◡","◟"}; local glyph=ring[(math.floor(a.time*8)%#ring)+1]
  put(active.."  "..glyph.."  "..esc(self.activejob.action).." · "..esc(self.activejob.name).." · running (C cancels)"..reset.."\n")
 end
 put(title.."  "..decoration[pulse+1].." Mommy "..esc(self.notice):sub(1,math.max(12,w-16))..reset.."\n")
 local alternatives=tr(C.language,"select").." · "..tr(C.language,"install").." · "..tr(C.language,"remove")
 local controls=string.format(tr(C.language,"controls"),alternatives)
 put(dim.."  "..controls..(self.review and (" · "..tr(C.language,"preview_scroll")) or "")..reset.."\n")
 put(border.."╰"..string.rep("─",math.max(1,w-4)).."╯"..reset)
 if self.completed_operation and self.completed_operation.until_at<=u.monotonic() then self.completed_operation=nil end
 if (self.activejob or self.completed_operation) and w>=38 and h>=14 then
  local state,label,percent
  if self.activejob then state=({prepare="DOWNLOAD",install="INSTALL",remove="REMOVE",["remove-many"]="REMOVE",["clean-cache"]="CACHE"})[self.activejob.action] or "OPERATION"; label=self.activejob.name; percent=self.activejob.progress
  else state=self.completed_operation.state; label=self.completed_operation.name end
  put(Circle.draw(C.reduce_motion and 0 or a.time,w,h,state,label,percent,{truecolor=C.truecolor,high_contrast=C.high_contrast,anim=a}))
 end
 io.write(table.concat(out)); io.flush()
end
function App:ask(message) self.notice=message; self:render(); termmod:leave(); io.write("\n"..message.." "); local x=io.read("*l"); local ok=termmod:enter(); if not ok then return nil end; return x end
function App:action(key,meta)
 if key=="MODIFIED" and meta then
  if meta.ctrl and not meta.shift and (meta.key=="q" or meta.key=="Q") then key="QUIT"
  elseif meta.ctrl and meta.shift and meta.key=="TAB" then key="BACKSPACE"
  elseif meta.ctrl and meta.shift and meta.alt and meta.key=="ENTER" then key="ENTER"
  elseif meta.ctrl and meta.shift and (meta.key=="ENTER" or meta.key=="SPACE") then key=meta.key=="SPACE" and " " or "ENTER"
  else key=meta.key=="SPACE" and " " or meta.key end
 end
 if key=="QUIT" then return false end
 if self.confirm then
  if self.review and (key=="w" or key=="W" or key=="UP") then self.review_scroll=math.max(1,(self.review_scroll or 1)-1)
  elseif self.review and (key=="s" or key=="S" or key=="DOWN") then self.review_scroll=(self.review_scroll or 1)+1
  elseif key=="ESC" or key=="n" or key=="N" then self.notice=tr(C.language,"cancelled"); self.confirm=nil; self.review=nil; self.install_queue=nil
  elseif key=="y" or key=="Y" or key=="s" or key=="S" then
   local item=self.confirm; self.confirm=nil
   if item.action=="install" or item.action=="remove" or item.action=="remove-many" or item.action=="clean-cache" then
    self.terminal:leave(); local sudo=os.execute("sudo -v"); local entered,enter_err=self.terminal:enter()
    if not entered then self.notice=tr(C.language,"tty_error")..tostring(enter_err); return true end
    if sudo~=true and sudo~=0 then self.notice=tr(C.language,"privilege_error"); return true end
   end
   local cmd,err=installer.command(item.action,item.name)
   if not cmd then self.notice=tostring(err) else local id,e=self.jobs:start(cmd,{label=item.action.." "..item.name}); if id then self.activejob={id=id,action=item.action,name=item.name}; if item.action=="prepare" then self.activejob.total_path=installer.progress_paths(item.name); self.activejob.archive_path=installer.archive_path(item.name) end; self.notice=item.action.." "..item.name.." started" else self.notice=tostring(e) end end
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
 elseif key=="ENTER" then local p=self.rows[self.idx]; if p and self.tab>=2 and self.tab<=4 and not self.activejob then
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
 if os.execute("test \"$(id -u)\" = 0") == true then io.stderr:write(tr(C.language,"root").."\n") end
 local t=termmod.new(); local ok,e=t:enter(); if not ok then io.stderr:write("MOMMAUR needs an interactive terminal: "..tostring(e).."\n"); return end; self.terminal=t
 local success,err=xpcall(function() self:loadtab(); local alive=true; while alive do local before=u.monotonic(); if not C.reduce_motion then self.anim:update(before); self.particles:update(self.anim.dt) end; self:poll(); self:render(); local key,meta=t:read(); if key then alive=self:action(key,meta) end; local wait=1/(self.anim.fps or 30)-(u.monotonic()-before); if wait>0 then os.execute("sleep "..string.format("%.4f",wait)) end end end,debug.traceback)
 self.jobs:shutdown(); t:leave(); if not success then io.stderr:write("\nMOMMAUR error: "..tostring(err).."\n") end
end
return App
