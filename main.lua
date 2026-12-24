#!/usr/bin/env lua
local source = debug.getinfo(1, "S").source:sub(2)
local root = source:match("^(.*)/") or "."
package.path = root .. "/?.lua;" .. root .. "/src/?.lua;" .. package.path
local app = require("app")
local args = {...}
local version = require("config").version
if args[1] == "--version" or args[1] == "-V" then print("mommaur " .. version); os.exit(0) end
if args[1] == "--help" or args[1] == "-h" then
  print("MOMMAUR "..version.." — AUR package manager\nUsage: mommaur [--version|--help|--check-updates|--update|--uninstall]\nTUI: W/S move, A/D tabs, Tab twice search, 0 Home, 1 Anime, 2 Streaming, Space select, Enter install (AUR), Backspace remove (Installed), Ctrl-Q quit.")
  os.exit(0)
end
if args[1] == "--check-updates" then return require("updater").check(false) end
if args[1] == "--update" then return require("updater").check(true) end
if args[1] == "--uninstall" then return require("updater").uninstall() end
-- If sudo was used only to start the UI, hand it back to the invoking user.
-- The TUI and every PKGBUILD operation must run without elevated privileges.
local uid_probe=require("util").run("id -u")
if not uid_probe then io.stderr:write("MOMMAUR could not determine the invoking UID; refusing to continue.\n"); os.exit(1) end
if require("util").trim(uid_probe)=="0" then
  local user=os.getenv("SUDO_USER")
  if user and user~="" and user~="root" then
    local u=require("util"); local argv={"sudo","-u",user,"--","env","-u","SUDO_USER","-u","EUID","-u","UID","lua",source}
    for _,arg in ipairs(args) do argv[#argv+1]=arg end
    local parts={}; for _,arg in ipairs(argv) do parts[#parts+1]=u.quote(arg) end
    local ok,why,code=os.execute(table.concat(parts," ")); os.exit(ok and 0 or (code or 1))
  end
  io.stderr:write("MOMMAUR's interactive interface must run as an unprivileged user. Start it without sudo or use sudo mommaur --update for a system update.\n"); os.exit(1)
end
app.new():run()
