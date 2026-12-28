extends Control


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _draw() -> void:
	var center := size * 0.5
	var color := Color(1.0, 1.0, 1.0, 0.9)
	var horizontal := Vector2(8.0, 0.0)
	var vertical := Vector2(0.0, 8.0)
	draw_line(center - horizontal, center + horizontal, color, 2.0)
	draw_line(center - vertical, center + vertical, color, 2.0)
