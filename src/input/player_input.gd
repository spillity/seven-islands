class_name PlayerInput
extends RefCounted
## One frame of player intent. Keyboard, touch UI and the bot all write here,
## so the player, taxi and camera never read devices directly.

var move := Vector2.ZERO      ## on foot: x = right, y = forward, length <= 1
var look := Vector2.ZERO      ## camera delta this frame, in radians (x yaw, y pitch)
var sprint := false
var interact := false         ## edge: true for one frame when enter/exit is pressed
var talk := false             ## edge: a word with a driver instead of taking his car
var jump := false             ## edge, on foot
var jump_held := false        ## held: a bat being swung back
var shoot := false            ## held: football (Q)
var pass_ball := false        ## held: football (P)
var throttle := 0.0           ## 0..1
var brake := 0.0              ## 0..1 (also reverse when stopped)
var handbrake := false        ## held: locks the rear wheels
var steer := 0.0              ## -1 left .. 1 right
var horn := false
## combat (src/combat/)
var aim := false              ## held: gun raised
var fire := false             ## held: trigger (semi-auto guns fire once per press)
var fire_pressed := false     ## edge
var reload := false           ## edge
var cycle_gun := false        ## edge: the gun away, or the last one out again
var gun_slot := 0             ## edge: a number key, 1 to 6 (WeaponDefs.SLOTS)
var gun_step := 0             ## edge: mouse wheel, 1 next, -1 the one before
var gun_wheel := false        ## held: the wheel with all the guns is open
var swap_shoulder := false    ## edge


func clear_edges() -> void:
	interact = false
	talk = false
	jump = false
	look = Vector2.ZERO
	fire_pressed = false
	reload = false
	cycle_gun = false
	gun_slot = 0
	gun_step = 0
	swap_shoulder = false


func clear() -> void:
	move = Vector2.ZERO
	look = Vector2.ZERO
	sprint = false
	interact = false
	talk = false
	jump = false
	jump_held = false
	shoot = false
	pass_ball = false
	throttle = 0.0
	brake = 0.0
	steer = 0.0
	handbrake = false
	horn = false
	aim = false
	fire = false
	fire_pressed = false
	reload = false
	cycle_gun = false
	gun_slot = 0
	gun_step = 0
	gun_wheel = false
	swap_shoulder = false


func copy_from(o: PlayerInput) -> void:
	move = o.move
	look = o.look
	sprint = o.sprint
	interact = o.interact
	talk = o.talk
	jump = o.jump
	jump_held = o.jump_held
	shoot = o.shoot
	pass_ball = o.pass_ball
	throttle = o.throttle
	brake = o.brake
	steer = o.steer
	handbrake = o.handbrake
	horn = o.horn
	aim = o.aim
	fire = o.fire
	fire_pressed = o.fire_pressed
	reload = o.reload
	cycle_gun = o.cycle_gun
	gun_slot = o.gun_slot
	gun_step = o.gun_step
	gun_wheel = o.gun_wheel
	swap_shoulder = o.swap_shoulder
