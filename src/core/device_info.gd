class_name DeviceInfo
extends RefCounted
## Device queries that need the Android plugin. Desktop returns -1.

const PLUGIN := "SevenIslandsDevice"


## Android PowerManager.getThermalHeadroom(10s); 1.0 means throttling. -1 if unknown.
static func thermal_headroom() -> float:
	if Engine.has_singleton(PLUGIN):
		return float(Engine.get_singleton(PLUGIN).call("thermalHeadroom", 10))
	return -1.0


## Test Lab Game Loop launch: {scenario: int, log_fd: int} or {} when not launched by Test Lab.
static func game_loop_launch() -> Dictionary:
	if Engine.has_singleton(PLUGIN):
		var d = Engine.get_singleton(PLUGIN).call("gameLoopLaunch")
		if d is Dictionary:
			return d
	return {}


static func game_loop_finish() -> void:
	if Engine.has_singleton(PLUGIN):
		Engine.get_singleton(PLUGIN).call("gameLoopFinish")
