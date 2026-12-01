class_name SpawnPlanner
extends RefCounted

## Decides whether a baby spawn is fair: "no forced loss".
##
## A spawn is accepted only with a witness: a concrete way of playing, from the
## current state, that catches every falling baby (including the new one) and
## only ever drops a carried baby on its own continent. The witness is found by
## running a fixed bot policy (`decide`) through a simulation of the game's
## rules (`simulate`); if the bot wins, the state is winnable.
##
## The simulation mirrors the game step for step (same DuckMotion, same fall,
## same catch shapes and frame timing), so the bot's simulated run is the run
## it would really play; tests/spawn_guarantee_test checks that by playing the
## real game with the same policy. On top of that, each spawn must also survive
## two "reaction time" probes that start with forced, unhelpful input and use a
## smaller catch radius. In every run the bot only chases a baby once it has
## been on screen for REACTION_TIME. Continents are narrowed for drops throughout. The
## search is not complete: some winnable spawns are rejected.
##
## Everything here is pure: no nodes, no engine state. BabyFactory builds the
## World snapshot.

enum Run { EXACT, PROBE_HOLD, PROBE_RELEASE }

## Action bits returned by decide().
const HOLD := 1
const DROP := 2

const CAPACITY: int = Duck.BABY_CAPACITY
const STEP: float = 1.0 / 60.0
## Catch shapes in world px, from duck.tscn and baby.tscn at their scene scales:
## the duck's circle (50 x 0.6) and the baby's capsule (radius 15, height 55,
## x 0.5), which lies across the baby's fall line.
const DUCK_CATCH_RADIUS: float = 30.0
const BABY_CAPSULE_RADIUS: float = 7.5
const BABY_CAPSULE_HALF_LENGTH: float = 6.25
## Extra distance shaved off in the reaction-time runs.
const STRICT_CATCH_MARGIN: float = 9.0
## How far from an orbit's radius the policy lets a baby be when it passes.
const CATCH_BAND: float = 16.0
## Trimmed off each side of a continent's arc before the policy will drop (rad).
const ARC_MARGIN: float = 0.08
## Steps between drops: the game needs a key release between two presses.
const DROP_COOLDOWN_STEPS: int = 6
## Inside this time to a catch the policy commits to the catch orbit (s).
const FINAL_APPROACH: float = 0.35
## Reaction time (s): how long a baby must have been on screen before the
## policy may chase it, and how long the probes force unhelpful input for.
const REACTION_TIME: float = 0.1
const REACTION_STEPS: int = 6
## A baby counts as on screen once its centre is this far inside the view (px).
const SEEN_INSET: float = 15.0
const HORIZON_STEPS: int = 540
## Catch orders tried: 0 = most urgent baby first, 1 = second most urgent first.
const VARIANTS: int = 2
const MAX_LAPS: int = 4
## Angle (rad) by which a meeting may be missed and still be a catch; keeps the
## plan from being abandoned over rounding once the duck is on its way.
const MEET_SLACK: float = 0.12

const PENDING := 0
const DONE := 1
const IGNORED := 2

const HIGH_RATE: float = (
	DuckMotion.HIGH_ORBIT_SPEED / DuckMotion.MAX_RADIUS * DuckMotion.SPEED_SCALE
)
const LOW_RATE: float = DuckMotion.LOW_ORBIT_SPEED / DuckMotion.MIN_RADIUS * DuckMotion.SPEED_SCALE


## Snapshot of everything that matters for catching and delivering.
class World:
	var duck := DuckMotion.new()
	var eased := true
	## Zones of carried babies in drop order.
	var cargo: Array[int] = []
	var earth_rotation := 0.0
	## Radians per second, positive = the way Earth actually turns (rotation decreases).
	var earth_spin := 0.0
	## Per zone (index zone - 1): x = centre angle in Earth's frame, y = half width.
	var arcs: Array[Vector2] = []
	var baby_angle := PackedFloat64Array()
	var baby_radius := PackedFloat64Array()
	## Fall speed in px/s.
	var baby_fall := PackedFloat64Array()
	var baby_zone := PackedInt32Array()
	var baby_state := PackedByteArray()
	## Radius below which the player has seen the baby and had time to react.
	## Babies enter at the screen edge, so one falling straight down or up is
	## seen much later (and lower) than one coming in from the side.
	var baby_seen := PackedFloat64Array()
	## Half the size of the visible world, centred on the planet. Set before add_baby().
	var view_half := Vector2(576.0, 324.0)
	var drop_cooldown := 0
	## A drop was pressed last step; the duck releases the baby in this one.
	var drop_queued := false
	## Duck-to-capsule distance that counts as a catch in this run.
	var catch_distance := DUCK_CATCH_RADIUS + BABY_CAPSULE_RADIUS
	## Indices of pending babies that hit the ground during simulate().
	var lost: Array[int] = []

	func add_baby(angle: float, radius: float, fall_speed: float, zone: int) -> int:
		baby_angle.append(angle)
		baby_radius.append(radius)
		baby_fall.append(fall_speed)
		baby_zone.append(zone)
		baby_state.append(PENDING)
		var direction := Vector2.from_angle(angle)
		var edge := minf(
			view_half.x / maxf(absf(direction.x), 0.001),
			view_half.y / maxf(absf(direction.y), 0.001)
		)
		baby_seen.append(edge - SEEN_INSET - fall_speed * REACTION_TIME)
		return baby_state.size() - 1

	func pending_count() -> int:
		return baby_state.count(PENDING)

	func clone() -> World:
		var copy := World.new()
		copy.duck.copy_from(duck)
		copy.eased = eased
		copy.cargo = cargo.duplicate()
		copy.earth_rotation = earth_rotation
		copy.earth_spin = earth_spin
		copy.arcs = arcs
		copy.baby_angle = baby_angle.duplicate()
		copy.baby_radius = baby_radius.duplicate()
		copy.baby_fall = baby_fall
		copy.baby_zone = baby_zone
		copy.baby_state = baby_state.duplicate()
		copy.baby_seen = baby_seen
		copy.view_half = view_half
		copy.drop_cooldown = drop_cooldown
		copy.drop_queued = drop_queued
		copy.catch_distance = catch_distance
		return copy


## True if the policy catches every pending baby without a wrong drop in one
## kind of run: EXACT plays it out as the game would; PROBE_HOLD / PROBE_RELEASE
## first force `REACTION_STEPS` of that input and use a smaller catch radius.
## A spawn is fair when all three pass (BabyFactory spreads them over frames).
static func wins(world: World, variant: int, run: Run) -> bool:
	var result: World
	if run == Run.EXACT:
		result = simulate(world, variant, 0, false, true)
	else:
		var strict := world.clone()
		strict.catch_distance -= STRICT_CATCH_MARGIN
		result = simulate(strict, variant, REACTION_STEPS, run == Run.PROBE_HOLD, true)
	return result.lost.is_empty() and result.pending_count() == 0


## Runs the policy on a copy of `world` until no baby is pending (or the
## horizon). The first `forced_steps` steps use `forced_hold` and no drops.
static func simulate(
	world: World, variant: int, forced_steps: int, forced_hold: bool, stop_on_loss: bool
) -> World:
	var w := world.clone()
	for step in HORIZON_STEPS:
		var action := 0
		if step < forced_steps:
			action = HOLD if forced_hold else 0
		else:
			action = decide(w, variant)
		_advance(w, action)
		if w.pending_count() == 0 or (stop_on_loss and not w.lost.is_empty()):
			break
	return w


## The bot policy: what to press this step. Stateless, so the same function
## drives the simulation and the test bot in the real game.
static func decide(w: World, variant: int) -> int:
	var action := 0
	var carried := w.cargo.size()
	if w.drop_queued:
		carried -= 1
	elif carried > 0 and w.drop_cooldown == 0 and _over_zone(w, w.cargo[0]):
		action |= DROP
		carried -= 1
	var hold := false
	if carried >= CAPACITY:
		hold = true  # Full: the low orbit is the fastest way round to a delivery.
	else:
		var target := _pick_baby(w, variant)
		if target >= 0:
			hold = _steer_to_catch(w, target)
		else:
			hold = carried > 0
	if hold:
		action |= HOLD
	return action


## One physics frame, in the game's order: a drop pressed last step is
## released, overlaps found at the end of last step become catches (the engine
## reports them a frame late), then the duck and the babies move.
static func _advance(w: World, action: int) -> void:
	if w.drop_queued:
		w.cargo.pop_front()
		w.drop_queued = false
	if w.drop_cooldown > 0:
		w.drop_cooldown -= 1
	if action & DROP:
		w.drop_queued = true
		w.drop_cooldown = DROP_COOLDOWN_STEPS
	var duck_position := w.duck.position()
	var out_of_reach := DuckMotion.MIN_RADIUS - w.catch_distance
	for i in w.baby_state.size():
		var state := w.baby_state[i]
		if state == DONE:
			continue
		var radius := w.baby_radius[i]
		if radius < out_of_reach:
			w.baby_state[i] = DONE
			if state == PENDING:
				w.lost.append(i)
			continue
		if w.cargo.size() < CAPACITY:
			# Distance from the duck's centre to the capsule's core segment, which
			# lies along the tangent at the baby.
			var outward := Vector2.from_angle(w.baby_angle[i])
			var offset := duck_position - outward * radius
			var along := maxf(
				absf(offset.dot(outward.orthogonal())) - BABY_CAPSULE_HALF_LENGTH, 0.0
			)
			if Vector2(along, offset.dot(outward)).length() <= w.catch_distance:
				w.baby_state[i] = DONE
				w.cargo.append(w.baby_zone[i])
				continue
		w.baby_radius[i] = radius - w.baby_fall[i] * STEP
	w.duck.step(action & HOLD, w.eased, STEP)
	w.earth_rotation -= w.earth_spin * STEP


static func _over_zone(w: World, zone: int) -> bool:
	var arc := w.arcs[zone - 1]
	var in_earth_frame := w.duck.angle() - w.earth_rotation
	return absf(angle_difference(arc.x, in_earth_frame)) <= arc.y - ARC_MARGIN


## Index of the pending baby to go for, or -1. Babies the player cannot have
## seen yet are not chased: a fair plan may not rely on off-screen knowledge.
static func _pick_baby(w: World, variant: int) -> int:
	var first := -1
	var second := -1
	var first_time := INF
	var second_time := INF
	for i in w.baby_state.size():
		if w.baby_state[i] != PENDING or w.baby_radius[i] > w.baby_seen[i]:
			continue
		var time_left := w.baby_radius[i] / w.baby_fall[i]
		if time_left < first_time:
			second = first
			second_time = first_time
			first = i
			first_time = time_left
		elif time_left < second_time:
			second = i
			second_time = time_left
	if variant == 1 and second >= 0:
		return second
	return first


## Whether to hold (dive) this step in order to meet baby `i`.
##
## A baby can be met on the high orbit or the low orbit, in the short window
## while its radius is within CATCH_BAND of that orbit. For each orbit and lap
## count, the duck must cover `need` radians in `time` seconds; that is possible
## when need / time lies between the two orbits' angular speeds. The earliest
## feasible meeting is chosen, then steering is bang-bang: behind schedule ->
## low (fast) orbit, ahead -> high (slow) orbit.
static func _steer_to_catch(w: World, i: int) -> bool:
	var gap := fposmod(w.baby_angle[i] - w.duck.angle() + MEET_SLACK, TAU) - MEET_SLACK
	var fall := w.baby_fall[i]
	var rate_now := DuckMotion.angular_speed(w.duck.radius)
	var best_time := INF
	var best_need := 0.0
	var best_low := true
	for low: bool in [false, true]:
		var orbit := DuckMotion.MIN_RADIUS if low else DuckMotion.MAX_RADIUS
		var time := (w.baby_radius[i] - orbit) / fall
		if time < -CATCH_BAND / fall or time >= best_time:
			continue
		time = maxf(time, STEP)
		for lap in MAX_LAPS:
			var need := gap + TAU * lap
			if need > LOW_RATE * time + MEET_SLACK:
				break
			if need >= HIGH_RATE * time - MEET_SLACK:
				best_time = time
				best_need = need
				best_low = low
				break
	if best_time == INF:
		return true  # Nothing lines up yet: dive and gain angle as fast as possible.
	if best_time < FINAL_APPROACH:
		return best_low
	# Angle covered if the duck switched to the catch orbit now, including the
	# extra (or missing) angle while it is still travelling there.
	var orbit_radius := DuckMotion.MIN_RADIUS if best_low else DuckMotion.MAX_RADIUS
	var orbit_rate := LOW_RATE if best_low else HIGH_RATE
	var travel := absf(w.duck.radius - orbit_radius) / DuckMotion.VERTICAL_SPEED
	var covered := orbit_rate * best_time + 0.5 * (rate_now - orbit_rate) * travel
	return best_need > covered
