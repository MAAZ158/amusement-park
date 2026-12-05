local M={kind="amphi",shore=10,radius=4.5,half=60,turn=1.2,dip=-0.5}
M.gaits={crawl={clip="Crawl",ref=3,v=1.8},swim={clip="Swim",ref=8,v=3.8}}
function M.traits(rng) return {spd=rng:NextNumber(0.85,1.15),rest=rng:NextNumber(0.8,2),swim=rng:NextNumber(0.3,1.5)} end
M.acts={
	{name="bask",w=function(a) return 6*a.tr.rest end,run=function(a,C) return C.stay(a,{{"Rest",a.rng:NextNumber(30,90)}}) end},
	{name="mouth",w=function(a) return 1.4 end,cool=40,run=function(a,C) return C.stay(a,{{"OpenMouth",C.dur(a,"OpenMouth")},{"Rest",a.rng:NextNumber(8,20)}}) end},
	{name="look",w=function(a) return 1.0 end,run=function(a,C) return C.stay(a,{{"LookAround",C.dur(a,"LookAround")},C.pause(a,3,8)}) end},
	{name="crawl",w=function(a) return 1.4 end,run=function(a,C) return C.wander(a,6,18,"crawl",{{"Rest",a.rng:NextNumber(15,40)}}) end},
	{name="swim",w=function(a) return 1.0*a.tr.swim end,cool=80,run=function(a,C)
		local x,z=C.waterSpot(a,"water:0",6,25); if not x then return false end
		local fns={
			function(a2,C2) local sx,sz,yaw=C2.shoreSpot(a2); if not sx then return false end a2.shoreT={sx,sz,yaw} return C2.goto(a2,sx,sz,"crawl",{},nil) end,
			function(a2,C2) return C2.goto(a2,x,z,"swim",{{"Swim",a2.rng:NextNumber(6,14)}},nil,nil,"water:0") end,
			function(a2,C2) local t=a2.shoreT; return C2.goto(a2,t[1]+math.sin(t[3])*4,t[2]+math.cos(t[3])*4,"crawl",{{"Rest",a2.rng:NextNumber(20,50)}},nil) end,
		}
		return C.seq(a,fns) end},
}
return M
