extends Node
## State of the current multi-round match. Lives across scene changes, but is
## never saved to disk.
##
## Autoloaded as "MatchState". A match is a list of levels played in order; the
## first player to reach `wins_needed` round wins takes the match.

## Whether a match is in progress. False for a playtest / the Test Arena.
var active := false

## Ordered level paths to cycle through.
var levels: Array[String] = []

## Index into `levels` of the round being played.
var current_index := 0

## Round wins per player. Key = player id (1, 2, ...), value = wins.
var scores: Dictionary = {}

## Round wins required to take the match. Remembered between matches.
var wins_needed := 5

## Re-shuffle the level order every time it wraps around. Remembered between matches.
var shuffle := false

## The players by color (model), in player order, as of the last round.
## Scores are by player id (party order); if the party changes between
## rounds (online: a machine leaves) the ids shift, so scores follow the
## colors instead (see use_roster).
var _roster: Array = []


func start(level_paths: Array[String], p_wins_needed: int, p_shuffle: bool) -> void:
	assert(not level_paths.is_empty(), "A match needs at least one level")
	levels = level_paths.duplicate()
	wins_needed = p_wins_needed
	shuffle = p_shuffle
	if shuffle:
		levels.shuffle()
	current_index = 0
	scores.clear()
	_roster = []
	active = true


func end() -> void:
	active = false
	scores.clear()


## A round starts with these players (their models, in player order): each
## keeps their score even if their player id changed since the last round;
## players who left take theirs with them.
func use_roster(models: Array) -> void:
	if not _roster.is_empty() and models != _roster:
		var carried := {}
		for i in models.size():
			var before := _roster.find(models[i])
			if before >= 0 and scores.has(before + 1):
				carried[i + 1] = scores[before + 1]
		scores = carried
	_roster = models.duplicate()


func current_level_path() -> String:
	if levels.is_empty():
		return ""
	return levels[current_index]


func get_score(player_id: int) -> int:
	return scores.get(player_id, 0)


## Awards a round win. Returns true if that win takes the match.
func record_round_win(player_id: int) -> bool:
	scores[player_id] = get_score(player_id) + 1
	return scores[player_id] >= wins_needed


## Moves on to the next level, wrapping around (and re-shuffling if enabled).
func advance_level() -> void:
	if levels.is_empty():
		return
	current_index = (current_index + 1) % levels.size()
	if current_index == 0 and shuffle:
		levels.shuffle()
