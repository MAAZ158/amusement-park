-- Zoo staff: keepers, caretakers, cleaners and guards walking simple routines.
-- Reuses ParkNPC (R15 builder + walk/idle/wave animations). Routines pause when no player is nearby.
local PathfindingService=game:GetService("PathfindingService")
local CS=game:GetService("CollectionService")
local Players=game:GetService("Players")
local SS=game:GetService("ServerStorage")
local RS=game:GetService("ReplicatedStorage")
local ParkNPC=require(SS:WaitForChild("ParkNPC"))
local Facts=require(RS:WaitForChild("ZooFacts"))
local notify=RS:WaitForChild("ParkNotify")
local zoo=workspace:WaitForChild("Zoo")
task.wait(3)
local folder=zoo:FindFirstChild("ZooStaff") or Instance.new("Folder") folder.Name="ZooStaff" folder.Parent=zoo
local rng=Random.new()
local function flat(v) return Vector3.new(v.X,0,v.Z) end
local function ground(p)
	local params=RaycastParams.new() params.FilterType=Enum.RaycastFilterType.Exclude params.FilterDescendantsInstances={folder}
	local hit=workspace:Raycast(Vector3.new(p.X,60,p.Z),Vector3.new(0,-120,0),params)
	return Vector3.new(p.X,hit and hit.Position.Y or p.Y,p.Z)
end
local function awake(root)
	for _,pl in ipairs(Players:GetPlayers()) do
		local c=pl.Character local r=c and c:FindFirstChild("HumanoidRootPart")
		if r and (r.Position-root.Position).Magnitude<420 then return true end
	end
	return false
end

-- ===== points of interest
local decks={} -- {pos=standing point, look=point toward the animals, name}
for _,f in ipairs({zoo.African,zoo.Arctic,zoo.Aquatic}) do
	for _,h in ipairs(f:GetChildren()) do
		local d=h:FindFirstChild("ViewingDeck") local sg=h:FindFirstChild("HabitatSign")
		if d and sg then
			local dir=flat(sg.Position-d.Position).Unit
			table.insert(decks,{pos=Vector3.new(d.Position.X-6,d.Position.Y+3,d.Position.Z)-dir*2,look=d.Position+dir*40,name=h.Name,h=h})
		end
	end
end
local function front(model,doorName)
	local door=model:FindFirstChild(doorName or "Door") local body=model:FindFirstChild("Body")
	local dir=flat(door.Position-body.Position).Unit
	return ground(door.Position+dir*5),door.Position+dir*20
end
local svc={}
for _,n in ipairs({"VetClinic","RangerHQ","GiftShop","ZooCafe","Restrooms","KeeperHut"}) do
	local m=zoo.Services:FindFirstChild(n)
	if m then local p,l=front(m) svc[n]={pos=p,look=l} end
end
local yardsF=zoo:FindFirstChild("MaintenanceYards")
if yardsF then for i,y in ipairs(yardsF:GetChildren()) do
	local pad=y:FindFirstChild("Pad")
	if pad then svc["Yard"..i]={pos=ground(pad.Position+Vector3.new(0,0,9)),look=pad.Position} end
end end
local entrancePost={pos=ground(Vector3.new(-262,0,-30)),look=Vector3.new(-300,10,-30)}
local plaza={pos=ground(Vector3.new(-400,0,-14)),look=Vector3.new(-400,10,0)}
local benches={}
for _,d in ipairs(zoo:GetDescendants()) do if d:IsA("Model") and d.Name=="Bench" then table.insert(benches,d) end end
local function feedStations()
	local t={}
	for _,a in ipairs(CS:GetTagged("FeedStation")) do
		table.insert(t,{pos=a.WorldPosition-Vector3.new(0,2,0)-Vector3.new(0,0,0),look=a.WorldPosition+Vector3.new(0,0,0)})
	end
	return t
end

-- ===== walking
local function walkTo(hum,root,target)
	local path=PathfindingService:CreatePath({AgentRadius=1.6,AgentHeight=5,AgentCanJump=false,WaypointSpacing=6,Costs={Water=math.huge}})
	local ok=pcall(path.ComputeAsync,path,root.Position,target)
	local points
	if ok and path.Status==Enum.PathStatus.Success then
		points={} for _,w in path:GetWaypoints() do table.insert(points,w.Position) end
	else points={target} end
	for _,p in points do
		if not hum.Parent or hum.Health<=0 then return false end
		hum:MoveTo(p)
		local start=os.clock()
		while (flat(root.Position)-flat(p)).Magnitude>2.4 do
			if os.clock()-start>6 then return false end
			task.wait(0.15)
		end
	end
	return true
end
local function face(root,point)
	local flatp=Vector3.new(point.X,root.Position.Y,point.Z)
	if (flatp-root.Position).Magnitude>0.1 then root.CFrame=CFrame.lookAt(root.Position,flatp) end
end
local function wait(root,t) -- sleeps in small steps so we can stop when nobody is around
	local e=os.clock()+t while os.clock()<e do task.wait(0.4) end
end

-- ===== looks
local function hat(model,color,kind)
	local head=model:FindFirstChild("Head") if not head then return end
	local sz=head.Size
	local function w(p,cf) p.CFrame=head.CFrame*cf p.Anchored=false p.CanCollide=false p.CanQuery=false p.CanTouch=false p.Massless=true
		local wc=Instance.new("WeldConstraint") wc.Part0=head wc.Part1=p wc.Parent=p p.Parent=model end
	local top=Instance.new("Part") top.Name="Hat" top.Shape=Enum.PartType.Ball top.Size=Vector3.new(sz.X*1.15,sz.Y*0.75,sz.Z*1.15) top.Color=color top.Material=Enum.Material.Fabric
	w(top,CFrame.new(0,sz.Y*0.33,0))
	local brim=Instance.new("Part") brim.Name="Hat" brim.Size=Vector3.new(sz.X*1.0,0.1,sz.Z*0.7) brim.Color=color brim.Material=Enum.Material.Fabric
	w(brim,CFrame.new(0,sz.Y*0.28,-sz.Z*0.65))
	if kind=="ranger" then brim.Size=Vector3.new(sz.X*1.9,0.1,sz.Z*1.9) w(brim,CFrame.new(0,sz.Y*0.28,0)) end
end
local function badge(model,color)
	local t=model:FindFirstChild("UpperTorso") if not t then return end
	local b=Instance.new("Part") b.Name="Badge" b.Size=Vector3.new(0.45,0.5,0.1) b.Color=color b.Material=Enum.Material.Neon
	b.CFrame=t.CFrame*CFrame.new(0.6,0.5,-0.52) b.Anchored=false b.CanCollide=false b.CanQuery=false b.CanTouch=false b.Massless=true
	local wc=Instance.new("WeldConstraint") wc.Part0=t wc.Part1=b wc.Parent=b b.Parent=model
	-- stripe across the chest = uniform
	local st=Instance.new("Part") st.Name="Stripe" st.Size=Vector3.new(2.06,0.3,1.03) st.Color=color st.Material=Enum.Material.SmoothPlastic
	st.CFrame=t.CFrame*CFrame.new(0,-0.45,0) st.Anchored=false st.CanCollide=false st.CanQuery=false st.CanTouch=false st.Massless=true
	local w2=Instance.new("WeldConstraint") w2.Part0=t w2.Part1=st w2.Parent=st st.Parent=model
end
local function tool(name,build)
	local t=Instance.new("Tool") t.Name=name t.CanBeDropped=false t.RequiresHandle=true
	build(t)
	return t
end
local function broom() return tool("Broom",function(t)
	local h=Instance.new("Part") h.Name="Handle" h.Size=Vector3.new(0.25,4,0.25) h.Color=Color3.fromRGB(150,110,60) h.Material=Enum.Material.Wood h.Parent=t
	local br=Instance.new("Part") br.Size=Vector3.new(1,0.9,0.5) br.Color=Color3.fromRGB(220,190,80) br.Massless=true br.CanCollide=false br.CFrame=h.CFrame*CFrame.new(0,-2,0) br.Parent=t
	local w=Instance.new("WeldConstraint") w.Part0=h w.Part1=br w.Parent=br
	t.Grip=CFrame.new(0,-0.4,0)*CFrame.Angles(0,0,0)
end) end
local function clipboard() return tool("Clipboard",function(t)
	local h=Instance.new("Part") h.Name="Handle" h.Size=Vector3.new(0.9,1.2,0.12) h.Color=Color3.fromRGB(240,240,235) h.Material=Enum.Material.SmoothPlastic h.Parent=t
	t.Grip=CFrame.new(0,0,0)*CFrame.Angles(math.rad(-90),0,0)
end) end
local function bucket() return tool("FeedBucket",function(t)
	local h=Instance.new("Part") h.Name="Handle" h.Size=Vector3.new(1,0.9,1) h.Shape=Enum.PartType.Cylinder h.Color=Color3.fromRGB(70,130,190) h.Material=Enum.Material.Metal h.Parent=t
	t.Grip=CFrame.new(0,0,0)*CFrame.Angles(0,0,math.rad(90))
end) end

local ROLES={
	Keeper={shirt=Color3.fromRGB(60,140,80),pants=Color3.fromRGB(190,170,120),hat=Color3.fromRGB(70,100,60),hatKind="ranger",badge=Color3.fromRGB(255,215,80),names={"Keeper Sam","Keeper Aisha","Keeper Leo"}},
	Caretaker={shirt=Color3.fromRGB(235,245,245),pants=Color3.fromRGB(50,110,120),hat=nil,badge=Color3.fromRGB(70,200,200),names={"Caretaker Maya","Caretaker Omar"}},
	Cleaner={shirt=Color3.fromRGB(255,150,40),pants=Color3.fromRGB(40,70,130),hat=Color3.fromRGB(255,150,40),badge=Color3.fromRGB(255,255,120),names={"Cleaner Ben","Cleaner Rosa"}},
	Guard={shirt=Color3.fromRGB(30,45,95),pants=Color3.fromRGB(25,25,35),hat=Color3.fromRGB(25,35,75),badge=Color3.fromRGB(230,230,240),names={"Guard Hassan","Guard Nina","Guard Tom"}},
}

local function spawn(role,i,home)
	local R=ROLES[role]
	local model,hum=ParkNPC.make({name=R.names[i],shirt=R.shirt,pants=R.pants,hair=role~="Guard" and role~="Cleaner" and role~="Keeper",rng=Random.new(role:byte()*100+i)})
	if not model then return end
	model:SetAttribute("ZooStaff",role)
	model:PivotTo(CFrame.new(home+Vector3.new(0,hum.HipHeight+1.5,0)))
	hum.WalkSpeed=rng:NextNumber(7,9)
	model.Parent=folder
	local root=model.HumanoidRootPart
	pcall(root.SetNetworkOwner,root,nil)
	local tracks=ParkNPC.animate(model)
	if R.hat then hat(model,R.hat,R.hatKind) end
	badge(model,R.badge)
	local held
	if role=="Cleaner" then held=broom() elseif role=="Caretaker" then held=bucket() elseif role=="Keeper" then held=clipboard() end
	if held then held.Parent=model end
	-- talk prompt
	local att=Instance.new("Attachment") att.Position=Vector3.new(0,0.5,0) att.Parent=root
	local pp=Instance.new("ProximityPrompt") pp.ActionText="Chat" pp.ObjectText=R.names[i] pp.MaxActivationDistance=9 pp.RequiresLineOfSight=false pp.KeyboardKeyCode=Enum.KeyCode.R pp.Exclusivity=Enum.ProximityPromptExclusivity.AlwaysShow
	pp.Parent=att
	pp.Triggered:Connect(function(pl)
		local keys={} for k,_ in pairs(Facts) do table.insert(keys,k) end
		local d=Facts[keys[math.random(#keys)]]
		local msg
		if role=="Guard" then msg=R.names[i]..": Welcome! Please stay on the paths and don't climb the fences."
		elseif role=="Cleaner" then msg=R.names[i]..": Thanks for keeping the zoo tidy - bins are by the benches!"
		else msg=R.names[i]..": Did you know? ("..d.title..") "..d.facts[math.random(#d.facts)] end
		notify:FireClient(pl,msg)
		face(root,pl.Character and pl.Character.HumanoidRootPart.Position or root.Position+root.CFrame.LookVector)
		if tracks.wave then tracks.wave:Play() end
	end)
	return {model=model,hum=hum,root=root,tracks=tracks,role=role,home=home,fails=0}
end

local function go(n,pt,lookAt)
	local ok=walkTo(n.hum,n.root,pt)
	if not ok then
		n.fails+=1
		if n.fails>=3 then n.fails=0 n.model:PivotTo(CFrame.new(n.home+Vector3.new(0,n.hum.HipHeight+1.5,0))) end
		return false
	end
	n.fails=0
	if lookAt then face(n.root,lookAt) end
	return true
end
local function pick(t) return t[rng:NextInteger(1,#t)] end

local routines={}
function routines.Keeper(n)
	local r=rng:NextNumber()
	if r<0.6 then
		local d=pick(decks)
		if go(n,d.pos,d.look) then
			local t=rng:NextNumber(7,14)
			if rng:NextNumber()<0.4 then n.tracks.wave:Play() end
			wait(n.root,t)
		end
	elseif r<0.85 then
		local st=feedStations()
		if #st>0 then local f=pick(st) if go(n,f.pos,f.look) then wait(n.root,rng:NextNumber(4,8)) end end
	else
		local sp=svc.Yard2 or svc.KeeperHut or svc.RangerHQ if sp and go(n,sp.pos,sp.look) then wait(n.root,rng:NextNumber(5,9)) end
	end
end
function routines.Caretaker(n)
	local r=rng:NextNumber()
	if r<0.45 then local d=pick(decks) if go(n,d.pos,d.look) then wait(n.root,rng:NextNumber(8,15)) end
	elseif r<0.8 then
		local st=feedStations()
		if #st>0 then local f=pick(st) if go(n,f.pos,f.look) then wait(n.root,rng:NextNumber(5,9)) end end
	else local sp=svc.VetClinic if sp and go(n,sp.pos,sp.look) then wait(n.root,rng:NextNumber(6,10)) end end
end
function routines.Cleaner(n)
	if #benches>0 and rng:NextNumber()<0.85 then
		local b=pick(benches) local bp=b:GetPivot().Position
		local near=ground(bp+Vector3.new(3,0,3))
		if go(n,near,bp) then
			-- sweep: short back-and-forth steps
			for i=1,4 do
				local off=n.root.CFrame.RightVector*(i%2==0 and -3 or 3)
				n.hum:MoveTo(n.root.Position+off) wait(n.root,0.9)
			end
			face(n.root,bp)
			wait(n.root,rng:NextNumber(2,4))
		end
	else local sp=(rng:NextNumber()<0.5 and (svc.Yard1 or svc.Yard2)) or svc.Restrooms if sp and go(n,sp.pos,sp.look) then wait(n.root,rng:NextNumber(4,8)) end end
end
function routines.Guard(n)
	local r=rng:NextNumber()
	local list={entrancePost,plaza,svc.GiftShop,svc.ZooCafe,svc.Restrooms}
	for _,d in ipairs(decks) do if rng:NextNumber()<0.35 then table.insert(list,d) end end
	local t=pick(list)
	if t and go(n,t.pos,t.look) then wait(n.root,rng:NextNumber(6,12)) end
end

local plan={{"Keeper",3},{"Caretaker",2},{"Cleaner",2},{"Guard",3}}
local starts={
	Keeper=function() return svc.KeeperHut and svc.KeeperHut.pos or plaza.pos end,
	Caretaker=function() return svc.VetClinic and svc.VetClinic.pos or plaza.pos end,
	Cleaner=function() return svc.Restrooms and svc.Restrooms.pos or plaza.pos end,
	Guard=function() return entrancePost.pos end,
}
for _,pr in ipairs(plan) do
	for i=1,pr[2] do
		local home=starts[pr[1]]()+Vector3.new(rng:NextNumber(-3,3),0,rng:NextNumber(-3,3))
		local n=spawn(pr[1],i,ground(home))
		if n then
			task.spawn(function()
				task.wait(rng:NextNumber(0,4))
				while n.model.Parent do
					if awake(n.root) then
						local ok,err=pcall(routines[n.role],n)
						if not ok then warn("staff routine",err) task.wait(2) end
					else task.wait(3) end
					task.wait(rng:NextNumber(0.5,2))
				end
			end)
		end
	end
end
