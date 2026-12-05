-- ZooAnimPlayer: client-side playback of the zoo animal animation library.
-- * Registers every KeyframeSequence in ReplicatedStorage.ZooAnimations once (client-local ids).
-- * Animals beyond RANGE studs of the camera are paused (no animation cost); only the nearest MAXACTIVE animate.
-- * Ambient behaviour (idle/look/tail/etc.) is picked locally per animal with random timing & speed variation
--   so no two animals are in sync.  To drive an animal from a server AI later, set the Attributes
--   "AnimState" (clip name, e.g. "Walk") and optionally "AnimSpeed" (playback multiplier) on the animal Model;
--   clear AnimState (nil) to return to ambient behaviour.  Attributes replicate to every client.
local RS=game:GetService("ReplicatedStorage")
local KSP=game:GetService("KeyframeSequenceProvider")
local Lib=RS:WaitForChild("ZooAnimations")
local Manifest=require(Lib:WaitForChild("Manifest"))
local Animals=workspace:WaitForChild("Zoo"):WaitForChild("Animals")
local RANGE=210
local MAXACTIVE=34
local FADE=0.45
local rand=Random.new()

-- ambient tables: {clip, weight, minHold, maxHold}  (one-shot clips ignore hold)
-- {seq={...}} entries chain clips: strings or {clip,minHold,maxHold}
local AMB={
 TigerReal={{"Idle",5,6,14},{"Eat",1.5,6,10},{"Roar",0.8},{"LieIdle",1.4,16,30}},
 Tiger={{"Idle",5,6,14},{"LookAround",2},{"TailSwish",2,4,8},{"Stretch",1},{"Roar",0.4},{seq={"LieDown",{"LieIdle",18,40},"GetUp"},w=1.4}},
 Zebra={{"Idle",3,6,12},{"Graze",4,10,24},{"LookAround",1.5},{"HeadToss",0.8}},
 Giraffe={{"Idle",4,8,16},{"NeckMove",2,8,14},{"LookAround",1.5},{"LowerHeadEat",3,10,20}},
 Elephant={{"Idle",3,8,14},{"TrunkMove",2,6,12},{"EarFlap",1.5,4,8},{"HeadMove",1.5,6,10},{"Drink",1.2,8,16},{"Eat",2,8,16},{"Trumpet",0.4}},
 MonkeyCapuchin={{"Idle",3,4,9},{seq={"SitDown",{"Sit",5,10},{"Eat",6,12},{"Scratch",4,8},{"Sit",3,6}},w=3},{"Jump",0.6}},
 MonkeyMandrill={{"Idle",3,4,9},{seq={"SitDown",{"Sit",5,10},{"Eat",6,12},{"Scratch",4,8},{"Sit",3,6}},w=3},{"Jump",0.5}},
 Flamingo={{"StandOneLeg",5,10,22},{"Idle",2,5,10},{"NeckMove",2,6,12},{"Drink",2,7,14},{"WingFlap",0.6}},
 Penguin={{"Stand",5,6,14},{"LookAround",2},{"FlapWings",1},{"Huddle",2,6,12}},
 PolarBear={{"Idle",4,6,12},{"LookAround",2},{"Roar",0.5},{seq={"LieDown",{"Rest",18,40},"GetUp"},w=1.5}},
 Walrus={{"Idle",3,6,12},{"FlipperMove",2,5,9},{"Rest",3,14,30},{"HeadMove",2,6,10},{"LookAround",1}},
 Seal={{"Rest",3,12,28},{"FlipperMove",2,4,8},{"Idle",2,5,10},{"LookAround",1}},
 SeaLion={{"Idle",3,5,10},{"FlipperMove",2,4,8},{"Sit",3,8,16},{"LookAround",1.5}},
 Crocodile={{"Rest",5,10,26},{"LookAround",1.5},{"OpenMouth",0.8}},
 ParrotScarlet={{"Perch",4,5,10},{"HeadMove",3,5,5},{"WingFlap",1}},
 ParrotBlueGold={{"Perch",4,5,10},{"HeadMove",3,5,5},{"WingFlap",1}},
}
local WATER={Seal={{"Swim",6,8,16},{"Roll",1},{"Swim",3,6,10}},SeaLion={{"Swim",6,8,16},{"Roll",1}}}

-- register animations
local anims={} -- anims[species][clip]=Animation
for _,sf in ipairs(Lib:GetChildren()) do
	if sf:IsA("Folder") then
		anims[sf.Name]={}
		for _,ks in ipairs(sf:GetChildren()) do
			if ks:IsA("KeyframeSequence") then
				local a=Instance.new("Animation"); a.Name=ks.Name
				a.AnimationId=KSP:RegisterKeyframeSequence(ks)
				anims[sf.Name][ks.Name]=a
			end
		end
	end
end

local state={} -- model -> animal state
local function getTrack(A,clip)
	local t=A.tracks[clip]
	if t==nil then
		local a=anims[A.species] and anims[A.species][clip]
		if not a then A.tracks[clip]=false; return nil end
		t=A.animator:LoadAnimation(a); t.Priority=Enum.AnimationPriority.Action
		t.Looped=Manifest[A.species][clip].Loop
		A.tracks[clip]=t
	end
	return t or nil
end
local function play(A,clip,speedMul,startRandom)
	local t=getTrack(A,clip); if not t then return nil end
	if A.cur and A.cur~=t then A.cur:Stop(FADE) end
	local sp=(speedMul or 1)*A.speedVar
	if A.cur~=t or not t.IsPlaying then t:Play(FADE,1,sp) else t:AdjustSpeed(sp) end
	if startRandom and t.Looped and t.Length>0 then t.TimePosition=rand:NextNumber()*t.Length end
	A.cur=t; A.clip=clip
	return t
end
-- AI-controlled animals only fill short pauses here: no lying/sleep/loud one-shots, those are chosen by ZooAI
local AI_SKIP={LieIdle=true,Rest=true,Roar=true,Trumpet=true,Eat=true,Stretch=true,Jump=true}
local function pickAmbient(A)
	local list=A.water and WATER[A.species] or AMB[A.species]
	if not list then return end
	local ai=A.model:GetAttribute("AIControlled")
	local total=0
	for _,e in ipairs(list) do if e[1]~="seq" and not (ai and AI_SKIP[e[1]]) then total+=(e.w or e[2] or 1) end end
	local r=rand:NextNumber()*total
	for _,e in ipairs(list) do
		if e[1]~="seq" and not (ai and AI_SKIP[e[1]]) then
			r-=(e.w or e[2] or 1)
			if r<=0 then return e end
		end
	end
	return list[1]
end
local function startEntry(A,now,e)
	if e.seq then
		A.queue={}
		for i=2,#e.seq do table.insert(A.queue,e.seq[i]) end
		e=e.seq[1]
		if type(e)=="string" then e={e,1,3,3} else e={e[1],1,e[2],e[3]} end
	end
	local clip=e[1]
	local info=Manifest[A.species][clip]; if not info then A.nextAt=now+3 return end
	local t=play(A,clip,1,true)
	if not t then A.nextAt=now+3 return end
	local sp=A.speedVar
	if info.Loop then A.nextAt=now+rand:NextNumber(e[3] or 6,e[4] or 12)
	else A.nextAt=now+info.Duration/sp-FADE*0.5 end
end
local function nextStep(A,now)
	if A.queue and #A.queue>0 then
		local e=table.remove(A.queue,1)
		if type(e)=="string" then e={e,1,3,3} else e={e[1],1,e[2],e[3]} end
		startEntry(A,now,e)
	else
		local e=pickAmbient(A); if e then startEntry(A,now,e) end
	end
end
local function register(m)
	if state[m] or not m:IsA("Model") then return end
	local ac=m:FindFirstChild("AnimationController"); local sp=m:GetAttribute("Species")
	if not ac or not sp or not anims[sp] then return end
	local an=ac:FindFirstChildOfClass("Animator"); if not an then return end
	local body=m:FindFirstChild("Body")
	state[m]={model=m,species=sp,animator=an,tracks={},active=false,speedVar=rand:NextNumber(0.9,1.1),nextAt=0,queue={},
		water=(m:FindFirstAncestor("SealPool")~=nil or m:FindFirstAncestor("SeaLionPool")~=nil)}
end
for _,d in ipairs(Animals:GetDescendants()) do register(d) end
Animals.DescendantAdded:Connect(function(d) task.defer(register,d) end)

local function deactivate(A)
	A.active=false
	for _,t in pairs(A.tracks) do if t and t.IsPlaying then t:Stop(0.2) end end
	A.cur=nil; A.clip=nil; A.queue={}
end
local lastForced={}
local function update()
	local cam=workspace.CurrentCamera; if not cam then return end
	local cp=cam.CFrame.Position
	local arr={}
	for m,A in pairs(state) do
		if m.Parent==nil then state[m]=nil
		else
			local body=m:FindFirstChild("Body")
			if body then table.insert(arr,{A,(body.Position-cp).Magnitude}) end
		end
	end
	table.sort(arr,function(a,b) return a[2]<b[2] end)
	local now=os.clock()
	for i,it in ipairs(arr) do
		local A,d=it[1],it[2]
		local want=d<=RANGE and i<=MAXACTIVE
		if not want then
			if A.active then deactivate(A) end
		else
			if not A.active then A.active=true; A.nextAt=now+rand:NextNumber(0,2.5) end
			local forced=A.model:GetAttribute("AnimState")
			if forced and Manifest[A.species][forced] then
				local sp=A.model:GetAttribute("AnimSpeed") or 1
				if A.forced~=forced then A.forced=forced; A.queue={}; play(A,forced,sp,true) elseif A.cur then A.cur:AdjustSpeed(sp*A.speedVar) end
			else
				if A.forced then A.forced=nil; A.nextAt=0 end
				if now>=A.nextAt then nextStep(A,now) end
			end
		end
	end
end
task.spawn(function() while true do pcall(update); task.wait(0.35) end end)
