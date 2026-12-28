class_name LookKit
## Dresses the Blender models: each material name becomes one of ours.

const SURFACE := preload("res://shaders/look/surface.gdshader")
const SNOW := preload("res://shaders/look/snow.gdshader")
const TEXTURES := "res://art/textures/"

static var _made := {}


static func material(title: String) -> Material:
	if not _made.has(title):
		_made[title] = _make(title)
	return _made[title]


## Swap every material in an imported model for the matching one of ours.
static func dress(model: Node) -> void:
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		for i in part.mesh.get_surface_count():
			var theirs := part.mesh.surface_get_material(i)
			var ours := material(theirs.resource_name if theirs else "")
			if ours:
				part.set_surface_override_material(i, ours)


static func _make(title: String) -> Material:
	match title:
		"concrete":
			return _surface("concrete", {"tint": Color(0.94, 0.90, 0.92), "saturation": 0.0, "contrast": 1.35,
					"metres": 2.4, "stains": 0.75, "dusting": 0.75, "normal_depth": 1.2, "rough_low": 0.30})
		"concrete_wall":
			return _surface("concrete", {"tint": Color(0.80, 0.76, 0.77), "saturation": 0.0, "contrast": 1.5,
					"metres": 2.7, "stains": 0.8, "dusting": 0.55, "normal_depth": 1.3, "rough_low": 0.35, "turned": true})
		"steel":
			return _surface("metal", {"tint": Color(0.62, 0.60, 0.63), "saturation": 0.0, "contrast": 2.2, "metres": 0.42,
					"metal": 0.55, "rough_low": 0.16, "rough_high": 0.75, "stains": 0.6, "dusting": 0.45, "normal_depth": 1.0})
		"steel_plain":
			return _plain(Color(0.30, 0.29, 0.30), 0.38, 0.6)
		"timber":
			return _surface("timber", {"tint": Color(1.15, 1.06, 1.04), "saturation": 0.25, "contrast": 0.9, "metres": 2.0,
					"stains": 0.4, "dusting": 0.3})
		"snow", "snow_ground":
			var m := ShaderMaterial.new()
			m.shader = SNOW
			m.set_shader_parameter("drift_map", load(TEXTURES + "snow_drift_normal.jpg"))
			m.set_shader_parameter("grain_map", load(TEXTURES + "snow_grain_normal.jpg"))
			m.set_shader_parameter("noise_map", load(TEXTURES + "noise.png"))
			return m
		"window":
			var glass := ShaderMaterial.new()
			glass.shader = preload("res://shaders/look/window.gdshader")
			glass.set_shader_parameter("noise_map", load(TEXTURES + "noise.png"))
			return glass
		"street_snow":
			var road := ShaderMaterial.new()
			road.shader = preload("res://shaders/look/street_snow.gdshader")
			road.set_shader_parameter("drift_map", load(TEXTURES + "snow_drift_normal.jpg"))
			road.set_shader_parameter("grain_map", load(TEXTURES + "snow_grain_normal.jpg"))
			road.set_shader_parameter("noise_map", load(TEXTURES + "noise.png"))
			return road
		"jacket":
			var shell := _fabric(Color(0.61, 0.262, 0.145), Color(0.28, 0.10, 0.05), 0.66, 0.17)
			shell.set_shader_parameter("print_map", load(TEXTURES + "back_print.png"))
			return shell
		"trousers_near":
			var baggy := _fabric(Color(0.155, 0.150, 0.156), Color(0.075, 0.074, 0.080), 0.70, 0.17)
			baggy.set_shader_parameter("crease", 0.45)
			return baggy
		"boot", "sole":
			return _plain(Color(0.060, 0.060, 0.064), 0.55)
		"binding":
			var plastic := _plain(Color(0.26, 0.255, 0.26), 0.45)
			plastic.cull_mode = BaseMaterial3D.CULL_DISABLED
			return plastic
		"edge_dark", "goggle_frame":
			return _plain(Color(0.040, 0.041, 0.046), 0.38)
		"strap":
			return _plain(Color(0.30, 0.29, 0.28), 0.65)
		"buckle":
			return _plain(Color(0.30, 0.31, 0.33), 0.32, 0.8)
		"glove":
			return _plain(Color(0.050, 0.050, 0.055), 0.72)
		"knit":
			return _plain(Color(0.105, 0.108, 0.122), 0.95)
		"gaiter":
			return _plain(Color(0.030, 0.030, 0.036), 0.92)
		"lens":
			return _plain(Color(0.78, 0.27, 0.10), 0.05, 0.92)
		"edge":
			return _plain(Color(0.55, 0.55, 0.57), 0.25, 1.0)
		"topsheet":
			var top := _plain(Color.WHITE, 0.32)
			top.albedo_texture = load(TEXTURES + "topsheet.png")
			return top
		"base":
			return _plain(Color(0.05, 0.05, 0.055), 0.4)
		"bulb":
			return _light(Color(1.0, 0.62, 0.30), 9.0)
		"lamp":
			return _light(Color(1.0, 0.70, 0.42), 7.0)
		"banner":
			var cloth := _plain(Color(0.92, 0.92, 0.92), 0.85)
			cloth.albedo_texture = load(TEXTURES + "banner.png")
			cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
			cloth.backlight_enabled = true
			cloth.backlight = Color(0.45, 0.30, 0.26)
			return cloth
		"lift_steel":
			return _plain(Color(0.15, 0.16, 0.18), 0.55, 0.3)
		"seat":
			return _plain(Color(0.05, 0.05, 0.055), 0.7)
		"trousers":
			return _plain(Color(0.028, 0.028, 0.033), 0.9)
		"coat_black":
			return _plain(Color(0.030, 0.031, 0.037), 0.85)
		"coat_slate":
			return _plain(Color(0.085, 0.10, 0.13), 0.85)
		"coat_red":
			return _plain(Color(0.42, 0.075, 0.035), 0.85)
		"coat_olive":
			return _plain(Color(0.10, 0.11, 0.055), 0.85)
		"coat_sand":
			return _plain(Color(0.34, 0.29, 0.22), 0.85)
		"board_far":
			return _plain(Color(0.40, 0.19, 0.12), 0.5)
		"dark":
			return _plain(Color(0.055, 0.054, 0.058), 0.75)
	return _make_downtown(title)


## What the city streets are made of.
static func _make_downtown(title: String) -> Material:
	match title:
		"brick_old":
			return _brick("brick_old", Color(1.0, 0.93, 0.92), 0.85)
		"brick_red":
			return _brick("brick_neat", Color(0.92, 0.66, 0.58), 0.75)
		"brick_brown":
			return _brick("brick_neat", Color(0.66, 0.50, 0.45), 0.8)
		"brick_dark":
			return _brick("brick_old", Color(0.50, 0.50, 0.56), 0.25)
		"brick_pale":
			return _brick("brick_neat", Color(1.45, 1.36, 1.28), 0.35)
		"plaster_sand":
			return _plaster(Color(1.12, 0.98, 0.84))
		"plaster_slate":
			return _plaster(Color(0.46, 0.55, 0.66))
		"plaster_coral":
			return _plaster(Color(1.02, 0.68, 0.58))
		"plaster_sage":
			return _plaster(Color(0.68, 0.72, 0.64))
		"plaster_bone":
			return _plaster(Color(1.28, 1.20, 1.14))
		"stone":
			return _surface("concrete", {"tint": Color(1.12, 1.06, 1.02), "saturation": 0.0, "contrast": 0.8, "metres": 1.7,
					"stains": 0.5, "dusting": 0.45, "rough_low": 0.5})
		"trim":
			return _surface("concrete", {"tint": Color(1.35, 1.35, 1.35), "saturation": 0.0, "contrast": 0.55, "metres": 1.9,
					"stains": 0.4, "dusting": 0.35, "rough_low": 0.5, "painted": true})
		"tinted":
			var gloss := _plain(Color.WHITE, 0.34)
			gloss.vertex_color_use_as_albedo = true
			gloss.vertex_color_is_srgb = true
			return gloss
		"frame":
			return _plain(Color(0.050, 0.052, 0.058), 0.45)
		"iron":
			return _plain(Color(0.040, 0.041, 0.046), 0.6, 0.3)
		"putty":
			return _plain(Color(0.46, 0.44, 0.42), 0.6)
		"pot":
			return _plain(Color(0.42, 0.18, 0.11), 0.85)
		"bark":
			return _plain(Color(0.085, 0.066, 0.056), 0.95)
		"rubber":
			return _plain(Color(0.028, 0.028, 0.030), 0.9)
		"hydrant", "race":
			return _plain(Color(0.62, 0.085, 0.040), 0.45) if title == "hydrant" else _picture("race_banner", 0.75, 0.10)
		"cone":
			return _plain(Color(0.86, 0.20, 0.045), 0.6)
		"hazard":
			return _plain(Color(0.90, 0.52, 0.06), 0.5)
		"plough":
			return _plain(Color(0.80, 0.27, 0.055), 0.38)
		"dump":
			return _plain(Color(0.060, 0.130, 0.125), 0.55, 0.2)
		"ice":
			var ice := _plain(Color(0.72, 0.82, 0.90), 0.08)
			ice.backlight_enabled = true
			ice.backlight = Color(0.5, 0.6, 0.7)
			return ice
		"glass", "car_glass":
			var pane := _plain(Color(0.018, 0.021, 0.026), 0.05)
			pane.metallic_specular = 0.7
			if title == "glass":
				pane.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				pane.albedo_color.a = 0.22
				pane.cull_mode = BaseMaterial3D.CULL_DISABLED
			return pane
		"headlight":
			return _plain(Color(0.62, 0.62, 0.60), 0.12, 0.4)
		"taillight":
			return _plain(Color(0.34, 0.012, 0.010), 0.18)
		"light_red":
			return _light(Color(1.0, 0.09, 0.05), 5.0)
		"light_amber":
			return _light(Color(1.0, 0.45, 0.06), 4.5)
		"light_green":
			return _light(Color(0.10, 0.9, 0.45), 0.10)
		"room", "shop":
			var behind := ShaderMaterial.new()
			behind.shader = preload("res://shaders/look/room.gdshader")
			if title == "shop":
				behind.set_shader_parameter("shop", true)
				behind.set_shader_parameter("room", Vector3(3.5, 2.9, 5.0))
				behind.set_shader_parameter("power", 1.25)
			if Lite.on():
				behind.set_shader_parameter("power", 2.3 if title == "shop" else 1.9)
			return behind
		"sign_wide":
			return _sign("signs_wide", Vector2(2, 12))
		"sign_blade":
			return _sign("signs_blade", Vector2(4, 2))
		"sign_tall":
			return _sign("signs_tall", Vector2(4, 1))
		"poster":
			return _sign("posters", Vector2(4, 1))
		"poster_wide":
			return _sign("billboards", Vector2(1, 2))
		"finish":
			return _picture("finish", 0.6, 0.55)
		"van_side":
			return _picture("van_side", 0.4, 0.0)
		"awning":
			var cloth := ShaderMaterial.new()
			cloth.shader = preload("res://shaders/look/awning.gdshader")
			return cloth
		"far_town":
			var town := ShaderMaterial.new()
			town.shader = preload("res://shaders/look/far_town.gdshader")
			town.set_shader_parameter("noise_map", load(TEXTURES + "noise.png"))
			return town
		"steam":
			var steam := ShaderMaterial.new()
			steam.shader = preload("res://shaders/look/steam.gdshader")
			steam.set_shader_parameter("noise_map", load(TEXTURES + "noise.png"))
			return steam
		"dye":
			var dye := _plain(Color(0.88, 0.36, 0.25), 0.9)
			dye.cull_mode = BaseMaterial3D.CULL_DISABLED
			return dye
	return null


static func _brick(scan: String, tint: Color, saturation: float) -> ShaderMaterial:
	return _surface(scan, {"tint": tint, "saturation": saturation, "contrast": 1.0, "metres": 2.4 if scan == "brick_neat" else 1.9,
			"stains": 0.55, "dusting": 0.30, "normal_depth": 1.2, "rough_low": 0.55})


static func _plaster(tint: Color) -> ShaderMaterial:
	return _surface("concrete", {"tint": tint, "saturation": 0.0, "contrast": 0.55, "metres": 3.4,
			"stains": 0.5, "dusting": 0.25, "normal_depth": 0.7, "rough_low": 0.6})


static func _sign(sheet: String, grid: Vector2) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/look/sign.gdshader")
	m.set_shader_parameter("sheet", load(TEXTURES + sheet + ".png"))
	m.set_shader_parameter("grid", grid)
	return m


static func _picture(title: String, rough: float, glow: float) -> StandardMaterial3D:
	var m := _plain(Color.WHITE, rough)
	m.albedo_texture = load(TEXTURES + title + ".png")
	if glow > 0.0:
		m.emission_enabled = true
		m.emission_texture = m.albedo_texture
		m.emission_energy_multiplier = glow
	return m


static func _surface(scan: String, values: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SURFACE
	m.set_shader_parameter("colour_map", load(TEXTURES + scan + "_color.jpg"))
	m.set_shader_parameter("normal_map", load(TEXTURES + scan + "_normal.jpg"))
	m.set_shader_parameter("rough_map", load(TEXTURES + scan + "_rough.jpg"))
	m.set_shader_parameter("noise_map", load(TEXTURES + "noise.png"))
	for key: String in values:
		m.set_shader_parameter(key, values[key])
	return m


static func _plain(colour: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.roughness = rough
	m.metallic = metal
	return m


static func _fabric(cloth: Color, thread: Color, rough: float, snow: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/look/fabric.gdshader")
	m.set_shader_parameter("cloth", cloth)
	m.set_shader_parameter("thread", thread)
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("snow_amount", snow)
	m.set_shader_parameter("noise_map", load(TEXTURES + "noise.png"))
	return m


static func _light(colour: Color, energy: float) -> StandardMaterial3D:
	var m := _plain(Color.BLACK, 1.0)
	m.emission_enabled = true
	m.emission = colour
	m.emission_energy_multiplier = energy
	return m
