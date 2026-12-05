local Core=require(script.Parent.Core); local Q=require(script.Parent.Quads)
local add,kp,sstep,addPose,sym=Core.add,Core.kp,Core.sstep,Core.addPose,Core.sym
local sin,cos,pi,max,min=math.sin,math.cos,math.pi,math.max,math.min
local TAU=2*pi
local B=Core.build
local M={}
-- ===================== CROCODILE
local TL={"Tail1","Tail2","Tail3","Tail4","Tail5"}
local function limb(P,key,th,A,lift)
	local L=key:sub(2,2)=="L"; local sg=L and -1 or 1
	local fwd=sin(th)
	add(P,key.."_Upper",0,sg*A*fwd,sg*(-1)*lift*max(0,cos(th))*-1)
	add(P,key.."_Lower",-lift*0.8*max(0,cos(th)),0,0)
end
function M.Crocodile()
	local S="Crocodile"
	B(S,"Crawl",2.0,true,function(u)
		local P={}
		for key,ph in pairs({FL=0,BR=0.1,FR=0.5,BL=0.6}) do limb(P,key,TAU*(u+ph),24,22) end
		add(P,"Hips",0,9*sin(TAU*u+3.14),0,0,0.04*cos(TAU*2*u),0)
		add(P,"Spine",0,12*sin(TAU*u+0.2)); add(P,"Head",0,-14*sin(TAU*u-0.4),0)
		for i,n in ipairs(TL) do add(P,n,0,12*sin(TAU*u+3.14-i*0.55)) end
		return P end)
	B(S,"Swim",1.5,true,function(u)
		local P={}
		add(P,"Hips",0,6*sin(TAU*u+3.14)); add(P,"Spine",0,9*sin(TAU*u-0.6)); add(P,"Head",0,-9*sin(TAU*u-1.3))
		for i,n in ipairs(TL) do add(P,n,0,(14+4*i)*sin(TAU*u+3.14-i*0.75)) end
		for _,k in ipairs({"FL","BL"}) do add(P,k.."_Upper",0,50,-30); add(P,k.."_Lower",-10) end
		for _,k in ipairs({"FR","BR"}) do add(P,k.."_Upper",0,-50,30); add(P,k.."_Lower",-10) end
		add(P,"Hips",1.5*sin(TAU*2*u),0,0,0,0.06*sin(TAU*2*u),0); return P end)
	B(S,"Rest",8,true,function(u)
		local P={}
		add(P,"Spine",0.7*sin(TAU*3*u)); add(P,"Hips",0.5*sin(TAU*3*u+0.5))
		add(P,"Head",1*sin(TAU*u+1),3*sin(TAU*u))
		for i,n in ipairs(TL) do add(P,n,0,3*sin(TAU*u-i*0.5)) end
		return P end)
	B(S,"OpenMouth",4,false,function(u)
		local P={}
		local e=kp(u,{{0,0},{0.15,0},{0.3,1},{0.68,1},{0.74,-0.15},{0.82,0},{1,0}})
		add(P,"Head",24*e,0,0); add(P,"Spine",-3*e)
		add(P,"Head",3*e*sin(TAU*8*u))
		for i,n in ipairs(TL) do add(P,n,0,4*e*sin(TAU*u*2-i*0.5)) end
		return P end)
	B(S,"LookAround",6,false,function(u)
		local P={}
		local yaw=kp(u,{{0,0},{0.2,0},{0.4,26},{0.55,26},{0.75,-26},{0.88,0},{1,0}})
		add(P,"Head",0,yaw*0.7); add(P,"Spine",0,yaw*0.3); return P end)
end
-- ===================== FLAMINGO
function M.Flamingo()
	local S="Flamingo"
	local NECK={"Neck1","Neck2","Neck3","Neck4"}
	local TUCK=sym{LegL_Upper={52},LegL_Lower={-128},FootL={48}}
	-- one leg stand: left leg tucked
	local function oneLeg(P,w) Core.addPose(P,{LegL_Upper={52},LegL_Lower={-128},FootL={48}},w) end
	B(S,"StandOneLeg",8,true,function(u)
		local P={}
		oneLeg(P,1)
		add(P,"Body",1*sin(TAU*3*u),0,1.5*sin(TAU*u),0,0.02*sin(TAU*3*u),0)
		for i,n in ipairs(NECK) do add(P,n,1.2*sin(TAU*u-i*0.5)+0.6*sin(TAU*3*u),2.5*sin(TAU*u+i*0.3)) end
		add(P,"Head",2*sin(TAU*2*u+1),6*sin(TAU*u+0.8)); add(P,"WingL",0,0,1.5*sin(TAU*3*u)); add(P,"WingR",0,0,-1.5*sin(TAU*3*u))
		return P end)
	B(S,"Idle",6,true,function(u)
		local P={}
		add(P,"Body",1*sin(TAU*3*u),0,1*sin(TAU*u))
		for i,n in ipairs(NECK) do add(P,n,1.4*sin(TAU*u-i*0.5),3*sin(TAU*u+i*0.3)) end
		add(P,"Head",2*sin(TAU*2*u+1),5*sin(TAU*u+0.8)); return P end)
	B(S,"Walk",1.7,true,function(u)
		local P={}
		for key,ph in pairs({L=0,R=0.5}) do
			local th=TAU*(u+ph); local up=22*sin(th); local fl=46*max(0,cos(th))
			add(P,"Leg"..key.."_Upper",up); add(P,"Leg"..key.."_Lower",-fl-up*0.4); add(P,"Foot"..key,-(up-fl)*0.5+10*max(0,cos(th)))
		end
		add(P,"Body",2*sin(TAU*2*u+0.5),0,3*sin(TAU*u),0,0.12*cos(TAU*2*u),0)
		for i,n in ipairs(NECK) do add(P,n,-5*sin(TAU*2*u-i*0.5+1),0) end
		add(P,"Head",3*sin(TAU*2*u+1.5)); return P end)
	B(S,"NeckMove",6,true,function(u)
		local P={}
		oneLeg(P,0.0)
		for i,n in ipairs(NECK) do add(P,n,10*sin(TAU*u-i*0.8),16*sin(TAU*2*u-i*0.9)) end
		add(P,"Head",8*sin(TAU*u-3.2),22*sin(TAU*2*u-3.4)); add(P,"Body",0,2*sin(TAU*2*u)); return P end)
	B(S,"WingFlap",2.8,false,function(u)
		local P={}
		local env=kp(u,{{0,0},{0.1,1},{0.85,1},{1,0}})
		local fl=sin(TAU*4*u)
		local a=(40+30*fl)*env
		add(P,"WingL",0,0,-a-8*env); add(P,"WingR",0,0,a+8*env)
		add(P,"WingL",-8*env*cos(TAU*4*u)); add(P,"WingR",-8*env*cos(TAU*4*u))
		add(P,"Body",-4*env,0,0,0,0.15*env*sin(TAU*4*u+1.5),0)
		for i,n in ipairs(NECK) do add(P,n,5*env*sin(TAU*4*u-i*0.7)+3*env) end
		return P end)
	B(S,"Drink",7,true,function(u)
		local P={}
		local d=kp(u,{{0,0},{0.15,1},{0.5,1},{0.58,0.2},{0.68,0.2},{0.78,1},{1,0}})
		add(P,"Neck1",-58*d); add(P,"Neck2",-14*d); add(P,"Neck3",-12*d); add(P,"Neck4",-6*d)
		add(P,"Head",-24*d+3*sin(TAU*10*u)*d); add(P,"Body",-8*d)
		add(P,"LegL_Upper",4*d); add(P,"LegR_Upper",4*d)
		return P end)
end
-- ===================== PENGUIN
function M.Penguin()
	local S="Penguin"
	local function waddle(dur,amp,fam)
		return function(u)
			local P={}
			local s=sin(TAU*u)
			add(P,"Body",0,5*s*amp,13*s*amp,0,0.05*math.abs(cos(TAU*u)),0)
			add(P,"Head",1.5*sin(TAU*2*u),-4*s*amp,-9*s*amp)
			add(P,"Tail",0,-6*s*amp,0)
			add(P,"WingL",0,0,-16*amp-7*amp*s); add(P,"WingR",0,0,16*amp-7*amp*s)
			add(P,"FootL",26*amp*sin(TAU*u)); add(P,"FootR",26*amp*sin(TAU*u+pi))
			return P
		end
	end
	B(S,"Waddle",1.1,true,waddle(1.1,1))
	B(S,"WaddleFast",0.62,true,waddle(0.62,1.15))
	B(S,"Stand",6,true,function(u)
		local P={}
		add(P,"Body",0.8*sin(TAU*3*u),0,0.8*sin(TAU*u),0,0.02*sin(TAU*3*u),0)
		add(P,"Head",1.5*sin(TAU*2*u+1),6*sin(TAU*u+0.5),2*sin(TAU*u+2)); add(P,"WingL",0,0,-4+2*sin(TAU*3*u)); add(P,"WingR",0,0,4-2*sin(TAU*3*u))
		add(P,"Tail",0,3*sin(TAU*u)); return P end)
	B(S,"FlapWings",2.4,false,function(u)
		local P={}
		local env=kp(u,{{0,0},{0.1,1},{0.88,1},{1,0}})
		local a=(34+26*sin(TAU*5*u))*env
		add(P,"WingL",0,0,-a); add(P,"WingR",0,0,a)
		add(P,"Body",-5*env,0,0,0,0.05*env*sin(TAU*5*u+1.5),0); add(P,"Head",4*env)
		return P end)
	B(S,"BellySlide",1.6,true,function(u)
		local P={}
		add(P,"Body",-82,3*sin(TAU*u),0,0,-0.5,0.0)
		add(P,"Head",72+3*sin(TAU*2*u)); add(P,"Tail",10)
		add(P,"WingL",0,0,-8+3*sin(TAU*2*u)); add(P,"WingR",0,0,8-3*sin(TAU*2*u))
		add(P,"WingL",-70); add(P,"WingR",-70)
		add(P,"FootL",-62+4*sin(TAU*u)); add(P,"FootR",-62-4*sin(TAU*u)); return P end)
	B(S,"Swim",1.0,true,function(u)
		local P={}
		add(P,"Body",-82+4*sin(TAU*u+1),2*sin(TAU*u),0,0,0.1*sin(TAU*u+0.5),0)
		add(P,"Head",76); add(P,"Tail",14+6*sin(TAU*u))
		local a=-10+60*sin(TAU*u)
		add(P,"WingL",0,0,-a); add(P,"WingR",0,0,a)
		add(P,"WingL",-60); add(P,"WingR",-60)
		add(P,"FootL",-70+6*sin(TAU*u-1)); add(P,"FootR",-70+6*sin(TAU*u-1)); return P end)
	B(S,"Huddle",5,true,function(u)
		local P={}
		add(P,"Body",1*sin(TAU*3*u),3*sin(TAU*u),3*sin(TAU*u+0.5)); add(P,"Head",1+1*sin(TAU*3*u),3*sin(TAU*u+2),0)
		add(P,"WingL",0,0,-2); add(P,"WingR",0,0,2); add(P,"Tail",0,2*sin(TAU*u)); return P end)
	B(S,"LookAround",5,false,function(u)
		local P={}
		local yaw=kp(u,{{0,0},{0.15,0},{0.35,55},{0.5,55},{0.7,-55},{0.82,-55},{0.95,0},{1,0}})
		add(P,"Head",0,yaw,-yaw*0.1); add(P,"Body",0,yaw*0.15); return P end)
end
-- ===================== PARROTS
local function parrot(S)
	B(S,"Perch",6,true,function(u)
		local P={}
		add(P,"Body",1*sin(TAU*3*u),0,1.2*sin(TAU*u),0,0.02*sin(TAU*3*u),0)
		add(P,"Head",2*sin(TAU*2*u+1),3*sin(TAU*u+0.5),2*sin(TAU*u+2))
		add(P,"WingL",0,0,-2+1*sin(TAU*3*u)); add(P,"WingR",0,0,2-1*sin(TAU*3*u))
		Q.tail(P,{"Tail1","Tail2","Tail3"},u,3,0.6,0,1); return P end)
	B(S,"Fly",0.5,true,function(u)
		local P={}
		local s=sin(TAU*u)
		local a=36+44*s
		add(P,"Body",-52+3*sin(TAU*u+0.5),0,0,0,0.3*s,0)
		add(P,"Head",40)
		add(P,"WingL",-10*cos(TAU*u),0,-a); add(P,"WingR",-10*cos(TAU*u),0,a)
		for _,k in ipairs({"LegL","LegR"}) do add(P,k,-58) end
		add(P,"Tail1",10+5*sin(TAU*u-1)); add(P,"Tail2",8); add(P,"Tail3",6)
		return P end)
	B(S,"WingFlap",2.6,false,function(u)
		local P={}
		local env=kp(u,{{0,0},{0.1,1},{0.86,1},{1,0}})
		local s=sin(TAU*5*u)
		local a=(34+30*s)*env
		add(P,"WingL",-6*env*cos(TAU*5*u),0,-a); add(P,"WingR",-6*env*cos(TAU*5*u),0,a)
		add(P,"Body",-8*env,0,0,0,0.06*env*sin(TAU*5*u+1.5),0); add(P,"Head",6*env)
		Q.tail(P,{"Tail1","Tail2","Tail3"},u,4*env,0.5,6*env,5); return P end)
	B(S,"HeadMove",5,true,function(u)
		local P={}
		local y=kp(u,{{0,0},{0.1,40},{0.25,40},{0.35,-34},{0.5,-34},{0.6,0},{0.7,0},{0.78,24},{0.88,24},{1,0}})
		local r=kp(u,{{0,0},{0.1,-16},{0.25,-16},{0.35,18},{0.5,18},{0.6,0},{1,0}})
		local bob=sin(TAU*u*6)*kp(u,{{0,0},{0.62,0},{0.68,1},{0.78,1},{0.84,0},{1,0}})
		add(P,"Head",bob*8,y,r); add(P,"Body",0,y*0.1,0)
		Q.tail(P,{"Tail1","Tail2","Tail3"},u,3,0.6,0,1); return P end)
end
function M.ParrotScarlet() parrot("ParrotScarlet") end
function M.ParrotBlueGold() parrot("ParrotBlueGold") end
return M
