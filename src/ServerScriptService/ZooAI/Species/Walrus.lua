local M={kind="amphi",shore=14,radius=3.8,half=60,turn=1.3,dip=0}
M.gaits={haul={clip="HaulOut",ref=1.2,v=1.2},swim={clip="Swim",ref=9,v=4.2}}
function M.traits(rng) return {spd=rng:NextNumber(0.85,1.15),swim=rng:NextNumber(0.4,1.8),rest=rng:NextNumber(0.6,1.8),social=rng:NextNumber(0.5,1.8)} end
local function swimTrip(a,C)
	local x,z=C.waterSpot(a,"water:0",8,35); if not x then return false end
	local fns={
		function(a2,C2) local sx,sz,yaw=C2.shoreSpot(a2); if not sx then return false end a2.shoreT={sx,sz,yaw} return C2.goto(a2,sx,sz,"haul",{},nil) end,
		function(a2,C2) local ok=C2.goto(a2,x,z,"swim",{{"Swim",a2.rng:NextNumber(5,12)},C2.pause(a2,2,5)},nil,function(f) return 0.4+1.2*math.sin(math.pi*f) end,"water:0"); return ok end,
	}
	return C.seq(a,fns)
end
M.acts={
	{name="rest",w=function(a) return 4*a.tr.rest end,run=function(a,C) return C.stay(a,{{"Rest",a.rng:NextNumber(20,55)*a.tr.rest},C.pause(a,2,4)}) end},
	{name="rollOver",w=function(a) return 1.4 end,run=function(a,C) return C.stay(a,{{"FlipperMove",C.dur(a,"FlipperMove")},C.pause(a,2,5)}) end},
	{name="head",w=function(a) return 1.6 end,run=function(a,C) return C.stay(a,{{"HeadMove",C.dur(a,"HeadMove")},C.pause(a,2,5)}) end},
	{name="look",w=function(a) return 1.0 end,run=function(a,C) return C.stay(a,{{"LookAround",C.dur(a,"LookAround")},C.pause(a,2,5)}) end},
	{name="shuffle",w=function(a) return 1.6 end,run=function(a,C) return C.wander(a,5,16,"haul",{C.pause(a,3,8)}) end},
	{name="swim",w=function(a) return 1.4*a.tr.swim end,cool=70,run=function(a,C) return swimTrip(a,C) end},
	{name="huddle",w=function(a) return 1.4*a.tr.social end,cool=40,run=function(a,C)
		local m=C.mates(a); if #m==0 then return false end
		local o=m[a.rng:NextInteger(1,#m)]
		return C.goto(a,o.x+a.rng:NextNumber(-5,5),o.z+a.rng:NextNumber(-5,5),"haul",{{"Rest",a.rng:NextNumber(20,40)},C.pause(a,2,4)}) end},
}
return M
