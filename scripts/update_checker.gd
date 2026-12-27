extends Node
class_name UpdateChecker

signal update_available(remote_version_code: int, commit_sha: String, apk_url: String)

# Replaced automatically by CI on export; stays 0 in local editor runs.
const LOCAL_VERSION_CODE: int = 0
const VERSION_URL: String = "https://github.com/teeDot04/maglock/releases/download/dev-latest/version.json"
const ALLOWED_APK_PREFIX: String = "https://github.com/teeDot04/maglock/"

var _http: HTTPRequest
var _checking: bool = false


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.timeout = 8.0
	_http.max_redirects = 5
	add_child(_http)
	_http.request_completed.connect(_on_request_completed)


func check_for_updates() -> void:
	if _http == null or _checking or LOCAL_VERSION_CODE <= 0:
		return
	_checking = true
	var err: Error = _http.request(VERSION_URL, PackedStringArray(["Cache-Control: no-cache"]))
	if err != OK:
		_checking = false


func open_update_url(apk_url: String) -> void:
	if apk_url.begins_with(ALLOWED_APK_PREFIX):
		OS.shell_open(apk_url)


func _on_request_completed(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray
) -> void:
	_checking = false
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		return
	var json: JSON = JSON.new()
	if json.parse(body.get_string_from_utf8()) != OK:
		return
	if typeof(json.data) != TYPE_DICTIONARY:
		return
	var data: Dictionary = json.data
	var remote_code: int = int(data.get("versionCode", 0))
	var commit_sha: String = str(data.get("commit", ""))
	var apk_url: String = str(data.get("apkUrl", ""))
	if remote_code > LOCAL_VERSION_CODE and apk_url.begins_with(ALLOWED_APK_PREFIX):
		update_available.emit(remote_code, commit_sha, apk_url)
