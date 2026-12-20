extends Control
## About (from the main menu): the game and its version, the privacy policy
## (PRIVACY.md - the same text the store links to), and the licenses the
## game must show: Godot's, and those of the third-party parts built into
## the engine (see Licenses). One long page: the stick, the D-pad or the
## arrow keys scroll it, as do the mouse wheel and a finger.

const PRIVACY_PATH := "res://PRIVACY.md"
## How fast holding up or down scrolls (pixels a second).
const SCROLL_SPEED := 900.0
## The license texts' size: smaller than the rest, there's a lot of it.
const SMALL_FONT_SIZE := 14

@onready var _scroll: ScrollContainer = %Scroll
@onready var _sections: VBoxContainer = %Sections
@onready var _back_button: Button = %BackButton


func _ready() -> void:
	if Platform.is_mobile():  # (the keys and buttons hint - tapped here)
		(%ControlsHint as Control).hide()
	_back_button.pressed.connect(SceneRouter.goto_main_menu)
	_build()
	_back_button.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		SceneRouter.goto_main_menu()


func _process(delta: float) -> void:
	var axis := Input.get_axis("ui_up", "ui_down")
	if axis != 0.0:
		_scroll.scroll_vertical += roundi(axis * SCROLL_SPEED * delta)


func _build() -> void:
	var game := _section("Shapes Go Boom")
	_paragraph(game, tr("Version %s") % ProjectSettings.get_setting("application/config/version", ""))
	_paragraph(game, tr("All the art, sound effects, music and levels were made for this game."))
	_paragraph(game, tr("Made with Godot Engine (godotengine.org)."))

	_add_privacy(_section(tr("Privacy policy")))

	var engine := _section(tr("Godot Engine license"))
	_paragraph(engine, Licenses.engine_notice(), true)

	var parts := _section(tr("Third-party notices"))
	_paragraph(parts, tr("Godot Engine includes the following third-party parts, each under its own license (the full texts follow)."))
	var list := _text_box(parts)
	list.push_font_size(SMALL_FONT_SIZE)
	for part in Licenses.components():
		list.push_bold()
		list.add_text(part["name"])
		list.pop()
		list.push_color(get_theme_color("font_color", &"MutedLabel"))
		for line: String in part["copyright"]:
			list.add_text("\n© " + line)
		list.add_text("\n" + tr("License: %s") % part["license"] + "\n\n")
		list.pop()
	list.pop()

	var texts := Licenses.license_texts()
	var licenses := _section(tr("License texts"))
	for license_name: String in texts:
		var box := _text_box(licenses)
		box.push_bold()
		box.add_text(license_name)
		box.pop()
		box.push_font_size(SMALL_FONT_SIZE)
		box.push_color(get_theme_color("font_color", &"MutedLabel"))
		box.add_text("\n" + texts[license_name] + "\n")
		box.pop()
		box.pop()


## PRIVACY.md, its markdown shown plainly: the title left out (the section
## has it), "## " headings bold, "- " items bulleted.
func _add_privacy(section: VBoxContainer) -> void:
	var text := FileAccess.get_file_as_string(PRIVACY_PATH)
	if text == "":
		_paragraph(section, "github.com/KantarowskiMichal/shapes-go-boom/blob/master/PRIVACY.md")
		return
	var box := _text_box(section)
	var first := true
	for line in text.strip_edges().split("\n"):
		if line.begins_with("# "):
			continue
		if not first:
			box.add_text("\n")
		first = false
		if line.begins_with("## "):
			box.push_bold()
			box.add_text(line.substr(3))
			box.pop()
		elif line.begins_with("- "):
			box.add_text("  •  " + line.substr(2))
		else:
			box.add_text(line)


## A card with a title, to fill (returns its rows).
func _section(title: String) -> VBoxContainer:
	var card := PanelContainer.new()
	card.theme_type_variation = &"Card"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE  # (so a finger's drag scrolls)
	_sections.add_child(card)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 8)
	card.add_child(rows)
	var label := Label.new()
	label.theme_type_variation = &"SectionLabel"
	label.text = title.to_upper()
	rows.add_child(label)
	return rows


## Plain text, wrapped (small: in the smaller license-text size).
func _paragraph(section: VBoxContainer, text: String, small := false) -> void:
	var box := _text_box(section)
	if small:
		box.push_font_size(SMALL_FONT_SIZE)
	box.add_text(text)


## A wrapping text box as tall as its text, for add_text (no BBCode, so
## license texts show as they are).
func _text_box(section: VBoxContainer) -> RichTextLabel:
	var box := RichTextLabel.new()
	box.fit_content = true
	box.scroll_active = false
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_color_override("default_color", get_theme_color("font_color", &"Label"))
	section.add_child(box)
	return box
