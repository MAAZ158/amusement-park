local Core=require(script.Parent.Core)
local add,kp,sstep,addPose=Core.add,Core.kp,Core.sstep,Core.addPose
local sin,cos,pi,max=math.sin,math.cos,math.pi,math.max
local TAU=2*pi
local Q={}
local LEG={FL={"FL_Upper","FL_Lower","FL_Paw"},FR={"FR_Upper","FR_Lower","FR_Paw"},BL={"BL_Thigh","BL_Shin","BL_Paw"},BR={"BR_Thigh","BR_Shin","BR_Paw"}}
Q.WALK={BL=0,FL=0.25,BR=0.5,FR=0.75}
Q.GALLOP={FL=0.5,FR=0.6,BL=0,BR=0.1}
Q.TROT={FL=0,BR=0,FR=0.5,BL=0.5}
local function leg(P,key,th,amp,flex)
	local n=LEG[key]
	local up=amp*sin(th)
	local fl=flex*max(0,cos(th))
	add(P,n[1],up); add(P,n[2],-fl); add(P,n[3],-(up-fl)*0.7)
end
Q.leg=leg
local function chain(P,names,total,y,r)
	for _,nm in ipairs(names) do add(P,nm,total/#names,(y or 0)/#names,(r or 0)/#names) end
end
Q.chain=chain
local function tail(P,names,u,amp,lag,pitch,cyc)
	cyc=cyc or 1
	for i,nm in ipairs(names) do add(P,nm,(pitch or 0)+ (amp*0.25)*sin(TAU*cyc*u-i*lag+1),amp*sin(TAU*cyc*u-i*lag)) end
end
Q.tail=tail
-- cfg: neck={names}, tail={names}, amp, flex, dur, bob, roll, sway, spine, ph, hindMul, tailAmp, headBob
function Q.gait(cfg,g)
	return function(u)
		local P={}
		for key,ph in pairs(g.ph) do
			local hind=key:sub(1,1)=="B"
			leg(P,key,TAU*(u+ph),g.amp*(hind and (g.hindMul or 1) or 1),g.flex*(hind and (g.hindFlex or 1) or 1))
		end
		add(P,"Hips",(g.hipP or 0)*sin(TAU*2*u+(g.hipPh or 0)),0,g.roll*sin(TAU*u),0,g.bob*cos(TAU*2*u),0)
		add(P,"Spine",g.spine*sin(TAU*2*u+(g.spinePh or 1.2)),g.sway*sin(TAU*u+0.6),-g.roll*0.5*sin(TAU*u))
		chain(P,cfg.neck,(g.neckP or 2)*sin(TAU*2*u+(g.neckPh or 2)),-g.sway*0.8*sin(TAU*u+0.6))
		add(P,"Head",(g.headP or 2)*sin(TAU*2*u+(g.headPh or 2.6)))
		if cfg.tail then tail(P,cfg.tail,u,cfg.tailAmp or 10,0.7,0,1) end
		if g.extra then g.extra(P,u) end
		return P
	end
end
function Q.idle(cfg,breath,drift)
	breath=breath or 1; drift=drift or 1
	return function(u)
		local P={}
		add(P,"Spine",0.9*breath*sin(TAU*3*u),0.6*drift*sin(TAU*u+1))
		add(P,"Hips",0.3*breath*sin(TAU*3*u+0.4),0,0.8*drift*sin(TAU*u),0,0.03*breath*sin(TAU*3*u),0)
		chain(P,cfg.neck,-0.8*breath*sin(TAU*3*u+0.5)+1.5*drift*sin(TAU*2*u+1),5*drift*sin(TAU*u))
		add(P,"Head",2*drift*sin(TAU*2*u+2.2),4*drift*sin(TAU*u+0.5),1.2*drift*sin(TAU*u+2))
		if cfg.tail then tail(P,cfg.tail,u,(cfg.tailAmp or 10)*0.6,0.8,0,1) end
		if cfg.idleExtra then cfg.idleExtra(P,u) end
		return P
	end
end
function Q.look(cfg,amp)
	amp=amp or 42
	return function(u)
		local P={}
		local yaw=kp(u,{{0,0},{0.12,0},{0.3,amp},{0.46,amp},{0.62,-amp*0.9},{0.8,-amp*0.9},{0.92,0},{1,0}})
		local pit=kp(u,{{0,0},{0.3,3},{0.46,-4},{0.62,5},{0.8,-3},{1,0}})
		chain(P,cfg.neck,pit*0.4,yaw*0.4)
		add(P,"Head",pit*0.6,yaw*0.6,-yaw*0.05)
		add(P,"Spine",0,yaw*0.08)
		if cfg.tail then tail(P,cfg.tail,u,5,0.8,0,2) end
		return P
	end
end
function Q.tailswish(cfg)
	return function(u)
		local P={}
		tail(P,cfg.tail,u,cfg.tailSwish or 28,0.75,2,1)
		add(P,"Hips",0,1.5*sin(TAU*u+1.5)*0.5,0)
		add(P,"Head",0,2*sin(TAU*u+2))
		return P
	end
end
-- head-down feeding. depth = total neck pitch (negative = down)
function Q.graze(cfg,depth,headExtra,spineDip)
	return function(u)
		local P={}
		local d=kp(u,{{0,1},{0.1,1},{0.42,1},{0.52,0.22},{0.7,0.22},{0.84,1},{1,1}})
		local chew=sin(TAU*10*u)*(d>0.8 and 1 or 0.2)
		chain(P,cfg.neck,depth*d,6*sin(TAU*u)*d)
		add(P,"Head",(headExtra or -12)*d+chew*2.5,0,0)
		add(P,"Spine",(spineDip or 0)*d)
		if spineDip then add(P,"FL_Upper",-spineDip*d*0.8); add(P,"FR_Upper",-spineDip*d*0.8) end
		add(P,"Hips",0,0,0.8*sin(TAU*u))
		if cfg.tail then tail(P,cfg.tail,u,(cfg.tailAmp or 10)*0.8,0.8,0,2) end
		return P
	end
end
function Q.walk(cfg) return Q.gait(cfg,cfg.walk) end
return Q
