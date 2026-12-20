// The looping demo in the first screen. One clock drives it: draw(t) sets the whole scene for time t,
// so pausing only means stopping the clock. The sentences are real output of the app.
{
  const SAMPLES = [
    { heard: '帮我把这个 pull request merge 掉，然后跑一下 backend 的 check。',
      raw: '帮我把这个 pull request merge 掉，然后跑一下 backend the chest。',
      polished: '帮我把这个 pull request merge 掉，然后跑一下 backend 的 test。' },
    { heard: 'Um so I think we should um ship the fix today, and ah, write the release notes tomorrow.',
      raw: 'Um so I think we should um ship the fix today, and ah, write the release notes tomorrow.',
      polished: 'I think we should ship the fix today, and write the release notes tomorrow.' },
  ]
  const HEAR = 900, RELEASE = 5200, RAW = 5600, TYPED = 7500, REST = 9700, END = 11500   // milliseconds
  const demo = document.querySelector('.desk'), button = document.querySelector('.cap button')
  const part = Object.fromEntries([...demo.querySelectorAll('[data-part]')].map(one => [one.dataset.part, one]))
  const words = demo.dataset   // the badge texts, in the language of the page
  const set = (node, text) => { if (node.textContent !== text) node.textContent = text }

  function draw(t) {
    const one = SAMPLES[Math.floor(t / END) % SAMPLES.length], now = t % END
    const step = now < HEAR ? 'idle' : now < RELEASE ? 'hear' : now < RAW ? 'transcribe' : now < TYPED ? 'polish' : now < REST ? 'typed' : 'rest'
    if (demo.dataset.step !== step) demo.dataset.step = step
    if (step !== 'idle' && step !== 'rest') set(part.title, words[step])
    const heard = one.heard.slice(0, Math.ceil(one.heard.length * (now - HEAR) / (RELEASE - HEAR - 400)))
    set(part.live, step === 'hear' ? (heard.length > 60 ? '…' + heard.slice(-60) : heard) : '')   // the app shows the last 60 too
    set(part.raw, now < RAW ? '' : one.raw)
    set(part.polished, now < TYPED ? '' : one.polished)
    set(part.field, now < TYPED ? '' : one.polished)
    part.rawRow.classList.toggle('on', step === 'hear' || step === 'transcribe')
    part.polishedRow.classList.toggle('on', step === 'polish')
  }

  let time = 0, last = 0, timer = 0, visible = true
  let playing = !matchMedia('(prefers-reduced-motion: reduce)').matches
  function tick() {
    const now = performance.now()
    time += now - last
    last = now
    draw(time)
  }
  function update() {
    set(button, playing ? button.dataset.pause : button.dataset.play)
    const run = playing && visible && !document.hidden
    if (run && !timer) { last = performance.now(); timer = setInterval(tick, 60) }
    if (!run && timer) { clearInterval(timer); timer = 0 }
  }
  button.hidden = false
  button.onclick = () => { playing = !playing; update() }
  document.addEventListener('visibilitychange', update)
  new IntersectionObserver(([one]) => { visible = one.isIntersecting; update() }).observe(demo)
  update()
}
