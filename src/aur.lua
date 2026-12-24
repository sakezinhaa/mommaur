local util=require("util"); local M={}
local json=require("json"); local json_decode=json.decode
local package_rules=require("packages")
M.decode=json_decode
function M.search(query,by)
 if not query or query=="" then return {} end
 local url="https://aur.archlinux.org/rpc/v5/"..(by or "search").."/"..query:gsub("([^%w%-_%.~])",function(c)return string.format("%%%02X",c:byte())end)
 local data,err=util.run("curl -fsSL --connect-timeout 8 --max-time 20 "..util.quote(url)); if not data then return nil,err end
 local obj,e=json_decode(data); if not obj then return nil,e end
 if obj.type=="error" then return nil,obj.error or "AUR API error" end
 return obj.results or {}
end
M.index_max_output=16*1024*1024
-- The RPC search endpoint rejects empty queries. The official compressed name
-- index is the complete, bounded alternative for the unfiltered Home tab.
function M.index_command(url)
 if type(url)~="string" or url=="" then return nil,"AUR package index URL is required" end
 return "if tmp=$(mktemp -p \"${TMPDIR:-/tmp}\" \"mommaur-aur.XXXXXXXX\"); then trap 'rm -f \"$tmp\"' EXIT HUP INT TERM; curl -fsSL --connect-timeout 8 --max-time 60 --proto '=https' --tlsv1.2 "..util.quote(url).." -o \"$tmp\" && gzip -dc \"$tmp\"; rc=$?; rm -f \"$tmp\"; test \"$rc\" -eq 0; else false; fi"
end
function M.parse_index(data)
 if type(data)~="string" or data=="" then return nil,"AUR package index is empty" end
 if data:find("[earlier output trimmed]",1,true) then return nil,"AUR package index exceeded the safe output limit" end
 local rows={}; local seen={}
 for line in (data.."\n"):gmatch("(.-)\n") do
  local name=util.trim(line); if name~="" then
   if not package_rules.valid_name(name) then return nil,"invalid package name in AUR index: "..name:sub(1,80) end
   if not seen[name] then seen[name]=true; rows[#rows+1]={Name=name,Description="AUR package",index_only=true} end
  end
 end
 if #rows==0 then return nil,"AUR package index contains no packages" end
 table.sort(rows,function(a,b)
  local an=(a.Name or ""):lower(); local bn=(b.Name or ""):lower()
  if an==bn then return (a.Name or "")<(b.Name or "") end
  return an<bn
 end)
 return rows
end
function M.filter(list,kind)
 local terms=kind=="Anime" and {"anime","manga","ani-cli","goanime","animdl","nyaa","crunchyroll"} or {"stream","mpv","yt-dlp","youtube","twitch","player","video","media","vlc"}
 local out={}; for _,p in ipairs(list or {}) do local hay=(tostring(p.Name or "").." "..tostring(p.Description or "")):lower(); for _,term in ipairs(terms) do if hay:find(term,1,true) then out[#out+1]=p; break end end end; return out
end
return M
