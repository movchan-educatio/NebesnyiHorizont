class_name AirportFreestyleRings
extends RefCounted
## Technical 24-gate FPV freestyle course for Donetsk Airport (airport).
## Threads through real architectural openings and authored CC0 obstacle zones:
## Apron crate/container chicane, New Terminal 2nd-floor windows & indoor pass,
## Departure Overpass concrete pier bays, Parking Canopies, Cargo Container
## Tunnel & Crate/Barrel Alley, New Terminal 3rd-floor concourse loop & blowout,
## Tower Crane jib, Control Tower dive & Annex 2nd-floor breaches, Hangar A
## end-to-end, Water Tower 4-leg truss, Fuel Tanks canyon and NE Apron chicane.

const FreestyleCourseScript = preload("res://scripts/util/freestyle_course.gd")

const COL_PRIMARY := Color(0.08, 0.94, 0.86)
const COL_TECHNICAL := Color(1.0, 0.62, 0.14)
const COL_START := Color(0.16, 0.98, 0.48)
const COL_FINISH := Color(1.0, 0.78, 0.14)

## Each entry:
##   pos: [x, y, z] in Godot world coords
##   agl: optional height above ground_fn(x, z) for ground-referenced gates
##   dir: [dx, dy, dz] flight direction through opening (optional -> auto tangent)
##   size: gate radius (m)
##   shape: FreestyleCourse.SHAPE_*
##   roll: deg
##   col: "start" | "finish" | "tech" | "primary"
##   tag: descriptive opening name for QA checks
const GATES_DATA := [
	# 1. START: 63 m straight ahead of spawn (0, 2.8, -175) on Apron K
	{"pos": [0.0, 3.3, -112.0], "agl": 2.9, "dir": [0.0, 0.0, 1.0], "size": 2.8, "shape": FreestyleCourseScript.SHAPE_ARCH, "roll": 0.0, "col": "start", "tag": "Apron_Start"},
	# 2. Zone #1: North Apron Crate & Container Chicane aligned to F2 North Window
	{"pos": [-14.0, 2.5, -24.0], "agl": 2.05, "dir": [0.0, 0.0, 1.0], "size": 1.45, "shape": FreestyleCourseScript.SHAPE_SQUARE, "roll": 0.0, "col": "tech", "tag": "Apron_CrateChicane"},
	# 3. New Terminal 2nd-floor North Window Entry
	{"pos": [-27.5, 4.5, 52.0], "dir": [0.0, 0.0, 1.0], "size": 2.20, "shape": FreestyleCourseScript.SHAPE_SQUARE, "roll": 0.0, "col": "tech", "tag": "Terminal_NorthWindow_F2"},
	# 4. New Terminal 2nd-floor South Window Exit (after 50 m indoor run)
	{"pos": [-27.5, 4.5, 102.0], "dir": [-0.10, -0.08, 0.99], "size": 2.20, "shape": FreestyleCourseScript.SHAPE_SQUARE, "roll": 0.0, "col": "tech", "tag": "Terminal_SouthWindow_F2"},
	# 5. Departure Overpass West Concrete Pier Bay Underpass
	{"pos": [-30.0, 2.45, 126.0], "dir": [-0.14, 0.0, 0.99], "size": 1.60, "shape": FreestyleCourseScript.SHAPE_ARCH, "roll": 0.0, "col": "tech", "tag": "Overpass_WestBay"},
	# 6. West Parking Canopy #1 Under-Roof Pass
	{"pos": [-40.0, 2.5, 220.0], "agl": 2.05, "dir": [0.42, 0.0, 0.91], "size": 1.35, "shape": FreestyleCourseScript.SHAPE_SQUARE, "roll": 0.0, "col": "tech", "tag": "Canopy_West_Under"},
	# 7. Zone #2A: South Cargo Yard 2-Tier Roofed Shipping Container Tunnel
	{"pos": [12.0, 2.8, 286.0], "agl": 2.35, "dir": [1.0, 0.0, 0.0], "size": 1.35, "shape": FreestyleCourseScript.SHAPE_SQUARE, "roll": 0.0, "col": "tech", "tag": "Cargo_ContainerTunnel"},
	# 8. Zone #2B: South Cargo Yard Staggered Crate, Barrel & Barrier Slalom Alley
	{"pos": [46.0, 2.4, 286.0], "agl": 1.95, "dir": [0.78, 0.0, -0.62], "size": 1.30, "shape": FreestyleCourseScript.SHAPE_SQUARE, "roll": 0.0, "col": "tech", "tag": "Cargo_CrateAlley"},
	# 9. East Parking Canopy #2 Under-Roof Pass
	{"pos": [60.0, 2.5, 215.0], "agl": 2.05, "dir": [0.16, 0.0, -0.99], "size": 1.35, "shape": FreestyleCourseScript.SHAPE_SQUARE, "roll": 0.0, "col": "tech", "tag": "Canopy_East_Under"},
	# 10. Departure Overpass East Concrete Pier Bay Underpass
	{"pos": [70.0, 2.45, 126.0], "dir": [0.22, 0.0, -0.975], "size": 1.60, "shape": FreestyleCourseScript.SHAPE_ARCH, "roll": 0.0, "col": "tech", "tag": "Overpass_EastBay"},
	# 11. New Terminal 3rd-floor South-East Window Entry (dead-center between mullions X=102.4..105.7)
	{"pos": [97.0, 10.2, 100.2], "dir": [0.0, 0.0, -1.0], "size": 1.35, "shape": FreestyleCourseScript.SHAPE_SQUARE, "roll": 0.0, "col": "tech", "tag": "Terminal_SE_Window_F3"},
	# 12. New Terminal 3rd-floor Indoor South Concourse Gallery
	{"pos": [36.0, 10.5, 94.0], "dir": [-1.0, 0.0, 0.0], "size": 1.40, "shape": FreestyleCourseScript.SHAPE_HEXAGON, "roll": 0.0, "col": "tech", "tag": "Terminal_Concourse_F3_South"},
	# 13. New Terminal 3rd-floor West Hairpin Turn Bay
	{"pos": [-13.5, 10.5, 76.0], "dir": [0.0, 0.0, -1.0], "size": 1.50, "shape": FreestyleCourseScript.SHAPE_DIAMOND, "roll": 0.0, "col": "tech", "tag": "Terminal_WestTurn_F3"},
	# 14. New Terminal 3rd-floor Indoor North Concourse Gallery
	{"pos": [36.0, 10.5, 58.0], "dir": [1.0, 0.0, 0.0], "size": 1.40, "shape": FreestyleCourseScript.SHAPE_HEXAGON, "roll": 0.0, "col": "tech", "tag": "Terminal_Concourse_F3_North"},
	# 15. New Terminal East-North Massive Blown-Out Wall Breach Exit
	{"pos": [110.0, 10.2, 56.0], "dir": [0.95, 0.25, 0.05], "size": 2.10, "shape": FreestyleCourseScript.SHAPE_SQUARE, "roll": 0.0, "col": "tech", "tag": "Terminal_EastBlowout"},
	# 16. Tower Crane Jib Under-Sweep Climb
	{"pos": [144.0, 19.0, 58.0], "dir": [0.76, 0.24, -0.60], "size": 2.30, "shape": FreestyleCourseScript.SHAPE_DIAMOND, "roll": 0.0, "col": "primary", "tag": "Crane_Jib_Pass"},
	# 17. ATC Control Tower South Crest -> Dive
	{"pos": [216.0, 26.0, 56.0], "dir": [0.76, -0.51, -0.40], "size": 2.50, "shape": FreestyleCourseScript.SHAPE_DIAMOND, "roll": 0.0, "col": "tech", "tag": "ControlTower_Dive"},
	# 18. Control Tower Annex 2nd-floor South Wall Breach
	{"pos": [248.0, 12.5, 40.0], "dir": [0.68, -0.05, -0.73], "size": 2.20, "shape": FreestyleCourseScript.SHAPE_SQUARE, "roll": 0.0, "col": "tech", "tag": "ControlTower_Annex_SouthBreach"},
	# 19. Control Tower Annex 2nd-floor North Wall Breach Exit
	{"pos": [315.0, 12.5, -30.0], "dir": [0.22, -0.10, -0.97], "size": 2.20, "shape": FreestyleCourseScript.SHAPE_SQUARE, "roll": 0.0, "col": "tech", "tag": "ControlTower_Annex_NorthBreach"},
	# 20. Hangar A West Mouth Entry
	{"pos": [322.15, 3.4, -178.48], "agl": 3.0, "dir": [0.939, 0.0, -0.343], "size": 2.10, "shape": FreestyleCourseScript.SHAPE_ARCH, "roll": 0.0, "col": "tech", "tag": "HangarA_Entry"},
	# 21. Hangar A East Mouth Exit
	{"pos": [357.85, 3.4, -191.52], "agl": 3.0, "dir": [0.65, 0.06, -0.76], "size": 2.10, "shape": FreestyleCourseScript.SHAPE_ARCH, "roll": 0.0, "col": "tech", "tag": "HangarA_Exit"},
	# 22. Water Tower 4-Leg Steel Truss Thread
	{"pos": [320.0, 4.5, -340.0], "agl": 4.5, "dir": [-0.24, 0.0, -0.97], "size": 1.45, "shape": FreestyleCourseScript.SHAPE_DIAMOND, "roll": 0.0, "col": "tech", "tag": "WaterTower_Legs"},
	# 23. Fuel Depot 4-Tank Canyon Straight Pass
	{"pos": [251.0, 4.0, -297.0], "agl": 4.0, "dir": [0.296, 0.0, 0.955], "size": 1.80, "shape": FreestyleCourseScript.SHAPE_HEXAGON, "roll": 0.0, "col": "tech", "tag": "FuelTanks_Canyon"},
	# 24. FINISH: Zone #3 NE Apron Container & Crate Chicane pointing back to Start
	{"pos": [54.0, 2.7, -205.0], "agl": 2.25, "dir": [-0.88, 0.0, 0.47], "size": 1.75, "shape": FreestyleCourseScript.SHAPE_ARCH, "roll": 0.0, "col": "finish", "tag": "Apron_CargoFinish"},
]


static func waypoints() -> Array:
	var out: Array = []
	for g in GATES_DATA:
		var p: Array = g["pos"]
		out.append(Vector3(float(p[0]), float(p[1]), float(p[2])))
	return out


static func gate_xz_points() -> Array[Vector2]:
	var pts: Array[Vector2] = []
	for g in GATES_DATA:
		var p: Array = g["pos"]
		pts.append(Vector2(float(p[0]), float(p[2])))
	return pts


static func build_specs(ground_fn: Callable = Callable()) -> Array[Dictionary]:
	var specs: Array[Dictionary] = []
	var total := GATES_DATA.size()
	for i in range(total):
		var g: Dictionary = GATES_DATA[i]
		var p: Array = g["pos"]
		var pos := Vector3(float(p[0]), float(p[1]), float(p[2]))
		var dir: Vector3
		if g.has("dir"):
			var d: Array = g["dir"]
			dir = Vector3(float(d[0]), float(d[1]), float(d[2])).normalized()
		else:
			var np: Array = GATES_DATA[(i + 1) % total]["pos"]
			dir = (Vector3(float(np[0]), float(np[1]), float(np[2])) - pos).normalized()
		var size := float(g.get("size", 3.2))
		var shape := int(g.get("shape", FreestyleCourseScript.SHAPE_SQUARE))
		var col_key := String(g.get("col", "primary"))
		var col := COL_PRIMARY
		if col_key == "start":
			col = COL_START
		elif col_key == "finish":
			col = COL_FINISH
		elif col_key == "tech":
			col = COL_TECHNICAL
		var gy := 0.0
		var lgy := 0.0
		var rgy := 0.0
		if ground_fn.is_valid():
			gy = float(ground_fn.call(pos.x, pos.z))
			if g.has("agl"):
				pos.y = gy + float(g["agl"])
			var right := dir.cross(Vector3.UP)
			if right.length_squared() < 0.001:
				right = Vector3.RIGHT
			else:
				right = right.normalized()
			lgy = float(ground_fn.call(pos.x - right.x * size * 0.9, pos.z - right.z * size * 0.9))
			rgy = float(ground_fn.call(pos.x + right.x * size * 0.9, pos.z + right.z * size * 0.9))
		specs.append({
			"pos": pos,
			"dir": dir,
			"size": size,
			"shape": shape,
			"roll": deg_to_rad(float(g.get("roll", 0.0))),
			"color": col,
			"ground_y": gy,
			"left_ground_y": lgy,
			"right_ground_y": rgy,
			"over_water": false,
			"tag": String(g.get("tag", "Gate%d" % (i + 1))),
		})
	return specs
