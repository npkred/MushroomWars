extends Node2D
## Decorative props in the overworld (v0.6, stream A2): rocks, bushes, ferns,
## tall grass, wild mushrooms, logs, fences, flower patches, barrels and crates.
## Lives in Overworld/YSort so props y-sort with characters.
##
## Art: assets/sprites/environment/hd/props/<kind>.png (tools/render_buildings.py),
## 2x, centred on the anchor (the prop's foot) with its soft shadow baked in.
## The layout below is generated (deterministic) by
##   python3 tools/render_buildings.py --layout
## which keeps props off the road, plots, doors, buildings, trees, village lots,
## lamps and the lanes the neighbor/minions/helpers walk. At runtime anything that
## would still overlap a live blocker (e.g. after a scene edit) is skipped.
## Small props have no collision; boulders and logs are solid but only sit
## outside GameConfig.WALK_AREA.

const PROP_DIR := "res://assets/sprites/environment/hd/props/"
const SWAY_SHADER := preload("res://assets/shaders/a2_prop_sway.gdshader")
const NIGHT_GLOW := preload("res://scenes/buildings/common/night_glow.gd")

## Foliage that sways in the wind (strength multiplier).
const SWAY := {
	&"grass_1": 1.0, &"grass_2": 1.0, &"grass_3": 1.0, &"fern_1": 0.8, &"fern_2": 0.8,
	&"flowers_daisy": 0.9, &"flowers_poppy": 0.9, &"flowers_bell": 0.9,
	&"bush_1": 0.35, &"bush_2": 0.35, &"bush_berry": 0.35, &"bush_flower": 0.35,
}
## Solid props: footprint size (game px), centred a little above the anchor.
const SOLID := {
	&"boulder_1": Vector2(58, 16), &"boulder_2": Vector2(50, 16),
	&"log_1": Vector2(48, 12), &"log_2": Vector2(32, 10),
}
## Props that light up at night (they have a <kind>_glow.png).
const GLOWING := [&"shrooms_glow"]

## [kind, x, y, flip_h] in world (game) px.
# BEGIN LAYOUT
const LAYOUT := [
	[&"rock_1", -1247, 392, false],
	[&"flowers_poppy", 1025, 392, true],
	[&"flowers_poppy", 1129, 392, false],
	[&"grass_3", 1522, 392, true],
	[&"shrooms_brown", 1625, 392, false],
	[&"pebbles", 1737, 392, false],
	[&"shrooms_red", 1898, 392, false],
	[&"grass_3", -1177, 393, true],
	[&"grass_1", -734, 393, true],
	[&"grass_3", -693, 393, true],
	[&"rock_2", 227, 393, false],
	[&"shrooms_glow", 541, 393, false],
	[&"grass_3", 647, 393, false],
	[&"shrooms_glow", 827, 393, false],
	[&"flowers_daisy", 1094, 393, false],
	[&"rock_2", 1462, 393, false],
	[&"grass_3", 1591, 393, false],
	[&"flowers_daisy", -1149, 394, false],
	[&"grass_3", 416, 394, false],
	[&"rock_2", 622, 394, false],
	[&"grass_2", -1091, 395, false],
	[&"flowers_poppy", -926, 395, false],
	[&"rock_1", -797, 395, false],
	[&"grass_1", 80, 395, false],
	[&"grass_3", 116, 395, true],
	[&"pebbles", 1067, 395, false],
	[&"grass_3", 1780, 395, false],
	[&"grass_3", -820, 396, true],
	[&"flowers_poppy", -450, 396, true],
	[&"grass_3", 181, 396, false],
	[&"shrooms_red", 389, 396, false],
	[&"grass_3", 699, 396, false],
	[&"shrooms_red", 738, 396, false],
	[&"flowers_daisy", 899, 396, false],
	[&"fern_2", 945, 396, true],
	[&"grass_3", 1440, 396, false],
	[&"flowers_poppy", -848, 397, false],
	[&"grass_3", 805, 397, true],
	[&"grass_3", 860, 397, true],
	[&"grass_3", 1564, 397, true],
	[&"flowers_bell", 1675, 398, true],
	[&"grass_3", 441, 399, false],
	[&"grass_3", 774, 399, false],
	[&"grass_3", -1199, 400, false],
	[&"rock_1", -983, 400, false],
	[&"grass_1", 24, 400, false],
	[&"flowers_daisy", 320, 400, false],
	[&"pebbles", 599, 400, false],
	[&"grass_3", 1398, 400, true],
	[&"flowers_bell", 1646, 400, false],
	[&"shrooms_brown", -232, 401, false],
	[&"shrooms_glow", -1117, 402, false],
	[&"flowers_bell", -1064, 402, false],
	[&"flowers_bell", -904, 402, true],
	[&"flowers_daisy", 1372, 402, true],
	[&"flowers_bell", 1823, 402, false],
	[&"grass_1", -488, 404, false],
	[&"grass_1", 258, 405, true],
	[&"grass_1", 1144, 405, false],
	[&"shrooms_glow", 1614, 405, false],
	[&"grass_3", -962, 406, false],
	[&"flowers_daisy", 135, 406, false],
	[&"grass_2", 500, 406, false],
	[&"rock_3", 557, 406, false],
	[&"grass_3", 882, 407, true],
	[&"grass_3", 1512, 407, false],
	[&"flowers_poppy", -199, 408, false],
	[&"rock_2", 1415, 408, false],
	[&"grass_1", 1460, 408, true],
	[&"flowers_bell", 1876, 408, true],
	[&"shrooms_brown", 72, 409, false],
	[&"pebbles", 458, 409, false],
	[&"flowers_bell", 1587, 409, false],
	[&"grass_3", 403, 411, true],
	[&"grass_1", 983, 411, true],
	[&"grass_3", -1217, 412, false],
	[&"rock_3", -440, 412, false],
	[&"flowers_poppy", 907, 412, false],
	[&"flowers_poppy", 931, 412, true],
	[&"grass_3", 1083, 412, true],
	[&"flowers_daisy", 362, 413, false],
	[&"grass_1", 1673, 413, false],
	[&"rock_2", 1774, 413, false],
	[&"shrooms_red", 237, 414, false],
	[&"flowers_bell", 1700, 414, true],
	[&"rock_1", 1727, 414, false],
	[&"flowers_bell", 302, 415, true],
	[&"flowers_poppy", 786, 415, false],
	[&"rock_1", 1033, 416, false],
	[&"grass_1", 1390, 416, false],
	[&"flowers_poppy", 1859, 416, true],
	[&"flowers_poppy", 1427, 417, false],
	[&"grass_3", -243, 418, true],
	[&"grass_1", 1828, 418, false],
	[&"grass_3", -691, 420, true],
	[&"grass_3", 590, 420, true],
	[&"grass_2", 1354, 420, true],
	[&"flowers_daisy", -716, 421, true],
	[&"grass_1", 424, 421, false],
	[&"fern_2", 1564, 421, true],
	[&"grass_1", 1885, 425, true],
	[&"pebbles", 68, 428, false],
	[&"bush_2", 111, 430, false],
	[&"boulder_2", 22, 431, false],
	[&"bush_1", 549, 431, false],
	[&"bush_2", 1061, 431, false],
	[&"bush_1", 1130, 431, false],
	[&"bush_berry", 1510, 431, false],
	[&"shrooms_brown", 1658, 431, false],
	[&"boulder_2", 158, 432, false],
	[&"bush_flower", 331, 432, false],
	[&"bush_1", 478, 432, false],
	[&"bush_2", -1220, 434, false],
	[&"bush_flower", 262, 434, false],
	[&"bush_1", 1611, 434, false],
	[&"boulder_1", 850, 435, false],
	[&"grass_1", 1035, 435, true],
	[&"log_1", 1004, 436, false],
	[&"shrooms_brown", 296, 437, false],
	[&"log_2", 381, 437, false],
	[&"rock_2", 449, 437, false],
	[&"rock_1", 786, 437, false],
	[&"bush_1", 908, 437, false],
	[&"log_2", 954, 438, false],
	[&"fern_1", -213, 439, true],
	[&"flowers_bell", 879, 439, false],
	[&"rock_2", -1254, 440, false],
	[&"bush_flower", 213, 440, false],
	[&"rock_2", -1202, 444, false],
	[&"bush_berry", -703, 444, false],
	[&"log_2", 57, 444, false],
	[&"bush_2", 1421, 444, false],
	[&"grass_3", 97, 445, false],
	[&"grass_1", 980, 445, true],
	[&"shrooms_glow", 526, 446, false],
	[&"rock_2", -956, 447, false],
	[&"bush_berry", 130, 447, false],
	[&"grass_3", 174, 447, true],
	[&"grass_3", 466, 447, false],
	[&"boulder_1", 1374, 447, false],
	[&"bush_1", -460, 449, false],
	[&"grass_1", 30, 449, true],
	[&"grass_1", 428, 449, true],
	[&"bush_2", 1542, 449, false],
	[&"log_1", 1881, 449, false],
	[&"grass_3", 253, 450, false],
	[&"bush_1", 1467, 450, false],
	[&"shrooms_red", 1630, 450, false],
	[&"bush_flower", 1037, 452, false],
	[&"bush_2", 570, 453, false],
	[&"grass_3", -231, 454, false],
	[&"bush_berry", 935, 454, false],
	[&"grass_3", 17, 455, true],
	[&"shrooms_brown", 84, 455, false],
	[&"fern_1", 280, 455, true],
	[&"bush_berry", 326, 455, false],
	[&"log_1", 380, 455, false],
	[&"bush_2", 1089, 455, false],
	[&"bush_1", 817, 456, false],
	[&"flowers_daisy", 978, 456, false],
	[&"grass_1", 854, 458, true],
	[&"grass_3", 1410, 458, true],
	[&"shrooms_red", 103, 459, false],
	[&"pebbles", 1153, 459, false],
	[&"grass_1", 1516, 459, false],
	[&"shrooms_glow", 1576, 460, false],
	[&"grass_3", -702, 461, false],
	[&"log_1", 216, 461, false],
	[&"rock_2", 906, 462, false],
	[&"shrooms_glow", 1494, 462, false],
	[&"log_2", 1620, 462, false],
	[&"log_2", 1650, 462, false],
	[&"grass_3", 301, 463, true],
	[&"bush_2", 1003, 463, false],
	[&"flowers_daisy", 1068, 464, true],
	[&"bush_2", 439, 465, false],
	[&"grass_3", 1052, 465, true],
	[&"crate_stack", -1232, 466, false],
	[&"grass_1", -720, 466, true],
	[&"flowers_bell", 252, 467, true],
	[&"bush_2", 883, 467, false],
	[&"grass_1", 978, 467, false],
	[&"flowers_daisy", 1556, 467, true],
	[&"grass_3", 132, 468, false],
	[&"pebbles", -493, 469, false],
	[&"flowers_poppy", -1198, 470, true],
	[&"fern_1", 157, 470, true],
	[&"grass_3", 1028, 470, true],
	[&"bush_berry", 44, 471, false],
	[&"bush_flower", 1432, 471, false],
	[&"bush_1", 1110, 474, false],
	[&"log_2", 84, 475, false],
	[&"grass_2", 346, 475, false],
	[&"rock_2", 789, 476, false],
	[&"flowers_bell", 179, 477, false],
	[&"bush_flower", 292, 477, false],
	[&"bush_2", 388, 477, false],
	[&"bush_1", 848, 479, false],
	[&"fence_1", -1242, 480, false],
	[&"grass_1", 1394, 480, true],
	[&"bush_2", -212, 481, false],
	[&"bush_flower", 1363, 481, false],
	[&"fern_1", 1872, 481, false],
	[&"bush_2", -456, 482, false],
	[&"fern_2", 233, 482, true],
	[&"rock_2", 815, 482, false],
	[&"bush_2", 968, 482, false],
	[&"grass_3", 1063, 483, true],
	[&"fern_1", 112, 485, true],
	[&"bush_2", 434, 485, false],
	[&"log_2", 1042, 486, false],
	[&"bush_berry", -705, 487, false],
	[&"fern_1", 202, 487, true],
	[&"bush_1", 903, 487, false],
	[&"grass_1", 27, 488, true],
	[&"shrooms_red", 1082, 489, false],
	[&"grass_2", 1126, 489, true],
	[&"grass_3", 823, 491, false],
	[&"pebbles", -490, 494, false],
	[&"fern_1", 69, 495, true],
	[&"grass_3", 984, 496, false],
	[&"grass_3", 1012, 496, true],
	[&"grass_3", -209, 497, true],
	[&"flowers_daisy", -240, 499, true],
	[&"shrooms_glow", 848, 499, false],
	[&"shrooms_red", 448, 500, false],
	[&"grass_1", 417, 501, true],
	[&"grass_1", 1027, 501, false],
	[&"flowers_daisy", 932, 502, true],
	[&"flowers_daisy", -474, 504, false],
	[&"pebbles", 1471, 505, false],
	[&"grass_3", -699, 507, true],
	[&"grass_1", 907, 507, false],
	[&"grass_3", -1212, 511, false],
	[&"flowers_poppy", 147, 514, true],
	[&"flowers_daisy", 1146, 520, false],
	[&"flowers_daisy", 1048, 522, false],
	[&"flowers_bell", 824, 523, true],
	[&"grass_3", -233, 524, false],
	[&"shrooms_brown", 1104, 524, false],
	[&"flowers_daisy", 868, 525, true],
	[&"grass_1", 945, 525, true],
	[&"flowers_poppy", 1896, 525, true],
	[&"grass_1", 15, 527, true],
	[&"rock_3", -445, 529, false],
	[&"grass_1", 1460, 533, true],
	[&"flowers_daisy", 439, 536, true],
	[&"grass_3", 797, 539, true],
	[&"shrooms_red", 908, 543, false],
	[&"rock_1", 834, 546, false],
	[&"flowers_poppy", 1892, 547, true],
	[&"grass_1", 1088, 548, false],
	[&"flowers_poppy", 1131, 549, false],
	[&"grass_1", -217, 550, true],
	[&"rock_3", 952, 550, false],
	[&"grass_2", 1034, 553, false],
	[&"flowers_daisy", 1460, 557, false],
	[&"grass_1", -479, 562, true],
	[&"pebbles", 429, 562, false],
	[&"shrooms_red", -436, 563, false],
	[&"flowers_bell", 1861, 564, false],
	[&"grass_1", 901, 571, false],
	[&"flowers_bell", 29, 572, true],
	[&"rock_2", 816, 572, false],
	[&"rock_2", -188, 574, false],
	[&"fern_2", 991, 575, false],
	[&"flowers_poppy", -243, 577, false],
	[&"rock_2", -450, 580, false],
	[&"grass_3", 1098, 580, true],
	[&"flowers_bell", 1039, 588, true],
	[&"shrooms_glow", 411, 593, false],
	[&"flowers_bell", 946, 593, true],
	[&"grass_3", 457, 595, false],
	[&"flowers_poppy", 1136, 608, true],
	[&"shrooms_brown", 909, 609, false],
	[&"grass_3", 1029, 611, true],
	[&"shrooms_glow", 8, 612, false],
	[&"flowers_daisy", -1082, 616, false],
	[&"flowers_poppy", 1090, 619, false],
	[&"flowers_bell", -32, 623, true],
	[&"grass_3", -838, 624, true],
	[&"crate", -592, 626, false],
	[&"flowers_daisy", 1206, 629, true],
	[&"grass_3", 1165, 631, false],
	[&"shrooms_red", 3, 634, false],
	[&"rock_2", 40, 634, false],
	[&"shrooms_red", 1116, 636, false],
	[&"sack", -600, 640, false],
	[&"pebbles", -1082, 644, false],
	[&"flowers_bell", -569, 648, true],
	[&"grass_3", 1140, 654, false],
	[&"grass_3", 1204, 660, true],
	[&"pebbles", -37, 662, false],
	[&"grass_3", 9, 663, false],
	[&"rock_2", 1083, 669, false],
	[&"grass_3", -585, 670, true],
	[&"flowers_daisy", -838, 671, true],
	[&"flowers_bell", 1176, 677, false],
	[&"shrooms_brown", 1122, 679, false],
	[&"rock_1", -54, 690, false],
	[&"grass_3", 325, 693, true],
	[&"flowers_poppy", -837, 695, false],
	[&"grass_1", 29, 700, true],
	[&"flowers_daisy", 1094, 703, true],
	[&"flowers_poppy", -1080, 705, false],
	[&"rock_2", 201, 708, false],
	[&"flowers_daisy", -14, 712, true],
	[&"flowers_poppy", -56, 719, false],
	[&"hay_bale", -588, 722, false],
	[&"flowers_poppy", 4, 736, true],
	[&"grass_3", 202, 749, true],
	[&"flowers_daisy", 27, 755, false],
	[&"grass_3", 195, 777, true],
	[&"rock_2", -835, 780, false],
	[&"flowers_daisy", -1082, 786, true],
	[&"crate_stack", 22, 796, false],
	[&"grass_3", 831, 796, false],
	[&"flowers_poppy", 746, 803, true],
	[&"crate", 200, 808, false],
	[&"flowers_daisy", 782, 809, false],
	[&"flowers_poppy", 1374, 809, false],
	[&"flowers_bell", -1080, 811, true],
	[&"barrel", 8, 812, false],
	[&"flower_pot", 40, 816, false],
	[&"grass_1", -1370, 819, false],
	[&"grass_3", -839, 824, true],
	[&"pebbles", 1374, 830, false],
	[&"flowers_bell", 765, 833, false],
	[&"shrooms_glow", -1083, 835, false],
	[&"grass_3", 827, 837, false],
	[&"flowers_poppy", -1078, 856, true],
	[&"grass_1", 1374, 857, false],
	[&"shrooms_red", -1405, 858, false],
	[&"flowers_daisy", -1408, 879, true],
	[&"grass_1", 1603, 880, true],
	[&"grass_3", 1649, 881, true],
	[&"pebbles", 51, 908, false],
	[&"rock_3", 108, 914, false],
	[&"grass_1", 335, 926, true],
	[&"grass_1", 389, 926, false],
	[&"rock_3", -144, 927, false],
	[&"grass_1", 190, 929, true],
	[&"flowers_bell", -60, 931, false],
	[&"grass_1", -395, 933, true],
	[&"fern_1", -238, 936, true],
	[&"grass_3", -19, 936, false],
	[&"flowers_poppy", 263, 940, true],
	[&"pebbles", 138, 943, false],
	[&"grass_1", 45, 946, false],
	[&"shrooms_red", -209, 949, false],
	[&"flowers_daisy", -92, 952, true],
	[&"grass_1", 729, 952, false],
	[&"rock_2", -621, 953, false],
	[&"grass_1", -241, 953, false],
	[&"grass_3", 1009, 953, true],
	[&"flowers_poppy", -832, 954, true],
	[&"flowers_poppy", -488, 955, false],
	[&"grass_3", -60, 955, false],
	[&"flowers_daisy", -576, 956, false],
	[&"shrooms_red", -295, 956, false],
	[&"flowers_daisy", 303, 956, false],
	[&"rock_1", -372, 958, false],
	[&"shrooms_brown", 96, 958, false],
	[&"grass_1", 580, 958, true],
	[&"crate", -660, 960, false],
	[&"shrooms_red", -168, 960, false],
	[&"fern_2", 652, 960, false],
	[&"grass_1", -15, 963, true],
	[&"log_2", 395, 964, false],
	[&"grass_1", 466, 964, true],
	[&"grass_3", -275, 965, false],
	[&"grass_1", 1051, 965, true],
	[&"flowers_bell", -1121, 966, false],
	[&"flowers_bell", -347, 966, true],
	[&"grass_1", -705, 968, true],
	[&"sack", -640, 968, false],
	[&"grass_1", -306, 968, true],
	[&"grass_1", 529, 968, true],
	[&"flowers_bell", 418, 969, true],
	[&"flowers_poppy", 830, 969, false],
	[&"bucket", -620, 972, false],
	[&"flowers_daisy", 226, 972, true],
	[&"flowers_poppy", 1124, 972, true],
	[&"grass_2", -769, 974, false],
	[&"rock_1", -214, 974, false],
	[&"flowers_daisy", -420, 976, true],
	[&"grass_3", 790, 976, true],
	[&"fern_1", 917, 976, true],
	[&"grass_3", 1146, 976, true],
	[&"grass_3", -1298, 977, false],
	[&"fern_1", -1202, 978, true],
	[&"grass_2", 1165, 978, false],
	[&"grass_3", -1062, 979, true],
	[&"flowers_daisy", -995, 979, true],
	[&"grass_2", -960, 980, false],
	[&"rock_1", 111, 980, false],
	[&"flowers_poppy", 1230, 980, true],
	[&"flowers_daisy", -80, 984, true],
	[&"fern_1", -530, 985, true],
	[&"fern_1", 237, 985, true],
	[&"flowers_bell", 1112, 986, false],
	[&"grass_3", 680, 988, false],
	[&"shrooms_red", 897, 990, false],
	[&"grass_1", -1402, 991, false],
	[&"fern_1", -882, 991, false],
	[&"pebbles", -793, 991, false],
	[&"shrooms_glow", 923, 992, false],
	[&"grass_2", -1227, 994, true],
	[&"grass_3", -181, 994, true],
	[&"grass_3", -22, 994, true],
	[&"grass_3", 939, 994, false],
	[&"grass_3", 24, 995, false],
	[&"rock_1", 856, 995, false],
	[&"flowers_daisy", 1395, 995, false],
	[&"grass_2", 592, 996, true],
	[&"grass_3", 1019, 997, false],
	[&"shrooms_brown", -922, 998, false],
	[&"flowers_bell", 830, 998, true],
	[&"shrooms_red", -496, 999, false],
	[&"pebbles", -333, 999, false],
	[&"fern_2", 1151, 999, false],
	[&"grass_1", -245, 1001, false],
	[&"flowers_poppy", 515, 1001, false],
	[&"rock_2", 877, 1001, false],
	[&"shrooms_brown", -1088, 1002, false],
	[&"flowers_bell", -1040, 1003, true],
	[&"flowers_bell", -987, 1003, false],
	[&"grass_3", -542, 1003, true],
	[&"flowers_bell", 641, 1003, true],
	[&"fern_2", 1301, 1003, true],
	[&"barrel", -1290, 1005, false],
	[&"grass_1", -898, 1005, false],
	[&"rock_2", 103, 1006, false],
	[&"rock_1", -88, 1007, false],
	[&"grass_2", 397, 1009, false],
	[&"pebbles", 743, 1009, false],
	[&"woodpile", -1230, 1010, false],
	[&"flowers_daisy", -401, 1011, false],
	[&"fern_2", 497, 1012, true],
	[&"grass_3", 974, 1014, false],
	[&"grass_3", 290, 1015, false],
	[&"flowers_daisy", -487, 1016, true],
	[&"grass_1", -116, 1016, false],
	[&"flowers_bell", 421, 1017, true],
	[&"flowers_bell", 1672, 1019, false],
	[&"hay_bale", -1170, 1020, false],
	[&"rock_1", 1026, 1020, false],
	[&"rock_1", -613, 1022, false],
	[&"grass_1", 1391, 1023, false],
	[&"fern_1", 896, 1024, false],
	[&"rock_3", 860, 1025, false],
	[&"flowers_daisy", 1451, 1025, false],
	[&"shrooms_red", -93, 1026, false],
	[&"fern_1", -59, 1026, false],
	[&"grass_1", 407, 1026, true],
	[&"rock_1", 84, 1027, false],
	[&"shrooms_brown", 1182, 1027, false],
	[&"log_2", 1508, 1027, false],
	[&"shrooms_brown", -19, 1028, false],
	[&"flowers_bell", 1255, 1028, false],
	[&"rock_3", -1366, 1029, false],
	[&"grass_3", -1006, 1029, true],
	[&"flowers_poppy", -668, 1029, false],
	[&"flowers_poppy", 1563, 1029, true],
	[&"shrooms_brown", -642, 1030, false],
	[&"flowers_poppy", 580, 1030, true],
	[&"shrooms_red", 1740, 1030, false],
	[&"grass_1", -691, 1031, true],
	[&"fern_1", -591, 1031, false],
	[&"rock_1", 1074, 1031, false],
	[&"fern_2", -496, 1032, false],
	[&"grass_3", 611, 1032, false],
	[&"flowers_poppy", -153, 1033, true],
	[&"grass_1", 112, 1033, true],
	[&"flowers_poppy", 340, 1033, false],
	[&"flowers_bell", 683, 1033, true],
	[&"flowers_poppy", -1416, 1034, false],
	[&"grass_1", -810, 1034, true],
	[&"bush_2", 224, 1036, false],
	[&"fern_2", 556, 1036, true],
	[&"flowers_bell", -750, 1038, false],
	[&"rock_2", 60, 1038, false],
	[&"grass_3", 985, 1038, false],
	[&"grass_1", -614, 1039, true],
	[&"flowers_bell", -1216, 1040, false],
	[&"fern_1", -1104, 1040, false],
	[&"grass_3", -967, 1040, true],
	[&"flowers_daisy", 400, 1040, false],
	[&"shrooms_glow", 906, 1040, false],
	[&"flowers_bell", 1850, 1040, true],
	[&"fern_1", -265, 1041, false],
	[&"shrooms_red", -295, 1043, false],
	[&"fern_2", -1134, 1044, true],
	[&"shrooms_brown", -342, 1044, false],
	[&"rock_1", -415, 1046, false],
	[&"rock_2", -190, 1046, false],
	[&"shrooms_brown", 1522, 1046, false],
	[&"grass_1", -1328, 1047, false],
	[&"fern_1", 756, 1047, false],
	[&"flowers_bell", 499, 1049, true],
	[&"rock_1", 258, 1050, false],
	[&"grass_2", 388, 1052, true],
	[&"pebbles", -241, 1053, false],
	[&"grass_3", 419, 1053, false],
	[&"flowers_bell", 1404, 1054, false],
	[&"grass_3", 1632, 1055, false],
	[&"flowers_bell", 461, 1056, true],
	[&"flowers_bell", -1128, 1057, true],
	[&"grass_1", -856, 1057, true],
	[&"grass_3", 734, 1057, true],
	[&"grass_1", 1056, 1057, false],
	[&"shrooms_red", 1164, 1057, false],
	[&"shrooms_brown", 1792, 1057, false],
	[&"grass_3", 11, 1058, true],
	[&"flowers_bell", 244, 1058, false],
	[&"grass_1", 214, 1059, false],
	[&"fern_2", 1133, 1059, false],
	[&"shrooms_red", 1328, 1060, false],
	[&"flowers_bell", 1454, 1060, false],
	[&"grass_3", 127, 1061, false],
	[&"flowers_bell", -1390, 1062, true],
	[&"grass_1", -1271, 1062, true],
	[&"rock_2", 1204, 1062, false],
	[&"fern_2", 1269, 1062, true],
	[&"flowers_poppy", 1894, 1062, true],
	[&"grass_1", -994, 1063, true],
	[&"flowers_poppy", -470, 1063, true],
	[&"rock_3", 834, 1065, false],
	[&"flowers_poppy", -150, 1066, false],
	[&"grass_3", 1564, 1066, false],
	[&"pebbles", -1211, 1067, false],
	[&"grass_1", 1004, 1067, true],
	[&"grass_3", -205, 1068, false],
	[&"rock_3", -83, 1068, false],
	[&"rock_3", 646, 1068, false],
	[&"pebbles", 1725, 1069, false],
	[&"grass_3", -653, 1070, false],
]
# END LAYOUT

var _textures: Dictionary = {}
var _materials: Dictionary = {}


func _ready() -> void:
	# Siblings (houses, trees, lots...) join their groups in their own _ready.
	_build.call_deferred()


func _build() -> void:
	var blockers := get_blockers()
	for entry in LAYOUT:
		var kind: StringName = entry[0]
		var pos := Vector2(entry[1], entry[2])
		if _blocked(pos, blockers):
			continue
		# The layout predates the terrain mask: keep props off roads and soil.
		if not Terrain.is_open_grass(pos):
			continue
		_add_prop(kind, pos, entry[3])


## Count of props actually placed.
func get_prop_count() -> int:
	return get_child_count()


func _add_prop(kind: StringName, pos: Vector2, flip: bool) -> void:
	var tex := _texture(kind)
	if tex == null:
		return
	var s := Sprite2D.new()
	s.name = "%s_%d_%d" % [kind, int(pos.x), int(pos.y)]
	s.texture = tex
	s.centered = true
	s.scale = Vector2(0.5, 0.5)
	s.position = pos
	s.flip_h = flip
	s.set_meta(&"kind", kind)
	if SWAY.has(kind):
		s.material = _sway_material(SWAY[kind])
	if kind in GLOWING:
		var g := Sprite2D.new()
		g.set_script(NIGHT_GLOW)
		g.texture = _texture(StringName(String(kind) + "_glow"))
		g.centered = true
		g.flip_h = flip
		g.set("strength", 0.55)
		s.add_child(g)
	if SOLID.has(kind):
		var body := StaticBody2D.new()
		body.collision_layer = 8
		body.collision_mask = 0
		var shape := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = SOLID[kind]
		shape.shape = rect
		shape.position = Vector2(0, -rect.size.y * 0.5 + 2)
		body.add_child(shape)
		body.position = pos
		body.name = String(s.name) + "_body"
		add_child(body)
	add_child(s)


func _texture(kind: StringName) -> Texture2D:
	if not _textures.has(kind):
		var path := PROP_DIR + String(kind) + ".png"
		_textures[kind] = load(path) if ResourceLoader.exists(path) else null
	return _textures[kind]


func _sway_material(mult: float) -> ShaderMaterial:
	if not _materials.has(mult):
		var m := ShaderMaterial.new()
		m.shader = SWAY_SHADER
		m.set_shader_parameter(&"strength", GameConfig.PROP_SWAY_STRENGTH * 2.0 * mult)
		_materials[mult] = m
	return _materials[mult]


## Areas props must keep clear of, from the live scene (world px).
func get_blockers() -> Array[Rect2]:
	var list: Array[Rect2] = []
	var tree := get_tree()
	for n in tree.get_nodes_in_group("red_plot") + tree.get_nodes_in_group("blue_plot"):
		list.append(_rect(n, 99 + 12, 95 + 12, 99 + 12, 16))
	for n in tree.get_nodes_in_group("red_house") + tree.get_nodes_in_group("blue_house"):
		list.append(_rect(n, 105, 240, 105, 44))
	for n in tree.get_nodes_in_group("tree"):
		list.append(_rect(n, 40, 60, 40, 40))
	for n in tree.get_nodes_in_group("build_site"):
		list.append(_rect(n, 100, 130, 100, 54))
	for n in tree.get_nodes_in_group("interactable"):
		# Doors, the shop, the town sign, field signs...
		if n is Node2D and n.get_script() and String(n.get_script().resource_path).contains("/door/"):
			list.append(_rect(n, 64, 96, 64, 46))
	for n in tree.get_nodes_in_group("town_hall_board"):
		list.append(_rect(n, 46, 76, 46, 26))
	for n in tree.get_nodes_in_group("blue_camp"):
		for hut in n.get_children():
			if hut is Node2D and hut.name.begins_with("Hut"):
				list.append(_rect(hut, 86, 126, 86, 50))
			elif hut is Node2D and hut.name.begins_with("Lv"):
				# v0.7 blue village decor (banner, campfire, tower, fence, totem).
				list.append(_rect(hut, 66, 130, 66, 30))
	return list


static func _rect(n: Node2D, left: float, up: float, right: float, down: float) -> Rect2:
	var p := n.global_position
	return Rect2(p.x - left, p.y - up, left + right, up + down)


static func _blocked(pos: Vector2, blockers: Array[Rect2]) -> bool:
	for r in blockers:
		if r.has_point(pos):
			return true
	return false
