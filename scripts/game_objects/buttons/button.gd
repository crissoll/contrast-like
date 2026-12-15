class_name InteractableButton
extends Area3D

signal activated
signal deactivated

@export var active := false
## for now should only be used at build time
@export var targets : Dictionary[Node,ButtonTargetResource]:
	set(value):
		for t in targets:
			if t not in value:
				targets[t].reset(self)
			if value[t] != targets[t]:
				targets[t].reset(self)
				targets[t].setup(t,self)
		
		for v in value:
			if v not in targets:
				value[v].setup(v,self)
		
		targets = value

func activate() -> void:
	if active == false:
		activated.emit()
	active = true
	

func deactivate() -> void:
	if active == true:
		deactivated.emit()
	active = false
	

func _ready() -> void:
	for t in targets:
		targets[t].setup(t,self)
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
