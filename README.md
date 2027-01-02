# The StickMUD GUI for Mudlet

Panels, gauges, a map and chat tabs for playing [StickMUD](https://www.stickmud.com) in
[Mudlet](https://www.mudlet.org).

![The Balanced layout by night: the game at the left, the map and the chat beside it, and your health below](docs/balanced.png)

## What it shows

- **A strip at the bottom:** your health, spell and fatigue points, your enemy, and the effects on you with the time
  they have left.
- **Panels beside the game:** Map, Room, Bag, Chat, Character, Effects, Skills, Players, Party and Events. A video that
  the game plays shows in a panel named Watch.
- **StickMUD's videos:** type `videos` in the game for the list. One plays in Watch, where you can pause it, skip and
  open it in a larger window. That window takes the keyboard when it opens, so click the game before you type.
- **Icons at the right edge:** a click opens a panel. The speaker turns the sound on and off, and a right-click on it
  shows more.
- **A card for each player:** click a name to see who that is and to send a tell.
- **Your flair:** choose how your own name and card look to others.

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

## Talking in the Chat panel

- **To answer a line**, click `reply` at its end. The start of your answer is then in the command line, and you write
  the rest. Only a line you can answer has a `reply`, and it works for an hour.
- **To say something new on a channel**, click its sign in a line, such as `{CHAT}`. Most channels have it at the start
  of the line, and some after the name. You can click it only on a channel you can talk on.

## The player card

Click a player's name in the Chat, Room, Players or Party panel, and their card opens. It tells you their level, race,
guild and clan and what they are known for, and you can send them a tell from it.

How a card looks is up to its player. It can have a few words of their own and a color they chose. The card of a
supporter can also have a frame, a scene and a heart, and with the higher tiers a living edge, a crest at its top and a
sweep that goes over it when it opens. On your own card, "Your flair" lets you choose how yours looks.

## Colors and gags

Type `gui colors`, or open Settings and press "Colors and gags". There you see each kind of message in the color it has
now. Click a name to change its color and effects, or use the switch beside it to hide those messages. "All of Combat"
changes every message about a fight at once, and "Undo" takes back your last change. Channels, links and headings have
their own tabs. Each click sends the same command you could type, so `colors` and `gag` in the game do the same.

The brackets around a channel's name can have a color of their own, under "Channel brackets". The Chat panel draws each
channel's tag in the colors you chose. A color that is hard to read on the panel is drawn a little lighter or darker.

## Your flair

Click your own name and press "Your flair". Or click the heart at the right edge of the window and press "Try it on".

The color of your card and up to 32 characters of your own words are free for everyone. The rest comes with a tier of
support for StickMUD, and each tier includes the ones before it:

| Tier | What it adds |
|---|---|
| **Exceptional** | A gold name, and a heart beside it. |
| **Phenomenal** | A banner on your row in the player list. |
| **Extraordinary** | A frame around your portrait. |
| **Well-renowned** | Four more colors for your name, and a scene on your card. |
| **Fabled** | Movement on your card, and a light that goes over your name. |
| **Legendary** | A gold edge around your card. |
| **Mythical** | A living edge around your card, in one of ten themes. |
| **Unearthly** | A crest on your card, and a name in several colors. |
| **God-like** | A sweep across your card when it opens. |

- **You can try on everything first**, without a tier. Only you see it, and it looks as it would to others. "Play"
  shows you the sweep.
- **"Movement" is a choice too.** With "Moving", your scene, frame and edge move, a light goes over your name, and your
  sweep plays. With "Still", they stand still, and there is no light and no sweep.
- **No other player sees that you support StickMUD until you say so.** Turn on "Show that I support StickMUD" for that.
  Until then other players see neither your tier nor anything that comes with it. Only StickMUD's staff can see it. Each
  of your characters decides this for itself.
- **Flair is only for looks.** It changes how you look to others and nothing else.
- **When a tier ends**, others stop seeing what came with it. Your choices are kept for when it is back.

To get a tier, support StickMUD on [Patreon](https://www.patreon.com/stickmud) or
[Ko-fi](https://ko-fi.com/stickmud). Then the game has to know that it is you:

- **With Discord:** link your Discord account on Patreon first, or connect it on Ko-fi and claim your role. Either gives
  you a supporter role on our Discord server. Then type `link discord` in the game once, and `link share yes`. Our
  supporter service goes by that role, and looks every 6 hours.
- **Without Discord:** ask an admin in the game. They can set your tier by hand.

## Making it yours

- **Settings** has the layout, the width of the column, day or night, the accent color, and which panels show. The
  game's channels and sounds are there too.
- **"Effects on their own row" in Settings** makes the strip at the bottom taller and puts your effects and cooldowns
  under the gauges, so that more of them fit.
- **"Movement" in Settings** is for what moves on players' cards: the pictures and the edges, the light that goes over
  names, and the sweep when a card opens. Turn it off to keep all of it still. It only changes what you see yourself.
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

### The pictures in the web client

[The web client](https://github.com/StickMUD/StickMUDWebClient) carries this package without the pictures in
`src/resources/art`, so that players wait less before the game begins. It keeps them on its own site, and
`Core_Art.lua` downloads each one when it is first to be shown. So ask `art.have(path)` before you use a picture of that
folder in a new way. `parts.style` and `parts.movie` do so already. `tests/test_art.lua` runs the package without them.

### How a feature reaches every client

StickMUD has this interface, which the web client on play.stickmud.com runs too, and
[one for MudForge](https://github.com/StickMUD/StickMUDMudForgeGUI). Each uses the best that its client offers.
[What each client has](https://github.com/StickMUD/StickMUDMudForgeGUI/blob/main/docs/features.md) lists their features
side by side.

1. The game and the supporter service come first. What they add must not break a client that doesn't know it.
2. Plan for every client at once: it gets the feature, serves the same need in its own way, can't have it, or gets it
   later. That one client can't have it is never a reason to leave it out of the others.
3. The shared part goes into this repository, with its tests and a line in `features.json`.
4. Copy it to MudForge's repository in the same piece of work, also when MudForge doesn't show it yet. Its tests then
   ask for an answer in the `features.json` there. Once it is merged, start the workflow "Compare MudForge's copy of
   the shared scripts" here by hand, and it closes the issue about the copy.
5. Each client is released when it is ready.
6. play.stickmud.com moves to the new version of this interface with a release of its own.
7. `help flair` in the game, and other pages that name clients, change once players have the release.

MudForge's `tools/sync.py` names the scripts that it copies. They run there as they are, so they use only what Lua 5.1
and both clients have: no `setmetatable`, `getmetatable`, `loadstring`, `coroutine` or `goto`. After each push to
`master`, GitHub compares the copy, and keeps an issue open here while it is behind.

### If you write scripts of your own

- While the GUI runs it uses `setProfileStyleSheet`, which holds one style sheet for the whole profile. One that your
  own script set is replaced, and an uninstall leaves it empty.
- `sysDataSendRequest` comes twice for each button whose command you see in the game window: first with the command,
  which the GUI stops, and then with a backslash before it, which goes to the game.
- The GUI asks `supporters.stickmud.com` how players look, once the game tells it to. It sends nothing there but the ids
  of characters, and in "Your flair" what you change there with a short-lived pass from the game.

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

The race portraits, the realm scenes, the frames, the banners, the moving pictures and the themes belong to
StickMUD Entertainment, LLC, and are not under the MIT License. The fonts are under the SIL Open Font License 1.1.
[CREDITS.md](CREDITS.md) has the details.
