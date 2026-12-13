class_name WorldMood
extends RefCounted
## The time-of-day "mood" shared by everything that colours the world (stream A4):
## the sky (Atmosphere), the ground haze (Terrain), the world tint (Main) and
## the colour grading / glow / light rays (ScreenFx). One place, so they agree.
## All of it follows TimeManager.get_darkness() (0 day .. 1 night).
##
##   dark    0 day .. 1 night
##   sunset  0..1, peaks halfway through dusk and dawn (golden hour)
##   dawn    true while the night is ending (the sun comes up on the left)
##   blood   0..1 blood moon (only at night, fades with the dark)

## World y of the far horizon (just above the meadow's crest).
const HORIZON_Y := 380.0


static func darkness() -> float:
	return TimeManager.get_darkness()


static func sunset() -> float:
	return sin(darkness() * PI)


static func is_dawn() -> bool:
	return TimeManager.is_night()


static func blood() -> float:
	# Night N follows day N, so the red creeps in at that dusk and fades at dawn.
	return darkness() if GameState.is_blood_moon_night(GameState.day_number) else 0.0


## World tint for the CanvasModulate (Main/NightTint): warm day, golden dusk,
## moonlit blue night, red under the blood moon. Rooms use INTERIOR_TINT.
static func tint() -> Color:
	var dark := darkness()
	var night := GameConfig.GRADE_BLOOD_TINT if blood() > 0.0 else GameConfig.GRADE_NIGHT_TINT
	var base := GameConfig.GRADE_DAY_TINT.lerp(night, dark)
	var golden := Color.WHITE.lerp(GameConfig.GRADE_DUSK_TINT, sunset())
	return base * golden


## Where the sun is (world position), given the world rect the camera shows.
## It crosses the sky during the day, low near the horizon at both ends, and
## sinks behind the hills at dusk. At dawn it waits just under the horizon on
## the left (where it will rise).
static func sun_position(cam: Rect2) -> Vector2:
	var p := TimeManager.get_phase_progress() if TimeManager.is_day() else 0.0
	var dark := darkness()
	var x := cam.get_center().x + (p - 0.5) * cam.size.x * 0.9
	var y := HORIZON_Y - 60.0 - sin(p * PI) * 120.0 + dark * 140.0
	if TimeManager.is_night():
		x = cam.get_center().x - cam.size.x * 0.42
		y = HORIZON_Y + 40.0 - (1.0 - dark) * 90.0
	return Vector2(x, y)


## The moon crosses the sky during the night (rises left, sets right).
static func moon_position(cam: Rect2) -> Vector2:
	var p := TimeManager.get_phase_progress() if TimeManager.is_night() else 1.0
	var x := cam.get_center().x + (p - 0.5) * cam.size.x * 0.8
	var y := HORIZON_Y - 70.0 - sin(p * PI) * 130.0 + (1.0 - darkness()) * 120.0
	return Vector2(x, y)
