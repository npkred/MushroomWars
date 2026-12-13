class_name VillageLines
extends RefCounted
## v0.7 (V1): what villagers say. Names, chats (setup + punchline), one-liners
## and cheers. Pure data; the villages pick lines with their own RNG.

const RED_NAMES: Array[String] = ["Shroomie", "Capsworth", "Gilly", "Sporeen", "Mossimo", "Fungella",
	"Stemuel", "Porcini", "Puffy", "Morella", "Champi", "Truffina", "Agaric", "Lil' Cap", "Myco",
	"Brownie", "Cremini", "Hyphae", "Velvet", "Nameko", "Spotty", "Bolete"]
const BLUE_NAMES: Array[String] = ["Bluebert", "Indigus", "Ceruleo", "Cobalto", "Azura", "Navyn",
	"Teal-y", "Sapphro"]

## Two villagers talking: [first line, answer].
const CHATS: Array = [
	["Why is everyone at our parties?", "Because we're fun-guys!"],
	["Did you pay your taxes?", "I paid in spores. They said no."],
	["Is the Mayor's house getting bigger?", "Or are we getting smaller?"],
	["The blue guy waters his flowers with tears.", "Sad tears or evil tears?"],
	["What's your five-year plan?", "Not getting stepped on."],
	["Nice hat!", "Thanks, it's load-bearing."],
	["I tried to grow a beard.", "It came out as mold."],
	["Why's the neighbor so blue?", "Nobody invites him to anything."],
	["I'm a little stumped.", "That's the woodcutter's job."],
	["Do you smell that?", "That's just Gary composting."],
	["Rain tomorrow?", "Finally, a spa day!"],
	["Why do we pay taxes again?", "So the Mayor can buy more hats."],
	["My cousin got picked yesterday.", "Into a soup?! Rest in peas."],
	["Should we tell the Mayor about the minions?", "He has a sword. He knows."],
	["How's the farm life?", "Flowers up, morale up, back... down."],
	["Is it true the Town Hall has a crown now?", "Only on special days. Like every day."],
	["I'm thinking of moving to the blue village.", "Bring a sweater. It's cold over there."],
	["Have you seen my spores?", "They went with the wind."],
	["What do you call a sad mushroom?", "A morel-dilemma."],
	["Who left a giant flower here?", "The Mayor. He calls it 'decor'."],
	["Do you ever think about photosynthesis?", "We don't do that. Stop bragging."],
	["What's the plan for tonight?", "Hide under the bed. Classic."],
	["Can mushrooms swim?", "Only in gravy."],
	["I joined the militia!", "Is the uniform a bigger hat?"],
	["New neighbors moved in!", "Do they bring snacks? Snacks are rent."],
]
## Solo one-liners (by day).
const DAY_LINES: Array[String] = [
	"What a day to be a fungus!", "I love this village!", "Taxes are just love with paperwork.",
	"Mmm... dirt.", "Spore-tacular!", "Ten out of ten. Would sprout again.", "Don't step on me!",
	"Hi Mayor!", "Nice weather for growing.", "Who's a good little cap? I am.", "I smell flowers!",
	"Did anyone see my left shoe?", "Blue was here. Wait, no, that's mold.", "Village life is the best life.",
]
## When the player walks by.
const GREET_LINES: Array[String] = ["Hi Mayor!", "Mayor! Nice cap!", "Hey boss!", "Looking sharp, Mayor!",
	"Lovely village, Mayor!", "*waves*", "Mayor! Mayor!"]
const CHEER_LINES: Array[String] = ["Hooray!", "Long live the Mayor!", "Woo-hoo!", "Best village ever!",
	"Shroom shroom!", "YEAH!", "Party at the Town Hall!", "Mayor! Mayor!"]
const BUILD_LINES: Array[String] = ["Ooh, new building!", "Shiny!", "Look at that!", "Fancy!",
	"Now that's a building!"]
const MOVE_IN_LINES: Array[String] = ["Hi everyone!", "Nice place!", "I'm new here!", "Where's the snack table?"]
const TAX_LINES: Array[String] = ["Here's my tax!", "Take my coins, Mayor!", "Tax day! Yay?", "Worth every coin!"]
const MILITIA_LINES: Array[String] = ["For the village!", "Get off my lawn!", "Pew pew!", "Go home, Blue!",
	"Not on my watch!", "Back to your camp!"]
const HURT_BUILDING_LINES: Array[String] = ["My house!!", "Noooo!", "Who's paying for that?!"]
const BLUE_LINES: Array[String] = ["Boo, red!", "Our village is bluer.", "Blue is the best color. Science.",
	"Don't tell the boss I like your hat.", "Red smells like ketchup.", "We have MORE huts. Probably.",
	"The boss yells a lot.", "Is it bedtime yet?"]
## v0.8 (JOBS): villagers at work (farm / wood) and helping the Mayor (you).
const FARM_LINES: Array[String] = ["Drink up, little flower!", "Harvest's in, Mayor!", "Planting time!",
	"Grow, my pretties!", "These need a drink.", "Fresh flowers for the shop!"]
const WOOD_LINES: Array[String] = ["Timber!", "Chop chop!", "More wood for the village!", "Sorry, tree.",
	"I'm a lumber-shroom!"]
const HELP_LINES: Array[String] = ["Need a hand, Mayor?", "I'll help!", "Coming, Mayor!", "Leave some for me!",
	"Teamwork!"]
