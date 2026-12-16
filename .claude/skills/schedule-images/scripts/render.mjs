// usage: node render.mjs <data.json> <outdir>
// Renders one 2000px-wide PNG per day, plus an overview of all the days, with headless Firefox. See ../SKILL.md for the data format.
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path'; import { execFileSync } from 'node:child_process'
const repo = path.resolve(import.meta.dirname, '../../../..')
const b64 = f => fs.readFileSync(path.join(repo, f)).toString('base64')
const font = w => `@font-face{font-family:Figtree;font-weight:${w};src:url(data:font/woff2;base64,${b64(`node_modules/@fontsource/figtree/files/figtree-latin-${w}-normal.woff2`)})}`
const logo = b64('app/javascript/images/full_logo_white.png')
const mins = t => { const [h, m] = t.split(':').map(Number); return h * 60 + m }
const bare = t => { const m = mins(t), h = Math.floor(m / 60); return `${h % 12 || 12}${m % 60 ? ':' + String(m % 60).padStart(2, '0') : ''}` }
const ap = t => mins(t) < 720 ? 'AM' : 'PM', one = t => `${bare(t)} ${ap(t)}`
const range = (a, b) => ap(a) === ap(b) ? `${bare(a)} – ${one(b)}` : `${one(a)} – ${one(b)}`
const C = { meal: '#eef1e4', jet: '#1d1e20' }
// building: [dot and edge, tint]
const BUILDINGS = { 'Calumet Center': ['#386374', '#e6eef1'], 'Exhibit Hall': ['#962231', '#fbe9ec'] }
const TBA = 'Location TBA', H = 58, GAP_X = 10, GAP_Y = 6
const names = loc => loc.split(' & ')
const esc = t => String(t).replaceAll('&', '&amp;').replaceAll('<', '&lt;')
const FIREFOX = process.env.FIREFOX || '/Applications/Firefox.app/Contents/MacOS/firefox'
function check(day) {
  const bad = m => { throw new Error(`${day.name}: ${m}`) }
  const cols = { all: ['batve', 'fe', 'cc2'], world: ['batve', 'fe'], batve: ['batve'], fe: ['fe'], cc2: ['cc2'] }, end = { batve: 0, fe: 0, cc2: 0 }
  for (const t of [day.start, day.open.from, day.open.to, day.dismiss.time, ...day.blocks.flatMap(b => [b.from, b.to])]) if (!/^\d{1,2}:\d{2}$/.test(t)) bad(`bad time "${t}", use 24-hour H:MM`)
  for (const b of day.blocks) {
    if (mins(b.to) <= mins(b.from)) bad(`${b.title} ends before it starts`)
    if (mins(b.from) < mins(day.start) || mins(b.to) > mins(day.dismiss.time)) bad(`${b.title} falls outside the day`)
    if (b.type !== 'meal') for (const loc of Object.values(b.where)) {
      for (const n of names(loc)) if (n !== TBA && !BUILDINGS[n]) bad(`no colour for "${n}", add it to BUILDINGS`)
      if ((mins(b.to) - mins(b.from)) / 60 * H - GAP_Y < 83 + 31 * names(loc).length) bad(`${b.title} is too short for its text`)
    }
    const seen = new Set()
    for (const who of Object.keys(b.where)) for (const c of cols[who] || bad(`unknown column "${who}"`)) {
      if (day.split === false && (who === 'batve' || who === 'fe')) bad('split is false, so use "world", not batve/fe')
      if (seen.has(c) || mins(b.from) < end[c]) bad(`${b.title} overlaps in ${c}`)
      seen.add(c); end[c] = mins(b.to)
    }
    if (seen.size < 3) bad(`${b.title} is missing a column`)
  }
}
const css = `${[400,500,600,700,800].map(font).join('')}*{box-sizing:border-box;margin:0}html{background:#e9ebec;overflow:hidden}body{width:1000px;font-family:Figtree;color:#1d1e20;background:#e9ebec}
header{background:${C.jet};height:132px;display:flex;align-items:center;justify-content:space-between;padding:0 34px;color:#fff}header img{width:170px}
header div{text-align:right}header small{display:block;font:600 22px/28px Figtree;color:#68a0b6;letter-spacing:.06em;text-transform:uppercase}header b{font:800 42px/50px Figtree;letter-spacing:-.01em}
.leg{display:flex;gap:34px;padding:20px 34px;font:500 23px/30px Figtree}.leg i{display:inline-block;width:16px;height:16px;border-radius:50%;margin-right:10px;vertical-align:0}
.card{margin:0 34px;background:#fff;border-radius:14px;box-shadow:0 1px 3px rgb(0 0 0/.12);position:relative}.abs{position:absolute}
.ens{font:800 28px/34px Figtree;text-align:center}.pill{font:700 20px/32px Figtree;color:#5b6166;background:#e9ebec;border-radius:8px;text-align:center;height:32px}
.hr{font:600 20px/24px Figtree;color:#5b6166}.rule{height:1px;background:#d7dade}
.b{border-radius:10px;padding:12px 10px 10px 22px;overflow:hidden}.b:before,.b.two:after{content:'';position:absolute;left:0;top:0;bottom:0;width:8px;background:var(--c)}.b.two:after{top:50%;background:var(--c2)}
.b .n{font:600 19px/24px Figtree;color:#5b6166}.b .t{font:700 25px/32px Figtree;white-space:nowrap;letter-spacing:-.005em}.b .l{font:500 23px/31px Figtree;margin-top:5px;white-space:nowrap}.b .l i{display:inline-block;width:13px;height:13px;border-radius:50%;margin-right:9px;vertical-align:1px}
.row{display:flex;align-items:center;justify-content:center;gap:14px;padding:0;font:700 24px/32px Figtree}.row:before{display:none}.row span{font-weight:500}
.tba{background:#fff!important;box-shadow:inset 0 0 0 1.5px #d7dade;--c:#b9bec4}.tba .l{color:#5b6166}
.rem{background:#fbe9ec;margin-bottom:20px;padding:16px 22px 16px 30px;overflow:hidden;font:500 21px/29px Figtree}.rem:before{content:'';position:absolute;left:0;top:0;bottom:0;width:8px;background:#cc2f44}`
const fill = loc => { const n = names(loc).map(x => BUILDINGS[x]).filter(Boolean); return !n.length ? '#fff' : n.length > 1 ? `#f1f2f3;--c:${n[0][0]};--c2:${n[1][0]}` : `${n[0][1]};--c:${n[0][0]}` }
const dots = loc => names(loc).map(x => `<div>${BUILDINGS[x] ? `<i style="background:${BUILDINGS[x][0]}"></i>` : ''}${x}</div>`).join('')
const info = i => `<div class="card" style="padding:24px 28px;display:flex;gap:34px;font:500 22px/31px Figtree"><div style="flex:1.35"><b style="font:700 25px/34px Figtree">${esc(i.location)}</b><br>${i.address.map(esc).join('<br>')}</div><div style="flex:1"><span style="color:#5b6166">Showers</span><br><b>${esc(i.showers).replace('/', ' / ')}</b></div><div><span style="color:#5b6166">Housing</span><br><b>${esc(i.housing)}</b></div></div>`
function day(d, x) {
  const s = mins(x.start), end = mins(x.dismiss.time), n = x.split === false ? 2 : 3, X0 = 106, cw = (804 - GAP_X * (n - 1)) / n
  // A 30-minute bar is too short for large text, so it starts up to OPEN px above the first block
  const OPEN = 50, heads = n === 3 ? 86 : 48, top = Math.max(heads + 18, heads + 12 + OPEN - (mins(x.open.to) - s) / 60 * H), y = m => top + (m - s) / 60 * H
  const span = { world: [0, n - 1], batve: [0, 1], fe: [1, 1], cc2: [n - 1, 1], all: [0, n] }
  const pos = (who, a, b) => { const [c, k] = span[who]; return `left:${X0 + c * (cw + GAP_X)}px;width:${k * cw + (k - 1) * GAP_X}px;top:${a + GAP_Y / 2}px;height:${b - a - GAP_Y}px` }
  let g = ''
  for (let m = Math.ceil(s / 60) * 60; m <= end; m += 60) g += `<div class="abs hr" style="left:20px;top:${y(m) - 12}px">${one(`${m / 60}:00`)}</div><div class="abs rule" style="left:92px;right:22px;top:${y(m)}px"></div>`
  g += `<div class="abs b row" style="${pos('all', y(mins(x.open.to)) - OPEN, y(mins(x.open.to)))};background:${C.jet};color:#fff">Building opens<span>${one(x.open.from)}</span></div>`
  for (const b of x.blocks) for (const [who, loc] of Object.entries(b.where)) { const p = pos(who, y(mins(b.from)), y(mins(b.to)))
    g += b.type === 'meal' ? `<div class="abs b row" style="${p};background:${C.meal};color:#60683c">${esc(b.title)}<span>${range(b.from, b.to)}</span></div>`
      : `<div class="abs b ${/TBA/.test(loc) ? 'tba' : names(loc).length > 1 ? 'two' : ''}" style="${p};background:${fill(loc)}"><div class=n>${esc(b.title)}</div><div class=t>${range(b.from, b.to)}</div><div class=l>${dots(loc)}</div></div>` }
  g += `<div class="abs b row" style="${pos('all', y(end), y(end) + 56)};background:${C.jet};color:#fff">${esc(x.dismiss.title)}<span>${one(x.dismiss.time)}</span></div>`
  const w2 = (n - 1) * cw + (n - 2) * GAP_X, h = y(end) + 56 + 22
  const used = Object.keys(BUILDINGS).filter(k => x.blocks.some(b => Object.values(b.where).some(l => names(l).includes(k))))
  const key = [...used.map(k => [BUILDINGS[k][0], k]), ...(x.blocks.some(b => b.type === 'meal') ? [['#8b9556', 'Meals']] : [])]
  const alone = d.days.length === 1
  return [132 + 70 + (x.reminder ? 81 : 0) + h + (alone ? 196 : 0) + 34, `<header><img src="data:image/png;base64,${logo}"><div><small>${esc(d.title.replace(' Schedule', ''))}</small><b>${x.name}, ${x.date}</b></div></header>
<div class=leg>${key.map(([c, t]) => `<span><i style="background:${c}"></i>${t}</span>`).join('')}</div>${x.reminder ? `<div class="card rem">${x.reminder}</div>` : ''}
<div class=card style="height:${h}px"><div class="abs ens" style="left:${X0}px;width:${w2}px;top:14px">Cap City World</div><div class="abs ens" style="left:${X0 + w2 + GAP_X}px;width:${cw}px;top:14px">Cap City 2</div>
${n === 3 ? `<div class="abs pill" style="left:${X0}px;width:${cw}px;top:54px">BAT &amp; VE</div><div class="abs pill" style="left:${X0 + cw + GAP_X}px;width:${cw}px;top:54px">FE</div>` : ''}${g}</div>${alone ? `<div style="height:24px"></div>${info(d.info)}` : ''}`]
}
function overview(d) {
  const cell = v => v ? `<td class=meal>${v}</td>` : '<td class=meal style="color:#a3ad71">–</td>'
  const rows = d.days.map(x => { const m = n => { const bs = x.blocks.filter(b => b.title === n), who = b => ({ world: 'CCW', cc2: 'CC2', batve: 'BAT', fe: 'FE' })[Object.keys(b.where)[0]]
      return bs.length > 1 ? `<span style="font-size:17px">${bs.map(b => `${who(b)} ${range(b.from, b.to)}`).join('<br>')}</span>` : bs[0] && range(bs[0].from, bs[0].to) }
    return `<tr><td class=d><b>${x.name}</b><br>${x.date.replace(/^([A-Z][a-z]{2})[a-z]*/, '$1')}</td><td>${one(x.open.from)}</td><td><b>${one(x.blocks[0].from)}</b></td>${cell(m('Lunch'))}${cell(m('Dinner'))}<td><b>${one(x.dismiss.time)}</b></td></tr>` }).join('')
  return [132 + 30 + 62 + d.days.length * 104 + 24 + 172 + 34, `<style>.card{overflow:hidden;position:relative}.card:before{content:'';position:absolute;z-index:1;left:0;top:0;bottom:0;width:8px;background:#386374}table{border-collapse:collapse;width:100%;table-layout:fixed}th{font:600 19px/24px Figtree;color:#5b6166;height:58px;text-align:left;padding-left:20px}td{font:500 24px/30px Figtree;height:104px;border-top:1px solid #d7dade;white-space:nowrap;padding-left:20px}td b{font-weight:700}.d{font-size:21px;color:#5b6166}.d b{font-size:27px;color:#1d1e20}.d,th:first-child{padding-left:26px;width:180px}th.meal,td.meal{background:#eef1e4;color:#60683c}td.meal{font-weight:600}</style>
<header><img src="data:image/png;base64,${logo}"><div><small>${d.eyebrow.split(', ')[1]}</small><b>${esc(d.title.replace(' Schedule', ''))} Overview</b></div></header>
<div class=card style="margin-top:30px;margin-bottom:24px"><table><tr><th>Day</th><th style="width:140px">Opens</th><th style="width:136px">Start</th><th class=meal>Lunch</th><th class=meal>Dinner</th><th style="width:122px">Dismiss</th></tr>${rows}</table></div>${info(d.info)}`]
}
export function shot(html, height, out, scale = 2) {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'sched-')), f = path.join(tmp, 'p.html'), prof = path.join(tmp, 'prof')
  fs.mkdirSync(prof); fs.writeFileSync(path.join(prof, 'user.js'), `user_pref("ui.systemUsesDarkTheme",0);`)
  fs.writeFileSync(f, html + `<style>html{zoom:${scale}}</style>`)
  fs.rmSync(out, { force: true })
  execFileSync(FIREFOX, ['--headless', '--no-remote', '--profile', prof, `--window-size=${1000 * scale},${Math.ceil(height * scale)}`, '--screenshot', out, `file://${f}`], { stdio: 'ignore', timeout: 90000 })
  // Firefox may relaunch itself on a fresh profile and return early, so wait for the file
  const until = Date.now() + 60000
  while (!fs.existsSync(out)) { if (Date.now() > until) throw new Error(`no screenshot: ${out}`); Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 250) }
  Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 1000)
  fs.rmSync(tmp, { recursive: true, force: true })
}
if (process.argv[1].endsWith("render.mjs")) {
  const d = JSON.parse(fs.readFileSync(process.argv[2])), out = path.resolve(process.argv[3])
  d.days.forEach(check)
  fs.mkdirSync(out, { recursive: true })
  const save = (name, [height, html]) => { const f = path.join(out, `schedule-${name}.png`.toLowerCase().replaceAll(' ', '-')); shot(`<!doctype html><meta charset=utf8><style>${css}</style>${html}`, height, f); console.log(f, height) }
  if (d.days.length > 1) save('overview', overview(d))
  for (const x of d.days) save(`${x.name}-${x.date}`, day(d, x))
}
