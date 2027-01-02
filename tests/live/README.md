# Trying the package in a real Mudlet

    python3 tools/pack.py
    tests/live/run.sh tests/live/first.txt 1440x900 night

`run.sh` makes a new profile, starts Mudlet with it and plays a script to it. Pictures and logs land in
`build/live/<script>-<size>-<day|night>/`. The words a script can use are at the top of `game.py`. It ends with 1 when
there was a Lua error, or when something a script looks for is not there. Only for macOS, as it uses `screencapture`.

| Script | Shows |
|---|---|
| `everything.txt` | all panels and icons, and every example of a message in `fixtures.lua`, but for the sound, which is another one: what it says is found in its panel |
| `crowd.txt` | 60 players, 20 effects, 50 things carried and 50 in the room with 20 people, a party of 8, a long chat: nobody left out, nothing cut or covered. Also for 1000x700 |
| `empty.txt` | what the game sends when there is nothing, at the sign-in and after all was full |
| `reconnect.txt` | the connection drops in a fight and another character signs in: nothing of the first one stays |
| `signin.txt` | clicks while nobody is signed in, without a link, and after an install in mid-session: nothing goes to the game |
| `speed.txt` | how long the package's scripts and their calls to Mudlet take for an update of the vitals, with little data and with much, and what is done while nothing happens. Receiving and decoding the message and painting the window are not in it |
| `first.txt` | the frame in each mode |
| `readme.txt` | the scene of the pictures in the README, which are in `docs/`: "balanced" and "quiet" by night, "full" by day |
| `chat.txt` | each tab, times, text sizes, strange texts, a party that comes and goes, lines with a tag |
| `chatclick.txt` | real clicks on a name, "reply" and a tab, and typing after each |
| `room.txt` | the Room panel: a room not known yet, empty, with a shop and a bank, crowded, in the dark, when light returns, blind |
| `bag.txt` | the Bag panel: before the first list, empty, full, a container open, both questions, 60 things |
| `character.txt` | the Character panel: nothing known, a mage, what two guilds say of a member, a lowered stat, the daily incentive, all of it damaged, long words, large text |
| `effects.txt` | the Effects panel: none, each kind, an ability used again, a long cure, 40 that count down |
| `effectsrow.txt` | the strip with the effects on a row of their own: a fight, Quiet, 20 effects, and back to one row. Also for 1000x700, day and night |
| `skills.txt` | the Skills panel: the tree closed and open, gains, three real guild pages, one of them very long, 300 skills |
| `players.txt` | the Players panel: before the first list, 14 players, the filter, 100 players and how long each refresh takes, large text |
| `flair.txt` | flair as a whole, with invented players: none, the tiers 1 to 5 and 9, two with everything, and a supporter who does not show it. The list, each card, "Your flair", and the own row and card before and after the switch. Also for 1000x700, day and night |
| `flairlist.txt` | the Players panel with every kind of flair, a row that is pointed at, large text, the same players without any, and how long a list of 60 with everything takes |
| `cardflair.txt` | what players chose for their card: free parts, each scene and frame, the ninth tier, long words, large text, all of it taken back, and one's own card. Also for 1000x700 |
| `flairpanel.txt` | "Your flair" and Support: a game without flair, things tried on above the tier, wearing them, words that cannot go, the switch, a tier that ends, a block, the ninth tier, large text. Also for 1000x700 and 800x600 |
| `service.txt` | the supporter service: the list and cards before and after the game turns it on, "Your flair" that is read, tried on and saved there, the ten tiers in Support, the way back, and a service that is slow, refuses, fails or does not answer. Also for 1000x700 and 800x600, day and night |
| `themes.txt` | the ten themes in "Your flair": each new section, an edge and a crest on the preview in a narrow, a normal and a wide panel, that the choices have half of the room and stay where they are, every theme, "Play" and what keeps it from playing, the other look, large text also with only a scene and only an edge, the panel put away, a game that has no themes, all of it worn. Also for 1000x700 and 800x600, day and night |
| `finery.txt` | the edge and the crest around a card: standing still and moving, two themes mixed, one without the other, another player, the setting Movement, day and night, taken back, smaller windows with the card open, and the end. Only for 1440x900, day and night |
| `sweep.txt` | the theme that goes over a card once when it opens: how many steps and how long each takes, three moments of an "across" theme and of riptide, the other themes, a close in the middle, another player, a movement turned off, a click and typing under it, twenty openings, a smaller window. Only for 1440x900, day and night |
| `movement.txt` | sparks over a scene, a frame of flames, both and neither, on the card and in "Your flair", each in pictures half a second apart. Also for 1000x700 |
| `moving.txt` | the other scenes and frames that move, the light over a name on the card and in the list, and the setting that stops all of it. Also for 1000x700 |
| `card.txt` | the player card: before and after the game answers, everything on it, little on it, the own card, somebody gone, a creature, tells, one that is refused, one to somebody who left meanwhile, large text |
| `party.txt` | the Party panel: none, a party, somebody far and weak, a member who leaves, large text |
| `events.txt` | the Events panel: before the first message, none, two at once with a target and leaders, one that starts, one that is over, what is to come, a wrong clock, long names, large text, 50 leaders |
| `help.txt` | the Help panel: before the list, the categories, one open, the filter, nothing found, every page at once and how long that takes, large text |
| `sound.txt` | the Sound and Support panels: not signed in, each row, what presses send and leave behind, something that plays, narrow and with large text |
| `settings.txt` | the Settings panel: each page, the game's window matched in both themes and given back, panels turned off, the reset, narrow and with large text |
| `display.txt` | "Colors and gags": before the game's list of settings comes, each tab, the page of a message, a group, a link and a heading, changes that the game sends, large text. Also for 1000x700 and 800x600, day and night |
| `map.txt` | the map in each place, a room it does not have, more exits than fit |
| `mapwindow.txt` | the map open in Mudlet's own window at the start |
| `mapbutton.txt` | the Map button on Mudlet's toolbar while the GUI runs, in each layout |
| `mapbuttonfirst.txt` | that button pressed before the GUI is there |
| `mapgone.txt` | that button after an uninstall, and the map in the panel after an update and in the next GUI |
| `video.txt` | a video from start to end, and what can happen during it |
| `player.txt` | the player for StickMUD's own videos: each control, the larger window, the end, the next video, a stop by the game, a file that is not there, an update. The videos come from GitHub, nearly without sound. Also for 1000x700, day and night. While the screen is locked it ends with 1, as no video comes to its end then |
| `playergone.txt` | the interface updated and uninstalled while that player is open in the larger window |
| `videodrop.txt` | the connection drops during a video |
| `again.txt` | the same video asked for again, and one that repeats, while the player looks at the map |
| `videoplace.txt` | a video on screen while the layout changes, its menu, and what is saved |
| `videogone.txt` | the GUI stopped, updated and uninstalled during a video, which ends it |
| `moments.txt` | the banners |
| `upgrade.txt` | 134 with all its panels in use, the upgrade, an update, the uninstall, and a new sign-in after it |
| `upgradeonly.txt`, `restart.txt` | the upgrade, and the next start of Mudlet. Both with the same `LIVE_HOME` |
| `hand.txt` | the package installed from a file while Mudlet's starter interface is up, and uninstalled |
| `phone.txt` | 134's bar and ours in a Mudlet that is told it runs on a phone |
| `stage2.txt` | what a script can do with a video: pause, go on, volume, stop; and that it cannot with the game's |

While the screen is locked there are no pictures, so `shot` says so and the script goes on. A video then plays, but does
not come to its end.

`probe.lua` and `labels.lua` read the window back without a picture, for the words `see`, `inview`, `unseen`,
`nowhere`, `tidy` and `read`. `see` finds words anywhere in a panel, also where one would have to scroll to. `inview`
finds only what is in view before one scrolls, but does not notice when something else lies over it.

`labels.lua` gives every label with its place, and names what is cut or covered. Run by itself it leaves out Map, Watch,
Room, Bag and Chat; `tidy` looks at the one panel it is given.
`card.txt` is also for 800x600.

`left.lua` tells what is in Mudlet at that moment, for the scripts from `upgrade.txt` on: borders, widgets of ours and of
others, widgets that Mudlet still has though no script knows them, event handlers that were not there at its first look,
timers, files, and how often the line about a restart was printed.

The rig stands in for the supporter service too, with the tiers in `tests/service/tiers.json`. `service.txt` can also
play its first part with a service that runs on this computer. Its characters and tiers have to be there before, as the
top of the script says. The service's token for the game goes into `SUPPORTERS_GAME_TOKEN`:

    tests/live/run.sh tests/live/service.txt 1440x900 night --service http://127.0.0.1:<port>

`LIVE_HOME=/some/folder` keeps the profile there, and the next run with it starts from what this one saved.

`next.mpackage` is a copy of the package with a higher version in its `config.lua`, for an update of this version over
itself. `134.mpackage` comes from `python3 tools/pack.py --ref upstream/master -o build/134.mpackage`.

Some scripts need files that are not in this repository. Put them in a folder and name it: `LIVE_FILES=/some/folder`.
The stand-in game serves them at `http://127.0.0.1:4178/files/`.

- `clip5.mp4` and `clip20.mp4`: test videos of 5 and 20 seconds, 1280x720, H.264 and AAC. A frame counter in the
  picture shows whether a video went on or began again.
- `bell.wav`: any short sound. `everything.txt` needs it and `clip5.mp4`.
- `mudlet-mapper.xml`: the mapper that Mudlet installs for StickMUD, from `src/` of Mudlet's source.

`LIVE_INI=toolBarVisibility=2` shows Mudlet's toolbar, which the three scripts for its Map button need. The word `press`
clicks a point of the window, so those three are for 1440x900.

The word `point` takes the mouse to a row of a list, or to the heart or a mark in it, also while the window is behind
others. The real mouse stays where it is.

With that mapper `map.txt` ends with 1. For a room without a number, as in the wilderness, the mapper itself raises
errors (`mmp.centerRoominfo`, `mmp.speedwalking`), also after this package is uninstalled.

## Videos in Mudlet 5.1.2 on macOS

Tried on 23 December 2026 with `video.txt`, `videodrop.txt` and `stage2.txt`. Windows and Linux are still to be tried.

| Question | Answer |
|---|---|
| Does a video of the game play in the label `GUI.GameVideoLabel`? | Yes, H.264 with AAC, streamed. The label has to exist before the game asks; without it nothing plays and no event comes. |
| Does the panel come back at the end? | Yes. `sysMediaFinished` comes at the end, and the map is back 0.4 seconds later. |
| Does the sound go on when the label is hidden? | The video plays on: the counter had moved on when the label was shown again, and the end came on time. That the sound is heard meanwhile was not checked by ear. |
| And when the connection drops? | It plays on to its end. |
| And when the GUI goes: stopped, updated or uninstalled? | The GUI ends it with `purgeMediaCache()`, `sysMediaFinished` comes at once, and the game can ask for the same video again. Without that it would play on unseen to its end. |
| Can a script pause, stop or change a video **of the game**? | `pauseVideos`, `stopVideos` and `getPlayingVideos` know only the videos that a script started. `purgeMediaCache()` ends all that plays, sounds and music too, and deletes the media folder, so the GUI puts that folder aside for the call. The game can: `Client.Media.Stop` with the type and the key ends it, as `everything.txt` shows. `Client.Media.Pause` is only read in Mudlet's source, not tried. |

The rest is for a video that a script started with `playVideoFile`:

| Question | Answer |
|---|---|
| Can a script pause it? | Yes, `pauseVideos({ key = ... })`. The picture stands still, `sysMediaPaused` comes. |
| And right after a start or a skip? | The picture is black until about a second later, and stays black if the pause comes before that. 1.5 seconds were enough at each of five places. |
| Can it go on? | Yes, with a second `playVideoFile` of the same name and key. It goes on where it was, and `sysMediaStarted` comes again. |
| Can its volume change without a new start? | Yes, with `playVideoFile` of the same name and key and another `volume`. The counter goes on and no event comes. The change in loudness was not checked by ear. |
| Can a script stop it? | Yes, `stopVideos({ key = ... })`. `sysMediaFinished` comes, as at the end. |

Worth knowing:

- Mudlet draws a video over every other widget, also over those raised above it. What has to be seen must not lie on
  the video, so it hides for a menu.
- After the end the label stays black until it is hidden.
- A window of its own takes the keyboard when it opens, and a script cannot give it back: what is typed is lost until
  the player clicks the game.
- Mudlet shows the label itself when a video is asked for, before it is known whether the file plays.

## Mudlet's Map button

The button on Mudlet's toolbar, "Show map" in its menu and their shortcut show or hide the map that is in the main
window. When there is none they open a second window for it, which no script can see or close, and which takes the map
away from a panel that comes later. While the GUI runs they bring up our Map panel instead:
`setConfig("mapperButton", "scripted")` makes Mudlet raise `sysMapperButtonAction`. Mudlet forgets that with the
session, and the GUI sets it back when it stops.

Mudlet keeps the map that was in the panel until it is closed, so after an uninstall the button shows and hides that
one. The GUI leaves it hidden, in the upper right of the main window. `mapgone.txt` shows it.

A window that was opened before the GUI started stays. The panel then says so and offers "Bring it here". After that the
panel has the live map, and the window, if it is still open, stands still until the player closes it.
