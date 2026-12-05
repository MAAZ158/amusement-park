local M={kind="land",radius=5.5,half=70,turn=1.1}
M.gaits={walk={clip="Walk",ref=4,v=3.0}}
function M.traits(rng) return {spd=rng:NextNumber(0.85,1.12),thirst=rng:NextNumber(0.5,1.8),feed=rng:NextNumber(0.5,1.7),vocal=rng:NextNumber(0.4,1.6),curious=rng:NextNumber(0.5,1.5),rest=rng:NextNumber(0.5,1.6)} end
M.acts={
	{name="stroll",w=function(a) return 2.4*a.tr.curious end,run=function(a,C) return C.wander(a,10,32,"walk",{C.pause(a,3,9)}) end},
	{name="drink",w=function(a) return 2.6*a.tr.thirst end,cool=40,run=function(a,C) return C.drinkTrip(a,"walk",{{"Drink",a.rng:NextNumber(9,16)},{"TrunkMove",C.dur(a,"TrunkMove")},C.pause(a,2,5)}) end},
	{name="feed",w=function(a) return 2.4*a.tr.feed end,cool=25,run=function(a,C) return C.treeTrip(a,"walk",{{"Eat",a.rng:NextNumber(10,18)},C.pause(a,2,5)},8) end},
	{name="trumpet",w=function(a) return 0.5*a.tr.vocal end,cool=100,run=function(a,C) return C.stay(a,{{"Trumpet",C.dur(a,"Trumpet")},C.pause(a,3,7)}) end},
	{name="ears",w=function(a) return 1.4 end,run=function(a,C) return C.stay(a,{{"EarFlap",a.rng:NextNumber(6,10)},C.pause(a,1,3)}) end},
	{name="trunk",w=function(a) return 1.5 end,run=function(a,C) return C.stay(a,{{"TrunkMove",a.rng:NextNumber(7,12)},C.pause(a,1,3)}) end},
	{name="look",w=function(a) return 1.2*a.tr.curious end,run=function(a,C) return C.stay(a,{{"HeadMove",a.rng:NextNumber(6,10)},C.pause(a,2,5)}) end},
	{name="rest",w=function(a) return 1.5*a.tr.rest end,run=function(a,C) return C.stay(a,{{"Idle",a.rng:NextNumber(14,34)}}) end},
}
return M
