extends SceneTree
## Run a previous and a current private EXE against each other on loopback.

const Adapter := preload("res://Scripts/CoopLan.gd")
var adapter: Adapter
var message := ""

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 3 or args[0] not in ["host", "guest"]:
		quit(2)
		return
	var host := args[0] == "host"
	adapter = Adapter.new()
	adapter.name = "VersionPair"
	root.add_child(adapter)
	adapter.notice.connect(func(note: String): message = note)
	var port := int(args[1])
	var err := adapter.host("127.0.0.1", port, "兼容验收", "主持", 2, 0) if host else adapter.join("127.0.0.1", port, "来宾")
	print(args[0], " version=", ProjectSettings.get_setting("application/config/version"),
		" protocol=", adapter.protocol, " port=", port)
	if not err.is_empty():
		printerr(err)
		quit(1)
		return
	var marker := String(args[2])
	var until := Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < until:
		await create_timer(0.05).timeout
		if host and FileAccess.file_exists(marker):
			var count := int(adapter.session.seats.size())
			print("host seats=", count)
			quit(0 if count == 1 else 1)
			return
		if not host and not message.is_empty():
			print("guest notice=", message, " state=", adapter.state)
			if message == "合作协议版本不一致" and adapter.state == "disconnected":
				var receipt := FileAccess.open(marker, FileAccess.WRITE)
				if receipt != null:
					receipt.close()
					quit(0)
					return
			quit(1)
			return
	printerr("Timed out waiting for protocol rejection")
	quit(1)
