/* Motion follows the Glass & Motion design system (PasteCopy/docs/design-system.md):
   springs from tokens.css, every animation starts from where things are now, input is never ignored or queued,
   things leave by shrinking toward where they came from, and a commit glints. */
const $ = (s, el = document) => el.querySelector(s)
const make = (tag, cls, text = '') => Object.assign(document.createElement(tag), { className: cls, textContent: text })
const calm = matchMedia('(prefers-reduced-motion: reduce)').matches
const css = getComputedStyle(document.documentElement)
const token = name => ({
  ms: parseFloat(css.getPropertyValue(`--${name}-ms`)), ease: css.getPropertyValue(`--${name}`).trim(),
  spec: css.getPropertyValue(`--${name}-spec`).trim().split(' ').map(Number),
})

// Animate to the last frame. With one frame, start from the element's current look, so a new move retargets a running one.
function move(el, frames, name = 'bouncy', keep = false) {
  if (frames.length === 1) { const s = getComputedStyle(el); frames = [{ transform: s.transform, opacity: s.opacity }, frames[0]] }
  el.getAnimations().forEach(a => a.cancel())
  if (calm) frames = [{ opacity: frames[0].opacity ?? 1 }, { opacity: frames.at(-1).opacity ?? 1 }] // cross-fade in place
  const t = token(name)
  return el.animate(frames, { duration: calm ? 150 : t.ms, easing: calm ? 'ease-out' : t.ease, fill: keep ? 'forwards' : 'none' })
}

// Reflow a list after `change`, sliding each child from where it was (mid-animation included) to its new place.
function flip(box, change) {
  const before = new Map([...box.children].map(c => [c, c.getBoundingClientRect()]))
  change()
  before.forEach((r, c) => {
    if (!c.isConnected || c.parentNode !== box || c.classList.contains('leaving')) return
    c.getAnimations().forEach(a => a.cancel())
    const n = c.getBoundingClientRect(), dx = r.left - n.left, dy = r.top - n.top
    if (Math.abs(dx) + Math.abs(dy) > 0.5) move(c, [{ transform: `translate(${dx}px,${dy}px)` }, { transform: 'none' }], 'smooth')
  })
}

// Leave: shrink to 0.97 and fade (motion.quick), then the rest of the list closes the gap (motion.smooth).
function dismiss(el) {
  if (el.classList.contains('leaving')) return
  el.classList.add('leaving')
  move(el, [{ transform: 'scale(.97)', opacity: 0 }], 'quick', true).onfinish = () => {
    const box = el.parentNode
    box ? flip(box, () => el.remove()) : el.remove()
  }
}

// Spring an element's anchor point (page coordinates) to a target that may keep moving. It reads the target every frame,
// so it lands where the target is now, not where it was at launch. Sets --k from 1 (start) to 0 (arrived).
function chase(el, from, target, { name = 'smooth', v = { x: 0, y: 0 }, done }) {
  const [d, b] = token(name).spec, w = 2 * Math.PI / d, z = 1 - b, p = { x: 0, y: 0 }
  let last = performance.now(), first, over = false
  const end = () => { if (!over) { over = true; done() } }
  const step = now => {
    const t = target()
    if (!t || calm) return end()
    const dt = Math.min(0.03, (now - last) / 1000), g = { x: t.x - from.x, y: t.y - from.y }; last = now
    for (const k of 'xy') { v[k] += (-w * w * (p[k] - g[k]) - 2 * z * w * v[k]) * dt; p[k] += v[k] * dt }
    const left = Math.hypot(g.x - p.x, g.y - p.y); first ??= Math.max(left, 1)
    el.style.translate = `${p.x}px ${p.y}px`
    el.style.setProperty('--k', Math.min(1, left / first))
    left < 0.5 && Math.hypot(v.x, v.y) < 30 ? end() : requestAnimationFrame(step)
  }
  requestAnimationFrame(step)
}
const page = (r, corner = 'top') => ({ x: r.left + scrollX, y: (corner === 'top' ? r.top : r.bottom) + scrollY })

// The glint: one sweep of light across something that just committed. Reduce Motion turns it into a brighten (in CSS).
function glint(el) {
  el.classList.remove('lit'); void el.offsetWidth; el.classList.add('lit')
  setTimeout(() => el.classList.remove('lit'), 650)
}

/* ---------- Cubby: anything you copy lands in the drawer ---------- */
if ($('.drawer')) {
  const drawer = $('.drawer'), list = $('.clips')
  const clean = link => { // the app's Link Cleaner, with a shorter list of trackers
    const u = new URL(link), bad = [...u.searchParams.keys()].filter(k => /^(utm_|fbclid|gclid|si$|igsh)/.test(k))
    bad.forEach(k => u.searchParams.delete(k))
    return [u.href, bad.length]
  }
  const write = t => navigator.clipboard?.writeText(t).catch(() => {})

  function card(text, kind) {
    let note = `${text.length} characters`
    if (kind === 'link') { const [url, n] = clean(text); text = url.replace('https://', ''); note = `${n} trackers removed` }
    const old = [...list.children].find(c => c.dataset.text === text && !c.classList.contains('leaving'))
    if (old) return old // copying the same thing again moves it to the top
    const c = make('button', 'clip'), span = make('span', kind === 'secret' ? 'blur' : '', text), small = make('small', '', note)
    c.dataset.text = text
    if (kind === 'colour') { const i = make('i', ''); i.style.background = text; c.append(i); small.textContent = 'Colour' }
    c.append(span, small)
    c.onclick = () => { write(text); flip(list, () => list.prepend(c)); glint(c) }
    if (kind === 'secret') {
      const end = Date.now() + 600e3, tick = () => {
        const s = Math.ceil((end - Date.now()) / 1000)
        if (!c.isConnected || c.classList.contains('leaving')) return clearInterval(timer)
        if (s <= 0) return dismiss(c)
        small.textContent = `Deletes itself in ${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`
      }
      const timer = setInterval(tick, 1000); tick()
    }
    return c
  }

  // `from` is the scrap you clicked: a copy of it flies to the card, following the card if the list moves under it.
  function add(text, kind, from) {
    const c = card(text, kind), fresh = !c.isConnected
    flip(list, () => {
      list.prepend(c)
      ;[...list.children].slice(12).forEach(x => x.remove())
    })
    if (!from) return fresh && glint(c)
    const a = from.getBoundingClientRect(), ghost = from.cloneNode(true)
    ghost.classList.add('fly'); ghost.inert = true
    ghost.style.cssText = `left:${a.left + scrollX}px;top:${a.top + scrollY}px;width:${from.offsetWidth}px`
    document.body.append(ghost)
    c.style.opacity = 0
    chase(ghost, page(a), () => c.isConnected && page(c.getBoundingClientRect()), {
      name: 'glide', v: { x: 0, y: -900 }, // thrown up a little, so it arcs into the drawer
      done: () => { ghost.remove(); c.style.opacity = ''; glint(c) },
    })
  }

  for (const [t, k] of [['Table for four, 7:30, by the window'], ['The spare key is with Priya'], ['#FFB547', 'colour'], ['Boiler pressure should sit at 1.5 bar']]) list.append(card(t, k))
  document.querySelectorAll('.scrap').forEach(s => s.onclick = () => {
    drawer.classList.remove('shut')
    write(s.dataset.kind === 'link' ? clean(s.dataset.copy)[0] : s.dataset.copy)
    add(s.dataset.copy, s.dataset.kind, s)
  })
  addEventListener('copy', () => { const t = String(getSelection()).trim(); if (t) { drawer.classList.remove('shut'); add(t) } })
  addEventListener('keydown', e => {
    if (e.shiftKey && (e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 'v') { e.preventDefault(); drawer.classList.toggle('shut') }
    if (e.key === 'Escape') drawer.classList.add('shut')
  })
}

/* ---------- Glint: drag a box anywhere on the page and it's captured ---------- */
if ($('.glint')) {
  const root = document.documentElement, pops = document.body.appendChild(make('div', 'pops'))
  let box, start, dragged

  const draw = r => {
    const { w, h } = r, c = Math.min(26, w / 3, h / 3), q = Math.min(12, c)
    Object.assign(box.style, { left: r.x + 'px', top: r.y + 'px', width: w + 'px', height: h + 'px' })
    const d = `M0,${c} V${q} Q0,0 ${q},0 H${c} M${w - c},0 H${w - q} Q${w},0 ${w},${q} V${c} M${w},${h - c} V${h - q} Q${w},${h} ${w - q},${h} H${w - c} M${c},${h} H${q} Q0,${h} 0,${h - q} V${h - c}`
    $('svg', box).innerHTML = `<path class="halo" d="${d}"/><path d="${d}"/>` // the halo keeps it visible on the solid footer
    $('span', box).textContent = `${Math.round(w)} × ${Math.round(h)}`
  }
  const open = () => { box = make('div', 'box'); box.innerHTML = '<svg class="pen"></svg><span></span>'; document.body.append(box) }
  const shut = () => { box?.remove(); box = start = null }
  const rect = (a, b) => ({ x: Math.min(a.x, b.x), y: Math.min(a.y, b.y), w: Math.abs(a.x - b.x), h: Math.abs(a.y - b.y) })
  const at = e => ({ x: Math.max(0, Math.min(root.clientWidth, e.pageX)), y: Math.max(0, Math.min(document.body.offsetHeight, e.pageY)) })

  function capture(r) {
    const small = innerWidth <= 1000
    const k = Math.min((small ? 170 : 250) / r.w, (small ? 130 : 190) / r.h, 2), pop = make('div', 'pop'), view = make('div', 'view')
    // A capture is a copy of the page, frozen as it looked: sizes that follow the window (vw, svh) are copied as pixels,
    // so resizing the window later doesn't move anything inside it.
    const src = [...document.querySelectorAll('body > header, body > main, body > footer')], copy = src.map(n => n.cloneNode(true))
    const all = list => list.flatMap(n => [n, ...n.querySelectorAll('*')]), was = all(src), now = all(copy)
    was.forEach((el, i) => { now[i].style.fontSize = getComputedStyle(el).fontSize; if (el.offsetHeight) now[i].style.minHeight = el.offsetHeight + 'px' })
    view.append(...copy)
    view.inert = true
    view.style.cssText = `width:${root.clientWidth}px;transform:scale(${k}) translate(${-r.x}px,${-r.y}px)`
    pop.style.cssText = `width:${r.w * k + 8}px;height:${r.h * k + 8}px`
    const x = make('button', '', '×'); x.ariaLabel = 'Dismiss'; x.onclick = () => dismiss(pop)
    pop.append(view, x)
    flip(pops, () => pops.prepend(pop))
    ;[...pops.children].filter(p => !p.classList.contains('leaving')).slice(3).forEach(dismiss)
    // It grows out of the area you captured into the corner (motion.bouncy), then glints: it's on your clipboard.
    const b = pop.getBoundingClientRect()
    pop.style.transformOrigin = '0 0'
    move(pop, [{ transform: `translate(${r.x - scrollX - b.left}px,${r.y - scrollY - b.top}px) scale(${1 / k})` }, { transform: 'none' }]).onfinish = () => glint(pop)

    // Further down the page a capture would cover text, so it leaves by itself unless you're on it or have pinned it.
    const leave = () => setTimeout(() => {
      if (pop.parentNode !== pops) return
      if (pop.matches(':hover') || (!small && scrollY < innerHeight / 2)) return leave()
      dismiss(pop)
    }, 6000)
    leave()

    // Drag a capture to pin it anywhere on screen. Let go mid-swipe and it carries on, then settles inside the window (motion.push).
    pop.onpointerdown = e => {
      e.stopPropagation(); if (e.target === x || pop.classList.contains('leaving')) return
      const b = pop.getBoundingClientRect(), dx = e.clientX - b.left, dy = e.clientY - b.top
      let v = { x: 0, y: 0 }, t = e.timeStamp, cx = e.clientX, cy = e.clientY
      pop.setPointerCapture(e.pointerId)
      pop.getAnimations().forEach(a => a.finish())
      pop.style.translate = ''
      pop.onpointermove = m => {
        if (pop.parentNode === pops) flip(pops, () => { pop.classList.add('pinned'); document.body.append(pop); pop.setPointerCapture(e.pointerId) })
        const dt = Math.max(1, m.timeStamp - t) / 1000
        v = { x: (m.clientX - cx) / dt, y: (m.clientY - cy) / dt }; t = m.timeStamp; cx = m.clientX; cy = m.clientY
        pop.style.left = m.clientX - dx + 'px'; pop.style.top = m.clientY - dy + 'px'
      }
      pop.onpointerup = pop.onpointercancel = u => {
        pop.onpointermove = null
        if (!pop.classList.contains('pinned')) return
        if (u.timeStamp - t > 80) v = { x: 0, y: 0 } // held still before letting go: no fling
        const r = pop.getBoundingClientRect(), m = 12
        const to = { x: Math.max(m, Math.min(innerWidth - r.width - m, r.left + v.x * 0.12)), y: Math.max(m, Math.min(innerHeight - r.height - m, r.top + v.y * 0.12)) }
        chase(pop, { x: r.left, y: r.top }, () => to, { name: 'push', v, done: () => {
          pop.style.left = to.x + 'px'; pop.style.top = to.y + 'px'; pop.style.translate = ''
        } })
      }
    }
  }

  // A box only starts once the pointer has moved, so links and buttons still click.
  addEventListener('pointerdown', e => { dragged = false; if (!e.button && e.pointerType !== 'touch') { shut(); start = at(e) } })
  addEventListener('pointermove', e => {
    if (!start) return
    const r = rect(start, at(e))
    if (!dragged) { if (r.w + r.h < 8) return; dragged = true; open(); root.setPointerCapture(e.pointerId) }
    draw(r)
  })
  addEventListener('pointerup', e => {
    if (!start) return
    const r = rect(start, at(e)); shut()
    if (dragged && r.w > 20 && r.h > 20) capture(r)
  })
  addEventListener('pointercancel', shut)
  addEventListener('keydown', e => { if (e.key === 'Escape') { shut(); const p = $('.pop:not(.leaving)', pops); p && dismiss(p) } })
  addEventListener('dragstart', e => e.preventDefault())
  addEventListener('click', e => {
    if (dragged) { e.preventDefault(); e.stopPropagation(); dragged = false; return }
    if (e.pointerType !== 'touch' || e.target.closest('a,button,.pop')) return // touch: tap to capture, so scrolling still works
    const p = at(e); capture({ x: Math.max(0, Math.min(root.clientWidth - 180, p.x - 90)), y: Math.max(0, p.y - 70), w: 180, h: 140 })
  }, true)

  // Show how it's done once: box the fish.
  document.fonts.ready.then(() => setTimeout(() => {
    if (start || pops.children.length || scrollY > 200) return
    const d = $('.desk').getBoundingClientRect(), k = d.width / 1440
    const r = { x: d.left + 530 * k, y: d.top + scrollY + 132 * k, w: 208 * k, h: 160 * k }
    if (calm) return capture(r)
    open()
    const mine = box, t0 = performance.now(), step = t => {
      if (box !== mine) return
      const p = Math.min(1, (t - t0) / 700), e = 1 - (1 - p) ** 3
      draw({ ...r, w: r.w * e, h: r.h * e })
      if (p < 1) return requestAnimationFrame(step)
      setTimeout(() => { if (box === mine) { shut(); capture(r) } }, 350)
    }
    requestAnimationFrame(step)
  }, 900))
}

/* ---------- Scene Stash: tear the stub, the film joins tonight ---------- */
if ($('.ticket')) {
  const films = [['A Trip to the Moon', 1902, 15], ['Sherlock Jr.', 1924, 45], ['Nosferatu', 1922, 95], ['Metropolis', 1927, 153]]
  const hero = $('.hero'), ticket = $('.ticket'), stub = $('.stub'), ul = $('.night ul')
  const clock = m => `${String(Math.floor(m / 60) % 24).padStart(2, '0')}:${String(m % 60).padStart(2, '0')}`
  let i = 0, now = 20 * 60
  const row = (t, text) => { const li = make('li', ''); li.append(make('time', '', clock(t)), make('span', '', text)); return li }

  function bill(f) {
    const li = row(now, f[0]); now += f[2]; i++
    const end = row(now, 'Lights up'); end.className = 'end'
    flip(ul, () => { $('.end', ul)?.remove(); ul.append(li, end) })
    return li
  }
  function deal() {
    const f = films[i]
    $('.meta').textContent = f ? `${f[1]} · ${f[2]} min` : 'Four films'
    $('.film').textContent = f ? f[0] : 'That’s your night.'
    $('.when').textContent = f ? `Starts at ${clock(now)}` : `Lights up at ${clock(now)}`
    stub.textContent = f ? 'Tear here' : 'Start again'
  }
  // Each tear acts at once. The torn ticket is a copy that finishes its trip on its own, so you can keep tearing.
  function tear() {
    const f = films[i]
    if (!f) { i = 0; now = 20 * 60; flip(ul, () => ul.replaceChildren()); deal() }
    else {
      const ghost = ticket.cloneNode(true)
      ghost.classList.add('fly'); ghost.inert = true
      ghost.style.cssText = `left:${ticket.offsetLeft}px;top:${ticket.offsetTop}px;width:${ticket.offsetWidth}px`
      hero.append(ghost)
      const h = page(hero.getBoundingClientRect()) // the ticket pivots on its bottom-left corner, so that's the point that travels
      const from = { x: h.x + ticket.offsetLeft, y: h.y + ticket.offsetTop + ticket.offsetHeight }
      $('.stub', ghost).animate([{ rotate: '0deg' }, { rotate: '13deg', translate: '14px 6px', offset: 0.3 }, { rotate: '70deg', translate: '260px 200px', opacity: 0 }],
        { duration: calm ? 1 : 520, easing: 'cubic-bezier(.5,0,.8,.6)', fill: 'forwards' }) // the stub falls away: gravity, not a spring
      const li = bill(f); li.style.opacity = 0
      chase(ghost, from, () => li.isConnected && page(li.getBoundingClientRect(), 'bottom'), {
        v: { x: 0, y: -500 },
        done: () => { ghost.remove(); if (li.isConnected) { li.style.opacity = ''; glint(li) } },
      })
    }
    deal()
    move(ticket, [{ transform: 'translateY(70px) rotate(-10deg)', opacity: 0 }, { transform: 'rotate(-4deg)', opacity: 1 }])
  }
  let x0 = null // pull the stub to the right, or click it
  stub.onpointerdown = e => x0 = e.clientX
  stub.onpointermove = e => { if (x0 !== null && e.clientX - x0 > 40) { x0 = null; tear(); stub.dataset.pulled = 1 } }
  stub.onpointerup = stub.onpointerleave = () => x0 = null
  stub.onclick = () => stub.dataset.pulled ? delete stub.dataset.pulled : tear()
  bill(films[0]); deal()
}

/* ---------- Deployed sites: say which version the download button gets ---------- */
// The Worker reads the same source the app updates from (Sparkle's appcast, or the App Store), so this always matches.
// data-latest holds the line to show, with {version}, {size} and {os} filled in from /latest.json.
if (document.body.dataset.latest) {
  fetch('/latest.json').then(r => r.ok ? r.json() : null).then(l => {
    if (l?.soon) { // in review: the Worker's /download goes to GitHub until the App Store has it
      $('.btn').textContent = 'See it on GitHub'
      $('.cta .small').textContent = 'Coming soon to the App Store. Free, for iPhone.'
      return
    }
    if (!l?.version) return
    const v = $('.ver'), size = l.size ? ` · ${(l.size / 1e6).toFixed(1)} MB` : ''
    v.textContent = `v${l.version}`; v.href = l.notes; v.title = `What’s new in ${l.version}`; v.hidden = false
    $('.cta .small').textContent = document.body.dataset.latest
      .replace('{version}', l.version).replace('{size}', size).replace('{os}', parseInt(l.minimumSystemVersion) || 26)
  }).catch(() => {})
}
