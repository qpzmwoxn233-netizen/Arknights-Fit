extends SceneTree

func _initialize() -> void:
	var path := "res://Tests/LongspringCampaign.gd" if OS.has_feature("editor") else "res://PrivateQA/LongspringCampaign.gd"
	root.add_child.call_deferred(load(path).new())
