#!/bin/bash
# Plays a script to a real Mudlet with a new profile: run.sh SCRIPT [WxH] [day|night] [more for game.py]
# Pictures and logs land in build/live/<script>-<WxH>-<day|night>/. MUDLET names another Mudlet to run. LIVE_HOME names
# a folder for the profile: it is made there if it is not there yet, and stays for the next run.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
mudlet=${MUDLET:-/Applications/mudlet.app/Contents/MacOS/mudlet}
script=${1:?usage: run.sh SCRIPT [WxH] [day|night] [more for game.py]}
size=${2:-1280x748}
look=${3:-night}
port=4177
web=4178

[[ $size =~ ^[0-9]+x[0-9]+$ ]] || { echo "run.sh: '$size' is not a size such as 1280x748" >&2; exit 2; }
[[ $look == day || $look == night ]] || { echo "run.sh: '$look' is neither day nor night" >&2; exit 2; }
package="$repo/build/StickMUD.mpackage"
if [[ ! -e $package || -n $(find "$repo/src" "$repo/mfile" "$repo/tools/pack.py" -newer "$package") ]]; then
  echo "run.sh: the package is older than its source. Run: python3 tools/pack.py" >&2
  exit 2
fi

out="$repo/build/live/$(basename "${script%.*}")-$size-$look"
rm -rf "$out"
mkdir -p "$out"
scratch=${LIVE_HOME:-$(mktemp -d)}
game_pid=
mudlet_pid=

clean_up() {
  local pid
  for pid in $mudlet_pid $game_pid; do
    kill "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
  done
  [[ -n ${LIVE_HOME:-} ]] || rm -rf "$scratch"
}
trap clean_up EXIT
trap 'exit 130' INT TERM

[[ -d $scratch/.config ]] || python3 "$here/profile.py" "$scratch" "$port" "$look"
python3 "$here/game.py" --script "$script" --port "$port" --web "$web" --out "$out" --pid-file "$scratch/pid" "${@:4}" &
game_pid=$!

# Test mode keeps Mudlet away from the keychain, the crash reporter and package updates.
HOME="$scratch" XDG_CONFIG_HOME="$scratch/.config" MUDLET_TEST_MODE=1 \
  "$mudlet" --profile Test -qwindowgeometry "$size+20+40" >"$out/mudlet.log" 2>&1 &
mudlet_pid=$!
echo "$mudlet_pid" >"$scratch/pid"

wait "$game_pid" && result=0 || result=$?
game_pid=
exit "$result"
