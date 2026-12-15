class_name FolkCatalog
extends RefCounted
## v0.12 FOLK: the six named folk of the red village. Pure data: who they are, where they
## stand, what they like, what each heart pays, what they ask for and everything they say.
## The rules are in scenes/folk/folk_director.gd, the numbers in GameConfig ("FOLK").
##
## One dictionary per person:
##   id, name, role, sheet (CharacterLook sheet), color (UI accent)
##   home, morning, afternoon     world spots of the daily routine (home = bench + nights)
##   loved / liked / disliked     item ids (&"flowers" = a bunch of flowers; an id ending in
##                                "*" matches by prefix). Anything else is "neutral".
##   gift_special                 item id -> a line of its own (said instead of the usual one)
##   hearts                       5 entries, what heart 1..5 pays:
##       text   what the journal says
##       mods   run-long stat mods ({stat: [add, mult]}, Arcade.set_state_mods format)
##       items  {item id: n} once     coins / flowers  once
##       daily  {"items": {...}, "coins": n, "flowers": n, "finds": n} every dawn
##       ally   Sarge beside you at night      heal   Doc's house call at dusk
##   requests                     3 entries, asked one after the other:
##       text, thanks, hearts (needed before it is asked), coins (reward) and either
##       count = [progress_made kind, n] or deliver = {"flowers"/"wood"/item id: n}
##   lines                        intro, low / mid / high (by hearts), season, weather, night
##                                (won / lost), festival, gift (by reaction), gift_again
## Every string is an English key for tr().

const FOLK: Array[Dictionary] = [
	{
		"id": &"granny", "name": "Granny Inkcap", "role": "Knits. Judges. Remembers everything.",
		"sheet": &"folk_granny", "color": Color(0.82, 0.5, 0.78),
		"home": Vector2(40, 735), "morning": Vector2(-62, 702), "afternoon": Vector2(520, 762),
		"loved": [&"honey", &"meal_tea", &"snail_silk", &"gift_ribbon"],
		"liked": [&"flowers", &"herb", &"meal_pie", &"fiber", &"gift_blue_jam"],
		"disliked": [&"bomb", &"bug_shell", &"gift_scarf"],
		"gift_special": {&"gift_scarf": "I made that. For YOU. We will say no more about it."},
		"hearts": [
			{"text": "A scarf. It is nine feet long.", "items": {"gift_scarf": 1}},
			{"text": "You eat at Granny's now: +10 max health.", "mods": {&"max_hp": [10.0, 1.0]}},
			{"text": "A new scarf in the post every morning. She can't stop.", "daily": {"items": {"gift_scarf": 1}}},
			{"text": "Second helpings: +15 max health.", "mods": {&"max_hp": [15.0, 1.0]}},
			{"text": "Her mother's charm. \"Don't lose it. I'll know.\"", "items": {"gear_crystal_charm": 1}, "fallback_coins": 150},
		],
		"requests": [
			{"text": "Bring me six flowers. For the window. The window has been looking at me.",
				"thanks": "There. Now the window can mind its own business.",
				"hearts": 0, "deliver": {"flowers": 6}, "coins": 20},
			{"text": "Four bundles of fiber, dear. I'm out of wool and the scarves must flow.",
				"thanks": "Good fiber. Somebody is getting a scarf. It's you.",
				"hearts": 1, "deliver": {"fiber": 4}, "coins": 35},
			{"text": "Three jars of honey. For my tea. And for my knees. Don't ask.",
				"thanks": "Lovely. My knees thank you. They never thank anyone.",
				"hearts": 3, "deliver": {"honey": 3}, "coins": 50},
		],
		"lines": {
			"intro": "Granny Inkcap. I've buried three mayors. Figure of speech. Mostly.",
			"low": [
				"You're the new Mayor? You're shorter than the statue.",
				"I knit. I judge. Sometimes both at once.",
				"Don't slouch, dear. The blue one slouches.",
			],
			"mid": [
				"Sit. You look like a mushroom who skips breakfast.",
				"I knitted you a thing. I don't know what it is yet.",
				"In my day a feud was over by noon. Then we had cake.",
			],
			"high": [
				"You're the first Mayor I haven't outlived on purpose.",
				"If anyone asks, you were with me all night. Knitting.",
				"I told the others you're my favourite. They cried. Good.",
			],
			"season": {
				&"spring": "Spring. Everything grows. Even my patience. Slightly.",
				&"summer": "Too hot to knit. I knit anyway. Out of spite.",
				&"autumn": "Autumn. Scarf season. You're welcome in advance.",
				&"winter": "My knees said snow three days ago. My knees are never wrong.",
			},
			"weather": {
				&"rain": "Rain is just the sky doing your chores.",
				&"storm": "Stand under the tall tree, dear. No. I'm joking. Don't.",
				&"heat": "I've seen hotter. I've seen colder. I've seen a lot.",
				&"snow": "Put a hat on your hat.",
				&"fog": "Can't see a thing. Finally, some privacy.",
			},
			"night": {
				"won": "I watched last night from my window. You fight like your grandfather. He also yelled a lot.",
				"lost": "Rough night, dear. Eat something. Then go and hit him back.",
			},
			"festival": "A festival. I'm judging. Last time I judged, there was a thirty-year feud. No pressure.",
			"gift": {
				&"loved": "Oh! Now THIS I won't regift.",
				&"liked": "Thoughtful. I'll allow it.",
				&"neutral": "It's a thing. I own it now. Thank you.",
				&"disliked": "Dear. No. I'll knit it a little bag and never open it.",
			},
			"gift_again": "One gift a day, dear. I have a reputation.",
		},
	},
	{
		"id": &"sarge", "name": "Sarge Stinkhorn", "role": "Forty years in the guard. Retired. Allegedly.",
		"sheet": &"folk_sarge", "color": Color(0.6, 0.76, 0.4),
		"home": Vector2(700, 792), "morning": Vector2(800, 882), "afternoon": Vector2(384, 622),
		"loved": [&"meal_stew", &"ore", &"bandage", &"gear_wood_shield", &"gift_ribbon"],
		"liked": [&"stone", &"bug_shell", &"meal_pie", &"bomb", &"fish"],
		"disliked": [&"honey", &"meal_tea", &"snail_silk"],
		"gift_special": {&"flowers": "Flowers. What do I DO with them? Do they need water? HOW MUCH water?"},
		"hearts": [
			{"text": "His old field kit: two bandages.", "items": {"bandage": 2}},
			{"text": "Sarge's morning drills: +6% damage.", "mods": {&"damage": [0.0, 1.06]}},
			{"text": "Sarge fights beside you every night.", "ally": true},
			{"text": "\"Aim for the face. All of it.\" +5% crit chance.", "mods": {&"crit_chance": [0.05, 1.0]}},
			{"text": "He digs out his pistol and refuses to go down.", "ally": true},
		],
		"requests": [
			{"text": "Knock out five raiders, Mayor. Show me the first one wasn't luck.",
				"thanks": "FIVE! I counted! I counted twice! Outstanding!",
				"hearts": 0, "count": [&"raider_ko", 5], "coins": 25},
			{"text": "Fifteen wood. There's a hole in the east fence. The hole has a name. It's Kevin.",
				"thanks": "Kevin is no more. A moment of silence. ...Done.",
				"hearts": 1, "deliver": {"wood": 15}, "coins": 35},
			{"text": "Five of those meadow beasts, knocked flat. One of them looked at me funny.",
				"thanks": "The meadow is SECURE. Tell the one that looked at me I said hello.",
				"hearts": 3, "count": [&"creature", 5], "coins": 50},
		],
		"lines": {
			"intro": "SARGE STINKHORN! Forty years in the guard! Never lost a gate! Lost a lot of hats.",
			"low": [
				"Mayor, SIR! The perimeter is... mostly there!",
				"I count the blue ones at night. To sleep. And for REVENGE.",
				"You call that a stance? My grandmother has a better stance. She's very good.",
			],
			"mid": [
				"Three rules, Mayor. Dodge. Hit. I forget the third. Probably dodge.",
				"I polished my helmet for you. Don't tell the helmet.",
				"The enemy's weak spot is his face. All of it.",
			],
			"high": [
				"If you go down, I go down. Then Doc yells at both of us.",
				"Best Mayor I ever served. Don't make me say it AGAIN.",
				"I'd follow you into the blue camp. I'd complain. But I'd follow.",
			],
			"season": {
				&"spring": "Spring! Mud season! The ENEMY slips too. Remember that.",
				&"summer": "A helmet in summer is an oven you wear. WORTH IT.",
				&"autumn": "Leaves on the ground. Free camouflage, Mayor.",
				&"winter": "Cold makes soldiers. It also makes soup. Both good.",
			},
			"weather": {
				&"rain": "Rain! Nature's drill sergeant!",
				&"storm": "Lightning hits the tallest thing. Stand next to someone tall.",
				&"heat": "Drink water! That's an ORDER! I mean it kindly.",
				&"snow": "Snowball doctrine: aim for the cap.",
				&"fog": "Fog. We can't see them. They can't see us. Whoever trips first loses.",
			},
			"night": {
				"won": "Textbook defence last night! I'd know. I wrote the textbook. It's one page.",
				"lost": "We got licked last night. GOOD. Now we're angry.",
			},
			"festival": "Festival duty! I guard the pie. Somebody has to. Nobody asked.",
			"gift": {
				&"loved": "For ME? ...Something in my eye. A LARGE something.",
				&"liked": "Solid kit. Approved.",
				&"neutral": "Received. Logged. Stored.",
				&"disliked": "Is this an ambush? It feels like an ambush.",
			},
			"gift_again": "One gift a day! Any more is BRIBERY. Come back tomorrow.",
		},
	},
	{
		"id": &"chanty", "name": "Chanty", "role": "Grows things. Slowly. On purpose.",
		"sheet": &"folk_chanty", "color": Color(1.0, 0.78, 0.3),
		"home": Vector2(-315, 906), "morning": Vector2(-190, 884), "afternoon": Vector2(-100, 1290),
		"loved": [&"flowers", &"fertilizer", &"berry", &"meal_tea", &"gift_ribbon"],
		"liked": [&"herb", &"honey", &"fiber", &"meal_pie", &"gift_blue_jam"],
		"disliked": [&"bomb", &"ore", &"stone"],
		"gift_special": {&"stone": "A poem: It is a rock. / You carried it here. / Why."},
		"hearts": [
			{"text": "A bunch from the east plot. Not Steve.", "flowers": 6},
			{"text": "He hums at your fields: plants grow 8% faster.", "mods": {&"growth": [0.0, 1.08]}},
			{"text": "Three flowers on your doorstep every morning.", "daily": {"flowers": 3}},
			{"text": "He compliments your seedlings: +4% golden flowers.", "mods": {&"golden_chance": [0.04, 1.0]}},
			{"text": "He wrote your fields a poem. They liked it: 10% faster still.", "mods": {&"growth": [0.0, 1.1]}},
		],
		"requests": [
			{"text": "Water twelve thirsty plants for me. I would, but I'm in the middle of a nap.",
				"thanks": "Twelve happy plants. I felt it in my sleep.",
				"hearts": 0, "count": [&"water", 12], "coins": 20},
			{"text": "Harvest twenty flowers. I'll supervise. From here. With my eyes shut.",
				"thanks": "Twenty. A good round number. Round like the sun. Like a nap.",
				"hearts": 1, "count": [&"harvest", 20], "coins": 35},
			{"text": "Plant sixteen seeds. I'll write each one a welcome poem.",
				"thanks": "Sixteen poems. All of them say 'hello, grow'. It's a series.",
				"hearts": 3, "count": [&"plant", 16], "coins": 50},
		],
		"lines": {
			"intro": "I'm Chanty. I grow things. Slowly. On purpose.",
			"low": [
				"A poem: The sun is up. / So am I. / One of us regrets it.",
				"I talk to my flowers. They don't interrupt.",
				"Work is a kind of nap you do standing up.",
			],
			"mid": [
				"A poem for you: Mayor in the field, / running, always running. / Sit down. It's a field.",
				"The secret to big blooms? Water. And compliments.",
				"I named every flower in the east plot. Three of them are Steve.",
			],
			"high": [
				"A poem: Friend with muddy boots. / You plant. I hum. / That's the whole poem.",
				"I saved you the spot under the tree. The shade there is perfect.",
				"If the blue one stomps your daisies, I'll write him a very harsh poem.",
			],
			"season": {
				&"spring": "Spring poem: Everything wakes. / I, too, / consider it.",
				&"summer": "The flowers love this heat. I love watching them love it. From the shade.",
				&"autumn": "Autumn. The trees quit their jobs, all at once. Respect.",
				&"winter": "Winter poem: Nothing grows. / Finally, / a schedule I can keep.",
			},
			"weather": {
				&"rain": "The rain waters for us. I've said it for years: wait, and it rains.",
				&"storm": "Thunder. The sky's stomach. Somebody feed it.",
				&"heat": "The plants droop. I droop with them. Solidarity.",
				&"snow": "Snow tucks the fields in. Shh.",
				&"fog": "Fog poem: Where is my field? / There. / No. There.",
			},
			"night": {
				"won": "Nobody touched the flowers last night. I checked every one. Steve says thanks.",
				"lost": "They stomped about last night. Flowers forgive. I'm working on it.",
			},
			"festival": "Standing around, eating, no work. They finally made my holiday.",
			"gift": {
				&"loved": "Oh. Oh, this goes in a poem. A LONG one.",
				&"liked": "Nice. I'll put it by the window.",
				&"neutral": "A thing. For me. Thank you, thing-bringer.",
				&"disliked": "A poem: You tried. / That counts. / Barely.",
			},
			"gift_again": "One gift a day. Any more and I'd have to carry things.",
		},
	},
	{
		"id": &"button", "name": "Button", "role": "Seven. Or nine. Owns forty bugs.",
		"sheet": &"folk_button", "color": Color(0.96, 0.9, 0.8),
		"home": Vector2(-840, 745), "morning": Vector2(-958, 748), "afternoon": Vector2(60, 1100),
		"loved": [&"bug_shell", &"crystal", &"ladybug_egg", &"relic_*", &"gift_ribbon"],
		"liked": [&"stone", &"berry", &"meal_pie", &"fish", &"honey", &"gift_blue_jam"],
		"disliked": [&"meal_tea", &"herb", &"bandage", &"gift_scarf"],
		"gift_special": {&"gift_scarf": "It's itchy. Granny's scarves are ALL itchy. Don't tell her. She knows."},
		"hearts": [
			{"text": "His second-best rocks.", "items": {"stone": 3, "bug_shell": 1}},
			{"text": "He leaves you something he found, every morning.", "daily": {"finds": 1}},
			{"text": "You keep racing Button. You got faster: +5% speed.", "mods": {&"move_speed": [0.0, 1.05]}},
			{"text": "A crystal. He won't say where it's from. He's seven.", "items": {"crystal": 1}},
			{"text": "He taught you to spot shiny things: pickups fly to you from further off. Two finds a day.",
				"mods": {&"magnet_radius": [0.0, 1.5]}, "daily": {"finds": 1}},
		],
		"requests": [
			{"text": "Pick four things from the bushes! I'd go, but I'm not allowed past the lamp post.",
				"thanks": "FOUR! You're allowed past the lamp post AND you came back!",
				"hearts": 0, "count": [&"forage", 4], "coins": 20},
			{"text": "Five stones! For my fort. It's a pile right now but it's GOING to be a fort.",
				"thanks": "The fort has a wall now! One wall. It's a start AND a finish.",
				"hearts": 1, "deliver": {"stone": 5}, "coins": 35},
			{"text": "Three bug shells! I'm building a bug. From parts.",
				"thanks": "He's alive! No he isn't. But he LOOKS great.",
				"hearts": 3, "deliver": {"bug_shell": 3}, "coins": 50},
		],
		"lines": {
			"intro": "I'm Button! I'm seven. Or nine. I have forty bugs.",
			"low": [
				"Why is the neighbor blue? Is he cold? Did anybody ASK him?",
				"I found a rock that looks like you. I threw it. Sorry.",
				"Granny says I can't keep a raider. Not even a small one.",
			],
			"mid": [
				"Want to see my best bug? He's dead but he's still the best.",
				"When I grow up I'm going to be Mayor. Or a beetle.",
				"I told my bugs about you. They were not impressed. They're bugs.",
			],
			"high": [
				"You're my best friend who isn't a bug.",
				"I made you a medal. It's a rock. It says GOOD on it. In mud.",
				"If you lose tonight you can hide in my fort. The password is 'beetle'.",
			],
			"season": {
				&"spring": "Spring has the MOST worms. That's science.",
				&"summer": "It's so hot my rock collection is warm. ALL of it!",
				&"autumn": "I jumped in a leaf pile. There was a hedgehog. We're both sorry.",
				&"winter": "Can you eat snow? I did. Can you eat THAT much?",
			},
			"weather": {
				&"rain": "Puddles! I counted eleven. I've been in nine.",
				&"storm": "Sarge says thunder is the sky yelling. Sarge would know.",
				&"heat": "I licked a rock to cool down. It didn't work. I liked it though.",
				&"snow": "I made a snow-mayor. It looks more like you than you do.",
				&"fog": "I can't see my hand! Oh. There it is. It was in my pocket.",
			},
			"night": {
				"won": "I watched the fight from under my bed! You were SO loud!",
				"lost": "Did you lose last night? It's okay. I lose at everything and I'm great.",
			},
			"festival": "FESTIVAL! I've had four pies. Don't tell Doc. He counts.",
			"gift": {
				&"loved": "WHOA. Is this for keeps?! I'm naming it after you!",
				&"liked": "Cool! It goes in the box with the other cool things.",
				&"neutral": "Thanks! What does it do? Nothing? Okay!",
				&"disliked": "Ew. I mean... thank you. Ew.",
			},
			"gift_again": "Granny says one present a day or I'll get spoiled. Like milk.",
		},
	},
	{
		"id": &"truffle", "name": "Madame Truffle", "role": "Buys. Sells. Knows things. The knowing is extra.",
		"sheet": &"folk_truffle", "color": Color(0.78, 0.56, 0.92),
		"home": Vector2(190, 906), "morning": Vector2(150, 886), "afternoon": Vector2(804, 884),
		"loved": [&"crystal", &"snail_silk", &"meal_feast", &"relic_*", &"gift_ribbon"],
		"liked": [&"honey", &"beetle_milk", &"ore", &"gift_blue_jam"],
		"disliked": [&"stone", &"fiber", &"bug_shell", &"fish"],
		"gift_special": {&"gift_blue_jam": "Blue jam? From THEIR side? Darling. How much of this can you get?"},
		"hearts": [
			{"text": "A loan. No interest. \"Tell no one, it would ruin me.\"", "coins": 30},
			{"text": "She has a word with the quest board: +15% quest rewards.", "mods": {&"quest_reward": [0.0, 1.15]}},
			{"text": "\"Your share, darling.\" 12 coins every morning. Of what? Don't ask.", "daily": {"coins": 12}},
			{"text": "She knows what's in every crate: +30% coins from crates and the loot goblin.",
				"mods": {&"crate_coins": [0.0, 1.3], &"goblin_coins": [0.0, 1.3]}},
			{"text": "Friend prices. 25 more coins every morning.", "daily": {"coins": 25}},
		],
		"requests": [
			{"text": "Sell sixty coins' worth of flowers, darling. I want to see if you can count.",
				"thanks": "Sixty. You CAN count. I'm moving you up my list.",
				"hearts": 0, "count": [&"sell", 60], "coins": 25},
			{"text": "One crystal, darling. A lady has needs. Sparkly ones.",
				"thanks": "Exquisite. I'll tell everyone I found it myself.",
				"hearts": 1, "deliver": {"crystal": 1}, "coins": 40},
			{"text": "Finish two jobs from the town board. My name is on that board. In very small letters.",
				"thanks": "Two jobs done. My cut is modest. You'll never see it. That's how modest.",
				"hearts": 3, "count": [&"quest", 2], "coins": 60},
		],
		"lines": {
			"intro": "Madame Truffle. I buy, I sell, I know things. The knowing is extra.",
			"low": [
				"Darling. That hat. Brave.",
				"Everything has a price. Yours is on a little tag behind your ear.",
				"I don't gossip. I trade in facts nobody was meant to have.",
			],
			"mid": [
				"Between us: the shopkeeper marks up the seeds. So do I. But I told you.",
				"You're becoming a sound investment, darling.",
				"I heard a rumour about you. It was flattering. I was disappointed.",
			],
			"high": [
				"For you, darling, friend prices. Do not ask what the others pay.",
				"I've put you in my will. Nothing valuable. A spoon. But a GOOD spoon.",
				"Money can't buy friends. I checked. Twice. You were free. Suspicious.",
			],
			"season": {
				&"spring": "Spring. Seed prices up, hopes up. I sell both.",
				&"summer": "Summer. Everyone wants shade. I am looking into owning it.",
				&"autumn": "Autumn. Everybody sells at once. Amateurs.",
				&"winter": "Winter. Nothing to sell but firewood and gossip. Business is excellent.",
			},
			"weather": {
				&"rain": "Rain. Umbrellas just tripled. I don't make the rules. I do, actually.",
				&"storm": "If lightning strikes me, my prices go to Granny. She'd raise them.",
				&"heat": "In this heat even my patience is melting, darling. It was never large.",
				&"snow": "Snow is free. I've tried everything.",
				&"fog": "Lovely fog. Half my deals look better in it.",
			},
			"night": {
				"won": "They say you won last night. 'They' is me. I've been telling everyone.",
				"lost": "A bad night. Buy low, darling. You are currently low.",
			},
			"festival": "A festival! Free pie, darling. I had to sit down.",
			"gift": {
				&"loved": "Darling! This is worth... no. No, I'm keeping it. I'm as shocked as you are.",
				&"liked": "Tasteful. I'll say I bought it somewhere expensive.",
				&"neutral": "How... sincere.",
				&"disliked": "I shall treasure it. From a distance. In a drawer. In another house.",
			},
			"gift_again": "One gift a day, darling. Scarcity keeps the value up.",
		},
	},
	{
		"id": &"doc", "name": "Doc Enoki", "role": "Patches up whatever the night leaves.",
		"sheet": &"folk_doc", "color": Color(0.58, 0.86, 0.78),
		"home": Vector2(-600, 760), "morning": Vector2(-560, 792), "afternoon": Vector2(240, 762),
		"loved": [&"herb", &"bandage", &"meal_tea", &"honey", &"gift_ribbon"],
		"liked": [&"berry", &"meal_stew", &"flowers", &"beetle_milk", &"fiber", &"gift_scarf"],
		"disliked": [&"bomb", &"bug_shell", &"gift_blue_jam"],
		"gift_special": {&"gift_blue_jam": "Sugar. In a jar. From the enemy. As your doctor: no. As a person: leave it there.",
			&"gift_scarf": "One of Granny's. Good. I use them as bandages. Don't tell her."},
		"hearts": [
			{"text": "Two bandages. \"You'll need them. I've seen you fight.\"", "items": {"bandage": 2}},
			{"text": "Doc's stretches: your dodge is ready 8% sooner.", "mods": {&"dodge_cooldown": [0.0, 0.92]}},
			{"text": "A house call at dusk: he patches you up before every night.", "heal": true},
			{"text": "A fresh bandage in the post every morning.", "daily": {"items": {"bandage": 1}}},
			{"text": "The full check-up at dusk. Twice the patching.", "heal": true},
		],
		"requests": [
			{"text": "Catch three fish. Brain food. Half this village needs it.",
				"thanks": "Three fish. I'll hand them out. Sarge gets two.",
				"hearts": 0, "count": [&"fish", 3], "coins": 25},
			{"text": "Four herbs. I'm out. Somebody keeps getting hit.",
				"thanks": "Good. That's a week of you, covered.",
				"hearts": 1, "deliver": {"herb": 4}, "coins": 35},
			{"text": "Dodge fifteen times. I'd like to see less of you. Medically.",
				"thanks": "Fifteen. My waiting room is empty. I don't know what to do with my hands.",
				"hearts": 3, "count": [&"dodge", 15], "coins": 50},
		],
		"lines": {
			"intro": "Doc Enoki. I patch up whatever the night leaves. Lately that's you.",
			"low": [
				"You again. Still alive. I'm as surprised as anyone.",
				"Medical advice: stop getting hit. That'll be two coins.",
				"I've read your chart. It's mostly the word 'ow'.",
			],
			"mid": [
				"Roll more. Bleed less. I have a hobby I'd like to get back to.",
				"You heal fast. Don't make it a personality.",
				"I've sewn Sarge up six times. He thanked me five. I keep count.",
			],
			"high": [
				"I worry about you. Professionally. It's the only way I know how.",
				"If you die I'll be very annoyed. Take that as affection.",
				"I keep a bed free for you. Please keep it free.",
			],
			"season": {
				&"spring": "Spring. Pollen. Everyone thinks they're dying. Nobody is. Mostly.",
				&"summer": "Drink water. No, more. No. MORE.",
				&"autumn": "Autumn. Everyone slips on wet leaves. I've reserved a bench for them.",
				&"winter": "Winter. Colds. Take two soups and don't call me in the morning.",
			},
			"weather": {
				&"rain": "Wet feet, cold cap. I'll see you in three days.",
				&"storm": "Lightning burns are the worst paperwork.",
				&"heat": "Heatstroke looks a lot like laziness. Ask Chanty which one he has.",
				&"snow": "Frostbite is not a snack. I've had to say that. To Button.",
				&"fog": "In fog, people walk into trees. The trees never apologise.",
			},
			"night": {
				"won": "No stretcher last night. I didn't know what to do with myself.",
				"lost": "I heard. Sit. Breathe. Everything you still have is good news.",
			},
			"festival": "A festival. By sunset I'll have treated nine stomach aches. Eight are Button.",
			"gift": {
				&"loved": "This is... genuinely useful. I'm not used to that from patients.",
				&"liked": "Good. Thank you. I'll prescribe it to myself.",
				&"neutral": "I'll put it with the others. There are no others. It starts a pile.",
				&"disliked": "As your doctor: why.",
			},
			"gift_again": "One a day. That's the dose.",
		},
	},
]

## What Button "finds" for you (by day, in turn).
const BUTTON_FINDS: Array[StringName] = [&"stone", &"fiber", &"berry", &"bug_shell", &"stone", &"herb"]
## Never offered as a gift (story items).
const NOT_GIFTS: Array[StringName] = [&"gift_invitation"]
## Where they stand on a festival day (offsets from GameConfig.FOLK_FESTIVAL_POS), in FOLK order.
const FESTIVAL_SPOTS: Array[Vector2] = [Vector2(78, -6), Vector2(118, 50), Vector2(-126, 26), Vector2(-56, 96),
	Vector2(-30, -34), Vector2(64, 100)]

static var _by_id: Dictionary = {}


static func ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for f in FOLK:
		out.append(f.id)
	return out


static func get_folk(id: StringName) -> Dictionary:
	if _by_id.is_empty():
		for f in FOLK:
			_by_id[f.id] = f
	return _by_id.get(id, {})


static func index_of(id: StringName) -> int:
	return ids().find(id)


static func _in_list(list: Array, item: StringName) -> bool:
	for entry: StringName in list:
		var s := String(entry)
		if entry == item or (s.ends_with("*") and String(item).begins_with(s.trim_suffix("*"))):
			return true
	return false


## How `id` takes `item`: &"loved", &"liked", &"neutral" or &"disliked". An item nobody
## heard of (another stream's, or a newer one) is "neutral".
static func reaction(id: StringName, item: StringName) -> StringName:
	var f := get_folk(id)
	if f.is_empty():
		return &"neutral"
	if _in_list(f.loved, item):
		return &"loved"
	if _in_list(f.liked, item):
		return &"liked"
	if _in_list(f.disliked, item):
		return &"disliked"
	return &"neutral"


## Display name of something you can give or are asked for (translated).
static func item_name(item: StringName) -> String:
	match item:
		&"flowers":
			return TranslationServer.translate("Flowers")
		&"wood":
			return TranslationServer.translate("Wood")
		&"coins":
			return TranslationServer.translate("Coins")
	# (Not ItemCatalog.get_name(): called on the class that is Object.get_name().)
	if ItemCatalog.has_item(item):
		return TranslationServer.translate(String(ItemCatalog.get_item(item).get("name", item)))
	return String(item).replace("_", " ").capitalize()


## The line someone says when given `item` (a special line, or the one for the reaction).
static func gift_line(id: StringName, item: StringName, how: StringName) -> String:
	var f := get_folk(id)
	var special: Dictionary = f.get("gift_special", {})
	if special.has(item):
		return special[item]
	return f.lines.gift.get(how, "")
