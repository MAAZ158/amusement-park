local M={kind="amphi",shore=18,radius=1.8,half=60,turn=2.5,dip=0,floor=true}
M.gaits={walk={clip="Walk",ref=2.5,v=1.9}}
function M.traits(rng) return {spd=rng:NextNumber(0.85,1.2),wade=rng:NextNumber(0.5,1.8),social=rng:NextNumber(0.5,1.8),curious=rng:NextNumber(0.5,1.5)} end
M.acts={
	{name="oneLeg",w=function(a) return 4*a.tr.wade end,run=function(a,C) return C.stay(a,{{"StandOneLeg",a.rng:NextNumber(10,26)},C.pause(a,1,3)}) end},
	{name="wade",w=function(a) return 2.4*a.tr.wade end,run=function(a,C)
		local x,z=C.waterSpot(a,"water:0",4,22); if not x then return C.wander(a,5,16,"walk",{C.pause(a,2,6)}) end
		return C.goto(a,x,z,"walk",{{"Drink",a.rng:NextNumber(5,10)},{"StandOneLeg",a.rng:NextNumber(8,18)}},nil,nil,"water:0") end},
	{name="drink",w=function(a) return 1.6 end,cool=15,run=function(a,C) return C.stay(a,{{"Drink",C.dur(a,"Drink")*a.rng:NextNumber(1,2)},C.pause(a,1,3)}) end},
	{name="stroll",w=function(a) return 2*a.tr.curious end,run=function(a,C) return C.wander(a,4,14,"walk",{C.pause(a,2,6)}) end},
	{name="neck",w=function(a) return 1.2 end,run=function(a,C) return C.stay(a,{{"NeckMove",C.dur(a,"NeckMove")},C.pause(a,1,4)}) end},
	{name="flap",w=function(a) return 0.8 end,cool=30,run=function(a,C) return C.stay(a,{{"WingFlap",C.dur(a,"WingFlap")},C.pause(a,2,5)}) end},
	{name="flock",w=function(a) return 1.6*a.tr.social end,cool=12,run=function(a,C)
		local m=C.mates(a); if #m==0 then return false end
		local o=m[a.rng:NextInteger(1,#m)]
		return C.wander(a,0,4,"walk",{C.pause(a,3,8)},nil,o.x,o.z) end},
}
return M
