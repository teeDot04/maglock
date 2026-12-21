extends Label

const REFRESH_INTERVAL: float = 0.25

var _renderer_info: String = ""
var _refresh_timer: float = 0.0


func _ready() -> void:
	var method: String = RenderingServer.get_current_rendering_method()
	var driver: String = RenderingServer.get_current_rendering_driver_name()
	var api_version: String = RenderingServer.get_video_adapter_api_version()
	if api_version.is_empty():
		_renderer_info = "%s / %s" % [method, driver]
	else:
		_renderer_info = "%s / %s %s" % [method, driver, api_version]
	_update_readout()


func _process(delta: float) -> void:
	_refresh_timer += delta
	if _refresh_timer < REFRESH_INTERVAL:
		return
	_refresh_timer = 0.0
	_update_readout()


func _update_readout() -> void:
	text = "FPS: %d\n%s" % [roundi(Engine.get_frames_per_second()), _renderer_info]
