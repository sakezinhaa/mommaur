-- Integrated Lavender Dream renderer. All effects are composed into the real cell canvas.
local Renderer={}; Renderer.__index=Renderer
local Theme=require("theme"); local Canvas=require("canvas"); local Atmosphere=require("atmosphere")
local CircularProgress=require("circular_progress"); local ProgressAnimator=require("progress_animator"); local Spring=require("springs"); local Trails=require("motion_trails")
local Easing=require("easing"); local u=require("util"); local tr=require("i18n")
local tab_i18n={"tab_home","tab_aur","tab_anime","tab_streaming","tab_installed","tab_history","tab_cache"}
local function clamp(v,a,b) return math.max(a,math.min(b,v)) end
local function safe(s) local out=tostring(s or ""):gsub("[%z\1-\31\127]","?"); return out end
local function join(t) if type(t)~="table" then return "" end; return table.concat(t,", ") end
local function text_width(T,s) return T:width(s) end
local function text_wrap(T,text,width)
 text=tostring(text or ""); local out={}; width=math.max(1,width or 1)
 for line in (text.."\n"):gmatch("(.-)\n") do
  local raw=safe(line)
  while text_width(T,raw)>width do local part=T:take(raw,width); out[#out+1]=part; raw=raw:sub(#part+1) end
  out[#out+1]=raw
 end
 return out
end
function Renderer.new(app,config)
 config=config or require("config"); local T=Theme.create(config)
 local r={config=config,theme=T,selection=Spring.new(app.idx or 1),tab=Spring.new(app.tab or 1),trails=Trails.new(),time=0,last=u.monotonic()}
 r.atmosphere=Atmosphere.new(80,24,T,{particles=config.particles,reduced_motion=config.reduce_motion})
 r.circular=CircularProgress.new(T); r.canvas=Canvas.new(80,24,T); r.progress_animator=ProgressAnimator.new(); r.progress_job=nil; r.operation_progress=nil
 return setmetatable(r,Renderer)
end
function Renderer:resize(w,h)
 if not self.canvas or self.canvas.w~=w or self.canvas.h~=h then
  self.canvas=Canvas.new(w,h,self.theme); self.atmosphere:set_size(w,h)
 end
end
function Renderer:update_operation(app)
 local job=app.activejob or app.sudo_prompt; local completed=not job and app.completed_operation or nil
 local known,current,total,key,reset=false,0,0,nil,false
 if job then
  known=tonumber(job.progress_total)~=nil and tonumber(job.progress_total)>0
  current=tonumber(job.progress_current or job.progress_bytes) or 0; total=tonumber(job.progress_total) or 0
  local identity=job.id or job; reset=identity~=self.progress_job; self.progress_job=identity; key="job:"..tostring(identity)
 elseif completed then
  known=completed.known==true; current=completed.current or 0; total=completed.total or 0; key="complete:"..tostring(completed); self.progress_job=nil
 else self.progress_job=nil end
 local target=known and total>0 and clamp(current/total*100,0,100) or nil
 local value=self.progress_animator:update(key,known,target,self.time,reset,self.config.reduce_motion)
 self.operation_progress={known=known,current=current,total=total,value=value}
end
function Renderer:update(dt,app)
 dt=clamp(dt or 0,0,.1); self.time=self.time+dt; local reduced=self.config.reduce_motion
 if app.idx~=self.selection.target then self.trails:push("selection",self.selection.value,app.idx); self.selection:set(app.idx) end
 if app.tab~=self.tab.target then self.trails:push("tab",self.tab.value,app.tab); self.tab:set(app.tab) end
 if reduced then self.selection:snap(app.idx); self.tab:snap(app.tab); self.trails:clear() else
  self.selection:update(dt,170,22); self.tab:update(dt,190,24); self.trails:update(dt)
 end
 self.atmosphere.reduced=reduced; self.atmosphere:update(dt)
 self.atmosphere:set_parallax((self.selection.value-(app.idx or 1))*.8,(self.tab.value-(app.tab or 1))*.4)
 self:update_operation(app)
end
function Renderer:header(canvas,app,operation)
 local T=self.theme; local C=self.config
 local reveal=self.config.reduce_motion and 1 or Easing.ease_out(clamp(self.time/.55,0,1)); local word=T:take("MOMMAUR",math.max(1,math.floor(7*reveal)))
 canvas:text(2,1,word,T:fg(T.colors.light_lavender),nil)
 if reveal>=1 then canvas:text(11,1,"v"..safe(C.version),T:fg(T.colors.soft_lilac),nil) end
 canvas:text(2,2,safe(tr(C.language,"brandline")),T:fg(T.colors.mist),nil,canvas.w-4)
 if operation then canvas:text(math.max(14,canvas.w-18),1,safe(operation),T:fg(T.colors.pastel_pink),nil,16) end
end
local function draw_tabs(self,canvas,app,y)
 local T=self.theme; local C=self.config; local x=2; local positions={}
 for i,_ in ipairs(C.tabs) do local label=safe(tr(C.language,tab_i18n[i])); local tw=T:width(label)+4; if x+tw>canvas.w-2 then break end
  positions[i]=x; local active=app.tab==i
  if active then canvas:fill(x,y,tw,1," ",T:fg(T.colors.light_lavender),T:bg(T.colors.dark_plum)) end
  canvas:text(x+2,y,label,active and T:fg(T.colors.blush) or T:fg(T.colors.mist),active and T:bg(T.colors.dark_plum) or nil)
  x=x+tw+1
 end
 if #positions>0 then
  local value=clamp(self.tab.value,1,#positions); local lo=math.floor(value); local hi=math.min(#positions,lo+1); local f=value-lo
  local ax=positions[lo] or 2; local bx=positions[hi] or ax; local ix=math.floor(ax+(bx-ax)*f)
  local indicator=T.unicode and "━━━" or "==="; canvas:text(ix,y+1,indicator,T:fg(T.colors.soft_lilac),nil,3)
  for _,item in ipairs(self.trails.items) do if item.kind=="tab" then
   local function position(value) value=clamp(value,1,#positions); local lo=math.floor(value); local hi=math.min(#positions,lo+1); local f=value-lo; return (positions[lo] or 2)+((positions[hi] or positions[lo] or 2)-(positions[lo] or 2))*f end
   local trail_x=math.floor(position(item.from)+(position(item.to)-position(item.from))*(1-item.life)); canvas:set(trail_x,y+1,T.unicode and "·" or ".",T:fg(T.colors.soft_lilac),nil)
  end end
 end
end
function Renderer:normal(canvas,app)
 local T=self.theme; local C=self.config; local w,h=canvas.w,canvas.h
 self:header(canvas,app,nil); draw_tabs(self,canvas,app,4)
 if w<42 or h<14 then canvas:text(2,7,"Enlarge terminal for full workspace.",T:fg(T.colors.mist),nil,w-4); return end
 local status_y=h-4; local top=6; local bottom=status_y-1; local panel_h=bottom-top+1
 local inner=w-4; local leftw=math.max(12,math.floor(inner*.48)); local rightx=2+leftw+1; local rightw=math.max(10,w-rightx-2)
 local border=T:fg(T.colors.muted_purple); local panel_bg=T:bg(T.colors.dark_plum); local text_fg=T:fg(T.colors.light_lavender); local dim=T:fg(T.colors.mist)
 canvas:box(2,top,leftw,panel_h,border,panel_bg,safe(tr(C.language,"packages")))
 canvas:box(rightx,top,rightw,panel_h,border,panel_bg,safe(tr(C.language,"details")))
 local maxrows=math.max(1,panel_h-2); if app.idx> (app.scroll or 0)+maxrows then app.scroll=app.idx-maxrows elseif app.idx<=(app.scroll or 0) then app.scroll=math.max(0,app.idx-1) end
 local scroll=app.scroll or 0; local list_x=3; local list_y=top+1; local list_w=leftw-2
 -- The selection background glides between rows; text remains stable and readable.
 local sy=math.floor(clamp(list_y+(self.selection.value-1)-scroll,list_y,list_y+maxrows-1))
 canvas:fill(list_x,sy,list_w,1," ",text_fg,T:bg(T.colors.muted_purple))
 for _,item in ipairs(self.trails.items) do if item.kind=="selection" then local tr_y=clamp(list_y+(item.from-1)-scroll,list_y,list_y+maxrows-1); canvas:set(list_x,tr_y,T.unicode and "·" or ".",T:fg(T.colors.soft_lilac),nil) end end
 for j=1,maxrows do local n=j+scroll; local p=app.rows[n]; if not p then break end; local y=list_y+j-1; local is_sel=n==app.idx; local chosen=app.selected[p.Name]
  local mark=self.theme.unicode and (chosen and "◆" or "◇") or (chosen and "[x]" or "[ ]"); local prefix=is_sel and ">" or " "
  local line=prefix.." "..mark.." "..safe(p.Name)..(p.Version and p.Version~="" and "  "..safe(p.Version) or "")
  canvas:text(list_x,y,text_wrap(T,line,list_w)[1] or "",is_sel and T:fg(T.colors.blush) or dim,is_sel and T:bg(T.colors.muted_purple) or nil,list_w)
 end
 local selected=app.rows[app.idx]; local lines={}; local detail_x=rightx+2; local detail_w=rightw-4
 if app.review then
  lines[1]="PKGBUILD · "..safe(app.review.name); for _,line in ipairs(text_wrap(T,app.review.text or "",detail_w)) do lines[#lines+1]=line end
 elseif selected and selected.index_only then
  lines={}
  for _,line in ipairs({"AUR package", "Name: "..safe(selected.Name), "Name index only; metadata is not downloaded.", "Enter: fetch and inspect the PKGBUILD."}) do
   for _,part in ipairs(text_wrap(T,line,detail_w)) do lines[#lines+1]=part end
  end
 elseif selected then
  local p=selected; local raw={safe(p.Description or ""),safe(tr(C.language,"version")..": "..tostring(p.Version or "—")),safe(tr(C.language,"url")..": "..tostring(p.URL or "—")),safe(tr(C.language,"depends")..": "..(join(p.Depends)~="" and join(p.Depends) or tr(C.language,"none"))),safe(tr(C.language,"build_depends")..": "..(join(p.MakeDepends)~="" and join(p.MakeDepends) or tr(C.language,"none"))),safe(tr(C.language,"check_depends")..": "..(join(p.CheckDepends)~="" and join(p.CheckDepends) or tr(C.language,"none"))),safe(tr(C.language,"conflicts")..": "..(join(p.Conflicts)~="" and join(p.Conflicts) or tr(C.language,"none"))),safe(tr(C.language,"provides")..": "..(join(p.Provides)~="" and join(p.Provides) or tr(C.language,"none"))),safe(tr(C.language,"license")..": "..(join(p.License)~="" and join(p.License) or tr(C.language,"unknown"))),safe(tr(C.language,"maintainer")..": "..tostring(p.Maintainer or tr(C.language,"orphan"))),safe(tr(C.language,"votes")..": "..tostring(p.NumVotes or 0).." · "..tr(C.language,"popularity")..": "..tostring(p.Popularity or 0)),safe(tr(C.language,"out_of_date")..": "..tostring(p.OutOfDate or tr(C.language,"no")))}
  for _,line in ipairs(raw) do for _,part in ipairs(text_wrap(T,line,detail_w)) do lines[#lines+1]=part end end
 end
 local shift=app.transition_progress and app.transition_kind=="tab" and math.floor((1-Easing.ease_out(app.transition_progress))*2) or 0
 local start=app.review and (app.review_scroll or 1) or 1
 for j=1,panel_h-2 do local line=lines[start+j-1] or ""; canvas:text(detail_x+shift,top+j,line,T:fg(T.colors.light_lavender),nil,detail_w) end
 -- Mommy status and controls stay integrated rather than floating decorations.
 canvas:box(2,status_y,w-4,3,border,panel_bg,"Mommy")
 local notice=app.searchmode and ("Search › "..safe(app.query).."_") or safe(app.notice)
 canvas:text(4,status_y+1,T.unicode and "✦" or "*",T:fg(T.colors.pastel_pink),nil)
 canvas:text(6,status_y+1,notice,T:fg(T.colors.light_lavender),nil,w-10)
 local alternatives=tr(C.language,"select").." · "..tr(C.language,"install").." · "..tr(C.language,"remove")
 canvas:text(2,h-1,safe(string.format(tr(C.language,"controls"),alternatives)),dim,nil,w-4)
end
function Renderer:operation(canvas,app,completed)
 local T=self.theme; local w,h=canvas.w,canvas.h; local job=app.activejob or app.sudo_prompt; local state,label,known,current,total,status
 if job then
  state=({prepare="DOWNLOAD",build="BUILD",["install-deps"]="DEPS",["install-package"]="INSTALL",install="INSTALL",remove="REMOVE",["remove-many"]="REMOVE",["clean-cache"]="CACHE"})[job.action] or "OPERATION"; label=job.name
  known=tonumber(job.progress_total)~=nil and tonumber(job.progress_total)>0; current=tonumber(job.progress_current or job.progress_bytes) or 0; total=tonumber(job.progress_total) or 0; status="running"
 else
  state=completed.state; label=completed.name; known=completed.known==true; current=completed.current or 0; total=completed.total or 0; status=state=="COMPLETE" and "done" or "error"
 end
 self:header(canvas,app,state); canvas:text(2,3,safe(state).." · "..safe(label),T:fg(T.colors.light_lavender),nil,w-4)
 local rx=math.max(6,math.min(18,math.floor(w*.22),math.floor((h-8)/1.1))); local cx=math.floor(w/2); local cy=math.floor(h/2)-1
 local detail
 if not job and state=="COMPLETE" then detail="Operation complete"
 elseif not job then detail="Operation failed"
 elseif known and job.progress_kind=="git_objects" then detail=string.format("Git objects · %d / %d",current,total)
 elseif known and job.progress_kind=="packages" then detail=not job.progress_active and "Pacman transaction complete" or (job.progress_stage or "Pacman transaction · real measurements")
 elseif known then detail=string.format("%d / %d bytes",current,total)
 elseif job.action=="prepare" then detail="Content-Length unavailable · indeterminate"
 else detail="Waiting for operation output · indeterminate" end
 local detail_y=cy+math.floor(rx*.48)+2; if detail_y>h-3 then detail_y=cy+3 end
 local entrance=job and job.started_at and Easing.ease_out(clamp((u.monotonic()-job.started_at)/.45,0,1)) or 1
 self.circular:draw(canvas,cx,cy,rx,{known=known,current=current,total=total,time=self.time,status=status,label=state,detail=detail,detail_y=detail_y,entrance=entrance,value=self.operation_progress and self.operation_progress.value or nil,active=job and job.progress_active==true,reduced=self.config.reduce_motion,background=T:bg(T.colors.midnight_violet)})
 local hint
 if app.sudo_prompt then hint="Sudo password: [hidden] · Enter confirms · Esc cancels"
 elseif job then
  if job.sudo_approved then hint="C cancels · pacman transaction progress"
  elseif job.progress_kind=="git_objects" then hint="C cancels · real Git object progress"
  elseif job.action=="prepare" then hint="C cancels · real transferred bytes"
  else hint="C cancels · operation progress" end
 elseif completed and completed.state=="COMPLETE" then hint="Operation complete · press any key to return"
 else hint="Operation failed · press any key to return" end
 canvas:text(2,h-2,safe(hint),T:fg(T.colors.mist),nil,w-4)
end
function Renderer:events(canvas,app)
 if not app.particles or not app.particles.items then return end; local T=self.theme
 for _,p in ipairs(app.particles.items) do if p.mode=="burst" then
  local x=math.max(1,math.min(canvas.w,math.floor((p.x or .5)*(canvas.w-1))+1)); local y=math.max(1,math.min(canvas.h,math.floor((p.y or .5)*(canvas.h-1))+1)); local cell=canvas:get(x,y)
  if not cell or cell.ch==" " then local ch=T.unicode and (p.kind=="error" and "✧" or "✦") or (p.kind=="error" and "!" or "*"); canvas:set(x,y,ch,T:fg(p.kind=="error" and T.colors.pastel_pink or T.colors.blush),nil) end
 end end
end
function Renderer:draw(app)
 local h,w=app.terminal:size(); w=tonumber(w) or 80; h=tonumber(h) or 24; self:resize(w,h)
 local now=u.monotonic(); local dt=now-(self.last or now); self.last=now; self:update(dt,app)
 self.atmosphere:draw(self.canvas)
 if app.activejob or app.sudo_prompt or app.completed_operation then self:operation(self.canvas,app,app.completed_operation) else self:normal(self.canvas,app) end
 self:events(self.canvas,app); io.write(self.canvas:render()); io.flush()
end
return Renderer
