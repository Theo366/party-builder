# Party Builder

A mobile game about building a communist party from nothing, one conversation at a time.
Design doc: https://claude.ai/artifact/Q129ognchbLwHuUVhD5LoS

## Run it on your Mac

1. Download **Godot 4.8** (the standard version, not .NET) from https://godotengine.org/download/macos/ and drag it into Applications.
2. Open Godot, click **Import**, choose this folder's `project.godot`, then **Import & Edit**.
3. Press the **Play** button (top right, or Cmd+B). The game opens in a phone-sized window.

Click on the map to walk. Click a person to walk up and talk to them. The menu buttons are bottom right.

## What works so far

- Simplified central Cambridge: 13 districts that cover the whole map, a connected road network with paved edges, three wide plank bridges, named buildings with doors, ordinary houses and shops you walk around, trees, and lawns on the Backs. Your flat has a red door. The edge of the city fades into fog.
- You can't walk through buildings or water. Tapping finds a path around them; the joystick (Settings) steers directly. You move at full speed straight away (set `ramping` in `config.json` to bring back bike-like speeding up).
- 30 residents with homes and daily routines: they leave home in the morning, stand outside, walk the streets, visit buildings, and head home between 18:00 and 22:30.
- At 22:00 you walk home and the night fast-forwards to 07:00. From 21:50, and while you walk home, the menu buttons are locked.
- Conversations: see someone's interest first, then talk (red X to stop). Quick ask (from "Straight to the point", deep in the Agitator branch, or the rare Straight talker perk) skips the questions and rolls with average answers. Some people refuse to talk, less often with more charisma. Someone who turns you down won't be asked again for a day.
- Books: one at a time, with a progress bar, then a rest before the next.
- Party: comrades with stat icons. Roles tab: each comrade has one role. Specialists go to their job as soon as it opens; comrades without a role help out at random (stalls, paper sales, posters near home). Pick roles yourself, or use Auto-assign once you have 20 members. Practice makes comrades better at a job.
- Social media (phone button, bottom left; unlocked by the Social media skill, the second Propagandist node): followers, views, and posts (story, picture or video) on a topic, made by you or a comrade. Followers bring a little support every day and send messages; reply and you get the street questions, and if they join you meet up (1 hour).
- Rest days: after a poster design or a post, that person needs 4-7 days before the next one, so a bigger team pays off.
- After 21:50 the walk home re-plans if it stalls.
- Reading groups are booked for a time slot. Comrades only come when free (students lunch and evenings, workers evenings); the preview shows who gains what.
- Postering: design, print, then tick districts in a table (each row shows foot traffic, far-right vote, tear-down chance, posters up and support), or tap them on the map. Each extra district adds half an hour. Posters are shared out evenly. Daytime risks a £150 fine. A new design replaces the old one on that topic, and posters lose quality as they get older.
- Money: students pay £30-40 a month, workers £50 or more. Supporters donate each month by district support. New recruits pay their first month up front.
- You page: stats, skills and perks.
- Skill tree: 61 nodes in four branches (Agitator, Propagandist, Organiser, Strategist). You learn nodes next to ones you have. Each recruit gives 1 point; small nodes cost 1, notables 2, keystones 3, and nodes further out also cost money. Keystones and some perks unlock actions: street speeches, flyering, door knocking, fundraisers, calling in allies, social media and the night crew.
- Perks: perk points come from party goals, district milestones (25% and 50%) and won campaigns. Each point offers three perks (common, rare or legendary), and every perk has a drawback. Perks go into a collection; 3 can be active at once (two skill-tree nodes add a slot each), and you can swap them on the You page. Perks that only unlock what your skills already give are never offered. Reroll for £50 (doubling), or decide later. Each run starts with a choice of three random starting perks.
- Goals page: the party's progress as a sideways flowchart of goals and unlocks.
- Gold "!" badges and NEW tags show where something new has appeared (new comrades, unlocked jobs, campaigns).
- No reading at night (22:00-07:00).
- Growth:
  - Every district has a support level. The map turns red as it grows, with milestones at 10%, 25% and 50% (a red district). Support fades slowly unless you keep it up, makes people warmer, and brings new people onto the map.
  - Comrades work on their own once picked for a job in Party > Tasks: street stalls, recruiting friends (needs charisma 2) and paper sales. Results arrive in a morning report.
  - Local campaigns: race a fictional rival group to a target before the deadline. Talk to people there, put up posters on the topic, run stalls, collect signatures or hold a rally.
  - Unlocks as the party grows: stalls, comrade recruiting, campaigns, an office (£2,500 a month: unlimited storage, cheaper printing, better reading groups and jobs, walk-ins), the party paper, hospital workers, rallies, transport workers, and the end goal (25 members and 3 red districts).
  - Comrades have commitment. Personal stories ask for your help; how you answer changes their commitment, and comrades who drift too far leave.
- Juice: banners for new comrades and unlocks, confetti, money popping up, sound effects made in code.
- Settings: controls, sound, test speed, new run.

## Where to edit content (no code needed)

Everything lives in `data/`, as plain text JSON files. Open them in any text editor.

| File | What it holds |
| --- | --- |
| `config.json` | Numbers: day length, start money, walking speed, how strongly answers move people, all postering numbers (costs, fines, tear-down chances) |
| `books.json` | Books: title, author, reading time, stat gains, plain-language summary |
| `questions.json` | Conversation questions and answers. `quality` runs from -1 (bad) to 1 (perfect); `requires_book` hides an answer until that book is read |
| `residents.json` | Every resident: name, layer, job, home, storage, topics, starting interest, skill, fee, stats |
| `map_cambridge.json` | The map: districts, river, roads, landmarks, trees, where you start. Rebuild the layout with `python3 tools/make_map.py` (edit the roads and building spots at the top of that file) |
| `layers.json` | Layers, including when each is free for reading groups |
| `perks.json` | Perks: rarity, description and effects |
| `skill_tree.json` | The skill tree. Easiest to change by editing `tools/make_skill_tree.py` and running `python3 tools/make_skill_tree.py` |
| `goals.json`, `tasks.json` | Party goals (and where they sit in the Goals chart), assignable jobs |
| `growth.json` | Every growth number: support gains and decay, what comrades achieve on jobs, commitment, new people, campaigns, rallies, stories, perk slots, social media (views, followers, messages, rest days, message openers) |
| `unlocks.json` | What unlocks at which party size |
| `campaigns.json` | Local campaigns: district, topic, target, days, rival group, rewards and the text when you win or lose |
| `stories.json` | Comrades' personal stories and the choices you can make. `{first}` is replaced by their first name |
| `names.json` | Names and jobs for new people who turn up |
| `refusal_lines.json` | What people say when they won't talk |
| `topics.json`, `skills.json` | The lists other files refer to by id |

After editing, press Play again. If a file has a typo, Godot's Output panel names the file and line.

## Tests

`godot --headless --path . -s tests/test_core.gd` checks the rules (recruiting odds, reading, fees, saving).
`godot --headless --path . -s tests/test_growth.gd` checks support, comrade jobs, campaigns, unlocks, stories, and simulates a month.
`godot --headless --path . -s tests/test_round9.gd` checks perk slots, roles, rest days and social media.
`godot --headless --path . -s tests/test_walk_home.gd` walks home from 179 spots and checks nobody gets stuck.

## Project layout

- `scripts/autoload/data.gd` loads the data files. `scripts/autoload/game.gd` holds the run: clock, money, members, saves. `scripts/autoload/growth.gd` runs support, comrade jobs, campaigns, unlocks and stories. `scripts/autoload/sfx.gd` makes the sounds.
- `scripts/world/` draws the map, the player and residents.
- `scripts/ui/` has the menus: conversation, books, party, settings, start.
