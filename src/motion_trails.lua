-- Short-lived, non-obtrusive trails for moving selection and tab indicators.
local M={}; M.__index=M
function M.new() return setmetatable({items={}},M) end
function M:push(kind,from,to)
 if from==to then return end
 self.items[#self.items+1]={kind=kind,from=from,to=to,life=1}
 if #self.items>12 then table.remove(self.items,1) end
end
function M:update(dt)
 for i=#self.items,1,-1 do local item=self.items[i]; item.life=item.life-(dt or 0)*2.8; if item.life<=0 then table.remove(self.items,i) end end
end
function M:clear() self.items={} end
return M
