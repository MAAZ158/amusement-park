local M={kind="land",radius=2.6,half=70,turn=2.4}
M.gaits={walk={clip="Walk",ref=6,v=4.4},run={clip="Run",ref=24,v=18}}
function M.traits(rng)
	return {spd=rng:NextNumber(0.9,1.12),graze=rng:NextNumber(0.6,1.6),social=rng:NextNumber(0.5,1.8),energy=rng:NextNumber(0.4,1.6),curious=rng:NextNumber(0.5,1.5)}
end
local function herdDist(a,C)
	local m=C.mates(a); if #m==0 then return 0,a.x,a.z end
	local sx,sz=0,0 for _,o in ipairs(m) do sx+=o.x; sz+=o.z end
	sx/=#m; sz/=#m
	return math.sqrt((sx-a.x)^2+(sz-a.z)^2),sx,sz
end
M.acts={
	{name="graze",w=function(a) return 4*a.tr.graze end,run=function(a,C)
		local acts={{"Graze",a.rng:NextNumber(10,24)},C.pause(a,1,3)}
		if a.rng:NextNumber()<0.6 then return C.wander(a,3,10,"walk",acts) end
		return C.stay(a,acts) end},
	{name="roam",w=function(a) return 2*a.tr.curious end,run=function(a,C) return C.wander(a,14,38,"walk",{C.pause(a,2,6)}) end},
	{name="regroup",w=function(a,t) local d=herdDist(a,C or {}) return 0 end,run=function() return false end},
	{name="run",w=function(a,t) local base=0.7*a.tr.energy; if (a.excite or 0)>t then base+=5 end return base end,cool=45,run=function(a,C,t)
		local ok=C.wander(a,18,40,"run",{C.pause(a,3,6)})
		if ok then
			for _,o in ipairs(C.mates(a)) do
				if (o.x-a.x)^2+(o.z-a.z)^2<30*30 and a.rng:NextNumber()<0.7 then o.excite=t+8 end
			end
		end
		return ok end},
	{name="look",w=function(a) return 1.4*a.tr.curious end,run=function(a,C) return C.stay(a,{{"LookAround",C.dur(a,"LookAround")},C.pause(a,1,4)}) end},
	{name="toss",w=function(a) return 0.8 end,cool=25,run=function(a,C) return C.stay(a,{{"HeadToss",C.dur(a,"HeadToss")},C.pause(a,2,5)}) end},
	{name="stand",w=function(a) return 1.6 end,run=function(a,C) return C.stay(a,{C.pause(a,8,18)}) end},
}
-- regroup needs the framework context, bind lazily
M.acts[3]={name="regroup",w=function(a,t)
		local m=0 for _,o in ipairs(a.hab.agents) do if o~=a and o.sp==a.sp then m+=1 end end
		if m==0 then return 0 end
		local sx,sz,n=0,0,0 for _,o in ipairs(a.hab.agents) do if o~=a and o.sp==a.sp then sx+=o.x; sz+=o.z; n+=1 end end
		local d=math.sqrt((sx/n-a.x)^2+(sz/n-a.z)^2)
		return math.max(0,(d-14)/8)*a.tr.social end,
	run=function(a,C)
		local sx,sz,n=0,0,0 for _,o in ipairs(a.hab.agents) do if o~=a and o.sp==a.sp then sx+=o.x; sz+=o.z; n+=1 end end
		return C.wander(a,0,7,"walk",{C.pause(a,2,5)},nil,sx/n,sz/n) end}
return M
