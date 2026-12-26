// The drawings of the themes. tools/theme_art.py puts them into a page, with INK and with three COLORS for each theme,
// and a browser turns that page into pictures.
// Sizes are those of the design's sketch: 1 here is 1.25 points on the card. "now" goes from 0 to 1 in one loop.
const GOLD = "#dfb250", SCALE = 1.25;

let seed = 1, now = 0;
const random = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
const between = (a, b) => a + (b - a) * random();
// Numbers next to each other must not give pieces that look alike.
const sow = (number) => {
  seed = Math.imul(number + 1, 0x9e3779b1);
  seed = Math.imul(seed ^ (seed >>> 15), 0x2c1b3c6d);
  seed = ((seed ^ (seed >>> 13)) >>> 0) % 2147483646 + 1;
};

// ---- What moves -----------------------------------------------------------------------------------------------------

// A whole number of turns in a loop, so that every piece is back where it began when the loop ends.
const swing = (turns = 1 + Math.floor(random() * 2), start = random()) =>
  (1 - Math.cos(2 * Math.PI * (turns * now + start))) / 2;

const style = (origin, transform) => `style="transform-box:fill-box;transform-origin:${origin};transform:${transform}"`;

const licking = () => {
  const high = swing();
  return style("50% 100%", `scale(1,${0.72 + 0.4 * high}) skewX(${11 * high - 5}deg)`);
};

// Only its size changes: a GIF has nothing between there and not there.
const twinkling = () => style("50% 50%", `scale(${0.3 + 0.7 * swing()})`);

const glowing = () => `opacity="${0.45 + 0.55 * swing()}"`;

// ---- Shapes ---------------------------------------------------------------------------------------------------------

const shape = (d, fill, width = 1.8, more = "") =>
  `<path d="${d}" fill="${fill}" stroke="${INK}" stroke-width="${width}" stroke-linejoin="round" ${more}/>`;
const plain = (d, fill, more = "") => `<path d="${d}" fill="${fill}" ${more}/>`;
const line = (d, color, width = 1.2) =>
  `<path d="${d}" fill="none" stroke="${color}" stroke-width="${width}" stroke-linecap="round"/>`;
const tube = (d, color, width) => line(d, INK, width + 3.4) + line(d, color, width);
const ball = (x, y, r, fill, width = 1.4) =>
  `<circle cx="${x}" cy="${y}" r="${r}" fill="${fill}" stroke="${INK}" stroke-width="${width}"/>`;
const dot = (x, y, r, fill, more = "") => `<circle cx="${x}" cy="${y}" r="${r}" fill="${fill}" ${more}/>`;
const at = (transform, what) => `<g transform="${transform}">${what}</g>`;
const moving = (how, what) => `<g ${how}>${what}</g>`;
const both = (half) => half + at("scale(-1,1)", half);

// ---- The edge -------------------------------------------------------------------------------------------------------

// One piece each: it stands on 0,0 and points up. n counts along the edge. side is t, b, l or r. Where pieces lean two
// ways, the first and the last of a tile lean inward, so that none is cut where the edge ends.
const EDGE = {
  wildfire(c, n, side) {
    const h = side == "t" ? between(20, 44) : side == "b" ? between(12, 23) : between(12, 26);
    const w = between(8, 12), b = between(-7, 7);
    const flame = (w, h, b) => `M${-w},4 C${-w},${-h * 0.35} ${b - 3},${-h * 0.5} ${b},${-h}
      C${b + 4},${-h * 0.55} ${w},${-h * 0.4} ${w},4Z`;
    const heart = style("50% 100%", `scale(1,${0.75 + 0.35 * swing()})`);
    return moving(licking(), shape(flame(w, h, b), c[0], 1.6) + plain(flame(w * 0.5, h * 0.55, b * 0.5), c[1], heart));
  },
  riptide(c, n, side) {
    const wave = "M-13,5 C-12,-12 -4,-21 8,-19 C16,-17 16,-7 9,-7 C5,-7 4,-11 7,-12 C0,-13 -1,-3 11,5Z";
    return at(`scale(${side == "t" ? 1.15 : 0.75})`, moving(licking(), shape(wave, c[0], 1.6)
      + line("M-9,3 C-8,-9 -2,-15 6,-15", c[1], 1.8))
      + dot(between(8, 14), between(-28, -20), 2, c[1], `stroke="${INK}" stroke-width="0.8" ${twinkling()}`));
  },
  wildwood(c, n, side) {
    const size = side == "t" ? 1.1 : 0.85, twig = "M-14,1 Q0,-7 14,1";
    const leaf = () => moving(licking(), shape("M4,-3 C3,-15 12,-21 21,-22 C21,-11 15,-3 4,-3Z", c[n % 2 ? 0 : 1], 1.4)
      + line("M6,-5 L17,-18", c[2], 1));
    return at(`scale(${n % 2 ? -size : size},${size})`, tube(twig, c[2], 2.6)
      + shape("M-3,-3 L1,-13 L4,-2Z", c[1], 1) + (n % 3 ? leaf() : ball(9, -9, 3.6, "#c5402f", 1.2)));
  },
  gale(c, n, side) {
    const h = side == "t" ? between(24, 34) : between(15, 21);
    const lean = side == "l" ? -32 : side == "r" ? 32 : n % 2 ? -18 : 18;
    const feather = `M0,4 C-8,${-h * 0.3} -7,${-h * 0.8} 1,${-h} C8,${-h * 0.75} 7,${-h * 0.25} 0,4Z`;
    return at(`rotate(${lean})`, moving(licking(), shape(feather, c[n % 2 ? 0 : 1], 1.4)
      + line(`M0,3 L1,${5 - h}`, c[2], 1)));
  },
  starfall(c, n, side) {
    const h = side == "t" ? (n % 2 ? 34 : 17) : side == "b" ? (n % 2 ? 18 : 10) : n % 2 ? 22 : 11;
    // No wider than its step, so that none is cut where an edge ends.
    const star = "M0,-7 L1.5,-1.5 L5.8,0 L1.5,1.5 L0,7 L-1.5,1.5 L-5.8,0 L-1.5,-1.5Z";
    return shape(`M-4,4 L0,${-h} L4,4Z`, c[n % 2 ? 1 : 0], 1.2)
      + (n % 2 ? at(`translate(0,${-h - 6})`, shape(star, c[1], 0.9, twinkling())) : "");
  },
  winter(c, n, side) {
    const h = side == "b" ? between(13, 31) : side == "t" ? between(12, 30) : between(8, 17), w = between(5, 8);
    return shape(`M${-w},4 L${-w * 0.5},${-h * 0.6} L0,${-h} L${w * 0.6},${-h * 0.5} L${w},4Z`, c[0], 1.4)
      + plain(`M${-w * 0.6},3 L${-w * 0.35},${-h * 0.55} L0,${2 - h} L0,3Z`, c[1], glowing());
  },
  warlord(c, n, side) {
    const h = side == "t" ? (n % 2 ? 34 : 22) : n % 2 ? 20 : 13, shaft = `M0,4 V${-h * 0.5}`;
    return line(shaft, INK, 5) + line(shaft, c[2], 2.6)
      + shape(`M0,${-h} L5.2,${-h * 0.52} L0,${-h * 0.3} L-5.2,${-h * 0.52}Z`, c[n % 2 ? 1 : 0], 1.4)
      + line(`M0,${2 - h} V${-h * 0.36}`, INK, 0.9)
      + at(`translate(0,${-h * 0.6})`, plain("M-3.4,1 L0,-5 L0,3Z", "#f3f5f7", twinkling()));
  },
  bones(c, n, side) {
    const h = side == "t" ? between(17, 29) : between(11, 18);
    const fang = `M-6,4 C-8,${-h * 0.5} -2,${-h * 0.9} 7,${-h} C3,${-h * 0.6} 5,${-h * 0.3} 6,4Z`;
    return at(`scale(${n % 2 ? -1 : 1},1)`, moving(style("50% 100%", `scale(1,${0.86 + 0.2 * swing()})`),
      shape(fang, c[0], 1.5) + line(`M-3,2 C-4,${-h * 0.4} -1,${-h * 0.65} 2,${-h * 0.8}`, c[1], 1.6)));
  },
  clockwork(c, n, side) {
    const size = side == "t" ? between(9, 14) : between(6, 10), teeth = 8;
    let d = "";
    for (let i = 0; i < teeth * 2; i++) {
      const turn = i * Math.PI / teeth, r = i % 2 ? size : size * 1.3;
      d += [-0.13, 0.13].map((off) => `L${Math.cos(turn + off) * r},${Math.sin(turn + off) * r}`).join(" ");
    }
    // One tooth further a wheel looks as it did.
    const turned = `transform="rotate(${(n % 2 ? 360 : -360) / teeth * now})"`;
    return at("translate(0,-3)", shape(`M${d.slice(1)}Z`, c[n % 2 ? 0 : 1], 1.4, turned)
      + ball(0, 0, size * 0.42, c[2], 1));
  },
  harlequin(c, n, side) {
    return at(`scale(${side == "t" ? 1 : 0.8})`, moving(licking(),
      shape("M-10,4 L0,-22 L10,4Z", c[n % 3], 1.4) + ball(0, -23, 3.4, c[1], 1.1)));
  },
};

// How far apart the pieces stand, in points. Six or a multiple of it, so that every color and shape comes round.
const TILE = 120;
const STEP = { wildfire: 12, riptide: 20, wildwood: 20, clockwork: 20, harlequin: 20 };
const SIDES = { top: [0, "t"], right: [90, "r"], bottom: [180, "b"], left: [-90, "l"] };
const OUT = { t: 65, b: 42, l: 50, r: 50 };

function view(width, height, left, top, what, x, y, size = SCALE) {
  return `<svg style="left:${x}px;top:${y}px" width="${width}" height="${height}"
    viewBox="${[left, top, width, height].map((v) => v / size).join(" ")}">${what}</svg>`;
}

// What sticks out at one end of a tile comes in at the other, over or under its neighbors as anywhere else.
function tile(theme, name, x, y) {
  const [angle, side] = SIDES[name], step = STEP[theme] || 15, count = TILE / step, beyond = Math.ceil(40 / step);
  let what = "";
  for (let i = -beyond; i < count + beyond; i++) {
    const n = (i + count) % count;
    sow(1 + n + 40 * "tblr".indexOf(side));
    what += at(`translate(${(i + 0.5) * step / SCALE},0)`, EDGE[theme](COLORS[theme], n, side));
  }
  const upright = angle % 180 != 0;
  // Along the edge a tile goes to the right at the top, down at the right, to the left at the bottom, up at the left.
  const [left, top] = { t: [0, -OUT.t], r: [0, 0], b: [-TILE, 0], l: [-OUT.l, -TILE] }[side];
  return view(upright ? OUT[side] : TILE, upright ? TILE : OUT[side], left, top, at(`rotate(${angle})`, what), x, y);
}

// How far a corner reaches over the ends of the two edges, which are cut anywhere.
const INNER = 40;
const CORNERS = { "top-left": ["l", "t", "t"], "top-right": ["t", "t", "r"], "bottom-right": ["r", "b", "b"],
  "bottom-left": ["b", "b", "l"] };
// The pieces at a corner: how they lean, how large they are, and how far inside they stand, so that no foot shows. Then
// n for each, and the side whose size the one at the corner itself has. The last lies on top.
const FAN = [[-72, 1, 3], [-18, 1, 3], [-45, 1.2, 6]];
const FANS = {
  wildfire: [FAN, [1, 2, 3]],
  gale: [FAN, [2, 2, 1]],
  starfall: [FAN, [2, 2, 1]],
  winter: [FAN, [1, 2, 3]],
  warlord: [[[-74, 0.9, 3], [-16, 0.9, 3], [-45, 1.2, 4]], [2, 2, 1]],
  bones: [FAN, [1, 2, 1]],
  riptide: [[[-90, 1, 12], [0, 1, 12], [-45, 1.35, 10]], [1, 1, 1], "t"],
  wildwood: [[[-90, 1, 5], [0, 1, 5], [-45, 1.2, 12]], [3, 3, 1]],
  clockwork: [[[-45, 1.45, 1]], [1]],
  harlequin: [[[-45, 1.35, 7]], [1]],
};

function corner(theme, name, x, y) {
  const number = Object.keys(CORNERS).indexOf(name), sides = CORNERS[name];
  const [fan, kinds, middle = sides[1]] = FANS[theme];
  const what = fan.map(([lean, size, inside], i) => {
    sow(200 + i + 10 * number);
    const place = lean == -90 ? `0,${inside}` : lean == 0 ? `${inside},0` : `${inside},${inside}`;
    return at(`translate(${place}) rotate(${lean}) scale(${size})`,
      EDGE[theme](COLORS[theme], kinds[i], lean < -45 ? sides[0] : lean == -45 ? middle : sides[2]));
  }).join("");
  const upper = name.startsWith("top"), lefty = name.endsWith("left"), high = upper ? OUT.t : OUT.b;
  const [left, top] = [lefty ? -OUT.l : -INNER, upper ? -high : -INNER];
  // Nothing lies over the card itself.
  const card = `M-99,-99 H99 V99 H-99Z M0,0 ${lefty ? "H99" : "H-99"} ${upper ? "V99" : "V-99"} H0Z`;
  return view(OUT.l + INNER, high + INNER, left, top, `<clipPath id="${name}"><path d="${card}" clip-rule="evenodd"/>
    </clipPath><g clip-path="url(#${name})">${at(`rotate(${90 * number})`, what)}</g>`, x, y);
}

// ---- The crest ------------------------------------------------------------------------------------------------------

const CREST = {
  wildfire(c) {
    const wing = shape(`M16,-14 C40,-46 82,-60 120,-40 C106,-35 100,-26 99,-12 C88,-20 77,-17 71,-4 C61,-13 50,-11 43,2
      C36,-6 26,-8 14,-4Z`, c[2])
      + line("M20,-14 C48,-38 82,-48 112,-39 M22,-13 C46,-28 72,-30 96,-17 M22,-11 C40,-20 56,-20 70,-9", c[0], 2);
    const horn = shape("M9,-46 C22,-62 44,-62 56,-88 C62,-60 44,-42 22,-34Z", c[1])
      + line("M20,-46 l5,6 M31,-53 l5,7 M42,-61 l5,6", INK);
    return both(wing + horn) + both(shape("M0,-52 L13,-42 L24,-28 L19,-15 L12,-7 L10,8 L0,15Z", c[0]))
      + both(line("M4,-44 L4,-20 M9,-39 L10,-26 M3,2 L7,-2", INK) + plain("M6,-24 L18,-30 L14,-20Z", c[1]));
  },
  riptide(c) {
    const trident = shape(`M-3,10 L-3,-44 L-20,-40 L-20,-62 L-26,-58 L-19,-80 L-12,-58 L-14,-61 L-14,-48 L-3,-52 L-3,-76
      L-8,-72 L0,-96 L8,-72 L3,-76 L3,-52 L14,-48 L14,-61 L12,-58 L19,-80 L26,-58 L20,-62 L20,-40 L3,-44 L3,10Z`, GOLD);
    const serpent = tube("M66,4 C74,-20 92,-20 100,4", c[0], 9) + tube("M22,4 C34,-26 62,-26 72,4", c[0], 11)
      + tube("M10,-6 C40,-6 50,-26 38,-38 C24,-52 34,-72 54,-66", c[0], 11)
      + line("M16,-7 C38,-9 45,-25 34,-37 C22,-52 33,-70 50,-66", c[1], 2)
      + shape("M48,-74 C62,-80 76,-72 84,-62 L68,-62 L78,-54 C66,-52 54,-54 47,-60Z", c[0]) + dot(62, -69, 2.6, c[1])
      + shape("M47,-72 L38,-88 L55,-78Z", c[1], 1.3);
    return trident + both(serpent);
  },
  wildwood(c) {
    const horn = "#c9a56b";
    const side = tube("M9,-24 C24,-44 56,-36 66,-76", horn, 6) + tube("M27,-39 C28,-50 22,-58 24,-70", horn, 4.4)
      + tube("M46,-45 C46,-58 42,-66 48,-82", horn, 4.4) + tube("M60,-58 C70,-62 78,-62 88,-74", horn, 4)
      + shape("M12,6 C30,-16 54,-16 74,-4 C56,8 32,12 12,6Z", c[0]) + line("M16,4 C34,-6 52,-8 68,-4", c[2], 1.5)
      + shape("M50,2 C64,-16 88,-20 106,-12 C94,2 70,8 50,2Z", c[1]) + line("M54,1 C70,-8 86,-11 100,-11", c[2], 1.5)
      + shape("M9,-24 C18,-34 30,-32 34,-24 C26,-18 16,-17 9,-18Z", "#a98352");
    return both(side) + both(shape("M0,-32 L10,-29 L16,-18 L9,-7 L7,9 L0,14Z", "#d9c295"))
      + both(line("M3,8 L6,5", INK, 2) + plain("M6,-19 L13,-21 L11,-14Z", c[1]))
      + shape("M0,-30 L4,-22 L0,-14 L-4,-22Z", c[1], 1.2);
  },
  gale(c) {
    const long = [[88, 104], [74, 104], [60, 98], [46, 88], [32, 72]].map(([turn, l], i) =>
      at(`translate(8,-6) rotate(${turn})`, shape(`M0,0 C-11,${-l * 0.3} -9,${-l * 0.85} 0,${-l}
        C9,${-l * 0.8} 11,${-l * 0.3} 0,0Z`, c[i % 2 ? 0 : 1]) + line(`M0,-8 V${12 - l}`, c[2])));
    const short = [[84, 56], [66, 54], [46, 48]].map(([turn, l]) =>
      at(`translate(6,-6) rotate(${turn})`, shape(`M0,0 C-9,${-l * 0.3} -7,${-l * 0.85} 0,${-l}
        C7,${-l * 0.8} 9,${-l * 0.3} 0,0Z`, c[1])));
    return both(long.join("") + short.join("")) + ball(0, -14, 21, c[2], 2)
      + `<circle cy="-14" r="17" fill="none" stroke="${GOLD}" stroke-width="2"/>`
      + at("translate(0,-14)", line("M-12,2 C-12,-10 6,-13 8,-3 C9,5 -3,6 -3,-1 M12,-2 C12,10 -6,13 -8,3", c[1], 2.6));
  },
  starfall(c) {
    let rays = "";
    for (let i = -4; i <= 4; i++) {
      rays += at(`translate(0,-26) rotate(${i * 21})`, shape(`M-4,-34 L0,${i % 2 ? -56 : -70} L4,-34Z`,
        c[i % 2 ? 0 : 1], 1.3));
    }
    const moon = shape(`M-52,-48 C-58,-4 -26,14 0,14 C26,14 58,-4 52,-48 C44,-18 24,-10 0,-10
      C-24,-10 -44,-18 -52,-48Z`, c[1]) + line("M-46,-24 C-36,0 -14,8 0,8 M-38,-8 C-28,4 -12,10 0,11", INK);
    const eye = shape("M-27,-32 C-14,-50 14,-50 27,-32 C14,-16 -14,-16 -27,-32Z", "#f4efe0") + ball(0, -32, 10, c[0])
      + dot(0, -32, 4.6, INK) + dot(3, -35, 1.8, "#fff");
    const stars = line("M52,-46 V-20", c[1])
      + at("translate(52,-14)", shape("M0,-9 L2,-2 L9,0 L2,2 L0,9 L-2,2 L-9,0 L-2,-2Z", c[1], 1))
      + at("translate(80,-18)", shape("M0,-7 L1.6,-1.6 L7,0 L1.6,1.6 L0,7 L-1.6,1.6 L-7,0 L-1.6,-1.6Z", c[0], 1));
    return rays + moon + eye + both(stars);
  },
  winter(c) {
    const shard = (x, h, w, turn) => at(`translate(${x},4) rotate(${turn})`,
      shape(`M${-w},6 L${-w},${-h * 0.66} L0,${-h} L${w},${-h * 0.6} L${w},6Z`, c[0])
      + plain(`M${1 - w},5 L${1 - w},${-h * 0.65} L0,${3 - h} L${-w * 0.1},5Z`, c[1])
      + line(`M${-w * 0.1},4 L0,${4 - h} M${-w * 0.1},${-h * 0.5} L${w - 1},${-h * 0.6}`, c[2], 1));
    return both(shard(72, 34, 8, 34) + shard(55, 54, 9, 24) + shard(37, 48, 9, 14) + shard(20, 74, 10, 7))
      + shard(0, 96, 12, 0) + both(shape("M0,-4 C30,-4 56,-2 78,8 L74,16 C52,8 28,6 0,6Z", c[2]))
      + shape("M0,-10 L8,1 L0,12 L-8,1Z", c[1], 1.4);
  },
  warlord(c) {
    const sword = (turn, l) => at(`translate(0,-2) rotate(${turn})`,
      shape(`M-5,0 L-4.5,${10 - l} L0,${-l} L4.5,${10 - l} L5,0Z`, c[0]) + line(`M-1,-4 V${9 - l}`, "#f3f5f7", 2));
    const crown = shape("M0,-36 L6,-22 L22,-38 L25,-20 L46,-30 L38,8 L0,12Z", c[1]) + ball(22, -39, 4, c[1])
      + ball(47, -31, 4, c[1]) + line("M0,3 L36,-1 M0,-6 L38,-10", INK);
    return both(sword(72, 104) + sword(50, 98) + sword(26, 94)) + sword(0, 96) + both(crown)
      + shape("M0,-20 L8,-10 L0,0 L-8,-10Z", "#b8321c", 1.4) + both(ball(24, -10, 3.6, "#1e5c9a", 1));
  },
  bones(c) {
    const ribs = tube("M22,2 C44,-30 74,-30 98,-4", c[0], 7) + tube("M24,4 C40,-14 62,-14 80,2", c[0], 6)
      + line("M26,-4 C46,-28 72,-28 92,-8", c[1], 1.6);
    const skull = shape(`M-26,-34 C-26,-62 26,-62 26,-34 C27,-22 22,-16 17,-12 L15,6 L-15,6 L-17,-12
      C-22,-16 -27,-22 -26,-34Z`, c[0]) + shape("M-13,3 L-12,16 L12,16 L13,3Z", c[1], 1.5)
      + line("M-6,4 V15 M0,4 V15 M6,4 V15 M-10,-2 H10", INK, 1.4);
    const socket = shape("M4,-30 C10,-38 20,-34 20,-26 C18,-18 8,-18 4,-24Z", INK) + dot(12, -26, 3.4, "#ff6a3d");
    return both(ribs) + skull + both(socket) + shape("M0,-20 L4,-10 L-4,-10Z", INK)
      + shape("M-24,-50 L-28,-76 L-14,-64 L0,-86 L14,-64 L28,-76 L24,-50 C12,-58 -12,-58 -24,-50Z", GOLD)
      + ball(0, -66, 3.4, "#b8321c", 1) + line("M16,-46 L22,-40 L19,-35", INK, 1.3);
  },
  clockwork(c) {
    const wing = [[84, 96], [68, 92], [52, 82], [36, 66]].map(([turn, l], i) => at(`translate(14,-16) rotate(${turn})`,
      shape(`M-7,0 L-8,${12 - l} L0,${-l} L8,${12 - l} L7,0Z`, c[i % 2 ? 1 : 0]) + dot(0, 15 - l, 2, INK)
      + line(`M0,-10 V${22 - l}`, c[2], 1.4)));
    const ring = [[INK, 6], [c[1], 3]].map(([color, width]) =>
      `<circle cy="-68" r="7" fill="none" stroke="${color}" stroke-width="${width}"/>`);
    let face = ball(0, 0, 33, c[0], 2) + ball(0, 0, 27, "#f4ecd6", 1.6);
    for (let i = 0; i < 12; i++) {
      face += at(`rotate(${i * 30})`, line("M0,-25 V-20", INK, i % 3 ? 1.2 : 2.6));
    }
    face += at("rotate(-58)", line("M0,4 V-16", INK, 3)) + at("rotate(60)", line("M0,5 V-21", "#b8321c", 1.6))
      + dot(0, 0, 3, INK);
    return both(wing.join("")) + shape("M-7,-52 L-7,-62 L7,-62 L7,-52Z", c[0]) + ring.join("")
      + at("translate(0,-22)", face);
  },
  harlequin(c) {
    const bell = (x, y) => ball(x, y, 7, c[1], 1.8)
      + line(`M${x - 4},${y + 1} H${x + 4} M${x},${y + 1} V${y + 5}`, INK, 1.6);
    const ruff = shape("M0,-2 L12,-8 L24,-2 L36,-8 L44,6 L34,14 L22,8 L11,14 L0,8Z", "#f4efe0", 1.5)
      + plain("M18,-28 l4,-6 l4,6 l-4,6Z", INK);
    return shape("M-34,-4 C-60,-44 -88,-40 -92,-8 C-80,-22 -66,-14 -58,6 L-30,8Z", c[0])
      + shape("M34,-4 C60,-44 88,-40 92,-8 C80,-22 66,-14 58,6 L30,8Z", c[2])
      + shape("M-34,2 C-36,-34 -20,-62 6,-88 C2,-62 26,-46 34,2Z", c[1])
      + shape("M-34,2 C-36,-34 -20,-62 6,-88 C-2,-60 -4,-30 -4,4Z", c[0]) + bell(-92, 0) + bell(92, 0) + bell(8, -91)
      + both(ruff);
  },
};

// ---- The sweep ------------------------------------------------------------------------------------------------------

const CARD = [368, 590];

function canvas(width, height, shown = 1) {
  const made = document.createElement("canvas");
  [made.width, made.height] = [width, height];
  [made.style.width, made.style.height] = [`${width * shown}px`, `${height * shown}px`];
  return made;
}

// The ribbon that goes through the card: four cards long, and only the two in the middle hold something.
function ribbon(theme) {
  const c = COLORS[theme], [w, h] = CARD, made = canvas(4 * w, h), g = made.getContext("2d");
  sow(99);
  if (theme == "warlord") {
    [[560, 0.9, 1], [720, 0.7, 0], [790, 1, 1]].forEach(([x, alpha, color], i) => {
      g.filter = "blur(4px)";
      g.globalAlpha = alpha;
      g.fillStyle = c[color];
      g.beginPath();
      g.moveTo(x - 90, h + 20);
      g.lineTo(x + 130, -20);
      g.lineTo(x + 130 + [70, 26, 90][i], -20);
      g.lineTo(x - 90 + [40, 20, 60][i], h + 20);
      g.fill();
    });
    return made;
  }
  g.filter = theme == "bones" || theme == "winter" ? "blur(16px)" : "blur(5px)";
  for (let n = 0; n < 7; n++) {
    g.globalAlpha = [0.34, 0.3, 0.24, 0.3, 0.2, 0.26, 0.18][n];
    g.fillStyle = c[n % 3 == 1 ? 0 : 2];
    const x = 490 + n * 36;
    g.beginPath();
    g.moveTo(x - 10, h + 40);
    g.bezierCurveTo(x + 70 + between(0, 30), 440, x - 50 + between(0, 30), 260, x + 90 + between(0, 30), -40);
    g.lineTo(x + 120 + between(0, 40), -40);
    g.bezierCurveTo(x + 20 + between(0, 30), 250, x + 110 + between(0, 30), 430, x + 34 + between(0, 20), h + 40);
    g.fill();
  }
  return made;
}

// A wave, four cards high: it rises through the card and leaves it at the top.
function wave() {
  const c = COLORS.riptide, [w, h] = CARD, made = canvas(w, 4 * h), g = made.getContext("2d");
  const swell = (x, turn) => Math.sin(x / 38 + turn) * 13 + Math.sin(x / 15) * 4;
  [[2, 0.3], [0, 0.24], [1, 0.12]].forEach(([color, alpha], n) => {
    g.globalAlpha = alpha;
    g.fillStyle = c[color];
    g.beginPath();
    for (let x = 0; x <= w; x += 2) {
      g.lineTo(x, h + 30 + n * 18 + swell(x, n * 1.4));
    }
    for (let x = w; x >= 0; x -= 2) {
      g.lineTo(x, 2.75 * h - 40 - n * 150 + swell(x, 2 + n * 1.4));
    }
    g.fill();
  });
  g.lineWidth = 5;
  g.strokeStyle = c[1];
  for (let n = 0; n < 7; n++) {
    g.globalAlpha = 0.5 - n * 0.05;
    g.beginPath();
    for (let x = 0; x <= w; x += 2) {
      g.lineTo(x, h + 32 + n * n * 14 + n * 44 + swell(x, n * 1.1));
    }
    g.stroke();
  }
  return made;
}

// Stored small, and nowhere stronger than "most", so that the card can be read through it.
function sweep(theme, width, height, most, shown) {
  const made = canvas(width, height, shown), g = made.getContext("2d");
  g.imageSmoothingQuality = "high";
  g.drawImage(theme == "riptide" ? wave() : ribbon(theme), 0, 0, width, height);
  const picture = g.getImageData(0, 0, width, height);
  let strongest = 0;
  for (let i = 3; i < picture.data.length; i += 4) {
    strongest = Math.max(strongest, picture.data[i]);
  }
  for (let i = 3; i < picture.data.length; i += 4) {
    picture.data[i] = Math.round(picture.data[i] * most * 255 / strongest);
  }
  g.putImageData(picture, 0, 0);
  return made;
}

// ---- What the sweep throws ------------------------------------------------------------------------------------------

// p.s is the size, p.a the turn and p.i the number of what is thrown.
const THROW = {
  wildfire(g, p, c) {
    g.fillStyle = c[p.i % 3 ? 0 : 1];
    g.ellipse(0, 0, p.s * 2.4, p.s * 0.55, 0, 0, 7);
  },
  riptide(g, p, c) {
    g.fillStyle = c[p.i % 2];
    g.arc(0, 0, p.s * 0.55, 0, 7);
  },
  wildwood(g, p, c) {
    g.rotate(p.a);
    g.fillStyle = ["#c98a2e", c[0], c[1], "#b8492c"][p.i % 4];
    g.moveTo(-p.s * 1.7, 0);
    g.quadraticCurveTo(0, -p.s * 1.3, p.s * 1.7, 0);
    g.quadraticCurveTo(0, p.s * 1.3, -p.s * 1.7, 0);
  },
  gale(g, p, c) {
    g.rotate(p.a * 0.4);
    g.fillStyle = c[p.i % 2];
    g.moveTo(-p.s * 3, 0);
    g.quadraticCurveTo(0, -p.s * 1.2, p.s * 3, -p.s * 0.4);
    g.quadraticCurveTo(0, p.s, -p.s * 3, 0);
  },
  starfall(g, p, c) {
    const size = p.s * 1.5;
    g.fillStyle = c[p.i % 2 ? 1 : 0];
    for (let i = 0; i < 8; i++) {
      const turn = i * Math.PI / 4, r = i % 2 ? size * 0.35 : size * 1.3;
      g.lineTo(Math.cos(turn) * r, Math.sin(turn) * r);
    }
    g.closePath();
    g.moveTo(0, -1.4);
    g.lineTo(-size * 6, -size * 2.3);
    g.lineTo(0, 1.4);
  },
  winter(g, p, c) {
    g.rotate(p.a * 0.5);
    g.fillStyle = c[p.i % 2];
    for (let i = 0; i < 3; i++) {
      g.rotate(Math.PI / 3);
      g.rect(-p.s * 1.3, -0.8, p.s * 2.6, 1.6);
    }
  },
  warlord(g, p, c) {
    g.fillStyle = [c[1], "#ffffff", c[0]][p.i % 3];
    g.rect(-p.s * 1.8, -0.9, p.s * 3.6, 1.8);
  },
  bones(g, p, c) {
    g.fillStyle = p.i % 4 ? c[0] : "#ff6a3d";
    g.arc(0, 0, p.s * 0.5, 0, 7);
  },
  clockwork(g, p, c) {
    g.rotate(p.a);
    g.fillStyle = c[p.i % 2];
    for (let i = 0; i < 24; i++) {
      const turn = i * Math.PI / 12, r = (i >> 1) % 2 ? p.s : p.s * 1.45;
      g.lineTo(Math.cos(turn) * r, Math.sin(turn) * r);
    }
    g.closePath();
    g.moveTo(p.s * 0.45, 0);
    g.arc(0, 0, p.s * 0.45, 0, 7, true);
  },
  harlequin(g, p, c) {
    g.rotate(p.a);
    g.scale(1, Math.max(Math.abs(Math.cos(p.a * 2)), 0.15));
    g.fillStyle = [...c, "#f4efe0"][p.i % 4];
    g.rect(-p.s, -p.s * 0.6, p.s * 2, p.s * 1.2);
  },
};

// Where a thrown thing is, u from 0 to 1 through its own time, and how it leans.
function flight(theme, p, u) {
  const [w, h] = CARD;
  if (theme == "starfall") {
    return [-40 + p.x * w * 0.9 + u * w * 0.75, -50 + p.y * h * 0.6 + u * h * 0.3, 0];
  } else if (["winter", "clockwork", "harlequin"].includes(theme)) {
    return [p.x * w * 1.3 - w * 0.3 + u * w * 0.35 + Math.sin(u * 8 + p.a) * 10,
      -20 + u * (h + 40) * (0.55 + p.y * 0.5), 0];
  } else if (theme == "riptide") {
    return [p.x * w, h * (1 - u * 0.95 * (0.6 + p.y * 0.4)) + u * u * 100, 0];
  }
  return [-40 + u * (w + 110) + Math.sin(u * 6 + p.a) * 15, h * p.y * 1.25 - u * h * 0.35,
    theme == "wildfire" || theme == "warlord" ? -0.55 : 0];
}

function strokes(g, time) {
  const [w, h] = CARD;
  [[0.06, -30, 100, w + 30, h * 0.78], [0.3, w + 30, 50, -30, h * 0.9]].forEach(([start, x, y, toX, toY]) => {
    const drawn = Math.min((time - start) / 0.14, 1), thin = 1 - (time - start) / 0.28;
    if (drawn <= 0 || thin <= 0) {
      return;
    }
    const endX = x + (toX - x) * drawn, endY = y + (toY - y) * drawn, lean = Math.sign(toX - x);
    g.beginPath();
    g.moveTo(x, y);
    g.quadraticCurveTo((x + endX) / 2 + 9 * lean * thin, (y + endY) / 2 - 9 * thin, endX, endY);
    g.quadraticCurveTo((x + endX) / 2 - 5 * lean * thin, (y + endY) / 2 + 5 * thin, x, y);
    g.fillStyle = "#f3f5f7";
    g.strokeStyle = COLORS.warlord[2];
    g.lineWidth = 1.2;
    g.fill();
    g.stroke();
  });
}

// All steps of what is thrown on one sheet, "across" of them in a row. The last step is empty.
function sparks(theme, steps, across) {
  const [w, h] = CARD, made = canvas(2 * w * across, 2 * h * Math.ceil(steps / across), 0.5), g = made.getContext("2d");
  sow(777);
  const thrown = Array.from({ length: theme == "starfall" ? 22 : 40 }, (_, i) => {
    const p = { i, x: random(), y: random(), s: between(2.6, 7.2), v: between(0.75, 1.4), a: between(0, 6),
      q: between(-2, 2) };
    p.l = random() * (0.97 - 0.66 / p.v);
    return p;
  });
  g.scale(2, 2);
  for (let step = 0; step < steps - 1; step++) {
    const time = step / (steps - 1);
    g.save();
    g.translate(step % across * w, Math.floor(step / across) * h);
    g.beginPath();
    g.rect(0, 0, w, h);
    g.clip();
    if (theme == "warlord") {
      strokes(g, time);
    }
    for (const p of thrown) {
      const u = (time - p.l) / 0.66 * p.v;
      if (u > 0 && u < 1) {
        const [x, y, lean] = flight(theme, p, u), size = Math.min(1, Math.sin(Math.PI * u) * 2.2);
        g.save();
        g.translate(x, y);
        g.rotate(lean);
        g.scale(size, size);
        g.beginPath();
        THROW[theme](g, { ...p, a: p.a + p.q * step * 0.09 }, COLORS[theme]);
        g.fill();
        g.restore();
      }
    }
    g.restore();
  }
  return made;
}

// ---- Pages ----------------------------------------------------------------------------------------------------------

// Every step of the loop, "across" of them in a row, each with the pieces at the places that theme_art.py gives.
function edgePage(theme, steps, across, places, wide, high) {
  let page = "";
  for (let step = 0; step < steps; step++) {
    now = step / steps;
    for (const [name, x, y] of places) {
      const [kind, ...rest] = name.split("-"), left = step % across * wide + x;
      const top = Math.floor(step / across) * high + y;
      page += (kind == "edge" ? tile : corner)(theme, rest.join("-"), left, top);
    }
  }
  document.body.innerHTML = page;
}

function crestPage(theme) {
  document.body.innerHTML = view(320, 150, -160, -125, CREST[theme](COLORS[theme]), 0, 0);
}
