-- ZooAnimalMover: client-side simulation of server-issued movement plans (Attribute "PlanJson").
-- Smooth at render rate, identical for every player, no per-frame replication. Drives ZooAnimPlayer through the
-- local "AnimState"/"AnimSpeed" attributes and gives unrigged models a procedural gait.
local RS=game:GetService("ReplicatedStorage")
local RunService=game:GetService("RunService")
local HS=game:GetService("HttpService")
local PM=require(RS:WaitForChild("ZooAIShared"):WaitForChild("PlanMath"))
local Animals=workspace:WaitForChild("Zoo"):WaitForChild("Animals")
local sin,pi,abs,floor=math.sin,math.pi,math.abs,math.floor

-- procedural gait for unrigged models: stride (studs per cycle), bob, roll, pitch, yaw wobble
local STYLES={
	Elephant={stride=6.5,bob=0.16,roll=0.035,pitch=0.02,yaw=0},
	Giraffe={stride=8,bob=0.12,roll=0.03,pitch=0.035,yaw=0},
	PolarBear={stride=4.5,bob=0.1,roll=0.05,pitch=0.03,yaw=0},
	Penguin={stride=1.6,bob=0.12,roll=0.2,pitch=0.04,yaw=0.05},
	Crocodile={stride=5,bob=0.0,roll=0.0,pitch=0.0,yaw=0.12},
}
local agents={}
local function setup(m)
	if agents[m] or not m:IsA("Model") or not m:GetAttribute("Species") then return end
	local A={model=m,species=m:GetAttribute("Species"),rigged=m:FindFirstChild("AnimationController")~=nil,nextUpd=0,px=0,pz=0}
	A.style=STYLES[A.species]
	agents[m]=A
	local function load()
		local js=m:GetAttribute("PlanJson"); if not js then return end
		local ok,p=pcall(HS.JSONDecode,HS,js); if not ok then return end
		local nt=workspace:GetServerTimeNow()
		if A.plan and p.t0>nt+0.02 and A.plan.t0<nt then A.nextPlan=p; A.nextTl=PM.build(p) -- chained plan: starts when the current one ends
		else A.plan=p; A.tl=PM.build(p); A.nextPlan=nil end
		A.nextUpd=0
	end
	m:GetAttributeChangedSignal("PlanJson"):Connect(load); load()
end
for _,d in ipairs(Animals:GetDescendants()) do task.spawn(setup,d) end
Animals.DescendantAdded:Connect(function(d) task.defer(setup,d) end)

-- procedural "gestures" for unrigged models: clip -> function(tt,dur) -> pitch,yaw,roll,dy
local function env(tt,dur) local f=tt/math.max(dur,0.1); return math.min(1,f*5,(1-f)*5) end
local GEST={}
local function dip(amp) return function(tt,dur) local e=env(tt,dur); return -amp*e+0.02*sin(tt*2.3),0,0,-0.15*e end end
GEST.Drink=dip(0.2); GEST.Eat=dip(0.16); GEST.Graze=dip(0.16); GEST.LowerHeadEat=dip(0.2)
GEST.LookAround=function(tt,dur) return 0,0.45*sin(tt/dur*2*pi*1.5)*env(tt,dur),0,0 end
GEST.Idle=function(tt) return 0.012*sin(tt*1.7),0.02*sin(tt*0.6),0,0 end
GEST.Trumpet=function(tt,dur) local e=env(tt,dur); return -0.3*e,0.05*sin(tt*18)*e,0,0 end
GEST.Roar=function(tt,dur) local e=env(tt,dur); return -0.35*e,0.06*sin(tt*14)*e,0,0.2*e end
GEST.EarFlap=function(tt) return 0,0.05*sin(tt*5),0.03*sin(tt*5),0 end
GEST.TrunkMove=function(tt) return 0.04*sin(tt*1.6),0.1*sin(tt*0.9),0.02*sin(tt*1.2),0 end
GEST.HeadMove=function(tt) return 0.03*sin(tt*1.3),0.12*sin(tt*0.8),0,0 end
GEST.NeckMove=GEST.HeadMove
GEST.FlapWings=function(tt,dur) local e=env(tt,dur); return 0,0,0.16*sin(tt*22)*e,0.1*e*abs(sin(tt*11)) end
GEST.Huddle=function(tt) return 0.02,0,0,-0.05 end
GEST.Rest=function(tt) return 0.01*sin(tt*0.8),0,0,-0.35 end
GEST.Stand=GEST.Idle
GEST.OpenMouth=function(tt,dur) local e=env(tt,dur); return -0.06*e,0,0,0 end
GEST.Swim=function(tt) return 0.03*sin(tt*1.8),0,0.05*sin(tt*1.2),0.12*sin(tt*1.6) end
local function apply(A,t,camPos)
	if A.nextPlan and t>=A.nextPlan.t0 then A.plan,A.tl=A.nextPlan,A.nextTl; A.nextPlan=nil end
	local p,tl=A.plan,A.tl
	local x,y,z,yaw,clip,spd,kind,dist,tt,adur=PM.sample(p,tl,t-p.t0)
	local m=A.model
	local yOff=m:GetAttribute("YOff") or 0
	local cf=CFrame.new(x,y+yOff,z)*CFrame.Angles(0,yaw,0)*(m:GetAttribute("Rm") or CFrame.new())
	local st=A.style
	if st and (kind=="move" or kind=="turn") and A.moving~=false then
		local ph=dist/st.stride*2*pi
		if kind=="turn" then ph=t*6 end
		local amp=(kind=="move") and 1 or 0.5
		cf=cf*CFrame.new(0,abs(sin(ph))*st.bob*amp,0)*CFrame.Angles(sin(ph*2)*st.pitch*amp,sin(ph*0.5)*st.yaw*amp,sin(ph)*st.roll*amp)
	end
	if not A.rigged and kind=="act" then
		local g=GEST[clip~="" and clip or "Idle"]
		if g then
			local pt,yw,rl,dy=g(tt or 0,adur or 1)
			cf=cf*CFrame.new(0,dy,0)*CFrame.Angles(pt,yw,rl)
		end
	end
	if not A.rigged and kind=="move" and p.style=="slide" then
		cf=cf*CFrame.new(0,-0.55,0)*CFrame.Angles(-1.35,0,sin(dist*0.9)*0.05)
	elseif not A.rigged and kind=="move" and p.style=="swim" then
		cf=cf*CFrame.new(0,-0.3,0)*CFrame.Angles(-1.2+0.08*sin(t*3),0.06*sin(t*2),0)
	end
	if p.style=="fly" and kind=="move" then
		-- pitch with the climb/descent slope, bank into turns
		local x2,y2,z2,yaw2=PM.sample(p,tl,t-p.t0+0.2)
		local hd=((x2-x)^2+(z2-z)^2)^0.5
		local pitch=math.clamp(math.atan2(y2-y,math.max(hd,0.8)),-0.6,0.6)
		local roll=math.clamp(-PM.angdiff(yaw,yaw2)*1.4,-0.6,0.6)
		cf=cf*CFrame.Angles(pitch,0,roll)
	end
	if not (A.lastCF and A.lastCF:FuzzyEq(cf,0.002)) then A.lastCF=cf; m:PivotTo(cf) end -- skip static poses
	A.px,A.pz=x,z
	if A.rigged then
		if clip=="" or kind=="end" then clip=nil end
		if clip~=A.clip then A.clip=clip; m:SetAttribute("AnimState",clip) end
		if clip then
			local s=floor((spd or 1)*20+0.5)/20
			if s~=A.spd then A.spd=s; m:SetAttribute("AnimSpeed",s) end
		end
	end
end

local acc=0
RunService.Heartbeat:Connect(function(dt)
	local cam=workspace.CurrentCamera; if not cam then return end
	local cp=cam.CFrame.Position
	local t=workspace:GetServerTimeNow()
	local now=os.clock()
	for m,A in pairs(agents) do
		if m.Parent==nil then agents[m]=nil
		elseif A.plan then
			local d=((A.px-cp.X)^2+(A.pz-cp.Z)^2)^0.5
			if d==0 then d=0 end
			local every=d<260 and 0 or (d<520 and 0.4 or 1.5)
			if now>=A.nextUpd then
				A.nextUpd=now+every
				apply(A,t,cp)
			end
		end
	end
end)
