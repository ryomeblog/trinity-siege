class_name LineupPicker
extends RefCounted
## 通常対戦の相手選び（DESIGN §1.1）：自分の帯 → 1 つ下 → 1 つ上 → 全体。直近 3 戦の相手は除く。


static func candidates(data: GameData, rp: int, recent: Array, use_exclusion: bool) -> Array:
	var bands := data.band_ids()
	var own := bands.find(data.band_of(rp))
	var order: Array = [own, own - 1, own + 1]
	var last3: Array = recent.slice(0, 3).map(func(x) -> String: return String(x))
	for bi in order:
		if bi < 0 or bi >= bands.size():
			continue
		var list: Array = data.lineups_in_band(bands[bi]).filter(func(l: LineupDef) -> bool:
			return not use_exclusion or not last3.has(String(l.id)))
		if not list.is_empty():
			return list
	var all: Array = data.lineups.keys()
	all.sort()
	var out: Array = []
	for id in all:
		if not use_exclusion or not last3.has(String(id)):
			out.append(data.lineups[id])
	return out


static func pick(data: GameData, rp: int, recent: Array, rng: RandomNumberGenerator) -> LineupDef:
	var list := candidates(data, rp, recent, true)
	if list.is_empty():
		list = candidates(data, rp, recent, false)
	if list.is_empty():
		return null
	return list[rng.randi_range(0, list.size() - 1)]
