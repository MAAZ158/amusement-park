local M={kind="amphi",shore=40,radius=1.4,half=60,turn=3.2,dip=-0.9}
M.gaits={waddle={clip="Waddle",ref=3,v=2.0},fast={clip="WaddleFast",ref=6,v=4.0},slide={clip="BellySlide",ref=10,v=7.5},swim={clip="Swim",ref=14,v=7}}
function M.traits(rng) return {spd=rng:NextNumber(0.85,1.2),swim=rng:NextNumber(0.3,2),social=rng:NextNumber(0.5,2),slide=rng:NextNumber(0.4,2),curious=rng:NextNumber(0.5,1.6)} end
local function swimTrip(a,C)
	local x,z=C.waterSpot(a,"water:0",5,35); if not x then return false end
	local fns={
		function(a2,C2) local sx,sz,yaw=C2.shoreSpot(a2); if not sx then return false end a2.shoreT={sx,sz,yaw}
			local ok=C2.goto(a2,sx,sz,"slide",{},nil); if ok then a2.pending.style="slide" end return ok end,
		function(a2,C2) local ok=C2.goto(a2,x,z,"swim",{{"Swim",a2.rng:NextNumber(4,9)},C2.pause(a2,1,3)},nil,function(f) return 0.3+0.7*math.sin(math.pi*f) end,"water:0"); if ok then a2.pending.style="swim" end return ok end,
		function(a2,C2) local t=a2.shoreT; local ok=C2.goto(a2,t[1],t[2],"swim",{},nil,nil,"water:0"); if ok then a2.pending.style="swim" end return ok end,
		function(a2,C2) local t=a2.shoreT; return C2.goto(a2,t[1]+math.sin(t[3])*5,t[2]+math.cos(t[3])*5,"waddle",{C2.pause(a2,3,8)},t[3]+math.pi) end,
	}
	return C.seq(a,fns)
end
M.acts={
	{name="waddle",w=function(a) return 3.2*a.tr.curious end,run=function(a,C) return C.wander(a,6,25,a.rng:NextNumber()<0.3 and "fast" or "waddle",{C.pause(a,2,7)}) end},
	{name="stand",w=function(a) return 3 end,run=function(a,C) return C.stay(a,{{"Stand",a.rng:NextNumber(8,20)}}) end},
	{name="look",w=function(a) return 1.4 end,run=function(a,C) return C.stay(a,{{"LookAround",C.dur(a,"LookAround")},C.pause(a,2,6)}) end},
	{name="flap",w=function(a) return 1.0 end,cool=15,run=function(a,C) return C.stay(a,{{"FlapWings",C.dur(a,"FlapWings")},C.pause(a,2,5)}) end},
	{name="gather",w=function(a) return 2.2*a.tr.social end,cool=15,run=function(a,C)
		local m=C.mates(a); if #m==0 then return false end
		local o=m[a.rng:NextInteger(1,#m)]
		return C.goto(a,o.x+a.rng:NextNumber(-2.5,2.5),o.z+a.rng:NextNumber(-2.5,2.5),"waddle",{{"Huddle",a.rng:NextNumber(8,18)},C.pause(a,1,4)}) end},
	{name="slide",w=function(a) return 1.4*a.tr.slide end,cool=20,run=function(a,C)
		local ok=C.wander(a,10,22,"slide",{C.pause(a,2,5)}); if ok then a.pending.style="slide" end return ok end},
	{name="swim",w=function(a) return 1.6*a.tr.swim end,cool=45,run=function(a,C) return swimTrip(a,C) end},
}
return M
