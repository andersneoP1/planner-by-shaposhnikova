// Optional offline artwork generator. Node 24, @napi-rs/canvas 0.1.100, sharp 0.35.6.
// Run with 'node Scripts/bloom.cjs'. Xcode only needs the two finished PNGs.
const {createCanvas, Path2D} = require('@napi-rs/canvas')
const sharp = require('sharp')
const fs = require('node:fs')
const path = require('node:path')
const {sin, cos, PI, max, min} = Math
const size = 288, tiles = 8, side = size * tiles
const tau = PI * 2
const ease = value => {
  const x = max(0, min(1, value))
  return x*x*(3-2*x)
}
const gradient = (ctx, a, b, colors) => {
  const g = ctx.createLinearGradient(...a, ...b)
  colors.forEach(([stop, color]) => g.addColorStop(stop, color))
  return g
}
function curve(ctx, point, steps = 25, move = true) {
  const [x,y] = point(0)
  if (move) ctx.moveTo(x,y)
  else ctx.lineTo(x,y)
  for (let i=1; i<=steps; i++) ctx.lineTo(...point(i/steps))
}
function outline(ctx, color, width) {
  ctx.strokeStyle = color
  ctx.lineWidth = width
  ctx.stroke()
}

// Anchored leaves with a curved midrib and paired fine lateral veins.
function leaves(c) {
  for (const d of [
    'M353 586 Q366 435 288 269 Q383 427 362 588Z',
    'M355 517 Q302 466 166 471 Q289 470 356 524Z',
    'M348 438 Q370 394 482 375 Q372 398 349 446Z',
    'M357 552 Q392 508 492 504 Q378 520 358 558Z'
  ]) {
    const branch = new Path2D(d)
    c.fillStyle = '#ac986f'
    c.fill(branch)
    c.lineWidth = 1.6
    c.strokeStyle = '#796c50'
    c.stroke(branch)
  }
  for (const [x,y,ex,ey,w,bend] of [
    [224,471,44,407,31,31], [215,470,25,533,37,16],
    [254,476,107,578,26,-22], [171,480,57,568,18,3],
    [400,400,557,298,35,-14], [433,389,577,430,29,-23],
    [366,542,493,448,24,-22], [388,526,570,545,34,-24]
  ]) {
    const a = Math.atan2(ey-y,ex-x)
    function blade(t,u) {
      const l = sin(PI*t)
      const off = bend*l + w*u*l**.86*(1+.10*sin(t*10+x)+.045*sin(t*30+y))
      return [x+t*(ex-x)-sin(a)*off, y+t*(ey-y)+cos(a)*off]
    }
    c.beginPath()
    curve(c,t=>blade(t,1),52)
    curve(c,t=>blade(1-t,-1),52,false)
    c.fillStyle = gradient(c,blade(.5,-1),blade(.5,1),[
      [0,'#bdc09b'],[.42,'#a4aa7b'],[.51,'#ccd0a0'],[1,'#e6e4c2']])
    c.fill()
    outline(c,'#82764fd0',1.25)
    c.beginPath()
    curve(c,t=>blade(t,0))
    outline(c,'#82734fdb',1.9)
    for (const s of [-1,1]) {
      c.beginPath()
      for (let i=1; i<34; i++) {
        const t = i/37, end = t+min(.22+.06*sin(i+x),.82*(1-t))
        c.moveTo(...blade(t,0))
        c.quadraticCurveTo(...blade((end+t)/2,s*.25), ...blade(end,s*(.87+.11*sin(i*31))))
      }
      outline(c,s<0?'#78735083':'#997d5666',1)
    }
  }
}

// Each row is a whorl. The axis is tilted towards the viewer and a little left.
// Coordinates are length, half width and final inclination from that axis.
const rows = [
  [7,228,114,1.39], [8,217,100,1.15], [8,201,91,.95],
  [9,193,72,.73], [8,182,60,.56], [9,165,43,.39], [8,148,33,.24]
]
function drawPetal(c, ring, i, progress) {
  const [count, length, width, angle] = rows[ring]
  const id = i*83.65+ring*46.13
  const a = i*tau/count + ring*2.39 + .07*sin(id)
  const near = sin(a)
  const tilt = .126+.194*ease(progress/.72), view = Math.sqrt(1-tilt*tilt)
  const open = ease((progress-.042*ring-.039*(1+sin(id)))/(.83-.028*ring))
  const spread = .318-.034*ring + .028*sin(id) + (angle-.318+.034*ring+.052*cos(id*7))*open
  function point(t,u) {
    // The narrow foot bends first. The rolled rim uncurls independently.
    const fold = sin(u*7+id)+.52*sin(u*15-id)+.22*cos(u*29+id)
    const lip = (.023+.015*open)*fold + .035*u*sin(id*2) - .205*u**4
    const height = length*(1+.045*sin(4*id))*t*(1+lip)
    const arc = spread + .08*(1-open)*sin(PI*t) + .145*open*(t-.64)
    const w = width*(.55+.45*open)*sin(t*2.08)*(1+.052*sin(10*t+id+u))
    const curl = w*(.36+.64*open)*(.27*u*u + .069*fold + .12*u*sin(id))
    const r = 23-2.5*ring + height*sin(arc) - curl*cos(arc)
    const z = height*cos(arc) + curl*sin(arc)
    const tangent = w*(u+.12*t+.074*sin(t*5+id))
    return [r*cos(a)-tangent*near, view*(r*near+tangent*cos(a))-z*tilt]
  }
  const base = point(0,0), top = point(1,0)
  c.beginPath()
  curve(c,t=>point(t,-1))
  curve(c,t=>point(1,t*2-1),72,false)
  curve(c,t=>point(1-t,1),25,false)
  c.closePath()
  const light = near+.6*sin(id)>0
  c.fillStyle = gradient(c,base,top,[
    [0,'#a24e53'],[.35,light?'#cf7979':'#bf5b65'],
    [.7,light?'#efaca4':'#e89797'],[.93,light?'#fbe0d9':'#f8cec2'],[1,'#fff1ea']])
  c.fill()
  outline(c,'#ae5757e0',1.4)
  c.save()
  c.clip()
  // Soft pigment along folds. Every curve follows the surface it is drawn on.
  for (let j=0;j<21;j++) {
    const u = (j-10)/10
    c.beginPath()
    curve(c,t=>point(t,u+.05*sin(5*t+id+u)))
    outline(c, sin(u*7+id)>.15?'#87233715':'#fff7dd35',width*.115)
    c.beginPath()
    const reach = .78+.22*Math.abs(cos(j+id))
    curve(c,t=>point(.06+t*(reach-.06),u*(.62+.36*t)+.032*sin(t*9+id+j)))
    outline(c,j%3?'#a03c4862':'#8f35447a',.85)
  }
  c.restore()
  c.beginPath()
  curve(c,t=>point(.986,t*1.91-.955),55)
  outline(c,'#fff5e9c4',1.7)
}

function pollen(c, progress) {
  c.save()
  c.translate(0,-36)
  const amount = ease((progress-.45)/.5)
  if (amount === 0) { c.restore(); return }
  c.scale(1.09*amount,1.09*amount)
  for (let i=0;i<82;i++) {
    const a = i*2.4, r = 2.72*Math.sqrt(i)+1.5*sin(i)
    const x = cos(a)*r, y = sin(a)*r*.86
    c.beginPath()
    c.moveTo(.52*x,.46*y+10)
    c.lineTo(x,y)
    outline(c,'#984c2e',1.3)
    c.beginPath()
    c.ellipse(x,y,1.7,2.7+.75*sin(i),a,0,tau)
    c.fillStyle = i%3?'#fcd685':'#ffedac'
    c.fill()
    outline(c,'#a45631',.93)
  }
  c.restore()
}
async function render(progress) {
  const canvas = createCanvas(size*3,size*3)
  const c = canvas.getContext('2d')
  c.scale(canvas.width/600,canvas.width/600)
  c.lineJoin = c.lineCap = 'round'
  leaves(c)
  c.translate(286,283)
  c.scale(.91,.91)
  c.rotate(-.20)
  c.beginPath()
  c.ellipse(0,-17,18,23,0,0,tau)
  c.fillStyle = '#c97071'
  c.fill()
  for (let j=0;j<rows.length;j++) {
    const ids = Array.from({length:rows[j][0]},(_,i)=>i)
    const near = i => sin(i*tau/ids.length+j*2.39)
    ids.sort((a,b)=>near(a)-near(b))
    for (let i=0;i<ids.length;i++) {
      if (j===rows.length-1 && i===ids.length-3) pollen(c,progress)
      drawPetal(c,j,ids[i],progress)
    }
  }
  // A fixed paper grain keeps the dimples still as the corolla moves.
  const rgba = await sharp(canvas.toBuffer('image/png')).resize(size,size).raw().toBuffer()
  let seed = 1383
  for (let p=0;p<rgba.length;p+=4) {
    seed = (Math.imul(seed,16807)+7) >>> 0
    if (!rgba[p+3]) continue
    const x = p/4%size, y = Math.floor(p/(4*size))
    const grain = (seed/4294967296-.5)*16+3*sin(.37*x+sin(.4*y))*cos(.29*y)
    for (let ch=p;ch<p+3;ch++) rgba[ch] = min(255,max(0,Math.round(rgba[ch]+grain)))
  }
  return sharp(rgba,{raw:{width:size,height:size,channels:4}}).png().toBuffer()
}
async function main() {
  const grid = []
  const sample = process.argv.includes('--sample')
  const count = sample ? 4 : tiles*tiles
  for (let i=0;i<count;i++) {
    const input = await render(i/(count-1))
    grid.push({input,left:(i%tiles)*size,top:Math.floor(i/tiles)*size})
  }
  const png = (width,height,background) => sharp({create:{width,height,background,channels:4}})
    .composite(grid).png()
  if (sample) {
    await png(size*4,size,'#f4f1e9').toFile('.tmp/peonies.png')
    return
  }
  const root = path.join(__dirname,'../Resources/Assets.xcassets')
  const poster = path.join(root,'Peony.imageset')
  const frames = path.join(root,'PeonyBloom.imageset')
  fs.mkdirSync(frames,{recursive:true})
  fs.copyFileSync(path.join(poster,'Contents.json'),path.join(frames,'Contents.json'))
  await png(side,side,'#00000000').toFile(path.join(frames,'Art.png'))
  fs.writeFileSync(path.join(poster,'Art.png'),grid.at(-1).input)
}
main().catch(err=>{console.error(err); process.exitCode = 1})
