local M={kind="amphi",shore=70,radius=3.6,half=70,turn=1.6,dip=-1.1}
M.gaits={walk={clip="Walk",ref=5,v=3.4},run={clip="Run",ref=16,v=11},swim={clip="Swim",ref=3,v=2.8}}
function M.traits(rng) return {spd=rng:NextNumber(0.88,1.15),swim=rng:NextNumber(0.4,1.8),rest=rng:NextNumber(0.5,1.7),energy=rng:NextNumber(0.5,1.5),vocal=rng:NextNumber(0.4,1.6),curious=rng:NextNumber(0.5,1.6)} end
local function swimTrip(a,C,acts)
	local x,z=C.waterSpot(a,"water:0",6,40); if not x then return false end
	local fns={
		function(a2,C2) local w,wz,yaw=C2.shoreSpot(a2); if not w then return false end return C2.goto(a2,w,wz,"walk",{},yaw) end,
		function(a2,C2) local ok=C2.goto(a2,x,z,"swim",acts,nil,function(f) return 0.2 end,"water:0") if ok then a2.pending.style="swim" end return ok end,
	}
	return C.seq(a,fns)
end
M.acts={
	{name="patrol",w=function(a) return 4.5*a.tr.curious end,run=function(a,C) return C.wander(a,14,40,"walk",{C.pause(a,2,7)}) end},
	{name="run",w=function(a) return 0.8*a.tr.energy end,cool=40,run=function(a,C) return C.wander(a,14,32,"run",{C.pause(a,3,6)}) end},
	{name="swim",w=function(a) return 1.6*a.tr.swim end,cool=60,run=function(a,C) return swimTrip(a,C,{{"Swim",a.rng:NextNumber(8,18)},C.pause(a,1,3)}) end},
	{name="rest",w=function(a) return 1.0*a.tr.rest end,run=function(a,C) return C.stay(a,{{"Rest",a.rng:NextNumber(8,20)*a.tr.rest},C.pause(a,2,4)}) end},
	{name="roar",w=function(a) return 0.5*a.tr.vocal end,cool=80,run=function(a,C) return C.stay(a,{{"Roar",C.dur(a,"Roar")},C.pause(a,3,6)}) end},
	{name="look",w=function(a) return 1.4*a.tr.curious end,run=function(a,C) return C.stay(a,{{"LookAround",C.dur(a,"LookAround")},C.pause(a,2,5)}) end},
}
return M
