-- Lavender Dream color, capability and UTF-8 cell helpers.
local M={}
local palette={
 midnight={23,18,31}, aubergine={36,24,47}, plum={51,33,63}, muted={84,58,106},
 lavender={128,100,162}, lilac={185,154,217}, light={216,196,236},
 pink={231,183,216}, blush={243,217,234}, mist={190,179,201},
}
-- Public art-direction names are aliases of the compact internal names.
palette.midnight_violet=palette.midnight; palette.deep_aubergine=palette.aubergine
palette.dark_plum=palette.plum; palette.muted_purple=palette.muted
palette.royal_lavender=palette.lavender; palette.soft_lilac=palette.lilac
palette.light_lavender=palette.light; palette.pastel_pink=palette.pink
function M.palette() return palette end
function M.mix(a,b,t)
 t=math.max(0,math.min(1,t or 0)); local out={}
 for i=1,3 do out[i]=math.floor(a[i]+(b[i]-a[i])*t+.5) end
 return out
end
function M.gradient(t)
 t=math.max(0,math.min(1,t or 0))
 if t<.5 then return M.mix(palette.lavender,palette.pink,t*2) end
 return M.mix(palette.pink,palette.blush,(t-.5)*2)
end
local function xterm(c)
 local function q(v) return math.max(0,math.min(5,math.floor(v/255*5+.5))) end
 return 16+36*q(c[1])+6*q(c[2])+q(c[3])
end
local function basic(c,bg)
 local r,g,b=c[1],c[2],c[3]
 if bg then return "40" end
 if r>210 and b>190 then return "95" elseif b>r and b>g then return "35" elseif r>150 and b>150 then return "95" else return "37" end
end
local function ansi(c,bg,opts)
 opts=opts or {}
 if opts.no_color then return "" end
 if opts.high_contrast then return bg and "\27[40m" or "\27[97;1m" end
 if opts.truecolor then return string.format("\27[%s;2;%d;%d;%dm",bg and "48" or "38",c[1],c[2],c[3]) end
 if opts.color_level=="256" then return string.format("\27[%s;5;%dm",bg and "48" or "38",xterm(c)) end
 return "\27["..basic(c,bg).."m"
end
function M.create(config)
 config=config or {}
 local opts={truecolor=config.truecolor,color_level=config.color_level,no_color=config.no_color,high_contrast=config.high_contrast}
 local T={opts=opts,unicode=config.unicode~=false,colors=palette}
 function T:mix(a,b,t)
  local function resolve(c) if type(c)=="table" then return c end; return palette[c] or palette.light end
  return M.mix(resolve(a),resolve(b),t)
 end
 function T:fg(color,tone)
  local c=type(color)=="table" and color or palette[color] or palette.light
  if tone then c=M.mix(c,palette.blush,tone) end
  return ansi(c,false,opts)
 end
 function T:bg(color,tone)
  local c=type(color)=="table" and color or palette[color] or palette.midnight
  if tone then c=M.mix(c,palette.plum,tone) end
  return ansi(c,true,opts)
 end
 function T:mix_fg(a,b,t) return ansi(M.mix(type(a)=="table" and a or palette[a],type(b)=="table" and b or palette[b],t),false,opts) end
 function T:mix_bg(a,b,t) return ansi(M.mix(type(a)=="table" and a or palette[a],type(b)=="table" and b or palette[b],t),true,opts) end
 function T:light(amount) return ansi(M.mix(palette.midnight,palette.lavender,math.max(0,math.min(1,amount))*.42),true,opts) end
 function T:reset() return opts.no_color and "" or "\27[0m" end
 function T:width(s)
  s=tostring(s or ""):gsub("\27\\[[0-9;?]*[A-Za-z]",""); local n=0
  for _ in s:gmatch("[\0-\x7F\xC2-\xF4][\x80-\xBF]*") do n=n+1 end
  return n
 end
 function T:take(s,n)
  s=tostring(s or ""); if n<=0 then return "" end; local out={}; local count=0; local i=1
  while i<=#s and count<n do
   local b=s:byte(i); local len=b<128 and 1 or (b<224 and 2 or (b<240 and 3 or 4))
   out[#out+1]=s:sub(i,i+len-1); i=i+len; count=count+1
  end
  return table.concat(out)
 end
 function T:pad(s,n) local width=self:width(s); return tostring(s or "")..string.rep(" ",math.max(0,n-width)) end
 return T
end
M["for"]=M.create
return M
