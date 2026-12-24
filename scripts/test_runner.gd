extends SceneTree

# Run with:  godot --headless --script res://scripts/test_runner.gd
# Exits non-zero if any check fails.

func _initialize() -> void:
	var failures := 0

	failures += _check("fmt 0", MathUtils.fmt(0) == "0:00.000", MathUtils.fmt(0))
	failures += _check("fmt 65321", MathUtils.fmt(65321) == "1:05.321", MathUtils.fmt(65321))
	failures += _check("fmt 605000", MathUtils.fmt(605000) == "10:05.000", MathUtils.fmt(605000))
	failures += _check("fmt negative", MathUtils.fmt(-1) == "--:--", MathUtils.fmt(-1))

	var sq := PackedVector3Array([Vector3(0,0,0), Vector3(10,0,0), Vector3(10,0,10), Vector3(0,0,10)])
	var ch := MathUtils.chaikin(sq, 1)
	failures += _check("chaikin doubles count", ch.size() == sq.size() * 2, str(ch.size()))
	failures += _check("chaikin closed loop", ch[0].distance_to(sq[0].lerp(sq[1], 0.25)) < 0.001, "")

	failures += _check("top_times sort+slice", MathUtils.top_times([3.0, 1.0, 2.0, 5.0], 3) == [1.0, 2.0, 3.0], str(MathUtils.top_times([3.0, 1.0, 2.0, 5.0], 3)))
	failures += _check("top_times keeps <= n", MathUtils.top_times([1.0, 2.0], 10).size() == 2, "")

	if failures == 0:
		print("ALL TESTS PASSED")
	else:
		print("%d TEST(S) FAILED" % failures)
	quit(failures)

func _check(name: String, ok: bool, got: String) -> int:
	if ok:
		print("  ok   - %s" % name)
	else:
		print("  FAIL - %s (got: %s)" % [name, got])
	return 0 if ok else 1
