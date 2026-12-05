-- Zoo visitor features: info-board prompts, feeding, photo spots, souvenir plush.
-- Info + photo are handled client-side (ZooVisitorClient); feeding/souvenirs are server-side.
local RS=game:GetService("ReplicatedStorage")
local CS=game:GetService("CollectionService")
local TweenService=game:GetService("TweenService")
local Players=game:GetService("Players")
local Facts=require(RS:WaitForChild("ZooFacts"))
local zoo=workspace:WaitForChild("Zoo")
local notify=RS:WaitForChild("ParkNotify")
local animals=zoo:WaitForChild("Animals")

local function flat(v) return Vector3.new(v.X,0,v.Z) end
local function habitats()
	local list={}
	for _,f in ipairs({zoo.African,zoo.Arctic,zoo.Aquatic}) do
		for _,h in ipairs(f:GetChildren()) do
			local deck=h:FindFirstChild("ViewingDeck")
			local sign=h:FindFirstChild("HabitatSign")
			if deck and sign and Facts[h.Name] then table.insert(list,{h=h,deck=deck,sign=sign}) end
		end
	end
	return list
end

local function animalFolder(name)
	for _,f in ipairs(animals:GetChildren()) do local a=f:FindFirstChild(name) if a then return a end end
end

local function prompt(parent,key,action,object,dist)
	local p=Instance.new("ProximityPrompt")
	p.KeyboardKeyCode=key p.ActionText=action p.ObjectText=object
	p.MaxActivationDistance=dist or 12 p.RequiresLineOfSight=false
	p.HoldDuration=0 p.Exclusivity=Enum.ProximityPromptExclusivity.AlwaysShow p.Parent=parent
	return p
end

local feedCool={}
local FOODCOL={Meat=Color3.fromRGB(190,70,70),Hay=Color3.fromRGB(220,200,110),Fish=Color3.fromRGB(150,190,220),
 Fruit=Color3.fromRGB(240,150,50),Shrimp=Color3.fromRGB(240,130,110),Clams=Color3.fromRGB(220,215,200),Seed=Color3.fromRGB(200,170,90),Leaves=Color3.fromRGB(90,170,70)}
local function foodColor(f)
	for k,c in pairs(FOODCOL) do if f:find(k) then return c end end
	return Color3.fromRGB(230,190,100)
end

local function feed(player,info)
	local char=player.Character local root=char and char:FindFirstChild("HumanoidRootPart")
	if not root then return end
	local t=os.clock()
	if feedCool[player] and t-feedCool[player]<5 then notify:FireClient(player,"The animals are still eating - wait a moment!") return end
	feedCool[player]=t
	local folder=animalFolder(info.h.Name)
	local best,bd
	if folder then for _,a in ipairs(folder:GetChildren()) do
		if a:IsA("Model") then local d=(a:GetPivot().Position-root.Position).Magnitude if not bd or d<bd then best,bd=a,d end end
	end end
	local data=Facts[info.h.Name]
	if not best or bd>140 then notify:FireClient(player,"No animals are close enough to feed right now.") return end
	local target=best:GetPivot().Position+Vector3.new(0,3,0)
	local ball=Instance.new("Part") ball.Shape=Enum.PartType.Ball ball.Size=Vector3.new(1,1,1)
	ball.Color=foodColor(data.food) ball.Material=Enum.Material.SmoothPlastic
	ball.Anchored=true ball.CanCollide=false ball.CanQuery=false ball.CanTouch=false
	ball.Position=root.Position+Vector3.new(0,2,0) ball.Parent=workspace
	local tw=TweenService:Create(ball,TweenInfo.new(math.clamp(bd/50,0.5,1.6),Enum.EasingStyle.Quad),{Position=target})
	tw:Play()
	tw.Completed:Connect(function()
		ball:Destroy()
		if not best.Parent then return end
		best:SetAttribute("FedAt",workspace:GetServerTimeNow())
		local part=best:FindFirstChildWhichIsA("BasePart")
		local bb=Instance.new("BillboardGui") bb.Size=UDim2.fromOffset(90,36) bb.StudsOffset=Vector3.new(0,5,0) bb.AlwaysOnTop=true bb.MaxDistance=120
		local l=Instance.new("TextLabel") l.Size=UDim2.fromScale(1,1) l.BackgroundTransparency=1 l.Text="Yum! \u{2665}" l.Font=Enum.Font.FredokaOne l.TextScaled=true
		l.TextColor3=Color3.fromRGB(255,120,150) l.TextStrokeTransparency=0.3 l.Parent=bb
		bb.Adornee=part bb.Parent=part
		game:GetService("Debris"):AddItem(bb,2.2)
	end)
	notify:FireClient(player,"You fed the "..data.title..": "..data.food.."!")
end

for _,info in ipairs(habitats()) do
	local deck=info.deck
	local dir=flat(info.sign.Position-deck.Position)
	dir=dir.Magnitude>0.1 and dir.Unit or Vector3.new(0,0,-1)
	local att=Instance.new("Attachment") att.Name="InfoPoint"
	att.Parent=deck
	att.WorldPosition=deck.Position+dir*5+Vector3.new(0,2.5,0)
	local ip=prompt(att,Enum.KeyCode.E,"Read info",Facts[info.h.Name].title,14)
	ip:SetAttribute("ZooInfo",info.h.Name)
	local fa=Instance.new("Attachment") fa.Name="FeedPoint"
	fa.Parent=deck
	fa.WorldPosition=deck.Position+dir*5+Vector3.new(0,2.5,0)+Vector3.new(-dir.Z,0,dir.X)*4
	CS:AddTag(fa,"FeedStation")
	local fp=prompt(fa,Enum.KeyCode.F,"Feed animals",Facts[info.h.Name].food,14)
	fp.Triggered:Connect(function(pl) feed(pl,info) end)
end
Players.PlayerRemoving:Connect(function(p) feedCool[p]=nil end)

-- ===== photo spots (client shows the flash)
local function photoSpot(pos,name,faceTo)
	local m=Instance.new("Model") m.Name="PhotoSpot_"..name
	local ring=Instance.new("Part") ring.Name="Ring" ring.Shape=Enum.PartType.Cylinder ring.Size=Vector3.new(0.3,7,7)
	ring.CFrame=CFrame.new(pos+Vector3.new(0,0.15,0))*CFrame.Angles(0,0,math.rad(90))
	ring.Anchored=true ring.CanCollide=false ring.Material=Enum.Material.Neon ring.Color=Color3.fromRGB(255,200,60) ring.Transparency=0.35 ring.Parent=m
	local post=Instance.new("Part") post.Name="Post" post.Size=Vector3.new(0.5,5,0.5) post.Anchored=true post.Material=Enum.Material.Wood post.Color=Color3.fromRGB(90,60,40)
	local back=pos+(faceTo and (-(flat(faceTo-pos)).Unit*3.2) or Vector3.new(3.2,0,0))
	post.Position=back+Vector3.new(0,2.5,0) post.Parent=m
	local board=Instance.new("Part") board.Name="Board" board.Size=Vector3.new(5,1.6,0.3) board.Anchored=true board.Material=Enum.Material.SmoothPlastic board.Color=Color3.fromRGB(35,120,90)
	board.CFrame=CFrame.lookAt(back+Vector3.new(0,5.2,0),back+Vector3.new(0,5.2,0)+(faceTo and flat(faceTo-pos) or Vector3.new(-1,0,0))) board.Parent=m
	for _,face in ipairs({Enum.NormalId.Front,Enum.NormalId.Back}) do
		local sg=Instance.new("SurfaceGui") sg.Face=face sg.SizingMode=Enum.SurfaceGuiSizingMode.PixelsPerStud sg.PixelsPerStud=40 sg.Parent=board
		local l=Instance.new("TextLabel") l.Size=UDim2.fromScale(1,1) l.BackgroundTransparency=1 l.Text="PHOTO SPOT"
		l.Font=Enum.Font.FredokaOne l.TextScaled=true l.TextColor3=Color3.new(1,1,1) l.Parent=sg
	end
	local att=Instance.new("Attachment") att.Position=Vector3.new(0,1.5,0) att.Parent=ring
	local p=prompt(att,Enum.KeyCode.E,"Take photo",name,8)
	p:SetAttribute("ZooPhoto",true)
	m.Parent=zoo
	return m
end
local function groundAt(p)
	local r=workspace:Raycast(Vector3.new(p.X,60,p.Z),Vector3.new(0,-120,0))
	return r and r.Position or p
end
local oldSpots=zoo:GetChildren() for _,c in ipairs(oldSpots) do if c.Name:sub(1,10)=="PhotoSpot_" then c:Destroy() end end
photoSpot(groundAt(Vector3.new(-400,0,-14)),"Fountain Plaza",Vector3.new(-400,9,0))
local function deckSpot(habitat,label)
	for _,info in ipairs(habitats()) do
		if info.h.Name==habitat then
			local d=info.deck local dir=flat(info.sign.Position-d.Position).Unit
			photoSpot(Vector3.new(d.Position.X+8,d.Position.Y+0.25,d.Position.Z),label,d.Position+dir*20)
		end
	end
end
deckSpot("TigerHabitat","Tiger Deck") deckSpot("ElephantHabitat","Elephant Deck") deckSpot("PolarBearHabitat","Polar Bear Deck") deckSpot("SeaLionPool","Sea Lion Deck")

-- ===== souvenir plush (free while the park is in free mode)
local PLUSH={{"Tiger Plush",Color3.fromRGB(240,150,40)},{"Zebra Plush",Color3.fromRGB(235,235,235)},{"Penguin Plush",Color3.fromRGB(40,45,60)},{"Polar Bear Plush",Color3.fromRGB(245,245,250)},{"Monkey Plush",Color3.fromRGB(140,95,60)},{"Elephant Plush",Color3.fromRGB(150,155,165)}}
local function plush(def)
	local t=Instance.new("Tool") t.Name=def[1] t.RequiresHandle=true t.CanBeDropped=true
	t.Grip=CFrame.new(0,-0.4,0)
	local h=Instance.new("Part") h.Name="Handle" h.Size=Vector3.new(1.4,1.4,1.4) h.Shape=Enum.PartType.Ball h.Color=def[2] h.Material=Enum.Material.Fabric h.Parent=t
	local function add(sz,off,col,shape)
		local p=Instance.new("Part") p.Size=sz p.Color=col or def[2] p.Material=Enum.Material.Fabric p.Massless=true p.CanCollide=false
		if shape then p.Shape=shape end
		p.CFrame=h.CFrame*CFrame.new(off) p.Parent=t
		local w=Instance.new("WeldConstraint") w.Part0=h w.Part1=p w.Parent=p
	end
	add(Vector3.new(1,1,1),Vector3.new(0,1.0,0),nil,Enum.PartType.Ball)
	add(Vector3.new(.4,.4,.4),Vector3.new(-.4,1.55,0),nil,Enum.PartType.Ball)
	add(Vector3.new(.4,.4,.4),Vector3.new(.4,1.55,0),nil,Enum.PartType.Ball)
	add(Vector3.new(.2,.2,.2),Vector3.new(-.22,1.1,-.45),Color3.new(0,0,0),Enum.PartType.Ball)
	add(Vector3.new(.2,.2,.2),Vector3.new(.22,1.1,-.45),Color3.new(0,0,0),Enum.PartType.Ball)
	return t
end
local shop=zoo.Services.GiftShop
local att=Instance.new("Attachment") att.Parent=shop.Door att.WorldPosition=Vector3.new(-300,11,-96)
local sp=prompt(att,Enum.KeyCode.E,"Get a free plush","Zoo Gift Shop",10)
sp.Triggered:Connect(function(pl)
	local bp=pl:FindFirstChildOfClass("Backpack") if not bp then return end
	local count=0 for _,c in ipairs(bp:GetChildren()) do if c.Name:find("Plush") then count+=1 end end
	if pl.Character then for _,c in ipairs(pl.Character:GetChildren()) do if c:IsA("Tool") and c.Name:find("Plush") then count+=1 end end end
	if count>=3 then notify:FireClient(pl,"You already carry 3 plush toys!") return end
	local def=PLUSH[math.random(#PLUSH)]
	plush(def).Parent=bp
	notify:FireClient(pl,"You got a "..def[1].."!")
end)
