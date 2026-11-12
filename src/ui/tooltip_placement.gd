extends RefCounted

const TEXT_META := &"hud_tooltip_text"
const GAP := 8.0
const VIEWPORT_MARGIN := 4.0


## Keep the preferred anchor when it fits, then try each side of the hardware cursor.
static func place(preferred: Vector2, size: Vector2, viewport: Rect2, cursor: Rect2) -> Rect2:
	var bounds := viewport.grow(-VIEWPORT_MARGIN)
	if size.x > bounds.size.x or size.y > bounds.size.y:
		return Rect2()
	var max_position := bounds.end - size
	var preferred_rect := Rect2(preferred.clamp(bounds.position, max_position), size)
	if not cursor.has_area():
		return preferred_rect

	var exclusion := cursor.grow(VIEWPORT_MARGIN)
	if not preferred_rect.intersects(exclusion):
		return preferred_rect

	# Clamping near an edge can move a candidate back onto the cursor.
	var candidates := [
		Vector2(preferred.x, exclusion.position.y - size.y),
		Vector2(preferred.x, exclusion.end.y),
		Vector2(exclusion.end.x, preferred.y),
		Vector2(exclusion.position.x - size.x, preferred.y),
	]
	for candidate: Vector2 in candidates:
		var rect := Rect2(candidate.clamp(bounds.position, max_position), size)
		if not rect.intersects(exclusion):
			return rect
	return Rect2()
