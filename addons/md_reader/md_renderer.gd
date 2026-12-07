## Static Markdown to BBCode converter used by [MarkdownView].
## Handles headings, paragraphs, lists, quotes, fenced code, tables, rules,
## images, inline emphasis, code spans and links.
## Written by an AI assistant (Doubao) under human direction.
@tool
class_name MarkdownRenderer

## Header font sizes for levels one through six.
const HEADER_SIZES: Array[int] = [30, 25, 21, 18, 16, 15]
## Colour of horizontal rules.
const COLOR_RULE := "#3c3c3c"
## Colour of quoted text.
const COLOR_QUOTE := "#9aa0a6"
## Colour of links and their underline.
const COLOR_LINK := "#5fa8ff"
## Colour of list markers.
const COLOR_MARKER := "#c8c8c8"
## Background of fenced code blocks.
const CODE_BG := "#232323"
## Colour of table cell borders.
const COLOR_TABLE_CELL := "#454b55"
## Inner padding of a table cell: left, top, right, bottom.
const TABLE_CELL_PADDING := "9,5,9,5"
## Width applied to inline images, in pixels.
const IMAGE_WIDTH := 640

## Compiled list matcher, reused between calls.
static var _list_regex: RegEx
## Compiled table separator matcher, reused between calls.
static var _table_separator_regex: RegEx


## Returns the compiled list matcher.
static func _list_matcher() -> RegEx:
	if _list_regex == null:
		_list_regex = RegEx.create_from_string("^(\\s*)([-*+]|\\d+[.)])\\s+(.*)$")
	return _list_regex


## Returns the compiled table separator matcher.
static func _table_matcher() -> RegEx:
	if _table_separator_regex == null:
		_table_separator_regex = RegEx.create_from_string("^\\|?[-:|\\s]+\\|?$")
	return _table_separator_regex


## Converts a whole Markdown document to BBCode.
## [param base_dir] is the directory of the source file, used to resolve relative links.
static func to_bbcode(source: String, base_dir: String) -> String:
	var text := source.replace("\r\n", "\n").replace("\r", "\n")
	if text.begins_with("\ufeff"):
		text = text.substr(1)
	var lines := text.split("\n")
	var blocks := PackedStringArray()
	var i := 0
	while i < lines.size():
		var line := lines[i]
		var s := line.strip_edges()

		if _is_fence(s):
			var fence := s.substr(0, 3)
			var body := PackedStringArray()
			i += 1
			while i < lines.size() and not lines[i].strip_edges().begins_with(fence):
				body.append(lines[i])
				i += 1
			i += 1
			blocks.append(_code_block(body))
			continue

		if s.is_empty():
			i += 1
			continue

		if _is_rule(s):
			blocks.append("[color=%s]%s[/color]" % [COLOR_RULE, "─".repeat(72)])
			i += 1
			continue

		var level := _heading_level(s)
		if level > 0:
			blocks.append(_heading(level, s.substr(level).strip_edges(), base_dir))
			i += 1
			continue

		if s.begins_with("|") and i + 1 < lines.size() and _is_table_separator(lines[i + 1].strip_edges()):
			var rows := PackedStringArray()
			while i < lines.size() and lines[i].strip_edges().begins_with("|"):
				rows.append(lines[i].strip_edges())
				i += 1
			blocks.append(_table(rows, base_dir))
			continue

		if s.begins_with(">"):
			var quote := PackedStringArray()
			while i < lines.size() and lines[i].strip_edges().begins_with(">"):
				quote.append(lines[i].strip_edges().substr(1).strip_edges())
				i += 1
			blocks.append(_quote(quote, base_dir))
			continue

		if _list_prefix(s) != null:
			var items := PackedStringArray()
			while i < lines.size():
				var current := lines[i]
				var stripped := current.strip_edges()
				if stripped.is_empty():
					break
				if _list_prefix(stripped) == null and current == stripped:
					break
				items.append(current)
				i += 1
			blocks.append(_list(items, base_dir))
			continue

		var paragraph := PackedStringArray()
		while i < lines.size():
			var stripped := lines[i].strip_edges()
			if stripped.is_empty() or _is_fence(stripped) or _is_rule(stripped) \
					or _heading_level(stripped) > 0 or stripped.begins_with(">") \
					or _list_prefix(stripped) != null:
				break
			paragraph.append(lines[i])
			i += 1
		blocks.append(inline("\n".join(paragraph), base_dir))

	return "\n\n".join(blocks)


## Converts one line of inline Markdown to BBCode.
static func inline(text: String, base_dir: String) -> String:
	var out := ""
	var i := 0
	var length := text.length()
	while i < length:
		var c := text[i]

		if c == "\\" and i + 1 < length:
			out += _escape(text.substr(i + 1, 1))
			i += 2
			continue

		if c == "`":
			var end := text.find("`", i + 1)
			if end != -1:
				out += "[code]%s[/code]" % _escape(text.substr(i + 1, end - i - 1))
				i = end + 1
				continue

		if c == "!" and i + 1 < length and text[i + 1] == "[":
			var close := text.find("]", i + 2)
			if close != -1 and close + 1 < length and text[close + 1] == "(":
				var paren := text.find(")", close + 2)
				if paren != -1:
					out += _image(
						text.substr(i + 2, close - i - 2),
						text.substr(close + 2, paren - close - 2),
						base_dir)
					i = paren + 1
					continue

		if c == "[":
			var close := text.find("]", i + 1)
			if close != -1 and close + 1 < length and text[close + 1] == "(":
				var paren := text.find(")", close + 2)
				if paren != -1:
					out += _link(
						text.substr(i + 1, close - i - 1),
						text.substr(close + 2, paren - close - 2),
						base_dir)
					i = paren + 1
					continue
			out += "[lb]"
			i += 1
			continue

		if text.substr(i, 2) == "**":
			var end := text.find("**", i + 2)
			if end != -1:
				out += "[b]%s[/b]" % inline(text.substr(i + 2, end - i - 2), base_dir)
				i = end + 2
				continue

		if text.substr(i, 2) == "__":
			var end := text.find("__", i + 2)
			if end != -1:
				out += "[b]%s[/b]" % inline(text.substr(i + 2, end - i - 2), base_dir)
				i = end + 2
				continue

		if text.substr(i, 2) == "~~":
			var end := text.find("~~", i + 2)
			if end != -1:
				out += "[s]%s[/s]" % inline(text.substr(i + 2, end - i - 2), base_dir)
				i = end + 2
				continue

		if c == "*":
			var end := text.find("*", i + 1)
			if end > i + 1:
				out += "[i]%s[/i]" % inline(text.substr(i + 1, end - i - 1), base_dir)
				i = end + 1
				continue

		if text.substr(i, 4) == "http":
			var end := i
			while end < length and not _is_url_terminator(text[end]):
				end += 1
			var url := text.substr(i, end - i)
			if url.begins_with("http://") or url.begins_with("https://"):
				out += _external_link(url)
				i = end
				continue

		out += _escape(c)
		i += 1

	return out


## Whether [param c] ends a bare URL.
static func _is_url_terminator(c: String) -> bool:
	return c in " \t\n)]}\"<>，。；、"


## Escapes BBCode openers so literal text never starts a tag.
static func _escape(text: String) -> String:
	return text.replace("[", "[lb]")


## Renders a fenced code block.
static func _code_block(lines: PackedStringArray) -> String:
	return "[bgcolor=%s][code]%s[/code][/bgcolor]" % [CODE_BG, _escape("\n".join(lines))]


## Renders a heading line.
static func _heading(level: int, title: String, base_dir: String) -> String:
	var size: int = HEADER_SIZES[clampi(level - 1, 0, HEADER_SIZES.size() - 1)]
	return "[font_size=%d][b]%s[/b][/font_size]" % [size, inline(title, base_dir)]


## Renders a block quote.
static func _quote(lines: PackedStringArray, base_dir: String) -> String:
	var out := PackedStringArray()
	for line in lines:
		out.append("[color=%s]▏%s[/color]" % [COLOR_QUOTE, inline(line, base_dir)])
	return "\n".join(out)


## Renders a list, keeping nesting from the original indentation.
static func _list(lines: PackedStringArray, base_dir: String) -> String:
	var out := PackedStringArray()
	for raw in lines:
		var stripped := raw.strip_edges()
		var info = _list_prefix(stripped)
		if info == null:
			out.append("    " + inline(stripped, base_dir))
			continue
		var pad := "    ".repeat(_indent_level(raw))
		var marker := "•"
		if info["ordered"]:
			marker = "%d." % info["number"]
		out.append("%s[color=%s]%s[/color] %s" % [pad, COLOR_MARKER, marker, inline(info["content"], base_dir)])
	return "\n".join(out)


## Renders a pipe table through the RichTextLabel table tags.
static func _table(rows: PackedStringArray, base_dir: String) -> String:
	var body: Array = []
	var columns := 1
	for index in rows.size():
		if index == 1:
			continue
		var cells := _split_row(rows[index])
		columns = maxi(columns, cells.size())
		body.append(cells)
	var out := "[table=%d]" % columns
	for cells in body:
		for cell in cells:
			out += "[cell border=%s padding=%s]%s[/cell]" % [COLOR_TABLE_CELL, TABLE_CELL_PADDING, inline(cell, base_dir)]
		for _pad in range(cells.size(), columns):
			out += "[cell border=%s padding=%s][/cell]" % [COLOR_TABLE_CELL, TABLE_CELL_PADDING]
	out += "[/table]"
	return out


## Splits one table row into trimmed cell strings.
static func _split_row(row: String) -> PackedStringArray:
	var trimmed := row.strip_edges()
	if trimmed.begins_with("|"):
		trimmed = trimmed.substr(1)
	if trimmed.ends_with("|"):
		trimmed = trimmed.substr(0, trimmed.length() - 1)
	var cells := PackedStringArray()
	for cell in trimmed.split("|"):
		cells.append(cell.strip_edges())
	return cells


## Returns whether [param line] opens or closes a fenced code block.
static func _is_fence(line: String) -> bool:
	return line.begins_with("```") or line.begins_with("~~~")


## Returns whether [param line] is a horizontal rule.
static func _is_rule(line: String) -> bool:
	if line.length() < 3:
		return false
	return line.replace("-", "").is_empty() or line.replace("*", "").is_empty() or line.replace("_", "").is_empty()


## Returns the heading level of [param line], or zero when it is not a heading.
static func _heading_level(line: String) -> int:
	var level := 0
	while level < line.length() and line[level] == "#":
		level += 1
	if level < 1 or level > 6 or level >= line.length():
		return 0
	return level if line[level] == " " else 0


## Returns whether [param line] is the separator row of a pipe table.
static func _is_table_separator(line: String) -> bool:
	if not line.contains("-") or not line.contains("|"):
		return false
	return _table_matcher().search(line) != null


## Returns the indentation level of a list item line.
static func _indent_level(raw: String) -> int:
	var spaces := 0
	for index in raw.length():
		var c := raw[index]
		if c == " ":
			spaces += 1
		elif c == "\t":
			spaces += 4
		else:
			break
	return mini(int((spaces + 2) / 4), 5)


## Returns marker, content and order flag for a list item, or [code]null[/code].
static func _list_prefix(line: String) -> Variant:
	var result := _list_matcher().search(line)
	if result == null:
		return null
	var marker := result.get_string(2)
	return {
		"content": result.get_string(3),
		"ordered": marker.ends_with(".") or marker.ends_with(")"),
		"number": marker.rstrip(".)").to_int(),
	}


## Renders a link, resolving the target into an editor action.
static func _link(label: String, target: String, base_dir: String) -> String:
	var meta := _resolve(target, base_dir)
	return "[url=%s][color=%s][u]%s[/u][/color][/url]" % [meta, COLOR_LINK, inline(label, base_dir)]


## Renders a bare URL as a link.
static func _external_link(url: String) -> String:
	return "[url=url|%s][color=%s][u]%s[/u][/color][/url]" % [url, COLOR_LINK, url]


## Renders an image, falling back to its alt text when the file cannot be loaded.
static func _image(alt: String, target: String, base_dir: String) -> String:
	var path := _to_res_path(target, base_dir)
	if path.begins_with("res://") and ResourceLoader.exists(path):
		return "[img=%d]%s[/img]" % [IMAGE_WIDTH, path]
	return "[i]%s[/i]" % inline(alt, base_dir)


## Converts a Markdown link target into the meta string consumed by [MarkdownView].
## Supported forms: [code]res://[/code], absolute paths inside the project,
## paths relative to [param base_dir], and [code]path.gd:12[/code] / [code]path.gd#L12[/code].
static func _resolve(target: String, base_dir: String) -> String:
	var text := target.strip_edges()
	if text.begins_with("http://") or text.begins_with("https://") or text.begins_with("mailto:"):
		return "url|" + text

	var anchor := ""
	var hash_index := text.find("#")
	if hash_index != -1:
		anchor = text.substr(hash_index + 1)
		text = text.substr(0, hash_index)
	if text.is_empty():
		return "anchor|" + anchor

	var line := 0
	if anchor.begins_with("L") and anchor.substr(1).is_valid_int():
		line = anchor.substr(1).to_int()

	var colon := text.rfind(":")
	if colon > 1:
		var tail := text.substr(colon + 1)
		if tail.is_valid_int():
			line = tail.to_int()
			text = text.substr(0, colon)

	var path := _to_res_path(text, base_dir)
	if path.is_empty():
		return "url|" + target.strip_edges()

	var extension := path.get_extension().to_lower()
	if extension == "md" or extension == "markdown":
		return "md|" + path
	if extension == "gd":
		return "gd|%s|%d" % [path, line]
	if FileAccess.file_exists(path):
		return "file|" + path
	return "url|" + target.strip_edges()


## Resolves a path relative to the project, mapping absolute paths inside it to [code]res://[/code].
static func _to_res_path(target: String, base_dir: String) -> String:
	var path := target.strip_edges().replace("\\", "/")
	if path.begins_with("res://") or path.begins_with("user://"):
		return path.simplify_path()
	if path.length() > 2 and path[1] == ":":
		var root := ProjectSettings.globalize_path("res://").replace("\\", "/").trim_suffix("/")
		if path.to_lower().begins_with(root.to_lower() + "/"):
			return ("res://" + path.substr(root.length() + 1)).simplify_path()
		return path.simplify_path()
	if path.begins_with("/"):
		return path.simplify_path()
	if base_dir.is_empty():
		return ""
	return base_dir.path_join(path).simplify_path()
