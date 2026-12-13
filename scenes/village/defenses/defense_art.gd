class_name DefenseArt
extends RefCounted
## Art layout of the defenses (stream V2): sheet sizes, sprite offsets, muzzle
## and orb positions. The block between the GENERATED markers is written by
## tools/render_defenses.py: rerun the tool instead of editing it.

const DIR := "res://assets/sprites/defenses/hd/"

# BEGIN GENERATED (tools/render_defenses.py)
const TILT_SIN := 0.5000
const HEAD_FRAMES := 24
const MORTAR_FRAMES := 16
## head sheet per level: [frame size (texels), sprite offset (texels, scale 0.5)].
const HEAD_SHEET := {
	1: [Vector2i(292, 168), Vector2(-146, -213)],
	2: [Vector2i(304, 172), Vector2(-152, -215)],
	3: [Vector2i(326, 204), Vector2(-163, -225)],
}
## tube sheet per level: [frame size (texels), sprite offset (texels, scale 0.5)].
const TUBE_SHEET := {
	1: [Vector2i(140, 141), Vector2(-70, -177)],
	2: [Vector2i(152, 149), Vector2(-76, -185)],
	3: [Vector2i(156, 156), Vector2(-78, -189)],
}
## Muzzle points per level -> per barrel -> per frame (world px from the node origin).
## Turret Lv 3: barrels 0 and 1 are the machine guns, 2 is the cannon.
const HEAD_MUZZLES := {
	1: [
		[Vector2(70.2, -64.5), Vector2(67.8, -55.4), Vector2(60.8, -47), Vector2(49.6, -39.7), Vector2(35.1, -34.1), Vector2(18.2, -30.6), Vector2(0, -29.4), Vector2(-18.2, -30.6), Vector2(-35.1, -34.1), Vector2(-49.6, -39.7), Vector2(-60.8, -47), Vector2(-67.8, -55.4), Vector2(-70.2, -64.5), Vector2(-67.8, -73.6), Vector2(-60.8, -82.1), Vector2(-49.6, -89.3), Vector2(-35.1, -94.9), Vector2(-18.2, -98.4), Vector2(-0, -99.6), Vector2(18.2, -98.4), Vector2(35.1, -94.9), Vector2(49.6, -89.3), Vector2(60.8, -82.1), Vector2(67.8, -73.6)],
	],
	2: [
		[Vector2(72.8, -68.1), Vector2(72.2, -58.6), Vector2(66.6, -49.4), Vector2(56.5, -41.3), Vector2(42.6, -34.8), Vector2(25.7, -30.3), Vector2(7.2, -28.1), Vector2(-11.9, -28.4), Vector2(-30.2, -31.2), Vector2(-46.4, -36.3), Vector2(-59.5, -43.2), Vector2(-68.5, -51.7), Vector2(-72.8, -61), Vector2(-72.2, -70.5), Vector2(-66.6, -79.6), Vector2(-56.5, -87.7), Vector2(-42.6, -94.3), Vector2(-25.7, -98.8), Vector2(-7.2, -100.9), Vector2(11.9, -100.6), Vector2(30.2, -97.8), Vector2(46.4, -92.8), Vector2(59.5, -85.8), Vector2(68.5, -77.4)],
		[Vector2(72.8, -61), Vector2(68.5, -51.7), Vector2(59.5, -43.2), Vector2(46.4, -36.3), Vector2(30.2, -31.2), Vector2(11.9, -28.4), Vector2(-7.1, -28.1), Vector2(-25.7, -30.3), Vector2(-42.6, -34.8), Vector2(-56.5, -41.3), Vector2(-66.6, -49.4), Vector2(-72.2, -58.6), Vector2(-72.8, -68.1), Vector2(-68.5, -77.4), Vector2(-59.5, -85.8), Vector2(-46.4, -92.8), Vector2(-30.2, -97.8), Vector2(-11.9, -100.6), Vector2(7.1, -100.9), Vector2(25.7, -98.8), Vector2(42.6, -94.3), Vector2(56.5, -87.7), Vector2(66.6, -79.6), Vector2(72.2, -70.5)],
	],
	3: [
		[Vector2(72.8, -76.8), Vector2(74.4, -67.1), Vector2(70.8, -57.6), Vector2(62.5, -48.8), Vector2(49.9, -41.4), Vector2(33.9, -35.9), Vector2(15.6, -32.6), Vector2(-3.8, -31.9), Vector2(-22.9, -33.6), Vector2(-40.4, -37.8), Vector2(-55.2, -44.1), Vector2(-66.3, -52.1), Vector2(-72.8, -61.2), Vector2(-74.4, -70.9), Vector2(-70.8, -80.5), Vector2(-62.5, -89.3), Vector2(-49.9, -96.7), Vector2(-33.9, -102.2), Vector2(-15.6, -105.4), Vector2(3.8, -106.2), Vector2(22.9, -104.5), Vector2(40.4, -100.3), Vector2(55.2, -94), Vector2(66.3, -86)],
		[Vector2(72.8, -61.2), Vector2(66.3, -52.1), Vector2(55.2, -44.1), Vector2(40.4, -37.8), Vector2(22.9, -33.6), Vector2(3.8, -31.9), Vector2(-15.6, -32.6), Vector2(-33.9, -35.9), Vector2(-49.9, -41.4), Vector2(-62.5, -48.8), Vector2(-70.8, -57.6), Vector2(-74.4, -67.1), Vector2(-72.8, -76.8), Vector2(-66.3, -86), Vector2(-55.2, -94), Vector2(-40.4, -100.3), Vector2(-22.9, -104.5), Vector2(-3.8, -106.2), Vector2(15.6, -105.4), Vector2(33.9, -102.2), Vector2(49.9, -96.7), Vector2(62.5, -89.3), Vector2(70.8, -80.5), Vector2(74.4, -70.9)],
		[Vector2(73.4, -60.6), Vector2(70.9, -51.1), Vector2(63.6, -42.2), Vector2(51.9, -34.6), Vector2(36.7, -28.8), Vector2(19, -25.1), Vector2(0, -23.9), Vector2(-19, -25.1), Vector2(-36.7, -28.8), Vector2(-51.9, -34.6), Vector2(-63.6, -42.2), Vector2(-70.9, -51.1), Vector2(-73.4, -60.6), Vector2(-70.9, -70.1), Vector2(-63.6, -79), Vector2(-51.9, -86.6), Vector2(-36.7, -92.4), Vector2(-19, -96.1), Vector2(-0, -97.3), Vector2(19, -96.1), Vector2(36.7, -92.4), Vector2(51.9, -86.6), Vector2(63.6, -79), Vector2(70.9, -70.1)],
	],
}
const TUBE_MUZZLES := {
	1: [
		[Vector2(23.3, -71.1), Vector2(21.5, -66.6), Vector2(16.5, -62.8), Vector2(8.9, -60.3), Vector2(0, -59.4), Vector2(-8.9, -60.3), Vector2(-16.5, -62.8), Vector2(-21.5, -66.6), Vector2(-23.3, -71.1), Vector2(-21.5, -75.5), Vector2(-16.5, -79.3), Vector2(-8.9, -81.8), Vector2(-0, -82.7), Vector2(8.9, -81.8), Vector2(16.5, -79.3), Vector2(21.5, -75.5)],
	],
	2: [
		[Vector2(25.7, -73.7), Vector2(23.8, -68.8), Vector2(18.2, -64.6), Vector2(9.8, -61.8), Vector2(0, -60.9), Vector2(-9.8, -61.8), Vector2(-18.2, -64.6), Vector2(-23.8, -68.8), Vector2(-25.7, -73.7), Vector2(-23.8, -78.6), Vector2(-18.2, -82.8), Vector2(-9.8, -85.6), Vector2(-0, -86.6), Vector2(9.8, -85.6), Vector2(18.2, -82.8), Vector2(23.8, -78.6)],
	],
	3: [
		[Vector2(25.7, -78.6), Vector2(27.5, -73.3), Vector2(25.1, -68.1), Vector2(18.8, -63.7), Vector2(9.8, -60.9), Vector2(-0.8, -60), Vector2(-11.3, -61.2), Vector2(-20, -64.3), Vector2(-25.7, -68.8), Vector2(-27.5, -74.1), Vector2(-25.1, -79.4), Vector2(-18.8, -83.7), Vector2(-9.8, -86.6), Vector2(0.8, -87.5), Vector2(11.3, -86.3), Vector2(20, -83.1)],
		[Vector2(25.7, -68.8), Vector2(20, -64.3), Vector2(11.3, -61.2), Vector2(0.8, -60), Vector2(-9.8, -60.9), Vector2(-18.8, -63.7), Vector2(-25.1, -68.1), Vector2(-27.5, -73.3), Vector2(-25.7, -78.6), Vector2(-20, -83.1), Vector2(-11.3, -86.3), Vector2(-0.8, -87.5), Vector2(9.7, -86.6), Vector2(18.8, -83.7), Vector2(25.1, -79.4), Vector2(27.5, -74.1)],
	],
}
## Tesla orb centre per level (world px from the node origin).
const TESLA_ORB := {
	1: Vector2(0, -109.3),
	2: Vector2(0, -117.9),
	3: Vector2(0, -126.6),
}
# END GENERATED


## Sheet frame (0..frames-1) that looks along the screen direction `dir`.
## Frame k was rendered at ground azimuth TAU * k / frames (0 = right, frames/4 =
## toward the camera); on screen the ground is squashed by TILT_SIN.
static func frame_for(dir: Vector2, frames: int) -> int:
	if dir.length_squared() < 0.0001:
		return frames / 4
	var azimuth := atan2(dir.y / TILT_SIN, dir.x)
	return posmod(roundi(azimuth / TAU * frames), frames)


## Screen direction a frame looks along (not normalized: shorter = toward/away from you).
static func frame_dir(frame: int, frames: int) -> Vector2:
	var azimuth := TAU * frame / frames
	return Vector2(cos(azimuth), sin(azimuth) * TILT_SIN)


## Base sprite of a defense at `level`: hd/<id>.png, hd/<id>_l2.png...
static func base_path(id: StringName, level: int, suffix: String = "") -> String:
	var name := String(id) + ("_l%d" % level if level > 1 else "") + suffix
	return DIR + name + ".png"
