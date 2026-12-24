# Trying the package in a real Mudlet

    python3 tools/pack.py
    tests/live/run.sh tests/live/first.txt 1440x900 night

`run.sh` makes a new profile, starts Mudlet with it and plays a script to it. Pictures and logs land in
`build/live/<script>-<size>-<day|night>/`. The words a script can use are at the top of `game.py`. It ends with 1 when
there was a Lua error. Only for macOS, as it uses `screencapture`.

| Script | Shows |
|---|---|
| `first.txt` | the frame in each mode |
| `map.txt` | the map in each place, a room it does not have, more exits than fit |
| `mapwindow.txt` | the map open in Mudlet's own window at the start |
| `video.txt` | a video from start to end, and what can happen during it |
| `videodrop.txt` | the connection drops during a video |
| `again.txt` | the same video asked for again, and one that repeats, while the player looks at the map |
| `moments.txt` | the banners |
| `stage2.txt` | what a script can do with a video: pause, go on, volume, stop |

Some scripts need files that are not in this repository. Put them in a folder and name it: `LIVE_FILES=/some/folder`.
The stand-in game serves them at `http://127.0.0.1:4178/files/`.

- `clip5.mp4` and `clip20.mp4`: test videos of 5 and 20 seconds, 1280x720, H.264 and AAC. A frame counter in the
  picture shows whether a video went on or began again.
- `bell.wav`: any short sound.
- `mudlet-mapper.xml`: the mapper that Mudlet installs for StickMUD, from `src/` of Mudlet's source.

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
| Can a script pause it? | Yes, `pauseVideos({ key = ... })`. The picture stands still, `sysMediaPaused` comes. |
| Can it go on? | Yes, with a second `playVideoFile` of the same name and key. It goes on where it was, and `sysMediaStarted` comes again. |
| Can its volume change without a new start? | Yes, with `playVideoFile` of the same name and key and another `volume`. The counter goes on and no event comes. The change in loudness was not checked by ear. |
| Can a script stop it? | Yes, `stopVideos({ key = ... })`. `sysMediaFinished` comes, as at the end. |

Worth knowing:

- Mudlet draws a video over every other widget, also over those raised above it. What has to be seen must not lie on
  the video, so it hides for a menu.
- After the end the label stays black until it is hidden.
- Mudlet shows the label itself when a video is asked for, before it is known whether the file plays.
