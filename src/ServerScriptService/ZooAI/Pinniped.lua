-- seals & sea lions: swim laps, dives, surface, roll, haul out onto the bank and rest, interact with mates
return function(M,cfg)
	M.kind="amphi"; M.shore=cfg.shore or 7; M.radius=cfg.radius or 2.4; M.half=cfg.half or 60; M.turn=2.2; M.dip=0
	M.gaits={swim={clip="Swim",ref=cfg.swimRef,v=cfg.swimV},haul={clip="HaulOut",ref=cfg.haulRef,v=cfg.haulV}}
	function M.traits(rng) return {spd=rng:NextNumber(0.85,1.2),swim=rng:NextNumber(0.6,1.8),rest=rng:NextNumber(0.4,1.6),social=rng:NextNumber(0.4,1.8),dive=rng:NextNumber(0.4,1.8),play=rng:NextNumber(0.4,1.8)} end
	local function water(a) local idx=a.nav:cell(a.x,a.z); return idx and a.nav.water[idx] end
	local function lap(a,C,dmin,dmax,depthFn,acts)
		local x,z=C.waterSpot(a,"water:0",dmin,dmax); if not x then return false end
		local ok=C.goto(a,x,z,"swim",acts,nil,depthFn,"water:0")
		return ok
	end
	local function haulOut(a,C)
		local fns={
			function(a2,C2) local sx,sz,yaw=C2.shoreSpot(a2); if not sx then return false end a2.shoreT={sx,sz,yaw}
				local wx,wz=sx+math.sin(yaw)*5,sz+math.cos(yaw)*5 -- 5 studs out into the water (yaw faces water: dir=(-sin,-cos))
				wx,wz=sx-math.sin(yaw)*5,sz-math.cos(yaw)*5
				if not a2.nav:okPoint(a2.nav:eroded("water:0",a2.radius),wx,wz) then wx,wz=sx,sz end
				return C2.goto(a2,wx,wz,"swim",{},nil,nil,"water:0") end,
			function(a2,C2) local t=a2.shoreT; local inx,inz=t[1]+math.sin(t[3])*3,t[2]+math.cos(t[3])*3
				local acts={{"Rest",a2.rng:NextNumber(18,45)*a2.tr.rest},{"FlipperMove",C2.dur(a2,"FlipperMove")},{"Rest",a2.rng:NextNumber(10,25)},C2.pause(a2,1,3)}
				if not a2.nav:okPoint(a2.nav:eroded(a2.rk,a2.radius),inx,inz) then inx,inz=t[1],t[2] end
				return C2.goto(a2,inx,inz,"haul",acts,t[3]+math.pi) end,
			function(a2,C2) local t=a2.shoreT; return C2.goto(a2,t[1]-math.sin(t[3])*4,t[2]-math.cos(t[3])*4,"haul",{},nil,nil,a2.rk) end,
		}
		return C.seq(a,fns)
	end
	M.acts={
		{name="lap",w=function(a) return 3.5*a.tr.swim end,run=function(a,C) return lap(a,C,12,45,function(f) return 0.3+0.2*math.sin(f*6) end,{C.pause(a,0.5,3)}) end},
		{name="dive",w=function(a) return 2.2*a.tr.dive end,cool=18,run=function(a,C) return lap(a,C,10,30,function(f) return 0.3+3.2*math.sin(math.pi*f)^0.7 end,{{"Idle",a.rng:NextNumber(3,6)},C.pause(a,0.5,2)}) end},
		{name="surface",w=function(a) return 1.4 end,run=function(a,C) return C.stay(a,{{"Idle",a.rng:NextNumber(5,10)},{"LookAround",C.dur(a,"LookAround")}}) end},
		{name="roll",w=function(a) return 1.0*a.tr.play end,cool=25,run=function(a,C) return C.stay(a,{{"Roll",C.dur(a,"Roll")},C.pause(a,1,3)}) end},
		{name="flipper",w=function(a) return 1.0 end,run=function(a,C) return C.stay(a,{{"FlipperMove",C.dur(a,"FlipperMove")},C.pause(a,1,3)}) end},
		{name="haulout",w=function(a) return 1.3*a.tr.rest end,cool=90,run=function(a,C) return haulOut(a,C) end},
		{name="play",w=function(a) return 1.6*a.tr.social end,cool=20,run=function(a,C)
			local m=C.mates(a); if #m==0 then return false end
			local o=m[a.rng:NextInteger(1,#m)]
			return C.goto(a,o.x+a.rng:NextNumber(-4,4),o.z+a.rng:NextNumber(-4,4),"swim",{{"Roll",C.dur(a,"Roll")},C.pause(a,1,3)},nil,function(f) return 0.4 end,"water:0") end},
	}
	return M
end
