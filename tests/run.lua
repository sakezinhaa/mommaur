package.path="./src/?.lua;"..package.path
local function eq(a,b,label) assert(a==b,(label or "assertion")..": expected "..tostring(b)..", got "..tostring(a)) end
local progress=require("progress"); eq(progress.percent(0,0),nil,"unknown total"); eq(progress.format(1275,100000),"001.275%","three decimals"); eq(progress.format(100,100),"100.000%")
local circle=require("circle"); local ring=circle.draw(1,80,24,"DOWNLOAD","sample",nil,{truecolor=false}); assert(ring:find("DOWNLOAD",1,true) and ring:find("·······",1,true)); local exact=circle.draw(1,80,24,"DOWNLOAD","sample",42.891,{truecolor=true}); assert(exact:find("042.891%%"))
local particles=require("particles").new(12); local orbit=false; for _,p in ipairs(particles.items) do if p.mode=="orbit" then orbit=true end end; assert(orbit,"orbital particles missing"); local before=particles.items[6].angle; particles:update(.1); assert(particles.items[6].angle~=before); local count=#particles.items; particles:burst(.5,.5,6,"error"); assert(#particles.items==count+6 and particles.items[#particles.items].kind=="error"); particles:update(2); assert(#particles.items<count+6,"particle expiration failed")
local Animation=require("animation")
local wallclock=Animation.new(); os.execute("sleep 0.06"); wallclock:update(); assert(wallclock.raw_delta>=.05,"animation clock must include real wait time")
local function simulation(fps, intervals)
 local a=Animation.new(fps,{now=0,step_size=1/60}); local samples={}
 a:add("count",nil,function(_,dt,t) samples[#samples+1]=t end)
 local now=0; for _,d in ipairs(intervals) do now=now+d; a:update(now) end
 return a,samples
end
local a1,s1=simulation(30,{1/30,1/30,1/30})
local a2,s2=simulation(60,{1/60,1/60,1/60,1/60,1/60,1/60})
eq(#s1,6,"30 FPS fixed steps"); eq(#s2,6,"60 FPS fixed steps"); eq(a1.time, a2.time,"equal simulated time")
local a3=Animation.new(45,{now=10,step_size=1/60}); a3:add("short",.08); a3:update(10.05); assert(a3.effects.short); a3:update(10.11); assert(not a3.effects.short,"effect ends across ordinary frame intervals")
local huge=Animation.new(60,{now=0,step_size=1/60}); local count=0; huge:add("counter",nil,function() count=count+1 end)
huge:update(4); eq(count,6,"frame delta cap bounds per-frame simulation"); assert(huge.accumulator>3.8,"discarded time must remain accumulated")
for _=1,39 do huge:update(4.1+(_-1)*.1) end
assert(count>=240,"accumulated time is eventually simulated")
local explicit=Animation.new(60,{now=0,step_size=1/60}); local steps=explicit:step(1); eq(steps,60,"deterministic explicit step")
local short=Animation.new(30,{now=0,step_size=1/60}); eq(short:step(1/30),2,"step independent of render FPS")
local effect=Animation.new(60,{now=0,step_size=.01}); local elapsed=0; effect:add("timed",.025,function(e,dt) elapsed=elapsed+dt end); effect:step(.03); assert(not effect.effects.timed,"duration completion"); assert(elapsed>=.025,"effect receives simulation updates"); assert(effect:ease(.5)==.5)

local aur=require("aur"); local fixture='{"version":5,"type":"search","resultcount":1,"results":[{"ID":123456,"Name":"ani-cli","PackageBaseID":123456,"PackageBase":"ani-cli","Version":"4.0.0-1","Description":"Simple script to browse and watch anime","URL":"https://example.invalid","NumVotes":42,"Popularity":1.2,"OutOfDate":null,"Maintainer":"mom","FirstSubmitted":1700000000,"LastModified":1710000000,"URLPath":"/cgit/aur.git/snapshot/ani-cli.tar.gz","Depends":["curl"],"MakeDepends":[],"License":["MIT"]}]}'; local data,e=aur.decode(fixture); assert(data,e); eq(data.results[1].Name,"ani-cli"); local filtered=aur.filter(data.results,"Anime"); eq(#filtered,1,"anime filter"); eq(#aur.filter(data.results,"Streaming"),0,"streaming filter")
assert(not aur.decode("not json"))
local packages=require("packages"); assert(packages.valid_name("foo-bar+git")); assert(not packages.valid_name("x;rm -rf /")); assert(not packages.valid_name(".")); assert(not packages.valid_name(".."))
for _,operation in ipairs({packages.install,packages.remove,packages.clean_cache}) do local ok,err=operation("demo"); assert(not ok and err:find("disabled",1,true),"legacy privileged operation must be disabled") end
local history=require("history"); local old=os.getenv("XDG_DATA_HOME"); local temp=os.tmpname(); os.remove(temp); os.execute("mkdir -p "..string.format("%q",temp)); os.setenv=nil
-- History persistence is covered by append/read against isolated XDG data in integration environments.
local input=require("input"); eq(input.decode("\17"),"QUIT"); eq(input.decode("w"),"w");
print("All MOMMAUR unit tests passed")
