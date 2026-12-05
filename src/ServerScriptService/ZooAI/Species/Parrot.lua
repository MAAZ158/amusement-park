-- Parrots: perch sitting (preen/look/flap), hops, flights between aviary perches, lap flights, joining flock-mates
local PM=require(game:GetService("ReplicatedStorage"):WaitForChild("ZooAIShared"):WaitForChild("PlanMath"))
local sqrt,pi,sin,cos=math.sqrt,math.pi,math.sin,math.cos
local M={kind="land",radius=1.5,half=90,turn=4.5}
M.gaits={walk={clip="Perch",ref=1,v=1}}
local CRUISE=9.5
local CAP=34
function M.traits(rng)
	return {spd=rng:NextNumber(0.9,1.15),energy=rng:NextNumber(0.5,1.7),calm=rng:NextNumber(0.5,1.7),
		social=rng:NextNumber(0.4,1.8),curious=rng:NextNumber(0.5,1.7)}
end
-- ===== perch slots (two per bar) =====
local slots
local function load()
	slots={}
	local f=workspace:FindFirstChild("Zoo") and workspace.Zoo:FindFirstChild("Tropical") and workspace.Zoo.Tropical:FindFirstChild("Aviary")
	f=f and f:FindFirstChild("Perches"); if not f then return end
	for _,b in ipairs(f:GetChildren()) do
		if b:GetAttribute("Perch") then
			local alongX=b:GetAttribute("AlongX")
			for k,off in ipairs({-1.4,1.4}) do
				local x=b.Position.X+(alongX and off or 0); local z=b.Position.Z+(alongX and 0 or off)
				local yaw=alongX and (k==1 and 0 or pi) or (k==1 and pi/2 or -pi/2)
				slots[#slots+1]={x=x,y=b.Position.Y+b.Size.Y/2,z=z,yaw=yaw,occ=nil,bar=b}
			end
		end
	end
end
local function free(a,filter)
	if not slots then load() end
	local list={}
	for _,s in ipairs(slots) do if (not s.occ or s.occ==a) and (not filter or filter(s)) then list[#list+1]=s end end
	return list
end
local function dist2(ax,az,bx,bz) return sqrt((ax-bx)^2+(az-bz)^2) end
local function leg(a,pts,v,asp,acts,endYaw)
	local p={{a.x,a.y,a.z}}
	for _,q in ipairs(pts) do p[#p+1]=q end
	a.pending={pts=p,speed=v,mclip="Fly",aspd=asp,acts=acts or {},yaw0=a.yaw,endYaw=endYaw,style="fly"}
	return true
end
local function claim(a,s)
	if a.slot and a.slot~=s then a.slot.occ=nil end
	a.slot=s; s.occ=a
end
-- the two legs of a flight to a perch slot: cruise to an approach point, then a slow landing
local function flightTo(a,s,viaPts)
	local fx,fy,fz=a.x,a.y,a.z
	local D=dist2(fx,fz,s.x,s.z)
	local dx,dz=(s.x-fx)/math.max(D,0.1),(s.z-fz)/math.max(D,0.1)
	local ax,az=s.x-dx*4.0,s.z-dz*4.0; local ay=s.y+1.6
	local hc=math.min(CAP,math.max(fy,s.y)+math.min(7,2.5+D*0.12))
	local pts={}
	if viaPts then for _,q in ipairs(viaPts) do pts[#pts+1]=q end
	else
		local side=(math.random()<0.5 and -1 or 1)*math.min(5,D*0.12)
		local px,pz=-dz,dx
		pts[1]={fx+dx*math.min(3,D*0.15),fy+(hc-fy)*0.75,fz+dz*math.min(3,D*0.15)}
		for i=1,3 do
			local f=0.2+0.2*i
			pts[#pts+1]={fx+(ax-fx)*f+px*side*sin(pi*f),hc-(hc-ay)*(f>0.7 and 0.35 or 0),fz+(az-fz)*f+pz*side*sin(pi*f)}
		end
	end
	pts[#pts+1]={ax,ay,az}
	local v=CRUISE*a.tr.spd
	claim(a,s)
	local land=function(a,C) return leg(a,{{s.x,s.y,s.z}},2.4,0.85,{{"Perch",1.2}},s.yaw) end
	return {function(a,C) return leg(a,pts,v,1,{}) end,land}
end
local function fly(a,C,s,via)
	local fns=flightTo(a,s,via)
	return C.seq(a,fns)
end
local function perchActs(a,C,lo,hi)
	local acts={}
	local n=a.rng:NextInteger(2,4)
	for i=1,n do
		local r=a.rng:NextNumber()
		if r<0.5 then acts[#acts+1]={"Perch",a.rng:NextNumber(lo,hi)*a.tr.calm/n*2}
		elseif r<0.8 then acts[#acts+1]={"HeadMove",C.dur(a,"HeadMove")}
		else acts[#acts+1]={"WingFlap",C.dur(a,"WingFlap")} end
	end
	return acts
end
local function onPerch(w) return function(a,t) if not a.slot then return 0 end return w(a,t) end end
M.acts={
	{name="settle",w=function(a) return a.slot and 0 or 1000 end,run=function(a,C)
		local l=free(a); if #l==0 then return false end
		return fly(a,C,l[a.rng:NextInteger(1,#l)]) end},
	{name="sit",w=onPerch(function(a) return 3.2*a.tr.calm end),run=function(a,C) return C.stay(a,perchActs(a,C,8,22)) end},
	{name="look",w=onPerch(function(a) return 2.0*a.tr.curious end),run=function(a,C)
		return C.stay(a,{{"HeadMove",C.dur(a,"HeadMove")},{"Perch",a.rng:NextNumber(2,6)}}) end},
	{name="flap",w=onPerch(function(a) return 1.2*a.tr.energy end),cool=12,run=function(a,C)
		return C.stay(a,{{"WingFlap",C.dur(a,"WingFlap")},{"Perch",a.rng:NextNumber(2,5)}}) end},
	{name="hop",w=onPerch(function(a) return 2.0*a.tr.energy end),run=function(a,C)
		local l=free(a,function(s) local d=dist2(s.x,s.z,a.x,a.z); return d>=4 and d<=24 and s.bar~=a.slot.bar end)
		if #l==0 then return false end
		return fly(a,C,l[a.rng:NextInteger(1,#l)]) end},
	{name="fly",w=onPerch(function(a) return 1.8*a.tr.energy end),cool=8,run=function(a,C)
		local l=free(a,function(s) return dist2(s.x,s.z,a.x,a.z)>=26 end)
		if #l==0 then return false end
		return fly(a,C,l[a.rng:NextInteger(1,#l)]) end},
	{name="laps",w=onPerch(function(a) return 0.9*a.tr.energy end),cool=40,run=function(a,C)
		local l=free(a); if #l==0 then return false end
		local s=l[a.rng:NextInteger(1,#l)]
		local cx,cz,rx,rz=-635,0,56,24
		local a0=math.atan2((a.z-cz)/rz,(a.x-cx)/rx)
		local dir=a.rng:NextNumber()<0.5 and 1 or -1
		local h=a.rng:NextNumber(26,32)
		local pts={{a.x,a.y+4,a.z}}
		for i=1,10 do
			local ang=a0+dir*(i/10)*2*pi
			pts[#pts+1]={cx+cos(ang)*rx,h+sin(i*1.3)*1.5,cz+sin(ang)*rz}
		end
		return fly(a,C,s,pts) end},
	{name="join",w=onPerch(function(a) return 1.4*a.tr.social end),cool=20,run=function(a,C)
		local mates=C.mates(a); local o=mates[a.rng:NextInteger(1,math.max(1,#mates))]
		if not o or not o.slot then return false end
		local l=free(a,function(s) return s.bar==o.slot.bar or dist2(s.x,s.z,o.slot.x,o.slot.z)<14 end)
		if #l==0 or o.slot.bar==a.slot.bar then return false end
		return fly(a,C,l[a.rng:NextInteger(1,#l)]) end},
}
return M
