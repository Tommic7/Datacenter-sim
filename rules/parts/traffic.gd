class_name TrafficPart extends Part
## Messages and files that really travel over the player's own cables. The work is done in rules/traffic.gd.
##   game.part("traffic").mail.send("d3", "d6", "Are you there?".to_utf8_buffer(), "hello.txt")
## `mail.told` tells what happens to it: start, lost, stall, resume, done, fail.

const ROOM := 150_000 ## bytes kept in the save. The oldest files go first

var mail := Traffic.new()

func fresh() -> Dictionary: return { files = {} } ## machine -> [{ name, type, bytes, from }]
func begin() -> void:
	mail.net = game.network.net
	mail.told.connect(func(event: String, _j: Dictionary, _p: Dictionary) -> void: if event == "done": _fit())
	loaded()
func loaded() -> void:
	mail.jobs = []
	for id in data.files.keys():
		if not (id is String and data.files[id] is Array): data.files.erase(id); continue
		data.files[id] = data.files[id].filter(func(f: Variant) -> bool: return f is Dictionary and f.get("name") is String and f.get("type") is String and f.get("bytes") is PackedByteArray and f.get("from") is String)
	mail.files = data.files
func undone(was: Dictionary) -> void: # undoing a cable does not unsend a message
	data.files = was.files
	mail.files = data.files
func _fit() -> void:
	var left := ROOM
	for list: Array in data.files.values(): for f: Dictionary in list: left -= f.bytes.size()
	for id: String in data.files.keys(): while left < 0 and data.files[id]: left += data.files[id].pop_front().bytes.size()

func tick(_hours: float, seconds: float) -> void:
	mail.step(seconds)
	if mail.files != data.files: data.files = mail.files
