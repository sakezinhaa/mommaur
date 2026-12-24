-- Minimal strict JSON decoder for MOMMAUR.
-- Copyright (c) 2026 MOMMAUR contributors. MIT License (see LICENSE).
-- This implementation is original project code and has no external runtime dependency.
local M={}
local function utf8(cp)
 if cp<0x80 then return string.char(cp) elseif cp<0x800 then return string.char(0xC0+math.floor(cp/64),0x80+cp%64) elseif cp<0x10000 then return string.char(0xE0+math.floor(cp/4096),0x80+math.floor(cp/64)%64,0x80+cp%64) else return string.char(0xF0+math.floor(cp/262144),0x80+math.floor(cp/4096)%64,0x80+math.floor(cp/64)%64,0x80+cp%64) end
end
function M.decode(text)
 if type(text)~="string" then return nil,"JSON input must be a string" end
 local i,n=1,#text
 local function fail(msg) error(msg.." at byte "..i,0) end
 local function ws() while i<=n and text:sub(i,i):match("%s") do i=i+1 end end
 local parse
 local function str()
  if text:sub(i,i)~='"' then fail("expected string") end; i=i+1; local out={}; local start=i
  while i<=n do
   local b=text:byte(i)
   if b==34 then out[#out+1]=text:sub(start,i-1); i=i+1; return table.concat(out) end
   if b<32 then fail("control byte in string") end
   if b==92 then
    out[#out+1]=text:sub(start,i-1); i=i+1; local c=text:sub(i,i); local map={['"']='"',['\\']='\\',['/']='/',b='\b',f='\f',n='\n',r='\r',t='\t'}
    if map[c] then out[#out+1]=map[c]; i=i+1
    elseif c=='u' then
     local hex=text:sub(i+1,i+4); if not hex:match("^%x%x%x%x$") then fail("bad unicode escape") end; local cp=tonumber(hex,16); i=i+5
     if cp>=0xD800 and cp<=0xDBFF and text:sub(i,i+1)=='\\u' then local low=tonumber(text:sub(i+2,i+5),16); if low and low>=0xDC00 and low<=0xDFFF then cp=0x10000+(cp-0xD800)*0x400+low-0xDC00; i=i+6 end end
     if cp>=0xD800 and cp<=0xDFFF then fail("unpaired surrogate") end; out[#out+1]=utf8(cp)
    else fail("invalid escape") end; start=i
   else i=i+1 end
  end; fail("unterminated string")
 end
 local function number()
  local start=i
  if text:sub(i,i)=="-" then i=i+1 end
  local c=text:sub(i,i)
  if c=="0" then i=i+1; if text:sub(i,i):match("%d") then fail("leading zero in number") end
  elseif c:match("[1-9]") then repeat i=i+1; c=text:sub(i,i) until not c:match("%d")
  else fail("expected integer digits") end
  if text:sub(i,i)=="." then
   i=i+1; if not text:sub(i,i):match("%d") then fail("fraction requires digits") end
   repeat i=i+1 until not text:sub(i,i):match("%d")
  end
  c=text:sub(i,i)
  if c=="e" or c=="E" then
   i=i+1; c=text:sub(i,i); if c=="+" or c=="-" then i=i+1 end
   if not text:sub(i,i):match("%d") then fail("exponent requires digits") end
   repeat i=i+1 until not text:sub(i,i):match("%d")
  end
  local token=text:sub(start,i-1); local value=tonumber(token)
  if not value then fail("number is outside Lua numeric range") end
  return value
 end
 parse=function(depth)
  if depth>128 then fail("nesting limit exceeded") end; ws(); local c=text:sub(i,i)
  if c=='"' then return str() elseif c=='{' then
   i=i+1; ws(); local o={}; if text:sub(i,i)=='}' then i=i+1; return o end
   while true do ws(); local k=str(); ws(); if text:sub(i,i)~=':' then fail("expected colon") end; i=i+1; o[k]=parse(depth+1); ws(); c=text:sub(i,i); if c=='}' then i=i+1; return o elseif c~=',' then fail("expected comma or object end") end; i=i+1 end
  elseif c=='[' then
   i=i+1; ws(); local a={}; if text:sub(i,i)==']' then i=i+1; return a end
   while true do a[#a+1]=parse(depth+1); ws(); c=text:sub(i,i); if c==']' then i=i+1; return a elseif c~=',' then fail("expected comma or array end") end; i=i+1 end
  elseif text:sub(i,i+3)=="true" then i=i+4; return true elseif text:sub(i,i+4)=="false" then i=i+5; return false elseif text:sub(i,i+3)=="null" then i=i+4; return M.null
  elseif c=='-' or c:match("%d") then return number() else fail("unexpected token") end
 end
 local ok,value=pcall(parse,0); if not ok then return nil,value end; ws(); if i<=n then return nil,"trailing data at byte "..i end; return value
end
M.null=setmetatable({}, {__tostring=function()return "null" end})
return M
