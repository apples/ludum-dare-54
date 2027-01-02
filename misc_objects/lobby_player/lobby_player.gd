extends ColorRect

signal kick_requested(peer_id, device_id)
signal team_change_requested(peer_id, device_id)
signal skin_change_requested(peer_id, device_id)

@export var peer_id = -1
@export var steam_id = -1
@export var device_id = -1
@export var display_name = ""
@export var team = -1
@export var skin = 0

var my_id

@onready var kick_button := $LobbyPlayer/Info/Kick
@onready var change_team_button := $LobbyPlayer/Controls/ChangeTeam
@onready var name_label := $LobbyPlayer/Info/Label
@onready var controller_icon := $LobbyPlayer/Info/Controller
@onready var player_icon := $LobbyPlayer/Controls/TextureRect

func _ready() -> void:
	my_id = multiplayer.get_unique_id()
	
	kick_button.visible = MULT_UTILS.is_hosting
	
	change_team_button.visible = not MULT_UTILS.is_coop and (peer_id == my_id or MULT_UTILS.is_hosting)
	
	update_info()
	update_skin()

func update_info():
	#replace with steam logic when added
	if peer_id == 1:
		$LobbyPlayer/Info/Crown.show()
		display_name = str(peer_id)
	elif peer_id == my_id:
		display_name = "(SELF) " + str(peer_id)
	else:
		display_name = str(peer_id)
	
	if device_id > -1:
		display_name += "(" + str(device_id) + ")"
	else:
		controller_icon.texture = preload("res://assets/textures/keyboard.png")
	
	name_label.text = display_name
	
	change_team_button.text = "-->" if team == 0 else "<--"


func _on_change_team_pressed() -> void:
	team_change_requested.emit(peer_id, device_id)

func _on_kick_pressed() -> void:
	kick_requested.emit(peer_id, device_id)

func _on_left_button_pressed() -> void:
	skin = posmod(skin - 1, 8)
	update_skin()
	skin_change_requested.emit(peer_id, device_id, skin)

func _on_right_button_pressed() -> void:
	skin = (skin + 1) % 8
	update_skin()
	skin_change_requested.emit(peer_id, device_id, skin)

func update_skin():
	var new_color = Color(
		1.0 if skin < 4 else 0.5,
		1.0 if (skin % 4) < 2 else 0.5,
		1.0 if skin % 2 == 0 else 0.5, 1.0)
	player_icon.modulate = new_color
