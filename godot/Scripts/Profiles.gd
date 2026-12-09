extends Node

const Store := preload("res://Scripts/ProfileStore.gd")
var store: Store

func _ready() -> void:
	store = Store.new()
