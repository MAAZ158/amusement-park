-- Geometry of Zoo.African.MonkeyHabitat.JungleGym (kept in sync with the built structure)
local Z={}
Z.HANG=2.2        -- body-centre drop below a grabbed bar
Z.platforms={
	A={x=-710,z=-176,top=26.5,h=3.4},
	B={x=-676,z=-176,top=26.5,h=3.4},
	C={x=-676,z=-146,top=22.5,h=1.6},
}
-- rope ladders climb the +Z face of each tower (monkey climbs facing -Z at z+1.0)
Z.ladders={
	A={x=-710,z=-171.2,plat="A"},
	B={x=-676,z=-171.2,plat="B"},
	C={x=-676,z=-142.6,plat="C"},
}
Z.barY=24.5
Z.barsX={a=-705.4,b=-680.6}           -- monkey bars A<->B run along X at z=-176
Z.barZ=-176
Z.beamX=-676                           -- ring beam runs along Z from B (-172) to C (-148)
Z.beamZ={b=-171.4,c=-149.4}
Z.rings={x=-676,zs={-168,-162,-156,-150},grab=16.6}
return Z
