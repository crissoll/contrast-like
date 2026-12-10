class_name GrabComponent
extends Node

## can interact with "draggable" CollisionLayer
@export var ray_cast : RayCast3D


## Emitted when the player starts holding the block.
signal grabbed(body:RigidBody3D)
## Emitted when the player lets go of the block.
signal released(body:RigidBody3D)

#region Settings
@export_group("Drag")
## If a wall keeps the block farther than this from its place in front of the
## player's face, the block is dropped automatically.
@export var break_distance := 1.5
## Minimum distance between the player's center and the held block's center.
@export var min_hold_distance := 1.4

@export_group("Wall contact")
## Speed multiplier used when the held block slides along a wall or another
## block (0.15 = it slides at 15% of the normal speed: very slowly).
@export_range(0.0, 1.0) var wall_slide_factor := 0.15
## If the movement direction is within this angle from the wall's
## perpendicular (head-on push), the block and the player stop completely.
@export_range(0.0, 89.0) var head_on_stop_angle_deg := 15.0

## Maximum number of "hit a surface, slide along it" steps per physics frame.
const MAX_SLIDES := 4
## A contact whose normal has a Y component below this is a wall / side of
## another block; above it, it is floor (or ceiling) and is slid normally.
const WALL_NORMAL_MAX_Y := 0.7


#endregion
#region References

@export var highlight_material : StandardMaterial3D
# this should implent this 
#@export_group("Visuals")
### Base colour of the block (purple).
#@export var base_color := Color(0.55, 0.15, 0.85)
### Emission strength used to highlight the block while it is being held.
#@export var grabbed_emission_energy := 0.6


## (CRI) this must be found at run time
## Visible mesh of the block, used to change its look while grabbed.
@onready var mesh_instance: MeshInstance3D = $MeshInstance3D
#endregion
