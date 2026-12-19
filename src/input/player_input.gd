class_name PlayerInput
extends RefCounted
## One frame of player intent. Keyboard, touch UI and the bot all write here,
## so the player, taxi and camera never read devices directly.

var move := Vector2.ZERO      ## on foot: x = right, y = forward, length <= 1
var look := Vector2.ZERO      ## camera delta this frame, in radians (x yaw, y pitch)
var sprint := false
var interact := false         ## edge: true for one frame when enter/exit is pressed
var throttle := 0.0           ## 0..1
var brake := 0.0              ## 0..1 (also reverse when stopped)
var steer := 0.0              ## -1 left .. 1 right
var horn := false


func clear_edges() -> void:
	interact = false
	look = Vector2.ZERO


func clear() -> void:
	move = Vector2.ZERO
	look = Vector2.ZERO
	sprint = false
	interact = false
	throttle = 0.0
	brake = 0.0
	steer = 0.0
	horn = false


func copy_from(o: PlayerInput) -> void:
	move = o.move
	look = o.look
	sprint = o.sprint
	interact = o.interact
	throttle = o.throttle
	brake = o.brake
	steer = o.steer
	horn = o.horn
