# Cabinet

An arcade of small games that run in a window with no network, and a way to have your coding agent make new ones.

- **Play**: games are web pages (HTML, CSS, JavaScript). They are served as `game://<folder>/`, with a content
  security policy that allows only the game's own files, and navigation and new windows are refused. The Flatpak has no
  network either. `CABINET_SCREENSHOT` and the probe in the checks below show what a game can and cannot reach.
- **Make**: *New Game* writes a `GAME.md` brief (the idea plus `data/GAME-RULES.md`) into a new folder in `~/Cabinet`
  and asks the desktop to open `oculus-agent://cabinet?dir=<folder>`. The Flatpak cannot start programs, so
  `oculus-agent --url` (a URL handler in the oculus-agent package) does it: it accepts only folders directly inside
  `~/Cabinet`, takes a Strata snapshot, then runs the default agent in that folder without asking. The agent that
  cannot run without asking (OpenCode) asks as usual.
- **Remix**: games that come with Cabinet (`data/games`) are never changed; the copy button copies one to `~/Cabinet` first.
- The Flatpak sees only `~/Cabinet`.

## Checking it off-screen

`CABINET_DIR` and `CABINET_DATA_DIR` replace `~/Cabinet` and the installed data; `CABINET_SCREENSHOT=<file>[,<seconds>[,<game>]]`
saves the window (running the game, if named) and quits. Under a nested sandbox set `WEBKIT_DISABLE_SANDBOX_THIS_IS_DANGEROUS=1`.

## Snapshot of a game

`com.oculusdesktop.Cabinet --snapshot ~/Cabinet/NAME FILE.png` loads that game as playing it would, saves a picture and
prints its console messages. The `oculus-make-game` agent skill runs it on an off-screen display.

## Not built yet

Game art on the cards, sound and score tracking, sharing a game as a file, and running a game in a Flatpak-free preview while
the agent is still writing it.
