local M={kind="land",radius=3.4,half=80,turn=1.3}
M.gaits={walk={clip="Walk",ref=5,v=2.8}}
function M.traits(rng) return {spd=rng:NextNumber(0.85,1.15),browse=rng:NextNumber(0.6,1.7),curious=rng:NextNumber(0.5,1.5),rest=rng:NextNumber(0.5,1.6)} end
M.acts={
	{name="stroll",w=function(a) return 2.6*a.tr.curious end,run=function(a,C) return C.wander(a,12,35,"walk",{C.pause(a,3,9)}) end},
	{name="browse",w=function(a) return 3*a.tr.browse end,cool=20,run=function(a,C) return C.treeTrip(a,"walk",{{"LowerHeadEat",a.rng:NextNumber(10,20)},{"NeckMove",C.dur(a,"NeckMove")},C.pause(a,2,5)},7) end},
	{name="look",w=function(a) return 1.5*a.tr.curious end,run=function(a,C) return C.stay(a,{{"LookAround",C.dur(a,"LookAround")},C.pause(a,2,6)}) end},
	{name="neck",w=function(a) return 1.2 end,run=function(a,C) return C.stay(a,{{"NeckMove",C.dur(a,"NeckMove")*2},C.pause(a,1,4)}) end},
	{name="restStanding",w=function(a) return 1.6*a.tr.rest end,run=function(a,C) return C.stay(a,{{"Idle",a.rng:NextNumber(14,32)}}) end},
	{name="eatGround",w=function(a) return 0.8 end,cool=30,run=function(a,C) return C.stay(a,{{"LowerHeadEat",a.rng:NextNumber(8,14)},C.pause(a,2,4)}) end},
}
return M
