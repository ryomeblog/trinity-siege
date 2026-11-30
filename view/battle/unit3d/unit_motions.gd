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
	match u:
		"guardian":
			return [
				{"name": "idle", "len": 1.5, "loop": true},
				{"name": "walk", "len": 0.8, "loop": true, "foot": 242.0},
				{"name": "attack", "len": 0.75, "loop": false, "impact": 0.3},
				{"name": "hit", "len": 0.36, "loop": false},
				{"name": "death", "len": 0.9, "loop": false},
				{"name": "victory", "len": 1.25, "loop": true},
			]
		"wizard":
			return [
				{"name": "idle", "len": 1.75, "loop": true},
				{"name": "walk", "len": 0.75, "loop": true, "foot": 230.0},
				{"name": "cast", "len": 0.67, "loop": false, "impact": 0.35},
				{"name": "attack", "len": 0.6, "loop": false, "impact": 0.26},
				{"name": "hit", "len": 0.36, "loop": false},
				{"name": "death", "len": 0.9, "loop": false},
				{"name": "victory", "len": 1.25, "loop": true},
			]
		"healer":
			return [
				{"name": "idle", "len": 1.8, "loop": true},
				{"name": "walk", "len": 0.8, "loop": true, "foot": 190.0},
				{"name": "heal", "len": 0.75, "loop": false, "impact": 0.38},
				{"name": "hit", "len": 0.36, "loop": false},
				{"name": "death", "len": 0.9, "loop": false},
				{"name": "victory", "len": 1.4, "loop": true},
			]
		"assassin":
			return [
				{"name": "idle", "len": 0.9, "loop": true},
				{"name": "run", "len": 0.5, "loop": true, "foot": 400.0},
				{"name": "attack", "len": 0.5, "loop": false, "impact": 0.2},
				{"name": "tp_out", "len": 0.25, "loop": false},
				{"name": "tp_in", "len": 0.3, "loop": false},
				{"name": "special", "len": 0.7, "loop": false, "impact": 0.3},
				{"name": "hit", "len": 0.3, "loop": false},
				{"name": "death", "len": 0.8, "loop": false},
				{"name": "victory", "len": 1.0, "loop": true},
			]
		"archer":
			return [
				{"name": "idle", "len": 1.4, "loop": true},
				{"name": "walk", "len": 0.7, "loop": true, "foot": 290.0},
				{"name": "attack", "len": 0.55, "loop": false, "impact": 0.25},
				{"name": "triple_shot", "len": 0.9, "loop": false, "impact": 0.25},
				{"name": "hit", "len": 0.36, "loop": false},
				{"name": "death", "len": 0.9, "loop": false},
				{"name": "victory", "len": 1.2, "loop": true},
			]
		"slime":
			return [
				{"name": "idle", "len": 1.1, "loop": true},
				{"name": "move", "len": 0.5, "loop": true},
				{"name": "attack", "len": 0.5, "loop": false, "impact": 0.2},
				{"name": "hit", "len": 0.3, "loop": false},
				{"name": "death", "len": 0.6, "loop": false},
			]
	return []


static func pose(u: String, m: String, t: float, L: float) -> Dictionary:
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
	var h := cos(ph * TAU * 2.0)
	_ch(p, "hip", "y", bob * (0.5 + 0.5 * h))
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
		"walk":
			# 重い接地：歩幅は大きめ、足は低く、腰はしっかり沈む。盾の腕はあまり振らない
			var w := walk_base(t, L, {"stride": 120.0, "lift": 42.0, "bob": 14.0, "lean": 4.0, "swing": 8.0, "swing_l": 0.3, "duty": 0.6})
			return w
		"attack":
			# 盾を引いて踏み込み → 頭上から叩きつけ → 余韻 → 戻り
			var p := idle_base(0.0, 1.0, 0.0)
			return add_tracks(p, {
				"hip.x": [[0, 0.0], [0.212, -14.0, "o"], [0.3, 40.0, "o"], [0.457, 36.0, "l"], [0.75, 0.0, "io"]],
				"hip.y": [[0, 0.0], [0.212, 14.0, "o"], [0.3, 22.0, "o"], [0.457, 20.0, "l"], [0.75, 0.0, "io"]],
				"chest.r": [[0, 0.0], [0.212, -14.0, "o"], [0.3, 18.0, "ob"], [0.457, 15.0, "l"], [0.75, 0.0, "io"]],
				"head.r": [[0, 0.0], [0.212, 6.0, "o"], [0.32, -8.0, "o"], [0.75, 0.0, "io"]],
				"arm_r_up.r": [[0, 0.0], [0.212, -195.0, "o"], [0.3, -50.0, "i"], [0.359, -60.0, "o"], [0.457, -56.0, "l"], [0.75, 0.0, "io"]],
				"arm_r_lo.r": [[0, 0.0], [0.212, -30.0, "o"], [0.3, -8.0, "i"], [0.75, 0.0, "io"]],
				"wpn.r": [[0, 0.0], [0.212, 20.0, "o"], [0.3, -10.0, "i"], [0.75, 0.0, "io"]],
				"wpn.sy": [[0, 1.0], [0.247, 1.0], [0.282, 1.35, "i"], [0.329, 1.0, "o"]],
				"arm_l_up.r": [[0, 0.0], [0.212, 18.0, "o"], [0.3, -10.0, "o"], [0.75, 0.0, "io"]],
				"arm_l_lo.r": [[0, 0.0], [0.212, 10.0, "o"], [0.3, -5.0, "o"], [0.75, 0.0, "io"]],
				"ik.leg_r.x": [[0, 0.0], [0.265, 0.0], [0.3, 70.0, "o"], [0.457, 70.0], [0.75, 0.0, "io"]],
				"ik.leg_r.y": [[0, 0.0], [0.229, 0.0], [0.274, -26.0, "o"], [0.3, 0.0, "i"]],
				"ik.leg_l.x": [[0, 0.0], [0.212, -10.0, "o"], [0.75, 0.0, "io"]],
				"root.sy": [[0, 1.0], [0.212, 0.97, "o"], [0.3, 1.03, "o"], [0.378, 0.98, "o"], [0.75, 1.0, "io"]],
			}, t)
		"hit":
			return add_tracks(idle_base(0.0, 1.0, 0.0), {
				"hip.x": [[0.0, 0.0], [0.06, -22.0, "o"], [0.36, 0.0, "io"]],
				"hip.y": [[0.0, 0.0], [0.06, 8.0, "o"], [0.36, 0.0, "io"]],
				"chest.r": [[0.0, 0.0], [0.06, -14.0, "o"], [0.36, 0.0, "ob"]],
				"head.r": [[0.0, 0.0], [0.08, -12.0, "o"], [0.36, 0.0, "ob"]],
				"arm_l_up.r": [[0.0, 0.0], [0.06, -14.0, "o"], [0.36, 0.0, "io"]],
				"arm_r_up.r": [[0.0, 0.0], [0.06, 16.0, "o"], [0.36, 0.0, "io"]],
				"ik.leg_r.x": [[0.0, 0.0], [0.06, -12.0, "o"], [0.36, 0.0, "io"]],
			}, t)
		"death":
			# 被弾でのけぞる → 膝から崩れる（盾と剣が下がる）→ 前へ倒れ込む → 消える
			return add_tracks(idle_base(0.0, 1.0, 0.0), {
				"hip.x": [[0.0, 0.0], [0.08, -20.0, "o"], [0.4, -6.0, "io"], [0.7, 30.0, "i"]],
				"hip.y": [[0.0, 0.0], [0.08, 6.0, "o"], [0.4, 120.0, "ob"], [0.7, 150.0, "i"]],
				"chest.r": [[0.0, 0.0], [0.08, -16.0, "o"], [0.4, 12.0, "o"], [0.7, 70.0, "i"]],
				"head.r": [[0.0, 0.0], [0.1, -14.0, "o"], [0.45, 18.0, "o"], [0.7, 10.0]],
				"arm_r_up.r": [[0.0, 0.0], [0.1, 20.0, "o"], [0.45, 30.0, "o"], [0.7, -40.0, "i"]],
				"arm_r_lo.r": [[0.0, 0.0], [0.45, 20.0, "o"]],
				"wpn.r": [[0.0, 0.0], [0.45, 60.0, "o"], [0.7, 100.0, "i"]],
				"arm_l_up.r": [[0.0, 0.0], [0.1, -15.0, "o"], [0.45, 20.0, "o"], [0.7, -30.0, "i"]],
				"arm_l_lo.r": [[0.0, 0.0], [0.45, 25.0, "o"]],
				"shd.y": [[0.0, 0.0], [0.45, 30.0, "i"]],
				"shd.r": [[0.0, 0.0], [0.45, 14.0, "o"]],
				"ik.leg_r.x": [[0.0, 0.0], [0.4, 30.0, "o"]],
				"ik.leg_l.x": [[0.0, 0.0], [0.4, -20.0, "o"]],
				"alpha": [[0.0, 1.0], [0.62, 1.0], [0.9, 0.0, "i"]],
			}, t)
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
		"cast":
			# 詠唱：杖を引いて掲げ、伸び上がって溜める → 杖頭を前へ突き出して放つ（impact 0.35）→ 戻り
			return add_tracks(idle_base(0.0, 1.0, 0.0), {
				"hip.y": [[0.0, 0.0], [0.08, 8.0, "o"], [0.27, -16.0, "io"], [0.35, 12.0, "i"], [0.44, 6.0, "o"], [0.67, 0.0, "io"]],
				"hip.x": [[0.0, 0.0], [0.27, -10.0, "io"], [0.35, 22.0, "i"], [0.67, 0.0, "io"]],
				"chest.r": [[0.0, 0.0], [0.27, -12.0, "io"], [0.35, 14.0, "ob"], [0.67, 0.0, "io"]],
				"head.r": [[0.0, 0.0], [0.27, -9.0, "io"], [0.37, 6.0, "o"], [0.67, 0.0, "io"]],
				"arm_r_up.r": [[0.0, 0.0], [0.27, -45.0, "io"], [0.35, -15.0, "i"], [0.67, 0.0, "io"]],
				"arm_r_lo.r": [[0.0, 0.0], [0.27, -15.0, "io"], [0.35, 10.0, "i"], [0.67, 0.0, "io"]],
				"wpn.r": [[0.0, 0.0], [0.27, 45.0, "io"], [0.35, 52.0, "ob"], [0.45, 42.0, "o"], [0.67, 0.0, "io"]],
				"wpn.sy": [[0.0, 1.0], [0.31, 1.0], [0.34, 1.12, "i"], [0.39, 1.0, "o"]],
				"arm_l_up.r": [[0.0, 0.0], [0.27, -40.0, "io"], [0.35, -85.0, "ob"], [0.67, 0.0, "io"]],
				"arm_l_lo.r": [[0.0, 0.0], [0.27, -25.0, "io"], [0.35, -5.0, "o"], [0.67, 0.0, "io"]],
				"ik.leg_r.y": [[0.0, 0.0], [0.27, -8.0, "io"], [0.35, 0.0, "i"]],
				"ik.leg_l.y": [[0.0, 0.0], [0.27, -8.0, "io"], [0.35, 0.0, "i"]],
				"ik.leg_r.x": [[0.0, 0.0], [0.31, 0.0], [0.37, 30.0, "o"], [0.67, 0.0, "io"]],
				"root.sy": [[0.0, 1.0], [0.08, 0.97, "o"], [0.27, 1.04, "io"], [0.37, 0.96, "i"], [0.5, 1.0, "o"]],
			}, t)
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
		"hit":
			return add_tracks(idle_base(0.0, 1.0, 0.0), {
				"hip.x": [[0.0, 0.0], [0.06, -26.0, "o"], [0.36, 0.0, "io"]],
				"hip.y": [[0.0, 0.0], [0.06, 6.0, "o"], [0.36, 0.0, "io"]],
				"chest.r": [[0.0, 0.0], [0.06, -16.0, "o"], [0.36, 0.0, "ob"]],
				"head.r": [[0.0, 0.0], [0.08, -14.0, "o"], [0.36, 0.0, "ob"]],
				"arm_l_up.r": [[0.0, 0.0], [0.06, -30.0, "o"], [0.36, 0.0, "io"]],
				"arm_r_up.r": [[0.0, 0.0], [0.06, 14.0, "o"], [0.36, 0.0, "io"]],
			}, t)
		"death":
			# のけぞって後ろへ倒れ、帽子が遅れて落ちる
			return add_tracks(idle_base(0.0, 1.0, 0.0), {
				"hip.x": [[0.0, 0.0], [0.1, -24.0, "o"], [0.55, -60.0, "io"]],
				"hip.y": [[0.0, 0.0], [0.1, 6.0, "o"], [0.55, 110.0, "i"]],
				"chest.r": [[0.0, 0.0], [0.1, -18.0, "o"], [0.55, -60.0, "i"]],
				"head.r": [[0.0, 0.0], [0.12, -20.0, "o"], [0.55, -10.0, "o"]],
				"hat.r": [[0.0, 0.0], [0.2, -20.0, "o"], [0.6, -50.0, "i"]],
				"hat.y": [[0.0, 0.0], [0.2, -30.0, "o"], [0.6, 20.0, "i"]],
				"arm_r_up.r": [[0.0, 0.0], [0.12, 20.0, "o"], [0.55, -20.0, "io"]],
				"wpn.r": [[0.0, 0.0], [0.2, -15.0, "o"], [0.55, -70.0, "i"]],
				"arm_l_up.r": [[0.0, 0.0], [0.12, -50.0, "o"], [0.55, -90.0, "io"]],
				"ik.leg_r.x": [[0.0, 0.0], [0.3, 30.0, "o"]],
				"ik.leg_r.y": [[0.0, 0.0], [0.15, -20.0, "o"], [0.4, 0.0, "i"]],
				"alpha": [[0.0, 1.0], [0.6, 1.0], [0.9, 0.0, "i"]],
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
		"move":
			# 溜めて潰れる → 伸びて跳ぶ → 空中で丸く → 着地で潰れる
			return add_tracks({}, {
				"body.sy": [[0.0, 0.78], [0.15, 1.22, "o"], [0.45, 1.0, "io"], [0.7, 1.05, "io"], [0.85, 0.75, "i"], [1.0, 0.78, "o"]],
				"body.sx": [[0.0, 1.2], [0.15, 0.86, "o"], [0.45, 1.0, "io"], [0.7, 0.97, "io"], [0.85, 1.24, "i"], [1.0, 1.2, "o"]],
				"body.y": [[0.0, 0.0], [0.12, 0.0], [0.45, -120.0, "o"], [0.85, 0.0, "i"], [1.0, 0.0]],
				"body.r": [[0.0, 0.0], [0.15, 8.0, "o"], [0.6, 0.0, "io"], [0.85, -4.0, "i"], [1.0, 0.0]],
				"face.y": [[0.0, 14.0], [0.15, -10.0, "o"], [0.85, 16.0, "i"], [1.0, 14.0]],
			}, ph)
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
		"hit":
			return add_tracks({}, {
				"body.x": [[0.0, 0.0], [0.05, -30.0, "o"], [0.3, 0.0, "io"]],
				"body.sy": [[0.0, 1.0], [0.05, 0.75, "o"], [0.15, 1.1, "o"], [0.3, 1.0, "io"]],
				"body.sx": [[0.0, 1.0], [0.05, 1.22, "o"], [0.15, 0.94, "o"], [0.3, 1.0, "io"]],
				"body.r": [[0.0, 0.0], [0.05, -14.0, "o"], [0.3, 0.0, "ob"]],
				"face.sy": [[0.0, 1.0], [0.04, 0.3, "o"], [0.2, 1.0, "io"]],
			}, t)
		"death":
			# 形を失って溶ける
			return add_tracks({}, {
				"body.sy": [[0.0, 1.0], [0.08, 1.25, "o"], [0.45, 0.18, "i"]],
				"body.sx": [[0.0, 1.0], [0.08, 0.85, "o"], [0.45, 1.7, "i"]],
				"face.sy": [[0.0, 1.0], [0.1, 0.2, "o"]],
				"face.y": [[0.0, 0.0], [0.45, 40.0, "i"]],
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
		"hit":
			return _wizard("hit", t, L)
		"death":
			# 膝から崩れて座り込む
			return add_tracks(idle_base(0.0, 1.0, 0.0), {
				"hip.x": [[0.0, 0.0], [0.1, -20.0, "o"], [0.5, -10.0, "io"]],
				"hip.y": [[0.0, 0.0], [0.1, 6.0, "o"], [0.5, 130.0, "i"]],
				"chest.r": [[0.0, 0.0], [0.1, -14.0, "o"], [0.5, 25.0, "io"]],
				"head.r": [[0.0, 0.0], [0.12, -16.0, "o"], [0.5, 30.0, "io"]],
				"arm_r_up.r": [[0.0, 0.0], [0.5, 30.0, "io"]],
				"wpn.r": [[0.0, 0.0], [0.5, -60.0, "i"]],
				"arm_l_up.r": [[0.0, 0.0], [0.12, -40.0, "o"], [0.5, 20.0, "io"]],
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
		"attack":
			# 沈み込み → 踏み込んで右の短刀を振り抜く（impact 0.2）→ 左で追い斬り → 戻り
			return add_tracks(idle_base(0.0, 1.0, 0.0), {
				"hip.x": [[0.0, 0.0], [0.12, -20.0, "o"], [0.2, 70.0, "i"], [0.32, 60.0, "o"], [0.5, 0.0, "io"]],
				"hip.y": [[0.0, 0.0], [0.12, 22.0, "o"], [0.2, 10.0, "i"], [0.5, 0.0, "io"]],
				"chest.r": [[0.0, 0.0], [0.12, -6.0, "o"], [0.2, 22.0, "ob"], [0.5, 0.0, "io"]],
				"arm_r_up.r": [[0.0, 0.0], [0.12, 45.0, "o"], [0.2, -110.0, "i"], [0.28, -95.0, "o"], [0.5, 0.0, "io"]],
				"arm_r_lo.r": [[0.0, 0.0], [0.12, 20.0, "o"], [0.2, -30.0, "i"], [0.5, 0.0, "io"]],
				"wpn.sy": [[0.0, 1.0], [0.16, 1.0], [0.19, 1.3, "i"], [0.24, 1.0, "o"]],
				"arm_l_up.r": [[0.0, 0.0], [0.12, -20.0, "o"], [0.2, 20.0, "o"], [0.3, -70.0, "i"], [0.5, 0.0, "io"]],
				"ik.leg_l.x": [[0.0, 0.0], [0.15, 0.0], [0.2, 70.0, "o"], [0.5, 0.0, "io"]],
				"ik.leg_l.y": [[0.0, 0.0], [0.15, 0.0], [0.17, -30.0, "o"], [0.2, 0.0, "i"]],
			}, t)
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
		"hit":
			return add_tracks(idle_base(0.0, 1.0, 0.0), {
				"hip.x": [[0.0, 0.0], [0.05, -30.0, "o"], [0.3, 0.0, "io"]],
				"chest.r": [[0.0, 0.0], [0.05, -18.0, "o"], [0.3, 0.0, "ob"]],
				"head.r": [[0.0, 0.0], [0.07, -14.0, "o"], [0.3, 0.0, "ob"]],
				"arm_r_up.r": [[0.0, 0.0], [0.05, 20.0, "o"], [0.3, 0.0, "io"]],
				"arm_l_up.r": [[0.0, 0.0], [0.05, -20.0, "o"], [0.3, 0.0, "io"]],
			}, t)
		"death":
			# 姿勢が崩れて前のめりに倒れる（影が散るのは表示側の分解）
			return add_tracks(idle_base(0.0, 1.0, 0.0), {
				"hip.x": [[0.0, 0.0], [0.08, -24.0, "o"], [0.5, 30.0, "i"]],
				"hip.y": [[0.0, 0.0], [0.08, 8.0, "o"], [0.5, 140.0, "i"]],
				"chest.r": [[0.0, 0.0], [0.08, -20.0, "o"], [0.5, 60.0, "i"]],
				"head.r": [[0.0, 0.0], [0.1, -18.0, "o"], [0.5, 20.0, "io"]],
				"arm_r_up.r": [[0.0, 0.0], [0.1, 30.0, "o"], [0.5, -20.0, "io"]],
				"arm_l_up.r": [[0.0, 0.0], [0.1, -30.0, "o"], [0.5, 20.0, "io"]],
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


## 1 射分のキー（t0 = 引き始め、t1 = 放つ）。弓を前へ構えたまま、右手で引いて放す。
static func _archer_shot_keys(t0: float, t1: float, tracks: Dictionary) -> void:
	var tr := t1 + 0.06
	tracks["arm_r_up.r"].append_array([[t0, -35.0, "io"], [t1 - 0.01, 45.0, "i"], [t1 + 0.03, 62.0, "o"]])
	tracks["arm_r_lo.r"].append_array([[t0, -150.0, "io"], [t1 - 0.01, -165.0, "i"], [t1 + 0.03, -140.0, "o"]])
	tracks["arrow.r"].append_array([[t0, 185.0, "io"], [t1 - 0.01, 120.0, "i"], [t1 + 0.03, 120.0]])
	tracks["arrow.sx"].append_array([[t0, 1.0, "h"], [t1, 1.0], [t1 + 0.005, 0.0, "h"]])
	tracks["arrow.sy"].append_array([[t0, 1.0, "h"], [t1, 1.0], [t1 + 0.005, 0.0, "h"]])
	tracks["wpn.r"].append_array([[t1, 17.0], [t1 + 0.03, 26.0, "o"], [tr, 17.0, "io"]])
	tracks["chest.r"].append_array([[t1, 2.0], [t1 + 0.03, -6.0, "o"], [tr + 0.04, 2.0, "io"]])


static func _archer(m: String, t: float, L: float) -> Dictionary:
	match m:
		"idle":
			return _no_arrow(idle_base(t, L, 1.0))
		"walk":
			return _no_arrow(walk_base(t, L, {"stride": 110.0, "lift": 40.0, "bob": 10.0, "lean": 5.0, "swing": 16.0, "swing_l": 0.3, "duty": 0.55}))
		"attack", "triple_shot":
			var shots: Array = [0.25] if m == "attack" else [0.25, 0.45, 0.65]
			var tracks := {
				"arm_l_up.r": [[0.0, 0.0], [0.15, -47.0, "o"]],
				"arm_l_lo.r": [[0.0, 0.0], [0.15, 30.0, "o"]],
				"wpn.r": [[0.0, 0.0], [0.15, 17.0, "o"]],
				"arm_r_up.r": [[0.0, 0.0]],
				"arm_r_lo.r": [[0.0, 0.0]],
				"arrow.r": [[0.0, 120.0]],
				"arrow.sx": [[0.0, 0.0], [0.06, 0.0, "h"]],
				"arrow.sy": [[0.0, 0.0], [0.06, 0.0, "h"]],
				"chest.r": [[0.0, 0.0], [0.15, 2.0, "o"]],
				"head.r": [[0.0, 0.0], [0.15, 4.0, "o"]],
				"hip.y": [[0.0, 0.0], [0.15, 8.0, "o"]],
				"ik.leg_l.x": [[0.0, 0.0], [0.15, 25.0, "o"]],
			}
			var prev := 0.06
			for s: float in shots:
				_archer_shot_keys(prev, s, tracks)
				prev = s + 0.07
			var end := L
			for k: String in ["arm_l_up.r", "arm_l_lo.r", "wpn.r", "arm_r_up.r", "arm_r_lo.r", "chest.r", "head.r", "hip.y", "ik.leg_l.x"]:
				(tracks[k] as Array).append([end, 0.0, "io"])
			return add_tracks(idle_base(0.0, 1.0, 0.0), tracks, t)
		"hit":
			return _no_arrow(_wizard("hit", t, L))
		"death":
			# 後ろへ尻もちをついて倒れる
			return _no_arrow(add_tracks(idle_base(0.0, 1.0, 0.0), {
				"hip.x": [[0.0, 0.0], [0.1, -24.0, "o"], [0.5, -50.0, "io"]],
				"hip.y": [[0.0, 0.0], [0.1, 6.0, "o"], [0.5, 120.0, "i"]],
				"chest.r": [[0.0, 0.0], [0.1, -20.0, "o"], [0.5, -50.0, "i"]],
				"head.r": [[0.0, 0.0], [0.12, -18.0, "o"], [0.5, -10.0, "o"]],
				"arm_r_up.r": [[0.0, 0.0], [0.12, 40.0, "o"], [0.5, -30.0, "io"]],
				"arm_l_up.r": [[0.0, 0.0], [0.12, -40.0, "o"], [0.5, -70.0, "io"]],
				"wpn.r": [[0.0, 0.0], [0.5, 50.0, "i"]],
				"ik.leg_r.x": [[0.0, 0.0], [0.3, 30.0, "o"]],
			}, t))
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
