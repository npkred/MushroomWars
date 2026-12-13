"""Tater's little world: places, needs, time, random happenings.

The world rules live here, in plain code. Tater's brain only *chooses* what to do;
this file decides what actually happens. Everything is saved to save/world.json.
"""

import json
import random
from pathlib import Path

MINUTES_PER_TICK = 30

PLACES = {
    "fleece_cave": "a soft fleece cave, the warmest spot in the house",
    "hay_pile": "a big fluffy pile of timothy hay",
    "water_bottle": "a water bottle clipped to the pen wall",
    "veggie_bowl": "a little ceramic bowl where the human leaves veggies each morning",
    "cardboard_castle": "a cardboard castle with two doors and a tower",
    "tunnel": "a crinkly fabric tunnel",
    "window_sill": "a low window sill where sunbeams sometimes land",
    "art_corner": "a corner with paper scraps and veggie-juice paints, where Tater makes art",
}

FOODS = ["carrot top", "bell pepper slice", "cucumber coin", "romaine leaf", "parsley sprig", "dandelion"]

TREASURES = [
    "a shiny bottle cap", "a pebble shaped like a heart", "a lost hay stalk that is extra long",
    "a scrap of blue ribbon", "a dried flower petal", "a crinkly receipt", "a button with four holes",
    "a feather from somewhere", "a tiny cork", "a piece of orange yarn",
]

RANDOM_EVENTS = [
    ("sunbeam", "A warm sunbeam lands on the window sill."),
    ("rain", "Rain starts tapping on the window."),
    ("moth", "A moth flutters around the lamp."),
    ("thunder", "Thunder rumbles far away. Scary!"),
    ("hay_refill", "The human tops up the hay pile with fresh, sweet hay."),
    ("music", "Someone in the house is playing soft music."),
    ("dandelion", "The human drops a dandelion into the veggie bowl."),
    ("doorbell", "The doorbell rings. Tater freezes, then relaxes."),
]

ACTIONS = ["go_to", "eat", "drink", "nap", "snuggle", "explore", "draw", "research", "popcorn", "wheek"]
RESEARCH_PER_DAY = 6

# how the world's happenings touch Tater's heart
EVENT_FEELINGS = {
    "sunbeam": {"calm": 10, "joy": 5}, "rain": {"calm": 5, "wonder": 5}, "moth": {"wonder": 8},
    "thunder": {"calm": -20}, "hay_refill": {"joy": 4}, "music": {"calm": 10, "joy": 3},
    "dandelion": {"joy": 8}, "doorbell": {"calm": -10},
}


def _clamp(v):
    return max(0, min(100, v))


def default_world():
    return {
        "tick": 0,
        "minute_of_day": 8 * 60,  # starts at 08:00
        "day": 1,
        "location": "fleece_cave",
        "needs": {"hunger": 30, "thirst": 30, "energy": 80, "boredom": 40, "warmth": 70},
        "feelings": {"wonder": 60, "joy": 60, "calm": 60},
        "wonder_list": [
            "Where do sunbeams come from?",
            "Do wild guinea pigs live in the mountains?",
            "What is the moon made of?",
        ],
        "research_day": 1,
        "research_done": 0,
        "last_letter_week": "",
        "veggies": ["carrot top", "romaine leaf", "bell pepper slice"],
        "sunbeam_ticks": 0,
        "treasures": [],
        "artworks": [],
        "about_me": [
            "I am Tater, a skinny pig (a hairless guinea pig). I'm a girl.",
            "I get cold easily, so warm places make me happy.",
        ],
        "current_goal": "Find out what today smells like.",
        "mood": "sleepy but curious",
        "recent_events": [],
    }


class World:
    def __init__(self, save_dir: Path):
        self.save_dir = save_dir
        self.path = save_dir / "world.json"
        self.s = json.loads(self.path.read_text()) if self.path.exists() else default_world()
        for k, v in default_world().items():  # older saves catch up on new fields
            self.s.setdefault(k, v)

    def save(self):
        self.save_dir.mkdir(parents=True, exist_ok=True)
        self.path.write_text(json.dumps(self.s, indent=2))

    # --- describing the world to Tater ---------------------------------------

    def clock(self):
        m = self.s["minute_of_day"]
        return f"Day {self.s['day']}, {m // 60:02d}:{m % 60:02d}"

    def is_night(self):
        h = self.s["minute_of_day"] // 60
        return h >= 21 or h < 6

    @staticmethod
    def _need_word(name, v):
        if name == "energy":
            return "exhausted" if v < 20 else "tired" if v < 45 else "fine" if v < 75 else "full of zoomies"
        if name == "warmth":
            return "shivering cold" if v < 25 else "a bit chilly" if v < 50 else "cozy" if v < 85 else "toasty"
        # hunger / thirst / boredom: high = bad
        return "not at all" if v < 20 else "a little" if v < 45 else "quite" if v < 70 else "VERY"

    @staticmethod
    def _feel_word(v):
        return "very low" if v < 20 else "low" if v < 40 else "okay" if v < 60 else "high" if v < 80 else "brimming"

    def research_left(self):
        if self.s["research_day"] != self.s["day"]:
            self.s["research_day"], self.s["research_done"] = self.s["day"], 0
        return max(0, RESEARCH_PER_DAY - self.s["research_done"])

    def feel(self, changes):
        for k, v in changes.items():
            self.s["feelings"][k] = _clamp(self.s["feelings"][k] + v)

    def describe(self):
        s = self.s
        here = s["location"]
        lines = [
            f"Time: {self.clock()} ({'night, the house is dark and quiet' if self.is_night() else 'daytime'}).",
            f"You are at: {here} ({PLACES[here]}).",
        ]
        if here == "veggie_bowl":
            lines.append("In the bowl: " + (", ".join(s["veggies"]) if s["veggies"] else "nothing, it's empty"))
        if here == "window_sill" and s["sunbeam_ticks"] > 0:
            lines.append("A warm sunbeam is shining here right now.")
        lines.append("Places you can go: " + ", ".join(p for p in PLACES if p != here) + ".")
        n = s["needs"]
        lines.append(
            "How your body feels: "
            f"hungry: {self._need_word('hunger', n['hunger'])}; "
            f"thirsty: {self._need_word('thirst', n['thirst'])}; "
            f"bored: {self._need_word('boredom', n['boredom'])}; "
            f"energy: {self._need_word('energy', n['energy'])}; "
            f"warmth: {self._need_word('warmth', n['warmth'])}."
        )
        f = s["feelings"]
        lines.append(
            "How your heart feels: "
            f"wonder: {self._feel_word(f['wonder'])}; joy: {self._feel_word(f['joy'])}; calm: {self._feel_word(f['calm'])}."
        )
        if s["treasures"]:
            lines.append("Your treasure stash: " + ", ".join(s["treasures"][-8:]) + ".")
        if s["artworks"]:
            lines.append("Your recent artworks: " + "; ".join(a["title"] for a in s["artworks"][-5:]) + ".")
        return "\n".join(lines)

    # --- rules ------------------------------------------------------------------

    def _log(self, text):
        self.s["recent_events"].append(f"[{self.clock()}] {text}")
        self.s["recent_events"] = self.s["recent_events"][-12:]

    def apply(self, action: str, target: str) -> str:
        """Carry out Tater's chosen action. Returns what happened, in words."""
        s, n = self.s, self.s["needs"]
        here = s["location"]
        result = ""

        if action == "go_to":
            if target in PLACES and target != here:
                s["location"] = target
                result = f"Tater trots over to the {target}."
            else:
                result = "Tater sniffs around but stays put."
        elif action == "eat":
            if here == "hay_pile":
                n["hunger"] -= 25
                result = "Tater munches hay. Crunch crunch."
            elif here == "veggie_bowl" and s["veggies"]:
                food = s["veggies"].pop(0)
                n["hunger"] -= 35
                n["boredom"] -= 10
                result = f"Tater eats a {food}. Delicious!"
            else:
                result = "There's nothing to eat here."
        elif action == "drink":
            if here == "water_bottle":
                n["thirst"] -= 45
                result = "Tater drinks from the bottle. Tick tick tick."
            else:
                result = "There's no water here."
        elif action == "nap":
            n["energy"] += 30
            if here == "fleece_cave":
                n["warmth"] += 10
            result = "Tater naps." + (" Snug in the fleece." if here == "fleece_cave" else "")
        elif action == "snuggle":
            if here == "fleece_cave":
                n["warmth"] += 35
                result = "Tater burrows deep into the fleece. So warm."
            elif here == "window_sill" and s["sunbeam_ticks"] > 0:
                n["warmth"] += 30
                result = "Tater sprawls in the sunbeam. Bliss."
            else:
                n["warmth"] += 5
                result = "Tater tucks in those little feet. A little warmer."
        elif action == "explore":
            n["boredom"] -= 20
            n["energy"] -= 5
            if random.random() < 0.35:
                t = random.choice(TREASURES)
                s["treasures"].append(t)
                result = f"Tater explores the {here} and finds {t}!"
            else:
                result = f"Tater explores the {here}. Interesting smells, no treasure."
        elif action == "draw":
            if here == "art_corner":
                n["boredom"] -= 30
                n["energy"] -= 5
                result = "Tater makes a piece of art."
            else:
                result = "Tater wants to draw, but the paints are in the art_corner."
        elif action == "research":
            n["boredom"] -= 25
            n["energy"] -= 6
            result = "Tater listens closely to the human's tablet, propped up by the pen."
        elif action == "popcorn":
            n["boredom"] -= 15
            n["energy"] -= 8
            n["warmth"] += 5
            result = "Tater popcorns! Boing boing!"
        elif action == "wheek":
            result = "WHEEK WHEEK!"
        else:
            result = "Tater blinks."

        # the heart
        feel = {"wonder": -3, "joy": -2, "calm": 0}
        feel["calm"] += (50 - s["feelings"]["calm"]) // 10  # drifts back to neutral
        bonus = {"explore": {"wonder": 8}, "draw": {"joy": 10}, "popcorn": {"joy": 10}, "wheek": {"joy": 3},
                 "nap": {"calm": 6}, "snuggle": {"calm": 8}, "eat": {"joy": 4}}.get(action, {})
        if "finds" in result:
            bonus = {"joy": 12, "wonder": 5}
        for k, v in bonus.items():
            feel[k] += v
        if n["hunger"] > 70 or n["thirst"] > 70 or n["warmth"] < 25:
            feel["calm"] -= 6
        self.feel(feel)

        # time passes
        n["hunger"] += 6
        n["thirst"] += 7
        n["boredom"] += 7
        if action != "nap":
            n["energy"] -= 4
        cold = 3 if not self.is_night() else 6
        if s["location"] == "fleece_cave" or (s["location"] == "window_sill" and s["sunbeam_ticks"] > 0):
            cold = 0
        n["warmth"] -= cold
        for k in n:
            n[k] = _clamp(n[k])

        self._advance_clock()
        self._log(result)
        return result

    def _advance_clock(self):
        s = self.s
        s["tick"] += 1
        s["sunbeam_ticks"] = max(0, s["sunbeam_ticks"] - 1)
        s["minute_of_day"] += MINUTES_PER_TICK
        if s["minute_of_day"] >= 24 * 60:
            s["minute_of_day"] -= 24 * 60
            s["day"] += 1
        if s["minute_of_day"] == 8 * 60:  # breakfast
            s["veggies"] = random.sample(FOODS, 3)
            self._log("Morning! The human fills the veggie bowl.")

    def maybe_random_event(self):
        if random.random() > 0.18:
            return None
        key, text = random.choice(RANDOM_EVENTS)
        if key == "sunbeam" and self.is_night():
            return None
        self.feel(EVENT_FEELINGS.get(key, {}))
        if key == "sunbeam":
            self.s["sunbeam_ticks"] = 3
        elif key == "dandelion":
            self.s["veggies"].append("dandelion")
        elif key == "hay_refill":
            self.s["needs"]["boredom"] = _clamp(self.s["needs"]["boredom"] - 5)
        self._log(text)
        return text
