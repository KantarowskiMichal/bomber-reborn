class_name Licenses
## The engine's license and the notices of the parts built into it, which
## the game must show its players: Godot's MIT license, and each
## third-party part's own (see "Complying with licenses" in the Godot
## docs). It all comes from the engine build that's running, so it's always
## the list for this build. Shown on the About screen, and written next to
## the desktop builds by tools/write_licenses.gd.

## The Godot license, introduced as the Godot docs suggest.
static func engine_notice() -> String:
	return "This game uses Godot Engine, available under the following license:\n\n" \
		+ Engine.get_license_text().strip_edges()


## The third-party parts: [{ "name", "copyright": its copyright lines,
## "license": the license's name (e.g. "Expat and Zlib") }], one per part
## of each component.
static func components() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for info: Dictionary in Engine.get_copyright_info():
		for part: Dictionary in info["parts"]:
			result.append({ "name": info["name"], "copyright": Array(part["copyright"]), "license": part["license"] })
	return result


## The full text of each license the parts use: { name: text }, by name.
static func license_texts() -> Dictionary:
	var texts := Engine.get_license_info()
	var names := texts.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	var sorted := {}
	for license_name: String in names:
		sorted[license_name] = (texts[license_name] as String).strip_edges()
	return sorted


## All of it as plain text (for GODOT_COPYRIGHT.txt).
static func plain_text() -> String:
	var lines := PackedStringArray([engine_notice(), "", "",
		"Godot Engine includes the following third-party parts, each under its own license.", ""])
	for part in components():
		lines.append("%s" % part["name"])
		for line: String in part["copyright"]:
			lines.append("  Copyright: %s" % line)
		lines.append("  License: %s" % part["license"])
		lines.append("")
	var texts := license_texts()
	for license_name: String in texts:
		lines.append("")
		lines.append("License: %s" % license_name)
		lines.append("")
		lines.append(texts[license_name])
	return "\n".join(lines) + "\n"
