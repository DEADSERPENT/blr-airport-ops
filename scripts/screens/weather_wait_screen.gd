extends ScreenBase
## Reads the real weather over Bengaluru airport before a free play shift. Closes with the weather dictionary
## (live, or a seasonal estimate when offline), or null if the player backs out.

const TIMEOUT := 6.0

var _http: HTTPRequest
var _t := 0.0
var _finished := false
var _note := "Checking the weather over Kempegowda International Airport"


func _build() -> void:
	esc_enabled = true
	esc_result = null
	_http = HTTPRequest.new()
	_http.timeout = TIMEOUT
	add_child(_http)
	_http.request_completed.connect(_on_done)
	var err := _http.request(LiveData.URL)
	if err != OK:
		_fallback.call_deferred("No network")


func _on_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if _finished:
		return
	if result == HTTPRequest.RESULT_SUCCESS and code == 200:
		var json = JSON.parse_string(body.get_string_from_utf8())
		if json is Dictionary:
			var w := LiveData.interpret(json, LiveData.ist_now())
			if not w.is_empty():
				_finished = true
				_note = "Weather received"
				close(w)
				return
	_fallback("Weather service unavailable")


func _fallback(why: String) -> void:
	if _finished:
		return
	_finished = true
	_note = why + ". Using a seasonal estimate."
	close(LiveData.estimate(LiveData.ist_now()))


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	scrim(0.9)
	var c := vs * 0.5
	UIKit.display(self, "PREPARING SHIFT", Vector2(c.x - 190.0, c.y - 40.0), 44, UIKit.INK, 4.0)
	UIKit.text(self, _note, Vector2(0, c.y + 6.0), 15, UIKit.INK2, true, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	var now := LiveData.ist_now()
	UIKit.text(self, "%s  ·  %02d:%02d IST" % [LiveData.date_label(now), int(now.hour), int(now.minute)], Vector2(0, c.y + 34.0), 13, UIKit.INK3, true, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	# a small sweep instead of a spinner circle
	var w := 240.0
	var x0 := c.x - w * 0.5
	draw_rect(Rect2(x0, c.y + 62.0, w, 3.0), Color(1, 1, 1, 0.10))
	var k := fmod(_t * 0.9, 1.0)
	draw_rect(Rect2(x0 + (w - 70.0) * k, c.y + 62.0, 70.0, 3.0), UIKit.ACCENT)
	UIKit.text(self, "ESC to go back", Vector2(0, c.y + 96.0), 11, UIKit.INK3, true, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
