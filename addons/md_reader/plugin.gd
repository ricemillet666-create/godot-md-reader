## Renders Markdown files inside the script editor tab that opened them.
## Godot opens [code].md[/code] files as plain text tabs; this plugin hides the
## text editor of those tabs and puts a rendered page in the same spot, and turns
## links into editor jumps (scripts, scenes, shaders, other documents).
##
## Written by an AI assistant (Doubao) under human direction.
@tool
extends EditorPlugin

## Rendered page script.
const VIEW = preload("res://addons/md_reader/md_view.gd")

## How often the active tab is inspected, in seconds.
const POLL_INTERVAL := 0.2

## Diagnostic log, written next to the project settings.
const LOG_PATH := "user://md_reader.log"

## Log size limit, in bytes.
const LOG_LIMIT := 400000

## Timer that watches the active tab.
var _timer: Timer
## Tab container of the script editor, resolved on first use.
var _tabs: TabContainer
## Document list of the script editor, resolved on first use.
var _doc_list: ItemList
## Per-page state: page instance id -> {view, base, host, title, path, sized}.
var _pages: Dictionary = {}
## Resolved file paths keyed by document name.
var _title_paths: Dictionary = {}
## Name of the last inspected tab.
var _last_title: String = ""
## Project wide index of file names, built on demand.
var _name_index: Dictionary = {}
## Whether the on-disk index has been built.
var _indexed: bool = false
## Keys already written to the log, to avoid repeating the same message.
var _announced: Dictionary = {}


## Starts the watcher and resets the diagnostic log.
func _enter_tree() -> void:
	_reset_log()
	_log("plugin entered")
	_timer = Timer.new()
	_timer.wait_time = POLL_INTERVAL
	_timer.autostart = true
	_timer.timeout.connect(_refresh)
	add_child(_timer)
	EditorInterface.get_resource_filesystem().filesystem_changed.connect(_on_filesystem_changed)
	_refresh.call_deferred()


## Restores the text editors and frees every rendered page.
func _exit_tree() -> void:
	_log("plugin left")
	if _timer:
		_timer.stop()
	for id in _pages:
		var state: Dictionary = _pages[id]
		if is_instance_valid(state["view"]):
			state["view"].queue_free()
		if is_instance_valid(state["base"]):
			state["base"].visible = true
	_pages.clear()


## Shows the rendered page for the tab that is currently active.
func _refresh() -> void:
	for key in _pages.keys():
		if not is_instance_valid(_pages[key]["view"]):
			_pages.erase(key)

	var tabs := _tab_container()
	if tabs == null:
		_log_once("tabs", "script editor tab container not found")
		return

	var index := tabs.current_tab
	if index < 0 or index >= tabs.get_tab_count():
		return
	var page := tabs.get_tab_control(index)
	if page == null:
		return

	var title := _document_name(index)
	if title.is_empty():
		return
	if title != _last_title:
		_last_title = title
		_log("tab %d '%s' page=%s" % [index, title, page.get_class()])

	if not _is_markdown(title):
		return
	_show(page, title)


## Adds the rendered page over the text editor of [param page] and renders [param title].
func _show(page: Node, title: String) -> void:
	var id := page.get_instance_id()
	var state: Dictionary = _pages.get(id, {})

	if not state.is_empty() and state["title"] == title and is_instance_valid(state["view"]):
		if not state["sized"] and state["view"].size.y > 0.0:
			state["sized"] = true
			_log("view size %s in %s" % [str(state["view"].size), state["host"].get_class()])
		return

	if not state.is_empty():
		if is_instance_valid(state["view"]):
			state["view"].queue_free()
		_pages.erase(id)

	var base := _find_code_editor(page)
	if base == null:
		_log_once(id, "no CodeEdit in page %s for '%s'" % [page.get_class(), title])
		return
	var host := base.get_parent()
	if host == null:
		return

	var view = VIEW.new()
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	host.add_child(view)
	if host is Container:
		host.move_child(view, base.get_index())
	else:
		view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.navigated.connect(_on_navigated.bind(id))
	base.visible = false
	_log("attach '%s' page=%s base=%s host=%s host_children=%d" % [
		title, page.get_class(), base.get_class(), host.get_class(), host.get_child_count()])

	state = {"view": view, "base": base, "host": host, "title": title, "path": "", "sized": false}
	_pages[id] = state

	state["path"] = _path_for(title)
	var path: String = state["path"]
	var text := FileAccess.get_file_as_string(path) if not path.is_empty() else base.text
	_log("render '%s' path='%s' chars=%d" % [title, path, text.length()])
	view.render(path, text)


## Remembers where a link navigated to, so refreshes keep showing the same file.
func _on_navigated(path: String, id: int) -> void:
	if _pages.has(id):
		_pages[id]["path"] = path


## Re-reads open documents after the filesystem changed.
func _on_filesystem_changed() -> void:
	_name_index.clear()
	_indexed = false
	for id in _pages.keys():
		var state: Dictionary = _pages[id]
		if not is_instance_valid(state["view"]) or not is_instance_valid(state["base"]):
			_pages.erase(id)
			continue
		var path: String = state["path"]
		if path.is_empty() or state["view"].document_path != path:
			continue
		state["view"].render(path, FileAccess.get_file_as_string(path))


## Name shown by the document list for the tab at [param index].
func _document_name(index: int) -> String:
	var list := _document_list()
	if list == null:
		return ""
	for i in list.item_count:
		var meta = list.get_item_metadata(i)
		if typeof(meta) == TYPE_INT and int(meta) == index:
			return list.get_item_text(i).strip_edges().trim_suffix("(*)").strip_edges()
	return ""


## Tab container of the script editor, cached between calls.
func _tab_container() -> TabContainer:
	if _tabs != null and is_instance_valid(_tabs):
		return _tabs
	_tabs = _find_tab_container(EditorInterface.get_script_editor())
	return _tabs


## Document list of the script editor, cached between calls.
func _document_list() -> ItemList:
	if _doc_list != null and is_instance_valid(_doc_list):
		return _doc_list
	_doc_list = _find_item_list(EditorInterface.get_script_editor())
	return _doc_list


## Depth-first search for the first [TabContainer] under [param node].
func _find_tab_container(node: Node) -> TabContainer:
	if node == null:
		return null
	for child in node.get_children():
		if child is TabContainer:
			return child
		var found := _find_tab_container(child)
		if found:
			return found
	return null


## Depth-first search for the first [ItemList] under [param node].
func _find_item_list(node: Node) -> ItemList:
	if node == null:
		return null
	for child in node.get_children():
		if child is ItemList:
			return child
		var found := _find_item_list(child)
		if found:
			return found
	return null


## Depth-first search for the text editor inside a script editor page.
func _find_code_editor(node: Node) -> CodeEdit:
	if node is CodeEdit:
		return node
	for child in node.get_children():
		var found := _find_code_editor(child)
		if found:
			return found
	return null


## Whether [param name] points at a Markdown document.
func _is_markdown(name: String) -> bool:
	var extension := name.get_extension().to_lower()
	return extension == "md" or extension == "markdown"


## Resolves the project path of the file named [param name].
func _path_for(name: String) -> String:
	var file_name := name.get_file()
	if _title_paths.has(file_name):
		var cached: String = _title_paths[file_name]
		if cached.is_empty() or FileAccess.file_exists(cached):
			return cached
		_title_paths.erase(file_name)

	for path in EditorInterface.get_selected_paths():
		if path.get_file() == file_name:
			_title_paths[file_name] = path
			return path

	var nearby := EditorInterface.get_current_path().path_join(file_name)
	if FileAccess.file_exists(nearby):
		_title_paths[file_name] = nearby
		return nearby

	var found := _find_in_filesystem(EditorInterface.get_resource_filesystem().get_filesystem(), file_name)
	if found.is_empty():
		found = _find_on_disk(file_name)
	_title_paths[file_name] = found
	return found


## Recursively looks for a file named [param file_name] in the editor filesystem tree.
func _find_in_filesystem(directory: EditorFileSystemDirectory, file_name: String) -> String:
	if directory == null:
		return ""
	var index := directory.find_file_index(file_name)
	if index != -1:
		return directory.get_file_path(index)
	for i in directory.get_subdir_count():
		var found := _find_in_filesystem(directory.get_subdir(i), file_name)
		if not found.is_empty():
			return found
	return ""


## Looks for [param file_name] in the on-disk index, building it on first use.
func _find_on_disk(file_name: String) -> String:
	if not _indexed:
		_indexed = true
		_index_project()
	return _name_index.get(file_name, "")


## Indexes every file of the project by name, skipping hidden folders.
func _index_project() -> void:
	var pending := PackedStringArray(["res://"])
	while not pending.is_empty():
		var directory := pending[pending.size() - 1]
		pending.remove_at(pending.size() - 1)
		var access := DirAccess.open(directory)
		if access == null:
			continue
		for sub in access.get_directories():
			if sub.begins_with("."):
				continue
			pending.append(directory.path_join(sub))
		for file in access.get_files():
			if not _name_index.has(file):
				_name_index[file] = directory.path_join(file)


## Clears the diagnostic log.
func _reset_log() -> void:
	var file := FileAccess.open(LOG_PATH, FileAccess.WRITE)
	if file:
		file.store_line("# md_reader %s" % Time.get_datetime_string_from_system())


## Appends one line to the diagnostic log.
func _log(message: String) -> void:
	var file := FileAccess.open(LOG_PATH, FileAccess.READ_WRITE)
	if file == null:
		file = FileAccess.open(LOG_PATH, FileAccess.WRITE)
	if file == null or file.get_length() > LOG_LIMIT:
		return
	file.seek_end()
	file.store_line(message)


## Appends one line, once per key.
func _log_once(key: Variant, message: String) -> void:
	if _announced.has(key):
		return
	_announced[key] = true
	_log(message)
