class_name EventLog
extends RefCounted
## イベント列のハッシュと JSON 変換（TECH_ARCH §3）。


static func hash(events: Array) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	for e: BattleEvent in events:
		ctx.update(JSON.stringify(e.to_dict(), "", false).to_utf8_buffer())
	return ctx.finish().hex_encode()


static func to_json(events: Array) -> Array:
	return events.map(func(e: BattleEvent) -> Dictionary: return e.to_dict())


static func from_json(a: Array) -> Array:
	return a.map(func(d: Dictionary) -> BattleEvent: return BattleEvent.from_dict(d))
