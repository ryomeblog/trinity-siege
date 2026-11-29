class_name ChallengeApi
extends RefCounted
## 週次チャレンジ API のクライアント（SERVER_SPEC §3〜§5、IMPLEMENTATION_PLAN §8）。
## - 接続先：GameData.net.baseUrl（data/net.local.json があれば優先）。空ならオフライン。
## - 認証：challenge.token（無ければ POST /v1/players で取得）。401 なら再登録して 1 回だけ再試行。
## - 全リクエストに X-TS-Client（ProjectSettings application/config/version）。
## - 戻り値：成功時はサーバーの JSON（Dictionary）。失敗時は {"error": {code, message, details, status}}。
##   通信できないときの code は "NETWORK"（status 0）、オフライン（baseUrl 空）は "OFFLINE"。
## - テスト用に transport（Callable(method, url, headers: PackedStringArray, body: String) -> {status:int, body:String|Dictionary}）を差し替えられる。

const NET_ERR := "NETWORK"
const OFFLINE := "OFFLINE"

var base_url: String = ""
var timeout_sec: float = 15.0
var client_version: String = "1.0.0"
## SaveData 相当（d: Dictionary と save() を持つ）。既定は /root/SaveData。
var store: Object = null
## テスト用の差し替え。無効なら HTTPRequest を使う。
var transport: Callable = Callable()
## 文言（エラー表示用）。既定は GameDataProvider.t。
var _texts: GameData = null


static func _n(name: String) -> Node:
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		return (ml as SceneTree).root.get_node_or_null(name)
	return null


## 既定の設定（net.json・SaveData）で作る。
static func create_default() -> ChallengeApi:
	var api := ChallengeApi.new()
	var gdp := _n("GameDataProvider")
	if gdp:
		var gd: GameData = gdp.get("data")
		api._texts = gd
		api.base_url = str(gd.net.get("baseUrl", "")).strip_edges().trim_suffix("/")
		api.timeout_sec = float(gd.net.get("timeoutSec", 15))
	api.client_version = str(ProjectSettings.get_setting("application/config/version", "1.0.0"))
	api.store = _n("SaveData")
	return api


func is_online() -> bool:
	return base_url != ""


func _t(key: String, fallback: String) -> String:
	if _texts and _texts.texts.has(key):
		return _texts.text(key)
	return fallback


func _chal() -> Dictionary:
	return store.get("d")["challenge"]


func _save() -> void:
	if store and store.has_method("save"):
		store.call("save")


static func err(code: String, message: String, status: int = 0, details: Dictionary = {}) -> Dictionary:
	return {"error": {"code": code, "message": message, "details": details, "status": status}}


static func is_error(r: Dictionary) -> bool:
	return r.has("error")


static func error_code(r: Dictionary) -> String:
	return str(r.get("error", {}).get("code", "")) if r.has("error") else ""


## 再送に意味がある失敗（通信不可・混雑・サーバー内部エラー）。
static func is_retryable(r: Dictionary) -> bool:
	if not r.has("error"):
		return false
	var st := int(r["error"].get("status", 0))
	return st == 0 or st == 429 or st >= 500


## 表示用の文言（SERVER_SPEC §5 のクライアント表示）。
func error_text(r: Dictionary) -> String:
	if not r.has("error"):
		return ""
	var e: Dictionary = r["error"]
	var code := str(e.get("code", ""))
	match code:
		"RULES_MISMATCH", "CLIENT_OUTDATED":
			return _t("s11.err.outdated", "ゲームを最新版に更新してください")
		"RATE_LIMITED":
			return _t("s11.err.busy", "混雑しています。時間をおいて再度お試しください")
		NET_ERR:
			return _t("s11.err.network", "通信できませんでした")
		OFFLINE:
			return _t("s11.err.offline", "オフラインです")
	var m := str(e.get("message", ""))
	return m if m != "" else code


# ---------------------------------------------------------------- 低レベル

## JSON の数値（float）で整数のものを int に戻す（送信・比較用）。
static func normalize(v: Variant) -> Variant:
	if v is float and is_finite(v) and v == floorf(v) and absf(v) < 9.0e15:
		return int(v)
	if v is Array:
		var out: Array = []
		for x in v:
			out.append(normalize(x))
		return out
	if v is Dictionary:
		var o := {}
		for k in v:
			o[k] = normalize(v[k])
		return o
	return v


func _headers(auth: bool) -> PackedStringArray:
	var h := PackedStringArray(["Content-Type: application/json", "Accept: application/json", "X-TS-Client: " + client_version])
	if auth:
		h.append("Authorization: Bearer " + str(_chal().get("token", "")))
	return h


## 1 回のリクエスト（再試行なし）。{status:int, json:Variant} を返す。通信不可は status 0。
func _raw(method: String, path: String, body: Variant, auth: bool) -> Dictionary:
	var url := base_url + path
	var text := "" if body == null else JSON.stringify(normalize(body))
	var r: Dictionary
	if transport.is_valid():
		r = transport.call(method, url, _headers(auth), text)
	else:
		r = await _http(method, url, _headers(auth), text)
	var st := int(r.get("status", 0))
	var b: Variant = r.get("body", "")
	var parsed: Variant = b
	if b is String:
		parsed = JSON.parse_string(b) if b != "" else {}
	return {"status": st, "json": parsed}


func _http(method: String, url: String, headers: PackedStringArray, text: String) -> Dictionary:
	var ml := Engine.get_main_loop()
	if not (ml is SceneTree):
		return {"status": 0, "body": ""}
	var req := HTTPRequest.new()
	req.timeout = timeout_sec
	req.use_threads = false
	(ml as SceneTree).root.add_child(req)
	var m := HTTPClient.METHOD_GET
	match method:
		"POST": m = HTTPClient.METHOD_POST
		"PATCH": m = HTTPClient.METHOD_PATCH
		"PUT": m = HTTPClient.METHOD_PUT
		"DELETE": m = HTTPClient.METHOD_DELETE
	var e := req.request(url, headers, m, text)
	if e != OK:
		req.queue_free()
		return {"status": 0, "body": ""}
	var res: Array = await req.request_completed
	req.queue_free()
	if int(res[0]) != HTTPRequest.RESULT_SUCCESS:
		return {"status": 0, "body": ""}
	var bytes: PackedByteArray = res[3]
	return {"status": int(res[1]), "body": bytes.get_string_from_utf8()}


## 結果を API の戻り値の形にする。
static func _shape(r: Dictionary, net_msg: String) -> Dictionary:
	var st := int(r["status"])
	var j: Variant = r["json"]
	if st == 0:
		return err(NET_ERR, net_msg, 0)
	if st >= 200 and st < 300:
		if j is Dictionary:
			j["_status"] = st
			return j
		return {"_status": st}
	if j is Dictionary and j.has("error") and j["error"] is Dictionary:
		var e: Dictionary = j["error"]
		return err(str(e.get("code", "HTTP_%d" % st)), str(e.get("message", "")), st, e.get("details", {}) if e.get("details") is Dictionary else {})
	return err("HTTP_%d" % st, "HTTP %d" % st, st)


# ---------------------------------------------------------------- 認証

## POST /v1/players。成功時は token・playerId・表示名を保存する。
func register(display_name: String = "") -> Dictionary:
	if not is_online():
		return err(OFFLINE, _t("s11.err.offline", "オフラインです"))
	var d: Dictionary = store.get("d")
	var name := display_name if display_name != "" else str(d["player"].get("displayName", ""))
	var r := _shape(await _raw("POST", "/v1/players", {"saveId": str(_chal().get("saveId", "")), "displayName": name}, false), _t("s11.err.network", "通信できませんでした"))
	if not is_error(r):
		_chal()["token"] = str(r.get("token", ""))
		_chal()["playerId"] = str(r.get("playerId", ""))
		d["player"]["displayName"] = str(r.get("displayName", name))
		_save()
	return r


## 認証付きリクエスト。token が無ければ登録し、401 なら 1 回だけ再登録して再試行する。
func call_api(method: String, path: String, body: Variant = null) -> Dictionary:
	if not is_online():
		return err(OFFLINE, _t("s11.err.offline", "オフラインです"))
	if str(_chal().get("token", "")) == "":
		var reg := await register()
		if is_error(reg):
			return reg
	var raw := await _raw(method, path, body, true)
	if int(raw["status"]) == 401:
		_chal()["token"] = ""
		var reg2 := await register()
		if is_error(reg2):
			return reg2
		raw = await _raw(method, path, body, true)
	return _shape(raw, _t("s11.err.network", "通信できませんでした"))


# ---------------------------------------------------------------- エンドポイント

func current() -> Dictionary:
	return await call_api("GET", "/v1/challenge/current")


func start_attempt(rules_version: String, leader_id: String, deck: Array) -> Dictionary:
	return await call_api("POST", "/v1/challenge/attempts", {"rulesVersion": rules_version, "leaderId": leader_id, "deck": deck})


func complete_round(attempt_id: String, n: int, body: Dictionary) -> Dictionary:
	return await call_api("POST", "/v1/challenge/attempts/%s/rounds/%d/complete" % [attempt_id.uri_encode(), n], body)


func submit(attempt_id: String, body: Dictionary) -> Dictionary:
	return await call_api("POST", "/v1/challenge/attempts/%s/submit" % attempt_id.uri_encode(), body)


func ranking(week_id: String = "", limit: int = 50) -> Dictionary:
	var q := "?limit=%d" % limit
	if week_id != "":
		q += "&week=" + week_id.uri_encode()
	return await call_api("GET", "/v1/challenge/ranking" + q)


func replay(entry_id: String) -> Dictionary:
	return await call_api("GET", "/v1/challenge/entries/%s/replay" % entry_id.uri_encode())


func verify(entry_id: String, rules_version: String, rounds: Array) -> Dictionary:
	return await call_api("POST", "/v1/challenge/entries/%s/verify" % entry_id.uri_encode(), {"rulesVersion": rules_version, "rounds": rounds})


func rename(display_name: String) -> Dictionary:
	var r := await call_api("PATCH", "/v1/players/me", {"displayName": display_name})
	if not is_error(r):
		store.get("d")["player"]["displayName"] = str(r.get("displayName", display_name))
		_save()
	return r
