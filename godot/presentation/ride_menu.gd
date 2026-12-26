extends PanelContainer

signal ride_requested
signal retry_requested
signal history_requested
signal preferences_changed

const Store = preload("res://godot/core/settings_store.gd")
const Bindings = preload("res://godot/core/ride_bindings.gd")
const GOLD := Color("f5ba66")
const INK := Color("10191ff5")
const PARENT := {"Settings": "", "Display": "Settings", "Sound": "Settings",
	"Controls": "Settings", "Bind": "Controls", "Replace": "Settings"}

var store: Store
var prefs: Dictionary
var load_error := ""
var page := ""
var capture := ""
var device := "Keyboard"
var headline := "LANE WEAVER"
var summary := ""
var records_button: Button
@onready var stack := VBoxContainer.new()
@onready var caption := Label.new()
@onready var title := Label.new()
@onready var notice := Label.new()
@onready var scroll := ScrollContainer.new()
@onready var rows := VBoxContainer.new()
@onready var hints := Label.new()
@onready var back := Button.new()
var primary: Button
var retry: Button
var options: Button
var bindings := {}


func _ready() -> void:
	add_child(stack)
	stack.add_theme_constant_override("separation", 10)
	for label in [caption, title, notice]:
		stack.add_child(label)
	caption.modulate = GOLD
	notice.modulate = Color("ffad92")
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(scroll)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 7)
	stack.add_child(hints)
	hints.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(back)
	back.pressed.connect(go_back)
	records_button = _button("", history_requested.emit)
	rows.minimum_size_changed.connect(_layout)
	stack.minimum_size_changed.connect(_layout)
	get_viewport().size_changed.connect(_layout)
	if DisplayServer.is_touchscreen_available() or get_viewport_rect().size.aspect() < 1.:
		device = "Touch"


func setup(settings: Store) -> void:
	store = settings
	var loaded := store.load_settings()
	if loaded.ok:
		prefs = loaded.value
	else:
		load_error = loaded.error
		prefs = Store.defaults()
		prefs.muteAll = true
	Bindings.apply(prefs)
	_style()


func _box(color: Color, border := Color.TRANSPARENT) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = border
	box.set_border_width_all(3)
	box.set_corner_radius_all(5)
	box.content_margin_left = 16
	box.content_margin_right = 16
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	return box


func _style() -> void:
	var contrast: bool = prefs.highContrast
	var panel := _box(Color.BLACK if contrast else INK)
	panel.border_color = GOLD
	panel.border_width_left = 6
	panel.set_content_margin_all(22)
	add_theme_stylebox_override("panel", panel)
	theme = Theme.new()
	theme.set_stylebox("normal", "Button", _box(Color.BLACK if contrast else Color("23323d"),
		Color.WHITE if contrast else Color.TRANSPARENT))
	theme.set_stylebox("hover", "Button", _box(Color("374b5b")))
	theme.set_stylebox("pressed", "Button", _box(Color("64451b")))
	for kind in ["Button", "HSlider", "Tree"]:
		theme.set_stylebox("focus", kind, _box(Color.TRANSPARENT, GOLD))
	theme.set_color("font_color", "Button", Color.WHITE)
	_layout()


func _layout() -> void:
	if prefs.is_empty():
		return
	var view := get_viewport_rect().size
	var tall := view.y > view.x
	var scale_factor: float = prefs.textScale * (1.3 if tall else 1.)
	var font_size := mini(36, roundi(21 * scale_factor))
	theme.default_font_size = font_size
	title.add_theme_font_size_override("font_size", mini(54, roundi(40 * scale_factor)))
	for label in [caption, hints, notice]:
		label.add_theme_font_size_override("font_size", roundi(17 * scale_factor))
	for row in rows.get_children() + [back]:
		if row is Button or row is Slider:
			row.custom_minimum_size.y = maxf(72. if tall else 52., font_size + 24.)
	var width := minf(view.x - 48., maxf(490., 445. * scale_factor))
	var height := minf(view.y - 48., stack.get_combined_minimum_size().y + rows.get_combined_minimum_size().y + 46.)
	size = Vector2(width, height)
	position = Vector2((view.x - size.x) * .5 if tall else 32., (view.y - size.y) * .5)


func _button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.text = text
	button.pressed.connect(callback)
	rows.add_child(button)
	return button


func _label(text: String) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text = text
	rows.add_child(label)
	return label


func home(heading: String, details: String) -> void:
	headline = heading
	summary = details
	show()
	open("")


func open(next: String, focus := "") -> void:
	page = next
	records_button.visible = page in ["", "Settings"]
	for row in rows.get_children():
		if row != records_button:
			row.hide()
			row.queue_free()
	bindings.clear()
	notice.text = "Settings unavailable. Using muted defaults. " + load_error if load_error else ""
	notice.visible = not notice.text.is_empty()
	caption.text = "COASTAL METROPOLIS   /   CITY RUN" if page == "" else "LANE WEAVER   /   CITY RUN"
	title.text = headline if page == "" else page.to_upper()
	back.visible = page != ""
	hints.visible = page == "" or page == "Controls"
	var target: Control
	match page:
		"":
			primary = _button("", ride_requested.emit)
			retry = _button("", retry_requested.emit) if headline == "PAUSED" else null
			options = _button("Settings", open.bind("Settings"))
			rows.move_child(records_button, -1)
			_label(summary)
			target = options if focus == "Settings" else primary
		"Settings":
			if load_error:
				_button("Replace settings…", open.bind("Replace"))
			else:
				for section in ["Display", "Sound", "Controls"]:
					var button := _button(section, open.bind(section))
					if section == focus:
						target = button
			rows.move_child(records_button, -1)
		"Display":
			_toggle("Reduced motion", "reducedMotion")
			_toggle("Camera shake", "cameraShake")
			_toggle("Limit flashes", "limitFlashes")
			_toggle("High contrast", "highContrast")
			_level("Text size", "textScale", .8, 1.6)
			_label("Reduced motion stops shake.")
		"Sound":
			_toggle("Mute all", "muteAll")
			_level("Music", "musicVolume")
			_level("Effects", "sfxVolume")
		"Controls":
			for action in Bindings.LABELS:
				bindings[action] = _button("", _bind.bind(action))
			_button("Restore controls", _reset_bindings)
			target = bindings.get(focus)
		"Bind":
			title.text = Bindings.LABELS[capture].to_upper()
			_label("Press a key or gamepad button. Arrows, stick and triggers stay fixed.")
			target = back
		"Replace":
			title.text = "RESET SETTINGS?"
			_label("Replace unreadable settings with defaults, including sound and controls? Run history stays intact.")
			_button("Replace with defaults", _replace)
			target = back
	refresh_prompts()
	_layout()
	scroll.scroll_vertical = 0
	# Explicit neighbors keep long lists navigable beyond the scroll edge.
	var items: Array[Control] = []
	for row in rows.get_children() + [back]:
		if row.visible and (row is Button or row is Slider):
			items.append(row)
	for i in range(items.size()):
		items[i].focus_neighbor_top = items[i].get_path_to(items[i - 1])
		items[i].focus_neighbor_bottom = items[i].get_path_to(items[(i + 1) % items.size()])
	if not target:
		target = items[0]
	target.grab_focus()


func go_back() -> void:
	if page != "":
		open(PARENT[page], capture if page == "Bind" else page)


func _save(candidate: Dictionary) -> bool:
	var result := store.save_settings(candidate)
	if not result.ok:
		notice.text = result.error
		notice.show()
		_layout()
		return false
	load_error = ""
	notice.hide()
	var restyle: bool = prefs.highContrast != candidate.highContrast
	prefs = candidate
	if restyle:
		_style()
	preferences_changed.emit()
	return true


func _replace() -> void:
	if _save(Store.defaults()):
		open("Settings")


func _toggle(text: String, field: String) -> void:
	var button := _button(text, _flip.bind(text, field))
	button.name = field
	button.text = text + ("     ON" if prefs[field] else "     OFF")


func _flip(text: String, field: String) -> void:
	if _save(prefs.merged({field: not prefs[field]}, true)):
		rows.get_node(field).text = text + ("     ON" if prefs[field] else "     OFF")


func _level(text: String, field: String, low := 0., high := 1.) -> void:
	var pattern := text + "     %d%%"
	var label := _label(pattern % roundi(prefs[field] * 100))
	var slider := HSlider.new()
	slider.name = field
	slider.min_value = low
	slider.max_value = high
	slider.step = .05
	slider.value = prefs[field]
	slider.scrollable = false
	rows.add_child(slider)
	slider.focus_entered.connect(func() -> void: label.modulate = GOLD)
	slider.focus_exited.connect(func() -> void: label.modulate = Color.WHITE)
	slider.value_changed.connect(func(value: float) -> void:
		if _save(prefs.merged({field: value}, true)):
			label.text = pattern % roundi(value * 100)
			if field == "textScale":
				_layout()
		else:
			slider.set_value_no_signal(prefs[field]))


func _bind(action: String) -> void:
	capture = action
	open("Bind")


func _reset_bindings() -> void:
	if _save(prefs.merged(Bindings.defaults(), true)):
		Bindings.apply(prefs)
		open("Controls")


func listen(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		go_back()
		return
	var candidate := prefs.duplicate()
	if event is InputEventKey:
		candidate[capture + "Key"] = event.physical_keycode
	elif event is InputEventJoypadButton:
		candidate[capture + "Pad"] = event.button_index
	else:
		return
	if _save(candidate):
		Bindings.apply(prefs)
		go_back()


func hint(action: String) -> String:
	if device == "Touch":
		return ""
	var pad := device == "Gamepad"
	return Bindings.name_for(int(prefs[action + ("Pad" if pad else "Key")]), pad)


func _shortcut(text: String, key: String) -> String:
	return text if key.is_empty() else text + "     [ " + key + " ]"


func refresh_prompts() -> void:
	var pad := device == "Gamepad"
	var touch := device == "Touch"
	records_button.text = _shortcut("Run history", hint("history"))
	back.text = _shortcut("Cancel" if page in ["Bind", "Replace"] else "Back", "" if touch else ("B" if pad else "Esc"))
	if page == "":
		var action := "Ride" if headline == "LANE WEAVER" else ("Resume" if retry else "Retry")
		var accept := "A" if pad else "Enter"
		if headline == "RUN OVER":
			accept += " / " + hint("retry")
		primary.text = _shortcut(action, "" if touch else accept)
		if retry:
			retry.text = _shortcut("Retry", hint("retry"))
		if touch:
			hints.text = "Slide left or right to steer. Slide up for gas, farther for a wheelie, down to brake. Tap the bar to boost."
		else:
			var steer := "Left stick" if pad else "Arrows"
			hints.text = "%s or %s / %s steer\n%s gas    %s brake    %s wheelie\n%s boost    %s pause" % [
				steer, hint("left"), hint("right"), "RT / " + hint("throttle") if pad else hint("throttle"),
				"LT / " + hint("brake") if pad else hint("brake"), hint("wheelie"), hint("boost"), hint("pause")]
	elif page == "Controls":
		hints.text = "Choose an action to change its key or button. Stick steers, RT accelerates, LT brakes."
		for action in bindings:
			bindings[action].text = "%s     %s  /  %s" % [Bindings.LABELS[action],
				Bindings.name_for(prefs[action + "Key"], false), Bindings.name_for(prefs[action + "Pad"], true)]
	_layout()
