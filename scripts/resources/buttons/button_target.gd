class_name ButtonTargetResource
extends Resource

@export var button_activated_method := "start"
@export var button_deactivated_method := "stop"

var _on_button_activated: Callable
var _on_button_deactivated: Callable

func setup(target:Node,button:InteractableButton) -> void:
	if button_activated_method != "" and not target.has_method(button_activated_method):
		printerr("node {0} doesn't have method {1}".format([target,button_activated_method]))
		return
	_on_button_activated = target.get(button_activated_method)
	if not button.activated.is_connected(_on_button_activated):
		button.activated.connect(_on_button_activated)
	
	if button_deactivated_method != "" and not target.has_method(button_deactivated_method):
		printerr("node {0} doesn't have method {1}".format([target,button_deactivated_method]))
		return
	_on_button_deactivated = target.get(button_deactivated_method)
	if not button.deactivated.is_connected(_on_button_deactivated):
		button.deactivated.connect(_on_button_deactivated)


func reset(button:InteractableButton) -> void:
	if _on_button_activated != null:
		button.activated.disconnect(_on_button_activated)
	if _on_button_deactivated != null:
		button.deactivated.disconnect(_on_button_deactivated)
