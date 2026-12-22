# Party Builder

A mobile game about building a communist party from nothing, one conversation at a time.
Design doc: https://claude.ai/artifact/Q129ognchbLwHuUVhD5LoS

## Run it on your Mac

1. Download **Godot 4.8** (the standard version, not .NET) from https://godotengine.org/download/macos/ and drag it into Applications.
2. Open Godot, click **Import**, choose this folder's `project.godot`, then **Import & Edit**.
3. Press the **Play** button (top right, or Cmd+B). The game opens in a phone-sized window.

Click on the map to walk. Click a person to walk up and talk to them. The menu buttons are bottom right.

## What works so far

- Simplified central Cambridge: districts, roads, the river with bridges, buildings with doors, your flat (red door).
- You can't walk through buildings or water. Tapping finds a path around them; the joystick (Settings) steers directly. Movement speeds up gradually and slows down faster, like a bike.
- 30 residents with homes and daily routines: they leave home in the morning, stand outside, walk the streets, visit buildings, and head home between 18:00 and 22:30.
- At 22:00 you walk home and the night fast-forwards to 07:00.
- Conversations: see someone's interest first, then talk (red X to stop). Some people refuse to talk, less often with more charisma. Someone who turns you down won't be asked again for a day.
- Books: one at a time, with a progress bar, then a rest before the next.
- Party: comrades with stat icons; Tasks tab to pick favourites (poster designer, postering crew). Practice makes comrades better at a task.
- Reading groups are booked for a time slot. Comrades only come when free (students lunch and evenings, workers evenings); the preview shows who gains what.
- Postering: design, print, tap an area. Daytime risks a police fine. Posters win over residents nearby and get torn down over time.
- New recruits pay their first month up front; fees then arrive each month.
- You page: stats, a skill tree (points from recruits and books), perks, and party goals. Goals give money and perk choices.
- Settings: controls, test speed, new run.

## Where to edit content (no code needed)

Everything lives in `data/`, as plain text JSON files. Open them in any text editor.

| File | What it holds |
| --- | --- |
| `config.json` | Numbers: day length, start money, walking speed, how strongly answers move people, all postering numbers (costs, fines, tear-down chances) |
| `books.json` | Books: title, author, reading time, stat gains, plain-language summary |
| `questions.json` | Conversation questions and answers. `quality` runs from -1 (bad) to 1 (perfect); `requires_book` hides an answer until that book is read |
| `residents.json` | Every resident: name, layer, job, home, storage, topics, starting interest, skill, fee, stats |
| `map_cambridge.json` | The map: districts, river, roads, landmarks, where you start |
| `layers.json` | Layers, including when each is free for reading groups |
| `perks.json`, `skill_tree.json`, `goals.json`, `tasks.json` | Perks and their effects, the skill tree, party goals and their rewards, assignable tasks |
| `refusal_lines.json` | What people say when they won't talk |
| `topics.json`, `skills.json` | The lists other files refer to by id |

After editing, press Play again. If a file has a typo, Godot's Output panel names the file and line.

## Tests

`godot --headless --path . -s tests/test_core.gd` checks the rules (recruiting odds, reading, fees, saving).

## Project layout

- `scripts/autoload/data.gd` loads the data files. `scripts/autoload/game.gd` holds the run: clock, money, members, saves.
- `scripts/world/` draws the map, the player and residents.
- `scripts/ui/` has the menus: conversation, books, party, settings, start.
