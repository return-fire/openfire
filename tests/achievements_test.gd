## Achievements: counters unlock at their goals, wins unlock the right ones, unlocking is once only. The player's
## saved progress is backed up first and restored afterwards.
##   Godot --headless --path godot -s tests/achievements_test.gd
extends SceneTree


func _initialize() -> void:
	var backup := {}
	for key in ["achievements", "stats", "best"]:
		backup[key] = Progress.section(key).duplicate(true)
		Progress.section(key).clear()
	var failures: Array[String] = []
	var fired: Array[String] = []
	Achievements.on_unlocked.append(func(id: String) -> void: fired.append(id))

	for i in 49:
		Achievements.add_stat("turrets")
	if Achievements.is_unlocked("turrets_50"):
		failures.append("turrets_50 unlocked at 49")
	Achievements.add_stat("turrets")
	if not Achievements.is_unlocked("turrets_50") or Achievements.is_unlocked("turrets_100"):
		failures.append("turrets_50 should unlock at exactly 50, not turrets_100")
	Achievements.add_stat("turrets", 150)
	if not (Achievements.is_unlocked("turrets_100") and Achievements.is_unlocked("turrets_200")):
		failures.append("a jump to 200 should unlock 100 and 200")

	# A solo flag win on the last jeep, nothing lost, in 2 minutes, with all four vehicles used.
	Achievements.record_win({"mode": "solo", "reason": "flag", "seconds": 120.0, "lives": {"jeep": 1}, "lost": 0,
		"kinds_used": {"jeep": true, "tank": true, "helicopter": true, "asv": true}})
	for id in ["first_win", "last_jeep", "flawless", "blitz", "combined_arms"]:
		if not Achievements.is_unlocked(id):
			failures.append("%s should unlock from that win" % id)
	if Achievements.is_unlocked("hotseat_win") or Achievements.is_unlocked("level_1"):
		failures.append("hotseat_win / level_1 must not unlock from a solo win with no maps won")
	# Level 1 complete once every 1-player level-1 map has a best time.
	var maps: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps.json"))["maps"]
	for m in maps:
		if m["playerMode"] == "1player" and int(m["level"]) == 1:
			Progress.section("best")[m["id"]] = 100.0
	Achievements.record_win({"mode": "solo", "reason": "flag", "seconds": 999.0, "lives": {"jeep": 5}, "lost": 3, "kinds_used": {}})
	if not Achievements.is_unlocked("level_1") or Achievements.is_unlocked("campaign"):
		failures.append("level_1 should unlock (and not campaign) once level 1 is all won")
	Achievements.record_win({"mode": "hotseat", "reason": "vehicles", "seconds": 999.0, "lives": {}, "lost": 2, "kinds_used": {}})
	if not Achievements.is_unlocked("hotseat_win"):
		failures.append("hotseat_win should unlock from a hotseat win")
	# Level 2 (and only it) once all its maps are won.
	for m in maps:
		if m["playerMode"] == "1player" and int(m["level"]) == 2:
			Progress.section("best")[m["id"]] = 100.0
	Achievements.record_win({"mode": "solo", "reason": "flag", "seconds": 999.0, "lives": {"jeep": 5}, "lost": 3, "kinds_used": {}})
	if not Achievements.is_unlocked("level_2") or Achievements.is_unlocked("level_3"):
		failures.append("level_2 should unlock (and not level_3) once level 2 is all won")
	# Versus computer: the difficulty beaten, only that one.
	Achievements.record_win({"mode": "vs_cpu", "reason": "flag", "seconds": 999.0, "lives": {"jeep": 5}, "lost": 3, "kinds_used": {}, "ai": 2})
	if not Achievements.is_unlocked("cpu_hard") or Achievements.is_unlocked("cpu_easy") or Achievements.is_unlocked("cpu_normal"):
		failures.append("beating the hard computer should unlock cpu_hard only")
	if Achievements.is_unlocked("moving_day"):
		failures.append("moving_day must not unlock without moving the flag")
	Achievements.record_win({"mode": "hotseat", "reason": "flag", "seconds": 999.0, "lives": {}, "lost": 2, "kinds_used": {}, "moved_flag": true})
	if not Achievements.is_unlocked("moving_day"):
		failures.append("moving_day should unlock from a win after moving your own flag")
	for i in 4:
		Achievements.add_stat("mine_kills")
	if Achievements.is_unlocked("minefield"):
		failures.append("minefield unlocked at 4 mine kills")
	Achievements.add_stat("mine_kills")
	if not Achievements.is_unlocked("minefield"):
		failures.append("minefield should unlock at 5 mine kills")
	var before := fired.size()
	Achievements.unlock("first_win")
	if fired.size() != before:
		failures.append("unlocking twice fired the hook again")

	for key in backup:
		Progress.section(key).clear()
		Progress.section(key).merge(backup[key])
	Progress.save()
	# The static hook outlives the test; a lambda left in it crashes the engine at exit (exit 134).
	Achievements.on_unlocked.clear()
	for f in failures:
		printerr(f)
	print("FAIL" if failures else "OK")
	quit(1 if failures else 0)
