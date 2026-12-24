# The StickMUD GUI for Mudlet

Panels, gauges, a map and chat tabs for playing [StickMUD](https://www.stickmud.com) in
[Mudlet](https://www.mudlet.org).

![The Balanced layout by night: the game at the left, the map and the chat beside it, and your health below](docs/balanced.png)

## What it shows

- **A strip at the bottom:** your health, spell and fatigue points, your enemy, and the effects on you with the time
  they have left.
- **Panels beside the game:** Map, Room, Bag, Chat, Character, Effects, Skills, Players, Party and Events. A video that
  the game plays shows in a panel named Watch.
- **Icons at the right edge:** a click opens a panel. The speaker turns the sound on and off, and a right-click on it
  shows more.
- **A card for each player:** click a name to see who that is and to send a tell.

## Installing it

Connect to StickMUD with Mudlet 5.1.2 or newer. The game offers the GUI, and Mudlet installs it and keeps it up to date.

If nothing happens, open Mudlet's settings, go to "Privacy and security", and turn on "Allow server to install script
packages". Or install it by hand:

1. Download `StickMUD.mpackage` from the
   [newest release](https://github.com/StickMUD/StickMUDMudletGUI/releases/latest).
2. In Mudlet, open the Package Manager, press "Install from file" and choose that file.

To remove it, first turn off "Allow server to install script packages" on that same page of the settings, or Mudlet
installs it again the next time the game offers it. Then choose StickMUD in the Package Manager and press "Remove".

## The three layouts

| Layout | What you see |
|---|---|
| **Quiet** | The game has almost the whole window. An icon opens its panel over the game. |
| **Balanced** | One column of panels stands beside the game. This is how it starts. |
| **Full** | Two columns of panels stand beside the game. |

![The Quiet layout by night: the game has almost the whole window](docs/quiet.png)

![The Full layout by day: two columns of panels beside the game](docs/full.png)

Change the layout with a click on the mark at the top right, in Settings, or by typing `gui layout quiet`,
`gui layout balanced` or `gui layout full`. The game's text always keeps room for 80 letters on a line beside the
columns. When the window is too small for that, you get the next smaller layout until there is room again.

## Making it yours

- **Settings** has the layout, the width of the column, day or night, the accent color, and which panels show. The
  game's channels and sounds are there too.
- **Each panel's menu**, the three dots at its top right, moves the panel to another place, makes its text smaller or
  larger, or hides it.
- **To start over**, press "Reset the layout" in Settings. Your channels and sounds stay as they are.

## Help

Ask on [Discord](https://discord.gg/BduazjAKxR), or tell us about a problem in the
[issues](https://github.com/StickMUD/StickMUDMudletGUI/issues).

## Changing the code

The scripts are in `src/scripts/StickMUD`, and Mudlet loads them in the order of `scripts.json` there. They are written
in Lua 5.1 with Mudlet's Geyser.

Run the tests with Lua 5.1. They need no Mudlet, and GitHub runs them for each pull request:

```
lua5.1 tests/run.lua
```

Build `build/StickMUD.mpackage` with Python 3:

```
python3 tools/pack.py
```

[tests/live/README.md](tests/live/README.md) tells how to try the package in a real Mudlet with a stand-in for the game.

### If you write scripts of your own

- While the GUI runs it uses `setProfileStyleSheet`, which holds one style sheet for the whole profile. One that your
  own script set is replaced, and an uninstall leaves it empty.
- `sysDataSendRequest` comes twice for each button whose command you see in the game window: first with the command,
  which the GUI stops, and then with a backslash before it, which goes to the game.

### Releasing

1. Raise the version in `mfile`.
2. Merge to `master`. GitHub then runs the tests, builds the package with
   [Muddler](https://github.com/demonnic/muddler), compares it with the source and publishes the release. A failed test,
   check or upload stops it with an error. After a failed upload the run can be repeated.
   A version that is released already is never replaced: GitHub then only warns that the version has to be raised. The
   text of the release page is in `.github/workflows/release.yml`.
3. Set `GMCP_VALUE_CLIENT_GUI_VERSION` in the game's `gmcp_defs.h` to the same version, so that the game offers it.

## License

The code is under the [MIT License](LICENSE), and so are the icons, with the mark and the signs of the five realms.

The race portraits and the realm scenes belong to StickMUD Entertainment, LLC, and are not under the MIT License. The
fonts are under the SIL Open Font License 1.1. [CREDITS.md](CREDITS.md) has the details.
