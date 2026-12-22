// The raid panel: what to do now, and the numbers of the safe while it is being cracked.
const root = document.getElementById('panel')

function h(tag, cls, ...kids) {
  const el = document.createElement(tag)
  if (cls) el.className = cls
  el.append(...kids)
  return el
}
const two = (n) => String(n).padStart(2, '0')
const row = (label, value) => h('div', 'mrow', h('span', '', label), h('b', '', value))
const hint = (keys, text) => h('div', 'hint', ...keys.map((k) => h('kbd', '', k)), h('span', '', text))

function dial(d) {
  const nums = d.numbers.map((n, i) => h('b', i + 1 === d.at ? 'num on' : 'num', two(n)))
  const box = h('div', 'dial ' + d.state, h('div', 'nums', ...nums))
  if (d.state === 'wrong') box.append(h('div', 'msg', '✕ ' + d.wrong))
  box.append(hint(['W', 'S'], d.up), hint(['A', 'D'], d.side), hint(['Enter'], d.enter), hint(['Backspace'], d.quit))
  return box
}

function draw(d) {
  const parts = [h('h1', '', d.title), h('div', 'status', d.status)]
  for (const [label, value] of d.rows || []) parts.push(row(label, value))
  if (d.code) parts.push(row(d.code.label, d.code.numbers.map(two).join(' - ')))
  if (d.dial) parts.push(dial(d.dial))
  root.className = ['right', 'left', 'top-left', 'top'].includes(d.position) ? d.position : 'right'
  root.replaceChildren(...parts)
}

window.addEventListener('message', ({ data }) => {
  if (data.action === 'hide') root.hidden = true
  if (data.action === 'panel') { draw(data); root.hidden = false }
})
