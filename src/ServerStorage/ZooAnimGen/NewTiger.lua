local Core=require(script.Parent.Core)
local HS=game:GetService("HttpService")
local add,kp=Core.add,Core.kp
local M={}
local B=Core.build
function M.load(url)
	local d=HS:JSONDecode(HS:GetAsync(url or "http://127.0.0.1:8099/newtiger_actions.json"))
	M.data=d; return d
end
local function sampler(act,loop)
	local d=M.data; local frames=act.frames; local N=#frames; local fps=d.fps
	return function(u,t)
		local f=t*fps; local i0=math.floor(f+1e-6); local a=f-i0
		local function fi(i) if loop then return frames[(i%N)+1] else return frames[math.min(i,N-1)+1] end end
		local A,Bf=fi(i0),fi(i0+1)
		local P={}
		for _,b in ipairs(d.bones) do
			local qa,qb=A[b],Bf[b]
			local dot=qa[1]*qb[1]+qa[2]*qb[2]+qa[3]*qb[3]+qa[4]*qb[4]
			local sg=dot<0 and -1 or 1
			local x=qa[1]+(qb[1]*sg-qa[1])*a; local y=qa[2]+(qb[2]*sg-qa[2])*a
			local z=qa[3]+(qb[3]*sg-qa[3])*a; local w=qa[4]+(qb[4]*sg-qa[4])*a
			local l=math.sqrt(x*x+y*y+z*z+w*w)
			P[b]={0,0,0,0,0,0,q={x/l,y/l,z/l,w/l}}
		end
		return P
	end
end
M.sampler=sampler
-- supplied clips: name -> {action, loop}
local SRC={Walk={"Walk",true},WalkFast={"Walk Fast",true},Run={"Run",true},Attack={"Attack",false},Roar={"Howl",false},Eat={"Eat",true},LieIdle={"Idle_Lie Prone",true}}
function M.buildSupplied()
	local d=M.data
	for clip,s in pairs(SRC) do
		local act=d.actions[s[1]]; local N=#act.frames
		local dur=s[2] and N/d.fps or (N-1)/d.fps
		B("Tiger",clip,dur,s[2],sampler(act,s[2]),{fps=24})
	end
end
-- ===== procedural clips layered on the supplied standing pose
local sin,cos,pi,max=math.sin,math.cos,math.pi,math.max
local TAU=2*pi
local function frameQ(actName,idx)
	local fr=M.data.actions[actName].frames[idx or 1]
	local q={}
	for _,b in ipairs(M.data.bones) do q[b]=fr[b] end
	return q
end
local function nl(qa,qb,w)
	local dot=qa[1]*qb[1]+qa[2]*qb[2]+qa[3]*qb[3]+qa[4]*qb[4]
	local sg=dot<0 and -1 or 1
	local x=qa[1]+(qb[1]*sg-qa[1])*w; local y=qa[2]+(qb[2]*sg-qa[2])*w; local z=qa[3]+(qb[3]*sg-qa[3])*w; local wq=qa[4]+(qb[4]*sg-qa[4])*w
	local l=math.sqrt(x*x+y*y+z*z+wq*wq); return {x/l,y/l,z/l,wq/l}
end
-- baseFn(u,t) -> map bone->quat ; extra(P,u,t) adds euler deltas ; returns sampler
local function layered(baseFn,extra)
	return function(u,t)
		local bq=baseFn(u,t)
		local P={}
		for b,q in pairs(bq) do P[b]={0,0,0,0,0,0,q=q} end
		if extra then extra(P,u,t) end
		return P
	end
end
local TAIL={"Tail","Tail1","Tail2","Tail3"}
local function tail(P,u,amp,lag,pitch,cyc)
	for i,n in ipairs(TAIL) do add(P,n,(pitch or 0)+amp*0.25*sin(TAU*(cyc or 1)*u-i*lag+1),amp*sin(TAU*(cyc or 1)*u-i*lag)) end
end
local SPINE={"Spine","Spine1","Spine2"}
local function chain(P,names,pitch,yaw,roll)
	for _,n in ipairs(names) do add(P,n,(pitch or 0)/#names,(yaw or 0)/#names,(roll or 0)/#names) end
end
function M.buildProcedural()
	local stand=frameQ("Howl",1); local lie=frameQ("Idle_Lie Prone",1)
	local stFn=function() return stand end
	local liFn=function() return lie end
	-- poses (euler deltas on top of stand)
	local SIT={Pelvis={42,0,0,0,-1.25,0.9},Spine={-13},Spine1={-13},Spine2={-13},Neck={-3},Head={-3},
		L_Thigh={46},R_Thigh={46},L_Calf={-82},R_Calf={-82},L_Foot={40},R_Foot={40},L_UpperArm={-4},R_UpperArm={-4}}
	local STRETCH={Pelvis={-16,0,0,0,0.55,0},Spine={4},Spine1={4},Spine2={4},Neck={12},Head={-12},
		L_Clavicle={10},R_Clavicle={10},L_UpperArm={38},R_UpperArm={38},L_Forearm={-22},R_Forearm={-22},L_Thigh={10},R_Thigh={10}}
	local function applyPose(P,pose,w) Core.addPose(P,pose,w) end
	B("Tiger","Idle",6,true,layered(stFn,function(P,u)
		chain(P,SPINE,0.9*sin(TAU*3*u),0.6*sin(TAU*u+1)); add(P,"Pelvis",0.3*sin(TAU*3*u+0.4),0,0.8*sin(TAU*u),0,0.03*sin(TAU*3*u),0)
		add(P,"Neck",-0.8*sin(TAU*3*u+0.5)+1.5*sin(TAU*2*u+1),5*sin(TAU*u)); add(P,"Head",2*sin(TAU*2*u+2.2),4*sin(TAU*u+0.5),1.2*sin(TAU*u+2))
		tail(P,u,7,0.8,0,1) end))
	B("Tiger","LookAround",7,false,layered(stFn,function(P,u)
		local yaw=kp(u,{{0,0},{0.12,0},{0.3,46},{0.46,46},{0.62,-42},{0.8,-42},{0.92,0},{1,0}})
		local pit=kp(u,{{0,0},{0.3,3},{0.46,-4},{0.62,5},{0.8,-3},{1,0}})
		add(P,"Neck",pit*0.4,yaw*0.4); add(P,"Head",pit*0.6,yaw*0.6,-yaw*0.05); chain(P,SPINE,0,yaw*0.08); tail(P,u,5,0.8,0,2) end))
	B("Tiger","TailSwish",3,true,layered(stFn,function(P,u) tail(P,u,32,0.75,2,1); add(P,"Pelvis",0,0.8*sin(TAU*u+1.5)); add(P,"Head",0,2*sin(TAU*u+2)) end))
	B("Tiger","SitDown",2.4,false,layered(stFn,function(P,u)
		local w=kp(u,{{0,0},{0.2,0},{0.85,1},{1,1}}); applyPose(P,SIT,w); tail(P,u,6,0.8,0,1) end))
	B("Tiger","SitIdle",6,true,layered(stFn,function(P,u)
		applyPose(P,SIT,1); chain(P,SPINE,0.9*sin(TAU*3*u)); add(P,"Head",1.5*sin(TAU*2*u+1),6*sin(TAU*u)); add(P,"Neck",0,4*sin(TAU*u)); tail(P,u,10,0.8,5,1) end))
	local function mixFn(a,b,wf) return function(u,t) local w=wf(u); local q={} for bn,qa in pairs(a) do q[bn]=nl(qa,b[bn],w) end return q end end
	B("Tiger","LieDown",3.2,false,layered(mixFn(stand,lie,function(u) return kp(u,{{0,0},{0.15,0},{0.9,1},{1,1}}) end),function(P,u) tail(P,u,5,0.8,0,1) end))
	B("Tiger","GetUp",2.6,false,layered(mixFn(lie,stand,function(u) return kp(u,{{0,0},{0.25,0},{0.9,1},{1,1}}) end),function(P,u) tail(P,u,5,0.8,0,1) end))
	B("Tiger","Stretch",4.5,false,layered(stFn,function(P,u)
		local w=kp(u,{{0,0},{0.15,0},{0.38,1},{0.7,1},{0.9,0},{1,0}}); applyPose(P,STRETCH,w)
		chain(P,SPINE,0.8*w*sin(TAU*4*u)); tail(P,u,10*w,0.8,3*w,2) end))
end
return M
