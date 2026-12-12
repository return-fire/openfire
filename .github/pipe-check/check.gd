## The game's side of pipe_check.py: a medal from before, the channel, then a medal won live. Builds the node itself,
## since RecompAchievements.start leaves Windows alone while WINDOWS_PIPE is off.
extends SceneTree


func _initialize() -> void:
	var session := OS.get_environment("RL_SESSION")
	var dir := OS.get_temp_dir().path_join("openfire-pipe-check-" + session.split("\\")[-1])
	DirAccess.make_dir_recursive_absolute(dir)
	for f in ["progress-script-runs.json", "progress-script-runs.json.bak"]:
		DirAccess.remove_absolute(dir.path_join(f))
	GamePaths.data_override = dir
	Achievements.unlock("first_win", true)
	_run.call_deferred(session)


func _run(session: String) -> void:
	var r := RecompAchievements.new()
	r.session = session
	root.add_child(r)
	print("started on ", session)
	await create_timer(3.0).timeout
	print("open: ", r.is_open(), " pending: ", r.pending(), " quiet: ", Achievements.quiet)
	Achievements.unlock("blitz")
	await create_timer(1.0).timeout
	print("after the medal, open: ", r.is_open(), " pending: ", r.pending())
	r.queue_free()
	quit()
