class_name RankPoints
extends RefCounted
## ランクポイント（DESIGN §1.3）。result：0 勝ち／1 負け／-1 引分。


static func delta(rules: Dictionary, band: StringName, result: int) -> int:
	var rp: Dictionary = rules.get("rankPoints", {"win": 150, "draw": 20, "lose": -80, "noLossBands": ["beginner"]})
	if result == 0:
		return int(rp["win"])
	if result == -1:
		return int(rp["draw"])
	if String(band) in Array(rp.get("noLossBands", [])):
		return 0
	return int(rp["lose"])


static func apply(rp: int, d: int) -> int:
	return maxi(0, rp + d)
