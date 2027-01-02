extends Node2D

@onready var public_switch = $CheckButton
@onready var start_button = $StartButton
@onready var team1_container = $HBoxContainer/Team1
@onready var team2_container = $HBoxContainer/Team2
@onready var team1_label = $Header/Label
@onready var team2_label = $Header/Label2
@onready var confirm_button = $ConfirmButton

var mult_select_scene = "res://scenes/mult_select/mult_select.tscn"
var coop_gameplay_scene = "res://scenes/mult_coop/coop_gameplay.tscn"
var versus_gameplay_scene = "res://scenes/mult_versus/versus_gameplay.tscn"

var lobby_player_scene = preload("res://misc_objects/lobby_player/lobby_player.tscn")

var team1_players = []
var team2_players = []


func _ready() -> void:
	var reused_connection := MULT_UTILS.consume_client_preconnected()
	if not reused_connection:
		MULT_UTILS.cleanup_session()
	else:
		var existing_peer = multiplayer.multiplayer_peer
		if existing_peer == null or existing_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
			MULT_UTILS.cleanup_session()
			UTILS.change_to_scene(mult_select_scene)
			return

	multiplayer.peer_connected.connect(on_connection)
	multiplayer.peer_disconnected.connect(on_disconnect)
	multiplayer.server_disconnected.connect(on_leave_server)
	multiplayer.connection_failed.connect(on_leave_server)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	MULT_UTILS.lobby_peer_ready.connect(_on_lobby_peer_ready)

	public_switch.disabled = !MULT_UTILS.is_hosting #should mult sync this for info
	start_button.disabled = true
	_update_team_ui_visibility()

	if MULT_UTILS.is_hosting:
		var peer = ENetMultiplayerPeer.new()
		var error = peer.create_server(MULT_UTILS.port, MULT_UTILS.max_connections)
		if error:
			MULT_UTILS.cleanup_session()
			UTILS.change_to_scene(mult_select_scene)
			return
		multiplayer.multiplayer_peer = peer
		team1_players.append({id = multiplayer.get_unique_id(), device = -1, skin = 0})
		sync_teams.rpc(team1_players, team2_players)
		_update_start_button()
	elif reused_connection:
		var server_id := 1
		if multiplayer.get_unique_id() != server_id and not SyncManager.has_peer(server_id):
			SyncManager.add_peer(server_id)
		MULT_UTILS.notify_lobby_ready()


func _on_connected_to_server() -> void:
	MULT_UTILS.notify_lobby_ready()

func _on_lobby_peer_ready(_peer_id: int) -> void:
	if MULT_UTILS.is_hosting:
		sync_teams.rpc(team1_players, team2_players)
	_update_start_button()

func on_connection(id):
	SyncManager.add_peer(id)
	_update_start_button()
	if MULT_UTILS.is_hosting:
		if MULT_UTILS.is_coop or team1_players.size() <= team2_players.size():
			team1_players.append({id = id, device = -1, skin = 0})
		else:
			team2_players.append({id = id, device = -1, skin = 0})

func on_disconnect(id):
	SyncManager.remove_peer(id)
	MULT_UTILS.lobby_ready_peers.erase(id)
	_update_start_button()
	if MULT_UTILS.is_hosting:
		team1_players = team1_players.filter(func(x): return x.id != id)
		team2_players = team2_players.filter(func(x): return x.id != id)
		#team2_players.erase(id)
		sync_teams.rpc(team1_players, team2_players)

func _all_peers_lobby_ready() -> bool:
	for peer_id in multiplayer.get_peers():
		if not MULT_UTILS.lobby_ready_peers.has(peer_id):
			return false
	return true

func _update_start_button() -> void:
	start_button.disabled = not MULT_UTILS.is_hosting or not _all_peers_lobby_ready()

func on_leave_server():
	MULT_UTILS.cleanup_session()
	UTILS.change_to_scene(mult_select_scene)

func _update_team_ui_visibility() -> void:
	if MULT_UTILS.is_coop:
		team2_label.hide()
		team2_container.hide()
		team1_label.text = "Players:"

func _get_player(peer_id: int, device_id: int):
	var player = null
	
	var p_index = team1_players.find_custom(func(x): return x.id == peer_id and x.device == device_id)
	if p_index != -1:
		player = team1_players.get(p_index)
	else:
		p_index = team2_players.find_custom(func(x): return x.id == peer_id and x.device == device_id)
		if p_index != -1:
			player = team2_players.get(p_index)
	
	return player

func _on_button_pressed() -> void:
	on_leave_server()

func _on_check_button_toggled(toggled_on: bool) -> void:
	MULT_UTILS.is_public = toggled_on

func _on_start_button_pressed() -> void:
	if not MULT_UTILS.is_hosting or not _all_peers_lobby_ready():
		return
	MULT_UTILS.clear_gameplay_ready()
	start_game.rpc()

@rpc("authority", "call_local", "reliable")
func start_game():
	if MULT_UTILS.is_coop:
		UTILS.change_to_scene(coop_gameplay_scene)
	else:
		UTILS.change_to_scene(versus_gameplay_scene)


func _on_switch_team_requested(peer_id: int, device: int) -> void:
	var player = team1_players.find_custom(func(x): return x.id == peer_id and x.device == device)
	var team = 1 if player != -1 else 0
	if MULT_UTILS.is_hosting:
		_move_peer_to_team(peer_id, team, device)
	else:
		server_request_join_team.rpc_id(1, peer_id, team, device)


@rpc("any_peer", "call_remote", "reliable")
func server_request_join_team(peer_id: int, team: int, device: int) -> void:
	if not multiplayer.is_server():
		return
	_move_peer_to_team(peer_id, team, device)


func _move_peer_to_team(peer_id: int, team: int, device: int) -> void:
	var player = _get_player(peer_id, device)
	if player == null:
		return
	
	var skin = player.skin
	team1_players = team1_players.filter(func(x): return x.id != peer_id or x.device != device)
	team2_players = team2_players.filter(func(x): return x.id != peer_id or x.device != device)
	if team == 0:
		team1_players.append({id = peer_id, device = device, skin = skin})
	else:
		team2_players.append({id = peer_id, device = device, skin = skin})
	sync_teams.rpc(team1_players, team2_players)


func _on_lobby_player_kick_requested(peer_id: int, device_id: int) -> void:
	if MULT_UTILS.is_hosting:
		_do_kick(peer_id, device_id)
	else:
		_do_kick.rpc_id(1, peer_id, device_id)

@rpc("any_peer", "call_remote", "reliable")
func _do_kick(peer_id: int, device_id: int) -> void:
	if not multiplayer.is_server():
		return
	var member_num = team1_players.reduce(func(sum, x): return sum + (1 if x.id == peer_id else 0), 0) \
	 				+ team2_players.reduce(func(sum, x): return sum + (1 if x.id == peer_id else 0), 0)
	if member_num > 1:
		team1_players = team1_players.filter(func(x): return x.id != peer_id or x.device != device_id)
		team2_players = team2_players.filter(func(x): return x.id != peer_id or x.device != device_id)
		sync_teams.rpc(team1_players, team2_players)
	elif peer_id != 1:
		notify_kicked.rpc_id(peer_id)
		multiplayer.multiplayer_peer.disconnect_peer(peer_id)

@rpc("authority", "call_remote", "reliable")
func notify_kicked() -> void:
	on_leave_server()

func _on_skin_change_requested(peer_id: int, device_id: int, skin: int):
	do_skin_change.rpc(peer_id, device_id, skin)

@rpc("any_peer", "call_local", "reliable")
func do_skin_change(peer_id: int, device_id: int, skin: int):
	var player = _get_player(peer_id, device_id)
	if player == null:
		return
	
	player["skin"] = skin
	MULT_UTILS.team1_players = team1_players
	MULT_UTILS.team2_players = team2_players
	
	var player_nodes := team1_container.get_children()
	player_nodes.append_array(team2_container.get_children())
	for p in player_nodes:
		if p.peer_id == peer_id and p.device_id == device_id:
			p.skin = skin
			p.update_skin()


@rpc("authority", "call_local", "reliable")
func sync_teams(team1, team2):
	update_teams(team1, team2)

func update_teams(team1, team2):
	team1_players = team1
	team2_players = team2
	# keep the autoload in sync so the gameplay scenes can read the teams
	MULT_UTILS.team1_players = team1
	MULT_UTILS.team2_players = team2

	var team1_children := team1_container.get_children()
	var team2_children := team2_container.get_children()
	for p in team1_players:
		var existing = team1_children.find_custom(func(node): return not node.is_queued_for_deletion() and node.peer_id == p.id and node.device_id == p.device)
		if existing == -1:
			var player_node = lobby_player_scene.instantiate()
			player_node.peer_id = p.id
			player_node.device_id = p.device
			player_node.team = 0
			player_node.skin = p.skin
			player_node.kick_requested.connect(_on_lobby_player_kick_requested)
			player_node.team_change_requested.connect(_on_switch_team_requested)
			player_node.skin_change_requested.connect(_on_skin_change_requested)
			team1_container.add_child(player_node)
			player_node.update_info()
			player_node.update_skin()
		else:
			team1_children[existing].skin = p.skin
			team1_children[existing].update_skin()
	for p in team2_players:
		var existing = team2_children.find_custom(func(node): return not node.is_queued_for_deletion() and node.peer_id == p.id and node.device_id == p.device)
		if existing == -1:
			var player_node = lobby_player_scene.instantiate()
			player_node.peer_id = p.id
			player_node.device_id = p.device
			player_node.team = 1
			player_node.skin = p.skin
			player_node.kick_requested.connect(_on_lobby_player_kick_requested)
			player_node.team_change_requested.connect(_on_switch_team_requested)
			player_node.skin_change_requested.connect(_on_skin_change_requested)
			team2_container.add_child(player_node)
			player_node.update_info()
			player_node.update_skin()
		else:
			team2_children[existing].skin = p.skin
			team2_children[existing].update_skin()

	team1_children = team1_container.get_children()
	team2_children = team2_container.get_children()
	for p in team1_children:
		if not team1_players.any(func(x): return p.peer_id == x.id and p.device_id == x.device):
			p.queue_free()
	for p in team2_children:
		if not team2_players.any(func(x): return p.peer_id == x.id and p.device_id == x.device):
			p.queue_free()

@rpc("any_peer", "call_local", "reliable")
func _server_add_local(device: int) -> void:
	if not multiplayer.is_server():
		return
	var inc_id = multiplayer.get_remote_sender_id()
	if (team1_players.find_custom(func(x): return x.id == inc_id and x.device == device) == -1 
	and team2_players.find_custom(func(x): return x.id == inc_id and x.device == device) == -1):
		if team1_players.size() <= team2_players.size():
			team1_players.append({id = inc_id, device = device, skin = 0})
		else:
			team2_players.append({id = inc_id, device = device, skin = 0})
		sync_teams.rpc(team1_players, team2_players)

func _on_local_button_pressed() -> void:
	confirm_button.show()
	confirm_button.grab_focus()
	$ConfirmButton/Timer.start()

func _on_confirm_button_gui_input(event: InputEvent) -> void:
	var self_id = multiplayer.get_unique_id()
	var device = event.device
	if device == InputEvent.DEVICE_ID_MOUSE or device == InputEvent.DEVICE_ID_KEYBOARD:
		device = -1
	if event.is_action_type():
		if multiplayer.is_server():
			if (team1_players.find_custom(func(x): return x.id == self_id and x.device == device) == -1 
			and team2_players.find_custom(func(x): return x.id == self_id and x.device == device) == -1):
				if team1_players.size() <= team2_players.size():
					team1_players.append({id = self_id, device = device, skin = 0})
				else:
					team2_players.append({id = self_id, device = device, skin = 0})
				sync_teams.rpc(team1_players, team2_players)
		else:
			_server_add_local.rpc_id(1, device)
		confirm_button.hide()

func _on_timer_timeout() -> void:
	confirm_button.hide()
