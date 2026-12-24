extends Node2D
## SqlFarm v2 — Expanded Overworld (2600 x 1700)
## Zones:
##   1. Homestead & Pond (NW): Larger house yard, Pond (draw water), 8x6 farm grid
##   2. Whispering Forest (SW): 18 harvestable trees (oak & pine -> stump -> regrow)
##   3. Stone Quarry (SE): 16 harvestable stone & iron ore rocks (-> rubble -> respawn)
##   4. Riverbrook Town (NE): 3 shops, Craftsman Forge, 3 random houses, 3 tip NPCs, fountain plaza

const PlotTileScript: GDScript = preload("res://scripts/plot_tile.gd")
const PlayerScript: GDScript = preload("res://scripts/player.gd")
const HarvestNodeScript: GDScript = preload("res://scripts/harvest_node.gd")

const WORLD_W: float = 2600.0
const WORLD_H: float = 1700.0

const GRID_W: int = 8
const GRID_H: int = 6
const TILE_SIZE: float = 64.0
const GRID_ORIGIN: Vector2 = Vector2(460, 290)
const SYNC_INTERVAL: float = 2.0

var player: CharacterBody2D
var cam: Camera2D
var tiles: Dictionary = {} # "x,y" -> Area2D
var selected_plot: Vector2i = Vector2i(2, 1)

var state: Dictionary = {}
var logged_in: bool = false
var sync_timer: float = 0.0
var sync_in_flight: bool = false
var active_shop: String = "GeneralStore"

# UI references
var ui_layer: CanvasLayer
var hud_root: Control
var login_overlay: PanelContainer
var login_user: LineEdit
var login_pass: LineEdit
var login_status: Label
var login_accounts_box: VBoxContainer

var lbl_player: Label
var lbl_coins: Label
var lbl_water: Label
var lbl_storage: Label
var lbl_season: Label
var lbl_zone: Label
var lbl_prompt: Label
var lbl_toast: Label
var toast_timer: float = 0.0

var interactables: Array[Dictionary] = []
var active_interactable: Dictionary = {}

var lbl_plot_info: Label
var seed_option: OptionButton
var hotbar_box: HBoxContainer

var modal_panel: PanelContainer
var modal_title: Label
var modal_body: VBoxContainer

var icon_cache: Dictionary = {}


func _ready() -> void:
	_build_world()
	_build_ui()
	_show_login()
	_refresh_accounts()


func _process(delta: float) -> void:
	if toast_timer > 0.0:
		toast_timer -= delta
		if toast_timer <= 0.0 and lbl_toast != null:
			lbl_toast.text = ""
	if logged_in:
		_update_zone_label()
		_update_nearby_interactable()
		if not sync_in_flight:
			sync_timer += delta
			if sync_timer >= SYNC_INTERVAL:
				sync_timer = 0.0
				_sync_state()


func _unhandled_input(event: InputEvent) -> void:
	if not logged_in:
		return
	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.keycode == KEY_F5:
				_save_state()
			elif ke.keycode == KEY_ESCAPE and modal_panel.visible:
				_close_modal()
			elif (ke.keycode == KEY_ENTER or ke.keycode == KEY_KP_ENTER):
				if modal_panel.visible:
					_close_modal()
				elif not active_interactable.is_empty():
					var cb: Callable = active_interactable["action"] as Callable
					cb.call()


# ==================== WORLD (2600 x 1700) ====================

func _build_world() -> void:
	# 1. Zone Ground Surfaces
	# Homestead Yard (NW) - lush bright grass
	_add_rect(Vector2(0, 0), Vector2(1350, 1020), Color(0.34, 0.57, 0.26))
	# Whispering Forest (SW) - deeper woodland grass
	_add_rect(Vector2(0, 1020), Vector2(1350, 680), Color(0.22, 0.42, 0.19))
	# Stone Quarry (SE) - slate/gravel terrain
	_add_rect(Vector2(1350, 1020), Vector2(1250, 680), Color(0.46, 0.45, 0.43))
	# Riverbrook Town (NE) - warm meadow grass
	_add_rect(Vector2(1350, 0), Vector2(1250, 1020), Color(0.37, 0.58, 0.29))
	# Town cobblestone central plaza
	_add_rect(Vector2(1500, 320), Vector2(920, 380), Color(0.68, 0.65, 0.59, 0.85))
	_add_rect(Vector2(1514, 334), Vector2(892, 352), Color(0.75, 0.72, 0.66, 0.85))

	# Connecting Dirt Roads
	# East-West main road (Homestead -> Town)
	_add_rect(Vector2(180, 740), Vector2(2150, 68), Color(0.75, 0.63, 0.42, 0.8))
	# North-South west road (Homestead -> Forest)
	_add_rect(Vector2(620, 680), Vector2(68, 860), Color(0.72, 0.6, 0.39, 0.75))
	# North-South east road (Town -> Quarry)
	_add_rect(Vector2(1920, 680), Vector2(68, 840), Color(0.7, 0.61, 0.46, 0.75))
	# East-West south road (Forest -> Quarry)
	_add_rect(Vector2(620, 1280), Vector2(1368, 60), Color(0.68, 0.59, 0.44, 0.68))

	# Zone Sign Headers
	_add_world_banner("HOMESTEAD & FARM", Vector2(460, 72))
	_add_world_banner("WHISPERING FOREST (Click Trees for Wood)", Vector2(250, 1045))
	_add_world_banner("STONE QUARRY (Click Rocks for Stone / Iron Ore)", Vector2(1590, 1045))
	_add_world_banner("RIVERBROOK TOWN (Shops, Forge & NPCs)", Vector2(1700, 68))

	# ---------- ZONE 1: HOMESTEAD, POND & 8x6 FARM ----------
	# Big cozy farmhouse porch / yard backing
	_add_rect(Vector2(105, 130), Vector2(300, 210), Color(0.45, 0.63, 0.3, 0.65))
	_add_clickable_sprite("res://assets/buildings/farmhouse_1.png", Vector2(250, 210), Vector2(2.1, 2.1), "FARMHOUSE (Save / Rest)", func() -> void: _save_state(), Vector2(150, 75), true, "Save Game at Farmhouse", 130.0)
	_add_prop("res://assets/environment/signs/mailbox.png", Vector2(345, 290), Vector2(1.4, 1.4))
	_add_prop("res://assets/environment/home_furniture/bench_park.png", Vector2(170, 310), Vector2(1.4, 1.4))
	_add_prop("res://assets/environment/lights/lantern_post.png", Vector2(380, 250), Vector2(1.4, 1.4))
	_add_prop("res://assets/environment/field_furniture/scarecrow_classic_2f.png", Vector2(420, 380), Vector2(1.4, 1.4))
	_add_prop("res://assets/environment/field_furniture/hay_bale.png", Vector2(1025, 360), Vector2(1.5, 1.5))
	_add_prop("res://assets/environment/field_furniture/hay_bale.png", Vector2(1065, 380), Vector2(1.4, 1.4))
	_add_prop("res://assets/environment/signs/signpost_arrows.png", Vector2(695, 725), Vector2(1.5, 1.5))

	# Pond in the expanded Homestead yard (solid + click or press ENTER to draw water!)
	_add_clickable_sprite("res://assets/generated/pond.png", Vector2(235, 560), Vector2(1.2, 1.2), "POND (Click / ENTER: Draw Water)", func() -> void: _well_draw(), Vector2(210, 120), true, "Draw Water from Pond", 165.0)
	_add_prop("res://assets/environment/storage_furniture/barrel.png", Vector2(375, 540), Vector2(1.5, 1.5))
	_add_prop("res://assets/environment/lights/lantern_post.png", Vector2(365, 625), Vector2(1.4, 1.4))

	# 8x6 Normalized Farm & Settlement Grid
	_add_rect(GRID_ORIGIN - Vector2(10, 10), Vector2(GRID_W * TILE_SIZE + 20, GRID_H * TILE_SIZE + 20), Color(0.24, 0.17, 0.1, 0.65))
	for py in range(GRID_H):
		for px in range(GRID_W):
			var tile: Area2D = PlotTileScript.new() as Area2D
			tile.set("gx", px)
			tile.set("gy", py)
			tile.position = GRID_ORIGIN + Vector2(px * TILE_SIZE, py * TILE_SIZE)
			tile.connect("tile_clicked", Callable(self, "_on_tile_clicked"))
			add_child(tile)
			tiles["%d,%d" % [px, py]] = tile
	var init_tile: Area2D = tiles["%d,%d" % [selected_plot.x, selected_plot.y]] as Area2D
	init_tile.call("set_selected", true)

	# ---------- ZONE 2: WHISPERING FOREST (18 Harvestable Trees) ----------
	var tree_spots: Array[Vector2] = [
		Vector2(120, 1140), Vector2(250, 1190), Vector2(390, 1130), Vector2(510, 1210),
		Vector2(110, 1320), Vector2(290, 1360), Vector2(460, 1390), Vector2(150, 1520),
		Vector2(330, 1550), Vector2(520, 1540), Vector2(780, 1150), Vector2(920, 1120),
		Vector2(1080, 1160), Vector2(1210, 1200), Vector2(810, 1440), Vector2(980, 1480),
		Vector2(1150, 1430), Vector2(1240, 1560),
	]
	var tree_variants: Array[String] = [
		"res://assets/environment/forest_trees/oak_spring.png",
		"res://assets/generated/pine_tree.png",
		"res://assets/environment/forest_trees/oak_summer.png",
		"res://assets/environment/forest_trees/oak_fall.png",
	]
	for i in range(tree_spots.size()):
		var tnode: Area2D = HarvestNodeScript.new() as Area2D
		tnode.position = tree_spots[i]
		tnode.set("resource_name", "wood")
		tnode.set("full_tex_path", tree_variants[i % tree_variants.size()])
		tnode.set("depleted_tex_path", "res://assets/generated/tree_stump.png")
		tnode.set("full_scale", Vector2(1.4, 1.4))
		tnode.set("depleted_scale", Vector2(1.05, 1.05))
		tnode.set("solid_size", Vector2(32, 20))
		tnode.set("solid_offset", Vector2(0, 6))
		tnode.connect("node_harvested", Callable(self, "_on_world_harvest"))
		add_child(tnode)
		interactables.append({
			"pos": tree_spots[i],
			"radius": 92.0,
			"prompt": "Chop Wood",
			"action": func() -> void: tnode.call("harvest"),
			"node": tnode,
		})

	# ---------- ZONE 3: STONE QUARRY (16 Stone & Iron Ore Boulders) ----------
	var rock_spots: Array[Vector2] = [
		Vector2(1490, 1160), Vector2(1620, 1190), Vector2(1770, 1140), Vector2(2090, 1150),
		Vector2(2260, 1180), Vector2(2430, 1150), Vector2(1520, 1390), Vector2(1690, 1420),
		Vector2(1820, 1460), Vector2(2060, 1410), Vector2(2230, 1460), Vector2(2420, 1380),
		Vector2(1560, 1560), Vector2(1790, 1580), Vector2(2150, 1580), Vector2(2390, 1550),
	]
	for j in range(rock_spots.size()):
		var is_iron: bool = (j % 3 == 1)
		var rnode: Area2D = HarvestNodeScript.new() as Area2D
		rnode.position = rock_spots[j]
		rnode.set("resource_name", "iron_ore" if is_iron else "stone")
		rnode.set("full_tex_path", "res://assets/generated/rock_iron.png" if is_iron else "res://assets/generated/rock_stone.png")
		rnode.set("depleted_tex_path", "res://assets/generated/rock_rubble.png")
		rnode.set("full_scale", Vector2(1.3, 1.3))
		rnode.set("depleted_scale", Vector2(1.05, 1.05))
		rnode.set("solid_size", Vector2(44, 28))
		rnode.set("solid_offset", Vector2(0, -6))
		rnode.connect("node_harvested", Callable(self, "_on_world_harvest"))
		add_child(rnode)
		interactables.append({
			"pos": rock_spots[j],
			"radius": 92.0,
			"prompt": "Mine Iron Ore" if is_iron else "Mine Stone",
			"action": func() -> void: rnode.call("harvest"),
			"node": rnode,
		})

	# ---------- ZONE 4: RIVERBROOK TOWN ----------
	# 3 Walkable Shops (solid buildings + press ENTER at door)
	_add_clickable_sprite("res://assets/generated/shop_farmers.png", Vector2(1620, 235), Vector2(1.5, 1.5), "FARMERS SHOP (Seeds)", func() -> void:
		active_shop = "FarmersShop"
		_open_market_panel()
	, Vector2(130, 80), true, "Enter Farmers Shop", 125.0)
	_add_clickable_sprite("res://assets/generated/shop_hardware.png", Vector2(1855, 235), Vector2(1.5, 1.5), "HARDWARE DEPOT (Tools)", func() -> void:
		active_shop = "HardwareDepot"
		_open_market_panel()
	, Vector2(130, 80), true, "Enter Hardware Depot", 125.0)
	_add_clickable_sprite("res://assets/generated/shop_general.png", Vector2(2090, 235), Vector2(1.5, 1.5), "GENERAL STORE (Buy / Sell)", func() -> void:
		active_shop = "GeneralStore"
		_open_market_panel()
	, Vector2(130, 80), true, "Enter General Store", 125.0)

	# Town Forge / Crafter Workshop
	_add_clickable_sprite("res://assets/generated/shop_forge.png", Vector2(2330, 235), Vector2(1.5, 1.5), "BLACKSMITH FORGE (Craft Tools)", func() -> void:
		_open_crafter_panel()
	, Vector2(130, 80), true, "Enter Blacksmith Forge", 125.0)
	_add_prop("res://assets/generated/anvil.png", Vector2(2395, 345), Vector2(1.2, 1.2))
	_add_solid_box(Vector2(2395, 348), Vector2(44, 24))

	# Town Plaza Fountain (solid) & Furniture
	_add_prop("res://assets/generated/fountain.png", Vector2(1960, 505), Vector2(1.45, 1.45))
	_add_solid_box(Vector2(1960, 520), Vector2(88, 48))
	_add_prop("res://assets/environment/home_furniture/bench_park.png", Vector2(1810, 505), Vector2(1.3, 1.3))
	_add_prop("res://assets/environment/home_furniture/bench_park.png", Vector2(2110, 505), Vector2(1.3, 1.3))
	_add_prop("res://assets/environment/lights/lantern_post.png", Vector2(1545, 365), Vector2(1.4, 1.4))
	_add_prop("res://assets/environment/lights/lantern_post.png", Vector2(2365, 365), Vector2(1.4, 1.4))

	# Random Cozy Town Houses (bottom edge of town)
	_add_clickable_sprite("res://assets/generated/town_house_a.png", Vector2(1595, 870), Vector2(1.45, 1.45), "COTTAGE", func() -> void:
		_open_tip_dialog("Cottage Resident", "Hi! Plant seasonal crops to earn a +25% bonus when selling at the General Store.\nPress ENTER anytime to close dialogues!")
	, Vector2(126, 76), true, "Knock on Cottage Door", 120.0)
	_add_clickable_sprite("res://assets/generated/town_house_b.png", Vector2(1820, 870), Vector2(1.45, 1.45), "BAKER'S HOUSE", func() -> void:
		_open_tip_dialog("Local Baker", "Wheat grows super fast in any season — great for quick coins early on!\nOnce you hit Level 2, build a Sawmill to turn wood into planks.")
	, Vector2(126, 76), true, "Talk to Local Baker", 120.0)
	_add_clickable_sprite("res://assets/generated/town_house_c.png", Vector2(2195, 870), Vector2(1.45, 1.45), "MINER'S HOUSE", func() -> void:
		_open_tip_dialog("Retired Miner", "Head south of town to the Stone Quarry!\nGolden-veined rocks give Iron Ore — great for crafting upgraded tools.")
	, Vector2(126, 76), true, "Talk to Retired Miner", 120.0)

	# 3 Town Tip NPCs + Crafter NPC (solid + press ENTER for dialogue!)
	_add_npc(Vector2(1685, 470), Color(0.75, 1.0, 0.72), "ELDER MAYA\n(Tips)", "Talk to Elder Maya", func() -> void:
		_open_tip_dialog("Elder Maya", "Tips for your farm:\n• Click or press ENTER at your Pond to refill Water_Reserve.\n• Fertile plots (dark soil) grow crops 35% faster.\n• Build a Sawmill on your farm grid to turn 2 Wood into Planks!")
	)
	_add_npc(Vector2(2040, 415), Color(1.0, 0.88, 0.56), "TRADER LEO\n(Economy Tips)", "Talk to Trader Leo", func() -> void:
		_open_tip_dialog("Trader Leo", "Economy tips:\n• Check 'SQL' -> crop-profitability to see the best coins/sec!\n• Upgrade your Market building on the farm grid for +10% sell prices per level.")
	)
	_add_npc(Vector2(2265, 445), Color(1.0, 0.72, 0.55), "SMITH GARETH\n(Craft Tools)", "Craft Tools with Smith Gareth", func() -> void:
		_open_crafter_panel()
	)
	_add_npc(Vector2(1745, 625), Color(0.68, 0.88, 1.0), "RANGER FINN\n(Forest Tips)", "Talk to Ranger Finn", func() -> void:
		_open_tip_dialog("Ranger Finn", "Need materials?\n• West-South is the Whispering Forest (18 trees that regrow in 12s).\n• Walk up to a tree and press ENTER to chop it!\n• Craft an Axe at Gareth's Forge to get +1 bonus wood per chop!")
	)

	# ---------- PLAYER + CAMERA2D ----------
	player = PlayerScript.new() as CharacterBody2D
	player.position = Vector2(560, 740)
	add_child(player)

	cam = Camera2D.new()
	cam.limit_left = 0
	cam.limit_top = 0
	cam.limit_right = int(WORLD_W)
	cam.limit_bottom = int(WORLD_H)
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 6.0
	player.add_child(cam)


func _add_rect(pos: Vector2, sz: Vector2, col: Color) -> void:
	var r: ColorRect = ColorRect.new()
	r.position = pos
	r.size = sz
	r.color = col
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(r)


func _add_world_banner(txt: String, pos: Vector2) -> void:
	var l: Label = Label.new()
	l.text = txt
	l.position = pos
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_color_override("font_color", Color(1.0, 0.94, 0.72))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	add_child(l)


func _add_prop(path: String, pos: Vector2, scl: Vector2) -> void:
	var tex: Texture2D = _load_tex(path)
	if tex == null:
		return
	var s: Sprite2D = Sprite2D.new()
	s.texture = tex
	s.position = pos
	s.scale = scl
	add_child(s)


func _add_solid_box(pos: Vector2, sz: Vector2) -> void:
	var sb: StaticBody2D = StaticBody2D.new()
	sb.position = pos
	var cs: CollisionShape2D = CollisionShape2D.new()
	var rs: RectangleShape2D = RectangleShape2D.new()
	rs.size = sz
	cs.shape = rs
	sb.add_child(cs)
	add_child(sb)


func _add_clickable_sprite(path: String, pos: Vector2, scl: Vector2, caption: String, cb: Callable, solid_sz: Vector2 = Vector2.ZERO, register_interact: bool = false, prompt_txt: String = "", interact_radius: float = 115.0) -> void:
	var holder: Node2D = Node2D.new()
	holder.position = pos
	add_child(holder)

	var tex: Texture2D = _load_tex(path)
	var half: Vector2 = Vector2(70, 60)
	if tex != null:
		var sp: Sprite2D = Sprite2D.new()
		sp.texture = tex
		sp.scale = scl
		holder.add_child(sp)
		half = tex.get_size() * scl * 0.5

	if solid_sz.x > 0.0 and solid_sz.y > 0.0:
		_add_solid_box(pos + Vector2(0, 14), solid_sz)

	if register_interact:
		interactables.append({
			"pos": pos + Vector2(0, 20),
			"radius": interact_radius,
			"prompt": prompt_txt if prompt_txt != "" else caption,
			"action": cb,
			"node": null,
		})

	var btn: Button = Button.new()
	btn.flat = true
	btn.position = -half
	btn.size = half * 2.0
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.pressed.connect(func() -> void:
		if logged_in:
			cb.call()
	)
	holder.add_child(btn)

	var lbl: Label = Label.new()
	lbl.text = caption
	lbl.position = Vector2(-100, half.y - 4)
	lbl.size = Vector2(200, 22)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.82))
	lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	holder.add_child(lbl)


func _add_npc(pos: Vector2, tint: Color, caption: String, prompt_txt: String, cb: Callable) -> void:
	var holder: Node2D = Node2D.new()
	holder.position = pos
	add_child(holder)

	var sp: Sprite2D = Sprite2D.new()
	sp.texture = _load_tex("res://assets/characters/farmer_a_sampler.png")
	sp.hframes = 6
	sp.vframes = 16
	sp.frame_coords = Vector2i(0, 0)
	sp.scale = Vector2(1.45, 1.45)
	sp.modulate = tint
	holder.add_child(sp)

	_add_solid_box(pos + Vector2(0, 14), Vector2(28, 22))
	interactables.append({
		"pos": pos,
		"radius": 95.0,
		"prompt": prompt_txt,
		"action": cb,
		"node": null,
	})

	var lbl: Label = Label.new()
	lbl.text = caption
	lbl.position = Vector2(-68, 24)
	lbl.size = Vector2(136, 36)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.84))
	lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	holder.add_child(lbl)

	var btn: Button = Button.new()
	btn.flat = true
	btn.position = Vector2(-36, -42)
	btn.size = Vector2(72, 100)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.pressed.connect(func() -> void:
		if logged_in:
			cb.call()
	)
	holder.add_child(btn)


# ==================== HUD & UI ====================

func _build_ui() -> void:
	ui_layer = CanvasLayer.new()
	add_child(ui_layer)

	hud_root = Control.new()
	hud_root.size = Vector2(1280, 720)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(hud_root)

	# Top Bar
	var top_bar: PanelContainer = PanelContainer.new()
	top_bar.size = Vector2(1280, 44)
	top_bar.add_theme_stylebox_override("panel", _wood_style(Color(0.22, 0.14, 0.09, 0.95)))
	hud_root.add_child(top_bar)

	var th: HBoxContainer = HBoxContainer.new()
	th.add_theme_constant_override("separation", 6)
	top_bar.add_child(th)

	lbl_player = _hud_lbl("-")
	lbl_coins = _hud_lbl("Coins:0")
	lbl_water = _hud_lbl("W:0")
	lbl_storage = _hud_lbl("Cap:0/0")
	lbl_season = _hud_lbl("SPR")
	lbl_zone = _hud_lbl("[Homestead]")
	th.add_child(lbl_player)
	th.add_child(lbl_coins)
	th.add_child(lbl_water)
	th.add_child(lbl_storage)
	th.add_child(lbl_season)
	th.add_child(lbl_zone)
	th.add_child(_btn("Season+", func() -> void: _next_season()))

	var spc: Control = Control.new()
	spc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	th.add_child(spc)

	# Quick Zone Teleport buttons (in addition to walking!)
	th.add_child(_btn("Farm", func() -> void: _go_to(Vector2(560, 740))))
	th.add_child(_btn("Forest", func() -> void: _go_to(Vector2(650, 1280))))
	th.add_child(_btn("Quarry", func() -> void: _go_to(Vector2(1950, 1280))))
	th.add_child(_btn("Town", func() -> void: _go_to(Vector2(1960, 620))))

	th.add_child(_btn("Build", func() -> void: _open_buildings_panel()))
	th.add_child(_btn("Craft", func() -> void: _open_crafter_panel()))
	th.add_child(_btn("Quests", func() -> void: _open_quests_panel()))
	th.add_child(_btn("Inv", func() -> void: _open_inventory_panel()))
	th.add_child(_btn("SQL", func() -> void: _open_sql_panel()))
	th.add_child(_btn("Save", func() -> void: _save_state()))
	th.add_child(_btn("Out", func() -> void: _logout()))

	# Plot Action Bar (bottom-center above hotbar)
	var plot_bar: PanelContainer = PanelContainer.new()
	plot_bar.position = Vector2(185, 594)
	plot_bar.size = Vector2(910, 44)
	plot_bar.add_theme_stylebox_override("panel", _wood_style(Color(0.22, 0.14, 0.09, 0.92)))
	hud_root.add_child(plot_bar)

	var ph: HBoxContainer = HBoxContainer.new()
	ph.add_theme_constant_override("separation", 6)
	ph.alignment = BoxContainer.ALIGNMENT_CENTER
	plot_bar.add_child(ph)

	lbl_plot_info = _hud_lbl("Plot (2,1)")
	ph.add_child(lbl_plot_info)
	ph.add_child(_btn("Unlock", func() -> void: _farm_unlock()))

	seed_option = OptionButton.new()
	seed_option.custom_minimum_size = Vector2(135, 28)
	ph.add_child(seed_option)

	ph.add_child(_btn("Plant", func() -> void: _farm_plant()))
	ph.add_child(_btn("Water", func() -> void: _farm_water()))
	ph.add_child(_btn("Fertilize", func() -> void: _farm_fertilize()))
	ph.add_child(_btn("Harvest", func() -> void: _farm_harvest()))
	ph.add_child(_btn("Build Here", func() -> void: _open_buildings_panel()))

	# Nearby Interact Prompt (shows when player is close to a tree, rock, pond, shop, or NPC)
	lbl_prompt = Label.new()
	lbl_prompt.position = Vector2(280, 526)
	lbl_prompt.size = Vector2(720, 28)
	lbl_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_prompt.add_theme_font_size_override("font_size", 15)
	lbl_prompt.add_theme_color_override("font_color", Color(0.62, 1.0, 0.65))
	lbl_prompt.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.98))
	hud_root.add_child(lbl_prompt)

	# Toast Notification
	lbl_toast = Label.new()
	lbl_toast.position = Vector2(200, 560)
	lbl_toast.size = Vector2(880, 26)
	lbl_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_toast.add_theme_font_size_override("font_size", 14)
	lbl_toast.add_theme_color_override("font_color", Color(1.0, 0.92, 0.48))
	lbl_toast.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	hud_root.add_child(lbl_toast)

	# Bottom Hotbar
	var hb_panel: PanelContainer = PanelContainer.new()
	hb_panel.position = Vector2(140, 646)
	hb_panel.size = Vector2(1000, 66)
	hb_panel.add_theme_stylebox_override("panel", _wood_style(Color(0.18, 0.12, 0.08, 0.94)))
	hud_root.add_child(hb_panel)

	hotbar_box = HBoxContainer.new()
	hotbar_box.add_theme_constant_override("separation", 6)
	hotbar_box.alignment = BoxContainer.ALIGNMENT_CENTER
	hb_panel.add_child(hotbar_box)

	# Modal Panel
	modal_panel = PanelContainer.new()
	modal_panel.position = Vector2(145, 60)
	modal_panel.size = Vector2(990, 530)
	modal_panel.visible = false
	modal_panel.add_theme_stylebox_override("panel", _wood_style(Color(0.16, 0.12, 0.08, 0.98)))
	ui_layer.add_child(modal_panel)

	var mv: VBoxContainer = VBoxContainer.new()
	mv.add_theme_constant_override("separation", 8)
	modal_panel.add_child(mv)

	var hdr: HBoxContainer = HBoxContainer.new()
	mv.add_child(hdr)

	modal_title = Label.new()
	modal_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modal_title.add_theme_font_size_override("font_size", 18)
	modal_title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.54))
	hdr.add_child(modal_title)
	hdr.add_child(_btn("X Close", func() -> void: _close_modal()))

	var sc: ScrollContainer = ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mv.add_child(sc)

	modal_body = VBoxContainer.new()
	modal_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modal_body.add_theme_constant_override("separation", 8)
	sc.add_child(modal_body)

	_build_login_overlay()


func _build_login_overlay() -> void:
	login_overlay = PanelContainer.new()
	login_overlay.position = Vector2(370, 125)
	login_overlay.size = Vector2(540, 460)
	login_overlay.add_theme_stylebox_override("panel", _wood_style(Color(0.16, 0.12, 0.08, 0.98)))
	ui_layer.add_child(login_overlay)

	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	login_overlay.add_child(v)

	var t: Label = Label.new()
	t.text = "SqlFarm v2 — Expanded World Edition"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 22)
	t.add_theme_color_override("font_color", Color(1.0, 0.88, 0.52))
	v.add_child(t)

	var sub: Label = Label.new()
	sub.text = "Homestead + Pond | Whispering Forest | Stone Quarry | Riverbrook Town"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 11)
	v.add_child(sub)

	login_user = LineEdit.new()
	login_user.placeholder_text = "Username (min 2 chars)"
	v.add_child(login_user)

	login_pass = LineEdit.new()
	login_pass.placeholder_text = "Password (min 2 chars)"
	login_pass.secret = true
	v.add_child(login_pass)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 12)
	hb.add_child(_btn("Login", func() -> void: _do_login()))
	hb.add_child(_btn("Register New Account", func() -> void: _do_register()))
	v.add_child(hb)

	login_status = Label.new()
	login_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	login_status.autowrap_mode = TextServer.AUTOWRAP_WORD
	login_status.add_theme_color_override("font_color", Color(1.0, 0.72, 0.5))
	v.add_child(login_status)

	v.add_child(_text_lbl("Existing Accounts:"))
	var sc: ScrollContainer = ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sc)

	login_accounts_box = VBoxContainer.new()
	login_accounts_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(login_accounts_box)


# ==================== ZONE & AUTH ====================

func _go_to(pos: Vector2) -> void:
	player.position = pos
	_toast("Traveled to %s" % _zone_name_at(pos))


func _zone_name_at(pos: Vector2) -> String:
	if pos.x < 1350.0 and pos.y < 1020.0:
		return "Homestead"
	elif pos.x < 1350.0 and pos.y >= 1020.0:
		return "Forest"
	elif pos.x >= 1350.0 and pos.y < 1020.0:
		return "Town"
	return "Quarry"


func _update_zone_label() -> void:
	if lbl_zone != null:
		lbl_zone.text = "[%s]" % _zone_name_at(player.position)


func _update_nearby_interactable() -> void:
	if modal_panel.visible or lbl_prompt == null:
		active_interactable = {}
		if lbl_prompt != null:
			lbl_prompt.text = ""
		return
	var best_dist: float = 999999.0
	var best: Dictionary = {}
	for entry: Dictionary in interactables:
		var n: Variant = entry.get("node", null)
		if n != null and bool(n.get("is_depleted")):
			continue
		var d: float = player.position.distance_to(entry["pos"] as Vector2)
		var rad: float = float(entry["radius"])
		if d <= rad and d < best_dist:
			best_dist = d
			best = entry
	active_interactable = best
	if best.is_empty():
		lbl_prompt.text = ""
	else:
		lbl_prompt.text = "[ENTER] %s" % str(best["prompt"])


func _show_login() -> void:
	logged_in = false
	player.set("can_move", false)
	hud_root.visible = false
	modal_panel.visible = false
	login_overlay.visible = true


func _refresh_accounts() -> void:
	Api.get_json("/players", func(ok: bool, data: Variant, _c: int) -> void:
		_clear(login_accounts_box)
		var d: Dictionary = data as Dictionary
		if not ok:
			login_status.text = str(d.get("detail", "Backend offline"))
			return
		var arr: Array = d.get("players", []) as Array
		if arr.is_empty():
			login_accounts_box.add_child(_text_lbl("(No players yet — register one above!)"))
			return
		for p_v: Variant in arr:
			var p: Dictionary = p_v as Dictionary
			var uname: String = str(p.get("PlayerName", ""))
			var b: Button = Button.new()
			b.text = "%s | Lv%s | Coins: %s | Season: %s" % [uname, p.get("Level", 1), p.get("Coins", 0), p.get("Current_Season", "spring")]
			b.pressed.connect(func() -> void: login_user.text = uname)
			login_accounts_box.add_child(b)
	)


func _do_login() -> void:
	var u: String = login_user.text.strip_edges()
	var pw: String = login_pass.text
	if u.length() < 2 or pw.length() < 2:
		login_status.text = "Enter username and password."
		return
	Api.post_json("/auth/login", {"username": u, "password": pw}, func(ok: bool, data: Variant, _c: int) -> void:
		var d: Dictionary = data as Dictionary
		if not ok:
			login_status.text = str(d.get("detail", "Login failed"))
			return
		Api.token = str(d["token"])
		_apply_state(d["state"] as Dictionary, true)
		logged_in = true
		player.set("can_move", true)
		login_overlay.visible = false
		hud_root.visible = true
		_toast("Welcome back, %s! Use WASD/Arrows to explore Farm, Forest, Quarry & Town." % u)
	)


func _do_register() -> void:
	var u: String = login_user.text.strip_edges()
	var pw: String = login_pass.text
	if u.length() < 2 or pw.length() < 2:
		login_status.text = "Enter username and password."
		return
	Api.post_json("/auth/register", {"username": u, "password": pw}, func(ok: bool, data: Variant, _c: int) -> void:
		var d: Dictionary = data as Dictionary
		if not ok:
			login_status.text = str(d.get("detail", "Register failed"))
			return
		Api.token = str(d["token"])
		_apply_state(d["state"] as Dictionary, true)
		logged_in = true
		player.set("can_move", true)
		login_overlay.visible = false
		hud_root.visible = true
		_toast("Account '%s' created! Explore with WASD/Arrows or top zone buttons." % u)
	)


func _logout() -> void:
	_save_state(func() -> void:
		Api.post_json("/auth/logout", {}, func(_ok: bool, _d: Variant, _c: int) -> void:
			Api.token = ""
			state = {}
			_show_login()
			_refresh_accounts()
		)
	)


# ==================== STATE SYNC ====================

func _sync_state() -> void:
	sync_in_flight = true
	Api.get_json("/state", func(ok: bool, data: Variant, _c: int) -> void:
		sync_in_flight = false
		if ok:
			_apply_state(data as Dictionary, false)
	)


func _save_state(after: Callable = Callable()) -> void:
	Api.post_json("/state/save", {"pos_x": player.position.x, "pos_y": player.position.y}, func(ok: bool, data: Variant, _c: int) -> void:
		var d: Dictionary = data as Dictionary
		if ok:
			_apply_state(d["state"] as Dictionary, false)
			_toast(str(d.get("message", "Saved!")))
		else:
			_toast(str(d.get("detail", "Save failed")))
		if after.is_valid():
			after.call()
	)


func _next_season() -> void:
	Api.post_json("/state/next-season", {}, func(ok: bool, data: Variant, _c: int) -> void:
		var d: Dictionary = data as Dictionary
		_toast(str(d.get("message", d.get("detail", ""))))
		if ok:
			_apply_state(d["state"] as Dictionary, false)
	)


func _apply_state(new_state: Dictionary, move_player: bool) -> void:
	state = new_state
	var p: Dictionary = state.get("player", {}) as Dictionary
	if p.is_empty():
		return

	if move_player:
		var px: float = float(p.get("Pos_x", 560.0))
		var py: float = float(p.get("Pos_y", 740.0))
		player.position = Vector2(clampf(px, 40.0, WORLD_W - 40.0), clampf(py, 60.0, WORLD_H - 40.0))

	lbl_player.text = "%s Lv%s" % [p.get("PlayerName", "-"), p.get("Level", 1)]
	lbl_coins.text = "Coins:%s" % str(p.get("Coins", 0))
	lbl_water.text = "W:%s" % str(p.get("Water_Reserve", 0))
	lbl_storage.text = "Cap:%s/%s" % [p.get("Storage_Used", 0), p.get("Storage_Cap", 60)]
	lbl_season.text = "%s D%s" % [str(p.get("Current_Season", "spring")).substr(0, 3).to_upper(), p.get("Day_Number", 1)]

	var plots_arr: Array = state.get("plots", []) as Array
	for pd_v: Variant in plots_arr:
		var pd: Dictionary = pd_v as Dictionary
		var key: String = "%d,%d" % [int(pd["Pos_x"]), int(pd["Pos_y"])]
		if tiles.has(key):
			var tile: Area2D = tiles[key] as Area2D
			tile.call("update_from_db", pd)

	_update_plot_label()
	_refresh_seed_dropdown()
	_refresh_hotbar()


func _update_plot_label() -> void:
	var key: String = "%d,%d" % [selected_plot.x, selected_plot.y]
	if not tiles.has(key):
		return
	var tile: Area2D = tiles[key] as Area2D
	var pd: Dictionary = tile.get("data") as Dictionary
	var soil: String = str(pd.get("Type", "normal"))
	var nut: int = int(pd.get("Nutrient_PCT", 100))
	var wat: int = int(pd.get("Water_PCT", 0))
	lbl_plot_info.text = "(%d,%d) %s N:%d%% W:%d%%" % [selected_plot.x, selected_plot.y, soil, nut, wat]


func _refresh_seed_dropdown() -> void:
	var prev: String = ""
	if seed_option.selected >= 0:
		var mv: Variant = seed_option.get_item_metadata(seed_option.selected)
		prev = str(mv) if mv != null else ""
	seed_option.clear()
	var idx: int = 0
	var restore: int = 0
	var inv_arr: Array = state.get("inventory", []) as Array
	for it_v: Variant in inv_arr:
		var it: Dictionary = it_v as Dictionary
		if str(it.get("Category", "")) == "seed":
			var rn: String = str(it["ResourceName"])
			seed_option.add_item("%s (%s)" % [rn.replace("seeds_", ""), it["Quantity"]])
			seed_option.set_item_metadata(idx, rn)
			if rn == prev:
				restore = idx
			idx += 1
	if idx == 0:
		seed_option.add_item("(no seeds)")
		seed_option.set_item_metadata(0, "")
	else:
		seed_option.select(restore)


func _refresh_hotbar() -> void:
	_clear(hotbar_box)
	var inv: Array = state.get("inventory", []) as Array
	var show_n: int = mini(12, inv.size())
	for i in range(show_n):
		var it: Dictionary = inv[i] as Dictionary
		var rv: Variant = it.get("ResourceName", null)
		var nm: String = str(rv) if rv != null else str(it.get("ToolName", ""))
		var vb: VBoxContainer = VBoxContainer.new()
		vb.custom_minimum_size = Vector2(74, 52)
		var ic: TextureRect = TextureRect.new()
		ic.custom_minimum_size = Vector2(26, 26)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.texture = _get_icon(nm)
		vb.add_child(ic)
		var l: Label = Label.new()
		l.text = "%s x%s" % [nm.replace("seeds_", "s_").substr(0, 8), it["Quantity"]]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", 9)
		vb.add_child(l)
		hotbar_box.add_child(vb)


# ==================== ACTIONS ====================

func _on_tile_clicked(gx: int, gy: int) -> void:
	var old_key: String = "%d,%d" % [selected_plot.x, selected_plot.y]
	if tiles.has(old_key):
		var old_t: Area2D = tiles[old_key] as Area2D
		old_t.call("set_selected", false)
	selected_plot = Vector2i(gx, gy)
	var new_t: Area2D = tiles["%d,%d" % [gx, gy]] as Area2D
	new_t.call("set_selected", true)
	_update_plot_label()


func _on_world_harvest(resource_name: String) -> void:
	if not logged_in:
		return
	player.call("play_action", "hoe")
	_call_post("/resources/gather", {"resource_name": resource_name})


func _farm_unlock() -> void:
	_call_post("/farm/unlock", {"pos_x": selected_plot.x, "pos_y": selected_plot.y})


func _farm_plant() -> void:
	if seed_option.selected < 0:
		return
	var sname: String = str(seed_option.get_item_metadata(seed_option.selected))
	if sname == "":
		_toast("Visit Farmers Shop in Town to buy seeds!")
		return
	player.call("play_action", "hoe")
	_call_post("/farm/plant", {"pos_x": selected_plot.x, "pos_y": selected_plot.y, "seed_name": sname})


func _farm_water() -> void:
	player.call("play_action", "water")
	_call_post("/farm/water", {"pos_x": selected_plot.x, "pos_y": selected_plot.y})


func _farm_fertilize() -> void:
	_call_post("/farm/fertilize", {"pos_x": selected_plot.x, "pos_y": selected_plot.y})


func _farm_harvest() -> void:
	player.call("play_action", "hoe")
	_call_post("/farm/harvest", {"pos_x": selected_plot.x, "pos_y": selected_plot.y})


func _well_draw() -> void:
	player.call("play_action", "water")
	_call_post("/buildings/well/draw", {})


func _sawmill_convert(batches: int) -> void:
	_call_post("/buildings/sawmill/convert", {"batches": batches})


func _call_post(endpoint: String, body: Dictionary) -> void:
	Api.post_json(endpoint, body, func(ok: bool, data: Variant, _c: int) -> void:
		var d: Dictionary = data as Dictionary
		_toast(str(d.get("message", d.get("detail", ""))))
		if ok and d.has("state"):
			_apply_state(d["state"] as Dictionary, false)
	)


# ==================== MODALS ====================

func _open_modal(title: String) -> void:
	modal_title.text = title
	_clear(modal_body)
	modal_panel.visible = true
	player.set("can_move", false)


func _close_modal() -> void:
	modal_panel.visible = false
	player.set("can_move", logged_in)


func _open_tip_dialog(npc_name: String, message: String) -> void:
	_open_modal(npc_name)
	modal_body.add_child(_text_lbl(message))
	modal_body.add_child(_text_lbl(""))
	modal_body.add_child(_text_lbl("(Press ENTER or ESC to close dialogue)"))


func _open_crafter_panel() -> void:
	_open_modal("Town Forge — Craft Tools (Smith Gareth)")
	modal_body.add_child(_text_lbl("Loading recipes..."))
	Api.get_json("/crafter/recipes", func(ok: bool, data: Variant, _c: int) -> void:
		_clear(modal_body)
		var d: Dictionary = data as Dictionary
		if not ok:
			modal_body.add_child(_text_lbl(str(d.get("detail", "Error"))))
			return
		for rv: Variant in d.get("recipes", []) as Array:
			var rec: Dictionary = rv as Dictionary
			var tname: String = str(rec["ToolName"])
			var parts: PackedStringArray = PackedStringArray()
			for iv: Variant in rec.get("Ingredients", []) as Array:
				var ing: Dictionary = iv as Dictionary
				parts.append("%s x%s" % [ing["ResourceName"], ing["Qty"]])
			var row: HBoxContainer = HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			var ic: TextureRect = TextureRect.new()
			ic.custom_minimum_size = Vector2(26, 26)
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.texture = _get_icon(tname)
			row.add_child(ic)
			var txt: Label = _text_lbl("%s — %s  [Needs: %s]" % [tname, rec["Description"], ", ".join(parts)])
			txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(txt)
			row.add_child(_btn("Craft", func() -> void:
				Api.post_json("/crafter/craft", {"tool_name": tname}, func(cok: bool, cdata: Variant, _cc: int) -> void:
					var cd: Dictionary = cdata as Dictionary
					_toast(str(cd.get("message", cd.get("detail", ""))))
					if cok:
						_apply_state(cd["state"] as Dictionary, false)
						_open_crafter_panel()
				)
			))
			modal_body.add_child(row)
	)


func _open_buildings_panel() -> void:
	_open_modal("Settlement & Construction (Place on Plot %d,%d)" % [selected_plot.x, selected_plot.y])
	modal_body.add_child(_text_lbl("Loading buildings from MySQL..."))
	Api.get_json("/buildings/catalog", func(ok: bool, data: Variant, _c: int) -> void:
		_clear(modal_body)
		var d: Dictionary = data as Dictionary
		if not ok:
			modal_body.add_child(_text_lbl(str(d.get("detail", "Error"))))
			return
		var levels: Dictionary = {}
		for bv: Variant in state.get("builds", []) as Array:
			var bd: Dictionary = bv as Dictionary
			levels[str(bd["BuildingName"])] = int(bd["B_Level"])

		for item_v: Variant in d.get("buildings", []) as Array:
			var b: Dictionary = item_v as Dictionary
			var bname: String = str(b["BuildingName"])
			var cur_lvl: int = int(levels.get(bname, 0))
			var cost_parts: PackedStringArray = PackedStringArray()
			for cv: Variant in b.get("Costs", []) as Array:
				var c: Dictionary = cv as Dictionary
				cost_parts.append("%s x%s" % [c["ResourceName"], c["Qty"]])
			var row: HBoxContainer = HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			var info: Label = _text_lbl("%s (Lv%d/%s, Req Lv%s) — %s | Cost: %s" % [
				bname, cur_lvl, b["MaxLevel"], b["LevelReq"], b["Description"], ", ".join(cost_parts)
			])
			info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(info)
			if cur_lvl == 0:
				row.add_child(_btn("Place Here", func() -> void:
					Api.post_json("/buildings/place", {"pos_x": selected_plot.x, "pos_y": selected_plot.y, "building_name": bname}, func(pok: bool, pdata: Variant, _pc: int) -> void:
						var pd: Dictionary = pdata as Dictionary
						_toast(str(pd.get("message", pd.get("detail", ""))))
						if pok:
							_apply_state(pd["state"] as Dictionary, false)
							_open_buildings_panel()
					)
				))
			elif cur_lvl < int(b["MaxLevel"]):
				row.add_child(_btn("Upgrade", func() -> void:
					Api.post_json("/buildings/upgrade", {"building_name": bname}, func(uok: bool, udata: Variant, _uc: int) -> void:
						var ud: Dictionary = udata as Dictionary
						_toast(str(ud.get("message", ud.get("detail", ""))))
						if uok:
							_apply_state(ud["state"] as Dictionary, false)
							_open_buildings_panel()
					)
				))
			if bname == "Sawmill" and cur_lvl >= 1:
				row.add_child(_btn("Convert 2 Wood", func() -> void: _sawmill_convert(1)))
			if bname == "Well":
				row.add_child(_btn("Draw Water", func() -> void: _well_draw()))
			modal_body.add_child(row)
	)


func _open_market_panel() -> void:
	_open_modal("Marketplace — %s (Dynamic Seasonal Prices)" % active_shop)
	modal_body.add_child(_text_lbl("Loading shop catalog from MySQL..."))
	Api.get_json("/market/shops", func(ok: bool, data: Variant, _c: int) -> void:
		_clear(modal_body)
		var d: Dictionary = data as Dictionary
		if not ok:
			modal_body.add_child(_text_lbl(str(d.get("detail", "Error"))))
			return

		var tabs: HBoxContainer = HBoxContainer.new()
		tabs.add_theme_constant_override("separation", 8)
		for sname: String in ["FarmersShop", "HardwareDepot", "GeneralStore"]:
			var sn: String = sname
			tabs.add_child(_btn(sn, func() -> void:
				active_shop = sn
				_open_market_panel()
			))
		tabs.add_child(_text_lbl("Season: %s | Market Lv%s" % [str(d["season"]).to_upper(), d["market_level"]]))
		modal_body.add_child(tabs)

		var inv_counts: Dictionary = {}
		for iv: Variant in state.get("inventory", []) as Array:
			var it: Dictionary = iv as Dictionary
			var rv: Variant = it.get("ResourceName", null)
			if rv != null:
				var rn: String = str(rv)
				inv_counts[rn] = int(inv_counts.get(rn, 0)) + int(it["Quantity"])

		if active_shop in ["FarmersShop", "GeneralStore"]:
			modal_body.add_child(_text_lbl("— Seeds, Produce & Materials —"))
			for rv2: Variant in d.get("resources", []) as Array:
				var r: Dictionary = rv2 as Dictionary
				var cat: String = str(r["Category"])
				if active_shop == "FarmersShop" and cat not in ["seed", "misc"]:
					continue
				var rname: String = str(r["ResourceName"])
				var have: int = int(inv_counts.get(rname, 0))
				var row: HBoxContainer = HBoxContainer.new()
				row.add_theme_constant_override("separation", 6)
				var lbl: Label = _text_lbl("%s [%s | %s | Lv%s]  Buy:%s  Sell:%s  Have:%d" % [
					rname, cat, r["Season"], r["Unlock_Level"], r["Dynamic_Buy"], r["Dynamic_Sell"], have
				])
				lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				row.add_child(lbl)
				row.add_child(_btn("Buy 1", func() -> void: _market_buy(active_shop, rname, "resource", 1)))
				row.add_child(_btn("Sell 1", func() -> void: _market_sell(active_shop, rname, 1)))
				modal_body.add_child(row)

		if active_shop in ["HardwareDepot", "GeneralStore"]:
			modal_body.add_child(_text_lbl("— Tools —"))
			for tv: Variant in d.get("tools", []) as Array:
				var t: Dictionary = tv as Dictionary
				var tname: String = str(t["ToolName"])
				var row2: HBoxContainer = HBoxContainer.new()
				row2.add_theme_constant_override("separation", 6)
				var lbl2: Label = _text_lbl("%s (Lv%s, Bonus +%s) — %s | Price: %s" % [
					tname, t["UnlockLevel"], t["AttributeBonus"], t["Description"], t["Buy_Price"]
				])
				lbl2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				row2.add_child(lbl2)
				row2.add_child(_btn("Buy Tool", func() -> void: _market_buy(active_shop, tname, "tool", 1)))
				modal_body.add_child(row2)
	)


func _market_buy(shop: String, item_name: String, item_type: String, qty: int) -> void:
	Api.post_json("/market/buy", {"market_name": shop, "item_name": item_name, "item_type": item_type, "qty": qty}, func(ok: bool, data: Variant, _c: int) -> void:
		var d: Dictionary = data as Dictionary
		_toast(str(d.get("message", d.get("detail", ""))))
		if ok:
			_apply_state(d["state"] as Dictionary, false)
			_open_market_panel()
	)


func _market_sell(shop: String, rname: String, qty: int) -> void:
	Api.post_json("/market/sell", {"market_name": shop, "resource_name": rname, "qty": qty}, func(ok: bool, data: Variant, _c: int) -> void:
		var d: Dictionary = data as Dictionary
		_toast(str(d.get("message", d.get("detail", ""))))
		if ok:
			_apply_state(d["state"] as Dictionary, false)
			_open_market_panel()
	)


func _open_quests_panel() -> void:
	_open_modal("Quests, Objectives & Progression")
	var p: Dictionary = state.get("player", {}) as Dictionary
	modal_body.add_child(_text_lbl("Player: %s | Level %s | EXP: %s | Coins: %s" % [
		p.get("PlayerName", "-"), p.get("Level", 1), p.get("EXP", 0), p.get("Coins", 0)
	]))
	for qv: Variant in state.get("quests", []) as Array:
		var q: Dictionary = qv as Dictionary
		var qid: int = int(q["Quest_ID"])
		var completed: bool = int(q["Completed"]) == 1
		var claimed: bool = int(q["Claimed"]) == 1
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var txt: Label = _text_lbl("[%s/%s] %s — %s (Reward: %s coins, %s EXP)" % [
			q["Current_Qty"], q["Target_Qty"], q["Title"], q["Description"], q["Reward_Coins"], q["Reward_EXP"]
		])
		txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(txt)
		if claimed:
			row.add_child(_text_lbl("CLAIMED"))
		elif completed:
			row.add_child(_btn("Claim Reward", func() -> void:
				Api.post_json("/quests/%d/claim" % qid, {}, func(ok: bool, data: Variant, _c: int) -> void:
					var d: Dictionary = data as Dictionary
					_toast(str(d.get("message", d.get("detail", ""))))
					if ok:
						_apply_state(d["state"] as Dictionary, false)
						_open_quests_panel()
				)
			))
		else:
			row.add_child(_text_lbl("In Progress"))
		modal_body.add_child(row)


func _open_inventory_panel() -> void:
	var p: Dictionary = state.get("player", {}) as Dictionary
	_open_modal("Inventory (%s / %s capacity)" % [p.get("Storage_Used", 0), p.get("Storage_Cap", 60)])
	for iv: Variant in state.get("inventory", []) as Array:
		var it: Dictionary = iv as Dictionary
		var rv: Variant = it.get("ResourceName", null)
		var nm: String = str(rv) if rv != null else str(it.get("ToolName", ""))
		var kind: String = "Resource" if rv != null else "Tool"
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var ic: TextureRect = TextureRect.new()
		ic.custom_minimum_size = Vector2(26, 26)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.texture = _get_icon(nm)
		row.add_child(ic)
		row.add_child(_text_lbl("Slot %s | %s (%s) | Qty: %s" % [it["SlotNumber"], nm, kind, it["Quantity"]]))
		modal_body.add_child(row)


# ==================== SQL ANALYTICS & CRUD DEMO ====================

func _open_sql_panel() -> void:
	_open_modal("SQL Analytics (Persons 1–3) & Live CRUD Demo")

	var sql_view: TextEdit = TextEdit.new()
	sql_view.custom_minimum_size = Vector2(0, 82)
	sql_view.editable = false
	sql_view.placeholder_text = "Executed SQL query appears here..."
	modal_body.add_child(sql_view)

	var out_box: VBoxContainer = VBoxContainer.new()
	out_box.add_theme_constant_override("separation", 4)

	modal_body.add_child(_text_lbl("— Live SQL Analytics Queries —"))
	var arow: HBoxContainer = HBoxContainer.new()
	arow.add_theme_constant_override("separation", 6)
	for qname: String in ["crop-profitability", "production-stats", "building-summary", "resource-flows", "economy-stats", "quest-summary"]:
		var qn: String = qname
		arow.add_child(_btn(qn, func() -> void:
			Api.get_json("/analytics/" + qn, func(ok: bool, data: Variant, _c: int) -> void:
				_clear(out_box)
				var d: Dictionary = data as Dictionary
				if not ok:
					sql_view.text = str(d.get("detail", "Error"))
					return
				sql_view.text = "ANALYTICS (%s):\n%s" % [qn, d.get("sql", "")]
				var rows: Array = d.get("rows", []) as Array
				if rows.is_empty():
					out_box.add_child(_text_lbl("(0 rows returned — play a bit first!)"))
				for rv: Variant in rows:
					out_box.add_child(_text_lbl(JSON.stringify(rv)))
			)
		))
	modal_body.add_child(arow)

	modal_body.add_child(_text_lbl("— Live CRUD (Demo_Records) —"))
	var frow: HBoxContainer = HBoxContainer.new()
	frow.add_theme_constant_override("separation", 6)
	var id_e: LineEdit = LineEdit.new()
	id_e.placeholder_text = "ID"
	id_e.custom_minimum_size = Vector2(70, 0)
	var title_e: LineEdit = LineEdit.new()
	title_e.placeholder_text = "Title"
	title_e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cat_e: LineEdit = LineEdit.new()
	cat_e.placeholder_text = "Category"
	cat_e.text = "farming"
	cat_e.custom_minimum_size = Vector2(110, 0)
	var val_e: LineEdit = LineEdit.new()
	val_e.placeholder_text = "Val"
	val_e.text = "10"
	val_e.custom_minimum_size = Vector2(70, 0)
	var notes_e: LineEdit = LineEdit.new()
	notes_e.placeholder_text = "Notes"
	frow.add_child(id_e)
	frow.add_child(title_e)
	frow.add_child(cat_e)
	frow.add_child(val_e)
	modal_body.add_child(frow)
	modal_body.add_child(notes_e)

	var refresh_demo: Callable = func() -> void:
		Api.get_json("/crud/records", func(ok: bool, data: Variant, _c: int) -> void:
			_clear(out_box)
			var d: Dictionary = data as Dictionary
			if not ok:
				sql_view.text = str(d.get("detail", "Error"))
				return
			sql_view.text = "READ SQL:\n" + str(d.get("sql", ""))
			for rv: Variant in d.get("rows", []) as Array:
				var r: Dictionary = rv as Dictionary
				var b: Button = Button.new()
				b.alignment = HORIZONTAL_ALIGNMENT_LEFT
				b.text = "#%s | %s | %s | %s | %s" % [r["Record_ID"], r["Title"], r["Category"], r["Value_Int"], r["Notes"]]
				b.pressed.connect(func() -> void:
					id_e.text = str(r["Record_ID"])
					title_e.text = str(r["Title"])
					cat_e.text = str(r["Category"])
					val_e.text = str(r["Value_Int"])
					notes_e.text = str(r["Notes"])
				)
				out_box.add_child(b)
		)

	var cbtns: HBoxContainer = HBoxContainer.new()
	cbtns.add_theme_constant_override("separation", 6)
	cbtns.add_child(_btn("CREATE", func() -> void:
		var body: Dictionary = {
			"title": title_e.text.strip_edges(),
			"category": cat_e.text.strip_edges(),
			"value_int": int(val_e.text) if val_e.text.is_valid_int() else 0,
			"notes": notes_e.text.strip_edges(),
		}
		Api.post_json("/crud/records", body, func(ok: bool, data: Variant, _c: int) -> void:
			var d: Dictionary = data as Dictionary
			if ok:
				sql_view.text = "CREATE SQL:\n" + str(d.get("sql", ""))
				refresh_demo.call()
			else:
				_toast(str(d.get("detail", "Create failed")))
		)
	))
	cbtns.add_child(_btn("READ", func() -> void: refresh_demo.call()))
	cbtns.add_child(_btn("UPDATE", func() -> void:
		if not id_e.text.is_valid_int():
			_toast("Select a record or enter numeric ID")
			return
		var rid: int = int(id_e.text)
		var body: Dictionary = {
			"title": title_e.text.strip_edges(),
			"category": cat_e.text.strip_edges(),
			"value_int": int(val_e.text) if val_e.text.is_valid_int() else 0,
			"notes": notes_e.text.strip_edges(),
		}
		Api.put_json("/crud/records/%d" % rid, body, func(ok: bool, data: Variant, _c: int) -> void:
			var d: Dictionary = data as Dictionary
			if ok:
				sql_view.text = "UPDATE SQL:\n" + str(d.get("sql", ""))
				refresh_demo.call()
			else:
				_toast(str(d.get("detail", "Update failed")))
		)
	))
	cbtns.add_child(_btn("DELETE", func() -> void:
		if not id_e.text.is_valid_int():
			_toast("Select a record or enter numeric ID")
			return
		var rid: int = int(id_e.text)
		Api.delete_json("/crud/records/%d" % rid, func(ok: bool, data: Variant, _c: int) -> void:
			var d: Dictionary = data as Dictionary
			if ok:
				sql_view.text = "DELETE SQL:\n" + str(d.get("sql", ""))
				refresh_demo.call()
			else:
				_toast(str(d.get("detail", "Delete failed")))
		)
	))
	modal_body.add_child(cbtns)

	var irow: HBoxContainer = HBoxContainer.new()
	irow.add_theme_constant_override("separation", 8)
	irow.add_child(_text_lbl("Inspect Table:"))
	var tbl_opt: OptionButton = OptionButton.new()
	var table_list: Array[String] = [
		"Resources", "Resources_SrcReq", "Buildings", "Buildings_Storage", "Buildings_Input",
		"Buildings_Output", "Building_Cost", "Building_Cost_Effort", "Player", "Base", "Plots",
		"Has", "Builds", "Tools", "Inventory", "MarketPlace", "FarmersShop", "HardwareDepot",
		"GeneralStore", "Trade", "Harvest_History", "Resource_Logs", "Quests", "Quest_Progress", "Demo_Records"
	]
	for tname: String in table_list:
		tbl_opt.add_item(tname)
	irow.add_child(tbl_opt)
	irow.add_child(_btn("SELECT * FROM Table", func() -> void:
		var tn: String = tbl_opt.get_item_text(tbl_opt.selected)
		Api.get_json("/crud/table/" + tn, func(ok: bool, data: Variant, _c: int) -> void:
			_clear(out_box)
			var d: Dictionary = data as Dictionary
			if not ok:
				sql_view.text = str(d.get("detail", "Error"))
				return
			sql_view.text = "INSPECT %s:\n%s" % [tn, d.get("sql", "")]
			for rv: Variant in d.get("rows", []) as Array:
				out_box.add_child(_text_lbl(JSON.stringify(rv)))
		)
	))
	modal_body.add_child(irow)
	modal_body.add_child(out_box)

	refresh_demo.call()


# ==================== HELPERS ====================

func _toast(msg: String) -> void:
	if lbl_toast != null:
		lbl_toast.text = msg
		toast_timer = 4.0


func _wood_style(bg: Color) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = Color(0.68, 0.5, 0.28, 0.95)
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 4
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	return sb


func _hud_lbl(txt: String) -> Label:
	var l: Label = Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", Color(1.0, 0.95, 0.82))
	return l


func _text_lbl(txt: String) -> Label:
	var l: Label = Label.new()
	l.text = txt
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", Color(0.95, 0.93, 0.86))
	return l


func _btn(txt: String, cb: Callable) -> Button:
	var b: Button = Button.new()
	b.text = txt
	b.add_theme_font_size_override("font_size", 10)
	b.pressed.connect(cb)
	return b


func _clear(node: Node) -> void:
	for c: Node in node.get_children():
		c.queue_free()


func _load_tex(path: String) -> Texture2D:
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


func _get_icon(item_name: String) -> Texture2D:
	if icon_cache.has(item_name):
		return icon_cache[item_name] as Texture2D
	var candidates: Array[String] = [
		"res://assets/items/seeds/%s.png" % item_name,
		"res://assets/items/produce/%s.png" % item_name,
		"res://assets/items/resources/%s.png" % item_name,
		"res://assets/items/tools/%s.png" % item_name,
		"res://assets/items/misc/%s.png" % item_name,
	]
	if item_name == "planks":
		candidates.append("res://assets/items/resources/wood.png")
	elif item_name == "stone" or item_name == "iron_ore":
		candidates.append("res://assets/items/misc/coin.png")
	for p: String in candidates:
		if ResourceLoader.exists(p):
			var t: Texture2D = load(p) as Texture2D
			icon_cache[item_name] = t
			return t
	icon_cache[item_name] = null
	return null
