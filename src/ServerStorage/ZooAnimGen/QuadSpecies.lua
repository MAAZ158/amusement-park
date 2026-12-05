local Core=require(script.Parent.Core); local Q=require(script.Parent.Quads)
local add,kp,sstep,addPose,sym=Core.add,Core.kp,Core.sstep,Core.addPose,Core.sym
local sin,cos,pi,max=math.sin,math.cos,math.pi,math.max
local TAU=2*pi
local B=Core.build
local M={}
local function T3() return {"Tail1","Tail2","Tail3"} end

-- ===================== ZEBRA
local zeb={neck={"Neck"},tail=T3(),tailAmp=16,tailSwish=34,
 walk={ph=Q.WALK,amp=21,flex=28,hindMul=0.95,bob=0.06,roll=1.5,sway=2.5,spine=1.2,neckP=3,headP=3},
 run={ph=Q.GALLOP,amp=40,flex=56,hindMul=1.05,bob=0.26,roll=0.4,sway=1,spine=7,spinePh=1.6,neckP=8,headP=5,hipP=6,hipPh=0.4}}
function M.Zebra()
	local S="Zebra"
	B(S,"Walk",1.2,true,Q.gait(zeb,zeb.walk))
	B(S,"Run",0.52,true,Q.gait(zeb,zeb.run),{fps=30})
	B(S,"Idle",6,true,Q.idle(zeb))
	B(S,"Graze",9,true,Q.graze(zeb,-80,-20,-8))
	B(S,"LookAround",7,false,Q.look(zeb,50))
	B(S,"HeadToss",3,false,function(u)
		local P={}
		local e=kp(u,{{0,0},{0.15,0},{0.3,1},{0.45,-0.2},{0.6,1},{0.75,-0.1},{0.9,0},{1,0}})
		add(P,"Neck",14*e,12*sin(TAU*2*u)*e); add(P,"Head",16*e,-14*sin(TAU*2*u+1)*e)
		add(P,"Spine",-3*e); Q.tail(P,zeb.tail,u,30,0.7,0,2); return P end)
end
-- ===================== GIRAFFE
local gir={neck={"Neck1","Neck2","Neck3"},tail=T3(),tailAmp=14,tailSwish=30,
 walk={ph=Q.WALK,amp=14,flex=14,hindMul=1,bob=0.1,roll=1,sway=1.5,spine=1,neckP=7,neckPh=3.1,headP=4,hipP=1}}
function M.Giraffe()
	local S="Giraffe"
	B(S,"Walk",2.0,true,Q.gait(gir,gir.walk))
	B(S,"Idle",8,true,Q.idle(gir,1,1.2))
	B(S,"LookAround",9,false,Q.look(gir,60))
	B(S,"NeckMove",8,true,function(u)
		local P={}
		for i,n in ipairs({"Neck1","Neck2","Neck3"}) do
			add(P,n,7*sin(TAU*u-i*0.7),9*sin(TAU*2*u-i*0.9)) end
		add(P,"Head",5*sin(TAU*u-2.5),12*sin(TAU*2*u-2.5))
		Q.tail(P,gir.tail,u,12,0.8,0,2); return P end)
	B(S,"LowerHeadEat",10,true,Q.graze(gir,-95,-18,-14))
end
-- ===================== ELEPHANT
local TR={"Trunk1","Trunk2","Trunk3","Trunk4"}
local ele={neck={"Neck"},tail=T3(),tailAmp=10,tailSwish=22,
 walk={ph=Q.WALK,amp=12,flex=9,hindMul=1,bob=0.05,roll=1.8,sway=1.5,spine=0.8,neckP=1.5,headP=2,hipP=0.8,
  extra=function(P,u)
   for i,n in ipairs(TR) do add(P,n,5*sin(TAU*u-i*0.7),4*sin(TAU*u-i*0.7+1.6)) end
   add(P,"EarL",0,10*sin(TAU*u+0.5),0); add(P,"EarR",0,-10*sin(TAU*u+0.5),0) end}}
local function ears(P,u,a,cyc,ph)
	local s=sin(TAU*cyc*u+(ph or 0))
	add(P,"EarL",0,a*s,a*0.3*s); add(P,"EarR",0,-a*s,-a*0.3*s)
end
local function trunk(P,u,pitch,sway,lag,cyc)
	for i,n in ipairs(TR) do add(P,n,pitch/4+(sway or 0)*sin(TAU*(cyc or 1)*u-i*(lag or 0.7)),(sway or 0)*0.8*sin(TAU*(cyc or 1)*u-i*(lag or 0.7)+1.4)) end
end
function M.Elephant()
	local S="Elephant"
	B(S,"Walk",1.9,true,Q.gait(ele,ele.walk))
	B(S,"Idle",8,true,function(u)
		local P=Q.idle(ele,1,0.8)(u)
		ears(P,u,7,2,0); trunk(P,u,0,6,0.8,1); return P end)
	B(S,"TrunkMove",6,true,function(u)
		local P=Q.idle(ele,1,0.6)(u)
		for i,n in ipairs(TR) do add(P,n,18*sin(TAU*u-i*0.8)+12,24*sin(TAU*2*u-i*0.9)) end
		ears(P,u,6,3,0); return P end)
	B(S,"EarFlap",2.4,true,function(u)
		local P=Q.idle(ele,1,0.5)(u); ears(P,u,26,3,0); return P end)
	B(S,"HeadMove",6,true,function(u)
		local P={}
		add(P,"Neck",3*sin(TAU*2*u),14*sin(TAU*u)); add(P,"Head",6*sin(TAU*2*u+1),12*sin(TAU*u+0.8))
		trunk(P,u,0,10,0.7,2); ears(P,u,8,2,1); Q.tail(P,ele.tail,u,10,0.8,0,1); add(P,"Spine",0,3*sin(TAU*u+0.5)); return P end)
	B(S,"Drink",8,true,function(u)
		local P={}
		local d=kp(u,{{0,0},{0.12,1},{0.4,1},{0.5,0.3},{0.62,0.3},{0.72,1},{0.92,1},{1,0}})
		local c=kp(u,{{0,0},{0.4,0},{0.5,1},{0.62,1},{0.72,0},{1,0}})
		add(P,"Neck",-10*d); add(P,"Head",-12*d)
		for i,n in ipairs(TR) do add(P,n,(14*d)+(-38*c)*(i<=2 and 1 or 1.4),0) end
		add(P,"Spine",-2*d); ears(P,u,4,3,0); Q.tail(P,ele.tail,u,8,0.8,0,2); return P end)
	B(S,"Eat",7,true,function(u)
		local P={}
		local g=kp(u,{{0,0},{0.2,1},{0.34,1},{0.55,-1},{0.72,-1},{0.86,0},{1,0}})
		local mouth=kp(u,{{0,0},{0.34,0},{0.5,1},{0.8,1},{1,0}})
		for i,n in ipairs(TR) do add(P,n,(g>0 and 20*g or 46*g)+0,6*sin(TAU*u-i*0.6)*0.5) end
		add(P,"Head",4*mouth*sin(TAU*8*u),0); add(P,"Neck",-3*max(g,0)); ears(P,u,5,3,0); return P end)
	B(S,"Trumpet",4.5,false,Core.timeline({{0,{}},{0.15,{}},{0.3,{Neck={16},Head={18},Spine={-4},Trunk1={34},Trunk2={36},Trunk3={34},Trunk4={30},FL_Upper={-8},FL_Lower={10},EarL={0,-30,-8},EarR={0,30,8}}},{0.75,{Neck={16},Head={18},Spine={-4},Trunk1={34},Trunk2={36},Trunk3={34},Trunk4={30},FL_Upper={-8},FL_Lower={10},EarL={0,-30,-8},EarR={0,30,8}}},{0.93,{}},{1,{}}},function(P,u)
		local env=kp(u,{{0,0},{0.28,0},{0.36,1},{0.72,1},{0.8,0},{1,0}})
		for i,n in ipairs(TR) do add(P,n,4*env*sin(TAU*9*u-i*0.5)) end
		add(P,"Head",3*env*sin(TAU*9*u)); add(P,"FR_Upper",-8*env); add(P,"FR_Lower",10*env)
		Q.tail(P,ele.tail,u,12*env,0.8,0,3) end))
end
-- ===================== POLAR BEAR
local pb={neck={"Neck"},tailAmp=0,
 walk={ph=Q.WALK,amp=20,flex=22,hindMul=1,bob=0.07,roll=4,sway=3,spine=1.4,neckP=3,headP=2.5,hipP=1.2},
 run={ph=Q.GALLOP,amp=34,flex=44,hindMul=1.05,bob=0.22,roll=1,sway=1.5,spine=7,spinePh=1.6,neckP=6,headP=4,hipP=5,hipPh=0.4}}
local PB_LIE=sym{Hips={4,0,0,0,-1.55,0.2},Spine={-4},Neck={6},Head={-8},FL_Upper={52},FL_Lower={-98},FL_Paw={40},BL_Thigh={78},BL_Shin={-105},BL_Paw={55}}
local PB_ROAR=sym{Hips={38,0,0,0,-0.4,1.0},Spine={-30},Neck={10},Head={14},FL_Upper={80},FL_Lower={-40},BL_Thigh={-34},BL_Shin={8},BL_Paw={34}}
function M.PolarBear()
	local S="PolarBear"
	B(S,"Walk",1.5,true,Q.gait(pb,pb.walk))
	B(S,"Run",0.62,true,Q.gait(pb,pb.run),{fps=30})
	B(S,"Idle",7,true,Q.idle(pb,1.2,1))
	B(S,"LookAround",8,false,Q.look(pb,50))
	B(S,"Rest",9,true,Core.timeline({{0,PB_LIE},{1,PB_LIE}},function(P,u)
		add(P,"Spine",1.3*sin(TAU*3*u)); add(P,"Neck",-1*sin(TAU*3*u+0.4)); add(P,"Head",1.5*sin(TAU*u),4*sin(TAU*u+1)) end))
	B(S,"LieDown",3.5,false,Core.timeline({{0,{}},{0.2,{}},{0.9,PB_LIE},{1,PB_LIE}},function() end))
	B(S,"GetUp",3,false,Core.timeline({{0,PB_LIE},{0.25,PB_LIE},{1,{}}},function() end))
	B(S,"Roar",3.6,false,Core.timeline({{0,{}},{0.1,{}},{0.32,PB_ROAR},{0.78,PB_ROAR},{0.95,{}},{1,{}}},function(P,u)
		local env=kp(u,{{0,0},{0.3,0},{0.38,1},{0.74,1},{0.82,0},{1,0}})
		add(P,"Head",5*env*sin(TAU*9*u)); add(P,"Neck",2*env*sin(TAU*9*u+1)); add(P,"FL_Upper",-6*env*sin(TAU*3*u)); add(P,"FR_Upper",6*env*sin(TAU*3*u)) end))
	B(S,"Swim",1.6,true,function(u)
		local P={}
		for key,ph in pairs({FL=0,FR=0.5}) do Q.leg(P,key,TAU*(u+ph),42,52) end
		for key,ph in pairs({BL=0.25,BR=0.75}) do Q.leg(P,key,TAU*(u+ph),16,18) end
		add(P,"Hips",-6+2*sin(TAU*2*u),0,3*sin(TAU*u),0,0.12*sin(TAU*2*u),0)
		add(P,"Spine",3*sin(TAU*2*u+1),3*sin(TAU*u)); add(P,"Neck",8+2*sin(TAU*2*u+0.5)); add(P,"Head",4); return P end)
end
-- ===================== MONKEYS
local function monk(tailNames)
	return {neck={"Neck"},tail=tailNames,tailAmp=16,tailSwish=34,
	 walk={ph=Q.WALK,amp=28,flex=32,hindMul=1,bob=0.05,roll=2,sway=3,spine=2,neckP=3,headP=3,hipP=2},
	 run={ph=Q.GALLOP,amp=44,flex=52,hindMul=1.05,bob=0.16,roll=0.5,sway=1.5,spine=9,spinePh=1.6,neckP=6,headP=4,hipP=7,hipPh=0.4}}
end
local MSIT=sym{Hips={52,0,0,0,-0.75,0.4},Spine={-44},Neck={-8},Head={-2},BL_Thigh={58},BL_Shin={-84},BL_Paw={46},FL_Upper={12},FL_Lower={-26}}
local MCLIMB=sym{Hips={72,0,0,0,0.4,0},Spine={-4},Neck={-50},Head={-10}}
local function monkeyClips(S,cfg)
	B(S,"Walk",0.95,true,Q.gait(cfg,cfg.walk))
	B(S,"Run",0.46,true,Q.gait(cfg,cfg.run),{fps=30})
	B(S,"Idle",5,true,Q.idle(cfg,1.2,1.3))
	B(S,"SitDown",1.6,false,Core.timeline({{0,{}},{0.15,{}},{0.85,MSIT},{1,MSIT}},function(P,u) Q.tail(P,cfg.tail,u,8,0.8,0,1) end))
	B(S,"Sit",6,true,Core.timeline({{0,MSIT},{1,MSIT}},function(P,u)
		add(P,"Spine",1*sin(TAU*3*u)); add(P,"Head",2*sin(TAU*2*u+1),9*sin(TAU*u)); add(P,"Neck",0,5*sin(TAU*u)); Q.tail(P,cfg.tail,u,10,0.8,0,1) end))
	B(S,"Eat",4,true,Core.timeline({{0,MSIT},{1,MSIT}},function(P,u)
		local c=0.5+0.5*sin(TAU*4*u-1.57)
		add(P,"FL_Upper",62*c); add(P,"FL_Lower",-96*c); add(P,"FR_Upper",58*c*0.9); add(P,"FR_Lower",-92*c)
		add(P,"Head",-4*c+3*sin(TAU*12*u)*c); add(P,"Neck",-3*c); Q.tail(P,cfg.tail,u,8,0.8,0,1) end))
	B(S,"Scratch",4,true,Core.timeline({{0,MSIT},{1,MSIT}},function(P,u)
		local c=kp(u,{{0,0},{0.1,1},{0.9,1},{1,0}})
		local sc=sin(TAU*8*u)
		add(P,"FL_Upper",110*c+8*sc*c); add(P,"FL_Lower",-130*c-14*sc*c); add(P,"FL_Paw",20*c)
		add(P,"Head",0,-10*c+4*sc*c,6*c); add(P,"Spine",0,6*c); Q.tail(P,cfg.tail,u,8,0.8,0,1) end))
	B(S,"Jump",1.3,false,function(u)
		local P={}
		local crouch=kp(u,{{0,0},{0.22,1},{0.3,1},{0.4,-0.7},{0.82,-0.7},{0.9,0.6},{1,0}})
		local air=math.sin(math.pi*math.clamp((u-0.34)/0.5,0,1))
		add(P,"Hips",12*crouch+(-10)*air*0,0,0,0,-0.45*crouch+1.8*air,-0.3*air)
		add(P,"Spine",-6*crouch); add(P,"Neck",4*crouch,0); add(P,"Head",-6*crouch)
		for _,k in ipairs({"FL","FR"}) do add(P,k.."_Upper",-30*crouch+(crouch<0 and 70 or 0)*-crouch*-1*0); add(P,k.."_Lower",30*crouch) end
		for _,k in ipairs({"BL","BR"}) do add(P,k.."_Thigh",42*crouch); add(P,k.."_Shin",-64*crouch); add(P,k.."_Paw",24*crouch) end
		for _,k in ipairs({"FL","FR"}) do add(P,k.."_Upper",-40*math.max(0,-crouch)*-1*-1) end
		Q.tail(P,cfg.tail,u,10,0.8,10*air,1); return P end)
	B(S,"Climb",1.1,true,Core.timeline({{0,MCLIMB},{1,MCLIMB}},function(P,u)
		for key,ph in pairs({FL=0,FR=0.5}) do
			local s=sin(TAU*(u+ph))
			add(P,key.."_Upper",125+45*s); add(P,key.."_Lower",-20-35*math.max(0,-s)) end
		for key,ph in pairs({BL=0.5,BR=0}) do
			local s=sin(TAU*(u+ph))
			add(P,key.."_Thigh",-60+28*s); add(P,key.."_Shin",-30*math.max(0,s)-10) end
		add(P,"Hips",0,0,3*sin(TAU*u),0,0.15*sin(TAU*2*u),0); add(P,"Spine",0,0,-3*sin(TAU*u)); Q.tail(P,cfg.tail,u,14,0.8,0,1) end))
	B(S,"Hang",3.2,true,Core.timeline({{0,{}},{1,{}}},function(P,u)
		add(P,"Hips",76,0,3*sin(TAU*u),0,0,0); add(P,"Spine",-4,0,0); add(P,"Neck",-52,0,0); add(P,"Head",-14,0,0)
		for _,key in ipairs({"FL","FR"}) do add(P,key.."_Upper",168+3*sin(TAU*u)); add(P,key.."_Lower",-6) end
		for _,key in ipairs({"BL","BR"}) do add(P,key.."_Thigh",-70+6*sin(TAU*u+1)); add(P,key.."_Shin",-20); add(P,key.."_Paw",10) end
		Q.tail(P,cfg.tail,u,18,0.7,-10,1) end))
	B(S,"Brachiate",1.2,true,Core.timeline({{0,{}},{1,{}}},function(P,u)
		local s1=sin(TAU*u)
		add(P,"Hips",76+9*sin(TAU*u+0.6),4*s1,5*s1,0,0,0); add(P,"Spine",-4,0,0); add(P,"Neck",-52,0,0); add(P,"Head",-14,2*s1,0)
		add(P,"FL_Upper",168+16*s1); add(P,"FL_Lower",-6-26*math.max(0,s1))
		add(P,"FR_Upper",168-16*s1); add(P,"FR_Lower",-6-26*math.max(0,-s1))
		for _,key in ipairs({"BL","BR"}) do add(P,key.."_Thigh",-70+14*sin(TAU*u+1.3)); add(P,key.."_Shin",-20-8*sin(TAU*u+1.3)); add(P,key.."_Paw",10) end
		Q.tail(P,cfg.tail,u,22,0.7,-10,1) end))
	B(S,"Swing",2.4,true,Core.timeline({{0,{}},{1,{}}},function(P,u)
		local s1=sin(TAU*u)
		add(P,"Hips",76+20*s1,0,3*sin(TAU*u+1),0,0,0); add(P,"Spine",-4+4*s1,0,0); add(P,"Neck",-52,0,0); add(P,"Head",-14-5*s1,0,0)
		for _,key in ipairs({"FL","FR"}) do add(P,key.."_Upper",168); add(P,key.."_Lower",-6) end
		for _,key in ipairs({"BL","BR"}) do add(P,key.."_Thigh",-70-18*sin(TAU*u-0.8)); add(P,key.."_Shin",-20+14*sin(TAU*u-0.8)); add(P,key.."_Paw",10) end
		Q.tail(P,cfg.tail,u,16,0.7,-10+8*s1,1) end))
	B(S,"Yell",2.2,false,Core.timeline({{0,MSIT},{0.12,MSIT},{0.2,{}},{0.85,{}},{1,MSIT}},function(P,u)
		local c=kp(u,{{0,0},{0.12,0},{0.25,1},{0.8,1},{0.95,0},{1,0}})
		local sh=sin(TAU*9*u)
		add(P,"Hips",-18*c,0,0,0,0.25*c,0); add(P,"Spine",-10*c); add(P,"Neck",-26*c+3*sh*c); add(P,"Head",-22*c+4*sh*c)
		for _,key in ipairs({"FL","FR"}) do add(P,key.."_Upper",-70*c+12*sh*c); add(P,key.."_Lower",-40*c) end
		Q.tail(P,cfg.tail,u,24*c,0.8,6*c,3) end))
end
function M.MonkeyCapuchin() monkeyClips("MonkeyCapuchin",monk({"Tail1","Tail2","Tail3","Tail4"})) end
function M.MonkeyMandrill() monkeyClips("MonkeyMandrill",monk({"Tail1","Tail2"})) end
M.cfgs={Zebra=zeb,Giraffe=gir,Elephant=ele,PolarBear=pb}
return M
