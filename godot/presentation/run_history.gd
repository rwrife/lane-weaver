extends ColorRect

const RecordStore = preload("res://godot/core/record_store.gd")
const LAST_FOUR_DIGIT_YEAR_TIMESTAMP := 253402300799

signal back_requested

@onready var entries: Tree = %Entries
@onready var status: Label = %Status
@onready var back: Button = %Back


func _ready() -> void:
	var headings := ["Route", "Completed (UTC)", "Distance", "Clean chain", "Score"]
	for i in range(headings.size()):
		entries.set_column_title(i, headings[i])
	entries.set_column_expand_ratio(0, 3)
	entries.set_column_expand_ratio(1, 2)
	back.pressed.connect(func() -> void: back_requested.emit())


func open(store: RecordStore) -> void:
	entries.clear()
	var loaded := store.load_book()
	if not loaded.ok:
		status.text = "Records unavailable: " + loaded.error
		push_warning(status.text)
	else:
		var runs: Array = loaded.value.runs
		if runs.is_empty():
			status.text = "No completed runs yet."
		else:
			status.text = "%d of %d runs saved. Newest first." % [runs.size(), RecordStore.MAX_RUNS]
			var rows := entries.create_item()
			for i in range(runs.size() - 1, -1, -1):
				var run: Dictionary = runs[i]
				var row := entries.create_item(rows)
				row.set_text(0, run.route)
				row.set_tooltip_text(0, run.route)
				var timestamp := int(run.completedUnixSeconds)
				row.set_text(1, Time.get_datetime_string_from_unix_time(timestamp, true) \
					if timestamp <= LAST_FOUR_DIGIT_YEAR_TIMESTAMP else "Unknown")
				row.set_text(2, "%d m" % int(run.distanceMeters))
				row.set_text(3, str(int(run.cleanPassChain)))
				row.set_text(4, str(int(run.score)))
	show()
	back.grab_focus()


func set_readability(factor: float, contrast: bool, style: Theme) -> void:
	theme = style
	color = Color.BLACK if contrast else Color(.095, .12, .15)
	$Margin/Layout/Title.add_theme_font_size_override("font_size", roundi(36 * factor))
	for control in [entries, status, back]:
		control.add_theme_font_size_override("font_size", roundi(20 * factor))
	entries.add_theme_font_size_override("title_button_font_size", roundi(18 * factor))
	for i in range(entries.columns):
		entries.set_column_custom_minimum_width(i, roundi([230, 240, 120, 140, 100][i] * factor))
