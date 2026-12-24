class_name CardDB
extends RefCounted
## The 30 base cards of the MVP (GDD sections 3, 8, 17).
## Family counts: Attack 8, Defense 5, Tactical 6, Trick 3, Equipment 4, Support 4.

const ATTACK := CardData.Type.ATTACK
const DEFENSE := CardData.Type.DEFENSE
const TACTICAL := CardData.Type.TACTICAL
const TRICK := CardData.Type.TRICK
const EQUIPMENT := CardData.Type.EQUIPMENT
const SUPPORT := CardData.Type.SUPPORT

const T_NONE := CardData.Target.NONE
const T_SELF := CardData.Target.SELF
const T_ENEMY := CardData.Target.ENEMY

const L_NONE := CardData.AttackLevel.NONE
const L_NORMAL := CardData.AttackLevel.NORMAL
const L_ENHANCED := CardData.AttackLevel.ENHANCED
const L_EXECUTION := CardData.AttackLevel.EXECUTION

const TR_NONE := CardData.Trigger.NONE
const TR_MARKED := CardData.Trigger.TARGET_MARKED
const TR_VULNERABLE := CardData.Trigger.TARGET_VULNERABLE
const TR_DIRECT_ATTACK := CardData.Trigger.ON_DIRECT_ATTACK
const TR_ATTACK := CardData.Trigger.ON_ATTACK
const TR_ABILITY := CardData.Trigger.ON_ABILITY
const TR_BEING_ATTACKED := CardData.Trigger.ON_BEING_ATTACKED
const TR_SPECIAL_ATTACK := CardData.Trigger.ON_SPECIAL_ATTACK

const DECK_SIZE := 30
const PLAYER_COUNT := 2

static var _cards: Array[CardData] = []

static func all() -> Array[CardData]:
	if _cards.is_empty():
		_build()
	return _cards

static func get_by_id(card_id: String) -> CardData:
	for card in all():
		if card.id == card_id:
			return card
	return null

static func by_type(card_type: int) -> Array[CardData]:
	var result: Array[CardData] = []
	for card in all():
		if card.type == card_type:
			result.append(card)
	return result

static func has_id(card_id: String) -> bool:
	return get_by_id(card_id) != null

## Total copies available in the shared draft pool (two decks of 30).
static func draft_pool_size() -> int:
	var total := 0
	for card in all():
		total += card.max_copies
	return total

static func validate_all() -> PackedStringArray:
	var errors := PackedStringArray()
	var seen := {}
	for card in all():
		if seen.has(card.id):
			errors.append("%s: duplicate id" % card.id)
		seen[card.id] = true
		for error in card.validate():
			errors.append("%s: %s" % [card.id, error])
	return errors

static func _make(d: Dictionary) -> CardData:
	var card := CardData.new()
	card.id = str(d.get("id", ""))
	card.name = str(d.get("name", ""))
	card.type = d.get("type", CardData.Type.ATTACK)
	card.cost = int(d.get("cost", 0))
	card.target = d.get("target", CardData.Target.NONE)
	card.attack_level = d.get("attack_level", CardData.AttackLevel.NONE)
	card.uses_ammo = bool(d.get("uses_ammo", false))
	card.damage_min = int(d.get("damage_min", 0))
	card.damage_max = int(d.get("damage_max", d.get("damage_min", 0)))
	card.effects.assign(d.get("effects", []))
	card.trigger = d.get("trigger", CardData.Trigger.NONE)
	card.reaction_window = bool(d.get("reaction_window", false))
	card.randomness = d.get("randomness", {})
	card.duration = int(d.get("duration", 0))
	card.combo_tags = PackedStringArray(d.get("combo_tags", []))
	card.tags = PackedStringArray(d.get("tags", []))
	card.max_copies = int(d.get("max_copies", 2))
	card.text = str(d.get("text", ""))
	return card

static func _build() -> void:
	_cards = [
		# ---------------- Attack (8) ----------------
		_make({
			"id": "standard_shot", "name": "شلیک", "type": ATTACK, "cost": 1, "target": T_ENEMY,
			"attack_level": L_NORMAL, "uses_ammo": true, "damage_min": 4, "damage_max": 6,
			"reaction_window": true, "combo_tags": ["shot", "weapon"], "tags": ["weapon"],
			"max_copies": 3, "text": "یک شلیک معمولی به حریف. نیاز به مهمات دارد.",
		}),
		_make({
			"id": "aimed_shot", "name": "شلیک هدفمند", "type": ATTACK, "cost": 2, "target": T_ENEMY,
			"attack_level": L_ENHANCED, "uses_ammo": true, "damage_min": 8, "damage_max": 10,
			"trigger": TR_MARKED, "reaction_window": true, "combo_tags": ["shot", "weapon"],
			"tags": ["weapon"], "text": "شلیک تقویت‌شده به هدف نشانه‌گذاری‌شده. نیاز به مهمات دارد.",
		}),
		_make({
			"id": "burst_fire", "name": "رگبار کوتاه", "type": ATTACK, "cost": 2, "target": T_ENEMY,
			"attack_level": L_NORMAL, "uses_ammo": true, "damage_min": 5, "damage_max": 6,
			"reaction_window": true, "combo_tags": ["shot", "weapon"], "tags": ["weapon"],
			"text": "شلیک معمولی با آسیب پایدار. نیاز به مهمات دارد.",
		}),
		_make({
			"id": "surprise_attack", "name": "حمله غافلگیرانه", "type": ATTACK, "cost": 2, "target": T_ENEMY,
			"attack_level": L_NORMAL, "damage_min": 4, "damage_max": 6, "reaction_window": true,
			"combo_tags": ["surprise_attack", "melee"],
			"text": "حمله نزدیک به حریف. ترکیب با پرده دود قدرت آن را افزایش می‌دهد.",
		}),
		_make({
			"id": "execution", "name": "اجرای مرگبار", "type": ATTACK, "cost": 3, "target": T_ENEMY,
			"attack_level": L_EXECUTION, "uses_ammo": true, "trigger": TR_VULNERABLE,
			"reaction_window": true, "effects": [{"op": "execute"}],
			"combo_tags": ["execution"], "tags": ["weapon"], "max_copies": 1,
			"text": "اگر هدف آسیب‌پذیر باشد (Marked یا Exposed)، او را حذف می‌کند. حریف فرصت واکنش دفاعی معتبر دارد. نیاز به مهمات دارد.",
		}),
		_make({
			"id": "uncertain_shot", "name": "شلیک نامطمئن", "type": ATTACK, "cost": 1, "target": T_ENEMY,
			"attack_level": L_NORMAL, "uses_ammo": true, "damage_min": 4, "damage_max": 6,
			"reaction_window": true, "randomness": {"hit_chance": 0.6},
			"combo_tags": ["shot", "weapon"], "tags": ["random", "weapon"],
			"text": "شلیک معمولی با شانس اصابت ۶۰٪. در صورت خطا مهمات مصرف نمی‌شود.",
		}),
		_make({
			"id": "counterattack", "name": "ضدحمله", "type": ATTACK, "cost": 0, "target": T_ENEMY,
			"attack_level": L_NORMAL, "damage_min": 3, "damage_max": 3,
			"trigger": TR_BEING_ATTACKED, "tags": ["reaction"],
			"text": "واکنش: در پاسخ به حمله معتبر به خود، ۳ آسیب به مهاجم می‌زند.",
		}),
		_make({
			"id": "bayonet_strike", "name": "ضربه سرنیزه", "type": ATTACK, "cost": 1, "target": T_ENEMY,
			"attack_level": L_NORMAL, "damage_min": 4, "damage_max": 5, "reaction_window": true,
			"effects": [{"op": "status", "status": "wounded", "duration": 2}], "duration": 2,
			"combo_tags": ["melee"],
			"text": "حمله نزدیک بدون مصرف مهمات. هدف را Wounded می‌کند (۲ نوبت).",
		}),

		# ---------------- Defense (5) ----------------
		_make({
			"id": "dodge", "name": "جاخالی", "type": DEFENSE, "cost": 0, "target": T_NONE,
			"trigger": TR_DIRECT_ATTACK, "effects": [{"op": "cancel_direct_attack"}],
			"tags": ["reaction"],
			"text": "واکنش: یک حمله مستقیم واجد شرایط را خنثی می‌کند.",
		}),
		_make({
			"id": "take_cover", "name": "پناه گرفتن", "type": DEFENSE, "cost": 0, "target": T_NONE,
			"trigger": TR_ATTACK, "effects": [{"op": "reduce_damage", "amount": 5}],
			"tags": ["reaction"],
			"text": "واکنش: آسیب حمله را ۵ واحد کاهش می‌دهد.",
		}),
		_make({
			"id": "trench", "name": "سنگر", "type": DEFENSE, "cost": 1, "target": T_SELF,
			"effects": [{"op": "status", "status": "covered", "duration": 2}], "duration": 2,
			"text": "وضعیت Covered می‌دهد: آسیب حملات مستقیم کاهش می‌یابد (۲ نوبت).",
		}),
		_make({
			"id": "ballistic_shield", "name": "سپر بالستیک", "type": DEFENSE, "cost": 2, "target": T_SELF,
			"effects": [{"op": "status", "status": "covered", "duration": 3}], "duration": 3,
			"text": "پوشش قوی در برابر حملات مستقیم (Covered، ۳ نوبت).",
		}),
		_make({
			"id": "emergency_shield", "name": "سپر اضطراری", "type": DEFENSE, "cost": 1, "target": T_SELF,
			"effects": [{"op": "shield", "amount": 3}],
			"text": "۳ واحد سپر ایجاد می‌کند که پیش از جان، آسیب را جذب می‌کند.",
		}),

		# ---------------- Tactical (6) ----------------
		_make({
			"id": "mark_target", "name": "نشانه‌گیری", "type": TACTICAL, "cost": 1, "target": T_ENEMY,
			"effects": [{"op": "status", "status": "marked", "duration": 2}], "duration": 2,
			"reaction_window": true, "combo_tags": ["mark"],
			"text": "هدف را Marked می‌کند (۲ نوبت) و در برابر حمله ویژه آسیب‌پذیر می‌شود. ترکیب با شلیک آسیب را افزایش می‌دهد.",
		}),
		_make({
			"id": "spy", "name": "جاسوسی", "type": TACTICAL, "cost": 1, "target": T_ENEMY,
			"effects": [{"op": "reveal_hand", "count": 2}], "reaction_window": true,
			"tags": ["info", "intel"], "combo_tags": ["spy"],
			"text": "۲ کارت تصادفی از دست حریف را آشکار می‌کند. با رویداد قطع برق محدود می‌شود.",
		}),
		_make({
			"id": "smoke_screen", "name": "پرده دود", "type": TACTICAL, "cost": 1, "target": T_SELF,
			"effects": [{"op": "status", "status": "covered", "duration": 1}], "duration": 1,
			"combo_tags": ["smoke"],
			"text": "کمی پوشش می‌دهد (Covered، ۱ نوبت). ترکیب با حمله غافلگیرانه قدرت آن حمله را افزایش می‌دهد.",
		}),
		_make({
			"id": "sabotage", "name": "خرابکاری", "type": TACTICAL, "cost": 2, "target": T_ENEMY,
			"effects": [
				{"op": "status", "status": "exposed", "duration": 2},
				{"op": "status", "status": "poisoned", "duration": 2},
			], "duration": 2, "reaction_window": true, "combo_tags": ["sabotage"],
			"text": "دفاع حریف را مختل می‌کند: Exposed و Poisoned (۲ نوبت). ترکیب با شلیک دفاع حریف را بیشتر تضعیف می‌کند.",
		}),
		_make({
			"id": "disrupt", "name": "اختلال", "type": TACTICAL, "cost": 0, "target": T_NONE,
			"trigger": TR_ABILITY, "effects": [{"op": "cancel_ability"}], "tags": ["reaction"],
			"text": "واکنش: یک قابلیت مشخص کارت حریف را لغو می‌کند.",
		}),
		_make({
			"id": "recon", "name": "شناسایی", "type": TACTICAL, "cost": 1, "target": T_ENEMY,
			"effects": [{"op": "reveal_traps"}, {"op": "estimate_ammo"}],
			"tags": ["info", "intel"],
			"text": "تله‌های مخفی حریف را آشکار و مقدار مهمات او را تخمین می‌زند. با رویداد قطع برق محدود می‌شود.",
		}),

		# ---------------- Trick (3) ----------------
		_make({
			"id": "deception", "name": "فریب", "type": TRICK, "cost": 1, "target": T_ENEMY,
			"effects": [
				{"op": "weaken_next_attack", "amount": 2},
				{"op": "status", "status": "stunned", "duration": 1},
			], "duration": 1, "reaction_window": true, "combo_tags": ["deception"],
			"text": "حمله بعدی حریف را ۲ واحد ضعیف و او را Stunned می‌کند (۱ نوبت). ترکیب با جاسوسی اطلاعات گمراه‌کننده می‌سازد.",
		}),
		_make({
			"id": "steal_card", "name": "سرقت کارت تصادفی", "type": TRICK, "cost": 2, "target": T_ENEMY,
			"effects": [{"op": "steal_card", "count": 1}], "randomness": {"steal_count": 1},
			"reaction_window": true, "tags": ["random"], "combo_tags": ["steal"],
			"text": "یک کارت تصادفی از دست حریف را می‌گیرد (اگر جای خالی در دست باشد).",
		}),
		_make({
			"id": "redirect_target", "name": "منحرف‌کردن هدف", "type": TRICK, "cost": 0, "target": T_NONE,
			"trigger": TR_SPECIAL_ATTACK, "effects": [{"op": "weaken_special_attack", "amount": 4}],
			"tags": ["reaction"],
			"text": "واکنش: حمله تقویت‌شده یا ویژه حریف را ۴ واحد تضعیف می‌کند.",
		}),

		# ---------------- Equipment (4) ----------------
		_make({
			"id": "weapon_repair", "name": "تعمیر سلاح", "type": EQUIPMENT, "cost": 1, "target": T_SELF,
			"effects": [{"op": "set_weapon_state", "state": "healthy"}], "tags": ["repair"],
			"text": "سلاح را سالم می‌کند و احتمال گیرکردن را به کمترین مقدار برمی‌گرداند.",
		}),
		_make({
			"id": "weapon_oil", "name": "روغن‌کاری سلاح", "type": EQUIPMENT, "cost": 1, "target": T_SELF,
			"effects": [{"op": "jam_modifier", "delta": -0.10, "duration": 3}], "duration": 3,
			"tags": ["repair"],
			"text": "احتمال گیرکردن سلاح را ۱۰٪ کاهش می‌دهد (۳ نوبت).",
		}),
		_make({
			"id": "reload", "name": "بارگذاری مجدد", "type": EQUIPMENT, "cost": 1, "target": T_SELF,
			"effects": [{"op": "reload", "min": 1, "max": 3}],
			"randomness": {"reload_min": 1, "reload_max": 3, "hidden": true}, "tags": ["reload"],
			"text": "۱ تا ۳ گلوله تصادفی به خشاب اضافه می‌کند تا سقف ۳. مقدار آن مخفی می‌ماند.",
		}),
		_make({
			"id": "random_reload", "name": "بارگذاری تصادفی", "type": EQUIPMENT, "cost": 0, "target": T_SELF,
			"effects": [{"op": "reload", "min": 1, "max": 3}],
			"randomness": {"reload_min": 1, "reload_max": 3, "bonus_chance": 0.25, "hidden": true},
			"tags": ["random", "reload"],
			"text": "بارگذاری رایگان و تصادفی: ۱ تا ۳ گلوله، با ۲۵٪ شانس یک گلوله بیشتر (تا سقف خشاب).",
		}),

		# ---------------- Support (4) ----------------
		_make({
			"id": "first_aid", "name": "کمک‌های اولیه", "type": SUPPORT, "cost": 1, "target": T_SELF,
			"effects": [{"op": "heal", "amount": 3}], "tags": ["heal"],
			"text": "۳ واحد جان بازیابی می‌کند. در Sudden Death غیرفعال است.",
		}),
		_make({
			"id": "supplies", "name": "تدارکات", "type": SUPPORT, "cost": 1, "target": T_SELF,
			"effects": [{"op": "draw", "count": 2}], "tags": ["draw"],
			"text": "۲ کارت می‌کشد (تا سقف ۸ کارت دست).",
		}),
		_make({
			"id": "morale", "name": "روحیه", "type": SUPPORT, "cost": 1, "target": T_SELF,
			"effects": [{"op": "gain_energy", "amount": 1}],
			"text": "۱ انرژی اضافه برای همین نوبت می‌دهد.",
		}),
		_make({
			"id": "armored_support", "name": "پشتیبانی زرهی", "type": SUPPORT, "cost": 2, "target": T_SELF,
			"effects": [
				{"op": "status", "status": "covered", "duration": 2},
				{"op": "shield", "amount": 2},
			], "duration": 2, "tags": ["armor"],
			"text": "پوشش (Covered، ۲ نوبت) و ۲ واحد سپر می‌دهد.",
		}),
	]
