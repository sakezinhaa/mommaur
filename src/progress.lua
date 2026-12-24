local M={}
function M.percent(received,total) if not total or total<=0 then return nil end; return math.max(0,math.min(100,received/total*100)) end
function M.format(received,total) local p=M.percent(received,total); return p and string.format("%07.3f%%",p) or nil end
return M
