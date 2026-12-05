-- Framework: shared AI core. Agents choose weighted activities (species modules in ZooAI.Species),
-- each activity produces a "plan" (path + timed clips) that clients simulate locally (see ZooAnimalMover).
local RS=game:GetService("ReplicatedStorage")
local Players=game:GetService("Players")
local HS=game:GetService("HttpService")
local PM=require(RS:WaitForChild("ZooAIShared"):WaitForChild("PlanMath"))
local Manifest=require(RS:WaitForChild("ZooAnimations"):WaitForChild("Manifest"))
local Nav=require(script.Parent.Nav)
local SpeciesF=script.Parent.Species
local atan2,sqrt,floor,max,min=math.atan2,math.sqrt,math.floor,math.max,math.min
local ACTIVE_RANGE=300

local F={}
local agents={}
local habs={}
local ALIAS={MonkeyCapuchin="Monkey",MonkeyMandrill="Monkey",ParrotScarlet="Parrot",ParrotBlueGold="Parrot"}
local function now() return workspace:GetServerTimeNow() end
local function r2(x) return floor(x*100+0.5)/100 end

local C={}
F.C=C
function C.dur(a,clip) local m=Manifest[a.sp][clip]; return m and m.Duration or 3 end
function C.has(a,clip) return Manifest[a.sp][clip]~=nil end
function C.pause(a,lo,hi) return {"",a.rng:NextNumber(lo,hi)} end
function C.mates(a)
	local out={}
	for _,o in ipairs(a.hab.agents) do if o~=a and o.sp==a.sp then out[#out+1]=o end end
	return out
end
function C.nearest(a,list)
	local best,bd
	for _,o in ipairs(list) do local d=(o.x-a.x)^2+(o.z-a.z)^2; if not bd or d<bd then best,bd=o,d end end
	return best,bd and sqrt(bd)
end
function C.set(a,plan) a.pending=plan return true end
function C.stay(a,acts) a.pending={pts={{a.x,a.y,a.z}},acts=acts,yaw0=a.yaw} return true end
local function gaitOf(a,g)
	local gd=a.mod.gaits[g]
	local v=gd.v*a.tr.spd*a.rng:NextNumber(0.92,1.08)
	return v,gd.clip,v/gd.ref
end
-- yAt: ground height for an agent (land/amphi follow terrain, water animals keep their swim depth)
local function yAt(a,x,z,depth)
	local y=a.nav:y(x,z,a.mod.floor) or a.y
	local idx=a.nav:cell(x,z)
	if idx and a.nav.water[idx] and a.mod.dip then y+=a.mod.dip end
	return y-(depth or 0)
end
function C.goto(a,tx,tz,gait,acts,endYaw,depthAt,setKey)
	local set=a.nav:eroded(setKey or a.rk,a.radius)
	local p=a.nav:path(set,a.rng,a.x,a.z,tx,tz); if not p then return false end
	local total=0
	for i=2,#p do total+=sqrt((p[i][1]-p[i-1][1])^2+(p[i][2]-p[i-1][2])^2) end
	local pts={{p[1][1],a.y,p[1][2]}}
	local run=0
	for i=2,#p do
		local ax,az=p[i-1][1],p[i-1][2]; local bx,bz=p[i][1],p[i][2]
		local d=sqrt((bx-ax)^2+(bz-az)^2); local steps=max(1,floor(d/4))
		for s=1,steps do
			local f=s/steps; local x,z=ax+(bx-ax)*f,az+(bz-az)*f
			local prog=(run+d*f)/math.max(total,0.01)
			pts[#pts+1]={x,yAt(a,x,z,depthAt and depthAt(prog) or 0),z}
		end
		run+=d
	end
	local v,clip,asp=gaitOf(a,gait)
	a.pending={pts=pts,speed=v,mclip=clip,aspd=asp,acts=acts,yaw0=a.yaw,endYaw=endYaw}
	return true
end
function C.wander(a,dmin,dmax,gait,acts,endYaw,cx,cz)
	local set=a.nav:eroded(a.rk,a.radius)
	local x,z=a.nav:randomPoint(set,a.rng,cx or a.x,cz or a.z,dmin,dmax,18)
	if not x then return false end
	return C.goto(a,x,z,gait,acts,endYaw)
end
-- a shoreline cell (touching water) for drinking/wading; returns x,z,yaw
function C.shoreSpot(a)
	local set=a.nav:eroded(a.rk,a.radius)
	local list=a.nav:shoreList(set); if #list==0 then return nil end
	local e=list[a.rng:NextInteger(1,#list)]
	return e[1],e[2],e[3]
end
function C.drinkTrip(a,gait,acts)
	local x,z,yaw=C.shoreSpot(a); if not x then return false end
	return C.goto(a,x,z,gait,acts,yaw)
end
-- stand next to a random tree, facing it (feeding)
function C.treeTrip(a,gait,acts,dist)
	local trees=a.nav.trees; if #trees==0 then return false end
	local set=a.nav:eroded(a.rk,a.radius)
	for _=1,10 do
		local t=trees[a.rng:NextInteger(1,#trees)]
		local ang=a.rng:NextNumber(0,2*math.pi); local d=dist or 6
		local x,z=t.X+math.cos(ang)*d,t.Z+math.sin(ang)*d
		if a.nav:okPoint(set,x,z) then
			return C.goto(a,x,z,gait,acts,PM.heading(x,z,t.X,t.Z))
		end
	end
	return false
end
-- run follow-up builders (each returns true after setting a.pending) one plan at a time
function C.seq(a,fns)
	local first=table.remove(fns,1)
	a.queue=fns
	local ok=first(a,C)
	if not ok then a.queue=nil end
	return ok
end
-- random reachable water / land cell (amphibians)
function C.waterSpot(a,key,dmin,dmax)
	local set=a.nav:eroded(key or "water:0",a.radius)
	for _=1,24 do
		local x,z
		if dmax then x,z=a.nav:randomPoint(set,a.rng,a.x,a.z,dmin or 0,dmax,1) else x,z=a.nav:randomAnywhere(set,a.rng,1) end
		if x then return x,z end
	end
end
function C.anywhere(a,gait,acts,endYaw)
	local set=a.nav:eroded(a.rk,a.radius)
	local x,z=a.nav:randomAnywhere(set,a.rng,24)
	if not x then return false end
	return C.goto(a,x,z,gait,acts,endYaw)
end

local function roundPlan(p)
	local out={t0=p.t0,speed=p.speed and r2(p.speed),yaw0=r2(p.yaw0),mclip=p.mclip,aspd=p.aspd and r2(p.aspd),endYaw=p.endYaw and r2(p.endYaw),turn=p.turn,style=p.style,pts={},acts={}}
	for i,q in ipairs(p.pts) do out.pts[i]={r2(q[1]),r2(q[2]),r2(q[3])} end
	for i,q in ipairs(p.acts or {}) do out.acts[i]={q[1],r2(q[2]),q[3]} end
	return out
end
local function commit(a,plan,chain)
	plan.t0=chain and math.max(a.endT or 0,now()+0.05) or now()+0.15
	plan.turn=plan.turn or a.mod.turn or 2.2
	local rp=roundPlan(plan)
	local tl=PM.build(rp)
	a.plan,a.tl=rp,tl
	a.model:SetAttribute("PlanJson",HS:JSONEncode(rp))
	local last=rp.pts[#rp.pts]
	a.x,a.y,a.z=last[1],last[2],last[3]; a.yaw=tl.yawEnd
	a.endT=rp.t0+tl.total
	a.nextAt=(a.queue and #a.queue>0) and a.endT-0.45 or a.endT
end

local function decide(a,t)
	if a.queue and #a.queue>0 then
		local fn=table.remove(a.queue,1)
		a.pending=nil
		local ok,res=pcall(fn,a,C,t)
		if ok and res and a.pending then commit(a,a.pending,true); return end
		a.queue=nil
		if a.endT and a.endT>t then a.nextAt=a.endT; return end
	end
	local list={}; local total=0
	for _,act in ipairs(a.mod.acts) do
		local w=act.w(a,t)
		if (a.cool[act.name] or 0)>t then w=0 end
		if a.last==act.name then w*=0.2 end
		if w>0 then list[#list+1]={act,w}; total+=w end
	end
	for _=1,6 do
		if total<=0 or #list==0 then break end
		local r=a.rng:NextNumber(0,total); local pick,idx
		for i,e in ipairs(list) do r-=e[2]; if r<=0 then pick=e; idx=i; break end end
		if not pick then idx=#list; pick=list[idx] end
		a.pending=nil
		local ok,res=pcall(pick[1].run,a,C,t)
		if not ok then warn("[ZooAI] "..a.model.Name.." "..pick[1].name..": "..tostring(res)) end
		if ok and res and a.pending then
			a.last=pick[1].name; a.count[a.last]=(a.count[a.last] or 0)+1
			if pick[1].cool then a.cool[a.last]=t+pick[1].cool*a.rng:NextNumber(0.8,1.4) end
			commit(a,a.pending); return
		end
		total-=pick[2]; table.remove(list,idx)
	end
	C.stay(a,{C.pause(a,3,6)}); a.last="idle"; commit(a,a.pending)
end

-- interrupt a running plan: logical position becomes where the animal is right now
function F.interrupt(a,delay)
	local t=now()
	if a.plan and a.tl then
		local x,y,z,yaw=PM.sample(a.plan,a.tl,t-a.plan.t0)
		a.x,a.y,a.z,a.yaw=x,y,z,yaw
	end
	a.nextAt=t+(delay or 0)
end

function F.start()
	local Animals=workspace:WaitForChild("Zoo"):WaitForChild("Animals")
	local modules={}
	for _,m in ipairs(SpeciesF:GetChildren()) do modules[m.Name]=require(m) end
	local t0=now()
	for _,reg in ipairs(Animals:GetChildren()) do
		for _,folder in ipairs(reg:GetChildren()) do
			local list={}
			for _,m in ipairs(folder:GetDescendants()) do
				if m:IsA("Model") and m:GetAttribute("Species") and m.Name~="Handle" and m.Parent==folder then
					local mod=modules[ALIAS[m:GetAttribute("Species")] or m:GetAttribute("Species")]
					if mod then list[#list+1]={m=m,mod=mod} end
				end
			end
			if #list>0 then
				local cx,cz,half,startY=0,0,0,0
				for _,e in ipairs(list) do local p=e.m:GetPivot().Position; cx+=p.X; cz+=p.Z; half=max(half,e.mod.half or 60) end
				cx/=#list; cz/=#list
				local p0=list[1].m:GetPivot().Position
				local gy0=Nav.groundAt(p0.X,p0.Z,p0.Y+3) or 10
				startY=gy0+6
				local hab={name=folder.Name,agents={},active=true}
				local struct=workspace.Zoo:FindFirstChild(reg.Name) and workspace.Zoo[reg.Name]:FindFirstChild(folder.Name)
				hab.nav=Nav.new(folder.Name,Vector3.new(cx,gy0,cz),half,startY,gy0,struct)
				habs[folder.Name]=hab
				local seeds={}
				for _,e in ipairs(list) do
					local m,mod=e.m,e.mod
					local body=m:FindFirstChild("Body")
					if body and body:IsA("BasePart") and m:FindFirstChild("AnimationController") then body.PivotOffset=CFrame.new(); m.WorldPivot=body.CFrame end -- pivot = Body frame (faces -Z, Y up)
					local pv=m:GetPivot(); local look=pv.LookVector
					local a={model=m,sp=m:GetAttribute("Species"),mod=mod,hab=hab,nav=hab.nav,mode=mod.kind,radius=mod.radius or 2.5,
						rng=Random.new(floor(pv.X*7+pv.Z*13)+#hab.agents*101),cool={},count={},
						x=pv.X,z=pv.Z,yaw=atan2(-look.X,-look.Z)}
					a.tr=mod.traits(a.rng)
					do
						local gy=Nav.groundAt(pv.X,pv.Z,pv.Y+3) or hab.nav:y(pv.X,pv.Z) or pv.Y
						a.y=gy; m:SetAttribute("YOff",pv.Y-gy)
						if not (m:FindFirstChild("AnimationController")) then
							m:SetAttribute("Rm",CFrame.Angles(0,-a.yaw,0)*pv.Rotation)
						end
					end
					a.nextAt=t0+a.rng:NextNumber(1,9)
					hab.agents[#hab.agents+1]=a; agents[#agents+1]=a
					seeds[a.mode]=seeds[a.mode] or {}
					table.insert(seeds[a.mode],Vector3.new(pv.X,a.y,pv.Z))
				end
				for _,a in ipairs(hab.agents) do
					local s=seeds[a.mode]
					local _,key=hab.nav:reach(a.mode,a.y,s,a.mod.shore)
					a.rk=key
					if a.mode~="land" then hab.nav:reach("water",a.y,s) end
				end
				for _,a in ipairs(hab.agents) do
					a.model:SetAttribute("AIControlled",true)
					local rp={t0=now(),yaw0=a.yaw,pts={{a.x,a.y,a.z}},acts={{"",99999}},turn=2}
					a.plan=rp; a.tl=PM.build(rp)
					a.model:SetAttribute("PlanJson",HS:JSONEncode(roundPlan(rp)))
				end
			end
		end
	end
	-- habitat activity gating (distance to nearest player)
	task.spawn(function()
		while true do
			local pos={}
			for _,pl in ipairs(Players:GetPlayers()) do
				local c=pl.Character; local hrp=c and c:FindFirstChild("HumanoidRootPart")
				if hrp then pos[#pos+1]=hrp.Position end
			end
			for _,h in pairs(habs) do
				local on=false
				for _,p in ipairs(pos) do
					if (Vector3.new(p.X,0,p.Z)-Vector3.new(h.nav.center.X,0,h.nav.center.Z)).Magnitude<ACTIVE_RANGE+h.nav.half then on=true break end
				end
				h.active=on
			end
			task.wait(1.5)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.4)
			local t=now()
			for _,a in ipairs(agents) do
				if a.nextAt<=t and a.hab.active and a.model.Parent then decide(a,t) end
			end
		end
	end)
	F.agents=agents; F.habs=habs; F.commit=commit
end
return F
