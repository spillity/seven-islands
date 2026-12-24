extends GutTest
## People far off or out of sight are posed less often, and never slow down.

var cam: Camera3D
var rate: PeopleRate


func before_each():
	cam = Camera3D.new()
	add_child_autofree(cam)
	cam.position = Vector3(0, 1.5, 0)
	cam.make_current()
	rate = PeopleRate.new()
	add_child_autofree(rate)


func _someone(at: Vector3) -> Humanoid:
	var h := Humanoid.create(3)
	add_child_autofree(h)
	h.position = at
	return h


func test_nearer_people_are_posed_more_often():
	assert_eq(PeopleRate.gap(5.0, true), 0.0)
	assert_lt(PeopleRate.gap(20.0, true), PeopleRate.gap(40.0, true))
	assert_lt(PeopleRate.gap(40.0, true), PeopleRate.gap(90.0, true))
	assert_eq(PeopleRate.gap(8.0, false), PeopleRate.UNSEEN, "behind the camera")


func test_only_people_out_of_reach_are_taken_over():
	var near := _someone(Vector3(0, 0, -5))
	var far := _someone(Vector3(0, 0, -40))
	var behind := _someone(Vector3(0, 0, 20))
	await wait_process_frames(3)
	var by_hand := AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	assert_ne(near.anim_tree.callback_mode_process, by_hand)
	assert_eq(far.anim_tree.callback_mode_process, by_hand)
	assert_eq(behind.anim_tree.callback_mode_process, by_hand)
	far.position.z = -4.0
	await wait_process_frames(3)
	assert_ne(far.anim_tree.callback_mode_process, by_hand, "back to every frame up close")


func test_a_far_walker_is_posed_less_often_than_a_near_one():
	var near := _someone(Vector3(0, 0, -5))
	var far := _someone(Vector3(0, 0, -40))
	for h: Humanoid in [near, far]:
		h.set_state("loco")
		h.set_speed(1.2)
	await wait_process_frames(2)
	var poses := {near: 0, far: 0}
	for h: Humanoid in poses:
		h.anim_tree.mixer_applied.connect(func() -> void: poses[h] += 1)
	await wait_seconds(1.0)
	assert_gt(poses[far], 5, "still moving")
	assert_lt(poses[far], poses[near], "but not every frame")


func test_someone_knocked_out_is_left_alone():
	var h := _someone(Vector3(0, 0, -40))
	await wait_process_frames(2)
	h.anim_tree.active = false
	var poses := [0]
	h.anim_tree.mixer_applied.connect(func() -> void: poses[0] += 1)
	await wait_seconds(0.4)
	assert_eq(poses[0], 0)
