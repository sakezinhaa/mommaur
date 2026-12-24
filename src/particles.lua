local M={}; M.__index=M
function M.new(count)
 local self=setmetatable({items={},count=count or 18},M)
 for i=1,self.count do
  local p={x=(i*37%101)/100,y=(i*61%97)/96,vx=((i%5)-2)*.012,vy=-.025-(i%4)*.008,life=1,mode="float"}
  if i%6==0 then p.mode="orbit"; p.cx=.5; p.cy=.5; p.radius=.08+(i%4)*.025; p.angle=i*1.13; p.omega=.35+(i%5)*.12 end
  self.items[i]=p
 end
 return self
end
function M:burst(x,y,n,kind)
 for i=1,math.min(n or 8,24) do local angle=i*6.28318530718/(n or 8); self.items[#self.items+1]={x=x,y=y,vx=math.cos(angle)*.22,vy=math.sin(angle)*.18,life=1,mode="burst",kind=kind or "success"} end
end
function M:update(dt)
 for i=#self.items,1,-1 do local p=self.items[i]
  if p.mode=="orbit" then p.angle=p.angle+p.omega*dt; p.x=p.cx+math.cos(p.angle)*p.radius; p.y=p.cy+math.sin(p.angle)*p.radius
  else p.x=p.x+p.vx*dt; p.y=p.y+p.vy*dt end
  p.life=p.life-dt*(p.mode=="burst" and .8 or .22)
  if p.life<=0 then table.remove(self.items,i) end
 end
end
return M
