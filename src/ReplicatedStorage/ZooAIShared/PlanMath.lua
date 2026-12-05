-- PlanMath (shared by server ZooAI and client ZooAnimalMover)
-- A plan is plain data: {t0,speed,yaw0,pts={{x,y,z},..},mclip,aspd,endYaw,acts={{clip,dur},..},turn}
-- pts[1] = start point.  Timeline: turn-in-place -> move along pts (eased) -> turn to endYaw -> acts in order.
-- clip "" means "ambient" (the client ZooAnimPlayer chooses idle-type clips).
local PM={}
local abs,atan2,sqrt,min,max,pi,floor=math.abs,math.atan2,math.sqrt,math.min,math.max,math.pi,math.floor
local ACC=0.7
local function angdiff(a,b) return (b-a+pi)%(2*pi)-pi end
local function heading(ax,az,bx,bz) return atan2(-(bx-ax),-(bz-az)) end
local function smooth(x) x=max(0,min(1,x)); return x*x*(3-2*x) end
PM.angdiff=angdiff; PM.heading=heading

function PM.build(p)
	local pts=p.pts; local n=#pts
	local turn=p.turn or 2.2
	local tl={segs={},cum={0},hd={},L=0}
	local t=0
	for i=1,n-1 do
		local a,b=pts[i],pts[i+1]
		local hx,hz=b[1]-a[1],b[3]-a[3]
		local d=sqrt(hx*hx+hz*hz+(b[2]-a[2])^2)
		tl.cum[i+1]=tl.cum[i]+d
		if hx*hx+hz*hz>0.0025 then tl.hd[i]=heading(a[1],a[3],b[1],b[3]) else tl.hd[i]=tl.hd[i-1] or p.yaw0 or 0 end
	end
	tl.L=tl.cum[n]
	local yaw=p.yaw0 or 0
	if n>=2 and tl.L>0.01 then
		local tt=abs(angdiff(yaw,tl.hd[1]))/turn
		if tt>0.05 then tl.segs[#tl.segs+1]={k="turn",t0=t,t1=t+tt,a=yaw,b=tl.hd[1],at=1}; t+=tt end
		local v=p.speed; local L=tl.L
		local tri=L<v*ACC
		local T=tri and 2*sqrt(L*ACC/v) or (L/v+ACC)
		tl.mv={v=v,L=L,T=T,tri=tri,a=v/ACC}
		tl.segs[#tl.segs+1]={k="move",t0=t,t1=t+T}; t+=T
		yaw=tl.hd[n-1]
	else
		n=1
	end
	tl.n=n
	if p.endYaw then
		local tt=abs(angdiff(yaw,p.endYaw))/turn
		if tt>0.05 then tl.segs[#tl.segs+1]={k="turn",t0=t,t1=t+tt,a=yaw,b=p.endYaw,at=n}; t+=tt end
		yaw=p.endYaw
	end
	tl.yawEnd=yaw
	for _,a in ipairs(p.acts or {}) do
		tl.segs[#tl.segs+1]={k="act",t0=t,t1=t+a[2],clip=a[1],spd=a[3]}; t+=a[2]
	end
	tl.total=t
	return tl
end

local function distAt(mv,tau)
	local v,a,L,T=mv.v,mv.a,mv.L,mv.T
	if tau<=0 then return 0 elseif tau>=T then return L end
	if mv.tri then
		local h=T/2
		if tau<h then return 0.5*a*tau*tau else local r=T-tau; return L-0.5*a*r*r end
	end
	local ta=v/a
	if tau<ta then return 0.5*a*tau*tau end
	if tau>T-ta then local r=T-tau; return L-0.5*a*r*r end
	return 0.5*v*ta+v*(tau-ta)
end

-- returns x,y,z,yaw,clip,spd,kind('move'|'turn'|'act'|'end'),dist
function PM.sample(p,tl,tau)
	local pts=p.pts; local n=tl.n
	local segs=tl.segs
	local last=pts[n]
	for i=1,#segs do
		local s=segs[i]
		if tau<s.t1 or i==#segs then
			if tau<s.t1 or true then
				if s.k=="turn" then
					local q=pts[s.at]
					if tau>=s.t1 then return q[1],q[2],q[3],s.b,p.mclip,0,"turn",0 end
					local f=smooth((tau-s.t0)/(s.t1-s.t0))
					return q[1],q[2],q[3],s.a+angdiff(s.a,s.b)*f,p.mclip,(p.aspd or 1)*0.6,"turn",0
				elseif s.k=="move" then
					if tau>=s.t1 then break end
					local d=distAt(tl.mv,tau-s.t0)
					local cum=tl.cum
					local k=1
					while k<n-1 and d>cum[k+1] do k+=1 end
					local a,b=pts[k],pts[k+1]
					local len=cum[k+1]-cum[k]
					local f=len>0 and (d-cum[k])/len or 0
					local yaw=tl.hd[k]
					if k>1 then
						local bl=smooth((d-cum[k])/3)
						yaw=tl.hd[k-1]+angdiff(tl.hd[k-1],tl.hd[k])*bl
					end
					return a[1]+(b[1]-a[1])*f,a[2]+(b[2]-a[2])*f,a[3]+(b[3]-a[3])*f,yaw,p.mclip,p.aspd or 1,"move",d
				else
					return last[1],last[2],last[3],tl.yawEnd,s.clip,s.spd or 1,"act",tl.L,tau-s.t0,s.t1-s.t0
				end
			end
		end
	end
	return last[1],last[2],last[3],tl.yawEnd,"",1,"end",tl.L
end
return PM
