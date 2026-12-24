class_name ArtTextures
extends RefCounted
## Generates crisp, shaded pixel-art textures for pine trees, quarry boulders/rubble,
## textured town shops & cottages, and distinct town NPCs (Godot 4.7 compatible).


static func make_textured_pine_tex() -> ImageTexture:
	var w: int = 52
	var h: int = 68
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 314159

	var c_outline: Color = Color(0.08, 0.14, 0.08)
	var c_deep: Color = Color(0.11, 0.27, 0.15)
	var c_dark: Color = Color(0.17, 0.38, 0.18)
	var c_mid: Color = Color(0.25, 0.51, 0.21)
	var c_light: Color = Color(0.39, 0.65, 0.26)
	var c_hi: Color = Color(0.54, 0.77, 0.32)

	var c_bark_out: Color = Color(0.16, 0.10, 0.06)
	var c_bark_dark: Color = Color(0.30, 0.19, 0.10)
	var c_bark_mid: Color = Color(0.45, 0.29, 0.15)
	var c_bark_hi: Color = Color(0.58, 0.39, 0.22)

	for y in range(56, 66):
		for x in range(10, 42):
			var dx: float = (float(x) - 25.5) / 15.0
			var dy: float = (float(y) - 61.0) / 4.2
			if dx * dx + dy * dy <= 1.0:
				img.set_pixel(x, y, Color(0.08, 0.10, 0.08, 0.38))

	for y in range(44, 62):
		var flare: float = maxf(0.0, float(y - 55) * 0.65)
		var half_w: float = 4.2 + flare
		var x0: int = int(floor(25.5 - half_w))
		var x1: int = int(ceil(25.5 + half_w))
		for x in range(x0, x1 + 1):
			if x == x0 or x == x1 or (y == 61 and (x == x0 + 1 or x == x1 - 1)):
				img.set_pixel(x, y, c_bark_out)
			elif x < 24 and (y + x) % 3 != 0:
				img.set_pixel(x, y, c_bark_hi if (x % 2 == 0) else c_bark_mid)
			elif x > 27 or (x == 25 and y % 4 == 0):
				img.set_pixel(x, y, c_bark_dark)
			else:
				img.set_pixel(x, y, c_bark_mid)

	var tiers: Array[Dictionary] = [
		{"top": 30, "bot": 49, "hw": 21.0, "scallops": 5},
		{"top": 20, "bot": 38, "hw": 18.0, "scallops": 4},
		{"top": 11, "bot": 28, "hw": 14.0, "scallops": 4},
		{"top": 2,  "bot": 18, "hw": 9.5,  "scallops": 3},
	]
	for ti in range(tiers.size()):
		var tier: Dictionary = tiers[ti]
		var y_top: int = int(tier["top"])
		var y_bot: int = int(tier["bot"])
		var max_hw: float = float(tier["hw"])
		var tier_h: float = maxf(1.0, float(y_bot - y_top))
		var scallops: int = int(tier["scallops"])

		if ti > 0:
			for x in range(maxi(1, int(25.5 - max_hw)), mini(w - 1, int(25.5 + max_hw))):
				for sy in range(y_bot, mini(h - 1, y_bot + 3)):
					if img.get_pixel(x, sy).a > 0.8 and img.get_pixel(x, sy) != c_outline:
						img.set_pixel(x, sy, c_deep)

		for y in range(y_top, y_bot + 1):
			var t: float = float(y - y_top) / tier_h
			var hw: float = 1.6 + max_hw * pow(t, 0.88)
			var cx_min: int = maxi(1, int(floor(25.5 - hw)))
			var cx_max: int = mini(w - 2, int(ceil(25.5 + hw)))
			for x in range(cx_min, cx_max + 1):
				var rel_x: float = (float(x) - (25.5 - hw)) / maxf(1.0, hw * 2.0)
				var wave: float = absf(sin(rel_x * PI * float(scallops) + float(ti) * 0.7))
				if t > 0.78 and wave < (t - 0.72) * 2.2:
					continue
				var sun: float = (1.0 - rel_x) * 0.55 + (1.0 - t) * 0.45
				var n_jitter: float = sin(float(x) * 1.1 + float(y) * 0.9 + float(ti) * 2.0) * 0.14
				var shade_val: float = sun + n_jitter + rng.randf_range(-0.07, 0.07)

				var col: Color = c_mid
				if t > 0.86:
					col = c_deep if rel_x > 0.45 else c_dark
				elif shade_val > 0.76:
					col = c_hi
				elif shade_val > 0.58:
					col = c_light
				elif shade_val > 0.40:
					col = c_mid
				elif shade_val > 0.24:
					col = c_dark
				else:
					col = c_deep
				img.set_pixel(x, y, col)

	return ImageTexture.create_from_image(_add_pixel_outline(img, c_outline, 52))


static func make_textured_rock_tex(is_iron: bool) -> ImageTexture:
	var w: int = 44
	var h: int = 38
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 8801 if is_iron else 4401

	var c_out: Color = Color(0.11, 0.12, 0.15)
	var c_deep: Color = Color(0.27, 0.29, 0.34) if not is_iron else Color(0.24, 0.25, 0.31)
	var c_dark: Color = Color(0.38, 0.40, 0.46) if not is_iron else Color(0.34, 0.36, 0.43)
	var c_mid: Color = Color(0.51, 0.54, 0.60) if not is_iron else Color(0.46, 0.49, 0.56)
	var c_light: Color = Color(0.65, 0.68, 0.74) if not is_iron else Color(0.59, 0.62, 0.70)
	var c_hi: Color = Color(0.79, 0.82, 0.87) if not is_iron else Color(0.72, 0.75, 0.82)

	# Ground shadow
	for y in range(26, 36):
		for x in range(4, 40):
			var dx: float = (float(x) - 21.5) / 17.5
			var dy: float = (float(y) - 31.0) / 4.2
			if dx * dx + dy * dy <= 1.0:
				img.set_pixel(x, y, Color(0.08, 0.08, 0.10, 0.36))

	# Craggy faceted boulder silhouette
	for y in range(5, 32):
		for x in range(5, 39):
			var nx: float = (float(x) - 21.5) / 16.2
			var ny: float = (float(y) - 19.5) / 13.0
			# Angular rocky deformation (flat-ish base, craggy top ridge)
			var ang: float = atan2(ny, nx)
			var ridge: float = 0.08 * sin(ang * 5.0 + (1.2 if is_iron else 0.4)) + 0.05 * cos(ang * 9.0)
			var r2: float = nx * nx + ny * ny + ridge
			if y > 27:
				r2 += float(y - 27) * 0.12
			if r2 <= 0.94:
				# Multi-facet shading: sunlit top-left planes, chiseled cracks, mineral grain
				var plane_a: float = float(x) * 0.55 + float(y) * 0.95
				var plane_b: float = float(x) * -0.4 + float(y) * 0.85
				var facet: float = sin(plane_a * 0.28) * 0.18 + cos(plane_b * 0.33) * 0.14
				var sun: float = (1.0 - (float(x) / 40.0)) * 0.48 + (1.0 - (float(y) / 34.0)) * 0.52
				var grain: float = rng.randf_range(-0.08, 0.08)
				var v: float = sun + facet + grain

				var col: Color = c_mid
				if y >= 28 or (x > 29 and y > 18):
					col = c_deep
				elif v > 0.78:
					col = c_hi
				elif v > 0.62:
					col = c_light
				elif v > 0.43:
					col = c_mid
				elif v > 0.27:
					col = c_dark
				else:
					col = c_deep

				# Chiseled diagonal crack lines for crisp stone texture
				if not is_iron:
					if (absf(float(x) - (17.0 + float(y - 12) * 0.45)) < 0.75 and y >= 13 and y <= 25) or \
					   (absf(float(x) - (28.0 - float(y - 10) * 0.35)) < 0.65 and y >= 11 and y <= 20):
						col = c_deep
				else:
					if absf(float(x) - (22.0 + float(y - 10) * 0.3)) < 0.65 and y >= 12 and y <= 22:
						col = c_deep

				# Subtle moss tuft on bottom-left corner of regular stone
				if not is_iron and x >= 8 and x <= 14 and y >= 25 and y <= 29 and (x + y) % 2 == 0:
					col = Color(0.28, 0.48, 0.22)

				img.set_pixel(x, y, col)

	# Organic branching metallic iron-ore veins & speckles (no blocky rectangles!)
	if is_iron:
		var veins: Array[Array] = [
			[Vector2(11, 18), Vector2(14, 16), Vector2(17, 17), Vector2(20, 14), Vector2(23, 13)],
			[Vector2(21, 14), Vector2(23, 17), Vector2(25, 19), Vector2(29, 20), Vector2(31, 22)],
			[Vector2(13, 25), Vector2(16, 24), Vector2(19, 22), Vector2(22, 23)],
			[Vector2(25, 11), Vector2(27, 13), Vector2(29, 15)],
		]
		var c_ore_rim: Color = Color(0.20, 0.16, 0.14)
		var c_ore_dark: Color = Color(0.56, 0.34, 0.16)
		var c_ore_mid: Color = Color(0.79, 0.54, 0.22)
		var c_ore_gold: Color = Color(0.95, 0.78, 0.34)
		var c_ore_glint: Color = Color(1.00, 0.95, 0.68)
		var c_ore_iron: Color = Color(0.76, 0.80, 0.88)

		for vein: Array in veins:
			for vi in range(vein.size() - 1):
				var a: Vector2 = vein[vi] as Vector2
				var b: Vector2 = vein[vi + 1] as Vector2
				var steps_v: int = maxi(2, int(ceil(a.distance_to(b) * 2.0)))
				for si in range(steps_v + 1):
					var p: Vector2 = a.lerp(b, float(si) / float(steps_v))
					var px: int = int(round(p.x))
					var py: int = int(round(p.y))
					# Soft shadowed crevice around vein
					for oy in range(-1, 2):
						for ox in range(-1, 2):
							var tx: int = px + ox
							var ty: int = py + oy
							if tx < 1 or tx >= w - 1 or ty < 1 or ty >= h - 1:
								continue
							if img.get_pixel(tx, ty).a < 0.5:
								continue
							if ox == 0 and oy == 0:
								var r: float = rng.randf()
								if r > 0.84:
									img.set_pixel(tx, ty, c_ore_glint)
								elif r > 0.52:
									img.set_pixel(tx, ty, c_ore_gold)
								elif r > 0.24:
									img.set_pixel(tx, ty, c_ore_mid)
								else:
									img.set_pixel(tx, ty, c_ore_iron)
							elif absf(float(ox)) + absf(float(oy)) == 1.0:
								var existing: Color = img.get_pixel(tx, ty)
								if existing != c_ore_glint and existing != c_ore_gold and existing != c_ore_mid and existing != c_ore_iron:
									if rng.randf() < 0.58:
										img.set_pixel(tx, ty, c_ore_dark if rng.randf() < 0.65 else c_ore_rim)

		# Small organic ore flecks tucked along rock facets
		for _fi in range(10):
			var fx: int = rng.randi_range(10, 32)
			var fy: int = rng.randi_range(10, 27)
			if img.get_pixel(fx, fy).a > 0.8 and img.get_pixel(fx, fy) != c_deep:
				img.set_pixel(fx, fy, c_ore_gold if rng.randf() < 0.45 else c_ore_mid)
				if fx + 1 < w and img.get_pixel(fx + 1, fy).a > 0.8:
					img.set_pixel(fx + 1, fy, c_ore_dark)

	return ImageTexture.create_from_image(_add_pixel_outline(img, c_out, 33))


static func make_textured_rubble_tex() -> ImageTexture:
	var w: int = 38
	var h: int = 28
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c_out: Color = Color(0.14, 0.15, 0.18)
	var pebbles: Array[Dictionary] = [
		{"cx": 12.0, "cy": 18.0, "rx": 6.5, "ry": 4.2},
		{"cx": 25.0, "cy": 19.5, "rx": 5.8, "ry": 3.8},
		{"cx": 18.5, "cy": 14.0, "rx": 4.5, "ry": 3.2},
		{"cx": 29.0, "cy": 14.5, "rx": 3.5, "ry": 2.6},
	]
	for pb: Dictionary in pebbles:
		var cx: float = float(pb["cx"])
		var cy: float = float(pb["cy"])
		var rx: float = float(pb["rx"])
		var ry: float = float(pb["ry"])
		for y in range(int(cy - ry) - 1, int(cy + ry) + 2):
			for x in range(int(cx - rx) - 1, int(cx + rx) + 2):
				if x < 1 or x >= w - 1 or y < 1 or y >= h - 1:
					continue
				var d: float = pow((float(x) - cx) / rx, 2.0) + pow((float(y) - cy) / ry, 2.0)
				if d <= 1.0:
					var col: Color = Color(0.52, 0.54, 0.59)
					if float(y) < cy - 0.5 and float(x) < cx + 1.0:
						col = Color(0.70, 0.72, 0.77)
					elif float(y) > cy + 1.0:
						col = Color(0.35, 0.37, 0.42)
					img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(_add_pixel_outline(img, c_out, 26))


static func make_textured_building_tex(kind: String) -> ImageTexture:
	# 92x78 richly textured pixel-art building inspired by farmhouse_1.png
	var w: int = 92
	var h: int = 78
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var pal: Dictionary = _building_palette(kind)
	var r_dark: Color = pal["r_dark"] as Color
	var r_mid: Color = pal["r_mid"] as Color
	var r_hi: Color = pal["r_hi"] as Color
	var w_dark: Color = pal["w_dark"] as Color
	var w_mid: Color = pal["w_mid"] as Color
	var w_hi: Color = pal["w_hi"] as Color
	var door_c: Color = pal["door"] as Color
	var trim_c: Color = Color(0.24, 0.16, 0.10)
	var c_out: Color = Color(0.12, 0.08, 0.06)

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = kind.hash()

	# Soft ground shadow & stone foundation plinth
	for y in range(66, 76):
		for x in range(8, 84):
			if y >= 72:
				img.set_pixel(x, y, Color(0.08, 0.07, 0.06, 0.32))
			else:
				var st: Color = Color(0.55, 0.56, 0.60) if (x + y * 3) % 6 != 0 else Color(0.42, 0.43, 0.47)
				if y == 66 or y == 71 or x == 8 or x == 83:
					st = Color(0.25, 0.25, 0.28)
				elif x % 9 == 0:
					st = Color(0.36, 0.37, 0.41)
				img.set_pixel(x, y, st)

	# Textured walls (wood clapboard / stone brick / warm stucco)
	var wall_style: String = str(pal["wall_style"])
	for y in range(38, 67):
		for x in range(11, 81):
			if x == 11 or x == 80:
				img.set_pixel(x, y, trim_c)
				continue
			var col: Color = w_mid
			if wall_style == "stone":
				var row_i: int = (y - 38) / 5
				var seam_y: bool = ((y - 38) % 5 == 0)
				var seam_x: bool = ((x + (row_i % 2) * 5) % 10 == 0)
				if seam_y or seam_x:
					col = w_dark
				elif (x + row_i * 7) % 11 == 0 or (y - 38) % 5 == 1:
					col = w_hi
			elif wall_style == "planks":
				var plank_y: int = (y - 38) % 5
				if plank_y == 0:
					col = w_dark
				elif plank_y == 1:
					col = w_hi
				elif (x + y * 3) % 17 == 0:
					col = w_dark
			else: # tudor/stucco with timber beams & corner posts
				if x <= 14 or x >= 77:
					col = Color(0.36, 0.23, 0.13)
				elif (x + y * 2) % 13 == 0:
					col = w_dark
				elif (x * 3 + y) % 19 == 0:
					col = w_hi
			# Cast shadow directly under eaves
			if y <= 41:
				col = col.darkened(0.24)
			img.set_pixel(x, y, col)

	# Front Door with plank lines, window pane & brass knob
	for y in range(47, 67):
		for x in range(39, 53):
			if x == 39 or x == 52 or y == 47:
				img.set_pixel(x, y, trim_c)
			elif y >= 50 and y <= 54 and x >= 42 and x <= 49 and x != 45 and x != 46:
				img.set_pixel(x, y, Color(0.56, 0.80, 0.94) if kind != "BlacksmithForge" else Color(0.95, 0.56, 0.18))
			elif x == 45 or x == 42 or x == 49:
				img.set_pixel(x, y, door_c.darkened(0.18))
			else:
				img.set_pixel(x, y, door_c)
	img.set_pixel(50, 58, Color(0.96, 0.82, 0.26))
	img.set_pixel(49, 58, Color(0.96, 0.82, 0.26))

	# Stone doorstep
	for y in range(67, 72):
		for x in range(37, 55):
			img.set_pixel(x, y, Color(0.68, 0.70, 0.74) if y < 70 else Color(0.46, 0.48, 0.52))

	# Two paned windows with shutters & sills (or flower boxes)
	for wx0: int in [18, 60]:
		for y in range(46, 58):
			for x in range(wx0, wx0 + 14):
				if x == wx0 or x == wx0 + 13 or y == 46 or y == 57 or x == wx0 + 6 or x == wx0 + 7 or y == 51:
					img.set_pixel(x, y, Color(0.32, 0.20, 0.11))
				else:
					var pane: Color = Color(0.56, 0.82, 0.96) if (x + y) % 5 != 0 else Color(0.78, 0.94, 1.0)
					if kind == "BlacksmithForge" or kind == "TownHouseB":
						pane = Color(0.96, 0.78, 0.36) if y > 50 else Color(0.84, 0.58, 0.24)
					img.set_pixel(x, y, pane)
		# Window sill + optional flowers
		for x in range(wx0 - 1, wx0 + 15):
			img.set_pixel(x, 58, Color(0.42, 0.27, 0.14))
			img.set_pixel(x, 59, Color(0.28, 0.18, 0.09))
		if bool(pal["flower_boxes"]):
			for x in range(wx0 + 1, wx0 + 13):
				img.set_pixel(x, 56, Color(0.24, 0.54, 0.20))
				if x % 3 == 0:
					img.set_pixel(x, 55, Color(0.98, 0.45, 0.52) if x % 2 == 0 else Color(0.98, 0.86, 0.28))

	# Striped Shop Awning (for the 3 marketplace shops)
	if bool(pal["awning"]):
		var a_col: Color = r_mid
		var b_col: Color = Color(0.96, 0.93, 0.84)
		for y in range(37, 44):
			for x in range(10, 82):
				var stripe: bool = (((x - 10) / 6) % 2 == 0)
				var c_aw: Color = a_col if stripe else b_col
				if y == 37:
					c_aw = c_aw.darkened(0.22)
				elif y == 43:
					if (x - 10) % 6 == 0 or (x - 10) % 6 == 5:
						continue
					c_aw = c_aw.darkened(0.18)
				img.set_pixel(x, y, c_aw)

	# Shingled Trapezoid Roof (row-by-row overlapping shingle courses like farmhouse_1.png!)
	for y in range(12, 38):
		var inset: int = maxi(0, int((37 - y) * 0.48))
		var x0: int = 5 + inset
		var x1: int = 86 - inset
		var row_in_course: int = (y - 12) % 4
		var course_idx: int = (y - 12) / 4
		for x in range(x0, x1 + 1):
			var col: Color = r_mid
			if y == 12 or y == 37 or x == x0 or x == x1:
				col = trim_c
			elif row_in_course == 3:
				col = r_dark # shadow line under each shingle row
			elif row_in_course == 0:
				col = r_hi
			elif (x + course_idx * 3) % 7 == 0:
				col = r_dark # vertical shingle gap
			elif rng.randf() < 0.10:
				col = r_hi if (x < 46) else r_dark
			if y >= 34:
				col = col.darkened(0.16)
			img.set_pixel(x, y, col)

	# Brick Chimney with stone cap
	for y in range(4, 21):
		for x in range(62, 72):
			if x == 62 or x == 71 or y == 4:
				img.set_pixel(x, y, trim_c)
			elif y <= 6:
				img.set_pixel(x, y, Color(0.68, 0.70, 0.74) if y == 5 else Color(0.46, 0.48, 0.52))
			else:
				var brick_row: int = (y - 7) / 3
				var b_seam: bool = ((y - 7) % 3 == 0) or ((x + (brick_row % 2) * 3) % 5 == 0)
				img.set_pixel(x, y, Color(0.36, 0.18, 0.12) if b_seam else Color(0.62, 0.30, 0.20))

	# Wooden Signboard centered above door/eaves with crisp icon
	var sign_c: Color = pal["sign_bg"] as Color
	for y in range(23, 35):
		for x in range(32, 60):
			if x == 32 or x == 59 or y == 23 or y == 34:
				img.set_pixel(x, y, trim_c)
			elif x == 33 or x == 58 or y == 24 or y == 33:
				img.set_pixel(x, y, sign_c.darkened(0.18))
			else:
				img.set_pixel(x, y, sign_c)
	_draw_sign_emblem(img, kind)

	# Extra blacksmith forge detail: warm glowing side hearth & stack of iron bars
	if kind == "BlacksmithForge":
		for y in range(56, 67):
			for x in range(14, 26):
				if x == 14 or x == 25 or y == 56:
					img.set_pixel(x, y, Color(0.24, 0.24, 0.28))
				else:
					img.set_pixel(x, y, Color(0.98, 0.58, 0.16) if y > 60 else Color(0.75, 0.24, 0.10))

	return ImageTexture.create_from_image(_add_pixel_outline(img, c_out, 72))


static func _draw_sign_emblem(img: Image, kind: String) -> void:
	# Tiny 6x6 recognizable icon centered on the signboard (x: 43..49, y: 26..31)
	if kind == "FarmersShop":
		# Carrot / sprout emblem
		for y in range(27, 32):
			img.set_pixel(46, y, Color(0.96, 0.50, 0.14))
			if y < 30:
				img.set_pixel(45, y, Color(0.96, 0.50, 0.14))
		img.set_pixel(45, 26, Color(0.24, 0.68, 0.22))
		img.set_pixel(46, 26, Color(0.24, 0.68, 0.22))
	elif kind == "HardwareDepot":
		# Hammer emblem
		for x in range(43, 49):
			img.set_pixel(x, 27, Color(0.68, 0.72, 0.78))
		for y in range(28, 32):
			img.set_pixel(46, y, Color(0.46, 0.28, 0.14))
	elif kind == "GeneralStore":
		# Gold coin emblem
		for y in range(27, 31):
			for x in range(44, 48):
				img.set_pixel(x, y, Color(0.98, 0.84, 0.24) if (x == 45 or y == 28) else Color(0.82, 0.62, 0.14))
	elif kind == "BlacksmithForge":
		# Glowing spark/anvil emblem
		for x in range(43, 49):
			img.set_pixel(x, 28, Color(0.32, 0.34, 0.38))
		for x in range(44, 48):
			img.set_pixel(x, 29, Color(0.32, 0.34, 0.38))
		img.set_pixel(45, 26, Color(1.0, 0.72, 0.24))
		img.set_pixel(47, 27, Color(1.0, 0.72, 0.24))


static func _building_palette(kind: String) -> Dictionary:
	match kind:
		"FarmersShop":
			return {
				"r_dark": Color(0.14, 0.42, 0.20), "r_mid": Color(0.22, 0.56, 0.28), "r_hi": Color(0.34, 0.68, 0.38),
				"w_dark": Color(0.76, 0.68, 0.52), "w_mid": Color(0.90, 0.84, 0.70), "w_hi": Color(0.96, 0.92, 0.80),
				"door": Color(0.46, 0.28, 0.14), "sign_bg": Color(0.50, 0.76, 0.40),
				"wall_style": "planks", "awning": true, "flower_boxes": true,
			}
		"HardwareDepot":
			return {
				"r_dark": Color(0.50, 0.20, 0.14), "r_mid": Color(0.68, 0.29, 0.20), "r_hi": Color(0.80, 0.40, 0.28),
				"w_dark": Color(0.64, 0.56, 0.46), "w_mid": Color(0.78, 0.72, 0.64), "w_hi": Color(0.88, 0.84, 0.78),
				"door": Color(0.42, 0.25, 0.14), "sign_bg": Color(0.84, 0.58, 0.26),
				"wall_style": "planks", "awning": true, "flower_boxes": false,
			}
		"GeneralStore":
			return {
				"r_dark": Color(0.16, 0.32, 0.54), "r_mid": Color(0.24, 0.45, 0.72), "r_hi": Color(0.36, 0.58, 0.84),
				"w_dark": Color(0.78, 0.70, 0.54), "w_mid": Color(0.92, 0.86, 0.72), "w_hi": Color(0.98, 0.94, 0.84),
				"door": Color(0.48, 0.29, 0.15), "sign_bg": Color(0.94, 0.78, 0.30),
				"wall_style": "planks", "awning": true, "flower_boxes": true,
			}
		"BlacksmithForge":
			return {
				"r_dark": Color(0.20, 0.18, 0.19), "r_mid": Color(0.30, 0.27, 0.28), "r_hi": Color(0.42, 0.38, 0.39),
				"w_dark": Color(0.38, 0.36, 0.37), "w_mid": Color(0.52, 0.50, 0.50), "w_hi": Color(0.64, 0.62, 0.62),
				"door": Color(0.30, 0.20, 0.14), "sign_bg": Color(0.82, 0.48, 0.22),
				"wall_style": "stone", "awning": false, "flower_boxes": false,
			}
		"TownHouseA":
			return {
				"r_dark": Color(0.48, 0.19, 0.22), "r_mid": Color(0.65, 0.28, 0.31), "r_hi": Color(0.78, 0.39, 0.42),
				"w_dark": Color(0.66, 0.52, 0.36), "w_mid": Color(0.82, 0.68, 0.50), "w_hi": Color(0.90, 0.78, 0.62),
				"door": Color(0.34, 0.52, 0.30), "sign_bg": Color(0.78, 0.62, 0.42),
				"wall_style": "planks", "awning": false, "flower_boxes": true,
			}
		"TownHouseB":
			return {
				"r_dark": Color(0.44, 0.30, 0.14), "r_mid": Color(0.60, 0.42, 0.20), "r_hi": Color(0.74, 0.55, 0.28),
				"w_dark": Color(0.74, 0.70, 0.60), "w_mid": Color(0.90, 0.88, 0.78), "w_hi": Color(0.96, 0.95, 0.88),
				"door": Color(0.50, 0.30, 0.15), "sign_bg": Color(0.86, 0.72, 0.44),
				"wall_style": "tudor", "awning": false, "flower_boxes": true,
			}
		_: # TownHouseC
			return {
				"r_dark": Color(0.24, 0.23, 0.42), "r_mid": Color(0.35, 0.34, 0.58), "r_hi": Color(0.48, 0.47, 0.72),
				"w_dark": Color(0.46, 0.45, 0.49), "w_mid": Color(0.62, 0.60, 0.64), "w_hi": Color(0.74, 0.72, 0.76),
				"door": Color(0.44, 0.28, 0.16), "sign_bg": Color(0.74, 0.64, 0.46),
				"wall_style": "stone", "awning": false, "flower_boxes": false,
			}


static func make_npc_sheet(role: String) -> ImageTexture:
	# Uses exact 48x48 idle frames from farmer_a_sampler.png so NPC proportions & size
	# match the player identically, while giving each NPC unique hair, outfit, hat & prop!
	var fw: int = 48
	var fh: int = 48
	var sheet: Image = Image.create(fw * 2, fh, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0, 0, 0, 0))

	var base_tex: Texture2D = load("res://assets/characters/farmer_a_sampler.png") as Texture2D
	var base_img: Image = base_tex.get_image() if base_tex != null else null

	for f in range(2):
		if base_img == null:
			continue
		# Idle down row 0, frames 0 and 1 (exact matching bob)
		var frame_img: Image = base_img.get_region(Rect2i(f * fw, 0, fw, fh))
		_customize_npc_frame(frame_img, role, f)
		sheet.blit_rect(frame_img, Rect2i(0, 0, fw, fh), Vector2i(f * fw, 0))

	return ImageTexture.create_from_image(sheet)


static func _customize_npc_frame(img: Image, role: String, frame_idx: int) -> void:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var bob: int = 1 if frame_idx == 1 else 0

	var shirt_col: Color = Color(0.34, 0.60, 0.42)
	var pants_col: Color = Color(0.48, 0.38, 0.56)
	var hair_col: Color = Color(0.84, 0.86, 0.90)

	match role:
		"maya":
			shirt_col = Color(0.34, 0.60, 0.42) # sage green cardigan
			pants_col = Color(0.50, 0.38, 0.60) # lavender skirt
			hair_col = Color(0.82, 0.84, 0.89)  # silver-white hair
		"leo":
			shirt_col = Color(0.92, 0.88, 0.78) # cream merchant shirt
			pants_col = Color(0.18, 0.46, 0.64) # teal merchant coat/trousers
			hair_col = Color(0.28, 0.19, 0.13)  # dark slick hair
		"gareth":
			shirt_col = Color(0.30, 0.31, 0.36) # charcoal forge tunic
			pants_col = Color(0.52, 0.30, 0.17) # brown leather blacksmith apron
			hair_col = Color(0.20, 0.14, 0.11)  # dark espresso hair
		"finn":
			shirt_col = Color(0.22, 0.48, 0.24) # forest ranger tunic
			pants_col = Color(0.42, 0.28, 0.17) # earth-brown leather trousers
			hair_col = Color(0.56, 0.34, 0.16)  # warm chestnut hair

	# Recolor shirt, overalls, and hair while preserving original shading & highlights
	for y in range(h):
		for x in range(w):
			var p: Color = img.get_pixel(x, y)
			if p.a < 0.5:
				continue
			var lum: float = p.r * 0.299 + p.g * 0.587 + p.b * 0.114
			# Skip crisp dark outline
			if lum < 0.18:
				continue
			# Recolor blue overalls/pants
			if p.b > p.r * 1.25 and p.b > p.g * 1.08 and y >= 24:
				var factor: float = clampf(lum / 0.36, 0.55, 1.35)
				img.set_pixel(x, y, Color(clampf(pants_col.r * factor, 0.0, 1.0), clampf(pants_col.g * factor, 0.0, 1.0), clampf(pants_col.b * factor, 0.0, 1.0), p.a))
			# Recolor red shirt
			elif p.r > p.g * 1.45 and p.r > p.b * 1.45 and y >= 22 and y <= 36:
				var factor_s: float = clampf(lum / 0.40, 0.58, 1.35)
				img.set_pixel(x, y, Color(clampf(shirt_col.r * factor_s, 0.0, 1.0), clampf(shirt_col.g * factor_s, 0.0, 1.0), clampf(shirt_col.b * factor_s, 0.0, 1.0), p.a))
			# Recolor hair (top half of character, warm brown non-skin pixels)
			elif y <= 24 and p.r > p.g and p.g > p.b and p.r < 0.72:
				var factor_h: float = clampf(lum / 0.38, 0.60, 1.25)
				img.set_pixel(x, y, Color(clampf(hair_col.r * factor_h, 0.0, 1.0), clampf(hair_col.g * factor_h, 0.0, 1.0), clampf(hair_col.b * factor_h, 0.0, 1.0), p.a))

	# Add distinctive silhouette hats, spectacles, beard, apron, and held props
	var c_out: Color = Color(0.14, 0.09, 0.07)
	if role == "maya":
		# Silver hair bun on top + spectacles bridge + wooden walking cane
		for y in range(7 + bob, 11 + bob):
			for x in range(21, 28):
				if (x == 21 or x == 27) and y == 7 + bob:
					continue
				var bc: Color = Color(0.90, 0.92, 0.95) if y == 8 + bob else Color(0.74, 0.76, 0.82)
				if y == 7 + bob or x == 21 or x == 27:
					bc = c_out
				img.set_pixel(x, y, bc)
		# Spectacles bridge & side rims
		img.set_pixel(23, 21 + bob, Color(0.74, 0.84, 0.92))
		img.set_pixel(24, 21 + bob, Color(0.74, 0.84, 0.92))
		# Soft cream apron panel
		for y in range(29 + bob, 37 + bob):
			for x in range(21, 27):
				if img.get_pixel(x, y).a > 0.5:
					img.set_pixel(x, y, Color(0.94, 0.90, 0.82) if (x == 22 or x == 25) else Color(0.86, 0.81, 0.72))
		# Walking cane on right side
		for y in range(30, 42):
			img.set_pixel(32, y, Color(0.46, 0.29, 0.15))
		img.set_pixel(31, 30, Color(0.46, 0.29, 0.15))
		img.set_pixel(32, 29, Color(0.62, 0.42, 0.22))
	elif role == "leo":
		# Plumed teal merchant cap with gold band & red feather + neat mustache
		for y in range(9 + bob, 15 + bob):
			for x in range(17, 31):
				if y == 9 + bob and (x < 19 or x > 28):
					continue
				var cc: Color = Color(0.20, 0.50, 0.68)
				if y == 14 + bob:
					cc = Color(0.94, 0.78, 0.26)
				elif y == 9 + bob or x == 17 or x == 30:
					cc = c_out
				img.set_pixel(x, y, cc)
		# Red plume feather
		for fi in range(4):
			img.set_pixel(30 + (1 if fi > 1 else 0), 11 + bob - fi, Color(0.94, 0.30, 0.24))
			img.set_pixel(31 + (1 if fi > 1 else 0), 11 + bob - fi, Color(0.98, 0.52, 0.38))
		# Gold coat buttons
		img.set_pixel(24, 28 + bob, Color(0.96, 0.80, 0.26))
		img.set_pixel(24, 31 + bob, Color(0.96, 0.80, 0.26))
		# Trimmed mustache
		for x in range(21, 27):
			if x != 23 and x != 24:
				img.set_pixel(x, 24 + bob, Color(0.26, 0.17, 0.11))
	elif role == "gareth":
		# Thick bushy blacksmith beard + steel hammer in right hand
		for y in range(23 + bob, 28 + bob):
			for x in range(19, 29):
				if y == 27 + bob and (x == 19 or x == 28):
					continue
				var bd: Color = Color(0.26, 0.18, 0.13) if x != 23 else Color(0.18, 0.12, 0.09)
				if y == 27 + bob or x == 19 or x == 28:
					bd = c_out
				img.set_pixel(x, y, bd)
		# Blacksmith hammer held beside him
		for y in range(27, 36):
			img.set_pixel(33, y, Color(0.46, 0.28, 0.14))
		for y in range(24, 28):
			for x in range(31, 37):
				if y == 24 or y == 27 or x == 31 or x == 36:
					img.set_pixel(x, y, c_out)
				else:
					img.set_pixel(x, y, Color(0.72, 0.76, 0.82) if y == 25 else Color(0.50, 0.54, 0.60))
	elif role == "finn":
		# Green ranger cap with gold feather + diagonal quiver strap
		for y in range(9 + bob, 15 + bob):
			for x in range(17, 31):
				if y == 9 + bob and (x < 20 or x > 28):
					continue
				var fc: Color = Color(0.20, 0.48, 0.22)
				if y == 14 + bob:
					fc = Color(0.44, 0.28, 0.15)
				elif y == 9 + bob or x == 17 or x == 30:
					fc = c_out
				img.set_pixel(x, y, fc)
		# Golden feather
		img.set_pixel(16, 10 + bob, Color(0.96, 0.86, 0.30))
		img.set_pixel(15, 9 + bob, Color(0.96, 0.86, 0.30))
		# Diagonal leather quiver strap
		for i in range(8):
			var sx: int = 20 + i
			var sy: int = 26 + bob + i
			if sx < w and sy < h and img.get_pixel(sx, sy).a > 0.5:
				img.set_pixel(sx, sy, Color(0.54, 0.34, 0.18))


static func _add_pixel_outline(img: Image, outline_col: Color, max_y: int) -> Image:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var out_img: Image = img.duplicate() as Image
	for y in range(1, h - 1):
		if y >= max_y:
			continue
		for x in range(1, w - 1):
			if img.get_pixel(x, y).a < 0.5:
				var neighbor: bool = (
					img.get_pixel(x - 1, y).a > 0.8 or
					img.get_pixel(x + 1, y).a > 0.8 or
					img.get_pixel(x, y - 1).a > 0.8 or
					img.get_pixel(x, y + 1).a > 0.8
				)
				if neighbor:
					out_img.set_pixel(x, y, outline_col)
	return out_img
