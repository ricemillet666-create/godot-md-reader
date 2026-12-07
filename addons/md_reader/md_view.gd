## Rendered Markdown page shown in place of the text editor inside a script tab.
## Created by [MarkdownReaderPlugin] when the active script tab is a Markdown file.
## Written by an AI assistant (Doubao) under human direction.
@tool
class_name MarkdownView
extends PanelContainer

## Emitted after a link opened another Markdown file in this same view.
signal navigated(path: String)

## Converter used to turn Markdown into BBCode.
const RENDERER = preload("res://addons/md_reader/md_renderer.gd")

## Path of the document currently rendered.
var document_path: String = ""

## Body that renders the converted document.
var _body: RichTextLabel


## Builds the margin and the rich text body.
func _init() -> void:
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_bottom", 16)
	add_child(margin)

	_body = RichTextLabel.new()
	_body.bbcode_enabled = true
	_body.scroll_active = true
	_body.selection_enabled = true
	_body.fit_content = false
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_font_size_override("normal_font_size", 15)
	_body.add_theme_font_size_override("bold_font_size", 15)
	_body.add_theme_font_size_override("italics_font_size", 15)
	_body.add_theme_font_size_override("bold_italics_font_size", 15)
	_body.add_theme_font_size_override("mono_font_size", 14)
	_body.add_theme_constant_override("line_separation", 3)
	_body.add_theme_constant_override("table_h_separation", 0)
	_body.add_theme_constant_override("table_v_separation", 0)
	_body.add_theme_color_override("table_border", Color(RENDERER.COLOR_TABLE_CELL))
	_body.meta_clicked.connect(_on_meta_clicked)
	margin.add_child(_body)


## Applies the editor code font so [code] spans stay monospaced.
func _ready() -> void:
	var theme := EditorInterface.get_editor_theme()
	if theme == null:
		return
	for type_name in ["EditorFonts", "CodeEdit", "TextEdit"]:
		for font_name in ["source", "font", "mono"]:
			if theme.has_font(font_name, type_name):
				_body.add_theme_font_override("mono_font", theme.get_font(font_name, type_name))
				return


## Renders [param text]; [param path] is the source file, used to resolve relative links.
func render(path: String, text: String) -> void:
	document_path = path
	var base_dir := path.get_base_dir() if not path.is_empty() else "res://"
	_body.text = RENDERER.to_bbcode(text, base_dir)
	_body.call_deferred("scroll_to_line", 0)


## Opens [param path] in this view instead of a new tab.
func open_document(path: String) -> void:
	if not FileAccess.file_exists(path):
		push_error("md_reader: file not found: %s" % path)
		return
	render(path, FileAccess.get_file_as_string(path))
	navigated.emit(path)


## Dispatches a clicked link to the matching editor action.
func _on_meta_clicked(meta: Variant) -> void:
	var parts := str(meta).split("|")
	if parts.is_empty():
		return
	match parts[0]:
		"md":
			if parts.size() > 1:
				_open_markdown(parts[1])
		"gd":
			if parts.size() > 1:
				var line := parts[2].to_int() if parts.size() > 2 else 0
				_open_script(parts[1], line)
		"file":
			if parts.size() > 1:
				_open_file(parts[1])
		"url":
			if parts.size() > 1 and parts[1].begins_with("http"):
				OS.shell_open(parts[1])


## Opens [param path] the way double-clicking it in the filesystem dock would,
## so shaders, resources and text files all land in their own editor.
func _open_file(path: String) -> void:
	if not FileAccess.file_exists(path):
		push_error("md_reader: file not found: %s" % path)
		return
	match path.get_extension().to_lower():
		"tscn", "scn", "escn":
			EditorInterface.open_scene_from_path(path)
		_:
			if await _open_as_tab(path):
				return
			OS.shell_open(ProjectSettings.globalize_path(path))


## Opens [param path] as its own document tab, falling back to this page.
func _open_markdown(path: String) -> void:
	if not FileAccess.file_exists(path):
		push_error("md_reader: file not found: %s" % path)
		return
	if await _open_as_tab(path):
		return
	open_document(path)


## Asks the filesystem dock to activate [param path], which makes the editor open
## its own text tab for it. Returns whether the activation was triggered.
func _open_as_tab(path: String) -> bool:
	var dock := EditorInterface.get_file_system_dock()
	if dock == null:
		return false
	var trees := _find_trees(dock)
	dock.navigate_to_path(path)
	for attempt in 20:
		await get_tree().create_timer(0.05).timeout
		for tree in trees:
			if not is_instance_valid(tree):
				continue
			var item = tree.get_selected()
			if item != null and str(item.get_metadata(0)) == path:
				tree.emit_signal("item_activated")
				return true
	return false


## Collects every [Tree] under [param node].
func _find_trees(node: Node) -> Array:
	var result := []
	if node is Tree:
		result.append(node)
	for child in node.get_children():
		result.append_array(_find_trees(child))
	return result


## Opens [param path] in the script editor at [param line], one-based.
func _open_script(path: String, line: int) -> void:
	var script := load(path) as Script
	if script == null:
		push_error("md_reader: not a script: %s" % path)
		return
	EditorInterface.edit_script(script, line if line > 0 else -1)
