extends Node2D

const JOIN_TIMEOUT := 4.0
const JOIN_FAILED_MESSAGE := "Could not connect to host."

var lobby_scene = "res://scenes/lobby/lobby.tscn"
@onready var ip = $LineEdit
@onready var status_label = $StatusLabel

var _join_pending := false
var _join_attempt := 0

func _set_join_ui_enabled(enabled: bool) -> void:
	$Coop/CHost.disabled = not enabled
	$Coop/CJoin.disabled = not enabled
	$Versus/VHost.disabled = not enabled
	$Versus/VJoin.disabled = not enabled

func _disconnect_join_signals() -> void:
	if multiplayer.connected_to_server.is_connected(_on_join_connected):
		multiplayer.connected_to_server.disconnect(_on_join_connected)
	if multiplayer.connection_failed.is_connected(_on_join_failed):
		multiplayer.connection_failed.disconnect(_on_join_failed)

func _on_c_host_pressed() -> void:
	if _join_pending:
		return
	MULT_UTILS.is_hosting = true
	MULT_UTILS.is_coop = true
	status_label.text = ""
	UTILS.change_to_scene(lobby_scene)


func _on_c_join_pressed() -> void:
	_start_join(true)


func _start_join(coop: bool) -> void:
	if _join_pending:
		return
	MULT_UTILS.is_hosting = false
	MULT_UTILS.is_coop = coop
	if ip.text != "":
		MULT_UTILS.ip_target = ip.text

	MULT_UTILS.cleanup_session()
	_set_join_ui_enabled(false)
	status_label.text = "Connecting..."

	var peer = ENetMultiplayerPeer.new()
	var error = peer.create_client(MULT_UTILS.ip_target, MULT_UTILS.port)
	if error != OK:
		status_label.text = JOIN_FAILED_MESSAGE
		_set_join_ui_enabled(true)
		return

	multiplayer.multiplayer_peer = peer
	_join_pending = true
	_join_attempt += 1
	multiplayer.connected_to_server.connect(_on_join_connected, CONNECT_ONE_SHOT)
	multiplayer.connection_failed.connect(_on_join_failed, CONNECT_ONE_SHOT)
	get_tree().create_timer(JOIN_TIMEOUT).timeout.connect(_on_join_timeout.bind(_join_attempt))


func _on_join_connected() -> void:
	if not _join_pending:
		return
	_join_pending = false
	_disconnect_join_signals()
	MULT_UTILS.client_preconnected = true
	status_label.text = ""
	UTILS.change_to_scene(lobby_scene)


func _on_join_failed() -> void:
	_fail_join()


func _on_join_timeout(attempt: int) -> void:
	if not _join_pending or attempt != _join_attempt:
		return
	_fail_join()


func _fail_join() -> void:
	if not _join_pending:
		return
	_join_pending = false
	_disconnect_join_signals()
	MULT_UTILS.cleanup_session()
	status_label.text = JOIN_FAILED_MESSAGE
	_set_join_ui_enabled(true)


func _on_v_host_pressed() -> void:
	if _join_pending:
		return
	MULT_UTILS.is_hosting = true
	MULT_UTILS.is_coop = false
	status_label.text = ""
	UTILS.change_to_scene(lobby_scene)


func _on_v_join_pressed() -> void:
	_start_join(false)
