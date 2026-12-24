local C=require("config"); local u=require("util"); local M={}
local function latest()
 if not C.repo or not C.repo:match("^[%w_.%-]+/[%w_.%-]+$") then return nil,"MOMMAUR_REPO must use owner/repository format (official default: sakezinhaa/mommaur)" end
 local data,e=u.run("curl -fsSL --connect-timeout 8 --max-time 30 --proto '=https' --tlsv1.2 "..u.quote("https://api.github.com/repos/"..C.repo.."/releases/latest")); if not data then return nil,e end
 local obj,err=require("json").decode(data); if not obj then return nil,err end
 if type(obj.tag_name)~="string" or type(obj.assets)~="table" then return nil,"GitHub response is not a published release" end
 return obj
end
local function version(v) return (v or ""):gsub("^v","") end
local function version_cmp(a,b)
 local aa,ab={},{}; for n in version(a):gmatch("%d+") do aa[#aa+1]=tonumber(n) end; for n in version(b):gmatch("%d+") do ab[#ab+1]=tonumber(n) end
 for i=1,math.max(#aa,#ab) do local x,y=aa[i] or 0,ab[i] or 0; if x<y then return -1 elseif x>y then return 1 end end; return 0
end
local function arch()
 local s=u.run("uname -m"); s=(s or ""):gsub("%s+",""); if s=="x86_64" then return "x86_64" end
 return nil,"unsupported architecture: "..s
end
function M.safe_archive_names(list)
 for _,name in ipairs(list or {}) do
  if name:sub(1,1)=="/" then return nil,"absolute archive path" end
  for part in name:gmatch("[^/]+") do if part==".." then return nil,"parent traversal in archive path" end end
 end
 return true
end
function M.parse_checksum_manifest(text,asset_name)
 if type(text)~="string" or type(asset_name)~="string" or asset_name=="" then return nil,"invalid SHA-256 manifest or artifact name" end
 local count=0; local expected
 for raw_line in (text.."\n"):gmatch("(.-)\n") do
  local line=raw_line:gsub("\r$","")
  if line:match("%S") then
   local hash,name=line:match("^(%S+)%s+(%S+)$")
   if not hash or #hash~=64 or not hash:match("^[0-9a-fA-F]+$") or not name then return nil,"invalid SHA-256 manifest line" end
   name=name:gsub("^%*","")
   if name==asset_name then count=count+1; expected=hash:lower() end
  end
 end
 if count~=1 then return nil,"SHA-256 manifest must contain exactly one entry for "..asset_name end
 return expected
end
function M.verify_checksum(path,expected)
 if type(expected)~="string" or not expected:match("^[0-9a-fA-F]+$") or #expected~=64 then return nil,"invalid expected SHA-256" end
 local output,e=u.run("sha256sum "..u.quote(path)); if not output then return nil,e end
 local actual=output:match("^([0-9a-fA-F]+)"); if not actual or actual:lower()~=expected:lower() then return nil,"release checksum mismatch" end
 return true
end
function M.validate_archive(path)
 local out,e=u.run("tar -tzf "..u.quote(path)); if not out then return nil,"unreadable release archive: "..tostring(e) end
 local safe,why=M.safe_archive_names(u.lines(out)); if not safe then return nil,"unsafe release archive: "..why end
 local verbose,ve=u.run("tar -tvzf "..u.quote(path)); if not verbose then return nil,"cannot inspect archive entries: "..tostring(ve) end
 for line in verbose:gmatch("[^\n]+") do local mode=line:sub(1,1); if mode~="-" and mode~="d" then return nil,"links and special files are not accepted in release archive" end end
 return true
end
local function safe_tree_path(path)
 if type(path)~="string" or path=="" or path:sub(1,1)=="/" or path:find("//",1,true) or path:find("[%z\1-\31\127]") then return false end
 for part in path:gmatch("[^/]+") do if part=="." or part==".." then return false end end
 return true
end
local function tree_entries(path)
 local out,e=u.run("cd "..u.quote(path).." && find . -mindepth 1 -printf '%y %P\\0'")
 if not out then return nil,e end
 local entries={}
 for raw in (out.."\0"):gmatch("(.-)\0") do
  if raw~="" then
   local kind,rel=raw:match("^(.) (.*)$"); local normalized=kind=="f" and "F" or (kind=="d" and "D" or nil)
   if not normalized or not safe_tree_path(rel) or entries[rel] then return nil,"unsafe or duplicate installed path: "..tostring(rel) end
   entries[rel]=normalized
  end
 end
 return entries
end
local function check_preserve_tree(root,stage)
 local exists=u.run("test -e "..u.quote(root).." || test -L "..u.quote(root))
 if not exists then return true end
 if not u.run("test -d "..u.quote(root).." && test ! -L "..u.quote(root)) then return nil,"installed root is not a real directory" end
 local old,oe=tree_entries(root); if not old then return nil,oe end
 local new,ne=tree_entries(stage); if not new then return nil,ne end
 for path,kind in pairs(old) do if new[path]~=kind then return nil,"unrecognized installed path would be removed: "..path end end
 return true
end
function M.swap(root,stage)
 if type(root)~="string" or type(stage)~="string" or root=="" or stage=="" then return nil,"root and stage are required" end
 local preserve,preserve_err=check_preserve_tree(root,stage); if not preserve then return nil,preserve_err end
 local parent=root:match("^(.*)/[^/]+$"); if not parent or parent=="" then parent="/" end
 local tmp=parent.."/.mommaur-update-"..tostring(os.time()).."-"..tostring(math.random(100000,999999)); local backup=tmp..".old"
 local q=u.quote
 local lines={
  "set -eu",
  "test -d "..q(parent),
  "test ! -L "..q(root),
  "if [ -e "..q(root).." ]; then test -d "..q(root).."; test -f "..q(root.."/.mommaur-managed").."; test ! -L "..q(root.."/.mommaur-managed").."; grep -q '^MOMMAUR ' "..q(root.."/.mommaur-managed").."; fi",
  "test -d "..q(stage).."; test ! -L "..q(stage).."; test -f "..q(stage.."/main.lua").."; test ! -L "..q(stage.."/.mommaur-managed").."; test -f "..q(stage.."/.mommaur-managed").."; grep -q '^MOMMAUR ' "..q(stage.."/.mommaur-managed").."; test -x "..q(stage.."/bin/mommaur"),
  "test ! -e "..q(tmp).."; test ! -L "..q(tmp).."; test ! -e "..q(backup).."; test ! -L "..q(backup),
  "old_moved=0; new_moved=0",
  "restore() {",
  " status=$?; trap - EXIT HUP INT TERM; set +e",
  " if [ \"$new_moved\" -eq 1 ] && { [ -e "..q(root).." ] || [ -L "..q(root).." ]; }; then rm -rf "..q(root).."; fi",
  " if [ \"$old_moved\" -eq 1 ] && [ -e "..q(backup).." ]; then mv "..q(backup).." "..q(root).."; fi",
  " if [ -e "..q(tmp).." ] || [ -L "..q(tmp).." ]; then rm -rf "..q(tmp).."; fi",
  " exit \"$status\"",
  "}",
  "trap restore EXIT",
  "trap 'exit 1' HUP INT TERM",
  "mv "..q(stage).." "..q(tmp),
  "if [ -e "..q(root).." ]; then old_moved=1; mv "..q(root).." "..q(backup).."; fi",
  "new_moved=1; mv "..q(tmp).." "..q(root),
  "if ! "..q(root.."/bin/mommaur").." --version >/dev/null 2>&1; then exit 1; fi",
  "trap - EXIT HUP INT TERM",
  "rm -rf "..q(backup).." || true",
 }
 local out,e=u.run(table.concat(lines,"\n")); if not out then return nil,e end; return true
end
function M.apply(root,asset_url,checksum_url,asset_name)
 asset_name=asset_name or tostring(asset_url):match("([^/]+)$") or ""
 local temp,te=u.run("mktemp -d -p \"${TMPDIR:-/tmp}\" \"mommaur-update.XXXXXXXX\""); if not temp then return nil,"cannot create private update directory: "..tostring(te) end
 local dir=u.trim(temp); local function cleanup() if dir~="" and dir~="/" and dir:sub(1,1)=="/" then os.execute("rm -rf "..u.quote(dir)) end end
 if not dir:match("^/.+") then return nil,"mktemp returned an unsafe path" end
 local archive=dir.."/release.tar.gz"; local sums=dir.."/release.sha256"
 local download="curl -fsSL --connect-timeout 10 --max-time 300 --proto '=https' --tlsv1.2 "..u.quote(asset_url).." -o "..u.quote(archive).." && curl -fsSL --connect-timeout 10 --max-time 30 --proto '=https' --tlsv1.2 "..u.quote(checksum_url).." -o "..u.quote(sums)
 local got,err=u.run(download); if not got then cleanup(); return nil,"release download failed: "..tostring(err) end
 local expected,parse_err=M.parse_checksum_manifest(u.read(sums) or "",asset_name); if not expected then cleanup(); return nil,parse_err end
 local valid,ve=M.verify_checksum(archive,expected); if not valid then cleanup(); return nil,ve end
 local safe,e=M.validate_archive(archive); if not safe then cleanup(); return nil,e end
 local unpack=dir.."/unpack"; local made,me=u.run("mkdir -m 700 -- "..u.quote(unpack)); if not made then cleanup(); return nil,"cannot create update extraction directory: "..tostring(me) end
 local extracted,xe=u.run("tar -xzf "..u.quote(archive).." -C "..u.quote(unpack).." --no-same-owner")
 local stage=unpack.."/mommaur"; if not extracted or not u.read(stage.."/main.lua") then cleanup(); return nil,"release archive is incomplete: "..tostring(xe) end
 local ok,se=M.swap(root,stage); cleanup(); if not ok then return nil,"atomic update failed: "..tostring(se) end; return true
end
local function safe_manifest_path(path)
 if type(path)~="string" or path=="" or path:sub(1,1)=="/" or path:find("//",1,true) or path:find("[%z\1-\31\127]") then return false end
 for part in path:gmatch("[^/]+") do if part=="." or part==".." then return false end end
 return true
end
local function verify_manifest(root)
 if not u.run("test -d "..u.quote(root).." && test ! -L "..u.quote(root)) then return nil,"installed root is not a real directory" end
 local text=u.read(root.."/.mommaur-managed")
 if not text or text=="" then return nil,"missing or empty MOMMAUR manifest" end
 local allowed={}; local count=0; local first=true
 for raw in (text.."\n"):gmatch("(.-)\n") do
  local line=raw:gsub("\r$","")
  if first then
   first=false; if line:sub(1,8)~="MOMMAUR " then return nil,"malformed MOMMAUR manifest header" end
  elseif line~="" then
   local kind,path=line:match("^([FD]) (.+)$")
   if not kind or not safe_manifest_path(path) then return nil,"malformed or unsafe MOMMAUR manifest entry" end
   if allowed[path] then return nil,"duplicate MOMMAUR manifest entry" end
   allowed[path]=kind; count=count+1
  end
 end
 if count==0 then return nil,"legacy installation has no file manifest; refusing removal" end
 local out,e=u.run("cd "..u.quote(root).." && find . -mindepth 1 ! -path './.mommaur-managed' -printf '%y %P\\0'")
 if not out then return nil,e end
 for raw in (out.."\0"):gmatch("(.-)\0") do
  if raw~="" then
   local kind,path=raw:match("^(.) (.*)$"); local expected=kind=="f" and "F" or (kind=="d" and "D" or nil)
   if not expected or not safe_manifest_path(path) or allowed[path]~=expected then return nil,"unrecognized or unsafe installed path: "..tostring(path) end
  end
 end
 return true
end
M.verify_manifest=verify_manifest
local function installed_root()
 local source=debug.getinfo(1,"S").source:gsub("^@",""); local root=source:match("^(.*)/src/updater%.lua$")
 if root and u.read(root.."/main.lua") and u.read(root.."/bin/mommaur") and u.read(root.."/.mommaur-managed") then return root end
 return nil,"self-update is supported for verified release bundle installs; update this package with its system package manager"
end
function M.check(update)
 local r,e=latest(); if not r then io.stderr:write("Update check failed: "..tostring(e).."\n"); return 1 end
 print("Installed: "..C.version.." | Latest: "..tostring(r.tag_name)); print(r.body or "No release notes.")
 local cmp=version_cmp(r.tag_name,C.version)
 if not update or cmp==0 then return 0 end
 if cmp<0 then io.stderr:write("The published latest release is older than this installation; refusing downgrade.\n"); return 1 end
 local cpu,ce=arch(); if not cpu then io.stderr:write(ce.."\n"); return 1 end
 local asset_name="mommaur-linux-"..cpu..".tar.gz"; local asset,checksum; local duplicate=false
 for _,a in ipairs(r.assets) do
  if type(a)=="table" then
   if a.name==asset_name then if asset then duplicate=true else asset=a end
   elseif a.name==asset_name..".sha256" then if checksum then duplicate=true else checksum=a end end
  end
 end
 if duplicate then io.stderr:write("Release contains duplicate entries for "..asset_name.."; refusing an ambiguous update.\n"); return 1 end
 if not asset or not checksum or not tostring(asset.browser_download_url):match("^https://") or not tostring(checksum.browser_download_url):match("^https://") then io.stderr:write("Release is missing the verified asset "..asset_name.." and checksum.\n"); return 1 end
 local root,re=installed_root(); if not root then io.stderr:write(tostring(re).."\n"); return 1 end
 io.write("Install "..tostring(r.tag_name).." after verifying SHA-256? [y/N] "); local confirm=io.read("*l"); if confirm~="y" and confirm~="Y" then return 0 end
 local ok,msg=M.apply(root,asset.browser_download_url,checksum.browser_download_url,asset_name)
 if not ok then io.stderr:write("Update failed; previous installation was retained: "..tostring(msg).."\n"); return 1 end
 print("Updated MOMMAUR to "..tostring(r.tag_name).."."); return 0
end
function M.uninstall()
 local source=debug.getinfo(1,"S").source:gsub("^@",""); local root=source:match("^(.*)/src/updater%.lua$")
 if not root then io.stderr:write("Cannot locate MOMMAUR installation.\n"); return 1 end
 io.write("Remove only MOMMAUR program files at "..root.."? User data will remain. [y/N] "); local answer=io.read("*l"); if answer~="y" and answer~="Y" then return 0 end
 local command
 local installed_pkg=u.run("pacman -Qq mommaur"); local uid=u.trim(u.run("id -u") or "")
 if not installed_pkg then
  local manifest_ok,manifest_err=verify_manifest(root); if not manifest_ok then io.stderr:write("Refusing to uninstall unrecognized MOMMAUR files: "..tostring(manifest_err).."\n"); return 1 end
 end
 local link,target
 if installed_pkg then command=(uid=="0" and "pacman" or "sudo pacman").." -Rns mommaur"
 elseif root=="/usr/local/lib/mommaur" and u.read(root.."/.mommaur-managed") then link="/usr/local/bin/mommaur"; target=root.."/bin/mommaur"
 elseif root=="/usr/lib/mommaur" and u.read(root.."/.mommaur-managed") then link="/usr/bin/mommaur"; target=root.."/bin/mommaur"
 elseif root:match("/opt/mommaur$") and u.read(root.."/.mommaur-managed") then local prefix=root:gsub("/opt/mommaur$",""); link=prefix.."/bin/mommaur"; target=root.."/bin/mommaur"
 else io.stderr:write("Refusing to remove an unrecognized install path.\n"); return 1 end
 if not installed_pkg then
  if not uid:match("^(%d+)$") then io.stderr:write("Cannot determine a numeric UID for launcher validation.\n"); return 1 end
  local check="set -e; if [ -L "..u.quote(link).." ]; then test \"$(readlink "..u.quote(link).." )\" = "..u.quote(target).." && test \"$(stat -c %u -- "..u.quote(link).." )\" = "..u.quote(uid).."; elif [ -e "..u.quote(link).." ]; then exit 1; fi"
  command=check.." && rm -f -- "..u.quote(link).." && rm -rf -- "..u.quote(root)
 end
 local ok,e=u.run(command); if not ok then io.stderr:write("Uninstall failed; previous files were retained when possible: "..tostring(e).."\n"); return 1 end
 io.write("Also remove MOMMAUR config, history and build data? [y/N] "); answer=io.read("*l"); if answer=="y" or answer=="Y" then
  local data=u.data_dir(); local invoking=os.getenv("SUDO_USER")
  if invoking and invoking~="" and invoking~="root" then local row=u.run("getent passwd "..u.quote(invoking)); local home=row and row:match("^[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:([^:]+):"); if home and home:sub(1,1)=="/" then data=home.."/.local/share" end end
  data=data.."/mommaur"; if data:match("/mommaur$") then os.execute("rm -rf "..u.quote(data)) end
 end
 print("MOMMAUR program removed."); return 0
end
return M
