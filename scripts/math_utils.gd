class_name MathUtils
extends RefCounted

# Pure, testable helpers. No node/scene dependencies so they can be exercised
# headlessly by scripts/test_runner.gd.

static func fmt(ms: int) -> String:
	if ms < 0:
		return "--:--"
	var s := float(ms) / 1000.0
	return "%d:%06.3f" % [int(s) / 60, fmod(s, 60.0)]

static func chaikin(p: PackedVector3Array, iters: int) -> PackedVector3Array:
	var out := p
	for _i in iters:
		var nxt := PackedVector3Array()
		for j in out.size():
			var a := out[j]
			var b := out[(j + 1) % out.size()]
			nxt.append(a.lerp(b, 0.25))
			nxt.append(a.lerp(b, 0.75))
		out = nxt
	return out

# Sort ascending (fastest first) and keep the `keep` best entries.
static func top_times(times: Array, keep: int) -> Array:
	var c := times.duplicate()
	c.sort()
	return c.slice(0, keep)
