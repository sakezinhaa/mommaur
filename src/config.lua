local profile=(os.getenv("MOMMAUR_PROFILE") or "ULTRA"):upper()
local profiles={ULTRA={fps=60,particles=30},BALANCED={fps=30,particles=12},PERFORMANCE={fps=15,particles=0}}
if not profiles[profile] then profile="ULTRA" end
local selected=profiles[profile]
local term=(os.getenv("TERM") or ""):lower(); local color_term=(os.getenv("COLORTERM") or ""):lower()
local accessible=os.getenv("MOMMAUR_ACCESSIBLE")=="1"
local contrast=(os.getenv("MOMMAUR_CONTRAST") or (os.getenv("MOMMAUR_HIGH_CONTRAST")=="1" and "high" or "normal")):lower()
if contrast~="high" then contrast="normal" end
local truecolor=color_term=="truecolor" or color_term=="24bit" or term:find("direct",1,true)~=nil or term:find("kitty",1,true)~=nil or term:find("wezterm",1,true)~=nil or term:find("truecolor",1,true)~=nil
local no_color=os.getenv("NO_COLOR")~=nil or os.getenv("MOMMAUR_NO_COLOR")=="1"
local unicode=os.getenv("MOMMAUR_ASCII")~="1" and term~="dumb"
local color_level=truecolor and "truecolor" or (term:find("256",1,true) and "256" or "basic")
local function key(name,default) local value=os.getenv("MOMMAUR_KEY_"..name:upper()); if value and #value==1 then return value:lower() end; return default end
return {
 version="1.1.2", language=os.getenv("MOMMAUR_LANG") or "en", profile=profile,
 fps=(function() local value=tonumber(os.getenv("MOMMAUR_FPS")); if not value or value<=0 or value>1000 then return selected.fps end return value end)(), particles=(function() local value=tonumber(os.getenv("MOMMAUR_PARTICLES")); if not value or value<0 then return selected.particles end return value end)(),
 aur="https://aur.archlinux.org/rpc/v5", aur_packages=os.getenv("MOMMAUR_AUR_PACKAGES") or "https://aur.archlinux.org/packages.gz", repo=os.getenv("MOMMAUR_REPO") or "sakezinhaa/mommaur",
 truecolor=truecolor, color_level=color_level, no_color=no_color, unicode=unicode, contrast=contrast, high_contrast=contrast=="high" or accessible,
 accessible=accessible, reduce_motion=os.getenv("MOMMAUR_REDUCE_MOTION")=="1" or accessible,
 keys={up=key("up","w"),down=key("down","s"),previous_tab=key("previous_tab","a"),next_tab=key("next_tab","d")},
 tabs={"Home","AUR","Anime","Streaming","Installed","History","Cache"},
 profiles=profiles
}
