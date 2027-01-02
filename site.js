const one = selector => document.querySelector(selector)
const reduce = matchMedia('(prefers-reduced-motion: reduce)')
const track = one('.track')
track.append(...Array.from(track.children, tile => tile.cloneNode(true)))
const motion = document.createElement('button')
motion.id = 'motion'
motion.textContent = 'Ⅱ  Pause motion'
one('.strip').after(motion)
motion.onclick = () => {
  const paused = document.body.classList.toggle('paused')
  motion.textContent = paused ? '▶  Resume motion' : 'Ⅱ  Pause motion'
  if (paused) one('video').pause()
}
const canvas = one('canvas')
const ctx = canvas.getContext('2d')
function waves() {
  const w = canvas.width = canvas.clientWidth * 2
  const h = canvas.height = canvas.clientHeight * 2
  for (const side of [-1,1]) {
    ctx.save()
    if (side === 1) { ctx.translate(w,h); ctx.rotate(Math.PI) }
    const tint = ctx.createLinearGradient(0,0,w*.46,0)
    tint.addColorStop(0,'#ff254d')
    tint.addColorStop(.48,'#ec0028')
    tint.addColorStop(1,'#fa003300')
    ctx.strokeStyle=tint
    ctx.globalCompositeOperation='lighter'
    for(let i=0;i<115;i++){
      const t=i/115
      ctx.lineWidth=1.3
      ctx.globalAlpha=.03+.21*Math.pow(Math.sin(t*Math.PI),4)
      ctx.beginPath()
      ctx.moveTo(-10,h*(.25+.62*t))
      ctx.bezierCurveTo(w*.21,h*(1.18-.81*t),w*.19,h*(.08+.7*t),w*.48,h*(.38+.29*t))
      ctx.stroke()
    }
    ctx.restore()
  }
}
new ResizeObserver(waves).observe(canvas)
const video = one('video')
let manualPause = false
let autoPause = false
video.addEventListener('pause',()=>{if(!autoPause) manualPause=true})
video.addEventListener('play',()=>{manualPause=false})
new IntersectionObserver(([entry])=>{
  autoPause = !entry.isIntersecting
  if(autoPause) video.pause()
  else if(!manualPause && !reduce.matches && !document.body.classList.contains('paused') && !navigator.connection?.saveData) video.play().catch(()=>{})
},{threshold:.35}).observe(video)
document.querySelectorAll('.switch button').forEach(button => {
  button.onclick = () => {
    one('.switch [aria-pressed=true]').setAttribute('aria-pressed','false')
    button.setAttribute('aria-pressed','true')
    one('#view').src = button.dataset.image
    one('#view').alt = 'Scarrlett '+button.textContent
  }
})
one('.note').onclick = () => {one('#install').open=true}
// Keep a working static link when the API is unavailable or rate limited.
fetch('https://api.github.com/repos/SirrCartierr/Scarrlett/releases/latest')
  .then(r=>r.json()).then(release=>{
    const tag=release.tag_name
    if(release.draft || release.prerelease || !/^v\d+\.\d+\.\d+$/.test(tag))return
    const file='Scarrlett-'+tag.slice(1)+'.zip'
    const url='https://github.com/SirrCartierr/Scarrlett/releases/download/'+tag+'/'+file
    if(!release.assets.some(a=>a.browser_download_url===url && a.state==='uploaded'))return
    document.querySelectorAll('[data-mac]').forEach(a=>a.href=url)
    one('#version').textContent=tag
  }).catch(()=>{})
