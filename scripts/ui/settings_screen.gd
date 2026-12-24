extends Control
## Accessible settings screen: persistent volumes/mutes, camera shake and
## fullscreen. All controls apply live and save automatically via GameSettings.

signal navigate_requested(screen: String)

@onready var _master_slider: HSlider = %MasterSlider
@onready var _master_value: Label = %MasterValueLabel
@onready var _master_mute: Button = %MasterMuteButton
@onready var _music_slider: HSlider = %MusicSlider
@onready var _music_value: Label = %MusicValueLabel
@onready var _music_mute: Button = %MusicMuteButton
@onready var _sfx_slider: HSlider = %SfxSlider
@onready var _sfx_value: Label = %SfxValueLabel
@onready var _sfx_mute: Button = %SfxMuteButton
@onready var _preview_button: Button = %PreviewSfxButton
@onready var _shake_slider: HSlider = %ShakeSlider
@onready var _shake_value: Label = %ShakeValueLabel
@onready var _fullscreen_toggle: CheckButton = %FullscreenToggle
@onready var _reset_button: Button = %ResetDefaultsButton
@onready var _back_button: Button = %BackButton

var _settings: Node
var _preview_sfx: SfxDirector
var _syncing := false

func _ready() -> void:
	_settings = get_node_or_null("/root/GameSettings")
	_style_slider(_master_slider, UiTheme.CYAN)
	_style_slider(_music_slider, UiTheme.ENERGY)
	_style_slider(_sfx_slider, UiTheme.DANGER)
	_style_slider(_shake_slider, UiTheme.VIOLET)
	_back_button.pressed.connect(_on_back_pressed)
	_master_slider.value_changed.connect(_on_volume_changed.bind("master"))
	_music_slider.value_changed.connect(_on_volume_changed.bind("music"))
	_sfx_slider.value_changed.connect(_on_volume_changed.bind("sfx"))
	_shake_slider.value_changed.connect(_on_shake_changed)
	_master_mute.toggled.connect(_on_mute_toggled.bind("master"))
	_music_mute.toggled.connect(_on_mute_toggled.bind("music"))
	_sfx_mute.toggled.connect(_on_mute_toggled.bind("sfx"))
	_fullscreen_toggle.toggled.connect(_on_fullscreen_toggled)
	_reset_button.pressed.connect(_on_reset_pressed)
	_preview_button.pressed.connect(_on_preview_pressed)
	if _settings != null and not _settings.settings_changed.is_connected(_sync_from_settings):
		_settings.settings_changed.connect(_sync_from_settings)
	_sync_from_settings()

func _exit_tree() -> void:
	if _preview_sfx != null:
		_preview_sfx.stop_all()

func _style_slider(slider: HSlider, accent: Color) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.12, 0.19, 0.28, 0.95)
	track.set_corner_radius_all(5)
	track.content_margin_top = 5.0
	track.content_margin_bottom = 5.0
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = accent
	fill.shadow_color = Color(accent.r, accent.g, accent.b, 0.28)
	fill.shadow_size = 5
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill)

func _sync_from_settings() -> void:
	if _settings == null:
		return
	_syncing = true
	_master_slider.set_value_no_signal(float(_settings.master_volume))
	_music_slider.set_value_no_signal(float(_settings.music_volume))
	_sfx_slider.set_value_no_signal(float(_settings.sfx_volume))
	_shake_slider.set_value_no_signal(float(_settings.camera_shake_strength))
	_master_mute.set_pressed_no_signal(bool(_settings.master_muted))
	_music_mute.set_pressed_no_signal(bool(_settings.music_muted))
	_sfx_mute.set_pressed_no_signal(bool(_settings.sfx_muted))
	_fullscreen_toggle.set_pressed_no_signal(bool(_settings.fullscreen))
	_syncing = false
	_refresh_readouts()

func _refresh_readouts() -> void:
	_master_value.text = "%s٪" % UiTheme.fa_number(_master_slider.value)
	_music_value.text = "%s٪" % UiTheme.fa_number(_music_slider.value)
	_sfx_value.text = "%s٪" % UiTheme.fa_number(_sfx_slider.value)
	_shake_value.text = "%s٪" % UiTheme.fa_number(_shake_slider.value)
	_master_mute.text = "همه صداها: قطع" if _master_mute.button_pressed else "همه صداها: روشن"
	_music_mute.text = "موسیقی: قطع" if _music_mute.button_pressed else "موسیقی: روشن"
	_sfx_mute.text = "افکت‌ها: قطع" if _sfx_mute.button_pressed else "افکت‌ها: روشن"
	# Dim the affected readout while its channel is muted.
	_master_value.modulate.a = 0.35 if _master_mute.button_pressed else 1.0
	_music_value.modulate.a = 0.35 if _music_mute.button_pressed or _master_mute.button_pressed else 1.0
	_sfx_value.modulate.a = 0.35 if _sfx_mute.button_pressed or _master_mute.button_pressed else 1.0
	_shake_slider.editable = _settings != null

func _on_volume_changed(value: float, kind: String) -> void:
	if _syncing or _settings == null:
		return
	_settings.set_volume(kind, value)
	_refresh_readouts()

func _on_shake_changed(value: float) -> void:
	if _syncing or _settings == null:
		return
	_settings.set_camera_shake_strength(value)
	_refresh_readouts()

func _on_mute_toggled(pressed: bool, kind: String) -> void:
	if _syncing or _settings == null:
		return
	_settings.set_muted(kind, pressed)
	_refresh_readouts()

func _on_fullscreen_toggled(pressed: bool) -> void:
	if _syncing or _settings == null:
		return
	_settings.set_fullscreen(pressed)

func _on_reset_pressed() -> void:
	if _settings == null:
		return
	_settings.reset_to_defaults()
	_refresh_readouts()

func _on_preview_pressed() -> void:
	if _preview_sfx == null:
		_preview_sfx = SfxDirector.new()
		_preview_sfx.name = "SettingsPreviewSfx"
		add_child(_preview_sfx)
	_preview_sfx.play_effect("power_up")

func _on_back_pressed() -> void:
	navigate_requested.emit("menu")
