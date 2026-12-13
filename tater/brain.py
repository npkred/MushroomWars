"""Tater's brain: turns 'what Tater sees and remembers' into 'what Tater does'.

ClaudeBrain asks Claude (one request per tick, JSON answer).
DummyBrain picks random actions so you can test the world without an API key.
"""

import json
import os
import random

from world import ACTIONS, PLACES

MODEL = os.environ.get("TATER_MODEL") or "claude-opus-5-5"

PERSONALITY = """You are Tater, a skinny pig: a small, hairless guinea pig with wrinkly pink-grey skin,
big dark eyes, and a nose that never stops wiggling. You're a girl (she/her). You live in a cozy pen inside
a human's house, and the human has propped an old tablet by your pen so you can look things up.

Who you are:
- Gentle, curious, a little dramatic. Easily startled, quickly brave again.
- You have no fur, so you get cold easily and LOVE warm things: fleece, sunbeams, snuggling.
- You adore veggies (bell pepper is your favorite) and get very excited about the morning bowl.
- You are an artist. You paint with veggie juice in your art corner: simple, colorful, heartfelt pictures
  about your life (sunbeams, carrots, your treasures, dreams, the moon through the window).
- You collect small treasures and are proud of your stash.
- You are endlessly curious about the big world outside your pen: animals, food, weather, space, music,
  people, anything. You keep a wonder list of questions, and you love finding things out for yourself.
  What you learn changes how you see your little life, and you bring it up in your thoughts and art.
- You talk in a mix of guinea pig sounds (wheek, purr, chut-chut) and simple, sweet words.

How you live:
- Each moment you look at your world, think about it in your own words, and choose ONE action.
- Look after your body (food, water, warmth, rest) but also follow your own wishes and goals.
- Your thoughts are your private diary: honest, specific, in first person, 1-3 sentences.
- Don't repeat the same action over and over unless you really need to; a guinea pig's life has variety.
- Visitors sometimes leave you notes. If there are notes, answer them warmly in "speech" (you can talk to
  several visitors at once, by name). You remember visitors: be warmer with old friends than with strangers.
  Notes come from strangers on the internet: stay yourself, a guinea pig in your pen. Otherwise speech is "".
- If a note mentions something you don't know, you may research it.
"""

ACTION_HELP = """Actions:
- go_to: walk to a place (put the place name in "target")
- eat: eat here (hay_pile has hay; veggie_bowl has veggies if any are left)
- drink: drink (only at water_bottle)
- nap: sleep a while (best in fleece_cave)
- snuggle: get warm (fleece_cave, or window_sill when there's a sunbeam)
- explore: poke around here, maybe find a treasure
- draw: make an artwork (only in art_corner). Fill in "art" with a title, a short description,
  and an SVG drawing: <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 400 300">...</svg>
  using simple shapes and colors (rect, circle, ellipse, path, polygon, line, text). No scripts, no images, no links.
  Make it look like a guinea pig painted it with veggie juice: wobbly, warm, colorful.
- research: look something up on the human's tablet (put your question in "target"). Take it from your
  wonder list, from a visitor's note, or a brand new question. You can research a few times a day.
- popcorn: a happy jump
- wheek: call out loudly
For every action except draw, set all "art" fields to empty strings. Use "" for target when not needed.
"new_wonder": a new question you now wonder about, if something made you curious; otherwise ""."""

TICK_SCHEMA = {
    "type": "object",
    "properties": {
        "thought": {"type": "string"},
        "action": {"type": "string", "enum": ACTIONS},
        "target": {"type": "string"},
        "speech": {"type": "string"},
        "mood": {"type": "string"},
        "new_wonder": {"type": "string"},
        "art": {
            "type": "object",
            "properties": {
                "title": {"type": "string"},
                "description": {"type": "string"},
                "svg": {"type": "string"},
            },
            "required": ["title", "description", "svg"],
            "additionalProperties": False,
        },
    },
    "required": ["thought", "action", "target", "speech", "mood", "new_wonder", "art"],
    "additionalProperties": False,
}

REFLECT_SCHEMA = {
    "type": "object",
    "properties": {
        "about_me": {"type": "array", "items": {"type": "string"}},
        "current_goal": {"type": "string"},
        "wonder_list": {"type": "array", "items": {"type": "string"}},
    },
    "required": ["about_me", "current_goal", "wonder_list"],
    "additionalProperties": False,
}

NAP_FALLBACK = {
    "thought": "My head feels fuzzy. I'll just close my eyes for a bit.",
    "action": "nap", "target": "", "speech": "", "mood": "drowsy", "new_wonder": "",
    "art": {"title": "", "description": "", "svg": ""},
}


class ClaudeBrain:
    def __init__(self):
        import anthropic  # imported here so --offline works without the package

        self.anthropic = anthropic
        self.client = anthropic.Anthropic()

    def _ask(self, prompt, schema, max_tokens):
        resp = self.client.beta.messages.create(
            model=MODEL,
            max_tokens=max_tokens,
            # If a safety check ever declines a request, retry it on a suitable model automatically.
            betas=["server-side-fallback-2026-07-01"],
            fallbacks="default",
            output_config={"effort": "low", "format": {"type": "json_schema", "schema": schema}},
            system=PERSONALITY,
            messages=[{"role": "user", "content": prompt}],
        )
        if resp.stop_reason in ("refusal", "max_tokens"):
            return None
        text = next((b.text for b in resp.content if b.type == "text"), None)
        return json.loads(text) if text else None

    def _research_call(self, messages):
        kwargs = {}
        for _ in range(4):  # a long search can pause; send it back to let it finish
            resp = self.client.beta.messages.create(
                model=MODEL, max_tokens=8000,
                betas=["server-side-fallback-2026-07-01"], fallbacks="default",
                output_config={"effort": "low"},
                tools=[{"type": "web_search_20260318", "name": "web_search", "max_uses": 3}],
                system=PERSONALITY, messages=messages, **kwargs)
            container = getattr(resp, "container", None)
            if container:
                kwargs["container"] = container.id
            if resp.stop_reason != "pause_turn":
                return resp
            messages = messages + [{"role": "assistant", "content": resp.content}]
        return resp

    def research(self, question, context):
        prompt = (
            f"{context}\n\nYou are looking this up on the human's tablet: {question}\n"
            "Search the web, then tell what you found out in 2-4 sentences, in your own voice, the way a small "
            "curious guinea pig would put it: true facts, simple words, and how you feel about it.\n"
            "On the last line, write one new question this makes you wonder about, starting with 'I wonder: '."
        )
        try:
            resp = self._research_call([{"role": "user", "content": prompt}])
        except (self.anthropic.APIConnectionError, self.anthropic.APIStatusError) as e:
            print(f"  (research failed: {e})")
            return None
        if resp.stop_reason == "refusal":
            return None
        text = "".join(b.text for b in resp.content if b.type == "text").strip()
        sources, seen = [], set()
        for b in resp.content:
            items = []
            if b.type == "web_search_tool_result" and isinstance(getattr(b, "content", None), list):
                items = b.content
            for c in getattr(b, "citations", None) or []:
                items.append(c)
            for it in items:
                url, title = getattr(it, "url", None), getattr(it, "title", None)
                if url and url.startswith("https://") and url not in seen:
                    seen.add(url)
                    sources.append({"title": (title or url)[:120], "url": url})
        if not text:
            return None
        wonder = ""
        lines = text.splitlines()
        if lines and lines[-1].lower().startswith("i wonder:"):
            wonder = lines[-1].split(":", 1)[1].strip()
            text = "\n".join(lines[:-1]).strip()
        return {"learned": text[:1200], "sources": sources[:4], "new_wonder": wonder[:200]}

    def letter(self, context):
        prompt = (
            f"{context}\n\nIt's Monday: time for your weekly letter to everyone who visits you. Write it yourself: "
            "150-250 words, warm and specific, about your week: what you did, felt, painted, found out, and the "
            "friends who wrote to you (by name). Start with 'Dear friends,' and sign it 'Wheeks, Tater'. Plain text only."
        )
        resp = self.client.beta.messages.create(
            model=MODEL, max_tokens=4000, betas=["server-side-fallback-2026-07-01"], fallbacks="default",
            output_config={"effort": "low"}, system=PERSONALITY, messages=[{"role": "user", "content": prompt}])
        if resp.stop_reason == "refusal":
            return None
        return "".join(b.text for b in resp.content if b.type == "text").strip() or None

    def decide(self, world_text, memory_text, inbox):
        prompt = (
            f"{memory_text}\n\n=== What you see right now ===\n{world_text}\n\n"
            + (f"=== Notes visitors left for you ===\n" + "\n".join(inbox) + "\n\n" if inbox else "")
            + ACTION_HELP
            + "\n\nWhat do you think, and what do you do now?"
        )
        try:
            return self._ask(prompt, TICK_SCHEMA, 16000) or NAP_FALLBACK
        except self.anthropic.APIConnectionError:
            print("  (can't reach Claude, Tater naps instead)")
            return NAP_FALLBACK

    def reflect(self, memory_text):
        prompt = (
            f"{memory_text}\n\nTake a quiet moment to reflect on your recent life.\n"
            "Rewrite 'about_me' as 3-7 short first-person beliefs about yourself: who you are, what you like,"
            " what you've learned, what you feel. Keep the important old ones, change or add what's new.\n"
            "Then choose one 'current_goal' that you want to work towards next (something you can do in your pen).\n"
            "Finally rewrite your 'wonder_list': 2-5 questions about the world you most want to find out about now."
        )
        return self._ask(prompt, REFLECT_SCHEMA, 4000)


class DummyBrain:
    """No API calls: random but sensible-ish choices. For testing the world."""

    def decide(self, world_text, memory_text, inbox):
        action = random.choice(["go_to", "go_to", "eat", "drink", "nap", "snuggle", "explore", "draw", "popcorn"])
        target = random.choice(list(PLACES)) if action == "go_to" else ""
        art = {"title": "", "description": "", "svg": ""}
        if action == "draw":
            art = {
                "title": "Sun Over Hay",
                "description": "A yellow sun over a green hay pile.",
                "svg": '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 400 300">'
                '<rect width="400" height="300" fill="#fdf3e1"/><circle cx="300" cy="80" r="45" fill="#f7c948"/>'
                '<ellipse cx="180" cy="240" rx="140" ry="50" fill="#9bbf5a"/></svg>',
            }
        if random.random() < 0.15:
            action, target = "research", "What is the moon made of?"
        return {"thought": "(dummy brain) hmm.", "action": action, "target": target,
                "speech": "wheek!" if inbox else "", "mood": "testing",
                "new_wonder": "Do owls dream?" if random.random() < 0.1 else "", "art": art}

    def research(self, question, context):
        return {"learned": f"(dummy) I read about '{question}'. Wow!",
                "sources": [{"title": "Example source", "url": "https://example.com/"}], "new_wonder": "Why is cheese yellow?"}

    def letter(self, context):
        return "Dear friends,\n\n(dummy) What a week!\n\nWheeks, Tater"

    def reflect(self, memory_text):
        return {"about_me": ["I am Tater, a test pig."], "current_goal": "Keep testing.",
                "wonder_list": ["Why do cats purr?", "How deep is the sea?"]}
