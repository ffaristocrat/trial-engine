@tool
extends RefCounted
## The page layouts a comic can name. Each panel is a polygon in the page's live area, from 0,0 at the top
## left to 1,1 at the bottom right, and the panels are listed in reading order. Panels share edges: the
## page draws the gutters between them.

const NAMES := {
	columns_2_1_2 = [
		[[0,0],[0.28,0],[0.28,0.42],[0,0.42]],
		[[0,0.42],[0.28,0.42],[0.28,1],[0,1]],
		[[0.28,0],[0.6,0],[0.6,1],[0.28,1]],
		[[0.6,0],[1,0],[1,0.52],[0.6,0.52]],
		[[0.6,0.52],[1,0.52],[1,1],[0.6,1]],
	],
	slant_2_2_2 = [
		[[0,0],[0.4,0],[0.3724,0.46],[0,0.34]],
		[[0,0.34],[0.3724,0.46],[0.34,1],[0,1]],
		[[0.4,0],[0.72,0],[0.72,0.5],[0.3784,0.36]],
		[[0.3784,0.36],[0.72,0.5],[0.72,1],[0.34,1]],
		[[0.72,0],[1,0],[1,0.45],[0.72,0.45]],
		[[0.72,0.45],[1,0.45],[1,1],[0.72,1]],
	],
	pair_strip_tall = [
		[[0,0],[0.42,0],[0.42,0.6],[0,0.6]],
		[[0.42,0],[0.74,0],[0.74,0.6],[0.42,0.6]],
		[[0,0.6],[0.74,0.6],[0.74,1],[0,1]],
		[[0.74,0],[1,0],[1,1],[0.74,1]],
	],
	hero_stack = [
		[[0,0],[0.56,0],[0.56,1],[0,1]],
		[[0.56,0],[0.78,0],[0.78,0.36],[0.56,0.36]],
		[[0.78,0],[1,0],[1,0.36],[0.78,0.36]],
		[[0.56,0.36],[1,0.36],[1,1],[0.56,1]],
	],
	sliver_beat = [
		[[0,0],[0.3,0],[0.3,0.45],[0,0.45]],
		[[0,0.45],[0.3,0.45],[0.3,1],[0,1]],
		[[0.3,0],[0.52,0],[0.44,1],[0.3,1]],
		[[0.52,0],[0.62,0],[0.54,1],[0.44,1]],
		[[0.62,0],[1,0],[1,0.54],[0.58,0.5]],
		[[0.58,0.5],[1,0.54],[1,1],[0.54,1]],
	],
	shatter = [
		[[0,0],[0.56,0],[0.602,0.35],[0.26,0.56],[0,0.4]],
		[[0,0.4],[0.26,0.56],[0.22,1],[0,1]],
		[[0.26,0.56],[0.602,0.35],[0.68,1],[0.22,1]],
		[[0.56,0],[1,0],[1,0.46],[0.6248,0.54]],
		[[0.6248,0.54],[1,0.46],[1,1],[0.68,1]],
	],
	wide_and_multiples = [
		[[0,0],[0.64,0],[0.64,0.58],[0,0.58]],
		[[0,0.58],[0.2133,0.58],[0.2133,1],[0,1]],
		[[0.2133,0.58],[0.4267,0.58],[0.4267,1],[0.2133,1]],
		[[0.4267,0.58],[0.64,0.58],[0.64,1],[0.4267,1]],
		[[0.64,0],[1,0],[1,0.4],[0.64,0.4]],
		[[0.64,0.4],[1,0.4],[1,1],[0.64,1]],
	],
	map_cut_ins = [
		[[0,0],[1,0],[1,1],[0,1]],
		[[0.06,0.06],[0.24,0.02],[0.29,0.4],[0.13,0.45]],
		[[0.7,0.04],[0.93,0.09],[0.87,0.4],[0.66,0.34]],
		[[0.05,0.62],[0.31,0.56],[0.35,0.86],[0.09,0.94]],
		[[0.64,0.6],[0.95,0.66],[0.91,0.95],[0.61,0.88]],
	],
}

## Which panel is read first, second and so on once a layout is flipped left to right, for a comic read from the left.
const MIRRORED := {
	columns_2_1_2 = [3,4,2,0,1],
	slant_2_2_2 = [4,5,2,3,0,1],
	pair_strip_tall = [3,1,0,2],
	hero_stack = [2,1,3,0],
	sliver_beat = [4,5,3,2,0,1],
	shatter = [3,4,0,2,1],
	wide_and_multiples = [4,5,0,3,2,1],
	map_cut_ins = [0,2,1,4,3],
}

## Layouts whose panels after the first lie on top of it, with a keyline round each.
const INSETS := ["map_cut_ins"]


## A page's panel outlines in reading order, or [] if it names no layout and gives no shapes of its own.
## A comic read right to left shows every layout as its mirror image, so that its first panel is at the top right.
static func outlines(page: Dictionary, right_to_left := false) -> Array:
	if page.has("shapes"):
		return page.shapes
	var name: String = page.get("layout", "")
	if not NAMES.has(name):
		return []
	var mirrored: bool = page.get("mirrored", false)
	var order: Array = MIRRORED[name] if mirrored else range(NAMES[name].size())
	if mirrored == right_to_left:
		return order.map(func(i: int) -> Array: return NAMES[name][i])
	var flipped := []
	for i: int in order:
		flipped.append(NAMES[name][i].map(func(point: Array) -> Array: return [1.0 - point[0], point[1]]))
	return flipped
