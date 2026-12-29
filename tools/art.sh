#!/bin/bash
# Makes the shipped portraits and scenes from the website's drawings: art.sh [the website's .art folder]
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
art=${1:-$repo/../aoe-wordpress-theme/.art}
out="$repo/src/resources/art"
# The theme's paper_ink and paper. The website lays the drawings on the same paper.
sheet="#191a1d,#e6e4dc"
eyes=44

mkdir -p "$out/races" "$out/beasts" "$out/scenes"

portrait() {
  local drawing=$1 made=$2 x=$3 y=$4 height=$5 box
  local width=$((height * 208 / 232)) left top
  left=$((x - width / 2))
  top=$((y - height * eyes / 100))
  local erase=(-fill white)
  for box in "${@:6}"; do
    erase+=(-draw "rectangle ${box/-/ }")
  done
  # Some pieces reach beyond the drawing; that part is white, like the drawing's own margin.
  magick "$art/$drawing.png" "${erase[@]}" -background white \
    -extent "${width}x${height}$(printf '%+d%+d' "$left" "$top")" +repage \
    -colorspace Gray -filter Lanczos -resize '208x232!' -level '6%,94%' +dither -posterize 32 \
    +level-colors "$sheet" -strip -define png:exclude-chunks=date,time "PNG8:$out/$made.png"
}

# race, gender, middle of the face, height of the eyes, height of the piece to cut out, and boxes to leave blank: the
# giants' birds, which a cut close enough for the face would slice through
while read -r race gender x y height blank; do
  folder=races
  [[ $gender == female ]] && folder=races-female
  # shellcheck disable=SC2086
  portrait "$folder/$race" "races/$race-$gender" "$x" "$y" "$height" $blank </dev/null
done <<'PORTRAITS'
aasimar male 431 249 380
aasimar female 424 260 400
dark-elf male 400 268 500
dark-elf female 442 283 571
deep-gnome male 435 275 590
deep-gnome female 449 277 590
duergar male 461 237 500
duergar female 451 256 500
dwarf male 456 282 505
dwarf female 456 277 510
elf male 438 221 500
elf female 379 230 500
firbolg male 435 228 500
firbolg female 428 235 500
giant male 428 223 330 360,55-446,112 250,100-320,152 494,100-556,152 526,192-588,246
giant female 412 216 330 336,40-418,98 226,96-299,163 478,74-547,136 524,172-574,212
gnoll male 435 228 500
gnoll female 435 245 500
gnome male 440 264 500
gnome female 440 270 505
goblin male 433 298 560
goblin female 426 289 550
half-elf male 442 214 500
half-elf female 421 194 500
half-ogre male 447 221 500
half-ogre female 445 209 500
half-orc male 428 216 500
half-orc female 356 228 500
hobbit male 431 249 500
hobbit female 431 237 500
hobgoblin male 428 279 500
hobgoblin female 417 275 533
human male 435 221 500
human female 435 221 500
illithid male 435 212 500
illithid female 428 205 500
ogre male 465 223 500
ogre female 424 214 500
orc male 451 214 500
orc female 470 230 500
tiefling male 426 296 545
tiefling female 426 296 617
troll male 475 223 500
troll female 470 207 500
PORTRAITS

# The shapes a druid can take, one portrait each: the shape, and then as above. tools/beasts.json has the words they
# were drawn from. Where the eyes sit high in the drawing, the height given is a point below them, so that less of the
# piece stays empty.
while read -r beast x y height; do
  portrait "beasts/$beast" "beasts/$beast" "$x" "$y" "$height" </dev/null
done <<'BEASTS'
ancient-stag 411 397 790
ape 432 271 560
bear 440 230 600
boar 457 260 580
crocodile 490 203 560
dire-boar 457 263 600
dire-wolf 470 252 620
eagle 420 215 560
elk 404 364 740
flame-fox 395 372 768
frost-stag 410 384 760
great-bear 411 190 520
griffinkin 420 271 680
hawk 386 150 440
lynx 410 282 600
otter 475 216 520
owl 373 208 520
panther 454 249 600
primal-wyrmkin 348 268 620
shadow-cat 430 260 640
stag 378 347 700
stone-tortoise 565 262 320
thunder-hawk 432 303 700
wolf 408 278 640
world-tree-owl 389 282 450
BEASTS

# The drawings carry a printed frame and a scribbled signature, so the margin goes, as on the website.
for realm in fire water earth wind spirit; do
  top=76
  # Higher up, or the balloon loses its crown.
  [[ $realm == wind ]] && top=48
  magick "$art/kingdoms/$realm.png" -crop "990x486+80+$top" +repage -colorspace Gray -resize 860x -level '4%,96%' \
    +level-colors "$sheet" -strip -quality 82 "$out/scenes/$realm.jpg"
done
