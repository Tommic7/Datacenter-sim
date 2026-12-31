class_name Store
## Saves on disk. Each slot is one file, so a rescue or a test can use its own and leave the player's game alone.

const DIR := "user://saves/"

static func path(slot: String) -> String: return DIR + slot.validate_filename() + ".json"
static func exists(slot: String) -> bool: return FileAccess.file_exists(path(slot))

static func write(game: Game, slot: String) -> bool:
	return write_text(slot, game.to_text())

## Written beside the old file first, so a crash halfway never costs the player their game.
static func write_text(slot: String, text: String) -> bool:
	DirAccess.make_dir_recursive_absolute(DIR)
	var to := path(slot)
	var f := FileAccess.open(to + ".new", FileAccess.WRITE)
	if f == null: return false
	var fine := f.store_string(text)
	f.close()
	return fine and DirAccess.rename_absolute(to + ".new", to) == OK

## "" when it worked. A save that cannot be read is kept beside the new one, never written over.
static func read(game: Game, slot: String) -> String:
	if not exists(slot): return "There is no save here yet."
	var text := FileAccess.get_file_as_string(path(slot))
	var why := game.from_text(text)
	if why: DirAccess.copy_absolute(path(slot), "%s%s.unreadable-%d.json" % [DIR, slot.validate_filename(), int(Time.get_unix_time_from_system())])
	return why

static func remove(slot: String) -> void:
	if exists(slot): DirAccess.remove_absolute(path(slot))

static func slots() -> PackedStringArray:
	var out := PackedStringArray()
	if DirAccess.dir_exists_absolute(DIR):
		for f in DirAccess.get_files_at(DIR):
			if f.ends_with(".json") and not f.contains(".unreadable-"): out.append(f.get_basename())
	return out
