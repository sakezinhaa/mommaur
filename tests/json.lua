package.path="./src/?.lua;"..package.path
local json=require("json")
local function eq(a,b,m) assert(a==b,(m or "value")..": expected "..tostring(b)..", got "..tostring(a)) end
for input,expected in pairs({["0"]=0,["-1"]=-1,["123.456"]=123.456,["1e10"]=1e10,["1.5e-3"]=1.5e-3,["-2.5E+4"]=-2.5e4}) do eq(json.decode(input),expected,input) end
local o,e=json.decode('{"s":"line\\n\\u03bb \\ud83d\\ude80","a":[1,{"ok":true,"none":null}],"f":false}')
assert(o,e); eq(o.s,"line\nλ 🚀","escaped Unicode"); eq(o.a[1],1); eq(o.a[2].ok,true); eq(o.a[2].none,json.null); eq(o.f,false)
for _,bad in ipairs({"01","-","1.","1e","1e+","--1","[1,]",'{"a":}',"true false",'"truncated'}) do assert(json.decode(bad)==nil,"accepted invalid JSON: "..bad) end
local aur=require("aur")
local fixture='{"version":5,"type":"search","resultcount":1,"results":[{"ID":123456,"Name":"ani-cli","PackageBaseID":123456,"PackageBase":"ani-cli","Version":"4.0.0-1","Description":"Simple script to browse and watch anime","URL":"https://example.invalid","NumVotes":42,"Popularity":1.2,"OutOfDate":null,"Maintainer":"mom","FirstSubmitted":1700000000,"LastModified":1710000000,"URLPath":"/cgit/aur.git/snapshot/ani-cli.tar.gz","Depends":["curl"],"MakeDepends":[],"License":["MIT"]}]}'
local response,err=aur.decode(fixture); assert(response,err); eq(response.version,5); eq(response.results[1].Name,"ani-cli"); eq(response.results[1].OutOfDate,json.null)
local null_description=aur.decode('{"results":[{"Name":"anime","Description":null}]}'); assert(null_description); eq(#aur.filter(null_description.results,"Anime"),1,"null descriptions must not break filters"); eq(tostring(json.null),"","null must render as absent text")
local truncated=aur.decode(fixture:sub(1,-3)); assert(truncated==nil,"truncated API JSON was accepted")
print("JSON/AUR integration tests passed")
