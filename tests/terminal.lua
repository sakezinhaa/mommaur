package.path="./src/?.lua;"..package.path
local T=require("terminal")
-- Feed a fake byte source to exercise split ANSI sequences and plain controls.
local t=T.new(); local queue={"\27","[","1",";","6","u"}; local old=io.read
io.read=function() return table.remove(queue,1) end
assert(t:read()=="ESC_PENDING"); local a,b
for _=1,5 do a,b=t:read(); if a then break end end
io.read=old
assert(a=="ESCSEQ" or a=="MODIFIED",tostring(a)..":"..tostring(b))
print("Terminal input decoder tests passed")
