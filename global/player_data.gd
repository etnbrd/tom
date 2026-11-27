class_name PlayerData
extends RefCounted

#global
var player_id: int=0
var color: Color   ## identity color, used for the lobby stroke/seat border
#lobby
var locked_in: bool = false
#custom
var skin_index: int = -1
#input — fed by the keyboard and every connected controller alike (single player)
var input_state := PlayerInputState.new()


func init(_player_id: int):
	#player_id = _player_id
	skin_index=0
	#print('player_data : player init _%i' %_player_id)


func get_id():
	return player_id

func is_locked()->bool:
	return locked_in

func get_player_info():
	print(player_id,skin_index)
