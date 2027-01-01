extends Node

const SAVE = "user://save3d.cfg"
const LEVELS = [
	{"name": "Foggy Woods", "story": "Mia: Leo, the Aether-Root broke. Break the crystals in the woods!", "ground": "2f5d43", "sky": "6d8f99", "crystals": 2, "foes": 5},
	{"name": "Sunken Ruins", "story": "Mia: These ruins were once our temple. Stay close.", "ground": "4d5a66", "sky": "36506b", "crystals": 3, "foes": 7},
	{"name": "Crimson Mines", "story": "Mia: The miners never came back...", "ground": "5c3330", "sky": "4a2226", "crystals": 4, "foes": 9},
	{"name": "Abyssal Peak", "story": "Leo: The Shadow King. This ends now. (Jump over his shockwave!)", "ground": "2b2440", "sky": "150f2b", "crystals": 0, "foes": 3}]
const JUMP = Vector2(575, 300)
const SWORD = Vector2(490, 315)
const PAUSE = Vector2(610, 30)

var data = {"unlocked": 0, "gold": 0, "sword": 1, "health": 1, "mia": 1, "hearts": 0, "herbs": 0, "shield": 1}
var world; var ui; var hud; var cam; var hero; var mia; var portal
var foes = []; var crystals = []; var coins = []; var solids = []; var snd = {}
var level = 0
var playing = false
var hp = 100.0; var vy = 0.0; var jumps = 0; var swing = 0.0; var inv = 0.0; var heal = 0.0; var t = 0.0
var stick_id = -1
var stick_from = Vector2.ZERO
var stick = Vector2.ZERO
var msg = ""
var x = {}
var block = 0.0
var block_wait = 0.0
const BLOCK = Vector2(400, 315)
const HOOK = Vector2(575, 215)
const CALL = Vector2(490, 230)

func _ready():
	var c = ConfigFile.new()
	if c.load(SAVE) == OK:
		for k in data:
			data[k] = c.get_value("p", k, data[k])
	var layer = CanvasLayer.new()
	add_child(layer)
	hud = Control.new()
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.draw.connect(draw_hud)
	layer.add_child(hud)
	ui = CenterContainer.new()
	ui.size = Vector2(640, 360)
	layer.add_child(ui)
	for s in [["jump", 300, 600, 0.12], ["swing", 500, 120, 0.1], ["hurt", 160, 60, 0.2], ["coin", 900, 1400, 0.12], ["boom", 90, 30, 0.5]]:
		sound(s[0], s[1], s[2], s[3], false)
	sound("music", 55, 55, 4.0, true)
	snd.music.play()
	build(0)
	menu()

func sound(id, f0, f1, dur, loop):
	var n = int(22050 * dur)
	var bytes = PackedByteArray()
	bytes.resize(n * 2)
	var ph = 0.0
	for i in n:
		var k = float(i) / n
		ph += TAU * lerpf(f0, f1, k) / 22050.0
		var v = sin(ph) * (1.0 - k) * 8000
		if loop:
			v = (sin(ph) + sin(ph * 1.5) * 0.5) * (900 + 600 * sin(TAU * k))
		bytes.encode_s16(i * 2, int(v))
	var w = AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = n
	var a = AudioStreamPlayer.new()
	a.stream = w
	add_child(a)
	snd[id] = a

func save_game():
	var c = ConfigFile.new()
	for k in data:
		c.set_value("p", k, data[k])
	c.save(SAVE)

func screen(title, body, buttons):
	playing = false
	stick = Vector2.ZERO
	stick_id = -1
	for n in ui.get_children():
		n.queue_free()
	var panel = PanelContainer.new()
	ui.add_child(panel)
	var box = VBoxContainer.new()
	panel.add_child(box)
	for line in [[title, 26], [body, 13]]:
		var l = Label.new()
		l.text = line[0]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
		l.custom_minimum_size = Vector2(360, 0)
		l.add_theme_font_size_override("font_size", line[1])
		box.add_child(l)
	for b in buttons:
		var btn = Button.new()
		btn.text = b[0]
		btn.custom_minimum_size = Vector2(360, 36)
		btn.pressed.connect(b[1])
		box.add_child(btn)
	hud.queue_redraw()

func menu():
	screen("SHADOWS OF OAKHAVEN", "A dark fantasy adventure", [["Start / Continue", intro.bind(data.unlocked)], ["Levels", levels], ["Village upgrades", village]])

func levels():
	var list = []
	for i in data.unlocked + 1:
		list.append(["%d. %s" % [i + 1, LEVELS[i].name], intro.bind(i)])
	list.append(["Back", menu])
	screen("Levels", "", list)

func village():
	var list = []
	for k in [["sword", "Blacksmith: sword"], ["health", "Walls: max health"], ["mia", "Apothecary: Mia healing"]]:
		list.append(["%s  Lv %d  (%d coins)" % [k[1], data[k[0]], data[k[0]] * 50], buy.bind(k[0])])
	list.append(["Shield Lv %d  (%d herbs)" % [data.shield, data.shield * 5], craft])
	list.append(["Back", menu])
	screen("Oakhaven Village", "Coins: %d   Herbs: %d" % [data.gold, data.herbs], list)

func buy(k):
	var cost = data[k] * 50
	if data.gold >= cost and data[k] < 5:
		data.gold -= cost
		data[k] += 1
		snd.coin.play()
		save_game()
	village()

func intro(i):
	build(i)
	screen(LEVELS[i].name, LEVELS[i].story, [["Begin", resume]])

func resume():
	for n in ui.get_children():
		n.queue_free()
	playing = true

func part(parent, mesh, color, pos, glow = false):
	var m = MeshInstance3D.new()
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(color)
	if glow:
		mat.emission_enabled = true
		mat.emission = Color(color)
	mesh.material = mat
	m.mesh = mesh
	m.position = pos
	parent.add_child(m)
	return m

func cube(x, y, z):
	var b = BoxMesh.new()
	b.size = Vector3(x, y, z)
	return b

func cone(bottom, top, h):
	var c = CylinderMesh.new()
	c.bottom_radius = bottom
	c.top_radius = top
	c.height = h
	c.radial_segments = 6
	return c

func ball(r):
	var s = SphereMesh.new()
	s.radius = r
	s.height = r * 2
	s.radial_segments = 10
	s.rings = 5
	return s

func group(pos):
	var n = Node3D.new()
	n.position = pos
	world.add_child(n)
	return n

func human(shirt, hair, armed):
	var n = group(Vector3.ZERO)
	for side in [-1, 1]:
		var leg = part(n, cube(0.22, 0.7, 0.25), "26232e", Vector3(side * 0.17, 0.35, 0))
		leg.name = "leg%d" % (side + 1)
		part(n, cube(0.16, 0.65, 0.18), shirt, Vector3(side * 0.42, 1.05, 0))
	part(n, cube(0.62, 0.75, 0.38), shirt, Vector3(0, 1.05, 0))
	part(n, ball(0.28), "e6b98f", Vector3(0, 1.7, 0))
	part(n, ball(0.27), hair, Vector3(0, 1.84, -0.07))
	part(n, cube(0.55, 0.9, 0.06), "8f2f35", Vector3(0, 0.95, -0.25))
	if armed:
		var arm = Node3D.new()
		arm.name = "sword"
		arm.position = Vector3(0.5, 0.9, 0.1)
		n.add_child(arm)
		part(arm, cube(0.1, 0.06, 1.3), "dfe8ee", Vector3(0, 0, 0.75))
		part(arm, cube(0.4, 0.08, 0.1), "c9a34a", Vector3(0, 0, 0.12))
	return n

func beast(pos, boss):
	var n = group(pos)
	part(n, cube(0.6, 0.6, 1.2), "2c1a3d", Vector3(0, 0.7, 0))
	part(n, cube(0.55, 0.5, 0.5), "3a2352", Vector3(0, 1.0, 0.7))
	for x in [-0.22, 0.22]:
		part(n, cube(0.16, 0.45, 0.16), "1c1028", Vector3(x, 0.22, 0.4))
		part(n, cube(0.16, 0.45, 0.16), "1c1028", Vector3(x, 0.22, -0.4))
		part(n, ball(0.07), "ff4040", Vector3(x * 0.6, 1.08, 0.97), true)
		part(n, cone(0.12, 0.0, 0.35), "1c1028", Vector3(x, 1.4, 0.65))
	if boss:
		n.scale = Vector3.ONE * 3
	var h = 30 if boss else 3
	foes.append({"n": n, "hp": h, "boss": boss, "cd": 2.0, "flash": 0.0})

func build(i):
	level = i
	if world:
		world.queue_free()
	world = Node3D.new()
	add_child(world)
	foes = []
	crystals = []
	coins = []
	solids = []
	portal = null
	var L = LEVELS[i]
	var env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(L.sky)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("8d96b8")
	env.fog_enabled = true
	env.fog_light_color = Color(L.sky)
	env.fog_density = 0.018
	var we = WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 30, 0)
	sun.shadow_enabled = true
	world.add_child(sun)
	part(world, cube(44, 1, 44), L.ground, Vector3(0, -0.5, 0))
	seed(i + 7)
	for k in 70:
		var pos = Vector3(randf_range(-21, 21), 0, randf_range(-21, 19))
		if Vector2(pos.x, pos.z - 16).length() < 5:
			continue
		var g = group(pos)
		if i == 0 or (i == 3 and k % 2 == 0):
			part(g, cone(0.25, 0.2, 1.2), "4a3326", Vector3(0, 0.6, 0))
			part(g, cone(1.2, 0.0, 2.2), "1f4a38", Vector3(0, 2.0, 0))
			part(g, cone(0.9, 0.0, 1.8), "2b6147", Vector3(0, 3.0, 0))
		elif i == 1:
			part(g, cone(0.55, 0.45, randf_range(1.0, 3.5)), "8b93a0", Vector3(0, 0.8, 0))
		else:
			part(g, cone(1.0, 0.1, randf_range(1.0, 3.0)), "6b3a33", Vector3(0, 0.6, 0))
		solids.append(pos)
	for k in L.crystals:
		var pos = Vector3(randf_range(-16, 16), 0, randf_range(-17, 4))
		var g = group(pos)
		part(g, cone(0.7, 0.0, 1.8), "b04fe8", Vector3(0, 1.9, 0), true)
		part(g, cone(0.0, 0.7, 1.0), "6a249a", Vector3(0, 0.5, 0), true)
		crystals.append({"n": g, "hp": 4})
	for k in L.foes:
		beast(Vector3(randf_range(-17, 17), 0, randf_range(-18, 5)), false)
	if i == 3:
		beast(Vector3(0, 0, -12), true)
	hero = human("3f6fa5", "3a2a20", true)
	if ResourceLoader.exists("res://leo.glb"):
		for part_node in hero.find_children("*", "MeshInstance3D", true, false):
			if part_node.get_parent().name != "sword":
				part_node.visible = false
		var model = load("res://leo.glb").instantiate()
		model.name = "model"
		model.scale = Vector3.ONE * 2.0
		hero.add_child(model)
	hero.position = Vector3(0, 0, 16)
	hero.rotation.y = PI
	if ResourceLoader.exists("res://leo.glb"):
		for part_node in hero.get_children():
			if part_node.name != "sword":
				part_node.visible = false
		var model = load("res://leo.glb").instantiate()
		model.name = "model"
		model.scale = Vector3.ONE * 2.0
		hero.add_child(model)
	mia = human("b5566b", "e0a23a", false)
	mia.position = Vector3(1.5, 0, 17)
	mia.scale = Vector3.ONE * 0.9
	cam = Camera3D.new()
	cam.position = hero.position + Vector3(0, 7, 9)
	cam.rotation_degrees = Vector3(-33, 0, 0)
	world.add_child(cam)
	cam.current = true
	hp = max_hp()
	vy = 0.0
	inv = 0.0
	swing = 0.0
	build_extra()
	msg = "Destroy the crystals" if L.crystals > 0 else "Defeat the Shadow King"

func max_hp():
	return 100.0 + (data.health - 1) * 30

func _input(e):
	if not playing:
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			if e.position.distance_to(PAUSE) < 30:
				screen("Paused", "", [["Resume", resume], ["Main menu", menu]])
			elif e.position.distance_to(JUMP) < 45 and jumps < 2:
				jumps += 1
				vy = 8.0
				snd.jump.play()
			elif e.position.distance_to(BLOCK) < 40:
				if block_wait <= 0:
					block = 0.6 + data.shield * 0.2
					block_wait = 2.0
					snd.swing.play()
			elif e.position.distance_to(HOOK) < 40:
				hook()
			elif e.position.distance_to(CALL) < 40:
				x.order = not x.order
				msg = "Mia: I will hold the plate" if x.order else "Mia: Coming back"
			elif e.position.distance_to(SWORD) < 45 and swing <= 0:
				attack()
			elif e.position.x < 320:
				stick_id = e.index
				stick_from = e.position
		elif e.index == stick_id:
			stick_id = -1
			stick = Vector2.ZERO
	elif e is InputEventScreenDrag and e.index == stick_id:
		stick = ((e.position - stick_from) / 45.0).limit_length(1.0)

func near(n, reach):
	var d = n.position - hero.position
	d.y = 0
	return d.length() < reach and d.normalized().dot(hero.basis.z) > 0.2

func attack():
	swing = 0.35
	snd.swing.play()
	if not x.falling and near(x.rope, 2.6):
		x.falling = true
		msg = "Rope cut!"
	for f in foes.duplicate():
		if near(f.n, 4.2 if f.boss else 2.4):
			f.hp -= data.sword
			f.flash = 0.2
			if not f.boss:
				f.n.position += hero.basis.z * 1.2
			snd.hurt.play()
			if f.hp <= 0:
				for k in (15 if f.boss else 2):
					var c = part(world, ball(0.18), "f2c94c", f.n.position + Vector3(randf_range(-1, 1), 0.4, randf_range(-1, 1)), true)
					coins.append(c)
				f.n.queue_free()
				foes.erase(f)
				if f.boss:
					win()
	for c in crystals.duplicate():
		if near(c.n, 2.8):
			c.hp -= data.sword
			c.n.scale *= 0.92
			snd.hurt.play()
			if c.hp <= 0:
				c.n.queue_free()
				crystals.erase(c)
				snd.boom.play()
				if crystals.is_empty():
					portal = part(world, cone(1.6, 1.6, 0.3), "55ffd0", Vector3(0, 0.15, -19), true)
					msg = "Portal open! Go north"

func win():
	snd.boom.play()
	data.unlocked = maxi(data.unlocked, mini(level + 1, 3))
	data.gold += 30
	save_game()
	if level < 3:
		screen("Level complete!", "+30 coins", [["Next level", intro.bind(level + 1)], ["Village upgrades", village], ["Main menu", menu]])
	else:
		screen("VICTORY", "The Aether-Root is healed. Oakhaven is safe.", [["Main menu", menu]])

func damage(n):
	if inv > 0 or block > 0:
		return
	hp -= n
	inv = 1.0
	snd.hurt.play()

func _process(dt):
	if not playing:
		return
	t += dt
	inv -= dt
	heal -= dt
	swing -= dt
	var move = Vector3(stick.x, 0, stick.y)
	var pos = hero.position + move * 6.0 * dt
	if move.length() > 0.1:
		hero.rotation.y = atan2(move.x, move.z)
	for s in solids:
		var away = Vector3(pos.x - s.x, 0, pos.z - s.z)
		if away.length() < 0.8 and pos.y < 1.5:
			pos += away.normalized() * (0.8 - away.length())
	vy -= 20.0 * dt
	pos.y += vy * dt
	if pos.y <= 0:
		pos.y = 0.0
		vy = 0.0
		jumps = 0
	pos.x = clampf(pos.x, -21, 21)
	pos.z = clampf(pos.z, -21, 21)
	hero.position = pos
	var walk = sin(t * 12) * 0.6 if move.length() > 0.1 else 0.0
	hero.get_node("leg0").rotation.x = walk
	hero.get_node("leg2").rotation.x = -walk
	if hero.has_node("model"):
		var model = hero.get_node("model")
		var moving = move.length() > 0.1
		model.position.y = absf(sin(t * 12)) * 0.1 if moving else 0.0
		model.rotation.x = 0.12 if moving else 0.0
		model.rotation.z = sin(t * 12) * 0.05 if moving else 0.0
		model.rotation.y = sin(swing * 18) * 0.5 if swing > 0 else 0.0
	hero.get_node("sword").rotation.y = (swing - 0.17) * 9 if swing > 0 else 0.0
	if hero.has_node("model"):
		var model = hero.get_node("model")
		var moving = move.length() > 0.1
		model.position.y = absf(sin(t * 11)) * 0.12 if moving else 0.0
		model.rotation.z = sin(t * 11) * 0.06 if moving else 0.0
		model.rotation.x = 0.12 if moving else 0.0
		model.rotation.y = sin(swing * 18) * 0.5 if swing > 0 else 0.0
		hero.get_node("sword").visible = swing > 0
	cam.position = cam.position.lerp(Vector3(pos.x, 7, pos.z + 9), 5 * dt)
	for f in foes:
		var d = pos - f.n.position
		d.y = 0
		f.flash -= dt
		f.n.visible = f.flash <= 0 or int(t * 30) % 2 == 0
		if d.length() < (25.0 if f.boss else 10.0):
			f.n.rotation.y = atan2(d.x, d.z)
			if d.length() > (2.5 if f.boss else 1.1):
				f.n.position += d.normalized() * (2.0 + level * 0.3) * dt
			elif pos.y < 1.0:
				damage(18 if f.boss else 8 + level * 2)
		if f.boss:
			f.cd -= dt
			if f.cd < 0:
				f.cd = 4.0
				snd.boom.play()
				if d.length() < 9 and pos.y < 0.6:
					damage(25)
			msg = "Shadow King %d   %s" % [f.hp, "JUMP NOW!" if f.cd < 0.8 else ""]
	for c in crystals:
		c.n.rotation.y += dt
	var goal = pos - hero.basis.z * 1.8
	goal.y = 0
	for c in coins:
		if c.position.distance_to(pos) < 6:
			goal = Vector3(c.position.x, 0, c.position.z)
	if x.order:
		goal = x.plate.position
	mia.position = mia.position.lerp(goal, 3 * dt)
	mia.rotation.y = atan2(pos.x - mia.position.x, pos.z - mia.position.z)
	for c in coins.duplicate():
		var flat = Vector3(c.position.x, 0, c.position.z)
		if flat.distance_to(mia.position) < 1 or flat.distance_to(pos) < 1:
			coins.erase(c)
			c.queue_free()
			data.gold += 5
			snd.coin.play()
			save_game()
	if hp < max_hp() * 0.3 and heal <= 0:
		hp += 25 + data.mia * 10
		heal = 15.0
		snd.coin.play()
	if portal and pos.distance_to(portal.position) < 1.8:
		win()
	elif hp <= 0:
		screen("Leo has fallen", "Upgrade in the village and try again.", [["Retry", intro.bind(level)], ["Village upgrades", village], ["Main menu", menu]])
	if playing:
		update_extra(dt)
		update_more(dt)
	hud.queue_redraw()

func draw_hud():
	if not playing:
		return
	var font = ThemeDB.fallback_font
	hud.draw_rect(Rect2(12, 12, 150, 14), Color(0, 0, 0, 0.6))
	hud.draw_rect(Rect2(12, 12, 150 * clampf(hp / max_hp(), 0, 1), 14), Color("e05a5a"))
	hud.draw_string(font, Vector2(12, 45), "Coins %d" % data.gold, HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
	hud.draw_rect(Rect2(554, 56, 77, 77), Color(0, 0, 0, 0.8))
	for cell in x.seen:
		hud.draw_rect(Rect2(554 + cell.x * 7, 56 + cell.y * 7, 7, 7), Color("3f6b52"))
	for c in crystals:
		if x.seen.has(cell_of(c.n.position)):
			hud.draw_circle(map_point(c.n.position), 3, Color("d070ff"))
	hud.draw_circle(map_point(hero.position), 3, Color.WHITE)
	hud.draw_string(font, Vector2(12, 64), "Herbs %d" % data.herbs, HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
	hud.draw_string(font, Vector2(200, 24), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 15)
	var base = stick_from if stick_id >= 0 else Vector2(80, 290)
	hud.draw_circle(base, 45, Color(1, 1, 1, 0.15))
	hud.draw_circle(base + stick * 30, 20, Color(1, 1, 1, 0.4))
	for b in [[JUMP, "Jump", 36], [SWORD, "Sword", 36], [PAUSE, "II", 20], [HOOK, "Hook", 30], [CALL, "Mia", 30], [BLOCK, "Shield", 34]]:
		hud.draw_circle(b[0], b[2], Color(1, 1, 1, 0.22))
		hud.draw_string(font, b[0] + Vector2(-len(b[1]) * 4, 5), b[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 14)

func build_extra():
	var elder = human("6b5b95", "dddddd", false)
	elder.position = Vector3(-5, 0, 13)
	var lantern = part(world, ball(0.35), "ffd45a", Vector3(17, 0.5, -6), true)
	var plate = part(world, cone(1.0, 1.0, 0.15), "7fd6b0", Vector3(9, 0.08, 9), true)
	var chest = part(world, cube(1.0, 0.7, 0.7), "d9a520", Vector3(-12, 0.35, 5))
	var cage = group(Vector3(-12, 0, 5))
	for i in 12:
		var a = i * TAU / 12
		part(cage, cube(0.12, 2.4, 0.12), "9aa0a8", Vector3(cos(a) * 1.3, 1.2, sin(a) * 1.3))
	var rope = group(Vector3(5, 0, 0))
	part(rope, cone(0.15, 0.15, 2.0), "c8a86b", Vector3(0, 1.0, 0))
	var crate = part(world, cube(3, 2, 3), "8a623c", Vector3(5, 7, -4))
	var posts = []
	for p in [Vector3(-9, 0, -5), Vector3(10, 0, -13)]:
		part(world, cone(0.25, 0.15, 4.0), "5a5f6b", p + Vector3(0, 2, 0))
		part(world, ball(0.4), "55ffd0", p + Vector3(0, 4.2, 0), true)
		posts.append(p + Vector3(0, 3, 0))
	var herbs = []
	for i in 8:
		herbs.append(part(world, ball(0.22), "7dff6a", Vector3(randf_range(-18, 18), 0.3, randf_range(-18, 12)), true))
	var bubble = part(world, ball(1.2), "66ccff", Vector3.ZERO, true)
	bubble.mesh.material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bubble.mesh.material.albedo_color.a = 0.25
	bubble.mesh.material.emission_energy_multiplier = 0.3
	block = 0.0
	block_wait = 0.0
	x = {"herbs": herbs, "bubble": bubble, "shots": [], "wait": 3.0, "seen": {}, "elder": elder, "lantern": lantern, "plate": plate, "chest": chest, "cage": cage, "rope": rope, "crate": crate, "posts": posts, "order": false, "falling": false, "landed": false, "looted": false, "quest": 0, "away": true, "pull": null}

func hook():
	for p in x.posts:
		if hero.position.distance_to(p) < 13:
			x.pull = p
			snd.jump.play()
			return
	msg = "Get closer to a hook post"

func accept(kind):
	x.quest = 1
	if kind:
		data.hearts += 1
		save_game()
	resume()

func update_extra(dt):
	if x.pull != null:
		hero.position = hero.position.move_toward(x.pull, 18 * dt)
		vy = 0.0
		if hero.position.distance_to(x.pull) < 0.6:
			x.pull = null
			vy = 4.0
	var p = hero.position
	var close = p.distance_to(x.elder.position) < 2.2
	if close and x.away:
		x.away = false
		if x.quest == 0:
			screen("Elder Rowan", "I lost my lantern in the east. Will you find it, child?", [["Of course, Elder. (+heart)", accept.bind(true)], ["Only if you pay.", accept.bind(false)]])
		elif x.quest == 2:
			x.quest = 3
			var reward = 40 + data.hearts * 5
			data.gold += reward
			save_game()
			screen("Elder Rowan", "My lantern! Take %d coins." % reward, [["Thank you", resume]])
		else:
			screen("Elder Rowan", "May the Aether-Root protect you.", [["Goodbye", resume]])
	elif not close:
		x.away = true
	x.lantern.visible = x.quest < 2
	if x.quest == 1 and p.distance_to(x.lantern.position) < 1.5:
		x.quest = 2
		snd.coin.play()
		msg = "Lantern found! Return to the Elder"
	var held = mia.position.distance_to(x.plate.position) < 1.3
	x.cage.visible = not held and not x.looted
	var d = Vector2(p.x + 12, p.z - 5).length()
	if x.cage.visible and d < 1.7:
		var out = Vector2(p.x + 12, p.z - 5).normalized() * 1.7
		hero.position.x = out.x - 12
		hero.position.z = out.y + 5
	elif held and not x.looted and d < 1.2:
		x.looted = true
		x.chest.visible = false
		data.gold += 60
		save_game()
		snd.coin.play()
		msg = "Chest: +60 coins"
	if x.falling and not x.landed:
		x.crate.position.y -= 12 * dt
		if x.crate.position.y <= 1:
			x.crate.position.y = 1.0
			x.landed = true
			snd.boom.play()
			for f in foes.duplicate():
				if not f.boss and f.n.position.distance_to(Vector3(5, 0, -4)) < 4:
					f.n.queue_free()
					foes.erase(f)

func craft():
	var cost = data.shield * 5
	if data.herbs >= cost and data.shield < 5:
		data.herbs -= cost
		data.shield += 1
		snd.coin.play()
		save_game()
	village()

func cell_of(p):
	return Vector2i(clampi(int((p.x + 22) / 4), 0, 10), clampi(int((p.z + 22) / 4), 0, 10))

func map_point(p):
	return Vector2(554 + (p.x + 22) * 1.75, 56 + (p.z + 22) * 1.75)

func update_more(dt):
	block -= dt
	block_wait -= dt
	var p = hero.position
	x.bubble.visible = block > 0
	x.bubble.position = p + Vector3(0, 1, 0)
	var here = cell_of(p)
	for i in range(-2, 3):
		for j in range(-2, 3):
			var cell = here + Vector2i(i, j)
			if cell.x >= 0 and cell.x <= 10 and cell.y >= 0 and cell.y <= 10:
				x.seen[cell] = true
	for h in x.herbs.duplicate():
		var flat = Vector3(h.position.x, 0, h.position.z)
		if flat.distance_to(p) < 1.2 or flat.distance_to(mia.position) < 2.0:
			x.herbs.erase(h)
			h.queue_free()
			data.herbs += 1
			snd.coin.play()
			save_game()
	x.wait -= dt
	if x.wait <= 0:
		x.wait = 3.0
		for f in foes:
			var d = p - f.n.position
			d.y = 0
			if d.length() > 4 and d.length() < 13:
				var orb = part(world, ball(0.3), "ff4fd0", f.n.position + Vector3(0, 1, 0), true)
				x.shots.append({"n": orb, "v": d.normalized() * 7, "life": 3.0, "back": false})
				break
	for q in x.shots.duplicate():
		q.n.position += q.v * dt
		q.life -= dt
		var dist = q.n.position.distance_to(p + Vector3(0, 1, 0))
		if not q.back and block > 0 and dist < 1.6:
			q.v = -q.v
			q.back = true
			snd.coin.play()
		elif not q.back and dist < 0.8:
			damage(10)
			q.life = 0
		if q.back:
			for f in foes.duplicate():
				if not f.boss and q.n.position.distance_to(f.n.position + Vector3(0, 1, 0)) < 1.2:
					f.n.queue_free()
					foes.erase(f)
					q.life = 0
		if q.life <= 0:
			q.n.queue_free()
			x.shots.erase(q)
