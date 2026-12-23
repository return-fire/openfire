## Computer opponent for one seat (Versus computer mode). It picks vehicles in the motor pool and sends each one out
## with a role: guard (hold the approach to its base, meet anything that comes close; gets bored and turns hunter),
## hunt (chase the other player's vehicle anywhere) or raid (go for the enemy flag: knock out the turrets round the
## intact enemy flag house that is the least trouble to get at, from the outside in, then shoot the house to find out
## whether the flag is in it; it knows no more than a person would). A target no ground vehicle can get in range of is
## left to the helicopter. Once the enemy flag shows, it swaps to a jeep (driving home first if need be), fetches the
## flag and brings it onto its own pad. Anyone carrying its flag is hunted by every role, and its jeep picks up its
## own dropped flag. It shoots enemy turrets it passes and drones that are after it, and blasts through walls in its
## way. When it is badly hurt, low on fuel or nearly out of ammo it drives home and
## rides the lift down, which costs no life; a tank or ASV that only lacks fuel or ammo fills up at a depot instead, of
## either side, when one is nearer. A jeep running from a tank or ASV leads it over deep water from the shallows when
## there is some on the way (the water trap, `_water_lure`; hard only).
##
## It plays through the same controls a person does: each physics frame `drive` returns the input dictionary
## (`throttle`, `steer`, `turret`, `primary`, …) the seat's vehicle runs on, and `pool_pick` chooses a bay. It sees
## everything (the radar shows both vehicles in two-player games anyway); difficulty changes aim and reactions, and on
## easy it goes straight at a base: no use of a tank's gun outranging a turret's, no clearing of the way there.
class_name AiPlayer
extends RefCounted

enum Goal { GUARD, HUNT, HOME, RAID, FLAG, MINE, EXPOSE, HIDE, SUPPLY }

## Path cost of a cell that must be shot away first (walls, enemy buildings, palms).
const BREACH := 10.0
## Extra path cost per blocked neighbour, so routes keep to the middle of streets.
const NEIGHBOUR_COST := 0.35
## The four cells sharing a side with a cell.
const SIDES: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const THINK_EVERY := 0.25
const REPATH_EVERY := 1.2
const WAYPOINT_REACH := 2.2
## An enemy this close to our pad or flag building is met, whatever the role.
const DEFEND_RADIUS := 52.0
## Gun reach per kind (wu): tank shells 22.5 wu/s for 1.33 s, ASV missiles 17.25 for 1.5 s, jeep grenades 7.65.
const RANGE := {"tank": 26.0, "asv": 23.0, "jeep": 7.2, "helicopter": 10.5}
const SHOT_SPEED := {"tank": 22.5, "asv": 17.25, "helicopter": 22.5, "jeep": 12.0}
## Tank / ASV anti-air rounds only reach a cruising helicopter's height this far out (see tests/aa_test.gd).
const AA_MIN_RANGE := {"tank": 9.0, "asv": 5.0}
## The ASV's ground missile passes over a tank or a jeep closer than this (see `Projectiles.ASV_DIP`).
const ASV_MIN_RANGE := 10.0
## Helicopter shells leave 40° down from cruise height: they land about 7.4 wu ahead.
const HELI_STANDOFF := 7.4
const HELI_AA_STANDOFF := 12.0
## Stay this far from our own pad before firing: a fire button on the armed pad means "take me down".
const PAD_SAFE := 3.5
## A drone after us is shot at from this far off (wu); it opens fire itself at 10.
const DRONE_REACH := 22.0
## Per difficulty (easy, normal, hard): aim scatter (wu), reaction before the first shot (s), aim tolerance (rad),
## share of deployments that guard / hunt (the rest raid).
const AIM_SCATTER := [4.5, 2.8, 1.4]
const REACTION := [0.9, 0.5, 0.25]
const AIM_TOLERANCE := [0.12, 0.08, 0.05]
const GUARD_SHARE := [0.45, 0.3, 0.2]
const HUNT_SHARE := [0.3, 0.3, 0.3]
## Turrets this close to the flag house being raided are knocked out first (the rest get shot in passing: big maps
## have dozens, and clearing them all wears every vehicle down long before the flag shows).
const RAID_ESCORT := 14.0
## Choosing a flag house to raid: each turret round it counts as this much further to go (wu), and the drive is planned
## for the best few only.
const RAID_GUARD_COST := 14.0
const RAID_ROUTES := 3
## A tank shoots what it raids from up to this far (wu): past the reach of a turret (24), inside its own (26). On easy it
## goes in as close as the rest (`_gun_reach`).
const TANK_STANDOFF := 25.7
## Choosing which turret to knock out next: every other one covering the place to do it from counts as this much
## further to go (wu), so a base is taken from the outside in.
const COVER_COST := 40.0
## Fire on a way: each of its cells counts once for every enemy turret that reaches it. With more than this on the way
## to a raid's target, the turrets along the way are knocked out first (not on easy, see `_clear_way`).
const WAY_FIRE_MAX := 60
## How much further to go (wu) each count makes a flag house, when choosing one.
const WAY_FIRE_COST := 1.5
## With nothing to do outside, look again after this long (s).
const STAY_IN := 2.0
## A guard moves on this often (s), at least GUARD_STEP (wu) each time: drones come for whoever stays in a tile for 6 s
## (`Hazards.DRONE_IDLE_SPAWN`).
const GUARD_STAY := 4.0
const GUARD_STEP := 9.0
## A jeep goes raiding (when there is nothing else left) only where there is no more fire than this on the way: one hit
## is the end of it.
const JEEP_FIRE_MAX := 4
## Path cost per enemy turret reaching a cell, for a tank or ASV.
const GROUND_DANGER := 0.8
## A tank or ASV thinks of a depot below this share of its fuel or ammo, if it is at most this far off (wu); at the
## levels that would send it home (`_needs_home`) any depot nearer than home will do.
const SUPPLY_FUEL := 0.45
const SUPPLY_AMMO := 0.35
const SUPPLY_DETOUR := 40.0
## Where to stop at a depot: this far (wu) from its centre, out over the pad, and this far to either side; the first
## that no other depot's pad reaches too (`_supply_stop`).
const SUPPLY_STOPS: Array[Vector2] = [Vector2(2.9, 0), Vector2(2.9, 0.8), Vector2(2.9, -0.8), Vector2(2.9, 1.4),
	Vector2(2.9, -1.4), Vector2(2.2, 0.8), Vector2(2.2, -0.8)]
## A tank or ASV turns back with this many rounds left, for a palm or a wall in the way there.
const AMMO_RESERVE := 12.0
## Cut off from home this long (s), a vehicle makes the best of it (`_stranded`).
const STRANDED_WAIT := 10.0
## Out of rounds, what stands in the way is held solid in the path grid this long (s): it goes round.
const DRY_DETOUR := 60.0
## Seconds without getting nearer or anything flowing in before a depot is given up on.
const SUPPLY_PATIENCE := 12.0
## Path cost per mine (ours too) whose trigger reaches a cell (a mine blast wrecks anything).
const MINE_COST := 25.0
## ASV mine laying: spots on the enemy's way to our flag houses and pad, this far (tiles) from what they guard, and
## this far apart.
const MINE_NEAR := 2.0
const MINE_FAR := 12.0
## (Two mines this far apart leave no gap a vehicle fits through: each goes off 2.95 wu out plus the hull.)
const MINE_SPACING := 6.0
## An ASV that has dropped a mine drives this far (wu) from it before anything else: out of its trigger, hull and all,
## with a little to spare.
const MINE_CLEAR := Projectiles.MINE_TRIGGER + Vehicle.RADIUS["asv"] + 0.6
## The water trap (`_water_lure`): far shores up to this many tiles away, adding at most this much (wu) to the way
## home; the nearest few are tried.
const LURE_REACH := 8
const LURE_DETOUR := 12.0
const LURE_TRIES := 6
## Motor pool preference (the jeep stays in reserve for flag runs; used only when nothing else is left).
const POOL_WEIGHTS := {"tank": 4.0, "helicopter": 3.0, "asv": 2.0}

var game: Game
var seat: Game.Seat
var world: MapWorld
var difficulty := 1

var _grids := {}  # "jeep" | "ground" → AStarGrid2D
## Per cell: how many intact enemy turrets reach it (jeep routes keep out of their fire where they can).
var _danger := PackedByteArray()
var _route_guard_cache := Vector2i(-1, -1)
var _route_guard_clock := 0.0
var _route_guard_team := -1
var _dead_turrets := {}
## Cells a vehicle of a grid key must never enter again (it drowned there), as `_forbid_key` → true.
var _forbidden := {}
var _costs := {}  # same keys → PackedFloat32Array of base cell costs (INF solid)
var _vehicle: Vehicle
var _role := "guard"
var _goal := Goal.GUARD
var _goal_pos := Vector2.INF
var _path: Array[Vector2i] = []
var _path_i := 0
var _path_goal := Vector2.INF
var _repath := 0.0
var _think := 0.0
var _guard_pos := Vector2.INF
var _raid := Vector2i(-1, -1)
var _guard_clock := 0.0
## Seconds guarding with nothing happening; a guard that gets bored turns hunter.
var _bored := 0.0
var _bored_limit := 60.0
var _pool_wait := 0.0
var _pool_thinking := false
## What the guns point at: an enemy Vehicle, or a world point (turret / wall cell centre) in `_shoot_cell`.
var _target: Vehicle
## Seconds there has been no way home (`_cut_off`), and whether we have given up on this vehicle for it.
var _stranded := 0.0
var _scuttle := false
## The drone we shoot at instead (`Hazards.drone_after`), or {}: one that has found a vehicle never lets go of it.
var _drone := {}
## Seconds we have had it in reach (as `_seen` for a vehicle).
var _drone_seen := 0.0
var _shoot_cell := Vector2i(-1, -1)
var _breach := Vector2i(-1, -1)
var _seen := 0.0
var _aim_offset := Vector2.ZERO
var _aim_clock := 0.0
var _stuck := 0.0
var _unstick := 0.0
var _unstick_steer := 1.0
var _unstick_throttle := -1.0
var _last_heading := 0.0
var _camped := 0.0
## Wedged: how many times we have had to back off at about the same spot, and something there to shoot clear.
var _stuck_count := 0
var _stuck_at := Vector2.INF
var _escape := Vector2i(-1, -1)
## This jeep has turned back from an enemy and keeps going home (no dithering).
var _retreating := false
## The water trap: the far shore this retreating jeep heads for before home (`_water_lure`), or INF; looked for once
## per vehicle, when a tank or ASV first comes after it.
var _lure := Vector2.INF
var _lure_looked := false
## Per cell: how many mines (any team's) can go off under a vehicle there; `_mine_cells`: those mines by position.
var _mine_danger := PackedByteArray()
var _mine_cells := {}
var _mine_clock := 0.0
## Where this ASV still means to drop mines (the furthest from home first), planned once per deployment.
var _mine_spots: Array[Vector2] = []
var _mines_planned := false
var _lay_cooldown := 0.0
## The mine this ASV has just dropped, till it is clear of it (`_leave_mine`), or INF.
var _fresh_mine := Vector2.INF
## At a mine spot: which way home lies from there (`_way_home`), or INF till it is looked up.
var _home_dir := Vector2.INF
var _mine_spot_clock := 0.0  # seconds without getting closer to the current mine spot
var _mine_spot_best := INF
## Nose to nose with another vehicle in a narrow way: after backing off, wait this long before going again (random,
## so two of us don't keep mirroring each other).
var _give_way := 0.0
## Cells around a vehicle that keeps blocking us, held solid in the path grid until this time (s): find another way.
var _temp_blocked: Array[Vector2i] = []
var _temp_until := 0.0
## The path grid `_temp_blocked` was set in (the next vehicle may use the other one).
var _temp_key := ""
## Seconds this AI has driven (summed from `drive`'s dt, so a pause doesn't run its timers down).
var _clock := 0.0
## Cells we drove through lately (newest last), times a vehicle has blocked us lately, and the spot back along that
## trail we are reversing to so it can pass.
var _trail: Array[Vector2i] = []
var _vehicle_blocks := 0
var _vehicle_block_clock := 0.0
var _back_out := Vector2.INF
## Moving our own flag (ceasefire, normal and hard): where to hide it (planned once a match), the flag house being
## shot open to find it, and whether it has been put there.
var _hideout := Vector2.INF
var _hideout_planned := false
var _expose := Vector2i(-1, -1)
var _flag_moved := false
## Bush cell → runs at it that failed to crush it; after two the bush counts as solid and we go round.
var _bush_tries := {}
## The ceasefire as the path grids were built for it (enemy structures can't be shot away during one).
var _grids_truce := false
## The controls sent last frame (tests and debugging).
var last_input := {}
var _pulse := false


func _init(p_game: Game, p_seat: Game.Seat, p_difficulty: int = 1) -> void:
	game = p_game
	seat = p_seat
	world = p_game.world
	difficulty = clampi(p_difficulty, 0, 2)
	world.cell_changed.connect(_on_cell_changed)
	_danger.resize(MapWorld.COLS * MapWorld.ROWS)
	_mine_danger.resize(MapWorld.COLS * MapWorld.ROWS)
	_centre_water.resize(MapWorld.COLS * MapWorld.ROWS)
	_centre_water.fill(UNKNOWN)
	_deep_count.resize(MapWorld.COLS * MapWorld.ROWS)
	_deep_count.fill(UNKNOWN)
	for cell in world.turrets:
		_stamp_danger(cell, 1)


# ── motor pool ────────────────────────────────────────────────────────────────


## The bay to launch (index into `Game.KINDS`) once the AI has "thought" for a moment, else −1.
func pool_pick(dt: float) -> int:
	while not _truce_recost.is_empty():
		_step_truce_sync()  # (our vehicle was lost while the grids were being costed: the pick needs them whole)
	if not _pool_thinking:
		_pool_thinking = true
		_pool_wait = randf_range(1.2, 2.8)
	_pool_wait -= dt
	if _pool_wait > 0.0:
		return -1
	# Someone is parked by our pad waiting to shoot whatever comes up: sit tight a while (as a person would), then
	# send up something that can fight (never a jeep).
	var enemy := _enemy()
	var camped := enemy != null and Vector2(enemy.x, enemy.z).distance_to(seat.pad) < 30.0
	if camped and _camped < 12.0:
		_camped += dt
		return -1
	_camped = 0.0
	_pool_thinking = false  # whatever we return from here on is the pick
	if camped:
		for k in (["tank", "asv", "helicopter"] if enemy.is_airborne() else ["tank", "helicopter", "asv"]):
			if seat.lives.get(k, 0) > 0:
				return Game.KINDS.find(k)
		_pool_thinking = true
		return -1  # only jeeps left: wait it out
	# Ceasefire: the quiet start is for moving our flag somewhere better (a tank shoots its house open, the jeep
	# carries it), then mining the ways in (one ASV load).
	if game.in_ceasefire():
		if seat.lives.get("jeep", 0) > 0 and _flag_state(seat.team) == "ground" and _own_flag_needs_fetch():
			return Game.KINDS.find("jeep")
		if _want_move_flag() and _flag_state(seat.team) in ["hidden", "locked"]:
			for k in ["tank", "asv"]:
				if seat.lives.get(k, 0) > 0:
					return Game.KINDS.find(k)
		var mines_laid := Projectiles.ASV_MINES_PER_MATCH - int(game.projectiles.asv_mines_left[seat.team])
		if seat.lives.get("asv", 0) > 0 and mines_laid < 10:
			return Game.KINDS.find("asv")
	# The enemy flag is out (or ours is lying about) and the way looks clear: that is a job for the jeep.
	if seat.lives.get("jeep", 0) > 0 and (_jeep_run_safe(1 - seat.team) or _jeep_run_safe(seat.team)):
		return Game.KINDS.find("jeep")
	if _nothing_to_do():
		_pool_thinking = true
		_pool_wait = STAY_IN
		return -1
	var weights := _pool_weights()
	var total := 0.0
	for k in weights:
		if seat.lives.get(k, 0) > 0:
			total += weights[k]
	if total == 0.0:
		return Game.KINDS.find("jeep") if seat.lives.get("jeep", 0) > 0 else -1
	var roll := randf() * total
	for k in weights:
		if seat.lives.get(k, 0) > 0:
			roll -= weights[k]
			if roll <= 0.0:
				return Game.KINDS.find(k)
	return Game.KINDS.find("tank")


## Whether a vehicle sent out now could only stand about till drones got it: nothing for any of ours to raid (what is
## left is beyond their reach, and the helicopters are gone, say), and no enemy about that comes near our base or that
## they could get at.
func _nothing_to_do() -> bool:
	if game.in_ceasefire():
		return false
	var enemy := _enemy()
	if enemy:
		var at := Vector2(enemy.x, enemy.z)
		if enemy.is_airborne() or enemy.carrying_flag or minf(at.distance_to(seat.pad), at.distance_to(_home_flag())) < DEFEND_RADIUS * 1.5:
			return false
	var areas := _area_map("tank")
	var fighters := false
	for k: String in POOL_WEIGHTS:
		if seat.lives.get(k, 0) <= 0:
			continue
		fighters = true
		if _best_raid(k, seat.pad).x >= 0:
			return false
		if enemy and (k == "helicopter" or _area_at(areas, Vector2(enemy.x, enemy.z)) == _area_at(areas, seat.pad)):
			return false
	return fighters or _best_raid("jeep", seat.pad).x < 0


## `POOL_WEIGHTS`, suited to what there is to raid: with nothing a tank could get in range of from our pad (the last
## flag houses on an island, the bridge down, or a turret out there covering the jeep's way to the flag) the
## helicopter goes; one is rarely sent against a house with several turrets round it, which wear it down.
func _pool_weights() -> Dictionary:
	var weights := POOL_WEIGHTS.duplicate()
	_air_job = false
	if game.in_ceasefire():
		return weights  # (nothing can be shot open yet, so everything looks out of reach)
	var enemy_team := 1 - seat.team
	var target := _route_guard(enemy_team) if _flag_state(enemy_team) == "ground" else Vector2i(-1, -1)
	if target.x >= 0:
		_air_job = _spot_in_reach(target, "tank", seat.pad) == Vector2.INF
	else:
		target = _best_raid("tank", seat.pad)
		if target.x < 0:
			target = _best_raid("helicopter", seat.pad)
			_air_job = target.x >= 0
	if _air_job:
		weights["helicopter"] = 100.0
	elif target.x >= 0 and _guards_of(target).size() >= 3:
		weights["helicopter"] = 1.0
	return weights


# ── driving ───────────────────────────────────────────────────────────────────


## This frame's controls for the seat's vehicle.
func drive(dt: float) -> Dictionary:
	var v := seat.vehicle
	if v == null or v.is_destroyed():
		return {}
	if v != _vehicle:
		_new_vehicle(v)
	_clock += dt
	_pulse = not _pulse
	_lay_cooldown -= dt
	if not _temp_blocked.is_empty() and _clock > _temp_until:
		_release_temp_blocks()
	if not _truce_recost.is_empty():
		_step_truce_sync()  # (no thinking till the grids are done)
		if _truce_recost.is_empty():
			_think = 0.0  # the thought that waited for them
	elif not _mine_plan.is_empty():
		_step_mine_plan()  # (no thinking till it is done)
	else:
		_think -= dt
		if _think <= 0.0:
			_think = THINK_EVERY
			_decide()
	_aim_clock -= dt
	if _aim_clock <= 0.0:
		_aim_clock = randf_range(0.6, 1.4)
		_aim_offset = Vector2.from_angle(randf() * TAU) * randf() * AIM_SCATTER[difficulty]
	if v.rising > 0.0 or v.lowering > 0.0 or v.leaving > 0:
		return {}
	if v.kind == "helicopter" and v.altitude < Vehicle.HELI_CRUISE_ALTITUDE:
		return {}  # spin-up and climb run on their own
	if _scuttle:
		last_input = {"primary": _pulse, "secondary": _pulse, "tertiary": _pulse}  # all three at once: self-destruct
		return last_input
	_watch_drones(dt)
	var input := _fly(dt) if v.kind == "helicopter" else _drive_ground(dt)
	if not input.has("primary") and not input.has("secondary"):
		_weapons(input, dt)
	last_input = input
	return input


## Where jeeps of ours were destroyed: an enemy turret that reaches such a place covers the way (`_route_guard`).
var _jeeps_lost_at: Array[Vector2] = []


## The next vehicle is wanted for a raid only a helicopter can make (`_pool_weights`).
var _air_job := false


func _new_vehicle(v: Vehicle) -> void:
	_release_temp_blocks()  # into the grid they were set in, before this vehicle maybe switches grids
	_vehicle = v
	v.destroyed.connect(func(dv: Vehicle) -> void:
		if dv.drowned:
			_remember_drowning(dv)
		elif dv.kind == "jeep":
			_jeeps_lost_at.append(Vector2(dv.x, dv.z)))
	var roll := randf()
	if v.kind == "jeep":
		_role = "raid"
	elif roll < GUARD_SHARE[difficulty] and v.kind != "helicopter":
		_role = "guard"
	elif roll < GUARD_SHARE[difficulty] + HUNT_SHARE[difficulty]:
		_role = "hunt"
	else:
		_role = "raid"
	if _air_job and v.kind == "helicopter":
		_role = "raid"  # it was picked for a target only it can get at
	_air_job = false
	_raid = Vector2i(-1, -1)
	_no_raid_until = 0.0
	_air_raid_left = false
	_stranded = 0.0
	_scuttle = false
	_supply = Vector2i(-1, -1)
	_supply_duds.clear()
	_spot_for = Vector2i(-1, -1)
	_escape = Vector2i(-1, -1)
	_mine_spots.clear()
	_mine_plan.clear()
	_mines_planned = false
	_fresh_mine = Vector2.INF
	_home_dir = Vector2.INF
	_stuck_count = 0
	_stuck_at = Vector2.INF
	_retreating = false
	_lure = Vector2.INF
	_lure_looked = false
	_trail.clear()
	_back_out = Vector2.INF
	_vehicle_blocks = 0
	_path.clear()
	_path_goal = Vector2.INF
	_target = null
	_breach = Vector2i(-1, -1)
	_shoot_cell = Vector2i(-1, -1)
	_seen = 0.0
	_stuck = 0.0
	_unstick = 0.0
	_think = 0.0
	_guard_clock = 0.0
	_guard_pos = Vector2.INF
	_bored = 0.0
	_bored_limit = randf_range(40.0, 70.0)


func _enemy() -> Vehicle:
	for other in game.seats:
		if other.team != seat.team and other.vehicle and not other.vehicle.is_destroyed() and other.state == Game.State.DRIVING:
			return other.vehicle
	return null


func _here() -> Vector2:
	return Vector2(_vehicle.x, _vehicle.z)


func _needs_home() -> bool:
	var v := _vehicle
	if not seat.has_pad:
		return false
	if v.health < v.max_health * 0.3 or v.fuel < v.max_fuel * 0.22:
		return true
	if v.kind == "helicopter":
		return v.ammo <= 0.0 and v.ammo2 <= 0.0
	if v.kind != "jeep":
		return v.ammo <= AMMO_RESERVE
	# A jeep without grenades can still carry the flag, unless its way is shut by something it has to shoot
	# (`_breach`): then it goes home to refill or for a vehicle that can break through, instead of waiting there.
	return v.ammo <= 0.0 and _breach.x >= 0


## Still worth staying: the enemy we are shooting at is in reach and worse off than we are (and we have fuel and ammo).
func _winning_fight() -> bool:
	var v := _vehicle
	if _target == null or v.ammo <= 0.0 or v.fuel < v.max_fuel * 0.1 or v.health < v.max_health * 0.12:
		return false
	return _target.health / maxf(1.0, _target.max_health) < v.health / maxf(1.0, v.max_health)


## Where our side's flag sits (its building, or wherever it was dropped), the thing guards stay near.
func _home_flag() -> Vector2:
	var f: Dictionary = game.flags[seat.team]
	return f["pos"] if f["state"] != "none" else seat.pad


## "locked": showing in its damaged house, which has to be destroyed before a jeep can take it.
func _flag_state(team: int) -> String:
	return "locked" if game.flag_locked(team) else str(game.flags[team]["state"])


## Whether to send (or keep) a jeep after `team`'s flag: it lies exposed, no intact enemy turret covers it, and the
## enemy vehicle is nowhere near it or our pad (one hit kills a jeep, at the lift as much as anywhere). Jeeps are few and die fast; until then fighters clear the way.
func _jeep_run_safe(team: int) -> bool:
	if _flag_state(team) != "ground":
		return false
	var pos: Vector2 = game.flags[team]["pos"]
	if team != seat.team and _route_guard(team).x >= 0:
		return false
	var enemy := _enemy()
	if enemy and (Vector2(enemy.x, enemy.z).distance_to(pos) < 45.0 or Vector2(enemy.x, enemy.z).distance_to(seat.pad) < 45.0):
		return false
	return true


## The first intact enemy turret covering the jeep's route from our pad to `team`'s flag, or (−1, −1): first any that
## reaches a place where we lost a jeep, so that fighters deal with it and the next jeep isn't sent into the same fire.
## Cached for a few seconds (it plans a whole route).
func _route_guard(team: int) -> Vector2i:
	var now := _clock
	if team == _route_guard_team and now < _route_guard_clock and (_route_guard_cache.x < 0 or world.cell_stage(_route_guard_cache.x, _route_guard_cache.y) == MapWorld.Stage.INTACT):
		return _route_guard_cache
	_route_guard_team = team
	_route_guard_clock = now + 3.0
	_route_guard_cache = Vector2i(-1, -1)
	var pos: Vector2 = game.flags[team]["pos"]
	var g := _grid("jeep")
	var route := g.get_id_path(_clamp_cell(world.cell_at(seat.pad.x, seat.pad.y)), _clamp_cell(world.cell_at(pos.x, pos.y)), true)
	var turrets: Array = world.turrets.filter(func(c: Vector2i) -> bool:
		var owner := world.cell_owner(c.x, c.y)
		return owner >= 0 and owner != seat.team and world.cell_stage(c.x, c.y) == MapWorld.Stage.INTACT)
	for at in _jeeps_lost_at:
		for t in turrets:
			if world.cell_center(t.x, t.y).distance_to(at) < Turrets.RANGE:
				_route_guard_cache = t
				return t
	for i in range(0, route.size(), 2):
		var p := world.cell_center(route[i].x, route[i].y)
		for t in turrets:
			if world.cell_center(t.x, t.y).distance_to(p) < Turrets.RANGE * 0.9:
				_route_guard_cache = t
				return t
	return _route_guard_cache


func _decide() -> void:
	_mine_clock -= THINK_EVERY
	if _mine_clock <= 0.0:
		_mine_clock = 1.0
		_refresh_mines()
	var truce := game.in_ceasefire()  # nothing can be hurt yet: no hunting or raiding, just preparing
	_start_truce_sync()
	if not _truce_recost.is_empty():
		return  # the grids are being costed for the ceasefire's end: this thought waits for them (`_truce_recost`)
	var enemy := _enemy()
	var near_base := false
	var jeep := _vehicle.kind == "jeep"
	var enemy_flag := _flag_state(1 - seat.team)
	if enemy:
		var ep := Vector2(enemy.x, enemy.z)
		var reach := DEFEND_RADIUS * (1.3 if _goal == Goal.HUNT else 1.0)
		near_base = ep.distance_to(seat.pad) < reach or ep.distance_to(_home_flag()) < reach
	var thief := enemy != null and enemy.carrying_flag
	# The enemy flag is out, but a turret covers the jeep's way to it.
	var covered := not truce and not jeep and enemy_flag == "ground" and not near_base and not thief \
			and _route_guard(1 - seat.team).x >= 0
	if _vehicle.carrying_own_flag and _hide_ok():
		_goal = Goal.HIDE  # to the hiding place picked for it
		_goal_pos = _hideout
	elif _vehicle.carrying_flag or _vehicle.carrying_own_flag:
		_goal = Goal.HOME  # nothing else matters (our own flag: the bunker hides it again)
		_goal_pos = seat.pad
	elif jeep and not _vehicle.carrying_flag and (_retreating or (not truce and enemy and Vector2(enemy.x, enemy.z).distance_to(_here()) < 22.0 \
			and not (thief and enemy.kind == "jeep"))):
		_retreating = true  # a jeep can't fight: back down the lift (no life lost), let a fighter deal with it
		_goal = Goal.HOME
		_goal_pos = seat.pad
		_update_lure(enemy)
		if _lure != Vector2.INF:
			_goal_pos = _lure  # the water trap: over deep water first, then home
	elif _find_supply(enemy, near_base or thief):
		_goal = Goal.SUPPLY
		_goal_pos = _supply_stop(_supply)
	elif _needs_home() and not _winning_fight() and not (near_base and _vehicle.health > _vehicle.max_health * 0.3 and _vehicle.ammo > 0.0):
		_goal = Goal.HOME
		_goal_pos = seat.pad
	elif thief and not jeep:
		_goal = Goal.HUNT
		_goal_pos = Vector2(enemy.x, enemy.z)
	elif jeep and _flag_state(seat.team) == "ground" and _own_flag_needs_fetch():
		_goal = Goal.FLAG  # pick up our own exposed flag: to its hiding place, or down the lift (re-hidden)
		_goal_pos = game.flags[seat.team]["pos"]
	elif jeep and enemy_flag == "ground":
		_goal = Goal.FLAG
		_goal_pos = game.flags[1 - seat.team]["pos"]
	elif truce and game.ceasefire_left < 15.0 and _in_mine_reach() and not jeep:
		_goal = Goal.GUARD  # the ceasefire is ending: off the enemy's mines (the guard spot is clear of them)
		_guard_pos = _pick_guard_spot()
		_goal_pos = _guard_pos
	elif _vehicle.kind == "asv" and (_want_mines(enemy, near_base) or not _mine_plan.is_empty()):
		if not _mine_plan.is_empty():
			return  # the spots are still being worked out: this thought waits for them (see `_mine_plan`)
		var d := _here().distance_to(_mine_spots[0])
		if _goal != Goal.MINE or _goal_pos != _mine_spots[0] or d < _mine_spot_best - 1.0:
			_mine_spot_clock = 0.0
			_mine_spot_best = d
		else:
			_mine_spot_clock += THINK_EVERY
		_goal = Goal.MINE
		_goal_pos = _mine_spots[0]
	elif not jeep and truce and _want_move_flag() and (_flag_state(seat.team) in ["hidden", "locked"] or _expose.x >= 0):
		_goal = Goal.EXPOSE  # shoot our own flag houses until the flag shows
		var house := _expose_target()
		_goal_pos = world.cell_center(house.x, house.y)  # (as close as the way allows; it stops once in range)
	elif not jeep and truce and _flag_state(seat.team) == "ground" and _own_flag_needs_fetch() and seat.lives.get("jeep", 0) > 0:
		_goal = Goal.HOME  # flag out: swap for the jeep to carry it
		_goal_pos = seat.pad
	elif truce and _vehicle.kind != "asv" and seat.lives.get("asv", 0) > 0 \
			and Projectiles.ASV_MINES_PER_MATCH - int(game.projectiles.asv_mines_left[seat.team]) < 10 and game.ceasefire_left > 45.0:
		_goal = Goal.HOME  # nothing (more) to do here: swap for the ASV and mine the ways in
		_goal_pos = seat.pad
	elif not jeep and _jeep_run_safe(1 - seat.team) and seat.lives.get("jeep", 0) > 0 and not near_base and not _winning_fight():
		_goal = Goal.HOME  # the way is clear: swap for the jeep
		_goal_pos = seat.pad
	elif covered and not _in_range_of(_route_guard(1 - seat.team)) and seat.has_pad and seat.lives.get("helicopter", 0) > 0:
		_goal = Goal.HOME  # a turret we can't get at covers the jeep's way: swap for the helicopter
		_goal_pos = seat.pad
	elif covered and _in_range_of(_route_guard(1 - seat.team)):
		_raid = _route_guard(1 - seat.team)  # clear the turrets covering the jeep's way to the exposed flag
		_goal = Goal.RAID
		_goal_pos = _firing_spot(_raid)
	elif not truce and enemy and (near_base or _role == "hunt" or (enemy_flag == "ground" and not jeep)):
		# (With the enemy flag out and the way clear of turrets, the one thing stopping a jeep run is that vehicle.)
		_goal = Goal.HUNT
		_goal_pos = Vector2(enemy.x, enemy.z)
	elif not truce and (_role == "raid" or enemy == null) and _raid_target().x >= 0:
		# (Nobody out to guard against or hunt: everyone raids until something shows up.)
		_goal = Goal.RAID
		_goal_pos = _firing_spot(_raid)
	elif not truce and not jeep and (_role == "raid" or enemy == null) and _air_raid_left and seat.has_pad \
			and seat.lives.get("helicopter", 0) > 0:
		_goal = Goal.HOME  # what is left is out of our reach (on an island, say): swap for the helicopter
		_goal_pos = seat.pad
	elif not truce and jeep and enemy == null and seat.has_pad:
		_goal = Goal.HOME  # nothing a jeep could do
		_goal_pos = seat.pad
	else:
		_goal = Goal.GUARD
		_bored += 0.0 if truce else THINK_EVERY
		if _bored > _bored_limit:
			_role = "hunt" if randf() < 0.5 else "raid"
		_guard_clock -= THINK_EVERY
		if _guard_pos == Vector2.INF or _guard_clock <= 0.0:
			_guard_clock = GUARD_STAY
			_guard_pos = _pick_guard_spot()
		_goal_pos = _guard_pos
	_stranded = _stranded + THINK_EVERY if _cut_off() else 0.0
	_scuttle = false
	if _goal == Goal.HOME and _stranded >= STRANDED_WAIT and not _vehicle.carrying_flag and not _vehicle.carrying_own_flag:
		# There is no way home any more (the bridge behind us went down): fight on with what we have, then blow
		# ourselves up for a new vehicle, as a person would.
		if not truce and _vehicle.ammo > 0.0 and _vehicle.fuel > 0.0 and _raid_target().x >= 0:
			_goal = Goal.RAID
			_goal_pos = _firing_spot(_raid)
		else:
			_scuttle = true
	if _goal != Goal.GUARD:
		_bored = 0.0
	_pick_target(enemy)
	_repath -= THINK_EVERY
	if _vehicle.kind != "helicopter" and (_repath <= 0.0 or _path_goal == Vector2.INF or _path_goal.distance_to(_goal_pos) > MapWorld.TILE * 1.5):
		_repath = REPATH_EVERY
		_plan(_goal_pos)
		if _goal == Goal.MINE and _fresh_mine == Vector2.INF and _path_over_mine():
			_mine_spots.pop_front()  # (not worth driving over a mine for)
			_think = 0.0


## Whether no way leads from where this ground vehicle is to our pad.
func _cut_off() -> bool:
	if _vehicle.kind == "helicopter" or not seat.has_pad:
		return false
	var areas := _area_map(_vehicle.kind)
	return _area_at(areas, _here()) != _area_at(areas, seat.pad)


## Keeps the water trap going while it makes sense (hard only): a far shore is looked for once, when a tank or ASV
## comes within 22 wu of this retreating jeep, and dropped once we are across or the chaser has fallen back past 40 wu
## (or is gone).
func _update_lure(enemy: Vehicle) -> void:
	var gap := INF
	if enemy != null and enemy.kind in ["tank", "asv"] and not enemy.is_destroyed():
		gap = Vector2(enemy.x, enemy.z).distance_to(_here())
	if _lure != Vector2.INF and (gap > 40.0 or _here().distance_to(_lure) < WAYPOINT_REACH):
		_lure = Vector2.INF  # across, or nobody on our tail: home
	elif gap < 22.0 and not _lure_looked and difficulty == 2:
		_lure_looked = true  # (hard only: the jeep crawls in the shallows, where a chaser that shoots kills it)
		_lure = _water_lure(enemy)


## The water trap, a known player trick in the original: a jeep with a tank or ASV on its tail crosses deep water from
## the shallows, where its floats carry it (`_jeep_floats`) and a ground vehicle driving straight after it drowns (the
## computer's own never follow: `base_cost`). The far shore to head for is the nearest cell within LURE_REACH tiles
## beside deep water that the jeep's planned way crosses deep water to reach, nearer to us than to the chaser, and no
## more than LURE_DETOUR further from home than we are. INF when there is none.
func _water_lure(enemy: Vehicle) -> Vector2:
	var here := _here()
	var from := _clamp_cell(world.cell_at(here.x, here.y))
	var foe := Vector2(enemy.x, enemy.z)
	var home_now := here.distance_to(seat.pad)
	var shores: Array = []
	for row in range(from.y - LURE_REACH, from.y + LURE_REACH + 1):
		for col in range(from.x - LURE_REACH, from.x + LURE_REACH + 1):
			if not world.in_map(col, row) or _centre_level(col, row) == 2:
				continue
			var beside_deep := false
			for d in SIDES:
				if world.in_map(col + d.x, row + d.y) and _centre_level(col + d.x, row + d.y) == 2:
					beside_deep = true
			var p := world.cell_center(col, row)
			if beside_deep and p.distance_to(here) < p.distance_to(foe) and p.distance_to(seat.pad) <= home_now + LURE_DETOUR:
				shores.append([here.distance_squared_to(p), Vector2i(col, row)])
	shores.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var g := _grid("jeep")
	var was_solid := g.is_point_solid(from)
	g.set_point_solid(from, false)
	var found := Vector2.INF
	var tried := 0
	for s in shores:
		var c: Vector2i = s[1]
		if g.is_point_solid(c):
			continue
		tried += 1
		if tried > LURE_TRIES:
			break
		var path := g.get_id_path(from, c)
		var crosses := path.any(func(cell: Vector2i) -> bool: return _centre_level(cell.x, cell.y) == 2)
		if crosses and path.size() <= LURE_REACH * 3:
			found = world.cell_center(c.x, c.y)
			break
	g.set_point_solid(from, was_solid)
	return found


func _enemy_pad() -> Vector2:
	for s in game.seats:
		if s.team != seat.team and s.has_pad:
			return s.pad
	return -seat.pad


## What a raid shoots at, kept until it is knocked out (or can't be got at any more: a bridge went down): see
## `_best_raid`. (−1, −1) when there is nothing left to raid.
func _raid_target() -> Vector2i:
	if _raid.x >= 0 and world.cell_stage(_raid.x, _raid.y) == MapWorld.Stage.INTACT and _in_range_of(_raid):
		return _raid
	_raid = Vector2i(-1, -1)
	if _clock < _no_raid_until:
		return _raid
	_raid = _best_raid(_vehicle.kind, _here())
	if _raid.x < 0:
		_no_raid_until = _clock + NO_RAID_WAIT  # (it looked at everything there is)
		_air_raid_left = _vehicle.kind != "helicopter" and _best_raid("helicopter", _here()).x >= 0
	return _raid


## Nothing for this vehicle to raid: don't look again before this time (s), and whether there is for a helicopter.
var _no_raid_until := 0.0
var _air_raid_left := false
const NO_RAID_WAIT := 3.0


## The target for a raid by a `kind` at `from`: while the enemy flag is hidden, the turrets round the enemy flag house
## that is the least trouble to get at (the drive, and the turrets round it) and then the house itself; otherwise, or
## with no such house left, the nearest enemy turret. Only what a `kind` can get in range of counts.
func _best_raid(kind: String, from: Vector2) -> Vector2i:
	var enemy_team := 1 - seat.team
	var houses: Array = []
	if _flag_state(enemy_team) == "locked":
		houses = [game.flags[enemy_team]["building"]]
	elif _flag_state(enemy_team) == "hidden":
		houses = world.flag_buildings[enemy_team].filter(func(c: Vector2i) -> bool:
			return world.cell_stage(c.x, c.y) == MapWorld.Stage.INTACT)
	var house := _easiest_house(houses, kind, from)
	if house.x < 0:
		return _clear_way(_nearest_in_reach(_enemy_turrets(), kind, from), kind, from)
	var guard := _outermost(_guards_of(house), kind, from)
	return _clear_way(guard if guard.x >= 0 else house, kind, from)


## `target`, or when the way there leads through too much fire (WAY_FIRE_MAX), a turret to knock out first: of those
## that reach the first place under fire on it, the outermost. So a long way through turrets is opened up from this
## end, and is open on the way back too. A jeep can't do that: (−1, −1) (see JEEP_FIRE_MAX).
func _clear_way(target: Vector2i, kind: String, from: Vector2) -> Vector2i:
	if target.x < 0 or difficulty == 0:
		return target
	var way := _way(kind, from, _spot_in_reach(target, kind, from))
	if kind == "jeep":
		return target if _fire_on(way) <= JEEP_FIRE_MAX else Vector2i(-1, -1)
	if _fire_on(way) <= WAY_FIRE_MAX:
		return target
	var tried := 0
	for c in way:
		if _danger_at(c) == 0:
			continue
		var first := _outermost(_covering(world.cell_center(c.x, c.y)), kind, from)
		if first.x >= 0:
			return first
		tried += 1
		if tried == 3:
			break
	return target


## The cells a `kind` passes from `from` to `to`: its planned route, or the straight line for the helicopter.
func _way(kind: String, from: Vector2, to: Vector2) -> Array[Vector2i]:
	var start := _clamp_cell(world.cell_at(from.x, from.y))
	if kind != "helicopter":
		var g := _grid(kind)
		var was_solid := g.is_point_solid(start)
		g.set_point_solid(start, false)
		var path := g.get_id_path(start, _clamp_cell(world.cell_at(to.x, to.y)), true)
		g.set_point_solid(start, was_solid)
		return path
	var out: Array[Vector2i] = []
	var steps := maxi(1, ceili(from.distance_to(to) / MapWorld.TILE))
	for i in steps + 1:
		var p := from.lerp(to, float(i) / steps)
		out.append(_clamp_cell(world.cell_at(p.x, p.y)))
	return out


func _fire_on(way: Array[Vector2i]) -> int:
	var fire := 0
	for c in way:
		fire += _danger_at(c)
	return fire


## Which of `guards` to knock out next: the one with the least fire on the place to do it from, then the nearest. When
## other turrets cover even that place, they are looked at too.
func _outermost(guards: Array, kind: String, from: Vector2) -> Vector2i:
	if difficulty == 0:
		return _nearest_in_reach(guards, kind, from)
	var best := Vector2i(-1, -1)
	var best_spot := Vector2.INF
	var best_cost := INF
	var looked := {}
	var look := guards
	for round in 3:
		for c: Vector2i in look:
			looked[c] = true
			var spot := _spot_in_reach(c, kind, from)
			if spot == Vector2.INF:
				continue
			var cost := _covering(spot).size() * COVER_COST + spot.distance_to(from)
			if cost < best_cost:
				best_cost = cost
				best = c
				best_spot = spot
		if best.x < 0:
			break
		look = _covering(best_spot).filter(func(c: Vector2i) -> bool: return not looked.has(c))
		if look.is_empty():
			break
	return best


## The intact enemy turrets that reach `p`.
func _covering(p: Vector2) -> Array:
	var out: Array = []
	if _danger_near(world.cell_at(p.x, p.y)):
		for c: Vector2i in _enemy_turrets():
			if world.cell_center(c.x, c.y).distance_to(p) <= Turrets.RANGE:
				out.append(c)
	return out


## Whether any turret may reach somewhere in `c` (its own count is for its middle, so the cells round it too).
func _danger_near(c: Vector2i) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if _danger_at(c + Vector2i(dx, dy)) > 0:
				return true
	return false


## How far from its target a `kind` stops to shoot it.
func _gun_reach(kind: String) -> float:
	return TANK_STANDOFF if kind == "tank" and difficulty > 0 else RANGE[kind] * 0.92


## The enemy turrets still intact (looked up again when one falls: a big map has hundreds).
var _turrets_left: Array = []
var _turrets_known := false


func _enemy_turrets() -> Array:
	if not _turrets_known:
		_turrets_known = true
		_turrets_left = world.turrets.filter(func(c: Vector2i) -> bool:
			var owner := world.cell_owner(c.x, c.y)
			return owner >= 0 and owner != seat.team and world.cell_stage(c.x, c.y) == MapWorld.Stage.INTACT)
	return _turrets_left


## The intact enemy turrets within RAID_ESCORT of `house`.
func _guards_of(house: Vector2i) -> Array:
	var hc := world.cell_center(house.x, house.y)
	return _enemy_turrets().filter(func(c: Vector2i) -> bool:
		return world.cell_center(c.x, c.y).distance_to(hc) < RAID_ESCORT)


## Of `houses`, the one with the shortest way there for a `kind` at `from`, every turret round it counted as
## RAID_GUARD_COST more. The straight line picks out the best RAID_ROUTES, and their drives are planned.
func _easiest_house(houses: Array, kind: String, from: Vector2) -> Vector2i:
	var ranked: Array = []
	for house: Vector2i in houses:
		var guards := _guards_of(house).size() * RAID_GUARD_COST
		ranked.append([world.cell_center(house.x, house.y).distance_to(from) + guards, guards, house])
	ranked.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var best := Vector2i(-1, -1)
	var best_cost := INF
	var planned := 0
	for entry in ranked:
		if entry[0] >= best_cost or planned >= RAID_ROUTES:
			break  # (a drive is never shorter than the straight line)
		var spot := _spot_in_reach(entry[2], kind, from)
		if spot == Vector2.INF:
			continue
		planned += 1
		var way := _way(kind, from, spot)
		var cost: float = _length_of(way) + entry[1] + (_fire_on(way) * WAY_FIRE_COST if difficulty > 0 else 0.0)
		if cost < best_cost:
			best_cost = cost
			best = entry[2]
	return best


## How long a way is (wu).
func _length_of(way: Array[Vector2i]) -> float:
	var length := 0.0
	for i in range(1, way.size()):
		length += Vector2(way[i] - way[i - 1]).length() * MapWorld.TILE
	return length


func _nearest_in_reach(cells: Array, kind: String, from: Vector2) -> Vector2i:
	var sorted := cells.duplicate()
	sorted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return world.cell_center(a.x, a.y).distance_squared_to(from) < world.cell_center(b.x, b.y).distance_squared_to(from))
	for c: Vector2i in sorted:
		if _spot_in_reach(c, kind, from) != Vector2.INF:
			return c
	return Vector2i(-1, -1)


## Whether our vehicle can get to somewhere it can shoot `target` from.
func _in_range_of(target: Vector2i) -> bool:
	return _firing_spot(target) != Vector2.INF


func _danger_at(c: Vector2i) -> int:
	return _danger[world.idx(c.x, c.y)] if world.in_map(c.x, c.y) else 0


## Where to shoot `target` from: open ground within our gun's reach of it (not too close), covered by as few enemy
## turrets as possible, then nearest to us. A tank outranges a turret (26 wu against 24), so it can often stand
## clear of the one it is shooting. INF when there is no such place it can drive to. Cached per target; the helicopter
## just uses the target (it hovers in close).
var _spot_for := Vector2i(-1, -1)
var _spot := Vector2.INF
var _spot_areas := -1  # `_areas_made` when it was looked for


func _firing_spot(target: Vector2i) -> Vector2:
	_area_map(_vehicle.kind)  # (first: it may be made anew)
	if target != _spot_for or _spot_areas != _areas_made:
		_spot_for = target
		_spot_areas = _areas_made
		_spot = _spot_in_reach(target, _vehicle.kind, _here())
	return _spot


## `_firing_spot` for a `kind` at `from`.
func _spot_in_reach(target: Vector2i, kind: String, from: Vector2) -> Vector2:
	var tc := world.cell_center(target.x, target.y)
	if kind == "helicopter":
		return tc
	var g := _grid(kind)
	var areas := _area_map(kind)
	var area := _area_at(areas, from)
	if _out_of_reach_for != _areas_made:
		_out_of_reach_for = _areas_made
		_out_of_reach.clear()
	var known := Vector4i(target.x, target.y, area, Game.KINDS.find(kind))
	if _out_of_reach.has(known):
		return Vector2.INF
	var reach := _gun_reach(kind)
	var open := false
	var r := ceili(reach / MapWorld.TILE)
	var best := Vector2.INF
	var best_score := INF
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var c := target + Vector2i(dx, dy)
			if not g.is_in_boundsv(c) or areas[world.idx(c.x, c.y)] != area:
				continue
			open = true
			if g.is_point_solid(c) or g.get_point_weight_scale(c) >= BREACH:
				continue
			var p := world.cell_center(c.x, c.y)
			var d := p.distance_to(tc)
			if d > reach or d < reach * 0.45:
				continue
			var score := _danger_at(c) * 100.0 + p.distance_to(from) * 0.2 + g.get_point_weight_scale(c) * 2.0
			if score < best_score:
				best_score = score
				best = p
	if not open:
		_out_of_reach[known] = true
	return best


## Targets with no ground near them that a kind can drive to from an area (col, row, area, kind), for the areas as they
## are (`_areas_made`): nothing else can change that.
var _out_of_reach := {}
var _out_of_reach_for := -1


## Per grid key: which stretch of connected ground each cell belongs to (numbers from 1; 0 can't be entered), so that
## nothing is sent to a place it can't drive to. Made while the match loads and again when a cell opens or closes for
## good (a bridge shot down, `_area_stale`); `_areas_made` counts those.
var _areas := {}
var _area_stale := {}
var _areas_made := 0


func _area_map(kind: String) -> PackedInt32Array:
	var key := _grid_key(kind)
	_grid(kind)
	if _areas.has(key) and not _area_stale.has(key):
		return _areas[key]
	var cols := MapWorld.COLS
	var rows := MapWorld.ROWS
	var costs: PackedFloat32Array = _costs[key]
	var areas := PackedInt32Array()
	areas.resize(cols * rows)
	var stack := PackedInt32Array()
	stack.resize(cols * rows)
	var area := 0
	for first in cols * rows:
		if areas[first] != 0 or is_inf(costs[first]):
			continue
		area += 1
		areas[first] = area
		stack[0] = first
		var n := 1
		while n > 0:
			n -= 1
			var i := stack[n]
			var col := i % cols
			if col > 0 and areas[i - 1] == 0 and not is_inf(costs[i - 1]):
				areas[i - 1] = area
				stack[n] = i - 1
				n += 1
			if col < cols - 1 and areas[i + 1] == 0 and not is_inf(costs[i + 1]):
				areas[i + 1] = area
				stack[n] = i + 1
				n += 1
			if i >= cols and areas[i - cols] == 0 and not is_inf(costs[i - cols]):
				areas[i - cols] = area
				stack[n] = i - cols
				n += 1
			if i < cols * (rows - 1) and areas[i + cols] == 0 and not is_inf(costs[i + cols]):
				areas[i + cols] = area
				stack[n] = i + cols
				n += 1
	_areas[key] = areas
	_area_stale.erase(key)
	_areas_made += 1
	return areas


## The area a vehicle at `p` can drive in: its cell's, or the biggest beside it when that one can't be entered (our
## bunker, the edge of deep water).
func _area_at(areas: PackedInt32Array, p: Vector2) -> int:
	var c := _clamp_cell(world.cell_at(p.x, p.y))
	var here := areas[world.idx(c.x, c.y)]
	if here > 0:
		return here
	var best := 0
	var most := 0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if world.in_map(c.x + dx, c.y + dy):
				var a := areas[world.idx(c.x + dx, c.y + dy)]
				if a > 0 and a != best and areas.count(a) > most:
					best = a
					most = areas.count(a)
	return best if best > 0 else -1


## The depot this tank or ASV is filling up at, or on its way to, else (−1, −1).
var _supply := Vector2i(-1, -1)
## Seconds without getting nearer to it or anything flowing in, how far it was still to go and what we had at the last
## look, and the depots this vehicle has given up on.
var _supply_clock := 0.0
var _supply_left := INF
var _supply_stock := 0.0
var _supply_duds := {}


## Whether to fill up at a depot now (`_supply`): low on fuel or ammo with a working depot for it close by, or about to
## go home for that alone with one nearer than home. Not a badly hurt vehicle (a depot repairs nothing), not under
## fire from a turret, and not while there is someone to fight (`busy`: our base or flag is threatened).
func _find_supply(enemy: Vehicle, busy: bool) -> bool:
	var v := _vehicle
	var was := _supply
	_supply = Vector2i(-1, -1)
	if v.kind not in ["tank", "asv"] or v.health < v.max_health * 0.4 or busy:
		return false
	if enemy and Vector2(enemy.x, enemy.z).distance_to(_here()) < RANGE["tank"] * 1.2 and v.ammo > 0.0:
		return false
	if was.x >= 0 and _supply_works(was) and not _supplied(was):
		var stock := v.fuel + v.ammo + v.ammo2
		var left := _here().distance_to(_supply_stop(was)) + maxf(0.0, _path.size() - _path_i) * MapWorld.TILE
		if left < _supply_left - 1.0 or (stock > _supply_stock and left < MapWorld.TILE * 3.0):
			_supply_clock = 0.0
			_supply_left = left
		_supply_stock = stock
		_supply_clock += THINK_EVERY
		if _supply_clock < SUPPLY_PATIENCE:
			_supply = was
			return true
		_supply_duds[was] = true  # nothing comes of it (a wall in the way, say): this vehicle won't try it again
	if _goal == Goal.HOME:
		return false  # (already on its way home, maybe for the jeep: no stops)
	_supply_clock = 0.0
	_supply_left = INF
	var far := SUPPLY_DETOUR
	if v.fuel < v.max_fuel * 0.22 or v.ammo <= AMMO_RESERVE:
		far = maxf(far, _here().distance_to(seat.pad) if seat.has_pad else INF)
	var wants := []
	if v.fuel < v.max_fuel * SUPPLY_FUEL:
		wants.append("fuelDepot")
	if v.ammo < float(v.stats["primaryAmmoMax"]) * SUPPLY_AMMO:
		wants.append("ammoDepot")
	for d in world.depots:
		var cell: Vector2i = d["cell"]
		var away := world.cell_center(cell.x, cell.y).distance_to(_here())
		if d["kind"] in wants and away < far and not _supply_duds.has(cell) and _supply_works(cell):
			far = away
			_supply = cell
	return _supply.x >= 0


## A depot that stands, with its pad where we can drive to and out of the reach of enemy turrets.
func _supply_works(cell: Vector2i) -> bool:
	if world.cell_stage(cell.x, cell.y) == MapWorld.Stage.DESTROYED:
		return false
	var stop := _supply_stop(cell)
	var pad := world.cell_at(stop.x, stop.y)
	var areas := _area_map(_vehicle.kind)
	return world.in_map(pad.x, pad.y) and _danger_at(pad) == 0 and _mine_danger[world.idx(pad.x, pad.y)] == 0 \
			and areas[world.idx(pad.x, pad.y)] == _area_at(areas, _here())


func _supply_stop(cell: Vector2i) -> Vector2:
	var centre := world.cell_center(cell.x, cell.y)
	var out := world.depot_entry(cell.x, cell.y)
	for at in SUPPLY_STOPS:
		var p := centre + out * at.x + Vector2(-out.y, out.x) * at.y
		if _served_by(p, cell, 0.3):
			return p
	return centre + out * SUPPLY_STOPS[0].x


## Whether a vehicle standing at `p` is served by the depot at `cell`: on its pad and on no other's. Where two pads
## overlap only one of the depots gives anything (`Game._check_depots`), even when we are full of what it has.
## `margin`: how far inside the one pad and clear of the others.
func _served_by(p: Vector2, cell: Vector2i, margin: float = 0.0) -> bool:
	for d in world.depots:
		var c: Vector2i = d["cell"]
		if c != cell and world.cell_stage(c.x, c.y) == MapWorld.Stage.DESTROYED:
			continue
		if game.on_depot_pad(p, c, -margin if c == cell else margin) != (c == cell):
			return false
	return true


## Full of what the depot at `cell` gives (an ASV's mines come from our own stock, never from a depot).
func _supplied(cell: Vector2i) -> bool:
	var v := _vehicle
	for d in world.depots:
		if d["cell"] == cell and d["kind"] == "fuelDepot":
			return v.fuel >= v.max_fuel - 0.5
	return v.ammo >= float(v.stats["primaryAmmoMax"]) and (v.kind == "asv" or v.ammo2 >= float(v.stats["secondaryAmmoMax"]))


func _nearest(cells: Array, to: Vector2) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := INF
	for c in cells:
		var d := world.cell_center(c.x, c.y).distance_to(to)
		if d < best_d:
			best_d = d
			best = c
	return best


## On the way in from the enemy base: ahead of our flag, at least four tiles out from our bunker, nudged a little
## at random, on open ground, and some way from where we are (`GUARD_STEP`).
func _pick_guard_spot() -> Vector2:
	var flag := _home_flag()
	var dir := (_enemy_pad() - flag).normalized()
	var centre := flag + dir * 6.0 * MapWorld.TILE
	for i in 6:
		if centre.distance_to(seat.pad) >= 4.0 * MapWorld.TILE:
			break
		centre += dir * MapWorld.TILE
	var middle := centre
	for i in 8:
		centre = middle + Vector2(randf_range(-2.5, 2.5), randf_range(-2.5, 2.5)) * MapWorld.TILE
		if centre.distance_to(_here()) >= GUARD_STEP:
			break
	if _vehicle.kind == "helicopter":
		return centre
	var g := _grid(_vehicle.kind)
	var c0 := world.cell_at(centre.x, centre.y)
	for r in 8:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c := c0 + Vector2i(dx, dy)
				if g.is_in_boundsv(c) and not g.is_point_solid(c) and g.get_point_weight_scale(c) < 1.5:
					return world.cell_center(c.x, c.y)
	return seat.pad


## Guns: the enemy vehicle in reach, else the wall we are breaking through, else an enemy turret in reach.
func _pick_target(enemy: Vehicle) -> void:
	var here := _here()
	var reach: float = RANGE[_vehicle.kind]
	var prev := _target
	_target = null
	_shoot_cell = Vector2i(-1, -1)
	if enemy and Vector2(enemy.x, enemy.z).distance_to(here) < reach * 1.15 and _can_hit(enemy):
		_target = enemy
	if game.in_ceasefire():
		_target = null  # rounds would pass straight through
	if _goal == Goal.EXPOSE and _expose.x >= 0:
		_target = null
		_shoot_cell = _expose
		return
	if _target != prev:
		_seen = 0.0
	if _target:
		return
	if _breach.x >= 0:
		_shoot_cell = _breach
		return
	if game.in_ceasefire():
		return
	if _vehicle.kind == "jeep" or (_vehicle.kind != "helicopter" and _vehicle.ammo <= AMMO_RESERVE and _stranded < STRANDED_WAIT):
		return
	var best := reach * (1.6 if _vehicle.kind == "helicopter" else 1.0)
	if _goal == Goal.RAID and _raid.x >= 0 and world.cell_center(_raid.x, _raid.y).distance_to(here) < best:
		_shoot_cell = _raid
		return
	for cell in world.turrets:
		if world.cell_stage(cell.x, cell.y) != MapWorld.Stage.INTACT or world.cell_owner(cell.x, cell.y) == seat.team:
			continue
		var d := world.cell_center(cell.x, cell.y).distance_to(here)
		if d < best:
			best = d
			_shoot_cell = cell


## Our guns go for a drone that is after us, unless there is an enemy vehicle nearer. (A jeep has nothing that reaches
## one.)
func _watch_drones(dt: float) -> void:
	_drone = {}
	if _vehicle.kind != "jeep" and _vehicle.ammo > 0.0:
		var here := _here()
		var d := game.hazards.drone_after(_vehicle)
		if not d.is_empty():
			var away := here.distance_to(d["pos"])
			if away < DRONE_REACH and (_target == null or away < here.distance_to(Vector2(_target.x, _target.z))):
				_drone = d
	_drone_seen = _drone_seen + dt if not _drone.is_empty() else 0.0


## Jeep grenades only reach the ground; helicopter shells reach everything.
func _can_hit(enemy: Vehicle) -> bool:
	return not (_vehicle.kind == "jeep" and enemy.is_airborne())


# ── ground vehicles ───────────────────────────────────────────────────────────


func _drive_ground(dt: float) -> Dictionary:
	var v := _vehicle
	var here := _here()
	if _fresh_mine != Vector2.INF:
		var off := _leave_mine(here)
		if not off.is_empty():
			return off
	if _unstick > 0.0:
		_unstick -= dt
		if _near_mine(here + _ahead(v.heading) * _unstick_throttle, here):
			_unstick_throttle = -_unstick_throttle  # not onto a mine: the other way, or only turn
		var go := 0.0 if _near_mine(here + _ahead(v.heading) * _unstick_throttle, here) else _unstick_throttle
		return {"throttle": go, "steer": _unstick_steer, "turret": _turret_input()}
	if _give_way > 0.0:
		_give_way -= dt
		return {"throttle": 0.0, "steer": 0.0, "turret": _turret_input()}
	var cell_now := world.cell_at(here.x, here.y)
	if _trail.is_empty() or _trail[-1] != cell_now:
		_trail.append(cell_now)
		if _trail.size() > 30:
			_trail.pop_front()
	_vehicle_block_clock -= dt
	if _vehicle_block_clock <= 0.0:
		_vehicle_blocks = 0
	if _back_out != Vector2.INF:
		# Reverse straight back along our own trail (we came that way, so it is clear), then wait.
		var away := here - _back_out
		if away.length() < 1.5 or _vehicle_block_clock < 12.0:
			_back_out = Vector2.INF
			_give_way = randf_range(2.0, 4.0)
			_path.clear()
			_path_goal = Vector2.INF
			_repath = 0.0
			return {"throttle": 0.0, "steer": 0.0, "turret": _turret_input()}
		var back_err := angle_difference(v.heading, atan2(away.x, away.y))  # point our tail at it
		return {"throttle": -1.0 if absf(back_err) < 0.6 else 0.0, "steer": clampf(back_err * 2.5, -1.0, 1.0), "turret": _turret_input()}
	var dest := _next_waypoint(here)
	_breach = _breach_cell(here)
	if _breach.x >= 0 and v.kind != "jeep" and v.ammo <= 0.0:
		_go_round(_breach)
		return {"throttle": 0.0, "steer": 0.0, "turret": _turret_input()}
	if _escape.x >= 0:
		if not world.cell_blocks(_escape.x, _escape.y, v.kind, seat.team, false):
			_escape = Vector2i(-1, -1)  # shot clear
			_stuck_count = 0
			_repath = 0.0
		else:
			_breach = _escape
	var hold := false
	# (An ASV also stops to fight on its way to guard or raid: it can't aim while it drives somewhere else.)
	var fights := _goal == Goal.HUNT or (v.kind == "asv" and _goal in [Goal.GUARD, Goal.RAID])
	if fights and _target and v.kind != "jeep":
		hold = here.distance_to(Vector2(_target.x, _target.z)) < RANGE[v.kind] * 0.7
	if v.kind == "asv" and not _drone.is_empty():
		hold = true  # (its launcher is fixed: it has to stand and turn to hit one)
	var low := world.solid_class(_breach.x, _breach.y) if _breach.x >= 0 and v.kind != "jeep" else ""
	if low == "bush" or (low == "tent" and v.kind == "asv"):
		# A bush stops a tank or ASV only when it is too slow to crush it, and rounds fly over one that low (the
		# ASV's over a tent too):
		# back off straight, then drive through it.
		var bc := world.cell_center(_breach.x, _breach.y)
		if v.horizontal_speed < 1.0 and bc.distance_to(here) < 5.0:
			var tries: int = _bush_tries.get(_breach, 0) + 1
			_bush_tries[_breach] = tries
			if tries > 2:
				_block_cell(_breach)  # no run-up room: treat it as solid and find another way
				if _escape == _breach:
					_escape = Vector2i(-1, -1)  # (nor shoot at it to get clear: that is what we were at)
					_stuck_count = 0
				_breach = Vector2i(-1, -1)
				return {"throttle": 0.0, "steer": 0.0, "turret": _turret_input()}
			_unstick = 0.8
			_unstick_steer = 0.0
			_unstick_throttle = -1.0
			return {"throttle": -1.0, "steer": 0.0, "turret": _turret_input()}
		_breach = Vector2i(-1, -1)
	if _breach.x >= 0 and world.cell_center(_breach.x, _breach.y).distance_to(here) < (6.5 if v.kind != "jeep" else 5.0):
		# (A grenade goes for what the jeep has run into, not for what is ahead: it drives up against it first.)
		hold = v.kind != "jeep" or v.touched_cell == _breach
		dest = world.cell_center(_breach.x, _breach.y) if v.kind != "jeep" else world.cell_box_center(_breach.x, _breach.y)
	if _goal == Goal.HOME and seat.pad_armed and here.distance_to(seat.pad) < 8.0 and _clear_to_pad(here):
		var parking := _park_on_pad(here)
		_watch_stuck(here, parking["throttle"], parking["steer"], dt)
		return parking
	if _goal == Goal.GUARD and here.distance_to(_goal_pos) < MapWorld.TILE * 0.5:
		hold = true
	if _goal == Goal.SUPPLY and _supply.x >= 0 and here.distance_to(_goal_pos) < MapWorld.TILE * 1.5 and _breach.x < 0:
		dest = _goal_pos  # the last bit straight onto the depot's pad, and stand there till it has filled us up
		hold = here.distance_to(_goal_pos) < 0.7 and _served_by(here, _supply)
	if _goal == Goal.EXPOSE and _expose.x >= 0 and world.cell_center(_expose.x, _expose.y).distance_to(here) < RANGE[v.kind] * 0.9 \
			and here.distance_to(seat.pad) > PAD_SAFE + 1.5:
		hold = true
		dest = world.cell_center(_expose.x, _expose.y)
	elif _goal == Goal.EXPOSE and dest == Vector2.INF and _path_goal != Vector2.INF and _path.size() <= _path_i:
		_hideout = Vector2.INF  # the way there is gone (a cell we drowned in, say): forget moving the flag
		_expose = Vector2i(-1, -1)
		_think = 0.0
	var drop := false
	if _goal == Goal.HIDE and here.distance_to(_goal_pos) < 2.5 and v.carrying_own_flag:
		drop = true  # (it lands 2.5 wu behind us)
		_flag_moved = true
		_retreating = true  # job done: home and down the lift
		_think = 0.0
	var lay := false
	var lay_turn := 0.0
	if _goal == Goal.MINE and here.distance_to(_goal_pos) < 2.6 and _lay_cooldown <= 0.0 and v.ammo2 > 0.0:
		if _home_dir == Vector2.INF:
			_home_dir = _way_home(here)
		lay_turn = _way_off_mine(here, Vector2.INF)
		if lay_turn == 0.0 and _shuts_us_in(here - _ahead(v.heading) * Projectiles.MINE_LAY_BEHIND):
			lay_turn = INF
		if lay_turn == 0.0:
			lay = true  # it drops 2.5 wu behind us, on the way the enemy comes
			_lay_cooldown = Vehicle.MINE_COOLDOWN + 0.1  # the ASV won't drop another sooner
			_fresh_mine = here - _ahead(v.heading) * Projectiles.MINE_LAY_BEHIND
		if lay or lay_turn == INF:  # (INF: a mine here would be the end of us, or of our way out)
			_home_dir = Vector2.INF
			if not _mine_spots.is_empty():
				_mine_spots.pop_front()
			_think = 0.0
	# Raiding: shoot from the firing spot (or anywhere in reach that is no more exposed than it).
	if _goal == Goal.RAID and _shoot_cell == _raid and _raid.x >= 0 \
			and world.cell_center(_raid.x, _raid.y).distance_to(here) < maxf(_gun_reach(v.kind), RANGE[v.kind] * 0.95):
		hold = hold or here.distance_to(_goal_pos) < 1.2 or _covering(here).size() <= _covering(_goal_pos).size()
	if dest == Vector2.INF:
		hold = true
	# Never park on our own pad: fire buttons there mean "take me down", and that only works once the pad is armed
	# (we have been more than PAD_ARM_DIST away), so drive clear first, even when we want to go straight back down.
	if not seat.pad_armed:
		hold = false
		if dest == Vector2.INF or _goal == Goal.HOME:
			dest = _clear_of_pad()
	elif hold and _goal != Goal.HOME and here.distance_to(seat.pad) < PAD_SAFE + 1.5:
		hold = false  # we hold fire this close to our pad (see PAD_SAFE): don't stop here to fight
		dest = _clear_of_pad()
	var to := dest - here if dest != Vector2.INF else Vector2.ZERO
	var err := angle_difference(v.heading, atan2(to.x, to.y)) if to.length() > 0.01 else 0.0
	var steer := clampf(err * 2.5, -1.0, 1.0)
	var throttle := 1.0
	if v.kind == "jeep":
		if hold:
			throttle = 0.0
			steer = 0.0
	elif hold:
		throttle = 0.0
		steer = steer if _breach.x >= 0 and absf(err) > 0.2 and _escape.x < 0 else 0.0  # (wedged: the turret aims)
		if v.kind == "asv":
			steer = _hull_aim(steer)
		# Anti-air rounds climb for ~2 tiles (the ASV's ~1) before they reach a helicopter's height: too close, back off.
		if _drone.is_empty() and _target and _target.is_airborne() and here.distance_to(Vector2(_target.x, _target.z)) < AA_MIN_RANGE[v.kind]:
			throttle = -1.0
		elif _drone.is_empty() and _target and v.kind == "asv" and _target.kind != "asv" and not _target.is_airborne() \
				and here.distance_to(Vector2(_target.x, _target.z)) < ASV_MIN_RANGE:
			throttle = -1.0
	elif absf(err) > 1.0:
		throttle = 0.0  # pivot first
	elif absf(err) > 0.45:
		throttle = 0.5
	# Ease off before a sharp turn (onto a bridge, round a corner) so we don't overshoot into the water or a wall.
	if not hold and throttle > 0.0 and dest != Vector2.INF:
		var limit := _corner_speed(here, dest)
		if v.kind == "jeep" and absf(err) > 0.5:
			limit = minf(limit, JEEP_TURN_SPEED)  # still swinging round: at speed it would run wide into a house
		if v.drive_speed > limit + 1.5:
			throttle = -1.0  # brake (the jeep would drive on with the throttle merely released while steering)
		elif v.drive_speed > limit:
			throttle = 0.0 if v.kind != "jeep" else 0.2
	var floats := {}
	if v.kind == "jeep":
		floats = _jeep_floats()
		if floats.get("wait", false):
			throttle = -1.0 if v.drive_speed > 0.4 else 0.0  # brake with reverse
			steer = 0.0
		elif floats.get("crawl", false):
			throttle = 1.0 if v.drive_speed < 2.0 else (0.0 if v.drive_speed < 3.5 else -1.0)
			steer = clampf(steer, -0.3, 0.3) if v.drive_speed < 1.0 else steer
	if lay_turn != 0.0 and lay_turn != INF:
		throttle = 0.0 if v.drive_speed < 0.5 else -1.0  # on the spot, but no room ahead: turn to where there is first
		steer = signf(lay_turn)
	_watch_stuck(here, throttle, steer, dt)
	var out := {"throttle": throttle, "steer": steer, "turret": _turret_input(), "strafe": 0.0}
	if floats.get("toggle", false):
		out["secondary"] = true
	if lay or drop:
		out["tertiary"] = true
	return out


## A mine arms 2.6 s after it is dropped and goes off under its own side too. So the ASV that dropped one drives
## straight on till it is clear of it, whatever it wants next: turning for the next spot right there, it would still
## be on top of it when it arms. Empty once clear (or when it can't get away like this: then the usual driving goes on).
func _leave_mine(here: Vector2) -> Dictionary:
	var turn := INF
	if here.distance_to(_fresh_mine) < MINE_CLEAR and _lay_cooldown > 0.0:
		turn = _way_off_mine(here, _fresh_mine)
	if turn == INF:
		_fresh_mine = Vector2.INF
		_mine_clock = 0.0  # the paths have to know of it before the next one is looked for
		_think = 0.0
		_repath = 0.0
		return {}
	var steer := clampf(turn * 2.5, -1.0, 1.0)
	return {"throttle": 1.0 if absf(turn) < 0.5 else 0.0, "steer": steer, "turret": _turret_input()}


## How far to turn (radians, the least it can) to drive straight clear of the mine at `mine`, or of one dropped here
## (INF: it lies behind us, whichever way we face): 0 when the way ahead is free, INF when there is no way. A mine still
## to be dropped must not lie between us and home: in a street or on a bridge we would have to drive back over it.
func _way_off_mine(here: Vector2, mine: Vector2) -> float:
	for i in 16:
		var turn := ceilf(i * 0.5) * PI / 8.0 * (1.0 if i % 2 == 0 else -1.0)
		var ahead := _ahead(_vehicle.heading + turn)
		var from := mine if mine != Vector2.INF else here - ahead * Projectiles.MINE_LAY_BEHIND
		if mine == Vector2.INF and ahead.dot(_home_dir) < -0.1:
			continue
		if _runs_clear(here, ahead, from, mine == Vector2.INF):
			return turn
	return INF


## The direction the way to our pad starts in from `here`, a couple of tiles along it.
func _way_home(here: Vector2) -> Vector2:
	var pad := _clamp_cell(world.cell_at(seat.pad.x, seat.pad.y))
	var route := _grid("ground").get_id_path(_clamp_cell(world.cell_at(here.x, here.y)), pad, true)
	if route.size() < 2:
		return Vector2.ZERO
	var c := route[mini(2, route.size() - 1)]
	return (world.cell_center(c.x, c.y) - here).normalized()


## Whether the planned way comes within a mine's trigger that we are not in already.
func _path_over_mine() -> bool:
	var reach: float = Projectiles.MINE_TRIGGER + _vehicle.radius
	for p: Vector2 in _mine_cells.values():
		var at := _here()
		var now := at.distance_to(p)
		for i in range(_path_i, _path.size()):
			var next := world.cell_center(_path[i].x, _path[i].y)
			var near := Geometry2D.get_closest_point_to_segment(p, at, next).distance_to(p)
			if near < reach and near < now - 0.5:
				return true
			at = next
	return false


## Whether driving straight along `ahead` takes this ASV out of reach of the mine at `mine`, with no wall, water,
## vehicle or other mine in the way. Before the mine is dropped there has to be some room to spare (`choosy`), and room
## to turn where that ends: with its nose against a wall it could only back up, onto the mine.
func _runs_clear(here: Vector2, ahead: Vector2, mine: Vector2, choosy: bool) -> bool:
	if ahead.dot(here - mine) < 0.0:
		return false  # (over the mine)
	var fp: Array = Vehicle.FOOTPRINT[_vehicle.kind]
	var heading := atan2(ahead.x, ahead.y)
	var side: float = fp[2] + (0.2 if choosy else 0.0)
	var at := here
	while at.distance_to(mine) < MINE_CLEAR + (1.0 if choosy else 0.0):
		var next := at + ahead * 0.5
		var nose := next + ahead * float(fp[0])
		if world.water_level(nose.x, nose.y) > 0 \
				or world.rect_blocked(next.x, next.y, heading, fp[0], fp[1], side, _vehicle.kind, seat.team, _crushing()):
			return false
		if _near_mine(next, at, mine):
			return false
		for other in game.seats:
			var ov := other.vehicle
			if ov and ov != _vehicle and not ov.is_airborne() \
					and Vector2(ov.x, ov.z).distance_to(next) < ov.radius + _vehicle.radius:
				return false
		at = next
	for i in 4 if choosy else 0:
		if world.rect_blocked(at.x, at.y, heading + i * PI / 4.0, fp[0], fp[1], fp[2], _vehicle.kind, seat.team, false):
			return false
	return true


## Whether going from `here` to `there` comes too close to a mine (but the one at `but`), closer than we are.
func _near_mine(there: Vector2, here: Vector2, but := Vector2.INF) -> bool:
	for p: Vector2 in _mine_cells.values():
		var d := p.distance_to(there)
		if d < MINE_CLEAR and d < p.distance_to(here) and p.distance_to(but) > 0.5:
			return true
	return false


## Whether a mine at `p` would close the way from our pad to the enemy's: our own vehicles have to get out there too.
func _shuts_us_in(p: Vector2) -> bool:
	var from := _clamp_cell(world.cell_at(seat.pad.x, seat.pad.y))
	var ep := _enemy_pad()
	_stamp_mine(p, 1)
	var route := _grid("ground").get_id_path(from, _clamp_cell(world.cell_at(ep.x, ep.y)), true)
	var shut := route.any(func(c: Vector2i) -> bool: return _mine_danger[world.idx(c.x, c.y)] > 0)
	_stamp_mine(p, -1)
	return shut


## The way a vehicle with this heading faces.
func _ahead(heading: float) -> Vector2:
	return Vector2(sin(heading), cos(heading))


## Pressed against something (driving without moving, or turning on the spot with the hull against a wall, which
## the game refuses): back off one way or the other and swing round, then plan again.
func _watch_stuck(here: Vector2, throttle: float, steer: float, dt: float) -> void:
	var v := _vehicle
	var turned := absf(angle_difference(_last_heading, v.heading))
	_last_heading = v.heading
	# (A small turn counts too: an ASV wedged a hair off its target would wait for ever to line up its shot.)
	var pivot_locked := throttle == 0.0 and absf(steer) > 0.15 and turned < 0.0005
	if (throttle != 0.0 and v.horizontal_speed < 0.4) or pivot_locked:
		_stuck += dt * (1.6 if pivot_locked else 1.0)
		if _stuck > 0.9:
			_stuck = 0.0
			_note_stuck(here)
			_unstick = randf_range(0.5, 0.9)
			_unstick_steer = -1.0 if randf() < 0.5 else 1.0
			_unstick_throttle = -_unstick_throttle if pivot_locked else -1.0
			_repath = 0.0
			var blocker := _vehicle_ahead(here)
			if blocker:
				_unstick = randf_range(1.0, 1.8)  # back right off, nearly straight, then let it by
				_unstick_steer *= 0.4
				_unstick_throttle = -1.0
				_give_way = randf_range(0.4, 3.0)
				_vehicle_blocks += 1
				_vehicle_block_clock = 20.0
				if _vehicle_blocks >= 2 and _trail.size() > 2 and _should_yield(blocker):
					# A narrow way: back out far enough to let it pass (one of two computers yields; always to a person).
					_back_out = world.cell_center(_trail[maxi(0, _trail.size() - 7)].x, _trail[maxi(0, _trail.size() - 7)].y)
					_unstick = 0.0
					_give_way = 0.0
					_vehicle_blocks = 0
				elif _vehicle_blocks >= 2:
					_block_around(blocker)
	else:
		_stuck = 0.0


## Jeep floats (secondary toggles them, `Vehicle._handle_weapons`): blow them up on shallow water before deep water
## on the path (deep water drowns a jeep in about half a second; the floats hold it up from the press, though they
## take a second to fill), and let them down once back on land or shallows with no deep water ahead (on land they
## leave the jeep crawling). Returns "toggle" (press secondary this frame) and "wait" (hold still).
func _jeep_floats() -> Dictionary:
	var v := _vehicle
	var level := world.water_level(v.x, v.z)
	# Walk the route ahead a metre at a time (deep water starts part-way into a tile).
	var deep_ahead := false
	var at := _here()
	var left := 10.0
	var prev_level := level
	var dry_from := Vector2.INF
	for i in range(_path_i, mini(_path_i + 4, _path.size())):
		var to := world.cell_center(_path[i].x, _path[i].y)
		var seg := at.distance_to(to)
		var n := ceili(minf(seg, left))
		for k in range(1, n + 1):
			var p := at.move_toward(to, float(k))
			var lv := world.water_level(p.x, p.y)
			if lv == 2 and prev_level == 0 and not v.tires_inflated:
				# Land straight into deep water, no shallows to stop in and fill the floats: not this way.
				_block_for_jeep(world.cell_at(p.x, p.y))
				return {"wait": true}
			if v.tires_inflated and level >= 1:
				# Afloat: a short dry strip (a bridge) with deep water past it can't be crossed (the floats crawl on
				# land and can't be filled again over deep water), so keep off it.
				if lv == 0 and dry_from == Vector2.INF:
					dry_from = p
				elif lv == 2 and dry_from != Vector2.INF:
					if dry_from.distance_to(p) < 8.0:
						_block_for_jeep(world.cell_at(dry_from.x, dry_from.y))
						return {}
					dry_from = Vector2.INF
				elif lv == 1:
					dry_from = Vector2.INF
			prev_level = lv
			if lv == 2:
				deep_ahead = true
		left -= seg
		at = to
		if deep_ahead or left <= 0.0:
			break
	if not v.tires_inflated:
		if (deep_ahead or level == 2) and level >= 1:
			return {"toggle": _pulse, "wait": true}  # first shallows: stop and blow them up
		if deep_ahead:
			return {"crawl": true}  # still on land: creep up so we stop in the shallows, not past them
		return {}
	if level == 0 or (level < 2 and not deep_ahead):
		return {"toggle": _pulse}  # shallows or land with no deep water ahead: down again (they can't over deep water)
	return {}


## Where vehicles of ours drowned.
var _drowned_at: Array[Vector2] = []


## Whatever drowned our last vehicle there (a shore with no shallows, water deeper than the tiles say), the next
## one of its kind goes round: block the spot and the cells round it for good. Unless that cuts us off from most of what
## we could drive to (it slid off the only causeway, say): then it is let go once per place (`_drowned_at`).
func _remember_drowning(v: Vehicle) -> void:
	var key := _grid_key(v.kind)
	if not _grids.has(key):
		return
	var c0 := world.cell_at(v.x, v.z)
	var at := Vector2(v.x, v.z)
	var again := _drowned_at.any(func(p: Vector2) -> bool: return p.distance_to(at) < MapWorld.TILE * 2.0)
	_drowned_at.append(at)
	if not again and _cuts_off(v.kind, c0):
		return
	var costs: PackedFloat32Array = _costs[key]
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if world.in_map(c0.x + dx, c0.y + dy):
				_forbidden[_forbid_key(key, c0.x + dx, c0.y + dy)] = true
				_area_stale[key] = true
				costs[world.idx(c0.x + dx, c0.y + dy)] = INF
	_costs[key] = costs
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			if world.in_map(c0.x + dx, c0.y + dy):
				_apply_cell(key, c0.x + dx, c0.y + dy)


## Whether closing `c0` and the cells round it leaves less than half of the ground a `kind` can drive to from our pad.
func _cuts_off(kind: String, c0: Vector2i) -> bool:
	var key := _grid_key(kind)
	var areas := _area_map(kind)
	var before := areas.count(_area_at(areas, seat.pad))
	var costs: PackedFloat32Array = _costs[key]
	var shut := costs.duplicate()
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if world.in_map(c0.x + dx, c0.y + dy):
				shut[world.idx(c0.x + dx, c0.y + dy)] = INF
	_costs[key] = shut
	_area_stale[key] = true
	var closed := _area_map(kind)
	var after := closed.count(_area_at(closed, seat.pad))
	_costs[key] = costs
	_area_stale[key] = true
	return after * 2 < before


func _block_for_jeep(cell: Vector2i) -> void:
	if not _grids.has("jeep") or not world.in_map(cell.x, cell.y):
		return
	var costs: PackedFloat32Array = _costs["jeep"]
	_forbidden[_forbid_key("jeep", cell.x, cell.y)] = true
	_area_stale["jeep"] = true
	costs[world.idx(cell.x, cell.y)] = INF
	_costs["jeep"] = costs
	_apply_cell("jeep", cell.x, cell.y)
	_repath = 0.0
	_think = 0.0


## Whether our hull fits the whole straight way to the pad. If not (a rock by the pad, say), the planned route goes
## round it; driven straight at, it would hold us there for good.
func _clear_to_pad(here: Vector2) -> bool:
	var to := seat.pad - here
	var d := to.length()
	if d < Game.PAD_ENTER_DIST:
		return true
	var fp: Array = Vehicle.FOOTPRINT[_vehicle.kind]
	var heading := atan2(to.x, to.y)
	for i in ceili(d):
		var p := here + to * (i / d)
		if world.rect_blocked(p.x, p.y, heading, fp[0], fp[1], fp[2], _vehicle.kind, seat.team, false):
			return false
	return true


## Slow onto our bunker pad, then press fire to ride the lift down.
func _park_on_pad(here: Vector2) -> Dictionary:
	var v := _vehicle
	var to := seat.pad - here
	var err := angle_difference(v.heading, atan2(to.x, to.y))
	var d := to.length()
	if d < Game.PAD_ENTER_DIST * 0.8 and v.horizontal_speed < 4.0:
		return {"throttle": 0.0, "steer": 0.0, "primary": _pulse}
	var throttle := 0.0
	if v.kind == "jeep":
		throttle = -1.0 if v.drive_speed > 3.0 else (1.0 if absf(err) < 0.5 else 0.0)
		return {"throttle": throttle, "steer": clampf(err * 2.0, -1.0, 1.0) if v.drive_speed > 0.5 or throttle > 0.0 else 0.0}
	if absf(err) > 0.5:
		return {"throttle": 0.0, "steer": clampf(err * 2.5, -1.0, 1.0)}
	throttle = clampf(d / 4.0, 0.35, 1.0) if v.drive_speed < 4.0 else 0.0
	return {"throttle": throttle, "steer": clampf(err * 2.5, -1.0, 1.0)}


## The jeep's speed while it is turning to its next waypoint (as slow as `_corner_speed` takes a dry bend).
const JEEP_TURN_SPEED := 5.5


## Top speed for the bend at the coming waypoint: full on the straight, slower the sharper the turn and the closer it
## is, slowest where a slip would put us in deep water.
func _corner_speed(here: Vector2, dest: Vector2) -> float:
	var top := _vehicle.move_speed * 1.2
	if _path_i + 1 >= _path.size():
		return top
	var nxt := world.cell_center(_path[_path_i + 1].x, _path[_path_i + 1].y)
	var a := dest - here
	var b := nxt - dest
	if a.length() < 0.1 or b.length() < 0.1:
		return top
	var turn := absf(a.angle_to(b))
	if turn < 0.5 or a.length() > 10.0:
		return top
	var wet := false
	for d in [Vector2(4, 0), Vector2(-4, 0), Vector2(0, 4), Vector2(0, -4)]:
		if world.water_level(dest.x + d.x, dest.y + d.y) == 2:
			wet = true
	var slow := (3.0 if wet else 5.5) + (1.0 - turn / PI) * 4.0
	return lerpf(slow, top, clampf((a.length() - 3.0) / 7.0, 0.0, 1.0))


## Backed off at about the same spot three times: a tank or ASV shoots the nearest thing hemming it in that can be
## shot away (a tent or bush in a narrow street it can't turn round in, a wall corner), as a person would.
## Another vehicle on the ground close in front of us (what we are stuck against), or null.
func _vehicle_ahead(here: Vector2) -> Vehicle:
	var fwd := Vector2(sin(_vehicle.heading), cos(_vehicle.heading))
	for other in game.seats:
		var ov := other.vehicle
		if ov == null or ov == _vehicle or ov.is_destroyed() or ov.is_airborne():
			continue
		var to := Vector2(ov.x, ov.z) - here
		if to.length() < 7.0 and to.normalized().dot(fwd) > 0.3:
			return ov
	return null


func _should_yield(blocker: Vehicle) -> bool:
	for other in game.seats:
		if other.vehicle == blocker:
			return other.ai == null or seat.team > other.team
	return true


## Cells a vehicle of this grid key can drive to from our pad right now (flood fill over the path grid).
func _reachable(key: String) -> Dictionary:
	var g := _grid(key)
	var start := _clamp_cell(world.cell_at(seat.pad.x, seat.pad.y))
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	var i := 0
	while i < queue.size():
		var c := queue[i]
		i += 1
		for d in SIDES:
			var n: Vector2i = c + d
			if g.is_in_boundsv(n) and not seen.has(n) and not g.is_point_solid(n):
				seen[n] = true
				queue.append(n)
	return seen


## Path grids match the ceasefire: during one, enemy structures can't be shot away, so they count as solid.
func _sync_truce_grids() -> void:
	_start_truce_sync()
	while not _truce_recost.is_empty():
		_step_truce_sync()


## The other side's structures still to be costed for the ceasefire's end (`_start_truce_sync`). Only their costs
## change (see `base_cost`), but a big map has hundreds of them, about 15 ms at once; `_decide` has them done
## TRUCE_RECOST_STEP a tick (`drive`) and holds its thought till then, as that thought needs the whole grid.
var _truce_recost: Array[Vector2i] = []
const TRUCE_RECOST_STEP := 64


func _start_truce_sync() -> void:
	var truce := game.in_ceasefire()
	if truce == _grids_truce:
		return
	_grids_truce = truce
	_release_temp_blocks()
	if not _grids.is_empty():
		_truce_recost = _enemy_structures().duplicate()
	_path.clear()
	_path_goal = Vector2.INF
	_spot_for = Vector2i(-1, -1)
	_breach = Vector2i(-1, -1)


## Costs the next TRUCE_RECOST_STEP of `_truce_recost`; the grids end up as one `_recost` of them all would leave
## them (a neighbour's weight only counts costs of 2 or more, and `_recost` redoes the neighbours of any cost that
## crosses that).
func _step_truce_sync() -> void:
	var n := mini(TRUCE_RECOST_STEP, _truce_recost.size())
	_recost(_truce_recost.slice(0, n))
	_truce_recost = _truce_recost.slice(n)


## Hold the cells round `v` solid in our path grid for a few seconds and plan again.
func _block_around(v: Vehicle) -> void:
	_release_temp_blocks()
	var g := _grid(_vehicle.kind)
	var c0 := world.cell_at(v.x, v.z)
	var mine := world.cell_at(_vehicle.x, _vehicle.z)
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var c := c0 + Vector2i(dx, dy)
			if g.is_in_boundsv(c) and c != mine and not g.is_point_solid(c):
				g.set_point_solid(c, true)
				_temp_blocked.append(c)
	_temp_key = _grid_key(_vehicle.kind)
	_temp_until = _clock + 6.0
	_path.clear()
	_path_goal = Vector2.INF
	_repath = 0.0


## Hold `c` solid in our path grid for a while and plan again: it is in the way and we have nothing to shoot it with.
func _go_round(c: Vector2i) -> void:
	_grid(_vehicle.kind).set_point_solid(c, true)
	_temp_blocked.append(c)
	_temp_key = _grid_key(_vehicle.kind)
	_temp_until = _clock + DRY_DETOUR
	_breach = Vector2i(-1, -1)
	_path.clear()
	_path_goal = Vector2.INF
	_repath = 0.0
	_think = 0.0


func _release_temp_blocks() -> void:
	var key := _temp_key
	if _grids.has(key):
		for c in _temp_blocked:
			_apply_cell(key, c.x, c.y)
	_temp_blocked.clear()


func _note_stuck(here: Vector2) -> void:
	if _stuck_at != Vector2.INF and here.distance_to(_stuck_at) < 2.0:
		_stuck_count += 1
	else:
		_stuck_count = 1
		_stuck_at = here
	if _stuck_count < 3 or _vehicle.kind == "jeep" or _vehicle.kind == "helicopter":
		return
	var c0 := world.cell_at(here.x, here.y)
	var best := Vector2i(-1, -1)
	var best_d := INF
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var c := c0 + Vector2i(dx, dy)
			if not world.cell_blocks(c.x, c.y, _vehicle.kind, seat.team, false) or is_inf(base_cost(_grid_key(_vehicle.kind), c.x, c.y)):
				continue
			var to := world.cell_center(c.x, c.y) - here
			var d := to.length()
			if _vehicle.kind == "asv":
				if world.solid_class(c.x, c.y) in ["bush", "tent"]:
					continue  # its missiles fly over those
				d = absf(angle_difference(_vehicle.heading, atan2(to.x, to.y)))  # it can only shoot ahead
			if d < best_d:
				best_d = d
				best = c
	_escape = best


## Tanks and ASVs flatten bushes and tents only while going fast (`Vehicle.CRUSH_MIN_SPEED`); slowed for a turn,
## they stop dead against one, so then it counts as in the way (one shot clears it).
func _crushing() -> bool:
	return _vehicle.kind != "jeep" and _vehicle.drive_speed > Vehicle.CRUSH_MIN_SPEED


func _clear_of_pad() -> Vector2:
	return seat.pad + (_enemy_pad() - seat.pad).normalized() * (Game.PAD_ARM_DIST + 2.5)


func _next_waypoint(here: Vector2) -> Vector2:
	while _path_i < _path.size():
		var c := _path[_path_i]
		var p := world.cell_center(c.x, c.y)
		# A cell that still blocks is never "reached": it has to be shot away (see `_breach_cell`).
		var blocks := world.cell_blocks(c.x, c.y, _vehicle.kind, seat.team, _crushing())
		if _path_i < _path.size() - 1 and p.distance_to(here) < WAYPOINT_REACH and not blocks:
			_path_i += 1
			continue
		return p
	# Past the end of the path (it may stop short of a goal inside a house): the last few metres straight at it.
	return _goal_pos if _goal_pos != Vector2.INF and _goal_pos.distance_to(here) < MapWorld.TILE * 3 else Vector2.INF


## The next cell on our path that still stands in the way (within a couple of waypoints), or (−1, −1).
func _breach_cell(here: Vector2) -> Vector2i:
	var crush := _crushing()
	for i in range(_path_i, mini(_path_i + 2, _path.size())):
		var c := _path[i]
		if world.cell_center(c.x, c.y).distance_to(here) > 12.0:
			break
		if world.cell_blocks(c.x, c.y, _vehicle.kind, seat.team, crush):
			if _goal == Goal.FLAG and world.cell_center(c.x, c.y).distance_to(_goal_pos) < MapWorld.TILE:
				break  # the flag sits on its (damaged) house: drive up to it, the pickup reaches over
			return c
	return Vector2i(-1, -1)


func _plan(to: Vector2) -> void:
	var g := _grid(_vehicle.kind)
	var from := _clamp_cell(world.cell_at(_vehicle.x, _vehicle.z))
	var dest := _clamp_cell(world.cell_at(to.x, to.y))
	var was_solid := g.is_point_solid(from)
	g.set_point_solid(from, false)
	_path = _round_corners(g.get_id_path(from, dest, true))
	g.set_point_solid(from, was_solid)
	_path_i = mini(1, _path.size())
	_path_goal = to


## Diagonal steps past a corner that blocks (a building that could be shot down, so the grid doesn't count it as
## solid) are gaps no vehicle fits through: go round by the open side cell instead (or the cheaper one to break).
func _round_corners(path: Array[Vector2i]) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var kind := _vehicle.kind
	for i in path.size():
		if i > 0:
			var a := path[i - 1]
			var b := path[i]
			if a.x != b.x and a.y != b.y:
				var side1 := Vector2i(b.x, a.y)
				var side2 := Vector2i(a.x, b.y)
				var block1 := world.cell_blocks(side1.x, side1.y, kind, seat.team, kind != "jeep")
				var block2 := world.cell_blocks(side2.x, side2.y, kind, seat.team, kind != "jeep")
				if block1 and not block2:
					out.append(side2)
				elif block2 and not block1:
					out.append(side1)
				elif block1 and block2:
					var g := _grid(kind)
					out.append(side1 if g.get_point_weight_scale(side1) <= g.get_point_weight_scale(side2) else side2)
		out.append(path[i])
	return out


func _clamp_cell(c: Vector2i) -> Vector2i:
	return Vector2i(clampi(c.x, 0, MapWorld.COLS - 1), clampi(c.y, 0, MapWorld.ROWS - 1))


# ── helicopter ────────────────────────────────────────────────────────────────


func _fly(_dt: float) -> Dictionary:
	var v := _vehicle
	var here := _here()
	if v.is_landing():
		return {}
	var point := _goal_pos
	var face := Vector2.INF
	if _goal == Goal.HOME and not seat.pad_armed:
		point = _clear_of_pad()
	elif _goal == Goal.HOME:
		var d := here.distance_to(seat.pad)
		if d < 2.4 and v.horizontal_speed < 2.5:
			return {"primary": _pulse}  # over the pad: land
		point = seat.pad
	else:
		var aim_at := Vector2.INF
		if not _drone.is_empty():
			aim_at = _drone["pos"]
		elif _target:
			aim_at = Vector2(_target.x, _target.z)
		elif _shoot_cell.x >= 0:
			aim_at = world.cell_box_center(_shoot_cell.x, _shoot_cell.y)
		if aim_at != Vector2.INF:
			var standoff := HELI_AA_STANDOFF if not _drone.is_empty() or (_target and _target.is_airborne()) else HELI_STANDOFF
			var away := (here - aim_at).normalized() if here.distance_to(aim_at) > 0.1 else Vector2(0, -1)
			point = aim_at + away * standoff
			face = aim_at
	if point == Vector2.INF:
		return {}
	var to := point - here
	var dist := to.length()
	var look := face if dist < 3.0 and face != Vector2.INF else point
	var tl := look - here
	var err := angle_difference(v.heading, atan2(tl.x, tl.y)) if tl.length() > 0.2 else 0.0
	var throttle := 0.0
	if dist > 1.5 and look == point:
		throttle = clampf(dist / 14.0, 0.25, 1.0) if absf(err) < 0.6 else 0.0
	# Close the last bit sideways rather than turning away from the target.
	var strafe := 0.0
	if look != point and dist > 1.0:
		var right := Vector2(cos(v.heading), -sin(v.heading))
		strafe = clampf(to.dot(right) / 3.0, -1.0, 1.0)
		throttle = clampf(to.dot(Vector2(sin(v.heading), cos(v.heading))) / 6.0, -0.5, 0.6)
	var steer := clampf(err * 2.0, -1.0, 1.0)
	if absf(steer) < 0.08:
		steer = 0.0  # strafing only works with the stick centred
	return {"throttle": throttle, "steer": steer, "strafe": strafe, "turret": 0.0}


# ── guns ──────────────────────────────────────────────────────────────────────


## The point the guns should meet (with lead and this second's scatter), or INF.
func _aim_point() -> Vector2:
	if not _drone.is_empty():
		var at: Vector2 = _drone["pos"]
		return at + _drone["vel"] * (at.distance_to(_here()) / float(SHOT_SPEED[_vehicle.kind])) + _aim_offset
	if _target:
		var p := Vector2(_target.x, _target.z)
		var t := p.distance_to(_here()) / float(SHOT_SPEED[_vehicle.kind])
		return p + _target.vel * t + _aim_offset
	if _shoot_cell.x >= 0:
		# What's there, not the cell's middle: plants and rocks stand off it (`MapWorld.veg_offset`), and a palm's
		# trunk is only ±2 px.
		return world.cell_box_center(_shoot_cell.x, _shoot_cell.y)
	return Vector2.INF


func _turret_input() -> float:
	var v := _vehicle
	if v.kind != "tank":
		return 0.0
	var p := _aim_point()
	var want := v.heading
	if p != Vector2.INF:
		var to := p - _here()
		want = atan2(to.x, to.y)
	return clampf(angle_difference(v.heading + v.turret_yaw, want) * 4.0, -1.0, 1.0)


## Steering that brings an ASV's hull, and with it its fixed launcher, onto what it is shooting at; `otherwise` when
## there is nothing within reach.
func _hull_aim(otherwise: float) -> float:
	var p := _aim_point()
	var to := p - _here()
	if p == Vector2.INF or to.length() > RANGE["asv"]:
		return otherwise
	return clampf(angle_difference(_vehicle.heading, atan2(to.x, to.y)) * 4.0, -1.0, 1.0)


func _weapons(input: Dictionary, dt: float) -> void:
	var v := _vehicle
	var here := _here()
	if seat.has_pad and here.distance_to(seat.pad) < PAD_SAFE:
		return
	var p := _aim_point()
	if p == Vector2.INF:
		return
	if not _drone.is_empty():
		if _drone_seen < REACTION[difficulty]:
			return
	elif _target:
		_seen += dt
		if _seen < REACTION[difficulty]:
			return
	var to := p - here
	var dist := to.length()
	var air := not _drone.is_empty() or (_target != null and _target.is_airborne())
	var button := "secondary" if air else "primary"  # secondary alone fires the anti-air round
	match v.kind:
		"jeep":
			# Grenades find their own target (an enemy within 7.65 wu, else what the jeep last ran into:
			# `Game._grenade_target`); just keep tapping.
			if dist < RANGE["jeep"] and _pulse and (_target or v.touched_cell == _shoot_cell):
				input["primary"] = true
		"tank", "asv":
			var err := absf(angle_difference(v.heading + v.turret_yaw, atan2(to.x, to.y)))
			if dist < RANGE[v.kind] and err < AIM_TOLERANCE[difficulty]:
				input[button] = true
		"helicopter":
			var err := absf(angle_difference(v.heading, atan2(to.x, to.y)))
			var lo := 2.0 if air else HELI_STANDOFF - 2.5
			var hi := 20.0 if air else HELI_STANDOFF + 3.0
			if dist > lo and dist < hi and err < AIM_TOLERANCE[difficulty] * 2.0:
				input[button] = true


# ── path grid ─────────────────────────────────────────────────────────────────


func _grid_key(kind: String) -> String:
	return "jeep" if kind == "jeep" else "ground"


## Builds both path grids while the match loads (see `Game.start`) rather than on first use, where each would stall
## play for a moment. The same for the hiding place for our flag, when there is a ceasefire to move it in: it would
## be worked out at our first pick from the motor pool (`_want_move_flag`), 1.2–2.8 s into it, which looks at the
## whole map and stalls 50–180 ms.
func prepare() -> void:
	_sync_truce_grids()
	_area_map("tank")
	_grid("jeep")
	_enemy_structures()
	if difficulty >= 1 and game.ceasefire_left > 10.0:
		_hideout_planned = true
		_plan_hideout()


## Cells the other side owns: its buildings, walls, gates and turrets, whatever state they are in.
var _enemy_cells: Array[Vector2i] = []
var _enemy_cells_found := false


func _enemy_structures() -> Array[Vector2i]:
	if not _enemy_cells_found:
		_enemy_cells_found = true
		for row in MapWorld.ROWS:
			for col in MapWorld.COLS:
				var owner := world.cell_owner(col, row)
				if owner >= 0 and owner != seat.team:
					_enemy_cells.append(Vector2i(col, row))
	return _enemy_cells


func _grid(kind: String) -> AStarGrid2D:
	var key := _grid_key(kind)
	if _grids.has(key):
		return _grids[key]
	var g := AStarGrid2D.new()
	g.region = Rect2i(0, 0, MapWorld.COLS, MapWorld.ROWS)
	g.cell_size = Vector2.ONE
	g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	g.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	g.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	g.update()
	var costs := PackedFloat32Array()
	costs.resize(MapWorld.COLS * MapWorld.ROWS)
	for row in MapWorld.ROWS:
		for col in MapWorld.COLS:
			costs[world.idx(col, row)] = base_cost(key, col, row)
	_grids[key] = g
	_costs[key] = costs
	# `_apply_cell` for every cell, inlined: 16,384 cells × 8 neighbours.
	var cols := MapWorld.COLS
	var rows := MapWorld.ROWS
	for row in rows:
		for col in cols:
			var cost := costs[row * cols + col]
			var cell := Vector2i(col, row)
			if is_inf(cost):
				g.set_point_solid(cell, true)
				continue
			g.set_point_solid(cell, false)
			var crowd := 0
			for y in range(maxi(row - 1, 0), mini(row + 2, rows)):
				for x in range(maxi(col - 1, 0), mini(col + 2, cols)):
					if (x != col or y != row) and costs[y * cols + x] >= 2.0:
						crowd += 1
			g.set_point_weight_scale(cell, cost + crowd * NEIGHBOUR_COST)
	return g


## The nine spots of a cell `base_cost` looks at for deep water, 1.3 wu apart, as squares of `MapWorld.cell_water`;
## the fifth is the centre.
static var _water_spots := PackedInt32Array()


static func _deep_spots() -> PackedInt32Array:
	if _water_spots.is_empty():
		for dz in [-1.3, 0.0, 1.3]:
			for dx in [-1.3, 0.0, 1.3]:
				_water_spots.append(MapWorld.water_square(dx, dz))
	return _water_spots


## Per cell: the water level at its centre, once looked up (else `UNKNOWN`). A jeep's cost looks at the four
## neighbours of every deep cell, and most of a map is sea. Only a change to the cell itself can alter it (a bridge
## going down), so `_on_cell_changed` forgets it.
var _centre_water := PackedByteArray()
const UNKNOWN := 255


func _centre_level(col: int, row: int) -> int:
	var i := world.idx(col, row)
	if _centre_water[i] == UNKNOWN:
		_look_at_water(col, row, i)
	return _centre_water[i]


## Per cell: how many of its nine spots are deep water, once counted (else `UNKNOWN`); forgotten with `_centre_water`.
var _deep_count := PackedByteArray()


func _deep_spots_in(col: int, row: int) -> int:
	var i := world.idx(col, row)
	if _deep_count[i] == UNKNOWN:
		_look_at_water(col, row, i)
	return _deep_count[i]


## Fills both water caches of a cell from one look at its water (the ground grid wants the count, the jeep's the
## centre, and each used to look for itself).
func _look_at_water(col: int, row: int, i: int) -> void:
	var water := world.cell_water(col, row)
	var spots := _deep_spots()
	var deep := 0
	for spot in spots:
		if int(water[spot]) == 2:
			deep += 1
	_deep_count[i] = deep
	_centre_water[i] = int(water[spots[4]])


## `_forbidden`'s key for a grid key and a cell: a number, not a [key, col, row] array to build and hash per lookup
## (`base_cost` asks for every cell of both grids).
static func _forbid_key(key: String, col: int, row: int) -> int:
	return (row * MapWorld.COLS + col) * 2 + (1 if key == "jeep" else 0)


## Path cost of entering a cell for "jeep" or "ground" (tank, ASV): INF can't pass, BREACH must be shot away.
func base_cost(key: String, col: int, row: int) -> float:
	if _forbidden.has(_forbid_key(key, col, row)):
		return INF  # learnt the hard way (see `_remember_drowning`, `_block_for_jeep`)
	# Deep water drowns everything but a jeep on floats (a quarter speed). Tiles mix depths, so look at nine spots:
	# two deep ones and a tank or ASV keeps out; one makes it a tight squeeze.
	var deep := 0
	if key == "jeep":
		if _centre_level(col, row) == 2:
			# Only from shallows can a jeep stop and fill its floats: deep water straight off dry land (a bridge, a
			# pier, a cliff) would drown it, so it never goes there.
			for d in SIDES:
				if world.in_map(col + d.x, row + d.y) and _centre_level(col + d.x, row + d.y) == 0:
					return INF
			return 4.0  # (the floats go up and down by what is under the jeep, see `_jeep_floats`)
	else:
		deep = _deep_spots_in(col, row)
		if deep >= 2:
			return INF
	var wet := 0.0 if key == "jeep" else 1.5 * deep
	var breach := BREACH * (2.5 if key == "jeep" else 1.0)  # grenades are slow work: jeeps go round
	# Keep out of turret fire where there is a way round: one hit kills a jeep, a tank just wears down.
	var danger := (3.0 if key == "jeep" else GROUND_DANGER) * _danger[world.idx(col, row)] \
			+ MINE_COST * _mine_danger[world.idx(col, row)]
	match world.solid_class(col, row):
		"":
			# A road or a bridge, as `MapWorld.surface` tells them (without the water lookup it makes for the rest).
			var paved: bool = world.bridge_axis(col, row) != MapWorld.Span.NONE or world.road_tile(col, row)
			return (0.85 if paved else 1.0) + danger + wet
		"rock":
			return INF if key == "jeep" else 1.2
		"bush", "tent":
			return breach if key == "jeep" else 2.0 + danger
		"palm":
			return breach
		"gate":
			return 1.0 if world.cell_owner(col, row) == seat.team else breach
	# Buildings and walls, if they can be destroyed at all. Of our own only walls (some maps wall each base in with
	# no gate, so you shoot your way out), and dearly; never our turrets, depots or flag houses.
	if world.cell_owner(col, row) == seat.team:
		if world.tile_info(col, row).get("item") != "wall":
			return INF
		breach *= 2.0
	elif world.cell_owner(col, row) >= 0 and _grids_truce:
		return INF  # rounds burst harmlessly on enemy structures until the ceasefire ends
	var damaged := world.cell_stage(col, row) == MapWorld.Stage.DAMAGED
	return breach if world._hp_for(world.tile_info(col, row), damaged) > 0 else INF


## Works out the path costs of `cells` again (in every grid) and updates the weights that change with them.
func _recost(cells: Array[Vector2i]) -> void:
	for key in _grids:
		var costs: PackedFloat32Array = _costs[key]  # packed arrays copy on write: store it back
		var redo := {}
		for c in cells:
			var i := world.idx(c.x, c.y)
			var old := costs[i]
			costs[i] = base_cost(key, c.x, c.y)
			if costs[i] == old:
				continue
			if is_inf(costs[i]) != is_inf(old):
				_area_stale[key] = true
			# A neighbour's weight only counts whether a cost is 2 or more (see `_apply_cell`).
			var reach := 1 if (costs[i] >= 2.0) != (old >= 2.0) else 0
			for dy in range(-reach, reach + 1):
				for dx in range(-reach, reach + 1):
					if world.in_map(c.x + dx, c.y + dy):
						redo[Vector2i(c.x + dx, c.y + dy)] = true
		_costs[key] = costs
		for c: Vector2i in redo:
			_apply_cell(key, c.x, c.y)


func _apply_cell(key: String, col: int, row: int) -> void:
	var g: AStarGrid2D = _grids[key]
	var costs: PackedFloat32Array = _costs[key]
	var cost := costs[world.idx(col, row)]
	var cell := Vector2i(col, row)
	if is_inf(cost):
		g.set_point_solid(cell, true)
		return
	g.set_point_solid(cell, false)
	var crowd := 0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if (dx != 0 or dy != 0) and world.in_map(col + dx, row + dy) and costs[world.idx(col + dx, row + dy)] >= 2.0:
				crowd += 1
	g.set_point_weight_scale(cell, cost + crowd * NEIGHBOUR_COST)


## Adds `delta` to the danger count of every cell an enemy turret at `cell` can reach; returns the cells whose count
## changed (none for a turret of ours).
func _stamp_danger(cell: Vector2i, delta: int) -> Array[Vector2i]:
	var changed: Array[Vector2i] = []
	var owner := world.cell_owner(cell.x, cell.y)
	if owner < 0 or owner == seat.team:
		return changed
	var r := ceili(Turrets.RANGE / MapWorld.TILE)
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var c := cell + Vector2i(dx, dy)
			if world.in_map(c.x, c.y) and Vector2(dx, dy).length() * MapWorld.TILE <= Turrets.RANGE:
				var i := world.idx(c.x, c.y)
				var was := _danger[i]
				_danger[i] = clampi(_danger[i] + delta, 0, 255)
				if _danger[i] != was:
					changed.append(c)
	return changed


func _on_cell_changed(col: int, row: int) -> void:
	_centre_water[world.idx(col, row)] = UNKNOWN
	_deep_count[world.idx(col, row)] = UNKNOWN
	var cell := Vector2i(col, row)
	_turrets_known = false
	if cell in world.turrets and world.cell_stage(col, row) != MapWorld.Stage.INTACT and not _dead_turrets.has(cell):
		_dead_turrets[cell] = true
		var safer := _stamp_danger(cell, -1)
		_spot_for = Vector2i(-1, -1)  # the firing spot may be safer now
		_recost(safer)  # (only their danger changed: a turret of ours changes no costs)
	for key in _grids:
		var costs: PackedFloat32Array = _costs[key]  # packed arrays copy on write: store it back
		var was := costs[world.idx(col, row)]
		costs[world.idx(col, row)] = base_cost(key, col, row)
		if is_inf(was) != is_inf(costs[world.idx(col, row)]):
			_area_stale[key] = true
		_costs[key] = costs
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				if world.in_map(col + dx, row + dy):
					_apply_cell(key, col + dx, row + dy)
	if _breach == Vector2i(col, row):
		_repath = 0.0


# ── mines ─────────────────────────────────────────────────────────────────────


## Keep `_mine_danger` (and the path costs) in step with every mine on the map (our own go off under us too).
func _refresh_mines() -> void:
	var now := {}
	for m in game.projectiles.mine_list():
		var p: Vector2 = m["pos"]
		now[Vector2i(roundi(p.x * 8.0), roundi(p.y * 8.0))] = p
	for key in _mine_cells.keys():
		if not now.has(key):
			_stamp_mine(_mine_cells[key], -1)
			_mine_cells.erase(key)
	for key in now:
		if not _mine_cells.has(key):
			_mine_cells[key] = now[key]
			_stamp_mine(now[key], 1)


## Adds `delta` to every cell where a vehicle would set off the mine at `p` (trigger 2.95 wu plus a hull).
func _stamp_mine(p: Vector2, delta: int) -> void:
	var c0 := world.cell_at(p.x, p.y)
	var reach := Projectiles.MINE_TRIGGER + 2.2
	var touched: Array[Vector2i] = []
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var c := c0 + Vector2i(dx, dy)
			if not world.in_map(c.x, c.y):
				continue
			var cc := world.cell_center(c.x, c.y)
			# Nearest point of the cell to the mine.
			var near := Vector2(clampf(p.x, cc.x - MapWorld.TILE / 2, cc.x + MapWorld.TILE / 2), clampf(p.y, cc.y - MapWorld.TILE / 2, cc.y + MapWorld.TILE / 2))
			if near.distance_to(p) < reach * 0.75:
				var i := world.idx(c.x, c.y)
				_mine_danger[i] = clampi(_mine_danger[i] + delta, 0, 255)
				touched.append(c)
	for key in _grids:
		var costs: PackedFloat32Array = _costs[key]
		for c in touched:
			costs[world.idx(c.x, c.y)] = base_cost(key, c.x, c.y)
		_costs[key] = costs
		for c in touched:
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					if world.in_map(c.x + dx, c.y + dy):
						_apply_cell(key, c.x + dx, c.y + dy)
	if not touched.is_empty():
		_repath = 0.0


## Never route this vehicle class through `c` again (this deployment's grids and later ones).
func _block_cell(c: Vector2i) -> void:
	var key := _grid_key(_vehicle.kind)
	_forbidden[_forbid_key(key, c.x, c.y)] = true
	_area_stale[key] = true
	if _grids.has(key):
		var costs: PackedFloat32Array = _costs[key]
		costs[world.idx(c.x, c.y)] = INF
		_costs[key] = costs
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				if world.in_map(c.x + dx, c.y + dy):
					_apply_cell(key, c.x + dx, c.y + dy)
	_path.clear()
	_path_goal = Vector2.INF
	_repath = 0.0


# ── moving our own flag ───────────────────────────────────────────────────────


## Normal and hard, with time enough left in the ceasefire, a hiding place clearly better than the flag houses, and
## the flag not yet moved.
func _want_move_flag() -> bool:
	if difficulty < 1 or _flag_moved or not game.in_ceasefire():
		return false
	if not _hideout_planned:
		_hideout_planned = true
		_plan_hideout()
	if _hideout == Vector2.INF:
		return false
	var state := _flag_state(seat.team)
	if state == "hidden" and _expose.x < 0 and game.ceasefire_left < 100.0:
		return false  # not enough time to find it, fetch it and carry it
	return state in ["hidden", "locked", "ground"]


## Carry our own flag to the hideout: while it still pays (during the ceasefire, or when no flag house is left to
## hide it in at home).
func _hide_ok() -> bool:
	if _hideout == Vector2.INF:
		return false
	if game.in_ceasefire():
		return true
	return world.flag_buildings[seat.team].all(func(c: Vector2i) -> bool: return world.cell_stage(c.x, c.y) != MapWorld.Stage.INTACT)


## Our flag lies exposed somewhere it shouldn't (not at the hideout we put it in).
func _own_flag_needs_fetch() -> bool:
	if not _flag_moved or _hideout == Vector2.INF:
		return true
	return (game.flags[seat.team]["pos"] as Vector2).distance_to(_hideout) > 8.0


## Which of our flag houses to shoot next: the nearest intact one (we don't know which holds the flag; a hit on the
## right one may still send it to another while the decoys last, as for the enemy).
func _expose_target() -> Vector2i:
	if _flag_state(seat.team) == "locked":
		_expose = game.flags[seat.team]["building"]
		return _expose
	if _expose.x >= 0 and world.cell_stage(_expose.x, _expose.y) == MapWorld.Stage.INTACT and _flag_state(seat.team) == "hidden":
		return _expose
	_expose = Vector2i(-1, -1)
	if _flag_state(seat.team) != "hidden":
		return world.cell_at(seat.pad.x, seat.pad.y)
	_expose = _nearest(world.flag_buildings[seat.team].filter(func(c: Vector2i) -> bool: return world.cell_stage(c.x, c.y) == MapWorld.Stage.INTACT), _here())
	return _expose if _expose.x >= 0 else world.cell_at(seat.pad.x, seat.pad.y)


## The hiding place: open dry ground our jeep can reach, covered by our own turrets and dear for the enemy jeep to get
## to (far, round water, past our turrets), not on top of our pad. Kept only if it beats our flag houses by a margin.
func _plan_hideout() -> void:
	_hideout = Vector2.INF
	_sync_truce_grids()
	var jg := _grid("jeep")
	var ep := _enemy_pad()
	var from_enemy := _clamp_cell(world.cell_at(ep.x, ep.y))
	var from_us := _clamp_cell(world.cell_at(seat.pad.x, seat.pad.y))
	var ours: Array = world.turrets.filter(func(c: Vector2i) -> bool: return world.cell_owner(c.x, c.y) == seat.team and world.cell_stage(c.x, c.y) == MapWorld.Stage.INTACT)
	var cover := func(p: Vector2) -> int:
		return ours.filter(func(t: Vector2i) -> bool: return world.cell_center(t.x, t.y).distance_to(p) < Turrets.RANGE * 0.85).size()
	var reach := _reachable("jeep")
	var cands: Array = []
	for row in range(2, MapWorld.ROWS - 2, 2):
		for col in range(2, MapWorld.COLS - 2, 2):
			var c := Vector2i(col, row)
			var p := world.cell_center(col, row)
			if world.solid_class(col, row) != "" or world.surface(p.x, p.y) == "water" or jg.is_point_solid(c) or _mine_danger[world.idx(col, row)] > 0 \
					or not reach.has(c):
				continue
			if p.distance_to(seat.pad) < 4.0 * MapWorld.TILE:
				continue
			cands.append([cover.call(p) * 4.0 + p.distance_to(ep) * 0.05, c])
	cands.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var enemy_cost := func(c: Vector2i) -> float:
		var path := jg.get_id_path(from_enemy, c, jg.is_point_solid(c))  # (a flag house: up to its door)
		if path.is_empty():
			return -1.0
		var sum := 0.0
		for q in path:
			sum += jg.get_point_weight_scale(q)
		return sum
	var score := func(c: Vector2i, cost: float, own_len: int) -> float:
		return cover.call(world.cell_center(c.x, c.y)) * 6.0 + cost * 0.08 - own_len * 0.12  # (our jeep's trip counts too)
	var best := -INF
	for entry in cands.slice(0, 40):
		var c: Vector2i = entry[1]
		var own := jg.get_id_path(from_us, c, false)
		if own.is_empty() or own.size() > 110:
			continue
		var cost: float = enemy_cost.call(c)
		if cost < 0.0:
			continue
		var sc: float = score.call(c, cost, own.size())
		if sc > best:
			best = sc
			_hideout = world.cell_center(c.x, c.y)
	# Worth it? Compare with the flag houses as they stand.
	var houses: Array = world.flag_buildings[seat.team]
	var house_best := -INF
	for h in houses:
		var hc := _clamp_cell(h)
		var cost: float = enemy_cost.call(hc)
		house_best = maxf(house_best, score.call(hc, maxf(cost, 0.0), jg.get_id_path(from_us, hc, true).size()))
	if _hideout != Vector2.INF and best < house_best * 1.25 + 4.0:
		_hideout = Vector2.INF
	# And a tank must be able to get within range of a flag house now, to shoot it open (during a ceasefire the way
	# may lead through enemy walls that can't be shot away yet).
	if _hideout != Vector2.INF:
		var gg := _grid("ground")
		var reachable := false
		for h in houses:
			var hc := world.cell_center(h.x, h.y)
			var route := gg.get_id_path(_clamp_cell(world.cell_at(seat.pad.x, seat.pad.y)), _clamp_cell(h), true)
			if not route.is_empty() and world.cell_center(route[-1].x, route[-1].y).distance_to(hc) < RANGE["tank"] * 0.8:
				reachable = true
				break
		if not reachable:
			_hideout = Vector2.INF


func _in_mine_reach() -> bool:
	var c := world.cell_at(_vehicle.x, _vehicle.z)
	return world.in_map(c.x, c.y) and _mine_danger[world.idx(c.x, c.y)] > 0


## An ASV lays mines through the whole ceasefire; afterwards a guard does when nothing is about.
func _want_mines(enemy: Vehicle, near_base: bool) -> bool:
	if _vehicle.ammo2 <= 0.0 or game.projectiles.asv_mines_left[seat.team] <= 0:
		return false
	if not _mines_planned:
		_mines_planned = true
		_start_mine_plan()  # (no spots yet: `_decide` waits for them)
	# Drop spots we can't get to (8 s without getting closer) or that enemy mines now cover.
	while not _mine_spots.is_empty():
		var c := world.cell_at(_mine_spots[0].x, _mine_spots[0].y)
		if (_goal == Goal.MINE and _goal_pos == _mine_spots[0] and _mine_spot_clock > 8.0) or _mine_danger[world.idx(c.x, c.y)] > 0:
			_mine_spots.pop_front()
			_mine_spot_clock = 0.0
			_mine_spot_best = INF
		else:
			break
	if _mine_spots.is_empty():
		return false
	if game.in_ceasefire():
		return true
	return _role == "guard" and not near_base and (enemy == null or Vector2(enemy.x, enemy.z).distance_to(_here()) > 60.0)


## Where to mine: on the enemy jeep's likely routes from its pad to each of our intact flag houses and our pad,
## between MINE_NEAR and MINE_FAR tiles out from what the route ends at, narrow places (streets, gaps, bridge heads)
## and places several routes share first, MINE_SPACING apart and clear of mines of ours already down. Visited
## from the furthest back home. This works it out all at once; in play it goes a step a tick (see `_mine_plan`).
func _plan_mine_spots() -> void:
	_start_mine_plan()
	while not _mine_plan.is_empty():
		_step_mine_plan()


## The mine plan being worked out, a step per tick (`drive`): the reachable cells, then each route and the cells
## along it, then the pick. All at once it takes up to 50 ms on a big map (each route searches most of it). An ASV
## starts it as it comes up the lift, so the spots are ready long before it can move; till then it holds its next
## thought (`drive`, `_decide`), as the plan is part of that thought.
var _mine_plan := {}


func _start_mine_plan() -> void:
	_mine_spots.clear()
	_mine_plan.clear()
	_sync_truce_grids()
	var budget := mini(int(_vehicle.ammo2), int(game.projectiles.asv_mines_left[seat.team]))
	if budget <= 0:
		return
	var ep := _enemy_pad()
	var ends: Array = world.flag_buildings[seat.team].filter(func(c: Vector2i) -> bool: return world.cell_stage(c.x, c.y) == MapWorld.Stage.INTACT)
	ends.append(world.cell_at(seat.pad.x, seat.pad.y))
	if _flag_moved and _flag_state(seat.team) == "ground":
		var fp: Vector2 = game.flags[seat.team]["pos"]
		ends.append(world.cell_at(fp.x, fp.y))  # where we hid it
	_mine_plan = {"budget": budget, "ep": ep, "from": _clamp_cell(world.cell_at(ep.x, ep.y)), "ends": ends, "next": 0, "reach": null, "route": null,
			"score": {}}


func _step_mine_plan() -> void:
	var plan := _mine_plan
	if plan["reach"] == null:
		plan["reach"] = _reachable("ground")
		return
	var ends: Array = plan["ends"]
	var i: int = plan["next"]
	if i < ends.size():
		var e: Vector2i = ends[i]
		if plan["route"] == null:
			plan["route"] = _grid("jeep").get_id_path(plan["from"], _clamp_cell(e), true)
		else:
			_score_mine_route(plan, plan["route"], e)
			plan["route"] = null
			plan["next"] = i + 1
		return
	_pick_mine_spots(plan)
	_mine_plan.clear()
	_think = 0.0  # the thought that wanted the spots, now with them


## Scores the cells along the enemy jeep's `route` to `e` (see `_plan_mine_spots`).
func _score_mine_route(plan: Dictionary, route: Array[Vector2i], e: Vector2i) -> void:
	var gg := _grid("ground")
	var costs: PackedFloat32Array = _costs["jeep"]
	var reach: Dictionary = plan["reach"]
	var score: Dictionary = plan["score"]
	var ep: Vector2 = plan["ep"]
	var ec := world.cell_center(e.x, e.y)
	var seen := {}
	for rc in route:
		# The route cell and the ones beside it: a band across the way in, not just a line along it.
		for oy in range(-1, 2):
			for ox in range(-1, 2):
				var c: Vector2i = rc + Vector2i(ox, oy)
				if seen.has(c) or not world.in_map(c.x, c.y):
					continue
				seen[c] = true
				var p := world.cell_center(c.x, c.y)
				var d := p.distance_to(ec)
				if d < MINE_NEAR * MapWorld.TILE or d > MINE_FAR * MapWorld.TILE or p.distance_to(seat.pad) < 3.5 * MapWorld.TILE \
				or p.distance_to(ep) < 3.0 * MapWorld.TILE:
					continue
				if world.water_level(p.x, p.y) > 0 or world.solid_class(c.x, c.y) != "" or gg.is_point_solid(c) or _mine_danger[world.idx(c.x, c.y)] > 0 \
						or not reach.has(c):
					continue
				var narrow := 0
				for dy in range(-1, 2):
					for dx in range(-1, 2):
						if (dx != 0 or dy != 0) and world.in_map(c.x + dx, c.y + dy) and costs[world.idx(c.x + dx, c.y + dy)] >= 2.0:
							narrow += 1
				# Narrow places first (fewer ways round), on the route itself before beside it, nearer what it guards.
				var on_route := 1.0 if (ox == 0 and oy == 0) else 0.55
				score[c] = score.get(c, 0.0) + on_route * (1.0 + narrow * 0.6) + (MINE_FAR * MapWorld.TILE - d) * 0.01


func _pick_mine_spots(plan: Dictionary) -> void:
	var score: Dictionary = plan["score"]
	var budget: int = plan["budget"]
	var cells := score.keys()
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return score[a] > score[b])
	var taken: Array[Vector2] = []
	for m in game.projectiles.mine_list():
		if int(m["team"]) == seat.team:
			taken.append(m["pos"])
	var picked: Array[Vector2] = []
	for c in cells:
		if picked.size() >= budget:
			break
		var p := world.cell_center(c.x, c.y)
		if taken.any(func(q: Vector2) -> bool: return q.distance_to(p) < MINE_SPACING):
			continue
		picked.append(p)
		taken.append(p)
	# The one furthest from home first, then nearest to the last: working its way back, it doesn't shut itself out.
	var at := Vector2.INF
	while not picked.is_empty():
		var bi := 0
		for i in picked.size():
			if at == Vector2.INF:
				if picked[i].distance_to(seat.pad) > picked[bi].distance_to(seat.pad):
					bi = i
			elif picked[i].distance_to(at) < picked[bi].distance_to(at):
				bi = i
		at = picked[bi]
		_mine_spots.append(at)
		picked.remove_at(bi)
