class_name UnitMotions
extends RefCounted
## ユニットごとのモーション定義（3D ユニットの骨。view/battle/unit3d/unit_rig.gd が読み込み時に 30fps でサンプリングする）。値は「前方 = +x（画面右）」の平面で書く。
## 角度は度（+ = 時計回り。腕を前へ上げるのは −）、位置は組み立て座標の px（rig.json の model と同じ単位）。
## pose(): {bone: {r, x, y, sx, sy}, ik: {leg_r: [dx, dy], leg_l: [...]}, params: {...}, alpha}
## 単発モーションは「待機の姿勢＋キー列」で書く（キー列は加算）。キー：[時刻(秒), 値, 補間]。補間は区間の終わりのキーに書く：
##   l 線形 / i 加速 / o 減速 / io 加減速（既定） / ob 行き過ぎて戻る / ib 引いてから出る / h 保持（終わりで切替）

# ---------------------------------------------------------------- 一覧

## [{name, len(秒), loop, impact(秒)?}]。名前は既存シート（IMPLEMENTATION_PLAN §5.2）に合わせる。
static func list(u: String) -> Array:
	var common := [
		{"name": "hit", "len": 6.0 / 60.0, "loop": false},
		{"name": "hit_heavy", "len": 10.0 / 60.0, "loop": false},
		{"name": "spawn", "len": 15.0 / 60.0, "loop": false},
		{"name": "death", "len": 0.3, "loop": false},
	]
	var own: Array = []
	match u:
		"guardian":
			own = [
				{"name": "idle", "len": 1.5, "loop": true},
				{"name": "walk", "len": 0.6, "loop": true, "foot": 323.0},
				{"name": "attack", "len": 0.5, "loop": false, "impact": 0.2},
				{"name": "victory", "len": 1.25, "loop": true},
			]
		"wizard":
			own = [
				{"name": "idle", "len": 1.75, "loop": true},
				{"name": "walk", "len": 0.75, "loop": true, "foot": 230.0},
				{"name": "cast", "len": 38.0 / 60.0, "loop": false, "impact": 20.0 / 60.0},
				{"name": "attack", "len": 0.6, "loop": false, "impact": 0.26},
				{"name": "victory", "len": 1.25, "loop": true},
			]
		"healer":
			own = [
				{"name": "idle", "len": 1.8, "loop": true},
				{"name": "walk", "len": 0.8, "loop": true, "foot": 167.0},
				{"name": "heal", "len": 0.75, "loop": false, "impact": 0.38},
				{"name": "victory", "len": 1.4, "loop": true},
			]
		"assassin":
			own = [
				{"name": "idle", "len": 0.9, "loop": true},
				{"name": "run", "len": 0.5, "loop": true, "foot": 760.0},
				{"name": "attack", "len": 22.0 / 60.0, "loop": false, "impact": 8.0 / 60.0},
				{"name": "tp_out", "len": 0.25, "loop": false},
				{"name": "tp_in", "len": 0.3, "loop": false},
				{"name": "special", "len": 0.7, "loop": false, "impact": 0.3},
				{"name": "victory", "len": 1.0, "loop": true},
			]
		"archer":
			own = [
				{"name": "idle", "len": 1.4, "loop": true},
				{"name": "walk", "len": 0.7, "loop": true, "foot": 286.0},
				{"name": "attack", "len": 37.0 / 60.0, "loop": false, "impact": 13.0 / 60.0},
				{"name": "triple_shot", "len": 65.0 / 60.0, "loop": false, "impact": 13.0 / 60.0},
				{"name": "victory", "len": 1.2, "loop": true},
			]
		"slime":
			own = [
				{"name": "idle", "len": 1.1, "loop": true},
				{"name": "move", "len": 32.0 / 60.0, "loop": true, "foot": 300.0},
				{"name": "attack", "len": 0.5, "loop": false, "impact": 0.2},
			]
	if own.is_empty():
		return []
	return own + common


static func pose(u: String, m: String, t: float, L: float) -> Dictionary:
	var o := _override(u, m, t, L)
	if not o.is_empty():
		return o
	match u:
		"guardian":
			return _guardian(m, t, L)
		"wizard":
			return _wizard(m, t, L)
		"slime":
			return _slime(m, t, L)
		"healer":
			return _healer(m, t, L)
		"assassin":
			return _assassin(m, t, L)
		"archer":
			return _archer(m, t, L)
	return {}


# ---------------------------------------------------------------- 補間

static func ez(u: float, kind: String) -> float:
	u = clampf(u, 0.0, 1.0)
	match kind:
		"l":
			return u
		"i":
			return u * u * u
		"o":
			return 1.0 - pow(1.0 - u, 3.0)
		"ob":
			var c1 := 1.9
			var c3 := c1 + 1.0
			return 1.0 + c3 * pow(u - 1.0, 3.0) + c1 * pow(u - 1.0, 2.0)
		"ib":
			var c1b := 1.7
			return (c1b + 1.0) * u * u * u - c1b * u * u
		"h":
			return 1.0 if u >= 1.0 else 0.0
	return u * u * u * (u * (u * 6.0 - 15.0) + 10.0)


static func key(keys: Array, t: float) -> float:
	if keys.is_empty():
		return 0.0
	if t <= float(keys[0][0]):
		return float(keys[0][1])
	for i in keys.size() - 1:
		var a: Array = keys[i]
		var b: Array = keys[i + 1]
		if t <= float(b[0]):
			var u := (t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001)
			var e := ez(u, String(b[2]) if b.size() > 2 else "io")
			return lerpf(float(a[1]), float(b[1]), e)
	return float(keys[-1][1])


## tracks = {"bone.ch": keys, "ik.leg_r.x": keys, "p.param": keys, "alpha": keys} を pose に加算する。
static func add_tracks(p: Dictionary, tracks: Dictionary, t: float) -> Dictionary:
	for k: String in tracks:
		var v := key(tracks[k], t)
		var parts := k.split(".")
		if parts[0] == "ik":
			var ik: Dictionary = p.get_or_add("ik", {})
			var cur: Array = ik.get(parts[1], [0.0, 0.0])
			cur = cur.duplicate()
			cur[0 if parts[2] == "x" else 1] = float(cur[0 if parts[2] == "x" else 1]) + v
			ik[parts[1]] = cur
		elif parts[0] == "p":
			var pr: Dictionary = p.get_or_add("params", {})
			pr[parts[1]] = float(pr.get(parts[1], 0.0)) + v
		elif parts[0] == "alpha":
			p["alpha"] = v
		else:
			var b: Dictionary = p.get_or_add(parts[0], {})
			var base := 1.0 if parts[1] in ["sx", "sy"] else 0.0
			if parts[1] in ["sx", "sy"]:
				b[parts[1]] = float(b.get(parts[1], 1.0)) * v
			else:
				b[parts[1]] = float(b.get(parts[1], base)) + v
	return p


static func _ch(p: Dictionary, bone: String, ch: String, v: float) -> void:
	var b: Dictionary = p.get_or_add(bone, {})
	if ch in ["sx", "sy"]:
		b[ch] = float(b.get(ch, 1.0)) * v
	else:
		b[ch] = float(b.get(ch, 0.0)) + v


# ---------------------------------------------------------------- 共通の周期モーション

## 待機：呼吸（胸が上がると肩・頭が少し遅れて追う）。amp = 強さ。
static func idle_base(t: float, L: float, amp: float = 1.0) -> Dictionary:
	var ph := TAU * t / L
	var b := sin(ph)
	var b2 := sin(ph - 0.6)
	var p := {}
	_ch(p, "hip", "y", 3.0 * amp * (0.5 - 0.5 * cos(ph)))
	_ch(p, "chest", "r", 1.2 * amp * b)
	_ch(p, "chest", "sy", 1.0 + 0.012 * amp * b)
	_ch(p, "head", "r", -1.4 * amp * b2)
	_ch(p, "head", "y", -1.0 * amp * b2)
	_ch(p, "arm_r_up", "r", 2.0 * amp * b2)
	_ch(p, "arm_l_up", "r", -2.0 * amp * b2)
	_ch(p, "arm_r_lo", "r", 2.5 * amp * sin(ph - 1.1))
	_ch(p, "arm_l_lo", "r", -2.5 * amp * sin(ph - 1.1))
	return p


## 歩き：足を植える（接地中は足首が一定速度で後ろへ＝地面に対して静止）、振り出しは弧。
## stride = 1 歩の足の移動量（px）、lift = 足の上がり、bob = 腰の上下、lean = 前傾（度）、swing = 腕の振り（度）。
static func walk_base(t: float, L: float, c: Dictionary) -> Dictionary:
	var stride: float = c.get("stride", 110.0)
	var lift: float = c.get("lift", 40.0)
	var bob: float = c.get("bob", 10.0)
	var lean: float = c.get("lean", 5.0)
	var swing: float = c.get("swing", 18.0)
	var duty: float = c.get("duty", 0.6)   # 接地している割合
	var p := {}
	var ph := fposmod(t / L, 1.0)
	for side in [["leg_r", 0.0], ["leg_l", 0.5]]:
		var q := fposmod(ph + float(side[1]), 1.0)
		var x: float
		var y: float
		if q < duty:
			var u := q / duty
			x = lerpf(stride * 0.5, -stride * 0.5, u)
			y = 0.0
		else:
			var u2 := (q - duty) / (1.0 - duty)
			var e := ez(u2, "io")
			x = lerpf(-stride * 0.5, stride * 0.5, e)
			y = -lift * sin(u2 * PI) * (1.0 - 0.3 * u2)
		p.get_or_add("ik", {})[side[0]] = [x, y]
	# 腰：着地の瞬間（q = 0）に沈み、片足立ちの中ほどで上がる（1 周期に 2 回）
	var h := cos((ph - c.get("sink_lag", 0.11)) * TAU * 2.0)
	_ch(p, "hip", "y", bob * (0.5 + 0.5 * h))
	# 骨盤を支持足の側へ寄せ（奥行き z）、骨盤と胸を逆向きにねじる（縦軸）
	var sway: float = c.get("sway", 0.0)
	var twist: float = c.get("twist", 3.0)
	_ch(p, "hip", "z", sway * cos((ph - duty * 0.5) * TAU))
	_ch(p, "hip", "ry", twist * sin(ph * TAU))
	_ch(p, "chest", "ry", -2.0 * twist * sin(ph * TAU))
	_ch(p, "hip", "r", 2.0 * sin(ph * TAU))
	_ch(p, "chest", "r", lean + 1.5 * sin(ph * TAU * 2.0 - 0.8))
	_ch(p, "head", "r", -lean * 0.5 - 1.5 * sin(ph * TAU * 2.0 - 1.4))
	# 腕は反対の脚と逆相
	var s := sin(ph * TAU + PI * 0.5)
	_ch(p, "arm_r_up", "r", -swing * s)
	_ch(p, "arm_r_lo", "r", -swing * 0.5 * (s - 0.3))
	_ch(p, "arm_l_up", "r", swing * s * c.get("swing_l", 1.0))
	_ch(p, "arm_l_lo", "r", swing * 0.4 * (s + 0.3) * c.get("swing_l", 1.0))
	return p


static func merge(a: Dictionary, b: Dictionary) -> Dictionary:
	var p := a.duplicate(true)
	for k: String in b:
		if k == "ik":
			var ik: Dictionary = p.get_or_add("ik", {})
			for c: String in b["ik"]:
				var cur: Array = ik.get(c, [0.0, 0.0])
				ik[c] = [float(cur[0]) + float(b["ik"][c][0]), float(cur[1]) + float(b["ik"][c][1])]
		elif k == "params":
			var pr: Dictionary = p.get_or_add("params", {})
			for c2: String in b["params"]:
				pr[c2] = float(pr.get(c2, 0.0)) + float(b["params"][c2])
		elif k == "alpha":
			p["alpha"] = b["alpha"]
		else:
			for ch: String in b[k]:
				_ch(p, k, ch, float(b[k][ch]))
	return p


# ---------------------------------------------------------------- ガーディアンナイト（重い：上下動を抑え、踏み込みと盾）

static func _guardian(m: String, t: float, L: float) -> Dictionary:
	match m:
		"idle":
			return idle_base(t, L, 1.0)
		"victory":
			# 剣を掲げて小さく跳ねる
			var ph := fposmod(t / L, 1.0)
			var p2 := idle_base(t, L, 0.6)
			var hop := maxf(0.0, sin(ph * TAU))
			return add_tracks(merge(p2, {
				"hip": {"y": -26.0 * hop + 10.0 * (1.0 - hop)},
				"ik": {"leg_r": [0.0, -26.0 * hop], "leg_l": [0.0, -26.0 * hop]},
				"arm_r_up": {"r": -160.0 - 6.0 * sin(ph * TAU)},
				"arm_r_lo": {"r": -15.0},
				"wpn": {"r": 10.0},
				"chest": {"r": -6.0},
				"head": {"r": -8.0},
			}), {}, t)
	return idle_base(t, L)


# ---------------------------------------------------------------- ハイウィザード（軽い：帽子と衣が遅れて揺れる）

static func _wizard(m: String, t: float, L: float) -> Dictionary:
	match m:
		"idle":
			return idle_base(t, L, 1.2)
		"walk":
			# 杖の腕はあまり振らない（杖が暴れないように）。開いた手の腕は大きめ
			var w := walk_base(t, L, {"stride": 100.0, "lift": 36.0, "bob": 9.0, "lean": 5.0, "swing": 4.0, "swing_l": 4.0, "duty": 0.58})
			return w
		"attack":
			# 杖の突き（近距離）
			return add_tracks(idle_base(0.0, 1.0, 0.0), {
				"hip.x": [[0.0, 0.0], [0.18, -12.0, "o"], [0.26, 30.0, "i"], [0.6, 0.0, "io"]],
				"hip.y": [[0.0, 0.0], [0.18, 8.0, "o"], [0.26, 12.0], [0.6, 0.0, "io"]],
				"chest.r": [[0.0, 0.0], [0.18, -10.0, "o"], [0.26, 16.0, "ob"], [0.6, 0.0, "io"]],
				"arm_r_up.r": [[0.0, 0.0], [0.18, 15.0, "o"], [0.26, -30.0, "i"], [0.6, 0.0, "io"]],
				"wpn.r": [[0.0, 0.0], [0.18, -20.0, "o"], [0.26, 60.0, "i"], [0.6, 0.0, "io"]],
				"arm_l_up.r": [[0.0, 0.0], [0.18, -20.0, "o"], [0.26, 25.0, "o"], [0.6, 0.0, "io"]],
				"ik.leg_r.x": [[0.0, 0.0], [0.22, 0.0], [0.27, 40.0, "o"], [0.6, 0.0, "io"]],
			}, t)
		"victory":
			var ph := fposmod(t / L, 1.0)
			var hop := maxf(0.0, sin(ph * TAU))
			return merge(idle_base(t, L, 0.6), {
				"hip": {"y": -22.0 * hop + 8.0 * (1.0 - hop)},
				"ik": {"leg_r": [0.0, -22.0 * hop], "leg_l": [0.0, -22.0 * hop]},
				"arm_r_up": {"r": -55.0 - 6.0 * sin(ph * TAU)},
				"wpn": {"r": 10.0},
				"arm_l_up": {"r": -120.0 + 10.0 * sin(ph * TAU * 2.0)},
				"arm_l_lo": {"r": -30.0},
				"head": {"r": -6.0},
			})
	return idle_base(t, L)


# ---------------------------------------------------------------- レギオンスライム（潰れて弾む）

static func _slime(m: String, t: float, L: float) -> Dictionary:
	var ph := fposmod(t / L, 1.0)
	match m:
		"idle":
			var w := sin(ph * TAU)
			return {"body": {"sy": 1.0 + 0.05 * w, "sx": 1.0 - 0.035 * w}, "face": {"y": -6.0 * w}}
		"attack":
			# 後ろへ潰れて溜める → 前へ伸びて噛みつく（impact 0.2）→ 弾んで戻る
			return add_tracks({}, {
				"body.x": [[0.0, 0.0], [0.13, -30.0, "o"], [0.2, 90.0, "i"], [0.3, 70.0, "o"], [0.5, 0.0, "io"]],
				"body.y": [[0.0, 0.0], [0.13, 0.0], [0.17, -50.0, "o"], [0.22, 0.0, "i"]],
				"body.sy": [[0.0, 1.0], [0.13, 0.72, "o"], [0.2, 1.18, "i"], [0.26, 0.82, "o"], [0.36, 1.06, "o"], [0.5, 1.0, "io"]],
				"body.sx": [[0.0, 1.0], [0.13, 1.25, "o"], [0.2, 0.9, "i"], [0.26, 1.2, "o"], [0.36, 0.96, "o"], [0.5, 1.0, "io"]],
				"body.r": [[0.0, 0.0], [0.13, -10.0, "o"], [0.2, 18.0, "i"], [0.5, 0.0, "io"]],
				"face.sy": [[0.0, 1.0], [0.13, 0.6, "o"], [0.2, 1.15, "i"], [0.3, 1.0, "o"]],
			}, t)
	return {}


# ---------------------------------------------------------------- エンシェントヒーラー（杖を高く掲げて祝福）

static func _healer(m: String, t: float, L: float) -> Dictionary:
	match m:
		"idle":
			return idle_base(t, L, 1.0)
		"walk":
			return walk_base(t, L, {"stride": 80.0, "lift": 26.0, "bob": 8.0, "lean": 3.0, "swing": 3.0, "swing_l": 4.0, "duty": 0.6})
		"heal":
			# 杖を胸の前へ引き寄せて祈る → 高く掲げて放つ（impact 0.38）→ ゆっくり下ろす
			return add_tracks(idle_base(0.0, 1.0, 0.0), {
				"hip.y": [[0.0, 0.0], [0.2, 10.0, "o"], [0.38, -20.0, "o"], [0.75, 0.0, "io"]],
				"chest.r": [[0.0, 0.0], [0.2, 6.0, "io"], [0.38, -10.0, "o"], [0.75, 0.0, "io"]],
				"head.r": [[0.0, 0.0], [0.2, 10.0, "io"], [0.38, -12.0, "o"], [0.75, 0.0, "io"]],
				"arm_r_up.r": [[0.0, 0.0], [0.2, 20.0, "io"], [0.38, -70.0, "ob"], [0.5, -62.0, "o"], [0.75, 0.0, "io"]],
				"arm_r_lo.r": [[0.0, 0.0], [0.2, 10.0, "io"], [0.38, -20.0, "o"], [0.75, 0.0, "io"]],
				"wpn.r": [[0.0, 0.0], [0.2, -25.0, "io"], [0.38, 80.0, "ob"], [0.5, 70.0, "o"], [0.75, 0.0, "io"]],
				"arm_l_up.r": [[0.0, 0.0], [0.2, 30.0, "io"], [0.38, -100.0, "ob"], [0.75, 0.0, "io"]],
				"arm_l_lo.r": [[0.0, 0.0], [0.2, 20.0, "io"], [0.38, -20.0, "o"], [0.75, 0.0, "io"]],
				"ik.leg_r.y": [[0.0, 0.0], [0.3, 0.0], [0.38, -10.0, "o"], [0.6, 0.0, "io"]],
				"ik.leg_l.y": [[0.0, 0.0], [0.3, 0.0], [0.38, -10.0, "o"], [0.6, 0.0, "io"]],
				"root.sy": [[0.0, 1.0], [0.2, 0.97, "io"], [0.38, 1.04, "o"], [0.6, 1.0, "io"]],
			}, t)
		"victory":
			var ph := fposmod(t / L, 1.0)
			var hop := maxf(0.0, sin(ph * TAU))
			return merge(idle_base(t, L, 0.6), {
				"hip": {"y": -16.0 * hop + 6.0 * (1.0 - hop)},
				"ik": {"leg_r": [0.0, -16.0 * hop], "leg_l": [0.0, -16.0 * hop]},
				"arm_r_up": {"r": -50.0 - 6.0 * sin(ph * TAU)},
				"wpn": {"r": 45.0},
				"arm_l_up": {"r": -110.0 + 10.0 * sin(ph * TAU * 2.0)},
				"head": {"r": -8.0},
			})
	return idle_base(t, L)


# ---------------------------------------------------------------- ダークアサシン（低い前傾・素早い重心移動）

static func _assassin(m: String, t: float, L: float) -> Dictionary:
	match m:
		"idle":
			# 低く構えて小刻みに揺れる
			var ph := fposmod(t / L, 1.0)
			var p := idle_base(t, L, 0.8)
			return merge(p, {"hip": {"y": 6.0 * (0.5 - 0.5 * cos(ph * TAU * 2.0))}, "chest": {"r": 6.0}})
		"run":
			var w := walk_base(t, L, {"stride": 160.0, "lift": 50.0, "bob": 14.0, "lean": 18.0, "swing": 22.0, "swing_l": 1.0, "duty": 0.42})
			return merge(w, {"arm_r_up": {"r": 30.0}, "arm_l_up": {"r": 20.0}, "head": {"r": -10.0}})
		"tp_out":
			# 深く沈んで影に溶ける（消えるのは表示側）
			return add_tracks(idle_base(0.0, 1.0, 0.0), {
				"hip.y": [[0.0, 0.0], [0.25, 60.0, "i"]],
				"chest.r": [[0.0, 0.0], [0.25, 25.0, "i"]],
				"root.sy": [[0.0, 1.0], [0.1, 1.08, "o"], [0.25, 0.7, "i"]],
				"root.sx": [[0.0, 1.0], [0.1, 0.92, "o"], [0.25, 1.2, "i"]],
			}, t)
		"tp_in":
			# 低い姿勢で現れて構え直す
			return add_tracks(idle_base(0.0, 1.0, 0.0), {
				"hip.y": [[0.0, 50.0], [0.3, 0.0, "o"]],
				"chest.r": [[0.0, 20.0], [0.3, 0.0, "ob"]],
				"root.sy": [[0.0, 0.8], [0.12, 1.08, "o"], [0.3, 1.0, "io"]],
			}, t)
		"special":
			# 影の連撃：両手を交差して溜め → 大きく踏み込んで交差斬り（impact 0.3）→ 振り抜いて静止
			return add_tracks(idle_base(0.0, 1.0, 0.0), {
				"hip.x": [[0.0, 0.0], [0.2, -30.0, "o"], [0.3, 110.0, "i"], [0.45, 100.0, "o"], [0.7, 0.0, "io"]],
				"hip.y": [[0.0, 0.0], [0.2, 30.0, "o"], [0.3, 0.0, "i"], [0.7, 0.0, "io"]],
				"chest.r": [[0.0, 0.0], [0.2, -15.0, "o"], [0.3, 30.0, "ob"], [0.7, 0.0, "io"]],
				"arm_r_up.r": [[0.0, 0.0], [0.2, 80.0, "o"], [0.3, -130.0, "i"], [0.45, -120.0, "o"], [0.7, 0.0, "io"]],
				"arm_l_up.r": [[0.0, 0.0], [0.2, -80.0, "o"], [0.3, 110.0, "i"], [0.45, 100.0, "o"], [0.7, 0.0, "io"]],
				"wpn.sy": [[0.0, 1.0], [0.26, 1.0], [0.29, 1.4, "i"], [0.35, 1.0, "o"]],
				"wpn_l.sy": [[0.0, 1.0], [0.26, 1.0], [0.29, 1.4, "i"], [0.35, 1.0, "o"]],
				"ik.leg_l.x": [[0.0, 0.0], [0.25, 0.0], [0.3, 100.0, "o"], [0.7, 0.0, "io"]],
				"ik.leg_r.x": [[0.0, 0.0], [0.25, 0.0], [0.32, 40.0, "o"], [0.7, 0.0, "io"]],
			}, t)
		"victory":
			var ph := fposmod(t / L, 1.0)
			return merge(idle_base(t, L, 0.6), {
				"arm_r_up": {"r": -120.0 + 10.0 * sin(ph * TAU)},
				"arm_r_lo": {"r": -30.0},
				"chest": {"r": -4.0},
				"head": {"r": -8.0},
			})
	return idle_base(t, L)


# ---------------------------------------------------------------- トライデントアーチャー（弓を張って放つ）

## 矢（右手の骨 arrow）は射撃中だけ見せる。
static func _no_arrow(p: Dictionary) -> Dictionary:
	return merge(p, {"arrow": {"sx": 0.0, "sy": 0.0}})


static func _archer(m: String, t: float, L: float) -> Dictionary:
	match m:
		"idle":
			return _no_arrow(idle_base(t, L, 1.0))
		"walk":
			return _no_arrow(walk_base(t, L, {"stride": 110.0, "lift": 40.0, "bob": 10.0, "lean": 5.0, "swing": 16.0, "swing_l": 0.3, "duty": 0.55}))
		"victory":
			var ph := fposmod(t / L, 1.0)
			var hop := maxf(0.0, sin(ph * TAU))
			return _no_arrow(merge(idle_base(t, L, 0.6), {
				"hip": {"y": -24.0 * hop + 8.0 * (1.0 - hop)},
				"ik": {"leg_r": [0.0, -24.0 * hop], "leg_l": [0.0, -24.0 * hop]},
				"arm_l_up": {"r": -120.0 - 6.0 * sin(ph * TAU)},
				"wpn": {"r": 60.0},
				"arm_r_up": {"r": 30.0 + 8.0 * sin(ph * TAU * 2.0)},
				"head": {"r": -8.0},
			}))
	return _no_arrow(idle_base(t, L))


# ---------------------------------------------------------------- 2026-11-30 改訂（docs/MOTION_REVIEW_CR.md の数値）
# 60fps 基準のコマ F は秒に直して書く（1F ≈ 0.0167 秒）。H = 待機の全高（組み立て座標 px）。

const HEIGHT := {"guardian": 860.0, "wizard": 965.0, "healer": 980.0, "assassin": 985.0, "archer": 980.0, "slime": 630.0}
const F := 1.0 / 60.0


## 改訂版で上書きするモーション（無ければ空）。被弾（軽・重）・出現・死亡は全ユニット共通の形で、持ち物ごとに味付けする。
static func _override(u: String, m: String, t: float, L: float) -> Dictionary:
	var H: float = HEIGHT.get(u, 900.0)
	match m:
		"hit", "hit_heavy":
			return _hit(u, m == "hit_heavy", t, H)
		"spawn":
			return _spawn(u, t, H)
		"death":
			return _death(u, t, H)
	match u:
		"guardian":
			if m == "attack":
				return _guardian_attack(t, H)
			if m == "walk":
				return walk_base(t, L, {"stride": 120.0, "lift": 0.07 * H, "bob": 0.025 * H, "lean": 4.0, "swing": 8.0, "swing_l": 0.3, "duty": 0.62, "sway": 0.03 * H, "twist": 6.0})
		"wizard":
			if m == "cast":
				return _wizard_cast(t, H)
		"archer":
			if m == "attack":
				return _archer_volley([13.0 * F], t, H)
			if m == "triple_shot":
				return _archer_volley([13.0 * F, 27.0 * F, 41.0 * F], t, H)
		"assassin":
			if m == "attack":
				return _assassin_attack(t, H)
		"slime":
			if m == "move":
				return _slime_hop(t, L, H)
	return {}


## 被弾：軽 = 2F で肩 7°・上体 0.025H 引き、8F で戻る。重 = 3F で 14°・0.06H、12F で戻る。
## 上半身にだけ重ねて使う（UnitView のレイヤー）。
static func _hit(u: String, heavy: bool, t: float, H: float) -> Dictionary:
	# BATTLE_REVIEW_CR_3 #4：重い打撃は胴 8〜12° を 100〜140ms で戻す、通常は 3〜5° を 60〜80ms
	var t1 := (3.0 if heavy else 2.0) * F
	var t2 := (7.5 if heavy else 4.2) * F
	var k := 2.0 if heavy else 1.0
	if u == "slime":
		return add_tracks({}, {
			"body.x": [[0.0, 0.0], [t1, -0.08 * H * (0.6 * k), "o"], [t2, 0.0, "ob"]],
			"body.sx": [[0.0, 1.0], [t1, 1.0 + 0.075 * k, "o"], [t2, 1.0, "ob"]],
			"body.sy": [[0.0, 1.0], [t1, 1.0 - 0.07 * k, "o"], [t2, 1.0, "ob"]],
			"face.sy": [[0.0, 1.0], [t1, 0.4, "o"], [t2, 1.0, "io"]],
		}, t)
	var tr := {
		"chest.r": [[0.0, 0.0], [t1, -10.0 if heavy else -4.0, "o"], [t2, 0.0, "ob"]],
		"chest.x": [[0.0, 0.0], [t1, -(0.025 if not heavy else 0.06) * H, "o"], [t2, 0.0, "io"]],
		"head.r": [[0.0, 0.0], [t1 + F, -5.0 * k, "o"], [t2 + 2.0 * F, 0.0, "ob"]],
	}
	match u:
		"guardian":   # 盾から肩へ
			tr["shd.r"] = [[0.0, 0.0], [t1 * 0.5, -8.0 * k, "o"], [t2, 0.0, "io"]]
			tr["arm_l_up.r"] = [[0.0, 0.0], [t1, -5.0 * k, "o"], [t2, 0.0, "io"]]
		"archer":     # 肘
			tr["arm_l_lo.r"] = [[0.0, 0.0], [t1, 12.0 * k, "o"], [t2, 0.0, "io"]]
		"assassin":   # 腰（上体を落とす）
			tr["chest.y"] = [[0.0, 0.0], [t1, 0.03 * H * k, "o"], [t2, 0.0, "io"]]
		"wizard", "healer":   # 杖先
			tr["wpn.r"] = [[0.0, 0.0], [t1 + F, -10.0 * k, "o"], [t2 + F, 0.0, "ob"]]
	return add_tracks(idle_base(0.0, 1.0, 0.0), tr, t)


## 出現（15F / 250ms）：F0〜5 は低い構え（全高 0.85）、F5〜9 で 1.05 まで伸び、F10〜15 で等倍。
static func _spawn(u: String, t: float, H: float) -> Dictionary:
	if u == "slime":
		return add_tracks({}, {
			"body.sy": [[0.0, 0.7], [5.0 * F, 0.7], [9.0 * F, 1.1, "o"], [15.0 * F, 1.0, "io"]],
			"body.sx": [[0.0, 1.3], [5.0 * F, 1.3], [9.0 * F, 0.92, "o"], [15.0 * F, 1.0, "io"]],
		}, t)
	var low := 0.16 if u == "assassin" else 0.08
	var tr := {
		"root.sy": [[0.0, 0.85], [5.0 * F, 0.85], [9.0 * F, 1.05, "o"], [15.0 * F, 1.0, "io"]],
		"hip.y": [[0.0, low * H], [5.0 * F, low * H], [9.0 * F, -0.02 * H, "o"], [15.0 * F, 0.0, "io"]],
		"chest.r": [[0.0, 8.0], [9.0 * F, -3.0, "o"], [15.0 * F, 0.0, "io"]],
	}
	match u:
		"archer":
			tr["wpn.r"] = [[0.0, -20.0], [9.0 * F, 4.0, "o"], [15.0 * F, 0.0, "io"]]
		"wizard", "healer":
			tr["wpn.r"] = [[0.0, 25.0], [9.0 * F, -5.0, "o"], [15.0 * F, 0.0, "io"]]
		"guardian":
			tr["shd.r"] = [[0.0, 10.0], [9.0 * F, -4.0, "o"], [15.0 * F, 0.0, "io"]]
	if u == "archer":
		tr["arrow.sx"] = [[0.0, 0.0]]
		tr["arrow.sy"] = [[0.0, 0.0]]
	return add_tracks(idle_base(0.0, 1.0, 0.0), tr, t)


## 死亡：最初の 150ms で輪郭を崩す（全尺 300ms。消えるのは UnitView の分解で 120〜280ms）。
static func _death(u: String, t: float, H: float) -> Dictionary:
	var tb := 9.0 * F
	var tr: Dictionary
	match u:
		"slime":
			return add_tracks({}, {
				"body.sy": [[0.0, 1.0], [3.0 * F, 1.12, "o"], [tb, 0.35, "i"]],
				"body.sx": [[0.0, 1.0], [3.0 * F, 0.92, "o"], [tb, 1.4, "i"]],
				"face.sy": [[0.0, 1.0], [4.0 * F, 0.2, "o"]],
				"face.y": [[0.0, 0.0], [tb, 0.1 * H, "i"]],
			}, t)
		"guardian":   # 膝から 0.25H 沈み、盾が 35° 下がる
			tr = {
				"hip.y": [[0.0, 0.0], [tb, 0.25 * H, "o"], [0.3, 0.3 * H, "io"]],
				"hip.x": [[0.0, 0.0], [tb, -0.03 * H, "o"]],
				"chest.r": [[0.0, 0.0], [tb, 18.0, "o"], [0.3, 32.0, "io"]],
				"head.r": [[0.0, 0.0], [tb, 16.0, "o"]],
				"shd.r": [[0.0, 0.0], [tb, 35.0, "o"]],
				"shd.y": [[0.0, 0.0], [tb, 0.05 * H, "o"]],
				"arm_r_up.r": [[0.0, 0.0], [tb, 25.0, "o"]],
				"wpn.r": [[0.0, 0.0], [tb, 45.0, "o"]],
			}
		"archer":     # 弓を 40° 落として尻もち
			tr = {
				"hip.y": [[0.0, 0.0], [tb, 0.2 * H, "o"], [0.3, 0.24 * H, "io"]],
				"hip.x": [[0.0, 0.0], [tb, -0.05 * H, "o"]],
				"chest.r": [[0.0, 0.0], [tb, -20.0, "o"]],
				"head.r": [[0.0, 0.0], [tb, -14.0, "o"]],
				"wpn.r": [[0.0, 0.0], [tb, 40.0, "o"]],
				"arm_l_up.r": [[0.0, 0.0], [tb, 30.0, "o"]],
				"arrow.sx": [[0.0, 0.0]],
				"arrow.sy": [[0.0, 0.0]],
			}
		"assassin":   # 腰を 0.30H 落として崩れる
			tr = {
				"hip.y": [[0.0, 0.0], [tb, 0.3 * H, "o"]],
				"chest.r": [[0.0, 0.0], [tb, 35.0, "o"]],
				"head.r": [[0.0, 0.0], [tb, 20.0, "o"]],
				"arm_r_up.r": [[0.0, 0.0], [tb, 40.0, "o"]],
				"arm_l_up.r": [[0.0, 0.0], [tb, -40.0, "o"]],
			}
		_:            # 杖持ち：杖先から力が抜け（2〜3F）、沈む
			tr = {
				"wpn.r": [[0.0, 0.0], [3.0 * F, -10.0, "o"], [tb, -45.0, "i"]],
				"hip.y": [[0.0, 0.0], [3.0 * F, -0.02 * H, "o"], [tb + 3.0 * F, 0.22 * H, "i"]],
				"chest.r": [[0.0, 0.0], [tb, -16.0, "o"]],
				"head.r": [[0.0, 0.0], [tb, -18.0, "o"]],
				"hat.r": [[0.0, 0.0], [tb + 2.0 * F, -25.0, "o"]],
				"arm_l_up.r": [[0.0, 0.0], [tb, -40.0, "o"]],
			}
	return add_tracks(idle_base(0.0, 1.0, 0.0), tr, t)


## ナイトの攻撃（30F / 500ms、命中 F12 / 200ms）：F0〜6 で腰 12°・胸 25° 引いて剣先を肩の後ろへ、盾を外へ開く →
## F7〜9 タメ → F10〜12 で剣を約 105° 振って命中（胴 0.08H 前、膝 0.03H 沈み、踏み込み足は命中までに接地）→
## F13〜17 でさらに 22° 振り抜く → F30 で構えへ。
static func _guardian_attack(t: float, H: float) -> Dictionary:
	return add_tracks(idle_base(0.0, 1.0, 0.0), {
		"hip.r": [[0.0, 0.0], [6.0 * F, -12.0, "o"], [9.0 * F, -13.0, "l"], [12.0 * F, 6.0, "i"], [17.0 * F, 8.0, "o"], [30.0 * F, 0.0, "io"]],
		"chest.r": [[0.0, 0.0], [6.0 * F, -13.0, "o"], [9.0 * F, -14.0, "l"], [12.0 * F, 14.0, "i"], [17.0 * F, 18.0, "o"], [30.0 * F, 0.0, "io"]],
		"hip.x": [[0.0, 0.0], [6.0 * F, -0.02 * H, "o"], [9.0 * F, -0.02 * H], [12.0 * F, 0.08 * H, "i"], [17.0 * F, 0.085 * H, "o"], [30.0 * F, 0.0, "io"]],
		"hip.y": [[0.0, 0.0], [6.0 * F, 0.01 * H, "o"], [12.0 * F, 0.03 * H, "i"], [17.0 * F, 0.035 * H, "o"], [30.0 * F, 0.0, "io"]],
		"head.r": [[0.0, 0.0], [6.0 * F, 8.0, "o"], [13.0 * F, -6.0, "o"], [30.0 * F, 0.0, "io"]],
		"arm_r_up.r": [[0.0, 0.0], [6.0 * F, -200.0, "o"], [9.0 * F, -205.0, "l"], [12.0 * F, -100.0, "i"], [17.0 * F, -78.0, "o"], [30.0 * F, 0.0, "io"]],
		"arm_r_lo.r": [[0.0, 0.0], [6.0 * F, -25.0, "o"], [12.0 * F, -5.0, "i"], [17.0 * F, 5.0, "o"], [30.0 * F, 0.0, "io"]],
		"wpn.r": [[0.0, 0.0], [6.0 * F, 25.0, "o"], [12.0 * F, -5.0, "i"], [17.0 * F, -12.0, "o"], [30.0 * F, 0.0, "io"]],
		"wpn.sy": [[0.0, 1.0], [10.0 * F, 1.0], [11.5 * F, 1.3, "i"], [14.0 * F, 1.0, "o"]],
		"shd.r": [[0.0, 0.0], [6.0 * F, -13.0, "o"], [12.0 * F, 4.0, "i"], [30.0 * F, 0.0, "io"]],
		"shd.ry": [[0.0, 0.0], [6.0 * F, 15.0, "o"], [12.0 * F, 0.0, "i"]],
		"arm_l_up.r": [[0.0, 0.0], [6.0 * F, 12.0, "o"], [12.0 * F, -8.0, "i"], [30.0 * F, 0.0, "io"]],
		"ik.leg_r.x": [[0.0, 0.0], [8.0 * F, 0.0], [12.0 * F, 0.09 * H, "o"], [20.0 * F, 0.09 * H], [30.0 * F, 0.0, "io"]],
		"ik.leg_r.y": [[0.0, 0.0], [8.0 * F, 0.0], [10.0 * F, -0.035 * H, "o"], [12.0 * F, 0.0, "i"]],
		"ik.leg_l.x": [[0.0, 0.0], [6.0 * F, -0.01 * H, "o"], [30.0 * F, 0.0, "io"]],
		"root.sy": [[0.0, 1.0], [6.0 * F, 0.98, "o"], [12.0 * F, 1.02, "i"], [15.0 * F, 0.98, "o"], [30.0 * F, 1.0, "io"]],
	}, t)


## ウィザードの詠唱（38F / 633ms、放出 F20 / 333ms）：F0〜12 で杖を持ち上げて杖先を頭の輪郭の外へ →
## F13〜17 タメ（小さく震える）→ F18〜20 で杖を約 55° 振って放出 → F21〜26 で腰 0.04H 沈む（帽子・袖が遅れる）→ F38 で戻る。
static func _wizard_cast(t: float, H: float) -> Dictionary:
	return add_tracks(idle_base(0.0, 1.0, 0.0), {
		"arm_r_up.r": [[0.0, 0.0], [12.0 * F, -55.0, "o"], [15.0 * F, -57.0], [17.0 * F, -55.0], [20.0 * F, -15.0, "i"], [26.0 * F, -12.0, "o"], [38.0 * F, 0.0, "io"]],
		"arm_r_lo.r": [[0.0, 0.0], [12.0 * F, -10.0, "o"], [20.0 * F, 10.0, "i"], [38.0 * F, 0.0, "io"]],
		"wpn.r": [[0.0, 0.0], [12.0 * F, 30.0, "o"], [16.0 * F, 32.0], [17.0 * F, 29.0], [20.0 * F, 50.0, "i"], [24.0 * F, 46.0, "o"], [38.0 * F, 0.0, "io"]],
		"wpn.sy": [[0.0, 1.0], [18.0 * F, 1.0], [19.5 * F, 1.12, "i"], [23.0 * F, 1.0, "o"]],
		"chest.r": [[0.0, 0.0], [12.0 * F, -10.0, "o"], [20.0 * F, 12.0, "i"], [26.0 * F, 8.0, "o"], [38.0 * F, 0.0, "io"]],
		"head.r": [[0.0, 0.0], [12.0 * F, -8.0, "o"], [21.0 * F, 5.0, "o"], [38.0 * F, 0.0, "io"]],
		"hip.y": [[0.0, 0.0], [12.0 * F, -0.015 * H, "o"], [20.0 * F, 0.0, "i"], [26.0 * F, 0.04 * H, "o"], [38.0 * F, 0.0, "io"]],
		"hip.x": [[0.0, 0.0], [12.0 * F, -0.01 * H, "o"], [20.0 * F, 0.025 * H, "i"], [38.0 * F, 0.0, "io"]],
		"arm_l_up.r": [[0.0, 0.0], [12.0 * F, -40.0, "o"], [20.0 * F, -85.0, "ob"], [38.0 * F, 0.0, "io"]],
		"arm_l_lo.r": [[0.0, 0.0], [12.0 * F, -25.0, "o"], [20.0 * F, -5.0, "o"], [38.0 * F, 0.0, "io"]],
		"ik.leg_r.x": [[0.0, 0.0], [17.0 * F, 0.0], [21.0 * F, 0.03 * H, "o"], [38.0 * F, 0.0, "io"]],
		"root.sy": [[0.0, 1.0], [12.0 * F, 1.03, "o"], [20.0 * F, 0.98, "i"], [26.0 * F, 0.97, "o"], [38.0 * F, 1.0, "io"]],
	}, t)


## アーチャーの射撃（1 射 29F / 483ms、発射 F13 / 217ms）：F0〜9 で弓手を標的へ 0.10H、引き手を頬まで、肩を 18° 開く →
## F10〜12 照準で止まる → 発射（矢が消え、2F で引き手が後ろへ 0.05H・弓先が 7° 跳ねる）→ 復帰。shots は発射の時刻。
## 空へ射る（矢は空から落ちて当たる）：弓の腕・引く腕を SKY° 上げ、胸を反らせて空を見上げる。
const ARCHER_SKY := 50.0


static func _archer_volley(shots: Array, t: float, H: float) -> Dictionary:
	var end: float = float(shots[-1]) + 16.0 * F
	var up := ARCHER_SKY
	var tr := {
		"arm_l_up.r": [[0.0, 0.0], [9.0 * F, -72.0 - up, "o"], [end, -72.0 - up], [end + 8.0 * F, 0.0, "io"]],
		"arm_l_lo.r": [[0.0, 0.0], [9.0 * F, 40.0, "o"], [end, 40.0], [end + 8.0 * F, 0.0, "io"]],
		"chest.ry": [[0.0, 0.0], [9.0 * F, -20.0, "o"], [end, -20.0], [end + 8.0 * F, 0.0, "io"]],
		"chest.r": [[0.0, 0.0], [9.0 * F, -14.0, "o"], [end + 8.0 * F, 0.0, "io"]],
		"chest.x": [[0.0, 0.0], [9.0 * F, -0.03 * H, "o"], [end + 8.0 * F, 0.0, "io"]],
		"head.r": [[0.0, 0.0], [9.0 * F, -16.0, "o"], [end, -16.0], [end + 8.0 * F, 0.0, "io"]],
		"hip.y": [[0.0, 0.0], [9.0 * F, 0.012 * H, "o"], [end + 8.0 * F, 0.0, "io"]],
		"ik.leg_l.x": [[0.0, 0.0], [9.0 * F, 0.03 * H, "o"], [end + 8.0 * F, 0.0, "io"]],
		"wpn.r": [[0.0, 0.0], [9.0 * F, 32.0, "o"]],
		"arm_r_up.r": [[0.0, 0.0]],
		"arm_r_lo.r": [[0.0, 0.0]],
		"arrow.r": [[0.0, 100.0]],
		"arrow.sx": [[0.0, 0.0]],
		"arrow.sy": [[0.0, 0.0]],
	}
	var prev := 0.0
	for s: float in shots:
		var t0 := prev + 2.0 * F               # 矢をつがえる（手が弓へ）
		var td := maxf(t0 + 4.0 * F, s - 4.0 * F)   # 引き切り（照準で止める）
		# 手を弓の前へ → 頬まで引く → 止める → 放す（2F で後ろへ跳ねる）
		tr["arm_r_up.r"].append_array([[t0, -60.0 - up, "o"], [td, 47.0 - up, "io"], [s, 48.0 - up, "l"], [s + 2.0 * F, 62.0 - up, "o"]])
		tr["arm_r_lo.r"].append_array([[t0, -40.0, "o"], [td, -165.0, "io"], [s, -166.0, "l"], [s + 2.0 * F, -150.0, "o"]])
		tr["arrow.r"].append_array([[t0, 100.0, "o"], [td, 118.0, "io"], [s, 118.0]])
		tr["arrow.sx"].append_array([[t0, 1.0, "h"], [s, 1.0], [s + 0.002, 0.0, "h"]])
		tr["arrow.sy"].append_array([[t0, 1.0, "h"], [s, 1.0], [s + 0.002, 0.0, "h"]])
		tr["wpn.r"].append_array([[s, 32.0], [s + 2.0 * F, 40.0, "o"], [s + 6.0 * F, 32.0, "io"]])
		tr["chest.x"].append_array([[s, -0.02 * H], [s + 2.0 * F, -0.04 * H, "o"], [s + 8.0 * F, -0.02 * H, "io"]])
		prev = s + 3.0 * F
	tr["arm_r_up.r"].append([end + 8.0 * F, 0.0, "io"])
	tr["arm_r_lo.r"].append([end + 8.0 * F, 0.0, "io"])
	tr["wpn.r"].append([end + 8.0 * F, 0.0, "io"])
	tr["chest.x"].append([end + 8.0 * F, 0.0, "io"])
	return add_tracks(idle_base(0.0, 1.0, 0.0), tr, t)


## アサシンの攻撃（22F / 367ms、命中 F8 / 133ms）：F0〜4 で腰を 0.07H 沈め胸を逆へ 28° ねじる → F5〜6 低く構え →
## F7〜8 で主腕を約 115° 振り抜きながら 0.12H 踏み込む → F9〜12 で反対の短刀と布が 2〜3F 遅れて抜ける → F22 で低い構え。
static func _assassin_attack(t: float, H: float) -> Dictionary:
	return add_tracks(idle_base(0.0, 1.0, 0.0), {
		"hip.y": [[0.0, 0.0], [4.0 * F, 0.07 * H, "o"], [6.0 * F, 0.075 * H], [8.0 * F, 0.04 * H, "i"], [22.0 * F, 0.0, "io"]],
		"hip.x": [[0.0, 0.0], [4.0 * F, -0.02 * H, "o"], [6.0 * F, -0.02 * H], [8.0 * F, 0.12 * H, "i"], [12.0 * F, 0.13 * H, "o"], [22.0 * F, 0.0, "io"]],
		"chest.ry": [[0.0, 0.0], [4.0 * F, 28.0, "o"], [6.0 * F, 29.0], [8.0 * F, -15.0, "i"], [12.0 * F, -20.0, "o"], [22.0 * F, 0.0, "io"]],
		"chest.r": [[0.0, 0.0], [4.0 * F, 6.0, "o"], [8.0 * F, 22.0, "i"], [22.0 * F, 0.0, "io"]],
		"arm_r_up.r": [[0.0, 0.0], [4.0 * F, 45.0, "o"], [6.0 * F, 48.0], [8.0 * F, -70.0, "i"], [12.0 * F, -85.0, "o"], [22.0 * F, 0.0, "io"]],
		"arm_r_lo.r": [[0.0, 0.0], [4.0 * F, 20.0, "o"], [8.0 * F, -25.0, "i"], [22.0 * F, 0.0, "io"]],
		"wpn.sy": [[0.0, 1.0], [6.5 * F, 1.0], [7.5 * F, 1.35, "i"], [10.0 * F, 1.0, "o"]],
		"arm_l_up.r": [[0.0, 0.0], [4.0 * F, -25.0, "o"], [8.0 * F, -10.0, "o"], [11.0 * F, 70.0, "i"], [14.0 * F, 80.0, "o"], [22.0 * F, 0.0, "io"]],
		"wpn_l.sy": [[0.0, 1.0], [9.5 * F, 1.0], [10.5 * F, 1.3, "i"], [13.0 * F, 1.0, "o"]],
		"ik.leg_l.x": [[0.0, 0.0], [6.0 * F, 0.0], [8.0 * F, 0.12 * H, "o"], [22.0 * F, 0.0, "io"]],
		"ik.leg_l.y": [[0.0, 0.0], [6.0 * F, 0.0], [7.0 * F, -0.03 * H, "o"], [8.0 * F, 0.0, "i"]],
		"head.r": [[0.0, 0.0], [4.0 * F, -6.0, "o"], [9.0 * F, 8.0, "o"], [22.0 * F, 0.0, "io"]],
	}, t)


## スライムの移動（32F / 533ms で 1 跳ね）：F0 幅 1.25・高さ 0.72（底は接地）→ F4 で 0.85・1.25 に伸びて離地 →
## F11 で底が 0.14H 上がる → F21 で着地 → F23 で 1.32・0.68 に潰れる → F31 で次の押し出し。前進の約 70% を空中に配分。
static func _slime_hop(t: float, L: float, H: float) -> Dictionary:
	var ph := fposmod(t / L, 1.0)
	var q := ph * 32.0    # 32F 換算のコマ
	var d := 160.0        # 1 跳ねの前進（px）。UnitMotions.list の foot と合わせる
	return add_tracks({}, {
		"body.sx": [[0.0, 1.25], [4.0, 0.85, "o"], [11.0, 0.98, "io"], [20.0, 0.95, "io"], [23.0, 1.32, "o"], [28.0, 1.15, "io"], [32.0, 1.25, "io"]],
		"body.sy": [[0.0, 0.72], [4.0, 1.25, "o"], [11.0, 1.04, "io"], [20.0, 1.08, "io"], [23.0, 0.68, "o"], [28.0, 0.82, "io"], [32.0, 0.72, "io"]],
		"body.y": [[0.0, 0.0], [4.0, 0.0], [11.0, -0.14 * H, "o"], [21.0, 0.0, "i"], [32.0, 0.0]],
		"body.x": [[0.0, 0.0], [4.0, -0.045 * d, "l"], [21.0, 0.124 * d, "l"], [32.0, 0.0, "l"]],
		"body.r": [[0.0, 0.0], [4.0, 8.0, "o"], [16.0, 0.0, "io"], [21.0, -5.0, "i"], [25.0, 0.0, "o"]],
		"face.y": [[0.0, 0.025 * H], [4.0, -0.02 * H, "o"], [21.0, -0.01 * H], [23.0, 0.03 * H, "o"], [32.0, 0.025 * H]],
	}, q)
