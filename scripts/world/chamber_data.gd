class_name StyxChamberData
extends RefCounted

## Each glyph is one hand-placed cell. ~ river, # pillar, ^ plate, > dart,
## u amphora, @ arrival, s enemy portal, D exit, M mirror, C shop, O blessing.
const IDS: Array[String] = [
	"hub_obsidian_hall", "chamber_01_vestibule", "chamber_02_emerald_chasm",
	"chamber_03_pillar_colonnade", "chamber_04_twin_bridges", "chamber_05_crucible_pit",
	"chamber_06_midboss_sanctum", "chamber_07_charon_crossing", "chamber_08_labyrinth_traps",
	"chamber_09_fury_sanctum"
]
const NAMES: Array[String] = ["Obsidian Hall", "The Vestibule", "Emerald Chasm", "Pillar Colonnade", "The Twin Bridges", "Crucible Pit", "Elysian Sanctum", "Charon's Crossing", "Labyrinth of Thorns", "The Fury Sanctum"]
const LAYOUTS: Array = [
	["..u..D..u..",".#.......#.","...#...#...","u.........u",".M.........","......@....","...#...#...","...........","u.~~...~~.u",".#~~...~~#.","..~~...~~.."],
	["..u..D...u.",".#.....s.#.","...s.......",".....#...u.","....u......","D...^...s..","..#.....#..","u..........","....@....u.",".#.......#.","..u.....u.."],
	["..u..D....u",".#.s..~~.#.",".....~~~...",".~~..~~..s.",".~~......#.","D~~~~..^...","..~~~....~.","....#...~~.","u.s...@.~~.",".#......~#.","..u.....u.."],
	["..u..D..s..",".#..#..#..u","D..........","..#..#..#..","s.........s",".....^.....","..#..#..#..",".....u.....","u.s.....@..",".#..#..#..u","..u.....u.."],
	["..u..D...s.",".#..~~...#.","..s.~~..u..","....~~.....",".^......#..","D...~~...^.","..#.~~..s..","....~~.....","u.....@...u",".#.s~~...#.","....~~..u.."],
	["...u.D...s.",".#.......#.","..s..^...u.","...~~~~~...","..~~.s.~~..","D.~~...~~.^","..~~...~~..","...~~.~~...","u.#...@.#.u",".#.......#.","..u...>...."],
	["...u.D.u...",".....s#....","...........","u........^u","........~#.","D.s.....s..",".#~........",".^.........","u...@.....u","....#...^.u","..u.....u.."],
	["...u.D...u.",".#......s#.","...~~~~~...","...~.C.~...","u..~...~..u","D...s......","...~...~...","...~...~...","...~~.~~.u.",".#...@...#.","..u.....u.."],
	["..s..D.>.u.",".#..#....#.","..~.^.~..s.","..~.#.~~...","u...^....#.","D.#.~~.^...","..s..~#...>","..#..^...~.","u....#.@.~.",".#.....^.#.","..u>....u.."],
	["..u..D..u..","......#....",".......^...","u..^......u",".....s...#.","D..........",".#.....^...","..^........","u....@....u","....#......","...u...u..."]
]
## Each wave lists a fixed composition. A leading * marks an armored enemy.
const WAVES: Array = [
	[],
	[["cinder_skull","cinder_skull"], ["stygian_brute","cinder_skull","cinder_skull"]],
	[["cinder_skull","wraith_weaver","cinder_skull"], ["wraith_weaver","stygian_brute","cinder_skull"]],
	[["aegis_hoplite","wraith_weaver"], ["aegis_hoplite","cinder_skull","stygian_brute","cinder_skull"]],
	[["ashen_bombardier","aegis_hoplite","cinder_skull"], ["wraith_weaver","ashen_bombardier","shade_stalker"]],
	[["shade_stalker","stygian_brute","ashen_bombardier"], ["*aegis_hoplite","wraith_weaver","shade_stalker"]],
	[["*stygian_brute","cinder_skull","cinder_skull"], ["*shade_stalker","wraith_weaver","aegis_hoplite"]],
	[["cinder_skull","cinder_skull"], ["wraith_weaver","shade_stalker"]],
	[["shade_stalker","ashen_bombardier","aegis_hoplite"], ["*ashen_bombardier","wraith_weaver","cinder_skull"], ["*shade_stalker","*aegis_hoplite"]],
	[["nyxara"]]
]
const HALF: Vector2 = Vector2(82.0, 43.0)
const GODS: Array[String] = ["athena","zeus","ares","artemis","poseidon"]


static func project(x: float, y: float) -> Vector2:
	return Vector2((x-y)*HALF.x, (x+y-10.0)*HALF.y)


static func cell(point: Vector2) -> Vector2i:
	var sum: float = point.y / HALF.y + 10.0
	var diff: float = point.x / HALF.x
	return Vector2i(roundi((sum+diff)*0.5), roundi((sum-diff)*0.5))


static func glyph(rows: Array, x: int, y: int) -> String:
	if x < 0 or y < 0 or y >= rows.size() or x >= 11:
		return " "
	return String(rows[y]).substr(x, 1)


static func is_volcanic(index: int) -> bool:
	return index == 3 or index == 5


static func is_sanctum(index: int) -> bool:
	return index == 6 or index == 9


static func biome(index: int) -> String:
	match index:
		0: return "hub"
		3, 5: return "asphodel"
		6: return "sanctum"
		9: return "fury"
		_: return "tartarus"
