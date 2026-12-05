local M={kind="land",radius=3.4,half=70,turn=1.9}
M.gaits={walk={clip="Walk",ref=5,v=4.6},trot={clip="WalkFast",ref=8,v=7.5},run={clip="Run",ref=18,v=15.5}}
function M.traits(rng)
	return {spd=rng:NextNumber(0.88,1.15),patrol=rng:NextNumber(0.4,1.8),rest=rng:NextNumber(0.4,1.8),
		energy=rng:NextNumber(0.5,1.6),vocal=rng:NextNumber(0.4,1.8),curious=rng:NextNumber(0.5,1.6)}
end
local function lie(a,C,lo,hi)
	local rest=a.rng:NextNumber(lo,hi)*a.tr.rest
	return C.stay(a,{{"LieDown",C.dur(a,"LieDown")},{"LieIdle",rest},{"GetUp",C.dur(a,"GetUp")},C.pause(a,2,5)})
end
M.acts={
	{name="patrol",w=function(a) return 3.2*a.tr.patrol end,run=function(a,C)
		local g=a.rng:NextNumber()<0.25 and "trot" or "walk"
		return C.wander(a,20,50,g,{C.pause(a,2,7)}) end},
	{name="explore",w=function(a) return 2.2*a.tr.curious end,run=function(a,C)
		return C.anywhere(a,"walk",{{"LookAround",C.dur(a,"LookAround")},C.pause(a,1,4)}) end},
	{name="sprint",w=function(a) return 0.9*a.tr.energy end,cool=30,run=function(a,C)
		return C.wander(a,16,38,"run",{C.pause(a,3,6)}) end},
	{name="rest",w=function(a) return 1.8*a.tr.rest end,run=function(a,C) return lie(a,C,14,40) end},
	{name="sleep",w=function(a) return 0.9*a.tr.rest end,cool=140,run=function(a,C) return lie(a,C,55,110) end},
	{name="stretch",w=function(a) return 1.0 end,cool=20,run=function(a,C) return C.stay(a,{{"Stretch",C.dur(a,"Stretch")},C.pause(a,1,3)}) end},
	{name="look",w=function(a) return 1.3*a.tr.curious end,run=function(a,C) return C.stay(a,{{"LookAround",C.dur(a,"LookAround")},C.pause(a,1,4)}) end},
	{name="roar",w=function(a) return 0.6*a.tr.vocal end,cool=70,run=function(a,C) return C.stay(a,{{"Roar",C.dur(a,"Roar")},C.pause(a,3,7)}) end},
	{name="tail",w=function(a) return 0.8 end,run=function(a,C) return C.stay(a,{{"TailSwish",a.rng:NextNumber(6,12)},C.pause(a,1,3)}) end},
	{name="eat",w=function(a) return 0.5 end,cool=60,run=function(a,C) return C.stay(a,{{"Eat",C.dur(a,"Eat")},C.pause(a,2,5)}) end},
}
return M
