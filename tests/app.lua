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
local old_run,old_finish,old_terminal=installer.run_privileged,installer.finish,app.terminal
local routed,leaves,enters
installer.run_privileged=function(action,name) routed=action..":"..name; return {code=0,stdout="ok",stderr=""} end
installer.finish=function() return true,"ok" end
app.terminal={leave=function() leaves=(leaves or 0)+1 end,enter=function() enters=(enters or 0)+1; return true end}
app.confirm={action="install",name="demo"}; app.review=nil; app.install_queue=nil; app.tab=2
assert(app:action("y")); assert(routed=="install:demo" and leaves==1 and enters==1,"privileged actions must use the foreground TTY path")
installer.run_privileged,installer.finish,app.terminal=old_run,old_finish,old_terminal
app.confirm=nil; app.completed_operation=nil
local unsupported=installer.run_privileged("prepare","safe-name"); assert(unsupported.code~=0 and unsupported.stderr:find("unsupported",1,true))
assert(installer.command("prepare","safe-name")); assert(not installer.command("prepare","x;id"))
local download=assert(installer.command("prepare","safe-name")); assert(download:find("snapshot/safe%-name.tar.gz") and download:find("content%-length") and download:find("tar %-xzf")); assert(os.execute("sh -n -c "..require("util").quote(download)))
assert(installer.archive_path("safe-name"):match("safe%-name%.tar%.gz$")); assert(installer.progress_paths("safe-name"):match("safe%-name%.total$"))
local util=require("util"); local archive=os.tmpname(); local total=archive..".total"; assert(util.write(archive,string.rep("x",42891))); assert(util.write(total,"100000\n")); app.activejob={id=-999,action="prepare",name="fixture",archive_path=archive,total_path=total,progress_checked=0}; app:poll(); assert(math.abs(app.activejob.progress-42.891)<1e-9,"operation progress must come from the received file byte count"); assert(app.activejob.progress_bytes==42891 and app.activejob.progress_total==100000,"renderer must receive real byte counts"); os.remove(archive); os.remove(total); app.activejob=nil
local build=assert(installer.command("install","safe-name")); assert(build:find("makepkg",1,true) and build:find("sudo -n pacman -U",1,true) and build:find('id -u',1,true)); assert(os.execute("sh -n -c "..require("util").quote(build)))
local remove=assert(installer.command("remove-many","one,two")); assert(remove:find("pacman -Rns",1,true) and remove:find("'one'",1,true))
assert(not installer.command("remove-many","one;rm"))
assert(build:find("PACMAN_AUTH=(sudo -n)",1,true),"makepkg must use noninteractive sudo without invalidating credentials")
assert(installer.review_max_output>262144,"PKGBUILD review output must fit the allowed maximum")
local finished,message=installer.finish("prepare","safe-name",nil); assert(finished==false and message=="operation failed","missing job results must fail cleanly")
print("Application and installer flow tests passed")
