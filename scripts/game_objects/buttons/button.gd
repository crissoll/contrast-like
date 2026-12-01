class_name InteractableButton
extends Area3D

signal activated
signal deactivated

@export var active := false
## for now should only be used at build time
@export var targets : Array[Node]:
	set(value):
		for t in targets:
			activated.disconnect(t.start)
			deactivated.disconnect(t.stop)
		targets.clear()
		for v in value:
			if !v.has_method("start") and !v.has_method("stop"):
				print_debug("node ",v,"is not valid for automatic assignment")
				continue
			activated.connect(v.start)
			deactivated.connect(v.stop)
			targets.append(v)

func activate() -> void:
	if active == false:
		activated.emit()
	active = true
	

func deactivate() -> void:
	if active == true:
		deactivated.emit()
	active = false
	

func _ready() -> void:
	if active:
		activated.emit()
	else:
		deactivated.emit()


func _physics_process(delta: float) -> void:
	if Input.is_action_just_pressed(&"interaction") and has_overlapping_bodies():
		active = ! active
		if active:
			activated.emit()
		else:
			deactivated.emit()
