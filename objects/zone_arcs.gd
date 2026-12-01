class_name ZoneArcs
extends RefCounted

## Measures each continent's wedge from the zone collision polygons, so the
## spawn planner and the continent glow follow any edit to the scene.

const ZONE_COUNT: int = 6
## Polygon points closer to Earth's centre than this are the wedge's apex, not its rim.
const RIM_MIN_RADIUS: float = 20.0


## Per zone (index zone - 1): x = centre angle in Earth's frame, y = half width (rad).
static func measure(tree: SceneTree) -> Array[Vector2]:
	var arcs: Array[Vector2] = []
	arcs.resize(ZONE_COUNT)
	for zone: Area2D in tree.get_nodes_in_group("zones"):
		var rim := Vector2.ZERO
		var angles: Array[float] = []
		for shape in zone.get_children():
			var polygon := shape as CollisionPolygon2D
			if polygon == null:
				continue
			var to_earth := zone.transform * polygon.transform
			for point in polygon.polygon:
				var in_earth := to_earth * point
				if in_earth.length() >= RIM_MIN_RADIUS:
					rim += in_earth.normalized()
					angles.append(in_earth.angle())
		var centre := rim.angle()
		var half_width := 0.0
		for angle in angles:
			half_width = maxf(half_width, absf(angle_difference(centre, angle)))
		arcs[zone.check_zone() - 1] = Vector2(centre, half_width)
	return arcs
