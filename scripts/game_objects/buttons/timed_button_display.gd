extends InteractableButtonDisplay

@onready var time_labels_node: Node3D = $TimeLabels

@onready
var time_labels: Array[Label3D] = (func():
	var result : Array[Label3D]
	result.assign(time_labels_node.get_children())
	return result
	).call()

func set_on() -> void:
	super()
	time_labels_node.show()

func set_off() -> void:
	super()
	time_labels_node.hide()

func _physics_process(delta: float) -> void:
	if time_labels_node.visible:
		for t in time_labels:
			t.text = str(snappedf((button as TimedInteractableButton).timer.time_left,0.01))
