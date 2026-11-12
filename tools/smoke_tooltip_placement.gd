extends SceneTree

const TooltipPlacement = preload("res://src/ui/tooltip_placement.gd")

var _failures := 0


func _initialize() -> void:
	var viewport := Rect2(0, 0, 1280, 720)
	var size := Vector2(160, 44)
	var preferred := Vector2(480, 516)
	var result := _check(preferred, size, viewport, Rect2(500, 580, 38, 45), "normal build card")
	_expect(result.position == preferred, "normal build card keeps its anchor")

	# A 41×45 grab cursor with a (14, 14) hotspot at half-size canvas stretch.
	var grab_cursor := Rect2(522, 540, 82, 90)
	result = _check(preferred, size, viewport, grab_cursor, "scaled grab cursor")
	_expect(result.end.y <= grab_cursor.position.y, "build card moves upward when the cursor overlaps")

	var top_right_cursor := Rect2(1258, 0, 36, 45)
	result = _check(Vector2(1258, -52), size, viewport, top_right_cursor, "top right resource icon")
	_expect(result.position.y >= top_right_cursor.end.y, "top right tooltip moves below the cursor")

	var narrow := Rect2(12, 20, 180, 90)
	var centered_cursor := Rect2(72, 42, 38, 45)
	result = _check(Vector2(74, 26), Vector2(54, 52), narrow, centered_cursor, "narrow viewport")
	_expect(result.position.x >= centered_cursor.end.x, "narrow viewport tries a side when vertical placement fails")

	result = TooltipPlacement.place(Vector2(5, 5), Vector2(60, 44), Rect2(0, 0, 80, 60), Rect2(22, 10, 38, 45))
	_expect(not result.has_area(), "tooltip stays hidden if no position avoids the cursor")
	result = TooltipPlacement.place(preferred, Vector2(1280, 44), viewport, grab_cursor)
	_expect(not result.has_area(), "tooltip stays hidden if larger than the safe viewport")

	if _failures == 0:
		print("TOOLTIP_PLACEMENT_SMOKE_OK")
	quit(0 if _failures == 0 else 1)


func _check(preferred: Vector2, size: Vector2, viewport: Rect2, cursor: Rect2, label: String) -> Rect2:
	var result := TooltipPlacement.place(preferred, size, viewport, cursor)
	_expect(result.size == size and viewport.encloses(result) and not result.intersects(cursor), label)
	return result


func _expect(condition: bool, label: String) -> void:
	if not condition:
		_failures += 1
		push_error(label)
