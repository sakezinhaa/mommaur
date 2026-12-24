local u=require("util"); local M={}
local function path() return u.data_dir().."/mommaur/history.log" end
function M.add(action,pkg,result,detail) local p=path(); u.mkdir(p:match("^(.*)/")); local f=io.open(p,"a"); if not f then return nil,"cannot write history" end; local text=(detail or ""):gsub("[\r\n]"," "); f:write(table.concat({u.now(),action,pkg or "-",result or "unknown",text},"\t").."\n"); f:close(); return true end
function M.list() return u.lines(u.read(path()) or "") end
return M
