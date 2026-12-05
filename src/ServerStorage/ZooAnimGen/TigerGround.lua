-- TigerGround: keeps the artist's tiger poses on the ground (their actions carry no pelvis-height motion).
-- clearance values from zoo_animals/anim/tiger_clearance.json (studs below each bone to its skin, rest pose)
local HS=game:GetService("HttpService")
local CLEAR=HS:JSONDecode('{"Pelvis":13.00759,"Spine":15.99666,"Spine1":13.77247,"Spine2":11.57849,"Neck":13.38826,"Head":11.89162,"Ponytail1":1.66915,"Bone01":9.80321,"L_UpperArm":7.9027,"L_Forearm":12.99058,"L_Hand":7.04247,"L_Finger0":3.12743,"R_UpperArm":11.93096,"R_Forearm":14.00496,"R_Hand":7.4184,"R_Finger0":3.70908,"L_Thigh":7.78674,"L_Calf":8.68841,"L_HorseLink":8.16382,"L_Foot":4.64347,"L_Toe0":2.06133,"R_Thigh":4.46447,"R_Calf":9.86158,"R_HorseLink":8.53681,"R_Foot":4.79806,"R_Toe0":2.895,"Tail":7.10979,"Tail1":6.86965,"Tail2":6.16163,"Tail3":0.5619}')
local LIMB={UpperArm=1,Forearm=1,Thigh=1,Calf=1,HorseLink=1,Tail=1,Tail1=1,Tail2=1,Tail3=1,Ponytail1=1,Bone01=1}
local PERFRAME={Attack=1,LieDown=1,GetUp=1,LieIdle=1,SitDown=1,SitIdle=1,Stretch=1}
local M={}
function M.run(lib)
	local rig=game.ServerStorage.ZooAnimalTemplates.Tiger:Clone(); rig.Parent=workspace
	local body=rig.Body
	local bones={} for _,d in ipairs(body:GetDescendants()) do if d:IsA("Bone") then bones[d.Name]=d end end
	local R={}
	for n,r in pairs(CLEAR) do local nm=n:gsub("^[LR]_",""); R[n]=r*0.1; if LIMB[nm] then R[n]=math.min(R[n],0.45) end end
	local function lowest()
		local m=1e9
		for n,b in pairs(bones) do if R[n] then m=math.min(m,b.TransformedWorldCFrame.Position.Y-body.Position.Y-R[n]) end end
		return m
	end
	for _,b in pairs(bones) do b.Transform=CFrame.new() end
	local GROUND=lowest()
	local rest=bones.Pelvis.CFrame.Rotation
	local report={}
	for _,c in ipairs(lib:GetChildren()) do
		if c:IsA("KeyframeSequence") and not c:GetAttribute("GroundLocked") then
			local kfs=c:GetKeyframes(); table.sort(kfs,function(a,b) return a.Time<b.Time end)
			local low={}
			for i,kf in ipairs(kfs) do
				for _,b in pairs(bones) do b.Transform=CFrame.new() end
				for _,p in ipairs(kf:GetDescendants()) do if p:IsA("Pose") and bones[p.Name] then bones[p.Name].Transform=p.CFrame end end
				low[i]=lowest()
			end
			local dy={}
			if PERFRAME[c.Name] then
				for i=1,#kfs do local s,n=0,0 for j=math.max(1,i-3),math.min(#kfs,i+3) do s+=low[j]; n+=1 end dy[i]=GROUND-s/n end
			else
				local mn=1e9 for i=1,#kfs do mn=math.min(mn,low[i]) end
				for i=1,#kfs do dy[i]=GROUND-mn end
			end
			for i,kf in ipairs(kfs) do
				for _,p in ipairs(kf:GetDescendants()) do
					if p:IsA("Pose") and p.Name=="Pelvis" then p.CFrame=CFrame.new(rest:Inverse()*Vector3.new(0,dy[i],0))*p.CFrame end
				end
			end
			c:SetAttribute("GroundLocked",true)
			local a,b=1e9,-1e9 for i=1,#dy do a=math.min(a,dy[i]); b=math.max(b,dy[i]) end
			table.insert(report,string.format("%s dy %.2f..%.2f",c.Name,a,b))
		end
	end
	rig:Destroy()
	return table.concat(report,"\n")
end
return M