# Launch plan

> **"Shroom Feud" is a working title** (`GameConfig.GAME_TITLE`). Nothing public
> (store page, clips, social handles) before the trademark search below is done.
>
> Dates, fees and Valve rules below are as understood in December 2026. Valve changes
> them now and then: check the Steamworks documentation before each step.

## 0. What only you (the developer) can do
These need your identity, money or accounts; no tool in this repo can do them.
- [ ] **Pick and clear the final name** (trademark search, section 1). If it changes:
      `GameConfig.GAME_TITLE*`, `project.godot` `config/name`, this folder.
- [ ] **Steamworks account**: sign the distribution agreement, bank + tax interview,
      identity check.
- [ ] **Pay the Steam Direct fee: US$100 per game** (recouped once the game earns
      US$1,000 gross on Steam). You then get an **app id** and a separate **demo app id**
      (the demo is a free "child" app of the main one, no extra fee).
- [ ] Put the app id in `GameConfig.STEAM_APP_ID` and the store URL in
      `GameConfig.STORE_URL` (the WISHLIST buttons appear by themselves once it isn't "").
- [ ] Fill in the **content survey** (see `STORE_PAGE.md` > Content notes) and the
      store page; upload capsules, screenshots, trailer.
- [ ] **Real playtesters** (section 4): people who aren't you, on their own machines.
- [ ] **Post the clips** from your own accounts (section 6) and talk to people.
- [ ] macOS outside Steam (itch.io downloads): an Apple Developer account (US$99/year)
      to sign + notarize, or tell players to right-click > Open. Through Steam, the
      ad-hoc signed build from `export_presets.cfg` is enough.
- [ ] Choose the release date and press the buttons.

## 1. Trademark / name search (before anything goes public)
Search the exact name, close spellings ("Shroom Feud", "ShroomFeud", "Shroom Feuds",
"Mushroom Feud") and the two words separately in games:
- [ ] **USPTO** trademark search (tmsearch.uspto.gov), classes **9** (game software) and
      **41** (entertainment / online games).
- [ ] **EUIPO** eSearch / **TMview** (covers EU + many national offices), **UKIPO**.
- [ ] **WIPO Global Brand Database** (international registrations).
- [ ] **Steam** store search, itch.io, Google Play, App Store, Nintendo eShop, Epic.
- [ ] Plain web search + social handles (X, Bluesky, TikTok, YouTube, Instagram, Reddit)
      and the .com / .net / .gg domain.
- [ ] Nothing close in games? Grab the handles and a domain right away. Something close?
      Rename now: it is cheap before the page is public and expensive after.
- A real registration (or a lawyer's opinion) is optional for a small indie game, but
  the search is not: a cease-and-desist after launch would kill the wishlists.

## 2. Steamworks checklist
In order; the times are typical, not promises.
1. [ ] Account + fee + app id (section 0). Valve requires **30 days between paying the fee
       and releasing**, so pay early.
2. [ ] **Store page** in Steamworks: name, short + long description, tags, genres,
       system requirements, content survey (`STORE_PAGE.md`), capsules + library art
       (`marketing/steam/`, ID's `tools/render_store_art.py`), 5+ screenshots
       (`marketing/screenshots/`), trailer (`marketing/trailer/`).
3. [ ] Submit the store page for **review** (a few business days). Then press
       **"Coming Soon"**: from now on people can wishlist.
4. [ ] Builds: install the Steamworks SDK, make depots for Windows / Linux / macOS, upload
       with SteamPipe (`steamcmd` + an `app_build` script). Builds come from
       `tools/export_builds.sh` (`docs/BUILD_AND_EXPORT.md`). Steam features (GodotSteam,
       achievements, cloud paths, Deck) are in `docs/STEAM.md`.
5. [ ] **Demo app**: Steamworks > "Create demo"; upload the `* Demo` presets' builds.
6. [ ] Achievements (`marketing/steam/achievements/` from PAD's tool), leaderboard,
       Steam Cloud paths, Deck compatibility review request.
7. [ ] Submit the **release build for review** (a few business days) at least two weeks
       before launch. The store page has to be "Coming Soon" for **at least two weeks**
       before release.
8. [ ] Set the price (section 5) and the launch discount, then release.

## 3. Timeline (suggestion)
| When | What |
|--|--|
| Now - Jan 2027 | v0.9 merge, final art, name cleared, Steamworks fee paid |
| Jan 2027 | **Coming Soon page live**, first trailer + clips, weekly clips from here on |
| Feb - May 2027 | Playtests (section 4), balance, localization; demo ready by April |
| **June 2027** | **Steam Next Fest** with the demo (register in Steamworks > Upcoming events; registration closes weeks before, check the date in January) |
| Jul - Sep 2027 | Launch 3-8 weeks after Next Fest while the wishlists are warm (avoid big AAA launch weeks and the big Steam seasonal sales) |

The February 2027 Next Fest is too close (page + demo + review would not be ready in
time); June is realistic. The demo can also go public on its own before Next Fest
(many devs do), but keep a fresh version or a new feature for the festival week.

**Demo**: the first 3 nights (`GameConfig.DEMO_LAST_NIGHT`), then the thank-you screen
with the WISHLIST button. Demo saves carry over to the full game (same user folder).
Keep the demo playable for at least the Next Fest week and until launch.

## 4. Playtests
- Builds: `* Playtest` presets (`tools/export_builds.sh`): release builds with the
  playtest log + **F8 feedback box**. Debug builds log too.
- Testers send the folder `<user data>/ShroomFeud/playtest/` (Windows
  `%APPDATA%\ShroomFeud\playtest`, Linux `~/.local/share/ShroomFeud/playtest`, macOS
  `~/Library/Application Support/ShroomFeud/playtest`).
- `python3 tools/playtest_report.py <folders...> -o report.md` merges them: where people
  quit, economy per day/night, what knocked them out, waves, purchases, menu time, notes.
- Who: 5-10 people who never saw the game, watch 2-3 of them play (screen share) without
  helping. Then a bigger round with **Steam Playtest** (a free "Playtest" app next to
  yours in Steamworks, people sign up on the store page) once the page is live.
- Questions to answer: do they understand the loop by night 1? Where do they quit? Is
  night 3-5 too hard? Do they want "one more day"? (fun score average >= 4).

## 5. Price: **US$7.99** (recommended)
**Why $7.99:**
- Scope: a polished arcade base builder with runs, grudge levels, legacy unlocks, local
  co-op/versus and lots of replay, but small art scope and short sessions. Similar
  "small but juicy" indie games sit at **$4.99-$9.99**.
- Below $5 reads as "throwaway" and leaves no room for discounts; at $9.99+ players
  compare it with much bigger games.
- $7.99 leaves room for a **20% launch discount** ($6.39) and for later sales (-30% to
  -50%) that still look worth it, and it maps cleanly to Steam's regional price
  suggestions (use Valve's recommended regional pricing, adjust only obvious outliers).
- Couch co-op/versus helps: "two people play for $8" is an easy sell.

**Launch**: 20% off for the first week (Steam's launch discount), then full price;
first real sale after the launch-discount cooldown, aimed at a seasonal sale.

**Demo**: free (child app). **No DLC, no microtransactions** at launch (say so on the
page: it helps reviews).

## 6. Wishlists and clips
**Goal**: 7,000-10,000 wishlists by launch (enough to get noticed in Steam's "Popular
upcoming" and the launch visibility rounds); track them weekly in Steamworks.

**Wishlist plan**
- Coming Soon page early (every week it's live collects wishlists).
- One **vertical clip a week** (TikTok, YouTube Shorts, Instagram Reels) + the same as a
  short landscape GIF/MP4 for X, Bluesky, Reddit and Discord.
- **#screenshotsaturday** every Saturday (X/Bluesky/Mastodon), r/IndieGaming,
  r/indiegames, r/godot (Godot showcase posts do well), r/basebuilding (read each
  subreddit's self-promo rules).
- A short "devlog" post each month (what changed + one GIF).
- Next Fest week: livestream the demo on the store page, answer every comment.
- Every clip, post and video ends with the WISHLIST link (`GameConfig.STORE_URL`).

**Clip plan** (all made by `tools/make_trailer.sh` + `tools/trailer_cut.py`; edit the
`CLIPS` table to make new ones, no re-recording needed unless the staging changes)
| Clip | Hook (first 1.5 s) | Length |
|--|--|--|
| `clip_night_raid` | a rocket into a crowd of raiders | ~20 s |
| `clip_day_to_night` | cosy farm -> "Night falls..." -> minigun | ~22 s |
| `clip_boss_fight` | a crit sends him flying, then MEGA BLUE | ~16 s |
| Next ideas | co-op/versus split screen (after VS), the loot goblin chase, a tesla shroom chain, "his house vs. my rocket launcher" | 15-25 s |
- Rules: the hook in the first second, big readable text (the cut adds it), game sound on,
  no long logo intro, loop-friendly ending, title + "Wishlist on Steam" on screen.
- Store GIFs (`gif_rocket`, `gif_village`, `gif_ko_launch`) go into the long description.

## 7. Outreach
**Who**: YouTubers/streamers who play cozy base builders, top-down shooters and
"Next Fest demo" roundups (search YouTube for "Next Fest demos you should play",
"cozy base builder"); small and mid channels answer more often. Also curators on Steam
(Steam Curator Connect, inside Steamworks, sends free keys), indie game newsletters and
sites (indie roundups, "games of the week" lists). Use **Keymailer**, **Lurkit** or
**Woovit** to hand out keys safely; never send keys to unverified emails.

**When**: 2-3 weeks before Next Fest (demo) and 2 weeks before launch (keys).

**Template** (short, personal, one link per thing):
```
Subject: Shroom Feud: farm by day, raid your neighbor by night (Steam Next Fest demo)

Hi <name>,

I loved your video on <their recent video> - <one honest sentence why>.

I'm making Shroom Feud, a small arcade base builder: you grow a mushroom village by day
and defend it with turrets and silly guns by night, then sneak over to smash your evil
neighbor's house. Local co-op and versus too ("raid your friend's farm tonight").

The free demo is in Steam Next Fest <dates>: <store link>
30 s trailer: <link>   Press kit: <link>
Happy to send a key for the full game when it launches on <date>.

Thanks for reading!
<your name>, solo developer
```
Follow up once after a week; then let it go.

**Press kit**: `PRESS_KIT.md` (host it as a page, e.g. on itch.io or a simple site,
with a zip of the screenshots, logo, capsules and trailer).

## 8. Launch week
- [ ] Release build reviewed, launch discount set, store page final.
- [ ] Trailer + launch clip posted at release time; Discord/Reddit/mailing list post.
- [ ] Keys sent to the creators who answered.
- [ ] Watch reviews, crash reports and the forums daily; ship a patch for anything
      blocking within the week.
- [ ] Thank-you post with what's next (roadmap).
