-- Info boards + photo flash (all client side; prompts are created by the server).
local Players=game:GetService("Players")
local PPS=game:GetService("ProximityPromptService")
local TweenService=game:GetService("TweenService")
local RS=game:GetService("ReplicatedStorage")
local Facts=require(RS:WaitForChild("ZooFacts"))
local gui=Instance.new("ScreenGui") gui.Name="ZooInfo" gui.ResetOnSpawn=false gui.DisplayOrder=6
gui.Parent=Players.LocalPlayer:WaitForChild("PlayerGui")

local panel=Instance.new("Frame") panel.Size=UDim2.fromOffset(340,230) panel.AnchorPoint=Vector2.new(0,0.5)
panel.Position=UDim2.new(0,16,0.5,0) panel.BackgroundColor3=Color3.fromRGB(24,46,40) panel.BackgroundTransparency=0.08 panel.Visible=false panel.Parent=gui
Instance.new("UICorner",panel).CornerRadius=UDim.new(0,12)
local st=Instance.new("UIStroke",panel) st.Color=Color3.fromRGB(255,200,60) st.Thickness=2
local title=Instance.new("TextLabel") title.Size=UDim2.new(1,-16,0,34) title.Position=UDim2.fromOffset(8,6) title.BackgroundTransparency=1
title.Font=Enum.Font.FredokaOne title.TextSize=24 title.TextColor3=Color3.fromRGB(255,215,90) title.TextXAlignment=Enum.TextXAlignment.Left title.Parent=panel
local meta=Instance.new("TextLabel") meta.Size=UDim2.new(1,-16,0,36) meta.Position=UDim2.fromOffset(8,40) meta.BackgroundTransparency=1
meta.Font=Enum.Font.GothamMedium meta.TextSize=13 meta.TextColor3=Color3.fromRGB(190,225,210) meta.TextXAlignment=Enum.TextXAlignment.Left meta.TextYAlignment=Enum.TextYAlignment.Top meta.TextWrapped=true meta.Parent=panel
local fact=Instance.new("TextLabel") fact.Size=UDim2.new(1,-16,0,100) fact.Position=UDim2.fromOffset(8,80) fact.BackgroundTransparency=1
fact.Font=Enum.Font.Gotham fact.TextSize=17 fact.TextColor3=Color3.new(1,1,1) fact.TextXAlignment=Enum.TextXAlignment.Left fact.TextYAlignment=Enum.TextYAlignment.Top fact.TextWrapped=true fact.Parent=panel
local nextB=Instance.new("TextButton") nextB.Size=UDim2.fromOffset(120,30) nextB.Position=UDim2.new(0,8,1,-38) nextB.Text="Next fact" nextB.Font=Enum.Font.GothamBold nextB.TextSize=15
nextB.BackgroundColor3=Color3.fromRGB(255,200,60) nextB.TextColor3=Color3.fromRGB(30,40,30) nextB.Parent=panel Instance.new("UICorner",nextB)
local closeB=Instance.new("TextButton") closeB.Size=UDim2.fromOffset(90,30) closeB.Position=UDim2.new(1,-98,1,-38) closeB.Text="Close" closeB.Font=Enum.Font.GothamBold closeB.TextSize=15
closeB.BackgroundColor3=Color3.fromRGB(70,100,90) closeB.TextColor3=Color3.new(1,1,1) closeB.Parent=panel Instance.new("UICorner",closeB)

local cur,idx,root
local function show()
	local d=Facts[cur] if not d then return end
	title.Text=d.title meta.Text="Diet: "..d.diet.."   |   Range: "..d.range
	fact.Text="Fun fact "..idx.."/"..#d.facts..": "..d.facts[idx]
end
nextB.Activated:Connect(function() if cur then idx=idx%#Facts[cur].facts+1 show() end end)
local function close() panel.Visible=false cur=nil end
closeB.Activated:Connect(close)
task.spawn(function() -- auto-close when walking away
	while true do task.wait(0.5)
		if cur and root then
			local ch=Players.LocalPlayer.Character local hrp=ch and ch:FindFirstChild("HumanoidRootPart")
			if not hrp or (hrp.Position-root).Magnitude>26 then close() end
		end
	end
end)

local flash=Instance.new("Frame") flash.Size=UDim2.fromScale(1,1) flash.BackgroundColor3=Color3.new(1,1,1) flash.BackgroundTransparency=1 flash.ZIndex=50 flash.Parent=gui

PPS.PromptTriggered:Connect(function(p,plr)
	if plr~=Players.LocalPlayer then return end
	local z=p:GetAttribute("ZooInfo")
	if z then
		cur=z idx=1 root=p.Parent and p.Parent.WorldPosition or nil
		show() panel.Visible=true
	elseif p:GetAttribute("ZooPhoto") then
		flash.BackgroundTransparency=0
		TweenService:Create(flash,TweenInfo.new(0.5),{BackgroundTransparency=1}):Play()
		local toast=Instance.new("TextLabel") toast.Size=UDim2.fromOffset(240,40) toast.AnchorPoint=Vector2.new(0.5,0) toast.Position=UDim2.new(0.5,0,0,70)
		toast.BackgroundColor3=Color3.fromRGB(24,46,40) toast.Text="Photo taken! \u{1F4F8} Say cheese" toast.Font=Enum.Font.GothamBold toast.TextSize=18 toast.TextColor3=Color3.new(1,1,1)
		toast.Parent=gui Instance.new("UICorner",toast) game:GetService("Debris"):AddItem(toast,2.2)
	end
end)
