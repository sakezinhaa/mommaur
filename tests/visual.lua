package.path="./src/?.lua;"..package.path
local function eq(a,b,label) assert(a==b,(label or "assertion")..": expected "..tostring(b)..", got "..tostring(a)) end
local Theme=require("theme"); local palette=Theme.palette()
eq(table.concat(palette.midnight_violet,","),"23,18,31","midnight violet")
eq(table.concat(palette.royal_lavender,","),"128,100,162","royal lavender")
eq(table.concat(palette.pastel_pink,","),"231,183,216","pastel pink")
local T=Theme.create({truecolor=true,unicode=true})
eq(T:fg("royal_lavender"),"\27[38;2;128;100;162m","truecolor palette")
eq(T:width("Ateliê"),6,"UTF-8 cell width")
eq(T:take("Ateliê",3),"Ate","UTF-8 take")
local N=Theme.create({no_color=true,unicode=false}); eq(N:fg("light_lavender"),"","NO_COLOR foreground"); eq(N:bg("dark_plum"),"","NO_COLOR background")
local C256=Theme.create({color_level="256",unicode=true}); assert(C256:fg("soft_lilac"):find("\27[38;5;",1,true),"256-color fallback")
local E=require("easing"); for _,name in ipairs({"linear","ease_in","ease_out","ease_in_out","cubic","exponential","smoothstep"}) do eq(E[name](0),0,name.." zero"); eq(E[name](1),1,name.." one") end
local Spring=require("springs"); local spring=Spring.new(0); spring:set(1); for _=1,240 do spring:update(1/60) end; assert(math.abs(spring.value-1)<0.05,"spring must settle")
local Braille=require("braille"); local braille=Braille.new(4,2); braille:set(0,0); braille:set(1,3); eq(braille.cells[1],0x81,"Braille dot mapping"); braille:set(0.5,0.5,true)
local Canvas=require("canvas"); local ascii_canvas=Canvas.new(8,3,N); ascii_canvas:box(1,1,8,3,N:fg("mist"),N:bg("dark_plum")); eq(ascii_canvas:get(1,1).ch,"+","ASCII box corner"); eq(ascii_canvas:get(1,2).ch,"|","ASCII box side")
local fractional=Canvas.new(4,2,T); fractional:set(2.7,1.2,"X",T:fg("light_lavender"),nil); eq(fractional:get(2,1).ch,"X","fractional spring coordinates")
local blocks=require("block_renderer"); local canvas=Canvas.new(40,20,T)
blocks.new(T):ring(canvas,20,10,8,4,1,0.5,{secondary=false,particles=false}); local marked=0
for _,cell in pairs(canvas.cells) do if cell.ch~=" " then marked=marked+1 end end
assert(marked>0 and marked<180,"ring must be a thin coordinate-based arc")
local zero_canvas=Canvas.new(40,20,T); blocks.new(T):ring(zero_canvas,20,10,8,4,1,0,{secondary=false,particles=false})
for _,cell in pairs(zero_canvas.cells) do assert(not (cell.fg and (cell.fg:find("128;100;162",1,true) or cell.fg:find("185;154;217",1,true) or cell.fg:find("243;217;234",1,true))),"zero progress must not illuminate an arc") end
local active_zero=Canvas.new(40,20,T); blocks.new(T):ring(active_zero,20,10,8,4,1,0,{active=true,time=0,secondary=false,particles=false}); local active_cells=0
for _,cell in pairs(active_zero.cells) do if cell.fg and cell.fg~=T:fg(T.colors.muted_purple) then active_cells=active_cells+1 end end
assert(active_cells>0,"the current pacman package must have a visible animated highlight even at zero completed packages")
local Circular=require("circular_progress"); eq(Circular.percent_text(0),"000.000%","zero percentage"); eq(Circular.percent_text(42.891),"042.891%","three decimals"); eq(Circular.percent_text(100),"100.000%","complete percentage")
local function has_text(canvas,x,y,text) for i=1,#text do local cell=canvas:get(x+i-1,y); if not cell or cell.ch~=text:sub(i,i) then return false end end; return true end
local cp=Circular.new(T); local progress_canvas=Canvas.new(60,24,T); cp:draw(progress_canvas,30,12,10,{known=true,current=42891,total=100000,time=0,status="running",label="DOWNLOAD"})
assert(has_text(progress_canvas,26,12,"042.891%"),"percentage must be centered in the ring")
local unknown=Canvas.new(60,24,T); cp:draw(unknown,30,12,10,{known=false,current=0,total=0,time=0,status="running",label="DOWNLOAD"})
assert(has_text(unknown,26,12,"---.---%"),"unknown total must remain indeterminate")
local detail_canvas=Canvas.new(60,24,T); cp:draw(detail_canvas,30,12,10,{known=true,current=1,total=2,time=0,status="running",label="DOWNLOAD",detail="bad\n\27[31mstage",detail_y=16})
for _,cell in pairs(detail_canvas.cells) do assert(not cell.ch:find("\27",1,true) and not cell.ch:find("\n",1,true),"terminal controls must not reach rendered cells") end
local Renderer=require("renderer"); local base=require("config"); local cfg={version=base.version,language="en",tabs=base.tabs,keys=base.keys,profile="PERFORMANCE",fps=15,particles=0,truecolor=false,color_level="basic",no_color=false,unicode=true,high_contrast=false,reduce_motion=true}
local function fake_app() return {idx=1,tab=1,rows={{Name="demo",Version="1.0",Description="Demo"}},selected={},notice="ready",terminal={size=function() return 24,80 end}} end
local function capture(renderer,app) local old=io.write; local chunks={}; io.write=function(...) for i=1,select('#',...) do chunks[#chunks+1]=tostring(select(i,...)) end end; local ok,err=pcall(function() renderer:draw(app) end); io.write=old; assert(ok,err); return table.concat(chunks) end
local app=fake_app(); local renderer=Renderer.new(app,cfg); local output=capture(renderer,app); assert(output:find("MOMMAUR",1,true),"renderer must draw the real application")
app.activejob={action="prepare",name="demo",progress_bytes=42891,progress_total=100000}; output=capture(renderer,app); assert(output:find("042.891%%"),"operation must render real byte progress")
app.activejob=nil; app.sudo_prompt={action="install-package",name="demo",password="secret"}; output=capture(renderer,app); assert(output:find("Sudo password: [hidden]",1,true),"sudo prompt must stay in the operation view"); assert(not output:find("secret",1,true),"password must never be rendered"); assert(output:find("---.---%",1,true),"unknown sudo/build progress must remain indeterminate")
app.sudo_prompt=nil; app.activejob={action="install",name="demo",progress_total=2,progress_current=1,progress_kind="packages",progress_package=2,progress_stage="installing two...",progress_active=true,sudo_approved=true}; output=capture(renderer,app); assert(output:find("050.000%%"),"real pacman transaction progress must be rendered"); assert(output:find("installing two...",1,true),"pacman package stage must be visible"); assert(output:find("pacman transaction progress",1,true),"sudo-approved operation must show its live progress state")
app.activejob={action="prepare",name="demo",progress_total=5,progress_current=3,progress_kind="git_objects",progress_active=true}; output=capture(renderer,app); assert(output:find("Git objects · 3 / 5",1,true),"Git fallback must show real object measurements"); assert(output:find("real Git object progress",1,true),"Git fallback must describe its real progress source")
app.activejob=nil; app.completed_operation={state="COMPLETE",name="demo",known=true,current=1,total=1,until_at=0}; output=capture(renderer,app); assert(output:find("100.000%%"),"a real successful operation must finish at 100 percent"); assert(output:find("Operation complete",1,true),"completion detail must be visible"); assert(output:find("press any key to return",1,true),"completion must explain how to return"); assert(app.completed_operation,"completion must not expire automatically")
app.completed_operation=nil
cfg.no_color=true; cfg.unicode=false; local plain_app=fake_app(); local plain_renderer=Renderer.new(plain_app,cfg); output=capture(plain_renderer,plain_app); assert(not output:find("\27[38;",1,true),"NO_COLOR must not emit foreground colors"); assert(not output:find("╭",1,true),"ASCII fallback must not emit Unicode panel borders"); assert(not output:find("\27[0m",1,true),"NO_COLOR must not emit color resets")
print("Lavender visual geometry and renderer tests passed")
