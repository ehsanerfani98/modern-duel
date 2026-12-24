extends PanelContainer
class_name PlayerHud
## Shows one player: HP, energy, hand count, weapon and statuses.
## Ammo and hand details are shown only when is_owner is true (GDD section 10).

const WEAPON_LABELS := {0: "سالم", 1: "آسیب‌دیده", 2: "دستکاری‌شده"}

@onready var _name_label: Label = %NameLabel
@onready var _rounds_label: Label = %RoundsLabel
@onready var _status_label: Label = %StatusLabel
@onready var _hp_bar: ProgressBar = %HpBar
@onready var _hp_label: Label = %HpLabel
@onready var _energy_label: Label = %EnergyLabel
@onready var _hand_label: Label = %HandLabel
@onready var _ammo_label: Label = %AmmoLabel
@onready var _shield_label: Label = %ShieldLabel
@onready var _weapon_label: Label = %WeaponLabel
@onready var _equipment_label: Label = %EquipmentLabel

func _ready() -> void:
	_hp_bar.add_theme_stylebox_override("fill", UiTheme.flat_style(UiTheme.SUCCESS, 8, 0, Color.TRANSPARENT, 0, 0))

func update_from_player(player: PlayerState, is_owner: bool) -> void:
	if player == null:
		return
	var view := player.get_owner_view() if is_owner else player.get_public_view()
	update_view(view, is_owner)

func update_view(view: Dictionary, is_owner: bool) -> void:
	_name_label.text = str(view.get("display_name", ""))
	var hp := int(view.get("hp", 0))
	var max_hp := int(view.get("max_hp", 20))
	_hp_bar.max_value = max_hp
	_hp_bar.value = hp
	_hp_label.text = "%s از %s" % [UiTheme.fa_number(hp), UiTheme.fa_number(max_hp)]
	_energy_label.text = "انرژی: %s از %s" % [UiTheme.fa_number(int(view.get("energy", 0))), UiTheme.fa_number(int(view.get("max_energy", 3)))]
	_hand_label.text = "دست: %s کارت" % UiTheme.fa_number(int(view.get("hand_count", 0)))
	# Ammo is hidden information: only the weapon owner sees it.
	_ammo_label.visible = is_owner
	_ammo_label.text = "خشاب: %s" % UiTheme.fa_number(int(view.get("ammo", 0))) if is_owner else ""
	var shield := int(view.get("shield", 0))
	_shield_label.visible = shield > 0
	_shield_label.text = "سپر: %s" % UiTheme.fa_number(shield)
	_rounds_label.text = "برد راند: %s" % UiTheme.fa_number(int(view.get("rounds_won", 0)))
	_weapon_label.text = "سلاح: %s" % WEAPON_LABELS.get(int(view.get("weapon_state", 0)), "سالم")
	var statuses: Dictionary = view.get("statuses", {})
	_status_label.visible = not statuses.is_empty()
	if statuses.is_empty():
		_status_label.text = ""
	else:
		var parts: Array[String] = []
		for status_id in CardData.STATUS_IDS:
			if statuses.has(status_id):
				parts.append("%s (%s)" % [StatusEffectManager.display_name(status_id), UiTheme.fa_number(int(statuses[status_id]))])
		for status_id in statuses:
			if not (str(status_id) in CardData.STATUS_IDS):
				parts.append("%s (%s)" % [str(status_id), UiTheme.fa_number(int(statuses[status_id]))])
		_status_label.text = "وضعیت‌ها: " + "، ".join(parts)
	var equipment: Array = view.get("equipment", [])
	_equipment_label.visible = not equipment.is_empty()
	if equipment.is_empty():
		_equipment_label.text = ""
	else:
		var items: Array[String] = []
		for item in equipment:
			items.append(StatusEffectManager.equipment_display_name(str(item)))
		_equipment_label.text = "تجهیزات: " + "، ".join(items)
