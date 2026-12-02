extends RefCounted


func run(t) -> void:
	var dbg = t.root.get_node_or_null("Debug")
	var clock = t.root.get_node_or_null("Clock")
	var gfx = t.root.get_node_or_null("Graphics")
	t.check(dbg != null, "Debug autoload exists")
	t.check(clock != null, "Clock autoload exists")
	t.check(gfx != null, "Graphics autoload exists")
	if dbg == null or clock == null or gfx == null:
		return

	var a: Dictionary = dbg.parse_args(PackedStringArray(
		["--pos=1,2,3", "--hour=18.5", "--view=first", "--bench=10", "--bogus=4", "--shot=user://a.png"]))
	t.check(a.get("pos") == Vector3(1, 2, 3), "pos parsed to Vector3")
	t.near(a.get("hour", -1.0), 18.5, 0.001, "hour parsed")
	t.check(a.get("view") == "first", "view parsed")
	t.near(a.get("bench", -1.0), 10.0, 0.001, "bench parsed")
	t.check(a.get("shot") == "user://a.png", "shot path parsed")
	t.check(not a.has("bogus"), "unknown keys are ignored")
	t.check(a.get("frames") == 90, "frames defaults to 90")
	var b: Dictionary = dbg.parse_args(PackedStringArray(["--pos=1,2", "--view=sideways", "--hour=abc"]))
	t.check(not b.has("pos"), "malformed pos is dropped")
	t.check(not b.has("view"), "invalid view is dropped")
	t.check(not b.has("hour"), "non-numeric hour is dropped")
	var c: Dictionary = dbg.parse_args(PackedStringArray(["--res=1920x1080"]))
	t.check(c.get("res") == Vector2i(1920, 1080), "res parsed to Vector2i")
	t.check(not dbg.parse_args(PackedStringArray(["--res=1920"])).has("res"), "malformed res is dropped")
	var d: Dictionary = dbg.parse_args(PackedStringArray(["--off=fog,ssr"]))
	t.check(d.get("off") == ["fog", "ssr"], "off parsed to a list of feature names")

	clock.running = false
	clock.set_hour(25.0)
	t.near(clock.hour, 1.0, 0.0001, "hour wraps past 24")
	clock.set_hour(-1.0)
	t.near(clock.hour, 23.0, 0.0001, "negative hour wraps")
	t.near(clock.day_length_minutes, 40.0, 0.0001, "a day lasts 40 real minutes")
	clock.set_hour(6.0)
	var seen := [0.0]
	var cb := func(h): seen[0] = h
	clock.hour_changed.connect(cb)
	clock.advance(60.0)
	t.near(clock.hour, 6.0 + 24.0 / 40.0, 0.0001, "60 s of play advances the clock by 24/40 hour")
	t.near(seen[0], clock.hour, 0.0001, "hour_changed carries the new hour")
	clock.hour_changed.disconnect(cb)

	t.check(gfx.apply_preset("low") and gfx.current_preset == "low", "low preset applies")
	t.check(gfx.apply_preset("high") and gfx.current_preset == "high", "high preset applies")
	t.check(not gfx.apply_preset("ultra") and gfx.current_preset == "high", "unknown preset is refused")
	t.check(gfx.set_gi("voxel") and gfx.current_gi == "voxel", "voxel gi selects")
	t.check(not gfx.set_gi("magic") and gfx.current_gi == "voxel", "unknown gi is refused")
	var env := Environment.new()
	gfx.register_environment(env)
	gfx.set_gi("sdfgi")
	t.check(env.sdfgi_enabled, "sdfgi mode turns SDFGI on in the registered environment")
	gfx.set_gi("none")
	t.check(not env.sdfgi_enabled, "none mode turns SDFGI off")
	gfx.apply_preset("low")
	t.check(not env.volumetric_fog_enabled and not env.ssr_enabled, "low preset turns fog and reflections off")
	gfx.apply_preset("medium")
	t.check(env.volumetric_fog_enabled and env.ssao_enabled, "medium preset turns fog and AO on")
	t.check(not env.ssr_enabled, "medium preset leaves screen-space reflections off (measured cost, little gain on stone)")
	t.check(gfx.sun_angular_distance() == 0.0, "medium preset uses plain soft shadows for the sun")
	gfx.apply_preset("high")
	t.check(env.ssr_enabled and env.ssil_enabled, "high preset turns reflections and indirect light on")
	t.check(gfx.sun_angular_distance() > 0.0, "high preset uses contact-hardening sun shadows")
	gfx.apply_preset("medium")
