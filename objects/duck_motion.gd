class_name DuckMotion
extends RefCounted

## The duck's orbital motion rules, kept apart from the Duck node so that
## SpawnPlanner can simulate exactly what the player's duck would do.
##
## The duck circles the planet at `radius`. Holding the dive key pulls it down
## to MIN_RADIUS, releasing lets it rise to MAX_RADIUS; lower orbits lap faster.

const MIN_RADIUS: float = 150.0
const MAX_RADIUS: float = 265.0
## Radial speed while climbing or diving (px/s).
const VERTICAL_SPEED: float = 500.0
## "eased" motion: how fast radial speed ramps toward +/-VERTICAL_SPEED (px/s^2).
const RADIAL_EASE_ACCELERATION: float = 5000.0
## Tangential speed in px per 1/60 s, at the lowest and highest orbit.
const LOW_ORBIT_SPEED: float = 10.0
const HIGH_ORBIT_SPEED: float = 8.0
const SPEED_SCALE: float = 60.0

## Clockwise angle from straight up (radians); grows without wrapping.
var theta: float = 0.0
var radius: float = MIN_RADIUS
## px/s, positive = away from the planet.
var radial_velocity: float = 0.0
var speed: float = LOW_ORBIT_SPEED


func step(hold: bool, eased: bool, delta: float) -> void:
	var target_velocity := -VERTICAL_SPEED if hold else VERTICAL_SPEED
	if eased:
		radial_velocity = move_toward(
			radial_velocity, target_velocity, RADIAL_EASE_ACCELERATION * delta
		)
	else:
		radial_velocity = target_velocity
	radius += radial_velocity * delta
	if radius <= MIN_RADIUS or radius >= MAX_RADIUS:
		radius = clampf(radius, MIN_RADIUS, MAX_RADIUS)
		radial_velocity = 0.0
	# Faster when closer to the planet; omega = v / r.
	speed = tangential_speed(radius)
	theta += speed / radius * SPEED_SCALE * delta


func position() -> Vector2:
	return Vector2(radius * sin(theta), -radius * cos(theta))


## Direction from the planet's centre, as a standard angle (Vector2.angle()).
func angle() -> float:
	return theta - PI * 0.5


func copy_from(other: DuckMotion) -> void:
	theta = other.theta
	radius = other.radius
	radial_velocity = other.radial_velocity
	speed = other.speed


static func tangential_speed(at_radius: float) -> float:
	var t := (at_radius - MIN_RADIUS) / (MAX_RADIUS - MIN_RADIUS)
	return lerpf(LOW_ORBIT_SPEED, HIGH_ORBIT_SPEED, t)


## Radians per second on a steady orbit at `at_radius`.
static func angular_speed(at_radius: float) -> float:
	return tangential_speed(at_radius) / at_radius * SPEED_SCALE
