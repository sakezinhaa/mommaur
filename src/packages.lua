local u=require("util"); local M={}
function M.installed() local s,e=u.run("pacman -Qq"); if not s then return nil,e end; local t={}; for _,n in ipairs(u.lines(s)) do if n~="" then t[#t+1]={Name=n,Version="",Description="installed package"} end end; return t end
function M.is_installed(name) if not M.valid_name(name) then return false end; local s=u.run("pacman -Q -- "..u.quote(name)); return s~=nil end
function M.valid_name(n) return type(n)=="string" and n~="." and n~=".." and n:match("^[%w@._+%-]+$")~=nil end
function M.install(name)
 if not M.valid_name(name) then return nil,"invalid package name" end
 return nil,"legacy direct install disabled; use the TUI reviewed build and separate privileged pacman flow"
end
function M.remove(name)
 if not M.valid_name(name) then return nil,"invalid package name" end
 return nil,"legacy direct removal disabled; use the TUI hidden-sudo removal flow"
end
function M.cache()
 local s=u.run("du -sh /var/cache/pacman/pkg 2>/dev/null; find /var/cache/pacman/pkg -maxdepth 1 -type f -name '*.pkg.tar.*' 2>/dev/null | sort"); return s or "Cache unavailable (pacman required)"
end
function M.clean_cache()
 return nil,"legacy direct cache cleaning disabled; use the TUI confirmed hidden-sudo flow"
end
return M
