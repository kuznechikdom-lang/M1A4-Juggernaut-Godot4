extends Node3D

# This pivot stays level when the hull banks, squats or becomes a ragdoll.
@onready var arm: SpringArm3D = $SpringArm3D
@onready var camera: Camera3D = $SpringArm3D/Camera3D
var follow: Node3D
var yaw := 0.0
var elevation := -0.37
var distance := 9.0
var center := Vector3.ZERO

func _ready() -> void:
    follow = get_node_or_null("../JuggernautController") as Node3D
    if follow:
        center = follow.global_position + Vector3.UP * 1.16
        arm.add_excluded_object((follow as CollisionObject3D).get_rid())
    else:
        center = global_position
    global_position = center
    arm.spring_length = distance
    arm.rotation.x = elevation
    Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _unhandled_input(event: InputEvent) -> void:
    if event.is_action_pressed("ui_cancel"):
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    elif event is InputEventMouseButton and event.pressed:
        match event.button_index:
            MOUSE_BUTTON_LEFT: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
            MOUSE_BUTTON_WHEEL_UP: distance = maxf(distance - 0.7, 4.5)
            MOUSE_BUTTON_WHEEL_DOWN: distance = minf(distance + 0.7, 16.0)
    elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        yaw = wrapf(yaw - event.screen_relative.x * 0.0031, -PI, PI)
        elevation = clampf(elevation - event.screen_relative.y * 0.0026, -1.32, 0.12)

func _process(delta: float) -> void:
    if is_instance_valid(follow):
        var target: Vector3 = follow.call("camera_target")
        center = center.lerp(target, 1.0 - exp(-10.0 * delta))
        global_position = center
    var smooth := 1.0 - exp(-18.0 * delta)
    rotation.y = lerp_angle(rotation.y, yaw, smooth)
    arm.rotation.x = lerp(arm.rotation.x, elevation, smooth)
    arm.spring_length = lerp(arm.spring_length, distance, 1.0 - exp(-12.0 * delta))
