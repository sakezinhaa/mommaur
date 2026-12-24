package.path="./src/?.lua;"..package.path
local input=require("input")
local tr=require("i18n")
assert(tr("pt-BR","error")=="Oops... something went wrong. Let's fix it.","the product fallback must be English")
assert(tr("en","search"):find("Meu bem",1,true),"search must use the requested nickname")
assert(tr("en","found"):find("Good boy",1,true),"search results must use the requested nickname")
assert(tr("en","idle"):find("Baby",1,true),"idle message must use the requested nickname")
for _,old in ipairs({"fufu","danadinho","lindinho","calminha","sweetheart","aww"}) do
 for _,key in ipairs({"search","found","idle","done","error","download"}) do
  assert(not tr("en",key):lower():find(old,1,true),"old nickname remained in "..key..": "..old)
 end
end
if not os.getenv("MOMMAUR_LANG") then assert(require("config").language=="en","English must be the default language") end
local modified=assert(input.modified("[97;6u")); assert(modified.key=="a" and modified.ctrl and modified.shift and not modified.alt)
local tab=assert(input.modified("[9;8u")); assert(tab.key=="TAB" and tab.ctrl and tab.shift and tab.alt)
local app=require("app").new()
local real_start=app.jobs.start; app.jobs.start=function() return nil,"disabled in unit test" end
local search_app=require("app").new(); search_app.tab=2; search_app.searchjob=42; local cancelled_search
search_app.jobs.cancel=function(_,id) cancelled_search=id; return true end; search_app:search(""); assert(cancelled_search==42 and search_app.searchjob==nil and search_app.orphans[1]==42,"overlapping searches must cancel and track the previous job")
app.tab=5; app.rows={{Name="demo"}}; app.idx=1; app.selected.demo=true
assert(app:action("MODIFIED",tab)); assert(app.confirm and app.confirm.action=="remove-many" and app.confirm.name=="demo")
app.confirm=nil; app.selected.demo=nil; app.tab=2
app.loaded_tab=app.tab
local first_tab=app.tab; assert(app:action("d")); assert(app.tab~=first_tab and app.transition_kind=="tab")
app.tab=2; app.rows={{Name="demo"}}; app.idx=1
app.searchmode=true; app.query="aλ"; assert(app:action("BACKSPACE")); assert(app.query=="a","UTF-8 search backspace must remove one character"); app:action("ESC")
app.rows={{Name="demo"}}; app.idx=1
assert(app:action("ENTER")); assert(app.confirm.action=="prepare" and app.confirm.name=="demo")
assert(app:action("n")); assert(app.confirm==nil)
local select_key=assert(input.modified("[32;6u")); assert(app:action("MODIFIED",select_key)); assert(app.selected.demo)
local install_key=assert(input.modified("[13;8u")); assert(app:action("MODIFIED",install_key)); assert(app.install_queue and app.confirm.name=="demo")
local installer=require("installer")
local old_dependencies,old_start_build=installer.dependencies,app.start_build
installer.dependencies=function() return {"foo"} end
app:begin_install({name="demo"}); assert(app.sudo_prompt and app.sudo_prompt.action=="install-deps","install must prompt inside the TUI")
app.sudo_prompt.password="secret"; app:action("BACKSPACE"); assert(app.sudo_prompt.password=="secre","password backspace must edit only the hidden prompt")
app:action("ESC"); assert(not app.sudo_prompt and not app.notice:find("secret",1,true),"cancelling must clear the hidden password")
installer.dependencies=function() return {} end; local built
app.start_build=function(_,name) built=name end
app:begin_install({name="demo"}); assert(built=="demo","packages without dependencies must go directly to build")
installer.dependencies,app.start_build=old_dependencies,old_start_build
app.sudo_prompt=nil; app.install_phase=nil; app.completed_operation=nil; app.confirm=nil; app.install_queue=nil; app.activejob=nil
app.confirm={action="prepare",name="demo"}; app.completed_operation={state="COMPLETE",name="demo"}; assert(app:action("y")); assert(app.confirm and not app.completed_operation,"the dismissal key must only close the completion view"); app.confirm=nil
local raw_remove=assert(installer.command("remove","demo",nil,true)); assert(not raw_remove:find("sudo",1,true),"privileged job commands must be raw pacman commands")
assert(installer.command("prepare","safe-name")); assert(not installer.command("prepare","x;id"))
local download=assert(installer.command("prepare","safe-name")); assert(download:find("snapshot/safe%-name.tar.gz") and download:find("content%-length") and download:find("tar %-xzf")); assert(os.execute("sh -n -c "..require("util").quote(download)))
assert(download:find("git clone --depth 1 --progress",1,true),"the git fallback must emit real object progress")
assert(installer.archive_path("safe-name"):match("safe%-name%.tar%.gz$")); assert(installer.progress_paths("safe-name"):match("safe%-name%.total$"))
local util=require("util"); local archive=os.tmpname(); local total=archive..".total"; assert(util.write(archive,string.rep("x",42891))); assert(util.write(total,"100000\n")); app.activejob={id=-999,action="prepare",name="fixture",archive_path=archive,total_path=total,progress_checked=0}; app:poll(); assert(math.abs(app.activejob.progress-42.891)<1e-9,"operation progress must come from the received file byte count"); assert(app.activejob.progress_bytes==42891 and app.activejob.progress_total==100000,"renderer must receive real byte counts"); os.remove(archive); os.remove(total); app.activejob=nil
local replies={
 {running=true,stdout="loading packages...\n(1/2) installing one...\n",stderr=""},
 {running=true,stdout="loading packages...\n(1/2) installing one...\n(2/2) installing two...\n",stderr=""},
 {running=true,stdout="loading packages...\n(1/2) installing one...\n(2/2) installing two...\n:: Running post-transaction hooks...\n",stderr=""},
}
app.jobs.start=real_start; app.viewjob=nil; app.searchjob=nil; app.orphans={}; assert(app.jobs:active_count()==0,"test jobs must be isolated before mocked polling")
local real_poll=app.jobs.poll; app.jobs.poll=function() return table.remove(replies,1) end
app.activejob={id=1,action="install",name="demo"}
app:poll(); assert(app.activejob.progress_current==0 and app.activejob.progress_total==2,"the first running package must not be counted complete")
app:poll(); assert(app.activejob.progress_current==1 and app.activejob.progress_total==2,"the second pacman event must advance the visible percentage")
app:poll(); assert(app.activejob.progress_current==2 and not app.activejob.progress_active,"post-transaction hooks must complete the real transaction")
app.jobs.poll=real_poll; app.activejob=nil
local git_results={
 {running=true,stdout="",stderr="Receiving objects:  20% (1/5)\r"},
 {running=true,stdout="",stderr="Receiving objects:  20% (1/5)\rReceiving objects:  60% (3/5)\r"},
}
local git_poll=app.jobs.poll; app.jobs.poll=function() return table.remove(git_results,1) end
app.activejob={id=3,action="prepare",name="demo",total_path="/nonexistent",archive_path="/nonexistent"}
app:poll(); assert(app.activejob.progress_kind=="git_objects" and app.activejob.progress_current==1 and app.activejob.progress_total==5,"Git fallback must expose real object progress")
app:poll(); assert(app.activejob.progress_current==3 and app.activejob.progress_total==5 and app.activejob.git_progress,"Git progress must not be overwritten by the empty snapshot stat")
app.jobs.poll=git_poll; app.activejob=nil
local prepare_poll,prepare_cleanup=app.jobs.poll,app.jobs.cleanup
app.jobs.poll=function() return {running=false,code=0,stdout="pkgname=demo",stderr=""} end; app.jobs.cleanup=function() return true end
app.activejob={id=2,action="prepare",name="demo",progress_total=100,progress_current=100}; app:poll()
assert(app.completed_operation and app.completed_operation.state=="COMPLETE" and app.completed_operation.current==app.completed_operation.total,"a real download must remain at full progress")
assert(app.review and app.confirm and app.confirm.action=="install","the PKGBUILD review must remain queued after the download")
assert(app:action("x")); assert(not app.completed_operation and app.confirm,"dismissing download completion must preserve the review confirmation")
app.jobs.poll,app.jobs.cleanup=prepare_poll,prepare_cleanup; app.activejob=nil; app.completed_operation=nil; app.review=nil; app.confirm=nil
local build=assert(installer.command("build","safe-name",nil,true)); assert(build:find("makepkg",1,true) and build:find("--nodeps",1,true) and not build:find("sudo",1,true)); assert(os.execute("sh -n -c "..require("util").quote(build)))
local package=assert(installer.command("install-package","safe-name",nil,true)); assert((package:find("mommaur_sudo /usr/bin/stdbuf -oL -eL pacman -U",1,true) or package:find("mommaur_sudo pacman -U",1,true)) and not package:find("sudo -n",1,true) and not package:find("sudo makepkg",1,true)); assert(os.execute("sh -n -c "..require("util").quote(package)))
local remove=assert(installer.command("remove-many","one,two")); assert(remove:find("pacman -Rns",1,true) and remove:find("'one'",1,true))
assert(not installer.command("remove-many","one;rm"))
assert(not installer.command("install","safe-name"),"the unsafe composite install command must not remain available")
assert(installer.review_max_output>262144,"PKGBUILD review output must fit the allowed maximum")
local finished,message=installer.finish("prepare","safe-name",nil); assert(finished==false and message=="operation failed","missing job results must fail cleanly")
print("Application and installer flow tests passed")
