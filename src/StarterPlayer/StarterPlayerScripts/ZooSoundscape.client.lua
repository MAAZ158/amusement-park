-- Zoo soundscape (client only, zero network cost).
-- Animal calls: random intervals, only for animals near the camera, short slices of library recordings.
-- Ambience: looping 3D sources near water/waterfalls/aviary/arctic, faded in by distance (RollOff).
local Players=game:GetService("Players")
local CS=game:GetService("CollectionService")
local Debris=game:GetService("Debris")
local zoo=workspace:WaitForChild("Zoo")
local animals=zoo:WaitForChild("Animals")
local cam=workspace.CurrentCamera
local rng=Random.new()
local function id(n) return "rbxassetid://"..n end

-- species prefix -> config. clips={assetId,sliceSeconds} ; pitch range ; vol ; every={min,max} seconds ; hear=max camera distance
local CFG={
 Tiger={clips={{9120048719,2},{9120048710,3},{9120047974,2},{9120047949,3}},pitch={0.92,1.05},vol=1.5,every={25,70},hear=170,roll=140},
 MonkeyCapuchin={clips={{9116952116,3},{9119132544,4}},pitch={1.2,1.4},vol=0.9,every={10,28},hear=110,roll=90},
 MonkeyMandrill={clips={{9119132544,4},{9119132431,4},{9116952116,3}},pitch={0.8,0.95},vol=1.0,every={14,34},hear=120,roll=100},
 Elephant={clips={{9113175439,5},{9113171920,5},{9113172927,4}},pitch={0.88,1.0},vol=1.6,every={35,80},hear=200,roll=170},
 Penguin={clips={{107681596035862,1},{115189427584426,1}},pitch={1.1,1.5},vol=0.6,every={10,26},hear=80,roll=60},
 Flamingo={clips={{107681596035862,1},{5943406060,2}},pitch={0.7,0.9},vol=0.5,every={20,50},hear=90,roll=70},
 ParrotScarlet={clips={{9117238310,2},{9125615001,3}},pitch={1.05,1.35},vol=0.8,every={8,22},hear=110,roll=80},
 ParrotBlueGold={clips={{9117238310,2},{9125615001,3}},pitch={0.95,1.2},vol=0.8,every={9,24},hear=110,roll=80},
 PolarBear={clips={{9116287433,3},{9116287413,3}},pitch={0.55,0.7},vol=1.1,every={45,100},hear=130,roll=110},
 Walrus={clips={{9125919816,4},{9125919793,4}},pitch={0.55,0.7},vol=1.3,every={25,60},hear=130,roll=110},
 Seal={clips={{9125919816,3},{9125919781,3},{9125919673,3}},pitch={0.95,1.15},vol=0.9,every={18,45},hear=100,roll=80},
 SeaLion={clips={{85646833995606,4},{9125919611,3}},pitch={0.8,1.0},vol=1.1,every={14,36},hear=120,roll=100},
 Crocodile={clips={{9116287413,3}},pitch={0.4,0.5},vol=0.9,every={70,150},hear=90,roll=80},
 Zebra={clips={{86618141775037,2},{117237268224853,2}},pitch={1.2,1.4},vol=0.8,every={30,80},hear=110,roll=90},
}
-- group animals
local groups={} -- prefix -> {model,...}
local function addAnimal(m)
	if not m:IsA("Model") then return end
	local p=m.Name:match("^(%a+)_%d+$")
	if p and CFG[p] then groups[p]=groups[p] or {} table.insert(groups[p],m) end
end
for _,d in ipairs(animals:GetDescendants()) do if d:IsA("Model") then addAnimal(d) end end

local active=0
local MAXACTIVE=4
local nextT={}
for p,c in pairs(CFG) do nextT[p]=os.clock()+rng:NextNumber(3,c.every[2]) end
local function play(p,m)
	local c=CFG[p]
	local root=m:FindFirstChild("Body") or m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart")
	if not root then return end
	local clip=c.clips[rng:NextInteger(1,#c.clips)]
	local s=Instance.new("Sound")
	s.SoundId=id(clip[1]) s.Volume=c.vol*rng:NextNumber(0.8,1) s.RollOffMode=Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance=10 s.RollOffMaxDistance=c.roll
	local pi=Instance.new("PitchShiftSoundEffect") pi.Octave=rng:NextNumber(c.pitch[1],c.pitch[2]) pi.Parent=s
	s.Parent=root
	active+=1
	task.spawn(function()
		if not s.IsLoaded then local t=os.clock() while not s.IsLoaded and os.clock()-t<4 do task.wait(0.1) end end
		if s.IsLoaded and s.TimeLength>0 then
			local len=math.min(clip[2],s.TimeLength)
			if s.TimeLength>len+0.5 then s.TimePosition=rng:NextNumber(0,s.TimeLength-len) end
			s:Play()
			task.wait(len+0.2)
			s:Stop()
		end
		s:Destroy()
		active-=1
	end)
end

task.spawn(function()
	while true do
		task.wait(1)
		local cf=cam.CFrame.Position
		local now=os.clock()
		for p,list in pairs(groups) do
			if now>=nextT[p] then
				local c=CFG[p]
				nextT[p]=now+rng:NextNumber(c.every[1],c.every[2])
				if active<MAXACTIVE then
					local near={}
					for _,m in ipairs(list) do
						if m.Parent then
							local pv=m:GetPivot().Position
							if (pv-cf).Magnitude<c.hear then table.insert(near,m) end
						end
					end
					if #near>0 then play(p,near[rng:NextInteger(1,#near)]) else nextT[p]=now+rng:NextNumber(3,6) end
				end
			end
		end
	end
end)

-- ===== ambience
local amb=Instance.new("Folder") amb.Name="ZooAmbience" amb.Parent=workspace
local function src(name,pos,sid,vol,minD,maxD,pitch,random)
	local p=Instance.new("Part") p.Name=name p.Anchored=true p.CanCollide=false p.CanQuery=false p.CanTouch=false p.Transparency=1 p.Size=Vector3.new(1,1,1)
	p.Position=pos p.Parent=amb
	local s=Instance.new("Sound") s.SoundId=id(sid) s.Looped=true s.Volume=vol s.RollOffMode=Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance=minD s.RollOffMaxDistance=maxD s.PlaybackSpeed=pitch or 1 s.Parent=p
	if random then s.TimePosition=rng:NextNumber(0,random) end
	s:Play()
	return s
end
for _,w in ipairs(zoo.Aquatic.Waterfalls:GetChildren()) do
	if w.Name:find("^Waterfall") then src(w.Name,w.Position,9120552550,0.9,12,110,1,20) end
end
src("Fountain",Vector3.new(-400,10,0),9120557629,0.35,8,55,1,20)
src("AviaryBirds",Vector3.new(-635,26,0),9112802859,0.55,25,130,1,20)
src("SavannahBirds",Vector3.new(-520,20,-95),9112803021,0.28,30,150,1,20)
src("TropicBirds",Vector3.new(-690,20,-95),9112804576,0.3,25,110,1,20)
src("ArcticWind",Vector3.new(-600,22,95),9125742262,0.35,30,170,0.75,10)
src("SealPoolWater",Vector3.new(-367,6,80),9120552671,0.22,10,70,1,10)
src("SeaLionWater",Vector3.new(-423,6,80),9120552671,0.22,10,70,1.05,10)
src("WalrusWater",Vector3.new(-508,6,82),9120552671,0.22,10,70,0.95,10)
src("PenguinWater",Vector3.new(-593,6,82),9120552671,0.2,10,70,1.1,10)
