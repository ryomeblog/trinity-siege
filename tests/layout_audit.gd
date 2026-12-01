class_name LayoutAudit
extends RefCounted
## UI の崩れの検出（テスト用）。ヘッドレスでフレームを回さずに、コンテナの並べ替えを同期で済ませてから調べる。
## 検出するもの：
##  - はみ出し：切り抜く祖先（ScrollContainer・clip_contents）の外へ部品が出ている（枠が欠けて見える原因）。
##    ScrollContainer は縦スクロールできる向きのはみ出しは許す。
##  - 押し広げ：アンカー・オフセットで決めた大きさより、中身の最小サイズで大きくなった部品（パネルが枠の外へ伸びる）。
##  - 押しつぶし：コンテナの子が最小サイズより小さい（文字や枠が重なる原因）。
##  - 重なり：Box・Grid コンテナの兄弟同士の矩形が重なっている。

const TOL := 1.0


## コンテナの並べ替えを同期で何度か流す（フレームを待てないテストランナー用）。
static func settle(root: Node, passes: int = 6) -> void:
	for _i in passes:
		_sort_all(root)


static func _sort_all(n: Node) -> void:
	if n is Container:
		(n as Container).notification(Container.NOTIFICATION_SORT_CHILDREN)
	for c in n.get_children():
		_sort_all(c)


## 問題の一覧（空なら崩れなし）。root からの相対パスと内容を返す。
static func issues(root: Control) -> Array[String]:
	var out: Array[String] = []
	_walk(root, root, out)
	return out


static func _walk(root: Control, n: Node, out: Array[String]) -> void:
	for c in n.get_children():
		if not (c is Control):
			continue
		var cc := c as Control
		if not cc.visible:
			continue
		_check_one(root, cc, out)
		if not (cc is SubViewportContainer):   # 3D の再生枠の中は別の座標系
			_walk(root, cc, out)


static func _check_one(root: Control, c: Control, out: Array[String]) -> void:
	var r := c.get_global_rect()
	if r.size.x <= 0.5 or r.size.y <= 0.5:
		return
	var name := str(root.get_path_to(c))
	# はみ出し
	var clip := _clip_ancestor(c, root)
	if clip:
		var cr := clip.get_global_rect()
		if clip is ScrollContainer:
			# 出ているスクロールバーの下に隠れる分も「欠け」とみなす
			var vb := (clip as ScrollContainer).get_v_scroll_bar()
			if vb.visible:
				cr.size.x -= vb.size.x
			var hb := (clip as ScrollContainer).get_h_scroll_bar()
			if hb.visible:
				cr.size.y -= hb.size.y
		var allow_v := clip is ScrollContainer and (clip as ScrollContainer).vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED
		var allow_h := clip is ScrollContainer and (clip as ScrollContainer).horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED
		if not allow_h and (r.position.x < cr.position.x - TOL or r.end.x > cr.end.x + TOL):
			out.append("%s sticks out horizontally (x %.0f..%.0f, visible %.0f..%.0f)" % [name, r.position.x, r.end.x, cr.position.x, cr.end.x])
		if not allow_v and (r.position.y < cr.position.y - TOL or r.end.y > cr.end.y + TOL):
			out.append("%s sticks out vertically (y %.0f..%.0f, visible %.0f..%.0f)" % [name, r.position.y, r.end.y, cr.position.y, cr.end.y])
	# 中身に押し広げられた（アンカーで決めた幅・高さより大きい）：右パネルが画面や枠の外へ伸びる原因
	var par := c.get_parent()
	if par is Control and not (par is Container):
		var ps := (par as Control).size
		var want := Vector2(ps.x * (c.anchor_right - c.anchor_left) + c.offset_right - c.offset_left,
			ps.y * (c.anchor_bottom - c.anchor_top) + c.offset_bottom - c.offset_top)
		# 実際の大きさは次のフレームで最小サイズまで広がるので、最小サイズでも比べる
		var got := c.size.max(c.get_combined_minimum_size())
		if want.x > 0.0 and got.x > want.x + TOL:
			out.append("%s (%s) grew wider than its anchors (%.0f > %.0f)%s" % [name, c.get_class(), got.x, want.x, _widest(c)])
		if want.y > 0.0 and got.y > want.y + TOL:
			out.append("%s grew taller than its anchors (%.0f > %.0f)" % [name, got.y, want.y])
	# 押しつぶし
	var p := c.get_parent()
	if p is Container and not (p is ScrollContainer):
		var ms := c.get_combined_minimum_size()
		if c.size.x + TOL < ms.x or c.size.y + TOL < ms.y:
			out.append("%s squeezed (%.0f×%.0f < min %.0f×%.0f)" % [name, c.size.x, c.size.y, ms.x, ms.y])
	# 兄弟の重なり（Box・Grid）
	if p is BoxContainer or p is GridContainer:
		# 負の間隔（文字を詰める意図）ぶんの重なりは許す
		var sep := 0
		if p is BoxContainer:
			sep = (p as Control).get_theme_constant("separation")
		else:
			sep = mini((p as Control).get_theme_constant("h_separation"), (p as Control).get_theme_constant("v_separation"))
		var tol := TOL + maxf(0.0, -float(sep))
		for s in p.get_children():
			if s == c:
				break
			if s is Control and (s as Control).visible:
				var sr := (s as Control).get_global_rect().grow(-tol / 2.0)
				if sr.size.x > 0 and sr.size.y > 0 and sr.intersects(r.grow(-tol / 2.0)):
					out.append("%s overlaps %s" % [name, str(root.get_path_to(s))])


static func _clip_ancestor(c: Control, root: Control) -> Control:
	var n := c.get_parent()
	while n != null:
		if n is ScrollContainer or (n is Control and (n as Control).clip_contents):
			return n as Control
		if n == root:
			return null
		n = n.get_parent()
	return null


## いちばん幅を取っている子孫をたどって示す（原因の手がかり）。
static func _widest(c: Control) -> String:
	var path := ""
	var cur: Control = c
	for _i in 8:
		var best: Control = null
		for ch in cur.get_children():
			if ch is Control and (ch as Control).visible:
				if best == null or (ch as Control).get_combined_minimum_size().x > best.get_combined_minimum_size().x:
					best = ch
		if best == null:
			break
		cur = best
		var txt := ""
		if cur is Label:
			txt = " '" + (cur as Label).text.substr(0, 16) + "'"
		path += " > %s %.0f%s" % [cur.get_class(), cur.get_combined_minimum_size().x, txt]
	return " widest:" + path
