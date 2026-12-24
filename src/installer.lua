local p=require("packages"); local h=require("history"); local u=require("util"); local M={}
M.review_max_output=300000
local stdbuf_prefix
local function pacman_prefix()
 if stdbuf_prefix==nil then
  local out=u.run("/usr/bin/stdbuf --version 2>/dev/null")
  stdbuf_prefix=out and not out:lower():find("uutils",1,true) and "/usr/bin/stdbuf -oL -eL " or ""
 end
 return stdbuf_prefix
end
local function build_dir(name) return u.data_dir().."/mommaur/build/"..name end
local function archive_path(name) return build_dir(name)..".tar.gz" end
local function progress_paths(name) return build_dir(name)..".total" end
M.archive_path=archive_path; M.progress_paths=progress_paths

local function dependency_spec(token)
 if type(token)~="string" then return nil end
 token=u.trim(token); token=token:gsub("^[\"']",""); token=token:gsub("[\"']$","")
 if p.valid_name(token) then return token end
 local name,op,version=token:match("^([%w@._+%-]+)%s*([<>=]+)%s*([%w@._+:%-]+)$")
 if not name or (op~=">" and op~=">=" and op~="<" and op~="<=" and op~="=") then return nil end
 return name..op..version
end
function M.dependencies(name,with_constraints)
 if not p.valid_name(name) then return nil,"invalid package name" end
 local out,err=u.run("cd "..u.quote(build_dir(name)).." && makepkg --printsrcinfo")
 if not out then return nil,err end
 local deps,seen,constraints={},{},{}
 for line in (out.."\n"):gmatch("(.-)\n") do
  local key,value=line:match("^([%a]+)%s*=%s*(.*)$")
  if key=="depends" or key=="makedepends" or key=="checkdepends" then
   for raw_token in value:gmatch("%S+") do
    local spec=dependency_spec(raw_token); if not spec then return nil,"invalid dependency metadata: "..tostring(raw_token) end
    local dep=spec:match("^([%w@._+%-]+)"); if not dep then return nil,"invalid dependency name: "..tostring(spec) end
    if constraints[dep] and constraints[dep]~=spec then return nil,"conflicting dependency constraints for "..dep end
    constraints[dep]=spec
    if not seen[dep] then seen[dep]=true; deps[#deps+1]=with_constraints and spec or dep end
   end
  end
 end
 return deps
end

local function build_command(dir)
 local q=u.quote; local receipt=dir.."/.mommaur-packages"
 return table.concat({
  "work_dir=; receipt="..q(receipt)..";",
  "test \"$(id -u)\" -ne 0 && test -f "..q(dir.."/PKGBUILD").." && test ! -L "..q(dir.."/PKGBUILD").." && cd "..q(dir).." &&",
  " test -z \"$(find "..q(dir).." -maxdepth 1 -name '*.pkg.tar.*' -print -quit)\" &&",
  " work_dir=$(mktemp -d -p \"${TMPDIR:-/tmp}\" \"mommaur-build.XXXXXXXX\") && [ -n \"$work_dir\" ] && [ \"$work_dir\" != \"/\" ] && [ -d \"$work_dir\" ] && [ ! -L \"$work_dir\" ] && trap 'rm -rf \"$work_dir\"' EXIT HUP INT TERM &&",
  " rm -f -- \"$receipt\" && cp "..q("/etc/makepkg.conf").." \"$work_dir/makepkg.conf\" && makepkg --config \"$work_dir/makepkg.conf\" --nodeps --noconfirm &&",
  " package_list=$(makepkg --packagelist) && (umask 077; set -C; printf '%s\\n' \"$package_list\" > \"$receipt\")",
  "rc=$?;",
  "if [ -n \"$work_dir\" ]; then rm -rf \"$work_dir\"; fi;",
  "test \"$rc\" -eq 0"
 },"\n")
end

local function package_command(dir)
 local q=u.quote; local receipt=dir.."/.mommaur-packages"
 return table.concat({
  "work_dir=; dir="..q(dir).."; receipt="..q(receipt)..";",
  "test \"$(id -u)\" -ne 0 && test -f "..q(dir.."/PKGBUILD").." && test ! -L "..q(dir.."/PKGBUILD").." && cd "..q(dir).." && work_dir=$(mktemp -d -p \"${TMPDIR:-/tmp}\" \"mommaur-package.XXXXXXXX\") && [ -n \"$work_dir\" ] && [ \"$work_dir\" != \"/\" ] && [ -d \"$work_dir\" ] && [ ! -L \"$work_dir\" ] && trap 'rm -rf \"$work_dir\"' EXIT HUP INT TERM",
  "rc=$?; package_list=;",
  "if [ \"$rc\" -eq 0 ]; then",
  " if [ ! -f \"$receipt\" ] || [ -L \"$receipt\" ] || [ \"$(stat -c %u -- \"$receipt\" 2>/dev/null)\" != \"$(id -u)\" ] || [ \"$(wc -c < \"$receipt\" 2>/dev/null || printf 0)\" -gt 1048576 ]; then rc=1;",
  " else package_list=$(cat \"$receipt\"); rc=$?; fi;",
  "fi;",
  "if [ \"$rc\" -eq 0 ]; then printf '%s\\n' \"$package_list\" > \"$work_dir/packages\"; rc=$?; fi;",
  "if [ \"$rc\" -eq 0 ]; then",
  " valid=1; set --;",
  " while IFS= read -r package_file; do",
  "  if [ -n \"$package_file\" ]; then",
  "   if [ ! -e \"$package_file\" ] && [ ! -L \"$package_file\" ]; then continue; fi",
  "   case \"$package_file\" in",
  "    \"$dir\"/*.pkg.tar.*) rel=${package_file#\"$dir\"/}; case \"$rel\" in */*) valid=0;; *.pkg.tar.zst|*.pkg.tar.xz|*.pkg.tar.gz|*.pkg.tar.lz|*.pkg.tar.lzo|*.pkg.tar.Z) ;; *) valid=0;; esac ;;",
  "    *) valid=0;;",
  "   esac",
  "   if [ \"$valid\" -ne 1 ] || [ ! -f \"$package_file\" ] || [ -L \"$package_file\" ] || [ \"$(stat -c %u -- \"$package_file\" 2>/dev/null)\" != \"$(id -u)\" ]; then valid=0; break; fi",
  "   set -- \"$@\" \"$package_file\";",
  "  fi;",
  " done < \"$work_dir/packages\";",
  " if [ \"$valid\" -ne 1 ]; then printf '%s\\n' 'Refusing an unsafe or foreign package file in makepkg output.' >&2; rc=1;",
  " elif [ \"$#\" -eq 0 ]; then printf '%s\\n' 'makepkg completed without producing an installable package file.' >&2; rc=1;",
  " else mommaur_sudo "..pacman_prefix().."pacman -U --needed --noconfirm -- \"$@\"; rc=$?; fi;",
  "fi;",
  "if [ -n \"$work_dir\" ]; then rm -rf \"$work_dir\"; fi;",
  "test \"$rc\" -eq 0"
 },"\n")
end
function M.command(action,name,deps,raw)
 if action=="clean-cache" then return pacman_prefix().."pacman -Sc --noconfirm" end
 if action=="remove-many" then
  local names={}; for n in tostring(name or ""):gmatch("[^,]+") do if not p.valid_name(n) then return nil,"invalid package name in removal selection" end; names[#names+1]=u.quote(n) end
  if #names==0 then return nil,"no packages selected" end
  return pacman_prefix().."pacman -Rns -- "..table.concat(names," ")
 end
 if not p.valid_name(name) then return nil,"invalid package name" end
 local dir=build_dir(name)
 if action=="build" then return build_command(dir) end
 if action=="install-deps" then
  if type(deps)~="table" then return nil,"dependency list required" end
  local args={}; for _,dep in ipairs(deps) do local spec=dependency_spec(dep); if not spec then return nil,"invalid dependency name" end; args[#args+1]=u.quote(spec) end
  if #args==0 then return "true" end
  return pacman_prefix().."pacman -S --needed --noconfirm -- "..table.concat(args," ")
 end
 if action=="install-package" then return package_command(dir) end
 if action=="prepare" then
  local archive,total=archive_path(name),progress_paths(name); local archive_list=archive..".list"; local archive_details=archive..".details"; local url="https://aur.archlinux.org/cgit/aur.git/snapshot/"..name..".tar.gz"
  return "test \"$(id -u)\" -ne 0 && mkdir -p "..u.quote(u.data_dir().."/mommaur/build").." && rm -rf "..u.quote(dir).." "..u.quote(archive).." && rm -f "..u.quote(archive_list).." "..u.quote(archive_details).." "..u.quote(total).." && : >"..u.quote(total).." && curl -fsSLI --connect-timeout 8 --max-time 20 --proto '=https' --tlsv1.2 "..u.quote(url).." | awk 'tolower($1)==\"content-length:\" {n=$2} END {gsub(/\\r/,\"\",n); if(n ~ /^[0-9]+$/) print n}' >>"..u.quote(total).." && ((curl -fLsS --connect-timeout 8 --max-time 120 --proto '=https' --tlsv1.2 "..u.quote(url).." -o "..u.quote(archive).." && test -s "..u.quote(archive).." && [ \"$(stat -c %s -- "..u.quote(archive).." 2>/dev/null)\" -le 104857600 ] && tar -tzf "..u.quote(archive).." > "..u.quote(archive_list).." && awk 'substr($0,1,1)==\"/\" || $0 ~ /(^|\\/)\\.\\.(\\/|$)/ {bad=1} END{exit bad}' "..u.quote(archive_list).." && tar -tvzf "..u.quote(archive).." > "..u.quote(archive_details).." && awk '{type=substr($1,1,1); if(type!=\"-\" && type!=\"d\") bad=1; if(type==\"-\"){if($3!~/^[0-9]+$/)bad=1; else total+=$3} if(total>104857600)bad=1} END{exit bad}' "..u.quote(archive_details).." && mkdir -p "..u.quote(dir).." && tar -xzf "..u.quote(archive).." --strip-components=1 --no-same-owner --no-same-permissions -C "..u.quote(dir)..") || (rm -rf "..u.quote(dir).." "..u.quote(archive).." "..u.quote(archive_list).." "..u.quote(archive_details).." && git clone --depth 1 --progress "..u.quote("https://aur.archlinux.org/"..name..".git").." "..u.quote(dir)..")) && test -f "..u.quote(dir.."/PKGBUILD").." && test ! -L "..u.quote(dir.."/PKGBUILD").." && test \"$(wc -c < "..u.quote(dir.."/PKGBUILD")..")\" -le 262144 && printf '%s\\n' '--- Complete PKGBUILD (max 256 KiB) ---' && cat "..u.quote(dir.."/PKGBUILD")
 elseif action=="remove" then return pacman_prefix().."pacman -Rns --noconfirm -- "..u.quote(name) end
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
