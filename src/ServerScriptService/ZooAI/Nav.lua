-- Nav: per-habitat walkability grid built once at startup (raycast ground/water + part-slab obstacle test),
-- flood-filled from each animal's home so animals can only reach cells inside their own enclosure/pool.
local Nav={}
Nav.__index=Nav
local CELL=2.5
Nav.CELL=CELL
local floor,sqrt,cos,sin,pi,ceil,max,min,abs=math.floor,math.sqrt,math.cos,math.sin,math.pi,math.ceil,math.max,math.min,math.abs
local Animals=workspace:WaitForChild("Zoo"):WaitForChild("Animals")
local RP=RaycastParams.new(); RP.FilterType=Enum.RaycastFilterType.Exclude; RP.FilterDescendantsInstances={Animals}; RP.IgnoreWater=false
local RPF=RaycastParams.new(); RPF.FilterType=Enum.RaycastFilterType.Exclude; RPF.FilterDescendantsInstances={Animals}; RPF.IgnoreWater=true
local OP=OverlapParams.new(); OP.FilterType=Enum.RaycastFilterType.Exclude; OP.FilterDescendantsInstances={Animals}

function Nav.groundAt(x,z,y0)
	local r=workspace:Raycast(Vector3.new(x,y0,z),Vector3.new(0,-90,0),RP)
	if not r then return nil end
	return r.Position.Y,(r.Material==Enum.Material.Water),r.Instance
end

-- home: Vector3 centre of the area; half: half-size in studs; gy0: reference ground height (for ray start)
function Nav.new(name,home,half,startY,refY,struct)
	local self=setmetatable({name=name,center=home,half=half,trees={}},Nav)
	local n=ceil(half*2/CELL)
	self.n=n; self.x0=home.X-half; self.z0=home.Z-half
	self.gy,self.water,self.blocked,self.fy={},{},{},{}
	local cnt=0
	for iz=0,n-1 do
		for ix=0,n-1 do
			local x=self.x0+(ix+0.5)*CELL; local z=self.z0+(iz+0.5)*CELL
			local idx=iz*n+ix+1
			local r=workspace:Raycast(Vector3.new(x,startY,z),Vector3.new(0,-90,0),RP)
			if r then
				self.gy[idx]=r.Position.Y; self.water[idx]=(r.Material==Enum.Material.Water)
				if self.water[idx] then local rf=workspace:Raycast(Vector3.new(x,startY,z),Vector3.new(0,-90,0),RPF); self.fy[idx]=rf and rf.Position.Y or r.Position.Y else self.fy[idx]=r.Position.Y end
				local parts=workspace:GetPartBoundsInBox(CFrame.new(x,refY+3,z),Vector3.new(CELL,4,CELL),OP)
				if #parts>0 then self.blocked[idx]=true end
				if r.Instance~=workspace.Terrain and abs(r.Position.Y-refY)>1.2 then self.blocked[idx]=true end
			else
				self.blocked[idx]=true; self.gy[idx]=startY
			end
			cnt+=1
			if cnt%300==0 then task.wait() end
		end
	end
	-- props (trees, rocks, bushes, posts...) are usually CanQuery=false, so mark them from the structure folder
	if struct then
		local nb=0
		for _,p in ipairs(struct:GetDescendants()) do
			if p:IsA("BasePart") then
				if p.Name=="Trunk" then self.trees[#self.trees+1]=Vector3.new(p.Position.X,p.Position.Y,p.Position.Z) end
				local cf,sz=p.CFrame,p.Size
				local x0,x1,z0,z1,y0,y1=1e9,-1e9,1e9,-1e9,1e9,-1e9
				for sx=-1,1,2 do for sy=-1,1,2 do for sz2=-1,1,2 do
					local c=cf*Vector3.new(sx*sz.X/2,sy*sz.Y/2,sz2*sz.Z/2)
					x0=min(x0,c.X); x1=max(x1,c.X); z0=min(z0,c.Z); z1=max(z1,c.Z); y0=min(y0,c.Y); y1=max(y1,c.Y)
				end end end
				if y1>=refY+0.8 and y0<=refY+5 and (x1-x0)*(z1-z0)<2500 and x1>self.x0 and x0<self.x0+n*CELL and z1>self.z0 and z0<self.z0+n*CELL then
					local ix0=floor((x0-0.5-self.x0)/CELL); local ix1=floor((x1+0.5-self.x0)/CELL)
					local iz0=floor((z0-0.5-self.z0)/CELL); local iz1=floor((z1+0.5-self.z0)/CELL)
					for iz=max(0,iz0),min(n-1,iz1) do for ix=max(0,ix0),min(n-1,ix1) do self.blocked[iz*n+ix+1]=true; nb+=1 end end
				end
			end
		end
	end
	self.reachCache={}; self.erCache={}
	return self
end

function Nav:cell(x,z)
	local ix=floor((x-self.x0)/CELL); local iz=floor((z-self.z0)/CELL)
	if ix<0 or iz<0 or ix>=self.n or iz>=self.n then return nil end
	return iz*self.n+ix+1,ix,iz
end
function Nav:world(ix,iz) return self.x0+(ix+0.5)*CELL,self.z0+(iz+0.5)*CELL end
function Nav:y(x,z,floor)
	local idx=self:cell(x,z); if not idx then return nil end
	if floor then return self.fy[idx] end
	return self.gy[idx]
end

local function nearWater(self,idx,rc)
	local n=self.n; local iz=(idx-1)//n; local ix=(idx-1)%n
	for dz=-rc,rc do for dx=-rc,rc do
		local jx,jz=ix+dx,iz+dz
		if jx>=0 and jz>=0 and jx<n and jz<n and self.water[jz*n+jx+1] and not self.blocked[jz*n+jx+1] then return true end
	end end
	return false
end
local function passable(self,idx,mode,homeY,shore)
	if self.blocked[idx] then return false end
	local w=self.water[idx]
	if mode=="land" then return (not w) and abs(self.gy[idx]-homeY)<=4
	elseif mode=="water" then return w
	else
		if w then return true end
		if abs(self.gy[idx]-homeY)>12 then return false end
		if shore then return nearWater(self,idx,ceil(shore/CELL)) end
		return true
	end
end

-- flood fill (4-neighbour) from the given world points; returns set of reachable cell indices
function Nav:reach(mode,homeY,seeds,shore)
	local key=mode..":"..tostring(shore or 0)
	if self.reachCache[key] then return self.reachCache[key],key end
	local set={}; local q={}; local qh=1
	local n=self.n
	for _,s in ipairs(seeds) do
		local idx,ix,iz=self:cell(s.X,s.Z)
		if idx then
			-- snap to nearest passable cell within 4 cells
			local best,bd
			for dz=-4,4 do for dx=-4,4 do
				local jx,jz=ix+dx,iz+dz
				if jx>=0 and jz>=0 and jx<n and jz<n then
					local j=jz*n+jx+1
					if passable(self,j,mode,homeY,shore) then local d=dx*dx+dz*dz; if not bd or d<bd then best,bd=j,d end end
				end
			end end
			if best and not set[best] then set[best]=true; q[#q+1]=best end
		end
	end
	while qh<=#q do
		local idx=q[qh]; qh+=1
		local iz=(idx-1)//n; local ix=(idx-1)%n
		for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}}) do
			local jx,jz=ix+d[1],iz+d[2]
			if jx>=0 and jz>=0 and jx<n and jz<n then
				local j=jz*n+jx+1
				if not set[j] and passable(self,j,mode,homeY,shore) then set[j]=true; q[#q+1]=j end
			end
		end
	end
	self.reachCache[key]=set; self.count=#q
	return set,key
end

-- eroded set: cells whose whole neighbourhood of radius r cells is reachable
function Nav:eroded(rk,rStuds)
	local rc=ceil(rStuds/CELL)
	local key=rk.."/"..rc
	if self.erCache[key] then return self.erCache[key] end
	local base=self.reachCache[rk]; local out={}; local n=self.n
	for idx in pairs(base) do
		local iz=(idx-1)//n; local ix=(idx-1)%n
		local ok=true
		for dz=-rc,rc do
			for dx=-rc,rc do
				if dx*dx+dz*dz<=rc*rc+1 then
					local jx,jz=ix+dx,iz+dz
					if jx<0 or jz<0 or jx>=n or jz>=n or not base[jz*n+jx+1] then ok=false break end
				end
			end
			if not ok then break end
		end
		if ok then out[idx]=true end
	end
	self.erCache[key]=out
	return out
end

-- cells in the eroded set that touch water, with the yaw that faces the water (for drinking / wading)
function Nav:shoreList(set)
	if self.shoreCache then return self.shoreCache end
	local out={}; local n=self.n
	for idx in pairs(set) do
		local iz=(idx-1)//n; local ix=(idx-1)%n
		if not self.water[idx] then
			local sx,sz,c=0,0,0
			for dz=-3,3 do for dx=-3,3 do
				local jx,jz=ix+dx,iz+dz
				if jx>=0 and jz>=0 and jx<n and jz<n and self.water[jz*n+jx+1] and not self.blocked[jz*n+jx+1] then sx+=dx; sz+=dz; c+=1 end
			end end
			if c>=3 then
				local x,z=self:world(ix,iz)
				out[#out+1]={x,z,math.atan2(-sx,-sz)}
			end
		end
	end
	self.shoreCache=out
	return out
end
function Nav:okPoint(set,x,z)
	local idx=self:cell(x,z)
	return idx~=nil and set[idx]==true
end
function Nav:segClear(set,ax,az,bx,bz)
	local dx,dz=bx-ax,bz-az; local d=sqrt(dx*dx+dz*dz)
	local steps=max(1,ceil(d/(CELL*0.6)))
	for i=0,steps do
		local f=i/steps
		if not self:okPoint(set,ax+dx*f,az+dz*f) then return false end
	end
	return true
end
function Nav:randomPoint(set,rng,cx,cz,dmin,dmax,tries)
	for _=1,tries or 14 do
		local a=rng:NextNumber(0,2*pi); local d=rng:NextNumber(dmin,dmax)
		local x,z=cx+cos(a)*d,cz+sin(a)*d
		if self:okPoint(set,x,z) then return x,z end
	end
	return nil
end
-- any reachable point anywhere in the area
function Nav:randomAnywhere(set,rng,tries)
	for _=1,tries or 20 do
		local x=self.x0+rng:NextNumber(0,self.n*CELL); local z=self.z0+rng:NextNumber(0,self.n*CELL)
		if self:okPoint(set,x,z) then return x,z end
	end
	return nil
end
-- straight path, or via one random intermediate point; returns list of {x,z} or nil
function Nav:nearestOk(set,x,z,maxD)
	local idx,ix,iz=self:cell(x,z); if not idx then return nil end
	local rc=ceil(maxD/CELL); local best,bd
	for dz=-rc,rc do for dx=-rc,rc do
		local jx,jz=ix+dx,iz+dz
		if jx>=0 and jz>=0 and jx<self.n and jz<self.n and set[jz*self.n+jx+1] then
			local d=dx*dx+dz*dz; if not bd or d<bd then bd=d; best={jx,jz} end
		end
	end end
	if not best then return nil end
	return self:world(best[1],best[2])
end
function Nav:path(set,rng,ax,az,bx,bz)
	if not self:okPoint(set,ax,az) then
		-- spawned inside/next to an obstacle: step out to the nearest free cell first
		local nx,nz=self:nearestOk(set,ax,az,14)
		if not nx then return nil end
		local rest=self:path(set,rng,nx,nz,bx,bz)
		if not rest then return nil end
		table.insert(rest,1,{ax,az})
		return rest
	end
	if self:segClear(set,ax,az,bx,bz) then return {{ax,az},{bx,bz}} end
	local d=sqrt((bx-ax)^2+(bz-az)^2)
	for _=1,10 do
		local mx,mz=self:randomPoint(set,rng,(ax+bx)/2,(az+bz)/2,0,max(12,d*0.7),6)
		if mx and self:segClear(set,ax,az,mx,mz) and self:segClear(set,mx,mz,bx,bz) then return {{ax,az},{mx,mz},{bx,bz}} end
	end
	return nil
end
return Nav
