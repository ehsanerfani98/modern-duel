class_name EquipmentSettings
extends RefCounted
## Visible equipment (GDD sections 10 and 12).
## Equipment is public information: both players see installed equipment.

const EQUIPMENT_DEFS := {
	"scope": {
		"label": "نشانه دوربین",
		"damage_bonus": 1,
		"damage_reduction": 0,
	},
	"armor": {
		"label": "زره",
		"damage_bonus": 0,
		"damage_reduction": 1,
	},
}
