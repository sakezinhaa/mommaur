local p=require("packages"); local h=require("history"); local u=require("util"); local M={}
local function build_dir(name) return u.data_dir().."/mommaur/build/"..name end
local function archive_path(name) return build_dir(name)..".tar.gz" end
local function progress_paths(name) return build_dir(name)..".total" end
M.archive_path=archive_path; M.progress_paths=progress_paths
function M.command(action,name)
 if action=="clean-cache" then return "sudo -n pacman -Sc --noconfirm" end
 if action=="remove-many" then
  local names={}; for n in tostring(name or ""):gmatch("[^,]+") do if not p.valid_name(n) then return nil,"invalid package name in removal selection" end; names[#names+1]=u.quote(n) end
  if #names==0 then return nil,"no packages selected" end
  return "sudo -n pacman -Rns -- "..table.concat(names," ")
 end
 if not p.valid_name(name) then return nil,"invalid package name" end
 local dir=build_dir(name)
 if action=="prepare" then
  local archive,total=archive_path(name),progress_paths(name); local url="https://aur.archlinux.org/cgit/aur.git/snapshot/"..name..".tar.gz"
  return "test \"$(id -u)\" -ne 0 && mkdir -p "..u.quote(u.data_dir().."/mommaur/build").." && rm -rf "..u.quote(dir).." "..u.quote(archive).." && : >"..u.quote(total).." && curl -fsSLI --connect-timeout 8 --max-time 20 --proto '=https' --tlsv1.2 "..u.quote(url).." | awk 'tolower($1)==\"content-length:\" {n=$2} END {gsub(/\\r/,\"\",n); if(n ~ /^[0-9]+$/) print n}' >"..u.quote(total).." && ((curl -fLsS --connect-timeout 8 --max-time 120 --proto '=https' --tlsv1.2 "..u.quote(url).." -o "..u.quote(archive).." && test -s "..u.quote(archive).." && tar -tzf "..u.quote(archive).." >/dev/null 2>&1 && mkdir -p "..u.quote(dir).." && tar -xzf "..u.quote(archive).." --strip-components=1 -C "..u.quote(dir)..") || (rm -rf "..u.quote(dir).." "..u.quote(archive).." && git clone --depth 1 "..u.quote("https://aur.archlinux.org/"..name..".git").." "..u.quote(dir)..")) && test -f "..u.quote(dir.."/PKGBUILD").." && test ! -L "..u.quote(dir.."/PKGBUILD").." && test \"$(wc -c < "..u.quote(dir.."/PKGBUILD")..")\" -le 262144 && printf '%s\\n' '--- Complete PKGBUILD (max 256 KiB) ---' && cat "..u.quote(dir.."/PKGBUILD")
 elseif action=="install" then
  return "test \"$(id -u)\" -ne 0 && test -f "..u.quote(dir.."/PKGBUILD").." && test ! -L "..u.quote(dir.."/PKGBUILD").." && cd "..u.quote(dir).." && makepkg -s --noconfirm && package_list=$(makepkg --packagelist) && test -n \"$package_list\" && printf '%s\\n' \"$package_list\" | xargs -r -d '\\n' sudo -n pacman -U --needed --noconfirm --"
 elseif action=="remove" then return "sudo -n pacman -Rns --noconfirm -- "..u.quote(name) end
 return nil,"unsupported operation"
end
function M.finish(action,name,result)
 local ok=result and result.code==0
 if action~="prepare" then h.add(action,name,ok and "success" or "failed",ok and (result.stdout or "") or ((result.stderr or "").." "..tostring(result.code))) end
 return ok,ok and result.stdout or (result.stderr or result.stdout or "operation failed")
end
function M.build_dir(name) if not p.valid_name(name) then return nil end; return build_dir(name) end
return M
