extends Node
## 起動時にゲームデータを読み込む。validate() が空でなければエラーを表示して終了する。

var data: GameData


func _enter_tree() -> void:
	data = GameData.load_default()
	var errs := data.validate()
	if not errs.is_empty():
		push_error("ゲームデータに問題があります：\n" + "\n".join(errs))
		OS.alert("ゲームデータに問題があります。\n" + "\n".join(errs), "Trinity Siege")
		get_tree().quit(1)


func t(key: String, args: Array = []) -> String:
	return data.text(key, args)
