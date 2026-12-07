# Godot Markdown Reader

Read Markdown documents inside Godot's script editor, the way VS Code does it — double-click a `.md` file and it shows up as a rendered page in its own script tab, with working links to the rest of your project.

A Godot 4 editor plugin. Developed and tested on **Godot 4.7.2**.

> **AI-generated code.** Every line in this plugin was written by an AI assistant (Doubao) under human direction, then tested by running the editor headlessly and in the GUI. Read the code before you trust it with anything important. No warranty of any kind — see [LICENSE](LICENSE).

## What it does

- **Markdown in the script tab.** No extra dock, no separate main screen. The `.md` tab Godot opens stays exactly where it is; only its text editor is swapped for a rendered page. Tab bar, document list and `Ctrl+W` keep working as usual.
- **Real rendering.** Headings, paragraphs, nested lists, block quotes, fenced code blocks, horizontal rules, images, and pipe tables with cell borders.
- **Links become editor actions:**

  | Link target | Result |
  | --- | --- |
  | `*.md` | opens in a **new** script tab, leaving the current document untouched |
  | `*.gd` | script editor, jumping to `#L12` / `:12` when present |
  | `*.tscn` `*.scn` `*.escn` | the scene opens in the editor |
  | `*.gdshader` | the shader editor |
  | `*.tres` `*.res` `*.json` `*.csv` … | same as double-clicking the file in the File System dock |
  | `http(s)://` | system browser |

- **Relative links resolve from the document.** `../scripts/world/orbital_data.gd` works no matter where the file sits in the project.

## Install

1. Copy the `addons/md_reader` folder into your project's `addons/` directory.
2. Open **Project → Project Settings → Plugins** and enable **Markdown Reader**.
3. Double-click any `.md` file in the File System dock.

## Notes and limits

- The plugin finds the script editor's tab container and document list by walking the editor UI, and maps document-list entries to tabs through their metadata. That is Godot 4.x internals, not public API: a future major version may break it.
- File paths are resolved from the document name, so two different files with the same name can be confused. Links inside documents are unaffected (they carry a full path).
- A small diagnostic log is written to `user://md_reader.log` (cleared on every editor start, capped at ~400 KB). Delete the `_log()` calls if you do not want it.
- Links are highlighted and clickable; plain text is rendered at 15 px with the editor's monospace font for code spans.

## 中文说明

在 Godot 脚本编辑器里直接阅读 Markdown：双击 `.md`，它就在原来的脚本标签页里变成渲染后的文档；文档里的链接会跳转到对应脚本（带行号）、场景（在编辑器里打开）、着色器（着色器编辑器）或其它资源，点 `.md` 链接会在**新标签页**打开，不覆盖当前页。

安装：把 `addons/md_reader` 拷到项目的 `addons/` 下，在「项目设置 → 插件」里启用 Markdown Reader。

> **本插件由 AI 生成。** 全部代码由 AI 助手（豆包）按人的指令编写，并经过无头编辑器与图形界面的实际验证。使用前请自行阅读代码；不提供任何担保。

## License

Released into the public domain under [The Unlicense](LICENSE): use it, modify it, sell it, no conditions, no attribution required.
