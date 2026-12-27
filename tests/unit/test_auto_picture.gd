extends GutTest
## Graphics on Auto: gets plainer when frames are slow, better when they are
## not, and does not bounce.

const WANT := 1.0 / 60.0


func _run(a: AutoPicture, frame: float, secs: float) -> void:
	var t := 0.0
	while t < secs:
		a.judge(frame, WANT)
		t += frame


func test_slow_frames_step_the_picture_down_to_the_last_step_only():
	var a: AutoPicture = autofree(AutoPicture.new())
	_run(a, 0.025, 6.0)
	assert_eq(a.step, 1)
	_run(a, 0.025, 120.0)
	assert_eq(a.step, AutoPicture.STEPS.size() - 1)


func test_stutters_alone_change_nothing():
	var a: AutoPicture = autofree(AutoPicture.new())
	for i in 200:
		a.judge(0.2, WANT)
		_run(a, WANT, 0.1)
	assert_eq(a.step, 0)


func test_it_wins_the_picture_back_and_leaves_a_failed_step_alone():
	var a: AutoPicture = autofree(AutoPicture.new())
	_run(a, 0.025, 6.0)
	_run(a, WANT, 30.0)
	assert_eq(a.step, 0, "tried again once things run smoothly")
	_run(a, 0.025, 6.0)
	assert_eq(a.step, 1, "still too much")
	_run(a, WANT, 120.0)
	assert_eq(a.step, 1, "so it stays down")
