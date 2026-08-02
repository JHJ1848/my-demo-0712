class_name UiSoundEffects
extends Node

## Semantic UI SFX entry point. Keep world-selection audio separate from BGM.
func play_entity_selection() -> void:
	$EntitySelection.play()


func play_entity_drag_start() -> void:
	$EntityDragStart.play()


func play_entity_drag_accepted() -> void:
	$EntityDragAccepted.play()


func play_building_placed() -> void:
	$BuildingCommit.play()


func play_construction_complete() -> void:
	$BuildingCommit.play()


func play_entity_action_rejected() -> void:
	if has_node("EntitySelection"):
		$EntitySelection.play()
