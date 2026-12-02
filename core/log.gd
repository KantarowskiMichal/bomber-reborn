class_name Log
## Tiny leveled logger: Log.info("Arena", "Bomb placed").
##
## Messages below Log.level are dropped. Debug builds (running from the editor)
## default to INFO; exported release builds only show warnings and errors.
## Set Log.level = Log.Level.DEBUG to see everything while debugging.

enum Level { DEBUG, INFO, WARNING, ERROR }

static var level: Level = Level.INFO if OS.is_debug_build() else Level.WARNING


static func debug(source: String, message: String) -> void:
	_write(Level.DEBUG, source, message)


static func info(source: String, message: String) -> void:
	_write(Level.INFO, source, message)


static func warn(source: String, message: String) -> void:
	_write(Level.WARNING, source, message)


static func error(source: String, message: String) -> void:
	_write(Level.ERROR, source, message)


static func _write(msg_level: Level, source: String, message: String) -> void:
	if msg_level < level:
		return
	var line := "[%s] [%s] %s" % [Level.keys()[msg_level], source, message]
	match msg_level:
		Level.WARNING:
			push_warning(line)
		Level.ERROR:
			push_error(line)
		_:
			print(line)
