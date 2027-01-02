extends Node3D

# One-way inspection of the measured run. All actors follow recorded contact
# substeps, including the endpoint after the final action. No camera commands
# or display geometry are returned to LW.
const SHIRTS := ["3970a3", "478453", "d35339", "87539c"]
const FURS := ["efa455", "be9074", "ffe7b2", "796583"]
const ACTIONS := {"walk":"歩行", "rest":"休息", "scan":"見回し", "pickup":"採取",
	"eat":"食事", "climb":"登る", "deposit":"入庫", "run":"走行", "retrieve":"出庫"}
const SPEEDS := [1, 2, 4, 8, 16, 32]
const PLAZA := Vector3(0, 0, -6)
const CREAM := Color("fff4da")
const INK := Color("423324")
const JADE := Color("1d5c50")
# Replay previews. The measured action clock stays independent of the display.
const LIGHT_PHASES := ["east_low", "high", "west_low", "below_horizon", "below_horizon"]
const LIGHT_LABELS := ["朝の光", "昼の光", "夕の光", "夜の光", "夜・消灯"]
# The original props.js hearth is baked into mesh.bin, including the coals,
# two flame materials, two hot centres and two spark colours, in that order.
const HEARTH_RGB := [0xff7337, 0xff7819, 0xffad13, 0xffdc47, 0xfff5a1, 0xffda5d, 0xffa229]
# Cosmetic dimensions in LW units. The slim pole clears the doorstep pot.
const TORCH_POLE_RADIUS := .018
const TORCH_FLAME_RADIUS := .08

var trial: Dictionary
var recordings := {}
var source := Button.new()
var difference := Button.new()
var recording := "godot"
var duration: int
var clock := 0.0
var playing := false
var speed_index := 2
var focus := 0
var pitch := 0.87
var azimuth := 0.09
var distance := 19.5
var orbiting := false
var tracked: Array[Node3D] = []
var headings: Array[PackedFloat32Array] = []
var tags: Array[Label3D] = []
var receipts: Array = []
var camera := Camera3D.new()
var light_menu := OptionButton.new()
var moon_menu := OptionButton.new()
var lighting: Dictionary
var sun := DirectionalLight3D.new()
var fire_lights: Array[OmniLight3D] = []
var village_surface := ShaderMaterial.new()
var scrub := HSlider.new()
var timer_label := Label.new()
var counts := Label.new()
var events := OptionButton.new()
var play := Button.new()
var rate := Button.new()
var selectors: Array[Button] = []
var ui_font := SystemFont.new()
var last_frame := -1
var ball := SphereMesh.new()
var materials := {}

func _read(folder: String, file: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(folder.path_join(file)))

func setup(folder: String) -> void:
	for key in ["godot", "gpu"]:
		recordings[key] = _read(folder, key + ".json")
	trial = recordings[recording]
	duration = trial.trial.size()
	assert(trial.resolved.size() == duration and trial.people.size() == 4)
	assert(recordings.gpu.trial.size() == duration and recordings.gpu.geometry_sha == trial.geometry_sha)
	ui_font.font_names = PackedStringArray(["Yu Gothic UI", "Meiryo", "Noto Sans CJK JP"])
	ui_font.font_weight = 700
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 12
	ball.rings = 6
	_land(_read(folder, "terrain.json"))
	_village(folder)
	for plant in _read(folder, "plants.json"):
		var parts: Array = plant.bare.duplicate()
		if plant.stock > 0:
			parts.append_array(plant.crop)
		for part in parts:
			var tint := Color.hex((int(part[4]) << 8) | 255)
			_shape(self, Vector3(part[0], part[1], -part[2]), Vector3.ONE * float(part[3]), tint)
	for i in 4:
		_actor(i)
	add_child(camera)
	camera.fov = 47
	camera.current = true
	_controls()
	_pose()
	_camera_pose()

func _village(folder: String) -> void:
	var palette := []
	var buildings := MeshInstance3D.new()
	buildings.mesh = load("res://mesh.gd").build(folder.path_join("mesh.bin"), palette)
	village_surface.shader = Shader.new()
	village_surface.shader.code = """
shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform int fire_codes[7];
uniform vec3 hearth;
uniform bool fire_lit = true;
varying flat float hot_part;
void vertex() {
	hot_part = 0.0;
	// Scope the palette test to the hearth. The entire fire fits within
	// one LW unit of its source. Keep any same-coloured roofs and fruit.
	if (distance(VERTEX, hearth) < 1.0) {
		int code = int(round(UV.x * 255.0));
		for (int i=0; i<7; i++) {
			if (code == fire_codes[i]) {
				hot_part = i == 0 ? 1.0 : 2.0;
			}
		}
	}
}
void fragment() {
	if (!fire_lit && hot_part > 1.5) { discard; }
	vec3 n = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	NORMAL = dot(n, VIEW) < 0.0 ? -n : n;
	ALBEDO = COLOR.rgb;
	if (hot_part > 0.0) {
		if (fire_lit) { EMISSION = COLOR.rgb; }
		else { ALBEDO = vec3(0.045, 0.033, 0.028); }
	}
}
"""
	var fire_codes := PackedInt32Array()
	for tint in HEARTH_RGB:
		fire_codes.append(palette.find(tint))
	village_surface.set_shader_parameter("fire_codes", fire_codes)
	buildings.material_override = village_surface
	buildings.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	add_child(buildings)
	_setup_lighting()

func _setup_lighting() -> void:
	lighting = _read("res://", "lighting.json")
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	add_child(sun)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 50
	sun.shadow_bias = 0.04
	for lamp in lighting.lights:
		var light := OmniLight3D.new()
		light.position = Vector3(lamp.x, lamp.y, -lamp.z)
		light.omni_range = lamp.radius
		light.light_color = Color(lamp.color)
		add_child(light)
		fire_lights.append(light)
		if lamp.kind == "hearth":
			village_surface.set_shader_parameter("hearth", light.position)
		elif lamp.kind == "torch":
			_torch(light)

func _torch(light: OmniLight3D) -> void:
	# The old daylight mesh has no torch stands. Keep the post and cup in
	# place when the light (and its child flame) is switched off.
	var stand := Node3D.new()
	add_child(stand)
	stand.position = light.position
	var cup_depth := 1.5 * TORCH_FLAME_RADIUS
	var pole := CylinderMesh.new()
	pole.height = light.position.y - cup_depth
	pole.top_radius = TORCH_POLE_RADIUS
	pole.bottom_radius = TORCH_POLE_RADIUS
	pole.radial_segments = 8
	_shape(stand, Vector3.DOWN * (cup_depth + pole.height*.5), Vector3.ONE, Color("79442a")).mesh = pole
	_shape(stand, Vector3.DOWN * cup_depth, Vector3(1.25,.85,1.25)*TORCH_FLAME_RADIUS, Color("49302a"))
	var flame := _shape(light, Vector3.ZERO, Vector3(1,2,1)*TORCH_FLAME_RADIUS, light.light_color)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = light.light_color
	flame.material_override = glow
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func set_lighting(phase: String, fire_lit := true) -> void:
	var light_phase: Dictionary = lighting.phases[phase]
	light_menu.select(LIGHT_PHASES.find(phase) if fire_lit else LIGHT_PHASES.rfind(phase))
	moon_menu.visible = phase == "below_horizon"
	var sky := Color(light_phase.sky)
	var ambient := float(light_phase.ambient)
	if moon_menu.visible:
		var lit := (1.0 - cos(TAU * moon_menu.selected / lighting.moon.period_days)) * .5
		sky = Color(lighting.moon.new_sky).lerp(sky, lit)
		ambient = lerpf(lighting.moon.new_ambient, ambient, lit)
	camera.environment.background_color = sky
	camera.environment.ambient_light_color = Color(light_phase.ambient_color)
	camera.environment.ambient_light_energy = ambient
	# LW faces north (+z) at azimuth zero. The Godot light shines along
	# its local -Z, from the sun towards the terrain.
	sun.rotation_degrees = Vector3(-light_phase.elevation, 180.0-light_phase.azimuth, 0)
	sun.light_color = Color(light_phase.sun_color)
	sun.light_energy = light_phase.sun
	sun.visible = light_phase.sun > 0
	village_surface.set_shader_parameter("fire_lit", fire_lit)
	for i in fire_lights.size():
		fire_lights[i].visible = fire_lit
		fire_lights[i].light_energy = 0.0 if phase == "high" else lighting.lights[i].energy

func _choose_light(index: int) -> void:
	set_lighting(LIGHT_PHASES[index], index != LIGHT_LABELS.size()-1)

# The index is the age in days at nightfall. Only the observer changes
# this preview; do not advance the recording or add another world clock.
func _choose_moon(index: int) -> void:
	moon_menu.select(posmod(index, moon_menu.item_count))
	_choose_light(light_menu.selected)

# Orthographic projection of a sphere. Waxing illuminates its right limb.
func _moon_icon(angle: float) -> Texture2D:
	var disc := Image.create(22, 22, false, Image.FORMAT_RGBA8)
	var incoming := Vector3(sin(angle), 0, -cos(angle))
	for y in disc.get_height():
		for x in disc.get_width():
			var p := Vector2(x - 10.5, y - 10.5) / 10.0
			var z2 := 1.0 - p.length_squared()
			if z2 >= 0:
				var lit := Vector3(p.x, p.y, sqrt(z2)).dot(incoming) > 0
				disc.set_pixel(x,y,CREAM if lit else Color("182339"))
	return ImageTexture.create_from_image(disc)

func _land(terrain: Dictionary) -> void:
	# The saved surface runs south to north. The plane's top edge is north.
	var n := int(terrain.n)
	var mask := Image.create(n, n, false, Image.FORMAT_RGB8)
	for j in n:
		for i in n:
			var tile := int(terrain.surface[(n-1-j)*n+i])
			mask.set_pixel(i, j, Color(float(tile == 6), float(tile == 3), 0))
	var land := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * n * float(terrain.cell)
	land.mesh = plane
	land.position = Vector3(terrain.extent[0]+plane.size.x/2, -0.003, -terrain.extent[2]-plane.size.y/2)
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """
shader_type spatial;
render_mode specular_disabled;
uniform sampler2D region : filter_linear, repeat_disable;
uniform vec2 span;
float speckle(vec2 p) {
	vec3 k = fract(vec3(p.xyx) * 0.1031);
	k += dot(k, k.yzx + 33.33);
	return fract((k.x + k.y) * k.z);
}
void fragment() {
	vec2 p = (UV - vec2(.5)) * span;
	vec2 biome = texture(region, UV).rg;
	float grain = speckle(floor(p * 16.0)) * .034 + speckle(floor(p * 3.0)) * .016;
	float pool = smoothstep(.45, .55, biome.r);
	float beach = smoothstep(.03, .42, biome.r);
	vec3 meadow = mix(vec3(.235,.41,.104),vec3(.075,.23,.065),biome.g);
	// A decorative clearing at the hearth, never navigation evidence.
	float plaza = 1.0 - smoothstep(2.24,2.54,length(p) + grain);
	vec3 sand = vec3(.79,.53,.22);
	vec3 shore = mix(meadow,sand,max(beach,plaza)) + (grain-.025);
	vec3 sea = mix(vec3(.29,.79,.72),vec3(.045,.46,.62),pool);
	ALBEDO = mix(shore, sea, smoothstep(.46,.52,biome.r));
}
"""
	mat.set_shader_parameter("region", ImageTexture.create_from_image(mask))
	mat.set_shader_parameter("span", plane.size)
	land.material_override = mat
	add_child(land)

func _shape(parent: Node3D, offset: Vector3, radius: Vector3, tint: Color) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = ball
	if not materials.has(tint):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = tint
		mat.roughness = 0.95
		materials[tint] = mat
	part.material_override = materials[tint]
	part.position = offset
	part.scale = radius
	parent.add_child(part)
	return part

func _actor(i: int) -> void:
	var actor := Node3D.new()
	add_child(actor)
	tracked.append(actor)
	var fur := Color(FURS[i])
	var shirt := Color(SHIRTS[i])
	_shape(actor, Vector3(0,.32,0), Vector3(.19,.22,.16), shirt)
	_shape(actor, Vector3(0,.55,0), Vector3(.24,.2,.2), fur)
	_shape(actor, Vector3(0,.5,.17), Vector3(.1,.072,.05), CREAM)
	_shape(actor, Vector3(0,.53,.22), Vector3.ONE*.027, INK)
	for side in [-1,1]:
		_shape(actor, Vector3(.16*side,.7,0), Vector3(.073,.093,.054), fur)
		_shape(actor, Vector3(.1*side,.568,.18), Vector3(.023,.03,.016), INK)
		_shape(actor, Vector3(.15*side,.51,.15), Vector3(.035,.014,.013), Color("ea886e"))
		_shape(actor, Vector3(.19*side,.33,.035), Vector3(.05,.095,.07), fur)
		var foot := _shape(actor, Vector3(.09*side,.106,.012), Vector3(.078,.09,.095), INK)
		foot.name = "Left" if side < 0 else "Right"
	var tag := Label3D.new()
	tag.font = ui_font
	tag.font_size = 30
	tag.outline_size = 10
	tag.outline_modulate = shirt.darkened(.37)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.fixed_size = true
	tag.pixel_size = .0008
	tag.no_depth_test = true
	tag.position.y = 1.19
	actor.add_child(tag)
	tags.append(tag)

func _heading_track(i: int) -> void:
	# Facing is cosmetic. Use the latest actual motion even after seeking.
	var angles := PackedFloat32Array()
	var angle := 0.0
	for step in trial.resolved:
		var path: Array = step.paths[i]
		var delta_pos := _point(path.back()) - _point(path.front())
		if delta_pos.length_squared() > 0.0:
			angle = atan2(delta_pos.x, delta_pos.z)
		angles.append(angle)
	headings.append(angles)

func _panel(layer: CanvasLayer, right: bool, bottom: bool) -> HBoxContainer:
	var box := PanelContainer.new()
	layer.add_child(box)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("22362ff2")
	bg.set_corner_radius_all(20)
	bg.shadow_color = Color(0,0,0,.18)
	bg.shadow_size = 6
	bg.content_margin_left = 12
	bg.content_margin_right = 12
	bg.content_margin_top = 8
	bg.content_margin_bottom = 8
	box.add_theme_stylebox_override("panel",bg)
	if bottom:
		box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		box.offset_left = 20
		box.offset_right = -20
		box.offset_top = -18
		box.offset_bottom = -18
		box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	elif right:
		box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		box.offset_left = -20
		box.offset_right = -20
		box.offset_top = 18
		box.offset_bottom = 18
		box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	else:
		box.position = Vector2(20,18)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	return row

func _style(row: HBoxContainer, widget: Control) -> void:
	row.add_child(widget)
	widget.add_theme_font_override("font",ui_font)
	widget.add_theme_font_size_override("font_size",16)
	widget.add_theme_color_override("font_color",CREAM)
	if widget is BaseButton:
		for state in ["normal","hover","pressed","focus"]:
			var bg := StyleBoxFlat.new()
			bg.set_corner_radius_all(13)
			bg.bg_color = Color("36584b") if state == "normal" else JADE.lightened(.25)
			bg.content_margin_left = 12
			bg.content_margin_right = 12
			bg.content_margin_top = 5
			bg.content_margin_bottom = 5
			widget.add_theme_stylebox_override(state,bg)

func _controls() -> void:
	var hud := CanvasLayer.new()
	add_child(hud)
	var title := _panel(hud,false,false)
	var name_label := Label.new()
	name_label.text = " 海辺の四軒村 "
	_style(title,name_label)
	_style(title,source)
	source.tooltip_text = "同じ時刻と追跡対象で実験記録を切り替え"
	source.focus_mode = Control.FOCUS_NONE
	source.pressed.connect(func(): _select_run("gpu" if recording == "godot" else "godot"))
	_style(title,counts)
	counts.add_theme_color_override("font_color",Color("f6d28c"))
	_add_difference(title)
	var roster := _panel(hud,true,false)
	_style(roster,light_menu)
	light_menu.focus_mode = Control.FOCUS_NONE
	light_menu.tooltip_text = "L キーで表示の時間帯を切り替え。記録済みの行動は変わりません"
	light_menu.get_popup().add_theme_font_override("font",ui_font)
	for label in LIGHT_LABELS:
		light_menu.add_item(label)
	light_menu.item_selected.connect(_choose_light)
	_style(roster,moon_menu)
	moon_menu.focus_mode = Control.FOCUS_NONE
	moon_menu.tooltip_text = "月の周期内の日付を選択。M で翌日、Shift + M で前日の月明かりを表示"
	moon_menu.get_popup().add_theme_font_override("font",ui_font)
	var period := int(lighting.moon.period_days)
	for i in period:
		var angle := TAU * i / period
		var label := "%d日目  " % (i+1)
		if 4*i % period == 0:
			label += ["新月", "上弦", "満月", "下弦"][floori(4.0*i/period)]
		else:
			label += "%d%%" % roundi((1.0-cos(angle))*50)
		moon_menu.add_icon_item(_moon_icon(angle), label)
	moon_menu.item_selected.connect(_choose_moon)
	set_lighting("high")
	for i in 5:
		var chip := Button.new()
		chip.text = ["村","A","B","C","D"][i]
		chip.tooltip_text = "全景" if not i else "住人を追跡"
		chip.pressed.connect(_follow.bind(i))
		chip.focus_mode = Control.FOCUS_NONE
		_style(roster,chip)
		chip.toggle_mode = true
		selectors.append(chip)
	_follow(0)
	var row := _panel(hud,false,true)
	_style(row,play)
	play.text = "再生"
	play.focus_mode = Control.FOCUS_NONE
	play.pressed.connect(_toggle)
	_style(row,rate)
	rate.text = "×4"
	rate.focus_mode = Control.FOCUS_NONE
	rate.pressed.connect(func():
		speed_index = (speed_index+1)%SPEEDS.size()
		rate.text = "×%d"%SPEEDS[speed_index])
	_style(row,timer_label)
	scrub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scrub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	scrub.max_value = duration
	scrub.step = .01
	scrub.tooltip_text = "ドラッグで移動"
	scrub.value_changed.connect(_seek)
	row.add_child(scrub)
	_style(row,events)
	events.get_popup().add_theme_font_override("font",ui_font)
	events.item_selected.connect(func(index: int):
		if index > 0:
			var entry: Array = receipts[index-1]
			_follow(entry[1]+1)
			_seek(entry[0]-.35)
			events.select(0))
	_select_run(recording)

func _add_difference(title: HBoxContainer) -> void:
	for t in duration:
		for i in 4:
			if recordings.gpu.trial[t].actions[i] == recordings.godot.trial[t].actions[i]:
				continue
			_style(title, difference)
			difference.text = "最初の行動差  " + _stamp(t)
			difference.focus_mode = Control.FOCUS_NONE
			difference.pressed.connect(func():
				_follow(i+1)
				_seek(t))
			return

func _select_run(key: String) -> void:
	recording = key
	trial = recordings[key]
	source.text = "Godot  ⇄" if key == "godot" else "OpenCL  ⇄"
	last_frame = -1
	receipts.clear()
	headings.clear()
	events.clear()
	for i in 4:
		_heading_track(i)
		var actor: Dictionary = trial.people[i]
		for pickup in actor.pickups:
			receipts.append([pickup.t,i,0,"採取 "+pickup.kind,1])
		for trip in actor.trips:
			if trip.arrival != null:
				receipts.append([trip.arrival,i,1,"帰還",1])
		for deposit in actor.deposits:
			receipts.append([deposit.t,i,2,"入庫",deposit.refs.size()])
	receipts.sort_custom(func(a,b): return a[0] < b[0])
	events.add_item("出来事へ移動")
	for entry in receipts:
		events.add_item("%s  %s  %s"%[_stamp(entry[0]),"ABCD"[entry[1]],entry[3]])

func _stamp(t: int) -> String:
	return "%02d:%02d"%[floori(t/60.0), t%60]

func _follow(i: int) -> void:
	focus = i
	distance = 19.5 if i == 0 else 4.8
	pitch = .87 if i == 0 else .46
	for k in selectors.size():
		selectors[k].button_pressed = k == i

func _toggle() -> void:
	if clock >= duration:
		clock = 0
	playing = not playing
	play.text = "停止" if playing else "再生"

func _seek(t: float) -> void:
	playing = false
	play.text = "再生"
	clock = clampf(t,0,duration)

func _point(p: Array) -> Vector3:
	return Vector3(p[0],0,-p[1])

func _pose() -> void:
	var sec := mini(floori(clock),duration-1)
	var step: Dictionary = trial.resolved[sec]
	var times: Array = step.times
	var span := 1
	while span < times.size()-1 and clock-sec > times[span]:
		span += 1
	var blend := inverse_lerp(times[span-1],times[span],clock-sec)
	for i in 4:
		var path: Array = step.paths[i]
		var actor := tracked[i]
		actor.position = _point(path[span-1]).lerp(_point(path[span]),blend)
		actor.rotation.y = headings[i][sec]
		var action: String = trial.trial[sec].actions[i]
		var stride := sin(clock*12)*minf(1,step.travel[i]*2)
		actor.position.y = absf(stride)*.044
		actor.rotation.x = .72*sin((clock-sec)*PI) if action == "pickup" else 0.0
		actor.get_node("Left").position.z = .012+stride*.09
		actor.get_node("Right").position.z = .012-stride*.09
		tags[i].text = "ABCD"[i]+"  "+str(ACTIONS.get(action,action)) if clock < duration else "ABCD"[i]
	scrub.set_value_no_signal(clock)
	if last_frame != floori(clock):
		last_frame = floori(clock)
		timer_label.text = _stamp(last_frame)+"  /  "+_stamp(duration)
		var totals := [0,0,0]
		for entry in receipts:
			if entry[0] <= clock:
				totals[entry[2]] += entry[4]
		counts.text = "採取 %d   帰還 %d   入庫 %d "%totals

func _camera_pose() -> void:
	var center := PLAZA if focus == 0 else tracked[focus-1].position + Vector3.UP*.47
	camera.position = center + distance * Vector3(sin(azimuth)*cos(pitch),sin(pitch),cos(azimuth)*cos(pitch))
	camera.look_at(center)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE:
			_toggle()
		elif event.keycode == KEY_L:
			_choose_light((light_menu.selected+1)%LIGHT_PHASES.size())
		elif event.keycode == KEY_M and moon_menu.visible:
			_choose_moon(moon_menu.selected + (-1 if event.shift_pressed else 1))
		elif event.keycode >= KEY_0 and event.keycode <= KEY_4:
			_follow(event.keycode-KEY_0)
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			orbiting = event.pressed
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			distance = clampf(distance * (.89 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.12),1.1,90)
	if event is InputEventMouseMotion and orbiting and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		azimuth -= event.relative.x*.006
		pitch = clampf(pitch+event.relative.y*.006,.15,1.52)

func _process(delta: float) -> void:
	if tracked.is_empty():
		return
	if playing:
		clock = minf(duration,clock+delta*SPEEDS[speed_index])
		if clock >= duration:
			playing = false
			play.text = "再生"
	_pose()
	_camera_pose()
