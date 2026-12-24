class_name EffectRegistry
extends RefCounted
## The 30 effects of the test page.
##
## Every entry has:
##   id      unique key
##   title   Persian label shown on the button
##   script  the effect scene script (extends BaseVfx)
##   aim     p2e = player -> enemy, e2p = enemy -> player,
##           player = at player, enemy = at enemy
##   events  timed state changes for the markers (damage, heal, shield, ...)

static var CATEGORIES: Array = [
	{
		"id": "shoot",
		"title": "شلیک",
		"color": Color(1.0, 0.72, 0.28),
		"effects": [
			{
				"id": "single_shot", "title": "شلیک گلوله", "aim": "p2e",
				"script": preload("res://scripts/effects/shoot_single.gd"),
				"events": [
					{"t": 0.21, "act": "damage", "who": "enemy", "v": 10.0},
					{"t": 0.23, "act": "float", "who": "enemy", "text": "-10", "color": Color(1.0, 0.85, 0.4)},
				],
			},
			{
				"id": "triple_burst", "title": "رگبار سه‌گلوله‌ای", "aim": "p2e",
				"script": preload("res://scripts/effects/shoot_burst.gd"),
				"events": [
					{"t": 0.18, "act": "damage", "who": "enemy", "v": 8.0},
					{"t": 0.20, "act": "float", "who": "enemy", "text": "-8", "color": Color(1.0, 0.85, 0.4)},
					{"t": 0.31, "act": "damage", "who": "enemy", "v": 8.0},
					{"t": 0.33, "act": "float", "who": "enemy", "text": "-8", "color": Color(1.0, 0.85, 0.4)},
					{"t": 0.44, "act": "damage", "who": "enemy", "v": 8.0},
					{"t": 0.46, "act": "float", "who": "enemy", "text": "-8", "color": Color(1.0, 0.85, 0.4)},
				],
			},
			{
				"id": "shotgun", "title": "شاتگان", "aim": "p2e",
				"script": preload("res://scripts/effects/shoot_shotgun.gd"),
				"events": [
					{"t": 0.15, "act": "damage", "who": "enemy", "v": 28.0},
					{"t": 0.17, "act": "float", "who": "enemy", "text": "-28", "color": Color(1.0, 0.85, 0.4), "size": 28},
					{"t": 0.02, "act": "shake", "v": 5.0},
				],
			},
			{
				"id": "plasma_bolt", "title": "گلوله پلاسما", "aim": "p2e",
				"script": preload("res://scripts/effects/shoot_plasma.gd"),
				"events": [
					{"t": 0.59, "act": "damage", "who": "enemy", "v": 22.0},
					{"t": 0.61, "act": "float", "who": "enemy", "text": "-22", "color": Color(0.55, 0.88, 1.0)},
					{"t": 0.58, "act": "shake", "v": 5.0},
				],
			},
			{
				"id": "laser_beam", "title": "پرتوی لیزر", "aim": "p2e",
				"script": preload("res://scripts/effects/shoot_laser.gd"),
				"events": [
					{"t": 0.22, "act": "shake", "v": 3.0},
					{"t": 0.26, "act": "damage", "who": "enemy", "v": 30.0},
					{"t": 0.28, "act": "float", "who": "enemy", "text": "-30", "color": Color(0.5, 0.96, 1.0), "size": 28},
				],
			},
			{
				"id": "rocket", "title": "موشک انفجاری", "aim": "p2e",
				"script": preload("res://scripts/effects/shoot_rocket.gd"),
				"events": [
					{"t": 0.58, "act": "shake", "v": 12.0},
					{"t": 0.59, "act": "knockback", "who": "enemy", "v": 26.0},
					{"t": 0.60, "act": "damage", "who": "enemy", "v": 45.0},
					{"t": 0.63, "act": "float", "who": "enemy", "text": "-45", "color": Color(1.0, 0.62, 0.3), "size": 30},
				],
			},
			{
				"id": "lightning", "title": "صاعقه", "aim": "p2e",
				"script": preload("res://scripts/effects/shoot_lightning.gd"),
				"events": [
					{"t": 0.05, "act": "flash", "color": Color(0.7, 0.78, 1.0), "v": 0.16},
					{"t": 0.06, "act": "shake", "v": 4.0},
					{"t": 0.07, "act": "damage", "who": "enemy", "v": 18.0},
					{"t": 0.09, "act": "float", "who": "enemy", "text": "-18", "color": Color(0.78, 0.84, 1.0)},
				],
			},
			{
				"id": "frost_shard", "title": "شلیک یخی", "aim": "p2e",
				"script": preload("res://scripts/effects/shoot_frost.gd"),
				"events": [
					{"t": 0.3, "act": "damage", "who": "enemy", "v": 14.0},
					{"t": 0.32, "act": "float", "who": "enemy", "text": "-14", "color": Color(0.66, 0.92, 1.0)},
				],
			},
		],
	},
	{
		"id": "defense",
		"title": "دفاع و برخورد",
		"color": Color(0.38, 0.82, 1.0),
		"effects": [
			{
				"id": "deflect", "title": "دفع گلوله", "aim": "e2p",
				"script": preload("res://scripts/effects/deflect.gd"),
				"events": [
					{"t": 0.21, "act": "shake", "v": 3.0},
					{"t": 0.23, "act": "float", "who": "player", "text": "DEFLECT!", "color": Color(0.6, 0.94, 1.0)},
				],
			},
			{
				"id": "shockwave", "title": "موج ضربه‌ای", "aim": "p2e",
				"script": preload("res://scripts/effects/shockwave.gd"),
				"events": [
					{"t": 0.02, "act": "shake", "v": 4.0},
					{"t": 0.44, "act": "knockback", "who": "enemy", "v": 34.0},
					{"t": 0.45, "act": "damage", "who": "enemy", "v": 6.0},
					{"t": 0.47, "act": "float", "who": "enemy", "text": "-6", "color": Color(0.62, 0.88, 1.0)},
				],
			},
			{
				"id": "explosion", "title": "انفجار", "aim": "enemy",
				"script": preload("res://scripts/effects/explosion.gd"),
				"events": [
					{"t": 0.0, "act": "shake", "v": 15.0},
					{"t": 0.04, "act": "knockback", "who": "enemy", "v": 26.0},
					{"t": 0.05, "act": "damage", "who": "enemy", "v": 50.0},
					{"t": 0.10, "act": "float", "who": "enemy", "text": "-50", "color": Color(1.0, 0.62, 0.3), "size": 32},
				],
			},
			{
				"id": "slash", "title": "قوس شمشیر", "aim": "p2e",
				"script": preload("res://scripts/effects/slash.gd"),
				"events": [
					{"t": 0.35, "act": "damage", "who": "enemy", "v": 16.0},
					{"t": 0.36, "act": "knockback", "who": "enemy", "v": 12.0},
					{"t": 0.37, "act": "float", "who": "enemy", "text": "-16", "color": Color(0.82, 0.96, 1.0)},
				],
			},
			{
				"id": "defense_pulse", "title": "پالس دفاعی", "aim": "player",
				"script": preload("res://scripts/effects/defense_pulse.gd"),
				"events": [
					{"t": 0.0, "act": "shield", "who": "player", "v": 1.2},
					{"t": 0.02, "act": "shake", "v": 3.0},
					{"t": 0.12, "act": "float", "who": "player", "text": "GUARD", "color": Color(0.55, 0.92, 1.0)},
				],
			},
			{
				"id": "enemy_fire", "title": "شلیک دشمن", "aim": "e2p",
				"script": preload("res://scripts/effects/enemy_fire.gd"),
				"events": [
					{"t": 0.17, "act": "damage", "who": "player", "v": 5.0},
					{"t": 0.19, "act": "float", "who": "player", "text": "-5", "color": Color(1.0, 0.45, 0.38)},
					{"t": 0.31, "act": "damage", "who": "player", "v": 5.0},
					{"t": 0.33, "act": "float", "who": "player", "text": "-5", "color": Color(1.0, 0.45, 0.38)},
					{"t": 0.45, "act": "damage", "who": "player", "v": 5.0},
					{"t": 0.47, "act": "float", "who": "player", "text": "-5", "color": Color(1.0, 0.45, 0.38)},
				],
			},
			{
				"id": "hit_taken", "title": "آسیب دیدن", "aim": "player",
				"script": preload("res://scripts/effects/hit_taken.gd"),
				"events": [
					{"t": 0.0, "act": "shake", "v": 8.0},
					{"t": 0.0, "act": "flash", "color": Color(1.0, 0.2, 0.18), "v": 0.3},
					{"t": 0.0, "act": "damage", "who": "player", "v": 15.0},
					{"t": 0.08, "act": "float", "who": "player", "text": "-15", "color": Color(1.0, 0.45, 0.38), "size": 28},
				],
			},
		],
	},
	{
		"id": "heal",
		"title": "جان و تقویت",
		"color": Color(0.38, 1.0, 0.56),
		"effects": [
			{
				"id": "heal", "title": "افزایش جان", "aim": "player",
				"script": preload("res://scripts/effects/heal_plus.gd"),
				"events": [
					{"t": 0.15, "act": "heal", "who": "player", "v": 25.0},
					{"t": 0.25, "act": "float", "who": "player", "text": "+25", "color": Color(0.5, 1.0, 0.62), "size": 28},
				],
			},
			{
				"id": "medkit", "title": "جعبه درمان", "aim": "player",
				"script": preload("res://scripts/effects/medkit_pickup.gd"),
				"events": [
					{"t": 0.44, "act": "heal", "who": "player", "v": 40.0},
					{"t": 0.50, "act": "float", "who": "player", "text": "+40", "color": Color(0.5, 1.0, 0.62), "size": 30},
				],
			},
			{
				"id": "health_orb", "title": "گوی جان", "aim": "p2e",
				"script": preload("res://scripts/effects/health_orb.gd"),
				"events": [
					{"t": 0.73, "act": "heal", "who": "player", "v": 15.0},
					{"t": 0.80, "act": "float", "who": "player", "text": "+15", "color": Color(0.5, 1.0, 0.62)},
				],
			},
			{
				"id": "revive", "title": "احیای کامل", "aim": "player",
				"script": preload("res://scripts/effects/revive.gd"),
				"events": [
					{"t": 0.05, "act": "flash", "color": Color(1.0, 0.9, 0.65), "v": 0.18},
					{"t": 0.45, "act": "fullheal", "who": "player"},
					{"t": 0.52, "act": "float", "who": "player", "text": "MAX HP", "color": Color(1.0, 0.88, 0.5), "size": 28},
				],
			},
			{
				"id": "speed_boost", "title": "افزایش سرعت", "aim": "player",
				"script": preload("res://scripts/effects/speed_boost.gd"),
				"events": [
					{"t": 0.15, "act": "float", "who": "player", "text": "SPEED+", "color": Color(0.5, 0.94, 1.0)},
				],
			},
			{
				"id": "power_up", "title": "افزایش قدرت", "aim": "player",
				"script": preload("res://scripts/effects/power_up.gd"),
				"events": [
					{"t": 0.0, "act": "shake", "v": 3.0},
					{"t": 0.2, "act": "float", "who": "player", "text": "POWER+", "color": Color(1.0, 0.68, 0.34)},
				],
			},
		],
	},
	{
		"id": "shield",
		"title": "سپر و محافظ",
		"color": Color(1.0, 0.82, 0.36),
		"effects": [
			{
				"id": "shield_energy", "title": "سپر انرژی", "aim": "player",
				"script": preload("res://scripts/effects/shield_energy.gd"),
				"events": [
					{"t": 0.0, "act": "shield", "who": "player", "v": 2.45},
					{"t": 0.12, "act": "float", "who": "player", "text": "SHIELD", "color": Color(0.55, 0.93, 1.0)},
				],
			},
			{
				"id": "shield_hex", "title": "محافظ شش‌ضلعی", "aim": "player",
				"script": preload("res://scripts/effects/shield_hex.gd"),
				"events": [
					{"t": 0.0, "act": "shield", "who": "player", "v": 2.3},
					{"t": 0.15, "act": "float", "who": "player", "text": "BARRIER", "color": Color(1.0, 0.86, 0.45)},
				],
			},
			{
				"id": "shield_ice", "title": "سپر یخی", "aim": "player",
				"script": preload("res://scripts/effects/shield_ice.gd"),
				"events": [
					{"t": 0.0, "act": "shield", "who": "player", "v": 2.3},
					{"t": 0.15, "act": "float", "who": "player", "text": "ICE ARMOR", "color": Color(0.72, 0.93, 1.0)},
				],
			},
			{
				"id": "shield_break", "title": "شکستن سپر", "aim": "e2p",
				"script": preload("res://scripts/effects/shield_break.gd"),
				"events": [
					{"t": 0.0, "act": "shield", "who": "player", "v": 0.2},
					{"t": 0.2, "act": "shield_off", "who": "player"},
					{"t": 0.2, "act": "shake", "v": 7.0},
					{"t": 0.25, "act": "float", "who": "player", "text": "SHIELD BREAK", "color": Color(1.0, 0.6, 0.5)},
				],
			},
			{
				"id": "guardian_circle", "title": "دایره محافظ", "aim": "player",
				"script": preload("res://scripts/effects/guardian_circle.gd"),
				"events": [
					{"t": 0.0, "act": "shield", "who": "player", "v": 2.5},
					{"t": 0.15, "act": "float", "who": "player", "text": "WARD", "color": Color(1.0, 0.86, 0.45)},
				],
			},
		],
	},
	{
		"id": "misc",
		"title": "مرگ و جمع‌آوری",
		"color": Color(0.82, 0.58, 1.0),
		"effects": [
			{
				"id": "enemy_death", "title": "مرگ دشمن", "aim": "enemy",
				"script": preload("res://scripts/effects/enemy_death.gd"),
				"events": [
					{"t": 0.02, "act": "flash", "color": Color(1.0, 0.85, 0.7), "v": 0.14},
					{"t": 0.04, "act": "shake", "v": 10.0},
					{"t": 0.12, "act": "die", "who": "enemy"},
					{"t": 0.30, "act": "float", "who": "enemy", "text": "+100", "color": Color(1.0, 0.86, 0.42), "size": 28},
				],
			},
			{
				"id": "player_death", "title": "مرگ بازیکن", "aim": "player",
				"script": preload("res://scripts/effects/player_death.gd"),
				"events": [
					{"t": 0.02, "act": "flash", "color": Color(1.0, 0.25, 0.22), "v": 0.34},
					{"t": 0.03, "act": "shake", "v": 14.0},
					{"t": 0.25, "act": "die", "who": "player"},
					{"t": 0.40, "act": "float", "who": "player", "text": "DESTROYED", "color": Color(1.0, 0.45, 0.38), "size": 28},
				],
			},
			{
				"id": "xp_pickup", "title": "جمع‌آوری امتیاز", "aim": "p2e",
				"script": preload("res://scripts/effects/xp_pickup.gd"),
				"events": [
					{"t": 0.96, "act": "float", "who": "player", "text": "+10 XP", "color": Color(1.0, 0.86, 0.42), "size": 26},
				],
			},
			{
				"id": "poison", "title": "مسمومیت", "aim": "enemy",
				"script": preload("res://scripts/effects/poison.gd"),
				"events": [
					{"t": 0.30, "act": "damage", "who": "enemy", "v": 5.0},
					{"t": 0.32, "act": "float", "who": "enemy", "text": "-5", "color": Color(0.55, 1.0, 0.45)},
					{"t": 0.85, "act": "damage", "who": "enemy", "v": 5.0},
					{"t": 0.87, "act": "float", "who": "enemy", "text": "-5", "color": Color(0.55, 1.0, 0.45)},
					{"t": 1.40, "act": "damage", "who": "enemy", "v": 5.0},
					{"t": 1.42, "act": "float", "who": "enemy", "text": "-5", "color": Color(0.55, 1.0, 0.45)},
				],
			},
		],
	},
]

static func total_effects() -> int:
	var n := 0
	for c in CATEGORIES:
		n += (c.effects as Array).size()
	return n
