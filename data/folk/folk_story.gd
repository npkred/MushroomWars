class_name FolkStory
extends RefCounted
## v0.12 FOLK: the feud's story. Six chapters, opened by run progress (GameConfig.FOLK_STORY_DAYS)
## and friendship, told by whoever knows that part: a letter in the mailbox, Granny, Sarge,
## Perry from the blue side. Pure text; FolkDirector decides when a chapter opens.
##
## Chapter: n, title, teller (a folk id, &"perry", or &"letter"), hearts (the teller's hearts
## needed), needs (chapters that must be open), hint (the journal's line while it is locked),
## text (paragraphs).
## Letter: id, from, title, text. A letter with "chapter" opens that chapter when it is read.

const CHAPTERS: Array[Dictionary] = [
	{"n": 1, "title": "The Complaint", "teller": &"letter", "hearts": 0, "needs": [],
		"hint": "Check the mailbox by your house.",
		"text": ["The neighbor writes. He has counted your flowers. He has opinions about your mailbox.",
			"He signs with one letter, like a man who has run out of patience for the other ones."]},
	{"n": 2, "title": "Little Bluebell", "teller": &"granny", "hearts": 1, "needs": [1],
		"hint": "Granny Inkcap remembers how it started. Get on her good side.",
		"text": ["He wasn't always like this, you know.",
			"When he was a sprout we called him Little Bluebell. He and your grandfather were thick as thieves. One watering can between them. One hat, on hot days.",
			"Then came the Spring Festival, thirty years back. The flower contest.",
			"...Ask Sarge. He was guarding the table. I don't like to tell it."]},
	{"n": 3, "title": "The Daisy", "teller": &"sarge", "hearts": 2, "needs": [2],
		"hint": "Sarge guarded the prize table that night. He talks to people he trusts.",
		"text": ["The contest? I was THERE. On guard. Prize table. Best post of my career.",
			"The blue kid grew a moonbell. Biggest bloom this village ever saw. It HUMMED, Mayor.",
			"The night before the judging, somebody flattened it. Flat as a rug.",
			"Next morning your grandfather won. With a daisy. A DAISY.",
			"The kid looked at the daisy. Looked at your grandfather. Then he walked east and built a house with its back to us.",
			"I never caught who did it. Only case I never closed."]},
	{"n": 4, "title": "The Jam", "teller": &"perry", "hearts": 0, "needs": [1],
		"hint": "Somebody on the blue side wants to talk. Watch the mailbox.",
		"text": ["Shh! Not so loud. I'm Perry. I'm not here.",
			"We get the story too, over there. Every week. The boss tells it at dinner. The moonbell gets bigger every time. Last week it was the size of a barn.",
			"Here's the thing. Nobody on our side thinks your grandpa did it. Not even the boss, deep down. But he's been angry for thirty years. That's a lot of angry to throw away.",
			"He'd need to hear it from somebody he can't call a liar.",
			"...Who judged that contest, anyway?"]},
	{"n": 5, "title": "The Punch Bowl", "teller": &"granny", "hearts": 3, "needs": [3, 4],
		"hint": "Who judged the contest? She trusts you a little. She needs to trust you more.",
		"text": ["Sit down, dear. I've put this off for thirty years and my knees won't give me another ten.",
			"I judged that contest. The night before, I carried the punch bowl to the table in the dark. Big bowl. Couldn't see my own feet.",
			"I stepped on something. It hummed. Then it didn't.",
			"I gave your grandfather first prize because his daisy was the only flower I could stand to look at.",
			"Thirty years of scarves, dear. Every one of them a sorry I didn't say.",
			"Here. I've written it all down for him. Give it to someone who goes east. And don't read it. I'll know."]},
	{"n": 6, "title": "The Reply", "teller": &"letter", "hearts": 0, "needs": [5],
		"hint": "Granny's letter has to reach the blue side. Perry goes east every evening.",
		"text": ["He read it. Then he read it again. Then he sat in his garden for a while.",
			"He is still coming on the last night. He bought a club for it. A man can't cancel a thing like that.",
			"But Granny Inkcap has picked up her rolling pin. She started this. She means to help finish it.",
			"And somebody wants a seat at the next festival. Not next to her."]},
]

const LETTERS: Array[Dictionary] = [
	{"id": &"complaint", "from": "B.", "title": "A complaint", "chapter": 1,
		"text": ["To the red menace next door.",
			"Your flowers lean over my side. I have counted them. Fourteen.",
			"Your villagers wave at me. Make them stop.",
			"Your mailbox is ugly.",
			"I will be over tonight to discuss all of this. With a club.",
			"— B."]},
	{"id": &"friend", "from": "a friend", "title": "Burn this letter",
		"text": ["Mayor.",
			"Don't look around. A friend wants to trade. The big tree at the east end of the road, by day. Bring flowers.",
			"Burn this letter.",
			"Actually, keep it. Paper is expensive.",
			"— a friend (P.)"]},
	{"id": &"reply", "from": "Bluebell", "title": "A reply", "chapter": 6,
		"text": ["Mayor.",
			"I read the old bat's letter. Then I read it again. Then I sat in my garden for a while.",
			"Thirty years. Over a punch bowl.",
			"I am still coming on the last night. I told everyone. I bought a club for it. A man can't cancel a thing like that.",
			"But I've told my lot: nobody touches the old woman's house. And when it's done, win or lose, I'm coming to the next festival. Save me a seat. Not next to her.",
			"— Bluebell",
			"PS: Your mailbox is fine."]},
	{"id": &"taunt", "from": "B.", "title": "Tonight",
		"text": ["Red.",
			"Tonight. All of us. Bring your little sword.",
			"I have waited thirty years for this. I can wait one more day. I am very good at waiting. Ask anyone. Nobody will know, because nobody visits.",
			"— B.",
			"PS: Still ugly. The mailbox."]},
	{"id": &"festival_spring", "from": "The Festival Committee", "title": "Spring Festival today",
		"text": ["SPRING FESTIVAL. Today, at the meadow ground south of the shop.",
			"The contest: THE BLOOM COUNT. Whoever harvests the most flowers before dusk wins.",
			"Prizes at the table. Pie while it lasts.",
			"— The Committee (it's just Granny)"]},
	{"id": &"festival_summer", "from": "The Festival Committee", "title": "Summer Festival today",
		"text": ["SUMMER FESTIVAL. Today, at the meadow ground south of the shop.",
			"The contest: THE BIG CATCH. Fish caught before dusk. Boots do not count. Sarge, this means you.",
			"Prizes at the table.",
			"— The Committee (still just Granny)"]},
	{"id": &"festival_autumn", "from": "The Festival Committee", "title": "Autumn Festival today",
		"text": ["AUTUMN FESTIVAL. Today, at the meadow ground south of the shop.",
			"The contest: THE GIVING. Whoever gives the most gifts before dusk wins. Yes, you may give them to the judge. No, it won't help. It might help.",
			"— The Committee (Granny. You know it's Granny.)"]},
	{"id": &"festival_winter", "from": "The Festival Committee", "title": "Winter Festival today",
		"text": ["WINTER FESTIVAL. Today, at the meadow ground south of the shop.",
			"The contest: THE EVERYTHING CUP. Flowers, fish and gifts all count. It's the last one before the big night. Make it a good one.",
			"Eat something. You'll need it.",
			"— Granny"]},
]

## Festival contests: season -> name, what counts (the line on the prize table).
const CONTESTS := {
	&"spring": {"name": "The Bloom Count", "what": "Flowers harvested today"},
	&"summer": {"name": "The Big Catch", "what": "Fish caught today"},
	&"autumn": {"name": "The Giving", "what": "Gifts given today"},
	&"winter": {"name": "The Everything Cup", "what": "Flowers + fish x4 + gifts x4 today"},
}
const TIER_NAMES: Array[String] = ["No prize yet", "Bronze", "Silver", "Gold"]

## Perry at his crate (by hearts he has none: he is just nervous).
const PERRY_LINES: Array[String] = [
	"You didn't see me. I didn't see you. Jam?",
	"Keep your voice down. The boss has ears. Big ones. Under the cap.",
	"It's cold over there. Not the weather. The mood.",
	"If anybody asks, I'm a bush.",
	"He's not a bad boss. He's a sad boss with a club.",
]
const PERRY_LETTER_THANKS := "A letter? From the old lady? For HIM? ...I'll put it under his door and run. I'm fast when I'm scared. I'm always scared."
const PERRY_AFTER_REPLY := "He read it out loud. Twice. Then he gave everybody the evening off. That has never happened."


static func chapter(n: int) -> Dictionary:
	for c in CHAPTERS:
		if int(c.n) == n:
			return c
	return {}


static func letter(id: StringName) -> Dictionary:
	for l in LETTERS:
		if l.id == id:
			return l
	return {}


## Paragraphs -> one translated text block.
static func join(paragraphs: Array) -> String:
	var out: PackedStringArray = []
	for p: String in paragraphs:
		out.append(TranslationServer.translate(p))
	return "\n\n".join(out)
