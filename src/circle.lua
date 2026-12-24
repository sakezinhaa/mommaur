local M={}
local arcs={"◜","◠","◝","◞","◡","◟"}
local function clamp(n,lo,hi) return math.max(lo,math.min(hi,n)) end
function M.draw(frame,w,h,state,label,percent,opts)
 opts=opts or {}; local x=math.max(1,math.floor((w-34)/2)); local y=math.max(1,math.floor((h-7)/2)); local lines={}
 local reset="\27[0m"; local bg=opts.truecolor and "\27[48;2;18;20;31m" or "\27[40m"; local fg=opts.high_contrast and "\27[97;1m" or (opts.anim and opts.anim:fg(.13) or "\27[96;1m"); local inner=opts.high_contrast and "\27[97;1m" or (opts.anim and opts.anim:fg(.62) or "\27[95;1m")
 local arc=arcs[(math.floor(frame*8)%#arcs)+1]; local arc2=arcs[(math.floor(frame*5+3)%#arcs)+1]
 local pct=percent and string.format("%07.3f%%",clamp(percent,0,100)) or "  ·······  "
 local caption=(state or "OPERATION"):upper(); local name=tostring(label or ""):gsub("\27","?"):gsub("[\r\n]"," "):sub(1,24)
 lines[1]="╭────────────────────────────────╮"
 lines[2]="│       "..fg..arc..reset..bg.."   MOMMAUR   "..inner..arc2..reset..bg.."       │"
 local center=math.floor(frame*4)%2==0 and "◉" or "◎"
 lines[3]="│        "..fg..center..reset..bg.."  "..inner..pct..reset..bg.."  "..fg..center..reset..bg.."        │"
 lines[4]="│       "..caption.." · "..name..string.rep(" ",math.max(0,26-#caption-#name)).."│"
 lines[5]="│      "..arc2.."   ✧  ·  ✦   ✧   "..arc.."       │"
 lines[6]="╰────────────────────────────────╯"
 for i,line in ipairs(lines) do line=line:gsub("│",bg.."│"); lines[i]=string.format("\27[%d;%dH%s%s%s",clamp(y+i-1,1,h),x,fg,bg,line..reset) end
 return table.concat(lines)
end
return M
