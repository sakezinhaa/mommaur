local util=require("util"); local M={}
local json_decode=require("json").decode
M.decode=json_decode
function M.search(query,by)
 if not query or query=="" then return {} end
 local url="https://aur.archlinux.org/rpc/v5/"..(by or "search").."/"..query:gsub("([^%w%-_%.~])",function(c)return string.format("%%%02X",c:byte())end)
 local data,err=util.run("curl -fsSL --connect-timeout 8 --max-time 20 "..util.quote(url)); if not data then return nil,err end
 local obj,e=json_decode(data); if not obj then return nil,e end
 if obj.type=="error" then return nil,obj.error or "AUR API error" end
 return obj.results or {}
end
function M.filter(list,kind)
 local terms=kind=="Anime" and {"anime","manga","ani-cli","goanime","animdl","nyaa","crunchyroll"} or {"stream","mpv","yt-dlp","youtube","twitch","player","video","media","vlc"}
 local out={}; for _,p in ipairs(list or {}) do local hay=((p.Name or "").." "..(p.Description or "")):lower(); for _,term in ipairs(terms) do if hay:find(term,1,true) then out[#out+1]=p; break end end end; return out
end
return M
