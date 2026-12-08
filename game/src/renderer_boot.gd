extends Node
## Renderer choice and OpenGL fallback. The first autoload, so it runs before any other script loads pictures or
## shaders.
##
## Godot falls back to OpenGL by itself only when Vulkan cannot start at all. Some drivers start but then cannot
## make textures ("Parameter "tex" is null" for each texture, then the game closes). Two checks:
## - At start the game makes one small texture of the kind its pictures use (RGBA8 with mipmaps). When the renderer
##   cannot make it, the game chooses OpenGL and starts itself again at once, before it loads any picture.
## - For other renderer faults: until a start on the standard renderer has drawn its first frames (or quits
##   normally), it keeps a marker file, and the first error from the renderer (Godot's servers/rendering or a
##   graphics driver layer) is written into it. A marker found at the next start means that start closed early. With
##   a renderer error in it, the game chooses OpenGL and starts again. Without one (the game killed during loading,
##   a power cut) the renderer stays.
## --fake-renderer-fault (after --) makes the texture check fail, for tests.
##
## The choice is user://renderer.cfg (project.godot application/config/project_settings_override), which Godot reads
## before it starts the renderer. Settings > Graphics > Renderer (PortSettings.renderer) writes it too. A
## --rendering-method / --rendering-driver on the command line wins over it.
## --save-dir test runs keep both files in their own folder; Godot itself reads only user://renderer.cfg.

const FILE := "renderer.cfg"
const MARKER := "renderer_check.txt"
const OPENGL := "gl_compatibility"
## A start counts as working after this many frames and milliseconds.
const OK_FRAMES := 60
const OK_MSEC := 5000
## The plugin loader's marker (Extensions.LOADING_MARKER under Extensions.data_root()): when it is also there, a
## plugin closed the game while it loaded, not the renderer.
const PLUGIN_MARKER := "extensions/loading_plugin.txt"
## Source files of engine errors that count as renderer errors.
const RENDERER_SOURCES := ["servers/rendering/", "drivers/vulkan/", "drivers/d3d12/", "drivers/metal/"]
## The line the marker keeps a renderer error on.
const ERROR_TAG := "renderer error: "

var _marker := ""
var _watch: _ErrorWatch


## Writes the first renderer error of this start into the marker, while the marker is there.
class _ErrorWatch extends Logger:
	var path := ""
	var _done := false

	func _init(marker: String) -> void:
		path = marker

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if _done or path == "" or error_type != ERROR_TYPE_ERROR:
			return
		if not RENDERER_SOURCES.any(func(s: String): return s in file):
			return
		_done = true   # first, so an error of the file write below cannot come back here
		var f := FileAccess.open(path, FileAccess.READ_WRITE)
		if f == null:
			return
		f.seek_end()
		f.store_string("%s%s:%d %s\n" % [ERROR_TAG, file, line, rationale if rationale != "" else code])


## The folder of the two files: the save folder (main.gd --save-dir), user:// in normal play.
static func data_dir() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--save-dir="):
			return a.substr(11)
	return "user://"


## The renderer chosen for the next start: OPENGL, or "" for the project's standard renderer.
static func chosen() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(data_dir().path_join(FILE)) != OK:
		return ""
	return str(cfg.get_value("rendering", "renderer/rendering_method", ""))


## Sets the renderer for the next start: OPENGL, or "" for the standard renderer (removes the file).
static func choose(method: String) -> void:
	var path := data_dir().path_join(FILE)
	if method == "":
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
		return
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_warning("renderer: cannot write %s (%s)" % [path, error_string(FileAccess.get_open_error())])
		return
	f.store_string("; Renderer for the next start (Settings > Graphics > Renderer). Delete this file for the standard renderer.\n\n[rendering]\n\nrenderer/rendering_method=%s\n" % JSON.stringify(method))


func _init() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var dir := data_dir()
	var marker := dir.path_join(MARKER)
	if RenderingServer.get_current_rendering_method() == OPENGL:
		if FileAccess.file_exists(marker):
			DirAccess.remove_absolute(marker)
		return
	var device := "%s %s %s" % [RenderingServer.get_current_rendering_driver_name(),
		RenderingServer.get_video_adapter_vendor(), RenderingServer.get_video_adapter_name()]
	if not _can_make_textures():
		if FileAccess.file_exists(marker):
			DirAccess.remove_absolute(marker)
		_switch_to_opengl("%s cannot make textures" % device)
		return
	if FileAccess.file_exists(marker):
		var error := ""
		for l in FileAccess.get_file_as_string(marker).split("\n"):
			if l.begins_with(ERROR_TAG):
				error = l.substr(ERROR_TAG.length())
		DirAccess.remove_absolute(marker)
		if error != "" and not FileAccess.file_exists(dir.path_join(PLUGIN_MARKER)):   # else a plugin closed it
			_switch_to_opengl("the last start on %s closed before it drew its first frames, after a renderer error (%s)" % [device, error])
			return
		print("renderer: the last start closed before it drew its first frames, %s; the renderer stays" % (
			"while a plugin loaded" if error != "" else "without renderer errors"))
	var f := FileAccess.open(marker, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(device + "\n")
	f.close()
	_marker = marker
	_watch = _ErrorWatch.new(marker)
	OS.add_logger(_watch)


## Makes one small texture as the game makes its pictures (ImageTexture: RGBA8 with mipmaps) and asks the rendering
## device whether it exists. A driver that cannot make it logs "Attempting to use an uninitialized RID" here.
static func _can_make_textures() -> bool:
	if "--fake-renderer-fault" in OS.get_cmdline_user_args():
		return false
	var rd := RenderingServer.get_rendering_device()
	if rd == null:   # not a RenderingDevice renderer: nothing to check
		return true
	var img := Image.create(64, 64, true, Image.FORMAT_RGBA8)
	img.fill(Color(1, 0, 1, 0.5))
	var tex := RenderingServer.texture_2d_create(img)
	var ok := tex.is_valid() and rd.texture_is_valid(RenderingServer.texture_get_rd_texture(tex))
	if ok:
		RenderingServer.free_rid(tex)   # (a texture that failed has nothing to free)
	return ok


func _ready() -> void:
	if _marker != "":
		RenderingServer.frame_post_draw.connect(_check_frames)


func _check_frames() -> void:
	if Engine.get_frames_drawn() >= OK_FRAMES and Time.get_ticks_msec() >= OK_MSEC:
		RenderingServer.frame_post_draw.disconnect(_check_frames)
		_clear_marker()


## A normal quit before the first frames is not a failed start.
func _exit_tree() -> void:
	_clear_marker()


func _clear_marker() -> void:
	if _watch != null:
		_watch.path = ""   # (it may be logging on another thread right now: switched off, then removed)
		OS.remove_logger(_watch)
		_watch = null
	if _marker != "" and FileAccess.file_exists(_marker):
		DirAccess.remove_absolute(_marker)
	_marker = ""


## Chooses OpenGL (`why` goes to the log) and starts the game again with it. Not in --save-dir test runs: a new
## process would lose their --log-file.
func _switch_to_opengl(why: String) -> void:
	choose(OPENGL)
	push_warning("renderer: %s; switching to OpenGL (Settings > Graphics > Renderer switches back)" % why)
	if data_dir() != "user://":
		return
	var args := PackedStringArray()
	if not OS.has_feature("template"):   # run from the project folder, not an exported build
		args.append_array(["--path", ProjectSettings.globalize_path("res://")])
	args.append_array(["--rendering-method", OPENGL])
	var user := OS.get_cmdline_user_args()
	if not user.is_empty():
		args.append("--")
		args.append_array(user)
	if OS.create_process(OS.get_executable_path(), args) > 0:
		OS.kill(OS.get_process_id())   # at once: this process would only load pictures into the broken renderer
