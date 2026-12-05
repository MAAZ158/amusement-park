local Core=require(script.Parent.Core); local Q=require(script.Parent.Quads)
local add,kp,sstep,addPose,sym=Core.add,Core.kp,Core.sstep,Core.addPose,Core.sym
local sin,cos,pi,max=math.sin,math.cos,math.pi,math.max
local TAU=2*pi
local B=Core.build
local M={}
-- per-species bone name maps
local SPEC={
 Seal={spine={"Hips","Spine1","Spine2"},neck={},head="Head",ff={"FlipperL_Upper","FlipperL_Tip","FlipperR_Upper","FlipperR_Tip"},rf={"RearL_Upper","RearL_Tip","RearR_Upper","RearR_Tip"},front=1,rear=1},
 SeaLion={spine={"Hips","Spine1","Spine2"},neck={"Neck"},head="Head",ff={"FlipperL_Upper","FlipperL_Tip","FlipperR_Upper","FlipperR_Tip"},rf={"RearL_Upper","RearL_Tip","RearR_Upper","RearR_Tip"},front=1.15,rear=0.8},
 Walrus={spine={"Hips","Spine"},neck={"Neck"},head="Head",ff={"FFlipperL_Upper","FFlipperL_Tip","FFlipperR_Upper","FFlipperR_Tip"},rf={"RFlipperL_Upper","RFlipperL_Tip","RFlipperR_Upper","RFlipperR_Tip"},front=0.9,rear=0.9},
}
local function wave(P,S,u,amp,lag,cyc,axis)
	-- axis "y" lateral yaw wave, "p" vertical pitch wave along spine
	local n=#S.spine
	for i,b in ipairs(S.spine) do
		local v=amp*(0.5+0.5*i/n)*sin(TAU*cyc*u-(i-1)*lag)
		if axis=="y" then add(P,b,0,v,0) else add(P,b,v,0,0) end
	end
	for i,b in ipairs(S.neck) do
		local v=amp*0.5*sin(TAU*cyc*u-(n+i-1)*lag)
		if axis=="y" then add(P,b,0,-v,0) else add(P,b,-v,0,0) end
	end
	local v=amp*0.4*sin(TAU*cyc*u-(n+#S.neck)*lag)
	if axis=="y" then add(P,S.head,0,-v,0) else add(P,S.head,-v,0,0) end
end
local function flipperPair(P,names,yawL,rollL,tipL,pitchL)
	-- names {Lup,Ltip,Rup,Rtip}; mirrored automatically
	add(P,names[1],pitchL or 0,yawL,rollL); add(P,names[2],0,tipL or 0,0)
	add(P,names[3],pitchL or 0,-yawL,-rollL); add(P,names[4],0,-(tipL or 0),0)
end
local function idleBase(S,u,breath)
	local P={}
	add(P,S.spine[1],breath*0.6*sin(TAU*3*u)); add(P,S.spine[2],breath*sin(TAU*3*u+0.4))
	add(P,S.head,1.5*sin(TAU*2*u+1),5*sin(TAU*u)); for _,n in ipairs(S.neck) do add(P,n,1*sin(TAU*2*u),3*sin(TAU*u)) end
	flipperPair(P,S.ff,3*sin(TAU*u+0.5),2*sin(TAU*2*u))
	flipperPair(P,S.rf,2*sin(TAU*u),0)
	return P
end
local function build(species)
	local S=SPEC[species]
	local FL=S.front
	B(species,"Idle",6,true,function(u) return idleBase(S,u,1) end)
	B(species,"LookAround",7,false,function(u)
		local P={}
		local yaw=kp(u,{{0,0},{0.15,0},{0.32,48},{0.5,48},{0.66,-46},{0.84,-46},{0.95,0},{1,0}})
		local pit=kp(u,{{0,0},{0.32,10},{0.5,-4},{0.66,12},{0.84,2},{1,0}})
		add(P,S.head,pit*0.5,yaw*0.5); for _,n in ipairs(S.neck) do add(P,n,pit*0.3,yaw*0.3) end
		add(P,S.spine[2],pit*0.2,yaw*0.2); add(P,S.spine[1],0,yaw*0.1)
		flipperPair(P,S.ff,3*sin(TAU*u),0); return P end)
	B(species,"FlipperMove",4,true,function(u)
		local P=idleBase(S,u,1)
		local s=sin(TAU*u*2)
		flipperPair(P,S.ff,24*s*FL,26*(0.5+0.5*s)*FL,18*sin(TAU*u*2-0.8)*FL)
		flipperPair(P,S.rf,10*sin(TAU*u*2-1.6),0,14*sin(TAU*u*2-2.2))
		return P end)
	B(species,"Rest",10,true,function(u)
		local P=idleBase(S,u,1.5)
		-- occasional flipper twitch and lazy head droop
		local tw=kp(u,{{0,0},{0.28,0},{0.32,1},{0.38,0},{0.72,0},{0.76,1},{0.82,0},{1,0}})
		flipperPair(P,S.ff,0,0,0); add(P,S.ff[1],0,20*tw*sin(TAU*10*u),6*tw)
		local dr=kp(u,{{0,0},{0.45,0},{0.55,-8},{0.85,-8},{1,0}}); add(P,S.head,dr,0,0)
		return P end)
end
function M.Seal()
	build("Seal"); local S=SPEC.Seal; local sp="Seal"
	B(sp,"Swim",1.5,true,function(u)
		local P={}
		wave(P,S,u,9,0.9,1,"y")
		flipperPair(P,S.ff,8*sin(TAU*2*u),14+6*sin(TAU*2*u),6*sin(TAU*2*u-0.8))
		add(P,"RearL_Upper",0,16*sin(TAU*u-1.2)); add(P,"RearR_Upper",0,16*sin(TAU*u-1.2)); add(P,"RearL_Tip",0,18*sin(TAU*u-1.9)); add(P,"RearR_Tip",0,18*sin(TAU*u-1.9))
		add(P,"Hips",3*sin(TAU*2*u),0,0,0,0.08*sin(TAU*2*u),0); return P end)
	B(sp,"Roll",3,false,function(u)
		local P={}
		local r=kp(u,{{0,0},{0.12,0},{0.62,360},{1,360}})
		add(P,"Hips",0,0,r); add(P,"Spine1",0,0,-r*0.04*math.sin(TAU*u)); 
		wave(P,S,u,7,0.9,2,"y")
		flipperPair(P,S.ff,12*sin(TAU*3*u),18,8*sin(TAU*3*u-1))
		return P end)
	B(sp,"HaulOut",2.2,true,function(u)
		local P={}
		local s=sin(TAU*u)
		add(P,"Hips",0,0,0,0,0.12*max(0,sin(TAU*u+1.5)),0)
		add(P,"Spine1",-9*sin(TAU*u+0.4)); add(P,"Spine2",-12*sin(TAU*u-0.4)); add(P,"Head",8*sin(TAU*u-1.2))
		local push=0.5+0.5*s
		flipperPair(P,S.ff,-22+50*push,-10+30*push,0)
		flipperPair(P,S.rf,6*sin(TAU*u),0,10*sin(TAU*u-1)); return P end)
end
function M.SeaLion()
	build("SeaLion"); local S=SPEC.SeaLion; local sp="SeaLion"
	B(sp,"Swim",1.2,true,function(u)
		local P={}
		wave(P,S,u,5,0.8,1,"p")
		local s=sin(TAU*u)
		flipperPair(P,S.ff,-10+48*(0.5+0.5*s),-8+28*max(0,cos(TAU*u)),10*s)
		add(P,"RearL_Upper",0,8*sin(TAU*u-1.4)); add(P,"RearR_Upper",0,8*sin(TAU*u-1.4)); add(P,"RearL_Tip",0,12*sin(TAU*u-2),0); add(P,"RearR_Tip",0,12*sin(TAU*u-2),0)
		add(P,"Hips",2*sin(TAU*u+1),0,0,0,0.1*sin(TAU*u+0.6),0); add(P,"Head",4); return P end)
	B(sp,"Roll",3,false,function(u)
		local P={}
		local r=kp(u,{{0,0},{0.1,0},{0.58,360},{1,360}})
		add(P,"Hips",0,0,r); wave(P,S,u,8,0.9,2,"y")
		flipperPair(P,S.ff,14*sin(TAU*3*u),20,8*sin(TAU*3*u-1)); return P end)
	B(sp,"HaulOut",2.0,true,function(u)
		local P={}
		local s=sin(TAU*u)
		add(P,"Hips",0,0,0,0,0.1*max(0,sin(TAU*u+1.5)),0)
		add(P,"Spine1",-6*sin(TAU*u+0.4)); add(P,"Spine2",-9*sin(TAU*u-0.4)); add(P,"Neck",10); add(P,"Head",4*sin(TAU*u-1.2)-4)
		flipperPair(P,S.ff,-18+46*(0.5+0.5*s),-6+22*(0.5+0.5*s),0)
		flipperPair(P,S.rf,8*sin(TAU*u),0,10*sin(TAU*u-1)); return P end)
	B(sp,"Sit",8,true,function(u) -- upright "seated" pose on rocks
		local P=idleBase(S,u,1)
		add(P,"Hips",0,0,0); add(P,"Spine2",-14); add(P,"Neck",16); add(P,"Head",6+2*sin(TAU*2*u),6*sin(TAU*u)); return P end)
end
function M.Walrus()
	build("Walrus"); local S=SPEC.Walrus; local sp="Walrus"
	B(sp,"Swim",2.2,true,function(u)
		local P={}
		wave(P,S,u,6,0.8,1,"y")
		for key,ph in pairs({L=0,R=0.5}) do
			local s=sin(TAU*(u+ph)); local sg=(key=="L") and 1 or -1
			add(P,"FFlipper"..key.."_Upper",0,sg*(10+32*(0.5+0.5*s)),sg*(6+14*max(0,cos(TAU*(u+ph))))); add(P,"FFlipper"..key.."_Tip",0,sg*14*s,0)
		end
		add(P,"RFlipperL_Upper",0,14*sin(TAU*u-1.4)); add(P,"RFlipperR_Upper",0,14*sin(TAU*u-1.4)); add(P,"RFlipperL_Tip",0,16*sin(TAU*u-2)); add(P,"RFlipperR_Tip",0,16*sin(TAU*u-2))
		add(P,"Head",2+2*sin(TAU*2*u)); return P end)
	B(sp,"HeadMove",6,true,function(u)
		local P=idleBase(S,u,1)
		add(P,"Neck",4*sin(TAU*2*u),14*sin(TAU*u)); add(P,"Head",6*sin(TAU*2*u+1),16*sin(TAU*u+0.7))
		return P end)
	B(sp,"HaulOut",2.6,true,function(u)
		local P={}
		local s=sin(TAU*u)
		add(P,"Hips",0,0,0,0,0.12*max(0,sin(TAU*u+1.5)),0)
		add(P,"Spine",-8*sin(TAU*u+0.5)); add(P,"Neck",-4*sin(TAU*u-0.4)); add(P,"Head",5*sin(TAU*u-1.2))
		flipperPair(P,S.ff,-16+40*(0.5+0.5*s),-8+24*(0.5+0.5*s),0)
		flipperPair(P,S.rf,5*sin(TAU*u),0,8*sin(TAU*u-1)); return P end)
end
return M
