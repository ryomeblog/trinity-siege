class_name BattleSimulator
extends RefCounted
## 決定論の戦闘シミュレーター（DESIGN §4、IMPLEMENTATION_PLAN §3）。Node・描画に依存しない。
## 2026-11-29 改定：マス目の自由配置・橋を渡る自由移動・最寄りの建物を目標（レーンの制限なし）。

const RULES_CODE_VERSION := 4   # 4：交戦中は止まって押されない・射程内の対象を続ける（2026-12-01）
const NORMAL_TICKS := 1800
const SD_INTERVAL := 20
const SD_DAMAGE := 100
const MAX_TICKS := 2800
const MOVE_EVERY := 10
const HEAL_FOLLOW := 1500
const ENGAGED_WEIGHT := 4         # 交戦中のユニットの押し合いでの重さ（速度に掛ける）
const REACH_PAD := 1200          # 半径の最大＋余裕

var data: GameData
var input: BattleInput
var tick: int = 0
var units: Array = []          # Array[UnitState]（全員。死亡も残す）
var towers: Array = []         # [side*4 + i] -> TowerState
var side_units: Array = []     # [side] -> Array[UnitState]（生存のみ）
var events: Array = []
var destroyed: Array[int] = [0, 0]
var stats: Dictionary = {}
var sudden_start: int = -1
var finished: bool = false
var result: BattleResult
## カード詳細の使い方リプレイ専用（ui/unit_demo.gd）。タワーは撃たず、勝敗・サドンデスも判定しない。
## 通常の対戦では常に false（ルールには影響しない）。
var demo: bool = false
## demo のときもタワーに撃たせる（タワーと一緒に戦う使い方の紹介用）。
var demo_towers: bool = false
var _res: Array = []           # 予約（攻撃・回復）
var _ymin: Array = [0, 0]      # [side] -> 生存ユニットの y の最小（スナップショット）
var _ymax: Array = [0, 0]


func _init(d: GameData) -> void:
	data = d


func setup(inp: BattleInput) -> void:
	input = inp
	tick = 0
	units.clear()
	towers.clear()
	events.clear()
	stats.clear()
	destroyed = [0, 0]
	sudden_start = -1
	finished = false
	result = null
	side_units = [[], []]
	for side in 2:
		var leader := data.leader(inp.leader_ids[side])
		var ids := leader.tower_ids()
		for i in 4:
			var t := TowerState.new()
			t.side = side
			t.index = i
			t.num = 1000 + i
			t.uid = "%s_T%d" % ["A" if side == 0 else "B", i]
			t.def = data.tower(ids[i])
			t.lane = i if i < 3 else -1
			var p := BattleGeometry.tower_pos(side, i)
			t.x = p.x
			t.y = p.y
			t.hp = t.def.hp
			t.max_hp = t.def.hp
			towers.append(t)
	for side in 2:
		var num := 1
		var group := 0
		for pl: Placement in inp.placements[side]:
			var def := data.unit(pl.unit_id)
			for sub in def.count:
				var u := UnitState.new()
				u.side = side
				u.num = num
				u.uid = "%s%d" % ["A" if side == 0 else "B", num]
				num += 1
				u.def = def
				u.lane = -1
				u.group = group
				u.spawn_index = sub
				var pos := BattleGeometry.spawn_pos(side, pl.cx, pl.cy, def.footprint_w, def.footprint_h, sub, def.count)
				u.x = pos.x
				u.y = pos.y
				u.sx = u.x
				u.sy = u.y
				u.last_ex = u.x
				u.last_ey = u.y
				u.hp = def.hp
				u.max_hp = def.hp
				units.append(u)
				side_units[side].append(u)
				var ev := BattleEvent.make(0, &"spawn", u.uid, [], [], [u.x, u.y])
				ev.r = String(def.id)
				events.append(ev)
				stats[u.uid] = {"unit": String(def.id), "side": side, "group": group, "dmg": 0, "taken": 0, "heal": 0, "kills": 0, "death": -1}
			group += 1


func run() -> BattleResult:
	while step():
		pass
	return result


## 1 Tick 進める。終了したら false。
func step() -> bool:
	if finished:
		return false
	tick += 1
	_res.clear()
	# 1. スナップショット・クールダウン
	for u: UnitState in units:
		if not u.alive:
			continue
		u.sx = u.x
		u.sy = u.y
		if u.cd > 0:
			u.cd -= 1
		if u.skill_cd > 0:
			u.skill_cd -= 1
		u.tp_done = false
		if u.tp_left > 0:
			u.tp_left -= 1
			u.tp_done = u.tp_left == 0
		u.snap_tp = u.tp_left
	_update_bounds()
	for t: TowerState in towers:
		if t.alive and t.cd > 0:
			t.cd -= 1
	if sudden_start < 0:
		# 2〜4. 対象・移動・予約
		for u: UnitState in units:
			if u.alive:
				_act_unit(u)
		# 押し合いは 2 回解く（橋の上など 3 体以上が詰まる場所で、めり込みを半径の和の半分未満に保つ）
		_separate()
		if not demo or demo_towers:
			for t: TowerState in towers:
				if t.alive:
					_act_tower(t)
	elif (tick - sudden_start) % SD_INTERVAL == 0:
		for t: TowerState in towers:
			if t.alive:
				_add_res(null, t, SD_DAMAGE, false, 0, 0, true)
	# 5〜6. 適用・死亡
	var lost := _apply()
	# 7. 勝敗
	if not demo:
		_check_end(lost)
	# 8. 移動の記録
	if tick % MOVE_EVERY == 0 or finished:
		for u: UnitState in units:
			if u.alive and (u.x != u.last_ex or u.y != u.last_ey):
				events.append(BattleEvent.make(tick, &"move", u.uid, [], [], [u.x, u.y]))
				u.last_ex = u.x
				u.last_ey = u.y
	return not finished


# ---------------------------------------------------------------- units

func _update_bounds() -> void:
	for side in 2:
		var lo := 1 << 40
		var hi := -(1 << 40)
		for u: UnitState in side_units[side]:
			if u.sy < lo:
				lo = u.sy
			if u.sy > hi:
				hi = u.sy
		_ymin[side] = lo
		_ymax[side] = hi


## 陣営 side の生存ユニットが y ± reach にいる可能性があるか（走査の前に絞り込む）。
func _near_side(side: int, y: int, reach: int) -> bool:
	return y + reach >= int(_ymin[side]) and y - reach <= int(_ymax[side])


func _enemy_side(side: int) -> int:
	return 1 - side


## 最寄りの敵の建物（距離 → x の小さい方 → 番号）。
func _building_for(u: UnitState) -> TowerState:
	var es := _enemy_side(u.side)
	var best: TowerState = null
	var best_d := 0
	for i in 4:
		var t: TowerState = towers[es * 4 + i]
		if not t.alive:
			continue
		var d2 := Fx.dist2(u.sx, u.sy, t.x, t.y)
		if best == null or d2 < best_d or (d2 == best_d and (t.x < best.x or (t.x == best.x and t.index < best.index))):
			best = t
			best_d = d2
	return best


func _in_range(u: UnitState, tgt: Object, rng: int) -> bool:
	var dx: int
	var dy: int
	if tgt is UnitState:
		dx = u.x - tgt.sx
		dy = u.y - tgt.sy
	else:
		dx = u.x - tgt.x
		dy = u.y - tgt.y
	var lim: int = rng + u.def.radius + tgt.def.radius
	return dx * dx + dy * dy <= lim * lim


func _act_unit(u: UnitState) -> void:
	u.engaged = false
	if u.snap_tp > 0 or u.tp_left > 0:
		return
	if u.tp_done:
		_finish_teleport(u)
		return
	if u.def.target_mode == &"allies":
		_act_healer(u)
		return
	var es := _enemy_side(u.side)
	var t: Object = u.target
	# 射程内で攻撃している対象は、射程の外へ出るか倒れるまで続ける（建物も同じ）。ユニットは視界の内なら追う
	var keep: bool = (t is UnitState and t.targetable() and _in_sight(u, t)) \
		or (t is TowerState and t.alive and _in_range(u, t, u.def.range))
	if not keep:
		var e: UnitState = null
		if u.def.sight > 0 and _near_side(es, u.sy, u.def.sight + u.def.radius + REACH_PAD):
			e = TargetSelector.nearest(u, side_units[es], u.def.sight)
		u.target = e if e != null else _building_for(u)
	t = u.target
	if t == null:
		return
	# 奥義：転移（アサシン）
	if u.def.skill_id == &"shadow_strike" and u.skill_cd == 0 and t is UnitState:
		u.tp_left = maxi(1, u.def.teleport_ticks)
		u.tp_target = t
		events.append(BattleEvent.make(tick, &"tp_out", u.uid, [t.uid], [], [u.x, u.y]))
		return
	if not _in_range(u, t, u.def.range):
		if t is TowerState:
			_move_toward(u, t.x, t.y)
		else:
			_move_toward(u, t.sx, t.sy)
	if _in_range(u, t, u.def.range):
		u.engaged = true
		if u.cd == 0:
			_reserve_attack(u, t)


func _in_sight(u: UnitState, t: UnitState) -> bool:
	return Fx.in_range(u.sx, u.sy, u.def.radius, t.sx, t.sy, t.def.radius, u.def.sight)


func _act_healer(u: UnitState) -> void:
	var allies: Array = side_units[u.side]
	var best: UnitState = null
	var best_ratio := 0
	var best_d := 0
	for a: UnitState in allies:
		if a == u or not a.targetable() or a.hp >= a.max_hp:
			continue
		if not _in_sight(u, a):
			continue
		var ratio: int = a.hp * 1000 / a.max_hp
		var d2 := Fx.dist2(u.sx, u.sy, a.sx, a.sy)
		if best == null or ratio < best_ratio or (ratio == best_ratio and TargetSelector.better(d2, a, best_d, best)):
			best = a
			best_ratio = ratio
			best_d = d2
	# 回復していた相手が射程内にいて、ほかに負傷者がいなければ、その場で止まって見守る（前へ出ない）
	var cur: UnitState = u.target as UnitState if u.target is UnitState else null
	if best == null and cur != null and cur != u and cur.targetable() and _in_range(u, cur, u.def.range):
		u.engaged = true
		return
	u.target = best
	if best != null:
		if not _in_range(u, best, u.def.range):
			_move_toward(u, best.sx, best.sy, false)
		else:
			u.engaged = true
			if u.cd == 0:
				_add_res(u, best, u.def.heal, true, 0, 0, false)
				u.cd = u.def.interval_ticks
				events.append(BattleEvent.make(tick, &"atk", u.uid, [best.uid]))
		return
	# 対象なし：最も前にいる味方（ヒーラー以外を優先）の 1.5 タイル後方へ
	var front: UnitState = null
	for pass_i in 2:
		for a: UnitState in allies:
			if a == u or not a.alive:
				continue
			if pass_i == 0 and a.def.target_mode == &"allies":
				continue
			if front == null or _ahead(a, front, u.side):
				front = a
		if front != null:
			break
	if front == null:
		return
	var gy: int = front.sy - HEAL_FOLLOW if u.side == 0 else front.sy + HEAL_FOLLOW
	_move_toward(u, front.sx, gy, false)


## a が b より前（自陣基準 y が大きい。同じなら x の小さい方 → 番号）。
func _ahead(a: UnitState, b: UnitState, side: int) -> bool:
	var ya := BattleGeometry.rel_y(a.sy, side)
	var yb := BattleGeometry.rel_y(b.sy, side)
	if ya != yb:
		return ya > yb
	if a.sx != b.sx:
		return a.sx < b.sx
	return a.num < b.num


func _finish_teleport(u: UnitState) -> void:
	var t: UnitState = u.tp_target
	u.tp_target = null
	u.skill_cd = u.def.skill_cooldown_ticks
	if t != null and t.targetable():
		var fwd: int = 1 if u.side == 0 else -1
		var p := BattleGeometry.place_point(t.sx, t.sy + fwd * (u.def.behind_offset + t.def.radius + u.def.radius), t.sy)
		u.x = p.x
		u.y = p.y
		u.target = t
		events.append(BattleEvent.make(tick, &"tp_in", u.uid, [t.uid], [], [u.x, u.y]))
		_add_res(u, t, DamageCalc.base(u.def.skill_atk, t.def.resist(u.def.damage_type)), false, 0, 1, false)
		u.cd = u.def.interval_ticks
		var ev := BattleEvent.make(tick, &"atk", u.uid, [t.uid])
		ev.sk = 1
		events.append(ev)
	else:
		u.target = null
		events.append(BattleEvent.make(tick, &"tp_in", u.uid, [], [], [u.x, u.y]))


func _target_resist(t: Object, dt: StringName) -> int:
	return t.def.resist(dt) if t is UnitState else 0


func _reserve_attack(u: UnitState, t: Object) -> void:
	var dt := u.def.damage_type
	var es := _enemy_side(u.side)
	var tgts: Array = []
	match u.def.skill_id:
		&"splash":
			tgts.append(t)
			var cx: int = t.sx if t is UnitState else t.x
			var cy: int = t.sy if t is UnitState else t.y
			var r2 := u.def.splash_radius * u.def.splash_radius
			if _near_side(es, cy, u.def.splash_radius + REACH_PAD):
				for e: UnitState in side_units[es]:
					if e != t and e.targetable() and Fx.dist2(cx, cy, e.sx, e.sy) <= r2:
						tgts.append(e)
		&"triple_shot":
			var cands: Array = []
			if _near_side(es, u.y, u.def.range + u.def.radius + REACH_PAD):
				for e: UnitState in side_units[es]:
					if e.targetable() and _in_range(u, e, u.def.range):
						cands.append(e)
			cands.sort_custom(func(a: UnitState, b: UnitState) -> bool:
				return TargetSelector.better(Fx.dist2(u.x, u.y, a.sx, a.sy), a, Fx.dist2(u.x, u.y, b.sx, b.sy), b))
			var n := mini(3, cands.size())
			var alloc: Array = []
			if n == 3:
				alloc = [cands[0], cands[1], cands[2]]
			elif n == 2:
				alloc = [cands[0], cands[0], cands[1]]
			elif n == 1:
				alloc = [cands[0], cands[0], cands[0]]
			elif t is TowerState:
				alloc = [t, t, t]
			else:
				return
			for k in alloc.size():
				var a: Object = alloc[k]
				_add_res(u, a, DamageCalc.base(u.def.atk, _target_resist(a, dt)), false, k, 0, false)
			u.cd = u.def.interval_ticks
			events.append(BattleEvent.make(tick, &"atk", u.uid, _uids(alloc)))
			return
		_:
			tgts.append(t)
	for a: Object in tgts:
		_add_res(u, a, DamageCalc.base(u.def.atk, _target_resist(a, dt)), false, 0, 0, false)
	u.cd = u.def.interval_ticks
	events.append(BattleEvent.make(tick, &"atk", u.uid, _uids(tgts)))


func _uids(a: Array) -> Array:
	var out: Array = []
	for o in a:
		out.append(o.uid)
	return out


## ユニット同士の押し合い（DESIGN §4.4）。重なっている組ごとに、相手の移動速度の比で押し離す量を決め、
## 全組ぶんを集計してから同時に適用する（処理順に依存しない・陣営を入れ替えても鏡映になる）。
## 戻り値：この回で見つかった最大のめり込み（半径の和に対する %）。
func _separate() -> int:
	var list: Array = []
	var max_r := 0
	for u: UnitState in units:
		if not u.alive or u.snap_tp > 0 or u.tp_left > 0:
			continue
		list.append(u)
		max_r = maxi(max_r, u.def.radius)
	var n := list.size()
	if n < 2:
		return 0
	var worst := 0
	# 位置・半径・重さを配列に写してから調べる（プロパティ参照を減らす。結果は同じ）
	var xs := PackedInt64Array()
	var ys := PackedInt64Array()
	var rs := PackedInt64Array()
	var ws := PackedInt64Array()
	var eg := PackedByteArray()
	var vx := PackedInt64Array()   # この Tick の移動（押し合いの前）
	var vy := PackedInt64Array()
	var sd := PackedInt64Array()
	var nm := PackedInt64Array()
	xs.resize(n)
	ys.resize(n)
	rs.resize(n)
	ws.resize(n)
	eg.resize(n)
	vx.resize(n)
	vy.resize(n)
	sd.resize(n)
	nm.resize(n)
	for i in n:
		var u: UnitState = list[i]
		xs[i] = u.x
		ys[i] = u.y
		rs[i] = u.def.radius
		ws[i] = maxi(1, u.def.speed)
		eg[i] = 1 if u.engaged else 0
		vx[i] = u.x - u.sx
		vy[i] = u.y - u.sy
		sd[i] = u.side
		nm[i] = u.num
	# x で並べ、x の差が「半径の和の最大」未満の組だけを調べる（並べ替えは組の判定に影響しない）
	var order := PackedInt64Array()
	order.resize(n)
	for i in n:
		order[i] = (xs[i] + SEP_ORIGIN) * 1024 + i
	order.sort()
	var span: int = max_r * 2
	var disp := PackedInt64Array()
	disp.resize(n * 2)
	for oi in n:
		var i: int = order[oi] % 1024
		var ax: int = xs[i]
		var ay: int = ys[i]
		var ar: int = rs[i]
		for oj in range(oi + 1, n):
			var j: int = order[oj] % 1024
			var dx: int = ax - xs[j]
			if -dx >= span:
				break
			var lim: int = ar + rs[j]
			var dy: int = ay - ys[j]
			if dy >= lim or -dy >= lim:
				continue
			var d2: int = dx * dx + dy * dy
			if d2 >= lim * lim:
				continue
			var d: int = Fx.isqrt(d2)
			var overlap: int = lim - d
			worst = maxi(worst, overlap * 100 / lim)
			if d == 0:
				# 中心が一致：別陣営は各自の自陣側へ、同陣営は番号の小さい方を -x 側へ
				if sd[i] != sd[j]:
					dx = 0
					dy = -1000 if sd[i] == 0 else 1000
				else:
					dx = -1000 if nm[i] < nm[j] else 1000
					dy = 0
				d = 1000
			var sa: int = ws[i]
			var sb: int = ws[j]
			# 交戦中（攻撃・回復中）のユニットは味方に押されにくい（ENGAGED_WEIGHT 倍の重さ。後ろの味方に前へ押し出されない）。
			# 敵とは通常の速度の比で押し合う（ナイトは立ちはだかる敵を押して進む）
			if sd[i] == sd[j]:
				if eg[i] == 1:
					sa *= ENGAGED_WEIGHT
				if eg[j] == 1:
					sb *= ENGAGED_WEIGHT
			# 1 回で詰まりを解ききれるよう 25% 多めに押す（過緩和）
			var push: int = overlap * 5 / 4
			var pa: int = push * sb / (sa + sb)
			var pb: int = push * sa / (sa + sb)
			var ax2: int = dx * pa / d
			var ay2: int = dy * pa / d
			var bx2: int = -dx * pb / d
			var by2: int = -dy * pb / d
			if sd[i] != sd[j]:
				# 敵どうし（ルール 4）：正面からぶつかり合うときだけ速度の比で押し合う。
				# 片方だけが動いている（相手は攻撃中などで止まっている）なら、動いている側は押し戻されず、
				# 進む向きの横へ互いによけて（半分ずつ）抜ける。両方動いていて向きが違うなら、互いに後ろへは押さない
				var ma := vx[i] != 0 or vy[i] != 0
				var mb := vx[j] != 0 or vy[j] != 0
				if ma != mb:
					var m: int = i if ma else j
					var o: int = j if ma else i
					var lat := _side_push(vx[m], vy[m], xs[o] - xs[m], ys[o] - ys[m], xs[o], push)
					# 横へのよけは半分ずつ（止まっている側だけを押すと、群れが橋の縁に押し込まれて詰まる）
					var hx: int = lat.x / 2
					var hy: int = lat.y / 2
					if ma:
						ax2 = -hx
						ay2 = -hy
						bx2 = lat.x - hx
						by2 = lat.y - hy
					else:
						bx2 = -hx
						by2 = -hy
						ax2 = lat.x - hx
						ay2 = lat.y - hy
				elif ma and not _head_on(vx[i], vy[i], vx[j], vy[j]):
					var na := _no_back(ax2, ay2, vx[i], vy[i])
					var nb := _no_back(bx2, by2, vx[j], vy[j])
					ax2 = na.x
					ay2 = na.y
					bx2 = nb.x
					by2 = nb.y
			disp[i * 2] += ax2
			disp[i * 2 + 1] += ay2
			disp[j * 2] += bx2
			disp[j * 2 + 1] += by2
	for i in list.size():
		var mx: int = disp[i * 2]
		var my: int = disp[i * 2 + 1]
		if mx == 0 and my == 0:
			continue
		var u: UnitState = list[i]
		var c := BattleGeometry.constrain(u.x, u.y, u.x + mx, u.y + my)
		var p := _push_out_of_buildings(u, c.x, c.y)
		u.x = p.x
		u.y = p.y
	return worst


const SEP_ORIGIN := 20000
const HEAD_ON_TAN := 577          # 正面衝突とみなす角度（±30°、tan×1000）


## 動いている側（速度 vx,vy）が、止まっている相手（相対位置 rx,ry、絶対 x = ox）を横へ押しのける量。
## 相手が進路のどちら側にいるかで向きを決め、ちょうど真正面なら盤面の中央から外側（x ≥ 0 は +x 側）へ。
static func _side_push(vx: int, vy: int, rx: int, ry: int, ox: int, push: int) -> Vector2i:
	var px: int = -vy
	var py: int = vx
	var side: int = rx * px + ry * py
	if side == 0:
		side = 1 if (px > 0 or (px == 0 and py > 0)) == (ox >= 0) else -1
	if side < 0:
		px = -px
		py = -py
	var l: int = Fx.isqrt(px * px + py * py)
	if l == 0:
		return Vector2i.ZERO
	return Vector2i(px * push / l, py * push / l)


## 2 体の移動が正面からぶつかる向き（逆向きで、なす角が 180° ± 30° 以内）か。
static func _head_on(ax: int, ay: int, bx: int, by: int) -> bool:
	var dot: int = ax * bx + ay * by
	if dot >= 0:
		return false
	var cross: int = ax * by - ay * bx
	return absi(cross) * 1000 <= -dot * HEAD_ON_TAN


## 押し量 (px,py) から、自分の進む向き (vx,vy) と逆向きの成分を取り除く（後ろへは押されない）。
static func _no_back(px: int, py: int, vx: int, vy: int) -> Vector2i:
	var dot: int = px * vx + py * vy
	if dot >= 0:
		return Vector2i(px, py)
	var vv: int = vx * vx + vy * vy
	return Vector2i(px - vx * dot / vv, py - vy * dot / vv)        # 並べ替えのキーを正にするための底上げ


## 建物にめり込んだ点を建物の外周まで押し出す（建物は動かない）。
func _push_out_of_buildings(u: UnitState, x: int, y: int) -> Vector2i:
	for t: TowerState in towers:
		if not t.alive:
			continue
		var lim := u.def.radius + t.def.radius
		var dx: int = x - t.x
		var dy: int = y - t.y
		var d2: int = dx * dx + dy * dy
		if d2 >= lim * lim:
			continue
		var d: int = Fx.isqrt(d2)
		if d == 0:
			dx = 0
			dy = 1000 if u.side == 0 else -1000
			d = 1000
		x = t.x + dx * lim / d
		y = t.y + dy * lim / d
	return Vector2i(x, y)


## (nx,ny) へ動くと近づいてしまう建物（敵味方とも）。なければ null。
func _blocking_building(u: UnitState, nx: int, ny: int) -> TowerState:
	for t: TowerState in towers:
		if not t.alive:
			continue
		var lim := u.def.radius + t.def.radius
		var nd := Fx.dist2(nx, ny, t.x, t.y)
		if nd < lim * lim and nd < Fx.dist2(u.x, u.y, t.x, t.y):
			return t
	return null


## (gx,gy) へ向かって 1 Tick 分動く（川は橋で渡り、建物は接線方向へすり抜ける）。
func _move_toward(u: UnitState, gx: int, gy: int, collide: bool = true) -> void:
	var step := u.def.speed
	if step <= 0:
		return
	var w := BattleGeometry.next_waypoint(u.x, u.y, gx, gy)
	var dx := w.x - u.x
	var dy := w.y - u.y
	var d := Fx.isqrt(dx * dx + dy * dy)
	if d == 0:
		return
	# ユニット同士の衝突は移動のあとの押し合い（_separate）で解く（DESIGN §4.4）
	var n := _step_point(u, dx, dy, d, step)
	var b := _blocking_building(u, n.x, n.y)
	if b != null:
		# 建物の接線方向（目標に近い側）へすり抜ける
		var vx: int = u.x - b.x
		var vy: int = u.y - b.y
		var t1x: int = -vy
		var t1y: int = vx
		var dot1: int = t1x * dx + t1y * dy
		if dot1 < 0 or (dot1 == 0 and t1x > 0):
			t1x = vy
			t1y = -vx
		var tl := Fx.isqrt(t1x * t1x + t1y * t1y)
		if tl == 0:
			return
		n = _step_point(u, t1x, t1y, tl, step)
		if _blocking_building(u, n.x, n.y) != null:
			return
	u.x = n.x
	u.y = n.y


func _step_point(u: UnitState, dx: int, dy: int, d: int, step: int) -> Vector2i:
	var nx: int
	var ny: int
	if d <= step:
		nx = u.x + dx
		ny = u.y + dy
	else:
		nx = u.x + dx * step / d
		ny = u.y + dy * step / d
	return BattleGeometry.constrain(u.x, u.y, nx, ny)


# ---------------------------------------------------------------- towers

func _act_tower(t: TowerState) -> void:
	var es := _enemy_side(t.side)
	var cur := t.target
	if cur == null or not cur.targetable() or not _tower_reach(t, cur):
		t.target = null
		var best: UnitState = null
		var best_d := 0
		if _near_side(es, t.y, t.def.range + t.def.radius + REACH_PAD):
			for e: UnitState in side_units[es]:
				if not e.targetable() or not _tower_reach(t, e):
					continue
				var d2 := Fx.dist2(t.x, t.y, e.sx, e.sy)
				if best == null or TargetSelector.better(d2, e, best_d, best):
					best = e
					best_d = d2
		t.target = best
	if t.target != null and t.cd == 0:
		var e: UnitState = t.target
		_add_res(t, e, DamageCalc.base(t.def.atk, e.def.resist(t.def.damage_type)), false, 0, 0, false)
		t.cd = t.def.interval_ticks
		events.append(BattleEvent.make(tick, &"atk", t.uid, [e.uid]))


func _tower_reach(t: TowerState, e: UnitState) -> bool:
	return Fx.in_range(t.x, t.y, t.def.radius, e.sx, e.sy, e.def.radius, t.def.range)


# ---------------------------------------------------------------- apply

## 予約を追加。並び順キー：攻撃元番号 → 攻撃元陣営 → 対象番号 → 対象陣営 → 矢番号（陣営に依存しない順序）。
func _add_res(src: Object, tgt: Object, amt: int, is_heal: bool, k: int, sk: int, fixed: bool) -> void:
	var sn: int = 0 if src == null else int(src.num)
	var ss: int = 0 if src == null else int(src.side) + 1
	var key: int = ((((sn * 3 + ss) * 2048 + int(tgt.num)) * 2 + int(tgt.side)) * 4 + k)
	_res.append([key, src, tgt, amt, is_heal, k, sk, fixed])


## 予約を同時に適用。破壊された陣営のフラグ [side0, side1] を返す。
func _apply() -> Array:
	var lost := [false, false]
	if _res.is_empty():
		return lost
	var order := PackedInt64Array()
	order.resize(_res.size())
	for i in _res.size():
		order[i] = int(_res[i][0]) * 4096 + i
	order.sort()
	var dmg := {}      # target -> total damage
	var heal := {}
	var top := {}      # target -> [src, amount]（撃破の記録用）
	var g_src := ""
	var g_kind := &""
	var g_sk := 0
	var g_tg: Array = []
	var g_v: Array = []
	for o in order:
		var r: Array = _res[o % 4096]
		var src: Object = r[1]
		var tgt: Object = r[2]
		var amount: int = r[3]
		var is_heal: bool = r[4]
		if is_heal:
			heal[tgt] = int(heal.get(tgt, 0)) + amount
		elif r[7]:
			dmg[tgt] = int(dmg.get(tgt, 0)) + amount
		else:
			amount = DamageCalc.roll(amount, input.seed, tick, int(src.num), int(tgt.num), int(r[5]))
			dmg[tgt] = int(dmg.get(tgt, 0)) + amount
			var cur: Array = top.get(tgt, [])
			if cur.is_empty() or amount > int(cur[1]):
				top[tgt] = [src, amount]
		if not is_heal and tgt is UnitState:
			var ts: Dictionary = stats[tgt.uid]
			ts["taken"] = int(ts["taken"]) + amount
		var src_uid: String = "SD" if src == null else String(src.uid)
		var kind: StringName = &"heal" if is_heal else &"hit"
		if src_uid != g_src or kind != g_kind:
			if g_src != "":
				var ev := BattleEvent.make(tick, g_kind, g_src, g_tg, g_v)
				ev.sk = g_sk
				events.append(ev)
			g_src = src_uid
			g_kind = kind
			g_sk = int(r[6])
			g_tg = []
			g_v = []
		g_tg.append(tgt.uid)
		g_v.append(amount)
		if src is UnitState:
			var st: Dictionary = stats[src_uid]
			if is_heal:
				st["heal"] = int(st["heal"]) + amount
			else:
				st["dmg"] = int(st["dmg"]) + amount
	if g_src != "":
		var ev2 := BattleEvent.make(tick, g_kind, g_src, g_tg, g_v)
		ev2.sk = g_sk
		events.append(ev2)
	# 同時に適用（uid 順）
	var touched: Array = dmg.keys()
	for o in heal:
		if not dmg.has(o):
			touched.append(o)
	if touched.size() > 1:
		touched.sort_custom(func(a: Object, b: Object) -> bool: return a.uid < b.uid)
	var dead_units: Array = []
	for o: Object in touched:
		o.hp = mini(o.max_hp, o.hp - int(dmg.get(o, 0)) + int(heal.get(o, 0)))
		if o.hp <= 0 and o.alive:
			o.hp = 0
			o.alive = false
			var killer: Array = top.get(o, [])
			if not killer.is_empty() and killer[0] is UnitState:
				var ks: Dictionary = stats[killer[0].uid]
				ks["kills"] = int(ks["kills"]) + 1
			if o is TowerState:
				destroyed[1 - o.side] += 1
				lost[o.side] = true
				events.append(BattleEvent.make(tick, &"tower_down", o.uid))
			else:
				dead_units.append(o)
				stats[o.uid]["death"] = tick
				events.append(BattleEvent.make(tick, &"die", o.uid))
	for u: UnitState in dead_units:
		side_units[u.side].erase(u)
	return lost


# ---------------------------------------------------------------- end

func _has_attackers(side: int) -> bool:
	for u: UnitState in side_units[side]:
		if u.alive and u.def.can_attack():
			return true
	return false


func _check_end(lost: Array) -> void:
	if sudden_start >= 0:
		if lost[0] and lost[1]:
			_finish(-1, &"draw")
		elif lost[0]:
			_finish(1, &"sudden")
		elif lost[1]:
			_finish(0, &"sudden")
		elif tick >= MAX_TICKS:
			_finish(-1, &"draw")
		return
	var m0: bool = not towers[3].alive
	var m1: bool = not towers[7].alive
	if m0 and m1:
		_finish(-1, &"draw")
		return
	if m0 or m1:
		_finish(1 if m0 else 0, &"main")
		return
	if tick >= NORMAL_TICKS or (not _has_attackers(0) and not _has_attackers(1)):
		if destroyed[0] != destroyed[1]:
			_finish(0 if destroyed[0] > destroyed[1] else 1, &"towers")
		else:
			sudden_start = tick
			events.append(BattleEvent.make(tick, &"sudden"))


func _finish(winner: int, reason: StringName) -> void:
	finished = true
	var ev := BattleEvent.make(tick, &"end", "", [], [winner])
	ev.r = String(reason)
	events.append(ev)
	result = BattleResult.new()
	result.winner = winner
	result.reason = reason
	result.destroyed = [destroyed[0], destroyed[1]]
	result.tower_hp = [[], []]
	for t: TowerState in towers:
		result.tower_hp[t.side].append(maxi(0, t.hp))
	result.ticks = tick
	result.events = events
	result.events_hash = EventLog.hash(events)
	result.stats = stats
	for u: UnitState in units:
		u.target = null
		u.tp_target = null
	for tw: TowerState in towers:
		tw.target = null
