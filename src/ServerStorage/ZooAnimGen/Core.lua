local Core={}
local D=math.rad
local RS=game:GetService("ReplicatedStorage")
local SS=game:GetService("ServerStorage")
function Core.sstep(x) x=math.clamp(x,0,1) return x*x*(3-2*x) end
function Core.kp(u,pts)
	if u<=pts[1][1] then return pts[1][2] end
	for i=2,#pts do local a,b=pts[i-1],pts[i]
		if u<=b[1] then local x=(u-a[1])/(b[1]-a[1]); x=x*x*(3-2*x); return a[2]+(b[2]-a[2])*x end
	end
	return pts[#pts][2]
end
function Core.add(P,b,p,y,r,dx,dy,dz)
	local v=P[b]; if not v then v={0,0,0,0,0,0}; P[b]=v end
	v[1]+=p or 0; v[2]+=y or 0; v[3]+=r or 0; v[4]+=dx or 0; v[5]+=dy or 0; v[6]+=dz or 0
end
function Core.addPose(P,pose,w)
	for b,t in pairs(pose) do Core.add(P,b,(t[1] or 0)*w,(t[2] or 0)*w,(t[3] or 0)*w,(t[4] or 0)*w,(t[5] or 0)*w,(t[6] or 0)*w) end
end
function Core.template(species) return SS.ZooAnimalTemplates[species] end
function Core.rest(tpl)
	local body=tpl.Body; local R={}
	local function walk(b) for _,c in ipairs(b:GetChildren()) do if c:IsA("Bone") then R[c.Name]=(body.CFrame:Inverse()*c.WorldCFrame).Rotation; walk(c) end end end
	walk(body); return R
end
function Core.legLen(tpl)
	local u=tpl:FindFirstChild("FL_Upper",true) or tpl:FindFirstChild("BL_Thigh",true); local p=tpl:FindFirstChild("FL_Paw",true) or tpl:FindFirstChild("BL_Paw",true)
	if u and p then return (u.WorldPosition-p.WorldPosition).Magnitude end
	return 2
end
-- fn(u,t)->P ; returns the KeyframeSequence
function Core.build(species,name,dur,loop,fn,opts)
	opts=opts or {}
	local tpl=Core.template(species); local R=Core.rest(tpl); local body=tpl.Body
	local ks=Instance.new("KeyframeSequence"); ks.Name=name; ks.Loop=loop
	ks.Priority=opts.priority or (loop and Enum.AnimationPriority.Movement or Enum.AnimationPriority.Action)
	local fps=opts.fps or 20
	local n=math.max(2,math.floor(dur*fps+0.5))
	for i=0,n do
		local t=dur*i/n; local u=i/n
		local P=fn(u,t)
		local kf=Instance.new("Keyframe"); kf.Time=t
		local root=Instance.new("Pose"); root.Name=body.Name; root.Weight=0
		local function mk(parent,bone)
			for _,c in ipairs(bone:GetChildren()) do if c:IsA("Bone") then
				local pose=Instance.new("Pose"); pose.Name=c.Name; pose.EasingStyle=Enum.PoseEasingStyle.Linear
				local v=P[c.Name]
				if v then
					local Rr=R[c.Name]
					local rot=CFrame.fromEulerAnglesYXZ(D(v[1]),D(v[2]),D(v[3]))
					if v.q then rot=rot*CFrame.new(0,0,0,v.q[1],v.q[2],v.q[3],v.q[4]) end
					local loc=Rr:Inverse()*rot*Rr
					local pos=Rr:Inverse()*Vector3.new(v[4],v[5],v[6])
					pose.CFrame=CFrame.new(pos)*loc
				end
				pose.Parent=parent
				mk(pose,c)
			end end
		end
		mk(root,body)
		root.Parent=kf; kf.Parent=ks
	end
	ks:SetAttribute("Species",species); ks:SetAttribute("Duration",dur); ks:SetAttribute("Loop",loop)
	local lib=RS:FindFirstChild("ZooAnimations") or Instance.new("Folder"); lib.Name="ZooAnimations"; lib.Parent=RS
	local sf=lib:FindFirstChild(species) or Instance.new("Folder"); sf.Name=species; sf.Parent=lib
	local old=sf:FindFirstChild(name); if old then old:Destroy() end
	ks.Parent=sf
	return ks
end
function Core.timeline(keys,extra)
	return function(u,t)
		local P={}
		local a,b
		for i=1,#keys do if u<=keys[i][1] then b=keys[i]; a=keys[math.max(1,i-1)]; break end end
		if not b then a=keys[#keys]; b=a end
		local w=0
		if a~=b and b[1]>a[1] then w=Core.sstep((u-a[1])/(b[1]-a[1])) end
		Core.addPose(P,a[2],1-w); Core.addPose(P,b[2],w)
		if extra then extra(P,u,t) end
		return P
	end
end
-- mirror helper: given pose with L entries, adds R copies
function Core.sym(pose)
	local o={}
	for k,v in pairs(pose) do
		o[k]=v
		local n=k:gsub("L_","R_"):gsub("L$","R")
		if n~=k and k:find("L") then
			local m={v[1],-(v[2] or 0),-(v[3] or 0),-(v[4] or 0),v[5] or 0,v[6] or 0}
			o[n]=m
		end
	end
	return o
end
return Core
