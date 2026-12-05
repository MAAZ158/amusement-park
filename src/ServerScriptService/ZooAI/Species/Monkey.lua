-- Monkeys: ground life + jungle-gym climbing, brachiating, swinging on rings, leaping, yelling, social play
local Z=require(script.Parent.Parent.MonkeyZones)
local PM=require(game:GetService("ReplicatedStorage"):WaitForChild("ZooAIShared"):WaitForChild("PlanMath"))
local sqrt,pi=math.sqrt,math.pi
local M={kind="land",radius=1.8,half=60,turn=3.4}
M.gaits={walk={clip="Walk",ref=5,v=3.8},run={clip="Run",ref=16,v=12}}
local FACE_N,FACE_S,FACE_E,FACE_W=0,pi,-pi/2,pi/2   -- yaw that faces -Z,+Z,+X,-X
function M.traits(rng)
	return {spd=rng:NextNumber(0.9,1.15),energy=rng:NextNumber(0.5,1.7),bold=rng:NextNumber(0.5,1.8),social=rng:NextNumber(0.4,1.8),
		vocal=rng:NextNumber(0.4,1.8),calm=rng:NextNumber(0.5,1.7),hang=rng:NextNumber(0.6,1.5)}
end
local function yoff(a) return a.model:GetAttribute("YOff") or 0 end
local function gy(a) a.gy=a.gy or a.y; return a.gy end
local function hangRef(a,barY) return barY-Z.HANG-yoff(a) end
local function leg(a,pts,v,clip,asp,acts,endYaw)
	local p={{a.x,a.y,a.z}}
	for _,q in ipairs(pts) do p[#p+1]=q end
	a.pending={pts=p,speed=v,mclip=clip,aspd=asp,acts=acts or {},yaw0=a.yaw,endYaw=endYaw}
	return true
end
-- ballistic hop with the Jump clip (about 1.5 s in the air)
local function arc(a,x1,y1,z1,h,endYaw)
	local x0,y0,z0=a.x,a.y,a.z
	local pts={{x0,y0,z0}}; local n=8; local L=0
	for i=1,n do
		local f=i/n
		local q={x0+(x1-x0)*f,y0+(y1-y0)*f+4*h*f*(1-f),z0+(z1-z0)*f}
		local p=pts[#pts]; L+=sqrt((q[1]-p[1])^2+(q[2]-p[2])^2+(q[3]-p[3])^2)
		pts[#pts+1]=q
	end
	a.pending={pts=pts,speed=L/0.8,mclip="Jump",aspd=1.3/1.5,acts={},yaw0=a.yaw,endYaw=endYaw}
	return true
end
local function sitActs(a,C,lo,hi)
	local acts={{"SitDown",C.dur(a,"SitDown")},{"Sit",a.rng:NextNumber(lo,hi)*a.tr.calm}}
	if a.rng:NextNumber()<0.5 then acts[#acts+1]={"Scratch",a.rng:NextNumber(3,6)} end
	acts[#acts+1]=C.pause(a,1,3)
	return acts
end
local function platSpot(a,P)
	local r=P.h-0.8
	return P.x+a.rng:NextNumber(-r,r),P.z+a.rng:NextNumber(-r,r)
end

-- ===== route pieces (each is fn(a,C) that fills a.pending for ONE plan segment) =====
local function pieceUp(id)
	local L=Z.ladders[id]; local P=Z.platforms[L.plat]
	return {
		function(a,C)
			gy(a)
			local set=a.nav:eroded(a.rk,a.radius)
			local x,z=a.nav:randomPoint(set,a.rng,L.x,L.z+4.5,0,3,14)
			if not x then return false end
			return C.goto(a,x,z,"walk",{},FACE_N)
		end,
		function(a,C) return leg(a,{{L.x,a.y,L.z+1.0}},2.4,"Walk",0.5,{},FACE_N) end,
		function(a,C) a.at=L.plat; return leg(a,{{L.x,P.top,L.z+1.0}},3.0*a.tr.spd,"Climb",1,{},FACE_N) end,
		function(a,C) local x,z=platSpot(a,P); return leg(a,{{L.x,P.top,L.z-2.4},{x,P.top,z}},2.6,"Walk",0.55,{}) end,
	}
end
local function pieceDown(id)
	local L=Z.ladders[id]; local P=Z.platforms[L.plat]
	return {
		function(a,C) return leg(a,{{L.x,P.top,L.z-2.4},{L.x,P.top,L.z+1.0}},2.6,"Walk",0.55,{},FACE_N) end,
		function(a,C) a.at=nil; return leg(a,{{L.x,gy(a),L.z+1.0}},3.0,"Climb",0.9,{},FACE_N) end,
		function(a,C) return leg(a,{{L.x,gy(a),L.z+3.6}},2.4,"Walk",0.5,{}) end,
	}
end
-- monkey bars between towers A and B (dir=+1: A->B, -1: B->A)
local function pieceBars(dir)
	local fromP,toP=Z.platforms.A,Z.platforms.B
	local x0,x1=Z.barsX.a,Z.barsX.b
	local face=FACE_E
	if dir<0 then fromP,toP,x0,x1,face=toP,fromP,x1,x0,FACE_W end
	local edge0=x0-dir*1.4
	return {
		function(a,C) return leg(a,{{edge0,fromP.top,Z.barZ}},2.2,"Walk",0.5,{},face) end,
		function(a,C) return leg(a,{{x0,hangRef(a,Z.barY),Z.barZ}},2.2,"Climb",0.8,{}) end,
		function(a,C) local mid=(x0+x1)/2+a.rng:NextNumber(-4,4)
			return leg(a,{{mid,hangRef(a,Z.barY),Z.barZ}},3.2*a.tr.spd,"Brachiate",1,{{"Hang",a.rng:NextNumber(2.5,6)*a.tr.hang}}) end,
		function(a,C) return leg(a,{{x1,hangRef(a,Z.barY),Z.barZ}},3.2*a.tr.spd,"Brachiate",1,{}) end,
		function(a,C) a.at=dir>0 and "B" or "A"; return leg(a,{{x1+dir*1.0,toP.top,Z.barZ}},2.2,"Climb",0.8,{}) end,
		function(a,C) local x,z=platSpot(a,toP); return leg(a,{{x,toP.top,z}},2.4,"Walk",0.5,{}) end,
	}
end
-- ring beam between B and C (dir=+1: B->C, -1: C->B)
local function pieceBeam(dir)
	local fromP,toP=Z.platforms.B,Z.platforms.C
	local z0,z1=Z.beamZ.b,Z.beamZ.c
	local face=FACE_S
	if dir<0 then fromP,toP,z0,z1,face=toP,fromP,z1,z0,FACE_N end
	local edge0=z0-dir*1.4
	return {
		function(a,C) return leg(a,{{Z.beamX,fromP.top,edge0}},2.2,"Walk",0.5,{},face) end,
		function(a,C) return leg(a,{{Z.beamX,hangRef(a,Z.barY),z0}},2.2,"Climb",0.8,{}) end,
		function(a,C) local mid=(z0+z1)/2+a.rng:NextNumber(-3,3)
			return leg(a,{{Z.beamX,hangRef(a,Z.barY),mid}},3.2*a.tr.spd,"Brachiate",1,{{"Hang",a.rng:NextNumber(2.5,6)*a.tr.hang}}) end,
		function(a,C) return leg(a,{{Z.beamX,hangRef(a,Z.barY),z1}},3.2*a.tr.spd,"Brachiate",1,{}) end,
		function(a,C) a.at=dir>0 and "C" or "B"; return leg(a,{{Z.beamX,toP.top,z1+dir*1.0}},2.2,"Climb",0.8,{}) end,
		function(a,C) local x,z=platSpot(a,toP); return leg(a,{{x,toP.top,z}},2.4,"Walk",0.5,{}) end,
	}
end
-- drop from the beam onto the hanging rings, leap ring to ring, then leap down
local function pieceRings()
	local R=Z.rings
	local fns={
		function(a,C) return leg(a,{{Z.beamX,Z.platforms.B.top,Z.beamZ.b-1.4}},2.2,"Walk",0.5,{},FACE_S) end,
		function(a,C) return leg(a,{{Z.beamX,hangRef(a,Z.barY),Z.beamZ.b}},2.2,"Climb",0.8,{}) end,
		function(a,C) return leg(a,{{Z.beamX,hangRef(a,Z.barY),R.zs[1]-1.6}},3.2*a.tr.spd,"Brachiate",1,{}) end,
	}
	for i,rz in ipairs(R.zs) do
		fns[#fns+1]=function(a,C) a.at="ring"; return arc(a,R.x,hangRef(a,R.grab),rz,i==1 and 1.2 or 1.8,FACE_S) end
		fns[#fns+1]=function(a,C) return leg(a,{{R.x,hangRef(a,R.grab),rz}},0.01,"Swing",a.rng:NextNumber(0.9,1.2),{{"Swing",a.rng:NextNumber(4.5,8)*a.tr.hang}}) end
	end
	fns[#fns+1]=function(a,C)
		local set=a.nav:eroded(a.rk,a.radius)
		local x,z=a.nav:randomPoint(set,a.rng,R.x,R.zs[#R.zs]-3,4,8,16)
		if x then a.at=nil; return arc(a,x,gy(a),z,2.2) end
		a.at="C"; return arc(a,Z.platforms.C.x,Z.platforms.C.top,Z.platforms.C.z,2.6,FACE_S)  -- fallback: land on tower C
	end
	return fns
end
-- hop off a platform edge to the ground
local function pieceJumpOff(P)
	return {
		function(a,C)
			local set=a.nav:eroded(a.rk,a.radius)
			local x,z=a.nav:randomPoint(set,a.rng,P.x,P.z+P.h+3,P.h+3,P.h+9,18)
			if not x then return false end
			local dx,dz=x-P.x,z-P.z; local m=math.max(math.abs(dx),math.abs(dz),0.1)
			local ex,ez=P.x+dx/m*(P.h-0.2),P.z+dz/m*(P.h-0.2)
			a.jx,a.jz=x,z
			return leg(a,{{ex,P.top,ez}},2.6,"Walk",0.55,{},PM.heading(ex,ez,x,z))
		end,
		function(a,C) a.at=nil; return arc(a,a.jx,gy(a),a.jz,2.0) end,
	}
end

-- ===== a whole climbing session =====
local BUSY={}
local NEXT={A={"bars+"},B={"bars-","beam+","rings"},C={"beam-"}}
local function tour(a,C)
	if a.at then return false end
	local aloft=0
	for _,o in ipairs(C.mates(a)) do if o.at then aloft+=1 end end
	if aloft>=3 then return false end
	local ids={"A","B","C"}
	local order={}
	for _,id in ipairs(ids) do
		local L=Z.ladders[id]; order[#order+1]={id,sqrt((a.x-L.x)^2+(a.z-L.z)^2)*a.rng:NextNumber(0.6,1.6)}
	end
	table.sort(order,function(p,q) return p[2]<q[2] end)
	local best
	local set=a.nav:eroded(a.rk,a.radius)
	for _,e in ipairs(order) do
		local L=Z.ladders[e[1]]
		for _=1,3 do
			if a.nav:path(set,a.rng,a.x,a.z,L.x,L.z+4.5) then best=e[1] break end
		end
		if best then break end
	end
	if not best then return false end
	local fns={}
	local function add(list) for _,f in ipairs(list) do fns[#fns+1]=f end end
	add(pieceUp(best))
	local cur=Z.ladders[best].plat
	local ended=false
	for _=1,a.rng:NextInteger(1,3) do
		local P=Z.platforms[cur]
		fns[#fns+1]=function(a,C) return C.stay(a,a.rng:NextNumber()<0.35 and {{"Yell",C.dur(a,"Yell")},C.pause(a,1,3)} or sitActs(a,C,5,14)) end
		if a.rng:NextNumber()>(0.55+0.2*a.tr.bold) then break end
		local opts=NEXT[cur]; local o=opts[a.rng:NextInteger(1,#opts)]
		BUSY[o]=BUSY[o] or 0
		if BUSY[o]>os.clock() then break end
		BUSY[o]=os.clock()+(o=="rings" and 45 or 28)
		if o=="bars+" then add(pieceBars(1)); cur="B"
		elseif o=="bars-" then add(pieceBars(-1)); cur="A"
		elseif o=="beam+" then add(pieceBeam(1)); cur="C"
		elseif o=="beam-" then add(pieceBeam(-1)); cur="B"
		else add(pieceRings()); ended=true; break end
	end
	if not ended then
		fns[#fns+1]=function(a,C) return C.stay(a,sitActs(a,C,3,8)) end
		if a.rng:NextNumber()<0.55 then add(pieceDown(cur)) else add(pieceJumpOff(Z.platforms[cur])) end
	end
	return C.seq(a,fns)
end
-- debug/test hook: M.force(a,C,"rings"|"beam"|"bars") runs ladder-up then the chosen route
function M.force(a,C,which)
	local fns={}
	local function add(l) for _,f in ipairs(l) do fns[#fns+1]=f end end
	if which=="rings" or which=="beam" then add(pieceUp("B")); if which=="rings" then add(pieceRings()) else add(pieceBeam(1)); add(pieceDown("C")) end
	else add(pieceUp("A")); add(pieceBars(1)); add(pieceDown("B")) end
	return C.seq(a,fns)
end
local function descend(a,C)
	local P=Z.platforms[a.at]
	if not P then
		if a.at=="ring" then a.at=nil end
		return false
	end
	local fns={}
	for _,f in ipairs(pieceDown(a.at)) do fns[#fns+1]=f end
	return C.seq(a,fns)
end

local function ground(w) return function(a,t) if a.at then return 0 end return w(a,t) end end
M.acts={
	{name="descend",w=function(a) return a.at and 1000 or 0 end,run=descend},
	{name="gym",w=ground(function(a) return 1.5*a.tr.bold end),cool=70,run=tour},
	{name="wander",w=ground(function(a) return 3.0*a.tr.energy end),run=function(a,C) return C.wander(a,8,26,"walk",{C.pause(a,1,5)}) end},
	{name="explore",w=ground(function(a) return 1.4*a.tr.energy end),run=function(a,C) return C.anywhere(a,"walk",{{"Idle",a.rng:NextNumber(2,5)}}) end},
	{name="play",w=ground(function(a) return 1.1*a.tr.energy end),cool=14,run=function(a,C) return C.wander(a,14,34,"run",{C.pause(a,1,3)}) end},
	{name="sit",w=ground(function(a) return 1.8*a.tr.calm end),run=function(a,C) return C.stay(a,sitActs(a,C,8,22)) end},
	{name="scratch",w=ground(function(a) return 1.0 end),cool=10,run=function(a,C) return C.stay(a,{{"Scratch",a.rng:NextNumber(4,8)},C.pause(a,1,3)}) end},
	{name="forage",w=ground(function(a) return 1.3 end),cool=25,run=function(a,C)
		return C.treeTrip(a,"walk",{{"Eat",a.rng:NextNumber(6,14)},C.pause(a,1,3)},3.5) end},
	{name="yell",w=ground(function(a) return 0.7*a.tr.vocal end),cool=40,run=function(a,C)
		return C.stay(a,{{"Yell",C.dur(a,"Yell")},C.pause(a,2,5)}) end},
	{name="visit",w=ground(function(a) return 1.4*a.tr.social end),cool=20,run=function(a,C)
		local o=C.nearest(a,C.mates(a)); if not o or o.at then return false end
		local list=C.mates(a); o=list[a.rng:NextInteger(1,#list)]; if not o or o.at then return false end
		local ang=a.rng:NextNumber(0,2*pi)
		local x,z=o.x+math.cos(ang)*3.0,o.z+math.sin(ang)*3.0
		local set=a.nav:eroded(a.rk,a.radius)
		if not a.nav:okPoint(set,x,z) then return false end
		local acts=a.rng:NextNumber()<0.5 and sitActs(a,C,8,18) or {{"Scratch",a.rng:NextNumber(4,8)},C.pause(a,1,3)}
		return C.goto(a,x,z,"walk",acts,PM.heading(x,z,o.x,o.z)) end},
	{name="chase",w=ground(function(a) return 0.9*a.tr.social*a.tr.energy end),cool=30,run=function(a,C)
		local list=C.mates(a); local o=list[a.rng:NextInteger(1,math.max(1,#list))]; if not o or o.at then return false end
		local set=a.nav:eroded(a.rk,a.radius)
		local x,z=o.x+a.rng:NextNumber(-3,3),o.z+a.rng:NextNumber(-3,3)
		if not a.nav:okPoint(set,x,z) then return false end
		return C.seq(a,{function(a,C) return C.goto(a,x,z,"run",{C.pause(a,0.2,0.6)}) end,
			function(a,C) return C.wander(a,12,26,"run",{C.pause(a,2,4)}) end})
	end},
}
return M
