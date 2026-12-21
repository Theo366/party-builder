# Party Builder

A mobile game about building a communist party from nothing, one conversation at a time.
Design doc: https://claude.ai/artifact/Q129ognchbLwHuUVhD5LoS

## Run it on your Mac

1. Download **Godot 4.8** (the standard version, not .NET) from https://godotengine.org/download/macos/ and drag it into Applications.
2. Open Godot, click **Import**, choose this folder's `project.godot`, then **Import & Edit**.
3. Press the **Play** button (top right, or Cmd+B). The game opens in a phone-sized window.

Click on the map to walk. Click a person to walk up and talk to them. The menu buttons are bottom right.

## What works so far (milestones 1 to 4)

- Simplified central Cambridge with districts, roads, the river and landmarks.
- 30 residents (students and young service workers) wandering their districts.
- Tap to walk, or an on-screen joystick (Settings). Starting perks, including the bike.
- Conversations: 3 questions, real arguments, interest goes up or down, then a roll to join.
- Books: reading takes in-game hours, raises your stats and unlocks new arguments.
- A real-time clock (144 seconds a day) that stops whenever a menu is open, monthly fees, autosave.
- Reading groups (Organise menu): comrades who haven't studied a book you've read gain its stats. One a day.
- Postering (Organise menu): a comrade with poster design makes a poster on a topic, you print copies (money and storage limit how many), then tap an area on the map. Daytime postering risks a £50 police fine. Posters raise interest among nearby residents, more if it's their topic, and get torn down over the following days, faster in busy or hostile districts.
- Settings has a test speed (1x, 5x, 20x) for playtesting.

## Where to edit content (no code needed)

Everything lives in `data/`, as plain text JSON files. Open them in any text editor.

| File | What it holds |
| --- | --- |
| `config.json` | Numbers: day length, start money, walking speed, how strongly answers move people, all postering numbers (costs, fines, tear-down chances) |
| `books.json` | Books: title, author, reading time, stat gains, plain-language summary |
| `questions.json` | Conversation questions and answers. `quality` runs from -1 (bad) to 1 (perfect); `requires_book` hides an answer until that book is read |
| `residents.json` | Every resident: name, layer, job, home, storage, topics, starting interest, skill, fee, stats |
| `map_cambridge.json` | The map: districts, river, roads, landmarks, where you start |
| `layers.json`, `topics.json`, `skills.json`, `perks.json` | The lists those files refer to by id |

After editing, press Play again. If a file has a typo, Godot's Output panel names the file and line.

## Tests

`godot --headless --path . -s tests/test_core.gd` checks the rules (recruiting odds, reading, fees, saving).

## Project layout

- `scripts/autoload/data.gd` loads the data files. `scripts/autoload/game.gd` holds the run: clock, money, members, saves.
- `scripts/world/` draws the map, the player and residents.
- `scripts/ui/` has the menus: conversation, books, party, settings, start.
