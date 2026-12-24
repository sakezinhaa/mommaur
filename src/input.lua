local M={}
function M.decode(bytes)
 if bytes=="\17" then return "QUIT" elseif bytes=="\t" then return "TAB" elseif bytes=="\27" then return "ESC" elseif bytes=="\27[A" then return "UP" elseif bytes=="\27[B" then return "DOWN" elseif bytes=="\r" or bytes=="\n" then return "ENTER" elseif bytes=="\127" then return "BACKSPACE" elseif bytes:match("^\27%[1;[0-9]+[A-D]$") then return "MODIFIED" end
 if #bytes==1 then local b=bytes:byte(); if b<32 then return "CTRL" end; return bytes end
 return nil
end
local function key_from_code(code)
 local map={[9]="TAB",[13]="ENTER",[27]="ESC",[32]="SPACE",[127]="BACKSPACE"}
 if map[code] then return map[code] end
 if code>=32 and code<=126 then return string.char(code) end
 if utf8 and utf8.char and code>=128 and code<=0x10ffff then local ok,s=pcall(utf8.char,code); if ok then return s end end
 return "UNKNOWN"
end
function M.modified(seq)
 local key,mods
 local code,mask=seq:match("^%[(%d+);(%d+)u$")
 if code then key=key_from_code(tonumber(code)); mods=tonumber(mask)-1
 else
  local mod,final=seq:match("^%[1;(%d+)([A-D])$")
  if not mod then return nil,"unsupported modified key" end
  local names={A="UP",B="DOWN",C="RIGHT",D="LEFT"}; key=names[final]; mods=tonumber(mod)-1
 end
 return {key=key,shift=mods%2==1,alt=math.floor(mods/2)%2==1,ctrl=math.floor(mods/4)%2==1,super=math.floor(mods/8)%2==1,mask=mods}
end
function M.supports_extended_keys(term) return term and (term:find("kitty") or term:find("wezterm") or term:find("foot") or term:find("ghostty"))~=nil end
return M
