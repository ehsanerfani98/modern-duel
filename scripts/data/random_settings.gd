class_name RandomSettings
extends RefCounted
## Randomness data (GDD section 11): environmental events and chance values.
## Every probability and event number lives here so tests and cards read one source.

const EVENT_IDS: PackedStringArray = [
	"power_outage", "heavy_rain", "environmental_explosion", "communication_disruption",
]

const EVENT_DEFS := {
	"power_outage": {
		"label": "قطع برق",
		"text": "محدودیت کارت‌های اطلاعاتی: هر کارت اطلاعاتی ۱ انرژی بیشتر می‌خواهد.",
		"extra_cost": 1,
		"extra_cost_tags": ["info", "intel"],
	},
	"heavy_rain": {
		"label": "باران شدید",
		"text": "افزایش ریسک اختلال سلاح: احتمال گیرکردن سلاح هر دو بازیکن ۵٪ بیشتر می‌شود.",
		"jam_delta": 0.05,
		"jam_turns": 99,
	},
	"environmental_explosion": {
		"label": "انفجار محیطی",
		"text": "انفجار محیطی: هر دو بازیکن ۲ آسیب محیطی می‌گیرند.",
		"damage": 2,
	},
	"communication_disruption": {
		"label": "اختلال ارتباطی",
		"text": "محدودیت کارت‌های تاکتیکی: هر کارت تاکتیکی ۱ انرژی بیشتر می‌خواهد.",
		"extra_cost": 1,
		"extra_cost_types": [CardData.Type.TACTICAL],
	},
}

## Chance that an unexpected-event effect creates one random environmental event.
const UNEXPECTED_EVENT_CHANCE := 0.25
