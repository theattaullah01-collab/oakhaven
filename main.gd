extends Node2D

const SAVE = "user://save.cfg"
const BUTTONS = {"l": Vector2(50, 312), "r": Vector2(130, 312), "h": Vector2(430, 312), "a": Vector2(510, 312), "j": Vector2(590, 312)}
const LABELS = {"l": "<", "r": ">", "h": "Hook", "a": "Sword", "j": "Jump"}
const GROUND = [[0, 800], [1020, 2300]]
const ANCHOR = Vector2(910, 110)

var fingers = {}
var key = {}
var hit = {}
var p; var mia; var foes; var coins; var crate; var core
var gold = 0
var sword = 1
var shake = 0.0
var state = "play"
var msg = ""

func _ready():
	var c = ConfigFile.new()
	if c.load(SAVE) == OK:
		gold = c.get_value("p", "gold", 0)
		sword = c.get_value("p", "sword", 1)
	reset()

func save_game():
	var c = ConfigFile.new()
	c.set_value("p", "gold", gold)
	c.set_value("p", "sword", sword)
	c.save(SAVE)

func reset():
	p = {"x": 80.0, "y": 300.0, "vx": 0.0, "vy": 0.0, "face": 1, "hp": 100.0, "inv": 0, "swing": 0, "on": true, "hook": false, "fly": false, "safe": 80.0}
	mia = {"x": 40.0, "y": 300.0, "cool": 0}
	foes = []
	for a in [[520, 400, 700], [1270, 1240, 1340], [1320, 1240, 1340], [1700, 1550, 1850], [1980, 1900, 2080]]:
		foes.append({"x": float(a[0]), "min": a[1], "max": a[2], "hp": 3, "d": 1, "inv": 0})
	coins = []
	crate = {"y": 70.0, "vy": 0.0, "cut": false, "done": false}
	core = {"hp": 6, "inv": 0}
	state = "play"
	msg = ""

func _input(e):
	if e is InputEventScreenTouch or e is InputEventScreenDrag:
		if e is InputEventScreenTouch and not e.pressed:
			fingers.erase(e.index)
		else:
			fingers[e.index] = e.position
		var now = {}
		for pos in fingers.values():
			for k in BUTTONS:
				if pos.distance_to(BUTTONS[k]) < 42:
					now[k] = true
		for k in now:
			if not key.has(k):
				hit[k] = true
		key = now

func hurt(f, n):
	f.hp -= n
	f.inv = 18
	f.x += p.face * 28
	shake = 6.0
	if f.hp <= 0:
		coins.append(f.x)

func reach(x):
	var d = (x - p.x) * p.face
	return d > -10 and d < 62 and p.y > 250

func _physics_process(_dt):
	step()
	hit = {}
	shake *= 0.85
	queue_redraw()

func step():
	if state != "play":
		if hit.has("j"):
			reset()
		return
	var dir = int(key.has("r")) - int(key.has("l"))
	if dir != 0:
		p.face = dir
	var me = Vector2(p.x, p.y - 20)
	if hit.has("h") and ANCHOR.x > p.x - 60 and me.distance_to(ANCHOR) < 250:
		p.hook = true
	if p.hook:
		if me.distance_to(ANCHOR) < 18:
			p.hook = false
			p.vx = 5.0 * p.face
			p.vy = -7.0
			p.fly = true
		else:
			var v = (ANCHOR - me).normalized() * 9
			p.vx = v.x
			p.vy = v.y
	else:
		if dir != 0:
			p.vx = dir * 3.5
		elif not p.fly:
			p.vx = 0.0
		if hit.has("j") and p.on:
			p.vy = -10.5
		p.vy += 0.5
	p.x = clampf(p.x + p.vx, 10, 2290)
	var prev = p.y
	p.y += p.vy
	p.on = false
	for s in GROUND:
		if p.x > s[0] - 8 and p.x < s[1] + 8 and prev <= 300 and p.y >= 300:
			p.y = 300.0
			p.vy = 0.0
			p.on = true
			p.fly = false
			if p.x > s[0] + 30 and p.x < s[1] - 30:
				p.safe = p.x
	if p.y > 450:
		p.hp -= 20
		p.x = p.safe
		p.y = 300.0
		p.vy = 0.0
		p.fly = false
	# village shrine: sword upgrade
	if hit.has("a") and p.x < 220 and p.swing == 0:
		if gold >= 30 and sword < 3:
			gold -= 30
			sword += 1
			msg = "Sword upgraded"
			save_game()
		else:
			msg = "Need 30 coins (max level 3)"
	if hit.has("a") and p.swing == 0:
		p.swing = 18
		if not crate.cut and absf(p.x + p.face * 25 - 1170) < 45:
			crate.cut = true
			msg = "Rope cut!"
	if p.swing > 0:
		p.swing -= 1
		for f in foes:
			if f.hp > 0 and f.inv == 0 and reach(f.x):
				hurt(f, sword)
		if core.hp > 0 and core.inv == 0 and reach(2180):
			core.hp -= sword
			core.inv = 18
			shake = 8.0
	if crate.cut and not crate.done:
		crate.vy += 0.6
		crate.y += crate.vy
		for f in foes:
			if crate.y > 255 and f.hp > 0 and absf(f.x - 1295) < 55:
				hurt(f, 9)
		if crate.y >= 272:
			crate.y = 272.0
			crate.done = true
			shake = 12.0
	p.inv = maxi(p.inv - 1, 0)
	core.inv = maxi(core.inv - 1, 0)
	for f in foes:
		if f.hp <= 0:
			continue
		if f.inv > 0:
			f.inv -= 1
		else:
			f.x += f.d * 1.2
			if f.x > f.max:
				f.d = -1
			if f.x < f.min:
				f.d = 1
		if p.inv == 0 and absf(f.x - p.x) < 24 and p.y > 270:
			p.hp -= 12
			p.inv = 60
			shake = 8.0
	# Mia: follow, loot, heal
	var target = Vector2(p.x - 40 * p.face, p.y)
	for c in coins:
		if absf(c - p.x) < 180:
			target = Vector2(c, 300)
	if absf(mia.x - p.x) > 260:
		mia.x = p.x - 30 * p.face
	mia.x = lerpf(mia.x, target.x, 0.08)
	mia.y = lerpf(mia.y, target.y, 0.15)
	for c in coins.duplicate():
		if absf(c - mia.x) < 22 or absf(c - p.x) < 22:
			coins.erase(c)
			gold += 10
			save_game()
	mia.cool = maxi(mia.cool - 1, 0)
	if p.hp < 30 and p.hp > 0 and mia.cool == 0:
		p.hp += 35
		mia.cool = 600
		msg = "Mia healed Leo"
	if p.hp <= 0:
		state = "lost"
	elif core.hp <= 0:
		state = "won"

func box(c, x, y, w, h):
	draw_rect(Rect2(x, y, w, h), Color(c))

func text(t, x, y, s = 16):
	draw_string(ThemeDB.fallback_font, Vector2(x, y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, s, Color("e8f2ea"))

func person(x, y, body):
	box(body, x - 9, y - 32, 18, 32)
	box("e6b98f", x - 7, y - 45, 14, 13)
	box("3a2a20", x - 8, y - 49, 16, 6)

func _draw():
	var cam = clampf(p.x - 260, 0, 1660)
	box("1b3440", 0, 0, 640, 360)
	draw_circle(Vector2(520, 60), 26, Color("c9e6d6"))
	for i in 30:
		var x = i * 110 - cam * 0.4
		draw_colored_polygon(PackedVector2Array([Vector2(x - 45, 310), Vector2(x, 130 + i * 37 % 80), Vector2(x + 45, 310)]), Color("15303a"))
	var off = Vector2(-cam + randf_range(-shake, shake), randf_range(-shake, shake))
	draw_set_transform(off)
	for s in GROUND:
		box("2b2a2f", s[0], 300, s[1] - s[0], 60)
		box("4f8a62", s[0], 300, s[1] - s[0], 6)
	box("c8a86b", 110, 250, 30, 50)
	text("Shrine: Sword lv %d (30 coins)" % sword, 40, 235, 13)
	box("7fd6b0", ANCHOR.x - 8, ANCHOR.y - 8, 16, 16)
	if p.hook:
		draw_line(Vector2(p.x, p.y - 20), ANCHOR, Color.WHITE, 2)
	box("6b4a30", 1166, 210, 8, 90)
	if not crate.cut:
		draw_polyline(PackedVector2Array([Vector2(1170, 230), Vector2(1170, 40), Vector2(1295, 40), Vector2(1295, 70)]), Color("c8a86b"), 3)
	box("8a623c", 1267, crate.y - 28, 56, 56)
	for f in foes:
		if f.hp > 0:
			box("ffffff" if f.inv > 0 else "4a2b5e", f.x - 15, 276, 30, 24)
			box("ff6b6b", f.x + f.d * 7 - 3, 282, 5, 5)
	for c in coins:
		draw_circle(Vector2(c, 292), 6, Color("f2c94c"))
	if core.hp > 0:
		box("ffffff" if core.inv > 0 else "9b3fd1", 2160, 230, 40, 70)
		text("Corruption %d" % core.hp, 2135, 220, 13)
	person(mia.x, mia.y, "b5566b")
	person(p.x, p.y, "ffffff" if p.inv % 8 > 4 else "3f7fb5")
	var a = 1.2 - p.swing / 9.0 if p.swing > 0 else -0.6
	var hand = Vector2(p.x + p.face * 8, p.y - 22)
	draw_line(hand, hand + Vector2(cos(a) * p.face, sin(a)) * 36, Color("cfd8dc"), 6)
	draw_set_transform(Vector2.ZERO)
	box("00000088", 12, 12, 154, 16)
	box("e05a5a", 14, 14, maxf(p.hp, 0) * 1.5, 12)
	text("Coins %d" % gold, 14, 48)
	text(msg, 250, 30)
	for k in BUTTONS:
		draw_circle(BUTTONS[k], 34, Color(1, 1, 1, 0.35 if key.has(k) else 0.15))
		text(LABELS[k], BUTTONS[k].x - len(LABELS[k]) * 4, BUTTONS[k].y + 5, 15)
	if state != "play":
		box("000000bb", 0, 0, 640, 360)
		text("Corruption destroyed!" if state == "won" else "Leo has fallen", 180, 160, 30)
		text("Press Jump to play again", 220, 200)
