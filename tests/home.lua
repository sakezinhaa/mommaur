package.path="./src/?.lua;"..package.path
local App=require("app"); local aur=require("aur"); local config=require("config"); local util=require("util")
local rows,err=aur.parse_index("zeta\nalpha\nbeta\nalpha\n"); assert(rows,err)
assert(#rows==3 and rows[1].Name=="alpha" and rows[2].Name=="beta" and rows[3].Name=="zeta","Home index must be unique and alphabetical"); assert(rows[1].index_only,"name-index rows must not invent metadata")
assert(not aur.parse_index(""),"empty index must be rejected")
assert(not aur.parse_index("not a package\n"),"invalid package names must be rejected")
assert(not aur.parse_index("[earlier output trimmed]\nalpha\n"),"truncated index must be rejected")
local command=assert(aur.index_command(config.aur_packages)); assert(command:find("gzip -dc",1,true)); assert(os.execute("sh -n -c "..util.quote(command)),"index command must be POSIX-shell syntax")

local app=App.new(); local starts=0; local started_command,started_options
app.jobs={
 start=function(_,cmd,opts) starts=starts+1; started_command=cmd; started_options=opts; return 77 end,
 poll=function(_,id) assert(id==77); return {running=false,code=0,stdout="zeta\nalpha\nbeta\nalpha\n",stderr=""} end,
 cleanup=function() return true end,
 cancel=function() return true end,
}
app.tab=1; app:loadtab(); assert(app.viewjob and app.viewjob.kind=="home_aur","Home must load the AUR index in background")
assert(started_command==command and started_options.max_output==aur.index_max_output,"Home must use the bounded index command")
app:poll(); assert(#app.rows==3 and app.rows[1].Name=="alpha" and app.rows[3].Name=="zeta","Home poll must render sorted AUR rows")
assert(app.aur_index==app.rows and app.notice=="AUR packages: 3","Home must cache the complete index")
app.tab=2; app:loadtab(); app.tab=1; app:loadtab(); assert(starts==1 and #app.rows==3,"fresh Home cache must avoid another download")
app.idx=1; assert(app:action("ENTER")); assert(app.confirm and app.confirm.action=="prepare" and app.confirm.name=="alpha","Home AUR rows must be installable"); app.confirm=nil; app.install_queue=nil
app:search(""); assert(#app.rows==3 and starts==1,"empty Home search must restore the unfiltered index")

local filtered=App.new(); local filtered_starts=0
filtered.jobs={
 start=function(_,cmd,opts) filtered_starts=filtered_starts+1; assert(opts.max_output==aur.index_max_output); return 88 end,
 poll=function(_,id) assert(id==88); return {running=false,code=0,stdout="zeta\nani-cli\nmpv\nalpha\n",stderr=""} end,
 cleanup=function() return true end,
 cancel=function() return true end,
}
filtered.tab=3; filtered:loadtab(); assert(filtered.viewjob and filtered.viewjob.filter=="Anime","Anime must load the bounded AUR index with a filter")
filtered:poll(); assert(#filtered.rows==1 and filtered.rows[1].Name=="ani-cli","Anime must show matching AUR packages"); assert(#filtered.aur_index==4,"filtered tabs must cache the complete index")
filtered.tab=4; filtered:loadtab(); assert(#filtered.rows==1 and filtered.rows[1].Name=="mpv" and filtered_starts==1,"Streaming must reuse the cached index"); assert(filtered.notice=="Streaming packages: 1")
filtered:search(""); assert(#filtered.rows==1 and filtered.rows[1].Name=="mpv" and filtered_starts==1,"empty Streaming search must restore its filtered catalog")
filtered.tab=3; filtered:loadtab(); filtered:search(""); assert(#filtered.rows==1 and filtered.rows[1].Name=="ani-cli" and filtered_starts==1,"empty Anime search must restore its filtered catalog")
print("Home AUR index and Anime/Streaming filter tests passed")
