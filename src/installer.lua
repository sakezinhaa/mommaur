local p=require("packages"); local h=require("history"); local u=require("util"); local M={}
M.review_max_output=300000
local function build_dir(name) return u.data_dir().."/mommaur/build/"..name end
local function archive_path(name) return build_dir(name)..".tar.gz" end
local function progress_paths(name) return build_dir(name)..".total" end
M.archive_path=archive_path; M.progress_paths=progress_paths

function M.dependencies(name)
 if not p.valid_name(name) then return nil,"invalid package name" end
 local out,err=u.run("cd "..u.quote(build_dir(name)).." && makepkg --printsrcinfo")
 if not out then return nil,err end
 local deps,seen={},{}
 for line in (out.."\n"):gmatch("(.-)\n") do
  local key,value=line:match("^([%a]+)%s*=%s*(.*)$")
  if key=="depends" or key=="makedepends" or key=="checkdepends" then
   for raw_token in value:gmatch("%S+") do
    local token=raw_token; token=token:gsub("^[\"']",""):gsub("[\"']$","")
    local dep=token:match("^([%w@._+%-]+)")
    if dep and not seen[dep] then seen[dep]=true; deps[#deps+1]=dep end
   end
  end
 end
 return deps
end

local function build_command(dir)
 local q=u.quote
 return table.concat({
  "work_dir=; test \"$(id -u)\" -ne 0 && test -f "..q(dir.."/PKGBUILD").." && test ! -L "..q(dir.."/PKGBUILD").." && cd "..q(dir).." && work_dir=$(mktemp -d -p \"${TMPDIR:-/tmp}\" \"mommaur-build.XXXXXXXX\") && [ -n \"$work_dir\" ] && [ \"$work_dir\" != \"/\" ] && [ -d \"$work_dir\" ] && [ ! -L \"$work_dir\" ] && trap 'rm -rf \"$work_dir\"' EXIT HUP INT TERM && cp "..q("/etc/makepkg.conf").." \"$work_dir/makepkg.conf\" && makepkg --config \"$work_dir/makepkg.conf\" --nodeps --noconfirm",
  "rc=$?;",
  "if [ -n \"$work_dir\" ]; then rm -rf \"$work_dir\"; fi;",
  "test \"$rc\" -eq 0"
 },"\n")
end

local function package_command(dir)
 local q=u.quote
 return table.concat({
  "work_dir=; test \"$(id -u)\" -ne 0 && test -f "..q(dir.."/PKGBUILD").." && test ! -L "..q(dir.."/PKGBUILD").." && cd "..q(dir).." && work_dir=$(mktemp -d -p \"${TMPDIR:-/tmp}\" \"mommaur-package.XXXXXXXX\") && [ -n \"$work_dir\" ] && [ \"$work_dir\" != \"/\" ] && [ -d \"$work_dir\" ] && [ ! -L \"$work_dir\" ] && trap 'rm -rf \"$work_dir\"' EXIT HUP INT TERM",
  "rc=$?; package_list=;",
  "if [ \"$rc\" -eq 0 ]; then package_list=$(makepkg --packagelist); rc=$?; fi;",
  "if [ \"$rc\" -eq 0 ]; then printf '%s\\n' \"$package_list\" > \"$work_dir/packages\"; rc=$?; fi;",
  "if [ \"$rc\" -eq 0 ]; then",
  " valid=1; set --;",
  " while IFS= read -r package_file; do",
  "  if [ -n \"$package_file\" ]; then",
  "   if [ ! -e \"$package_file\" ] && [ ! -L \"$package_file\" ]; then continue; fi",
  "   if [ ! -f \"$package_file\" ] || [ -L \"$package_file\" ]; then valid=0; break; fi",
  "   set -- \"$@\" \"$package_file\";",
  "  fi;",
  " done < \"$work_dir/packages\";",
  " if [ \"$valid\" -ne 1 ]; then printf '%s\\n' 'Refusing an unsafe package file in makepkg output.' >&2; rc=1;",
  " elif [ \"$#\" -eq 0 ]; then printf '%s\\n' 'makepkg completed without producing an installable package file.' >&2; rc=1;",
  " else mommaur_sudo /usr/bin/stdbuf -oL -eL pacman -U --needed --noconfirm -- \"$@\"; rc=$?; fi;",
  "fi;",
  "if [ -n \"$work_dir\" ]; then rm -rf \"$work_dir\"; fi;",
  "test \"$rc\" -eq 0"
 },"\n")
end
function M.command(action,name,deps,raw)
 if action=="clean-cache" then return "/usr/bin/stdbuf -oL -eL pacman -Sc --noconfirm" end
 if action=="remove-many" then
  local names={}; for n in tostring(name or ""):gmatch("[^,]+") do if not p.valid_name(n) then return nil,"invalid package name in removal selection" end; names[#names+1]=u.quote(n) end
  if #names==0 then return nil,"no packages selected" end
  return "/usr/bin/stdbuf -oL -eL pacman -Rns -- "..table.concat(names," ")
 end
 if not p.valid_name(name) then return nil,"invalid package name" end
 local dir=build_dir(name)
 if action=="build" then return build_command(dir) end
 if action=="install-deps" then
  if type(deps)~="table" then return nil,"dependency list required" end
  local args={}; for _,dep in ipairs(deps) do if not p.valid_name(dep) then return nil,"invalid dependency name" end; args[#args+1]=u.quote(dep) end
  if #args==0 then return "true" end
  return "/usr/bin/stdbuf -oL -eL pacman -S --needed --noconfirm -- "..table.concat(args," ")
 end
 if action=="install-package" then return package_command(dir) end
 if action=="prepare" then
  local archive,total=archive_path(name),progress_paths(name); local url="https://aur.archlinux.org/cgit/aur.git/snapshot/"..name..".tar.gz"
  return "test \"$(id -u)\" -ne 0 && mkdir -p "..u.quote(u.data_dir().."/mommaur/build").." && rm -rf "..u.quote(dir).." "..u.quote(archive).." && rm -f "..u.quote(total).." && : >"..u.quote(total).." && curl -fsSLI --connect-timeout 8 --max-time 20 --proto '=https' --tlsv1.2 "..u.quote(url).." | awk 'tolower($1)==\"content-length:\" {n=$2} END {gsub(/\\r/,\"\",n); if(n ~ /^[0-9]+$/) print n}' >>"..u.quote(total).." && ((curl -fLsS --connect-timeout 8 --max-time 120 --proto '=https' --tlsv1.2 "..u.quote(url).." -o "..u.quote(archive).." && test -s "..u.quote(archive).." && tar -tzf "..u.quote(archive).." >/dev/null 2>&1 && mkdir -p "..u.quote(dir).." && tar -xzf "..u.quote(archive).." --strip-components=1 -C "..u.quote(dir)..") || (rm -rf "..u.quote(dir).." "..u.quote(archive).." && git clone --depth 1 --progress "..u.quote("https://aur.archlinux.org/"..name..".git").." "..u.quote(dir)..")) && test -f "..u.quote(dir.."/PKGBUILD").." && test ! -L "..u.quote(dir.."/PKGBUILD").." && test \"$(wc -c < "..u.quote(dir.."/PKGBUILD")..")\" -le 262144 && printf '%s\\n' '--- Complete PKGBUILD (max 256 KiB) ---' && cat "..u.quote(dir.."/PKGBUILD")
 elseif action=="remove" then return "/usr/bin/stdbuf -oL -eL pacman -Rns --noconfirm -- "..u.quote(name) end
 return nil,"unsupported operation"
end
function M.finish(action,name,result)
 local ok=result~=nil and result.code==0; local stdout=result and result.stdout or ""; local stderr=result and result.stderr or ""
 if action~="prepare" and action~="build" and action~="install-deps" then h.add(action,name,ok and "success" or "failed",ok and stdout or ((stderr~="" and stderr or "operation failed").." "..tostring(result and result.code or "unknown"))) end
 if ok then return true,stdout end
 local message=stderr~="" and stderr or (stdout~="" and stdout or "operation failed"); return false,message
end
function M.build_dir(name) if not p.valid_name(name) then return nil end; return build_dir(name) end
return M
