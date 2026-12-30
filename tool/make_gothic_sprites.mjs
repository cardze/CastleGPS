// Draws the gothic sprites in assets/gothic.
// Usage: node tool/make_gothic_sprites.mjs <game-icons icons.json> <out dir>
// Needs Playwright. icons.json comes from the npm package @iconify-json/game-icons.
import {readFileSync, writeFileSync} from 'node:fs';
import {createRequire} from 'node:module';
const {chromium} = createRequire(import.meta.url)('playwright');
const [iconsFile, out] = process.argv.slice(2);
const {icons} = JSON.parse(readFileSync(iconsFile, 'utf8'));
const INK = '#1d1512';

const icon = (name, x, y, s, attrs) =>
  `<g transform="translate(${x} ${y}) scale(${s / 512})" ${attrs}>${icons[name].body.replaceAll('currentColor', 'inherit').replaceAll(' fill="inherit"', '')}</g>`;

const defs = (a, b) => `<defs>
<radialGradient id="field" cx=".5" cy=".42" r=".75"><stop offset="0" stop-color="${a}"/><stop offset="1" stop-color="${b}"/></radialGradient>
<linearGradient id="gold" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#f6dd92"/><stop offset=".45" stop-color="#c79a3c"/><stop offset="1" stop-color="#74501a"/></linearGradient>
<linearGradient id="steel" x1="0" y1="0" x2=".6" y2="1"><stop offset="0" stop-color="#ffffff"/><stop offset=".5" stop-color="#d9d3c4"/><stop offset="1" stop-color="#8f897c"/></linearGradient>
</defs>`;

// A lancet window: leaded glass rays, gold tracery and a figure in front.
const ARCH = 'M128 6 C176 44 218 92 218 146 V250 H38 V146 C38 92 80 44 128 6Z';
const IN = 'M128 27 C168 62 202 100 202 148 V235 H54 V148 C54 100 88 62 128 27Z';
function lancet(name, a, b, {size = 150, y = 82, fill = 'url(#steel)', halo = false} = {}) {
  const x = 128 - size / 2;
  let lead = '';
  for (let i = 0; i < 12; i++) {
    const t = (i / 12) * 2 * Math.PI + 0.26;
    lead += `<path d="M128 140 L${128 + 230 * Math.cos(t)} ${140 + 230 * Math.sin(t)}"/>`;
  }
  return `${defs(a, b)}<clipPath id="c"><path d="${IN}"/></clipPath>
<path d="${ARCH}" fill="url(#gold)" stroke="${INK}" stroke-width="7" stroke-linejoin="round"/>
<g clip-path="url(#c)"><path d="${IN}" fill="url(#field)"/>
<g stroke="${INK}" stroke-opacity=".5" stroke-width="3" fill="none">${lead}<circle cx="128" cy="140" r="50"/><circle cx="128" cy="140" r="88"/></g>
${halo ? '<circle cx="128" cy="138" r="66" fill="url(#gold)" stroke="#1d1512" stroke-width="4"/>' : ''}
${icon(name, x, y, size, `fill="${INK}" stroke="${INK}" stroke-width="42" stroke-linejoin="round"`)}
${icon(name, x, y, size, `fill="${fill}"`)}</g>
<path d="${IN}" fill="none" stroke="${INK}" stroke-width="5"/>`;
}

const plain = (name, a, b = a) => `${defs(a, b)}
${icon(name, 18, 18, 220, `fill="${INK}" stroke="${INK}" stroke-width="44" stroke-linejoin="round"`)}
${icon(name, 18, 18, 220, 'fill="url(#field)"')}`;

const shield = (name, a, b) => `${defs(a, b)}
<path d="M128 246 C62 212 30 158 30 92 V24 C64 32 98 26 128 10 C158 26 192 32 226 24 V92 C226 158 194 212 128 246Z" fill="url(#gold)" stroke="${INK}" stroke-width="7"/>
<path d="M128 224 C76 194 48 148 48 94 V44 C78 48 104 42 128 30 C152 42 178 48 208 44 V94 C208 148 180 194 128 224Z" fill="url(#field)" stroke="${INK}" stroke-width="5"/>
${icon(name, 66, 56, 124, `fill="${INK}" stroke="${INK}" stroke-width="40" stroke-linejoin="round"`)}${icon(name, 66, 56, 124, 'fill="url(#steel)"')}`;

// Buildings are drawn by hand: ink outline, light from the left, slate spires.
const box = (x, y, w, h) => `<rect x="${x}" y="${y}" width="${w}" height="${h}" fill="#cfc4ac"/><rect x="${x + w * 0.55}" y="${y}" width="${w * 0.45}" height="${h}" fill="#9c917c"/><rect x="${x}" y="${y}" width="${w}" height="${h}" fill="none" stroke="${INK}" stroke-width="5"/>`;
const spire = (x, y, w, h, c = '#46546b', d = '#2c3547') => `<path d="M${x} ${y} L${x + w / 2} ${y - h} L${x + w} ${y}Z" fill="${c}"/><path d="M${x + w / 2} ${y - h} L${x + w} ${y} H${x + w * 0.55}Z" fill="${d}"/><path d="M${x} ${y} L${x + w / 2} ${y - h} L${x + w} ${y}Z" fill="none" stroke="${INK}" stroke-width="5" stroke-linejoin="round"/>
<path d="M${x + w / 2} ${y - h - 14} V${y - h} M${x + w / 2 - 5} ${y - h - 9} h10" stroke="#c79a3c" stroke-width="4"/>`;
const lancetHole = (x, y, w, h, c = '#e8a93a') => `<path d="M${x} ${y + h} V${y + h * 0.45} Q${x} ${y + h * 0.15} ${x + w / 2} ${y} Q${x + w} ${y + h * 0.15} ${x + w} ${y + h * 0.45} V${y + h}Z" fill="${c}" stroke="${INK}" stroke-width="4"/>`;
const castle = `${defs('#c33', '#711')}
${box(58, 104, 30, 60)}${spire(52, 104, 42, 58)}${box(168, 104, 30, 60)}${spire(162, 104, 42, 58)}
${box(98, 84, 60, 90)}${spire(90, 84, 76, 66, '#8e2f2c', '#5f1d1f')}
<circle cx="128" cy="112" r="15" fill="#3d6ea8" stroke="${INK}" stroke-width="4"/><path d="M128 97v30M113 112h30M117 101l22 22M139 101l-22 22" stroke="${INK}" stroke-width="2.5"/>
${box(38, 156, 180, 84)}<path d="M38 156v-14h18v14h18v-14h18v14h18v-14h36v14h18v-14h18v14h18v-14h18v14" fill="#cfc4ac" stroke="${INK}" stroke-width="5" stroke-linejoin="round"/>
${box(16, 134, 40, 108)}${spire(8, 134, 56, 66)}${box(200, 134, 40, 108)}${spire(192, 134, 56, 66)}
${lancetHole(28, 160, 15, 32)}${lancetHole(213, 160, 15, 32)}${lancetHole(70, 176, 14, 30)}${lancetHole(172, 176, 14, 30)}
${lancetHole(104, 172, 48, 68, '#2a1b16')}<path d="M116 240v-46M128 240v-60M140 240v-46M106 208h44M106 224h44" stroke="#7d6a50" stroke-width="3"/>`;
const ruin = `${defs('#c33', '#711')}<path d="M22 240 V120 l14 8 8 -20 14 26 10 -10 V176 l16 -10 14 14 18 -8 V92 l12 -14 10 18 12 -10 6 20 V170 l18 8 12 -16 V136 l12 -10 14 18 V240Z" fill="#a79c87" stroke="${INK}" stroke-width="6" stroke-linejoin="round"/>
<path d="M150 100 V240 h66 V144 l-8 -10 v44 l-12 16 -18 -8Z" fill="#756b5a"/>${lancetHole(36, 150, 18, 40, '#2a1b16')}${lancetHole(122, 112, 18, 38, '#2a1b16')}${lancetHole(104, 188, 40, 52, '#2a1b16')}
<path d="M60 176q-10 20 4 40M170 176q12 22 0 48M88 178q8 14 0 30" stroke="#5c7040" stroke-width="7" fill="none" stroke-linecap="round"/>`;
const camp = `${defs('#c33', '#711')}<path d="M128 44 L30 236 H226Z" fill="#d9c7a0"/><path d="M128 44 L226 236 H150Z" fill="#a48e66"/><path d="M128 44 L82 134 q8 16 20 4 q10 16 24 2 q14 16 26 0 q12 12 22 -6Z" fill="#8e2f2c" stroke="${INK}" stroke-width="4"/>
<path d="M128 44 L30 236 H226Z" fill="none" stroke="${INK}" stroke-width="7" stroke-linejoin="round"/><path d="M128 142 L100 236 H156Z" fill="#2a1b16" stroke="${INK}" stroke-width="4"/>
<path d="M128 46V8" stroke="${INK}" stroke-width="6"/><path d="M130 10 L176 20 L130 32Z" fill="#c79a3c" stroke="${INK}" stroke-width="4"/>`;
const tavern = `${defs('#c33', '#711')}${box(48, 130, 160, 108)}<path d="M48 160h160M48 196h160M88 130v108M168 130v108M48 238l40-42M208 238l-40-42" stroke="#4d3222" stroke-width="7"/>
<path d="M30 134 L74 52 H182 L226 134Z" fill="#46546b"/><path d="M128 52 H182 L226 134 H128Z" fill="#2c3547"/><path d="M30 134 L74 52 H182 L226 134Z" fill="none" stroke="${INK}" stroke-width="6" stroke-linejoin="round"/>
${lancetHole(110, 176, 36, 62, '#2a1b16')}${lancetHole(60, 166, 18, 26)}${lancetHole(178, 166, 18, 26)}<rect x="152" y="26" width="20" height="40" fill="#9c917c" stroke="${INK}" stroke-width="5"/>
<circle cx="128" cy="108" r="30" fill="#c79a3c" stroke="${INK}" stroke-width="5"/>${icon('beer-stein', 107, 87, 42, `fill="${INK}"`)}`;

const sprites = {
  hero: lancet('black-knight-helm', '#3f7fc4', '#14284f', {halo: true, size: 132, y: 74}),
  soldier: lancet('visored-helm', '#7d8794', '#333a47', {size: 138, y: 84}),
  goblin: lancet('goblin-head', '#6f9440', '#2b3d1a'),
  wolf: lancet('wolf-head', '#8794a8', '#2b3242'),
  ogre: lancet('ogre', '#c4642f', '#561f12'),
  wyvern: lancet('spiked-dragon-head', '#c22f35', '#3f0c18', {fill: 'url(#gold)'}),
  castle, ruin, camp, tavern,
  chest: plain('locked-chest', '#e0b355', '#7c4a1e'),
  food: plain('meat', '#c8573a', '#8a2b1c'),
  parts: plain('crossed-bones', '#f4ead0', '#b9a981'),
  garrison: shield('gothic-cross', '#a8302f', '#5d1318'),
  swords: plain('crossed-swords', '#f1ede2', '#918b7d'),
  farm: plain('wheat', '#efc65c', '#a8731f'),
  wall: plain('stone-wall', '#c9bea6', '#857a66'),
  quest: plain('scroll-unfurled', '#f1e1b8', '#b99a5c'),
  trophy: plain('trophy-cup', '#f6dd92', '#9a6b1f'),
  impact: plain('sword-clash', '#ffe9a8', '#d0482c'),
  skull: plain('skull-crossed-bones', '#efe6d0', '#a3987f'),
  boost: plain('fire-bowl', '#f4a83c', '#a8301f'),
};
const browser = await chromium.launch();
const page = await browser.newPage({viewport: {width: 256, height: 256}});
for (const [name, body] of Object.entries(sprites)) {
  await page.setContent(`<body style="margin:0;background:transparent"><svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="0 0 256 256" style="display:block">${body}</svg>`);
  const data = await page.evaluate(async () => {
    const svg = new XMLSerializer().serializeToString(document.querySelector('svg'));
    const img = new Image();
    img.src = 'data:image/svg+xml;charset=utf-8,' + encodeURIComponent(svg);
    await img.decode();
    const c = Object.assign(document.createElement('canvas'), {width: 256, height: 256});
    c.getContext('2d').drawImage(img, 0, 0);
    return c.toDataURL('image/webp', 0.92).split(',')[1];
  });
  writeFileSync(`${out}/${name}.webp`, Buffer.from(data, 'base64'));
}
await browser.close();
