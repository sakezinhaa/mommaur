local u=require("util"); local M={}
function M.installed() local s,e=u.run("pacman -Qq"); if not s then return nil,e end; local t={}; for _,n in ipairs(u.lines(s)) do if n~="" then t[#t+1]={Name=n,Version="",Description="installed package"} end end; return t end
function M.is_installed(name) local s=u.run("pacman -Q "..u.quote(name)); return s~=nil end
function M.valid_name(n) return type(n)=="string" and n~="." and n~=".." and n:match("^[%w@._+%-]+$")~=nil end
function M.install(name)
 if not M.valid_name(name) then return nil,"invalid package name" end
 local home=u.data_dir().."/mommaur/build"; u.mkdir(home)
 local dir=home.."/"..name; os.execute("rm -rf "..u.quote(dir))
 local clone,e=u.run("git clone --depth 1 "..u.quote("https://aur.archlinux.org/"..name..".git").." "..u.quote(dir)); if not clone then return nil,e end
 local pkg=u.read(dir.."/PKGBUILD"); if not pkg then return nil,"AUR package has no PKGBUILD" end
 io.write("\nPKGBUILD preview (first 35 lines):\n"); local lines=u.lines(pkg); for i=1,math.min(35,#lines) do io.write(lines[i]:sub(1,240).."\n") end
 io.write("\nSources will build as your current user. makepkg may request sudo only for pacman installation. Type the package name to confirm: "); local answer=io.read("*l"); if answer~=name then return nil,"cancelled" end
 local out,err=u.run("cd "..u.quote(dir).." && makepkg -si --needed"); if not out then return nil,err end; return true,out
end
function M.remove(name)
 if not M.valid_name(name) then return nil,"invalid package name" end
 local out,err=u.run("sudo pacman -Rns "..u.quote(name)); if not out then return nil,err end; return true,out
end
function M.cache()
 local s=u.run("du -sh /var/cache/pacman/pkg 2>/dev/null; find /var/cache/pacman/pkg -maxdepth 1 -type f -name '*.pkg.tar.*' 2>/dev/null | sort"); return s or "Cache unavailable (pacman required)"
end
function M.clean_cache()
 io.write("This runs 'sudo pacman -Sc' (keeps installed package versions). Type CLEAN to continue: "); if io.read("*l")~="CLEAN" then return nil,"cancelled" end; return u.run("sudo pacman -Sc")
end
return M
