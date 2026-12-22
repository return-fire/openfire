## Recomp Launcher's setup step (`--prepare --game=<copy>`, run headless, recomplauncher.json's `prepare`): reads the
## player's Return Fire copy into the data folder with `OriginalImport`, as LOCATE does, but without a window. It
## prints the launcher's lines: `progress <0..1> <text>` as it goes, `wrong-input game <reason>` for a copy that isn't
## Return Fire, and a last line a player can act on when it fails. The exit code is 0 when the files are in.
##
## The launcher runs it again after every new release, and with `keeps_copy` without the copy when the player has
## none to hand: when the files are already in, in this FORMAT (from the same copy, if one is given), it says
## `progress 1 Already built` and is done. Without the copy, files of an older format that still play will do. A run that was stopped leaves no half copy: OriginalImport builds next to
## the copy in use and clears what a stopped run left before it starts.
class_name Prepare
extends RefCounted

## How often progress is printed while the import runs.
const TICK_MSEC := 100


## Imports `source` ("" when the launcher has no copy to pass), printing through `out`. Returns the exit code.
static func run(source: String, out: Callable = print) -> int:
	var had := OriginalImport.manifest()
	var format := int(had.get("format", 0))
	var built := format >= OriginalImport.PLAYABLE_FORMAT if source == "" else (
		format == OriginalImport.FORMAT and str(had.get("source", "")) == source)
	if built:
		out.call("progress 1 Already built")
		return 0
	if source == "":
		out.call("Open Fire needs your Return Fire CD again to read its files. Pick it on the game's page.")
		return 1
	var said := _line([0.0, ""])
	out.call(said)
	var reader := DiscReader.open(source)
	if reader == null:
		out.call("wrong-input game %s" % DiscReader.last_error)
		return 1
	var imp := OriginalImport.new(reader, source)
	var worker := Thread.new()
	worker.start(imp.run)
	while worker.is_alive():
		var line := _line(imp.progress())
		if line != said:
			out.call(line)
			said = line
		OS.delay_msec(TICK_MSEC)
	var ok: bool = worker.wait_to_finish()
	reader.close()
	GamePaths.refresh()
	if not ok:
		out.call(imp.error if imp.error != "" else "Reading your copy stopped.")
		return 1
	out.call(_line(imp.progress()))
	return 0


## A progress line from OriginalImport's [share, step].
static func _line(p: Array) -> String:
	var text := str(p[1]) if str(p[1]) != "" else "Reading your copy"
	return "progress %.2f %s" % [float(p[0]), text]
