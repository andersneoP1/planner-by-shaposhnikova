// Optional rasterization of the original path artwork. Build uses the committed RGB PNGs.
const fs = require('node:fs/promises')
const sharp = require('sharp')
const root = 'Resources/Assets.xcassets'
const info = { author: 'xcode', version: 1 }

async function icon(name, [sky, dusk, shade, sun, edge]) {
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
    <defs>
      <linearGradient id="sky" x1="0" x2="0.76" y1="0" y2="1">
        <stop stop-color="#fffaf1"/><stop offset="1" stop-color="#${sky}"/>
      </linearGradient>
      <radialGradient id="wash" cx=".7" cy=".32" r=".57">
        <stop stop-color="#${edge}" stop-opacity=".8"/><stop offset="1" stop-color="#${edge}" stop-opacity="0"/>
      </radialGradient>
      <linearGradient id="paper" x2="0.55" y2="1">
        <stop stop-color="#${dusk}"/><stop offset="1" stop-color="#${shade}"/>
      </linearGradient>
      <linearGradient id="disc" x2="0.6" y2="1">
        <stop stop-color="#ffe6ac"/><stop offset="1" stop-color="#${sun}"/>
      </linearGradient>
    </defs>
    <rect width="1024" height="1024" fill="url(#sky)"/>
    <rect width="1024" height="1024" fill="url(#wash)"/>
    <circle cx="481" cy="355" r="181" fill="url(#disc)"/>
    <path d="M145 435Q145 392 190 401C330 415 419 459 497 556L497 824C405 743 293 695 185 692Q145 692 145 651Z" fill="url(#paper)"/>
    <path d="M526 824V556L805 268C851 221 921 267 885 330L618 774Q582 834 526 824Z" fill="url(#paper)"/>
    <path d="M526 824Q627 686 821 609L764 708C671 735 584 774 526 824Z" fill="#${dusk}"/>
    <path d="M167 727C269 731 378 770 497 846Q347 790 196 784Q167 783 167 755Z" fill="#${dusk}"/>
  </svg>`
  for (const preview of [false, true]) {
    const folder = root + '/' + name + (preview ? 'Preview.imageset' : '.appiconset')
    await fs.mkdir(folder, {recursive:true})
    const size = preview ? 144 : 1024
    await sharp(Buffer.from(svg)).resize(size).removeAlpha().png().toFile(folder + '/Art.png')
    const entry = preview ? {scale:'3x'} : {platform:'ios',size:'1024x1024'}
    const images = [{idiom:'universal', filename:'Art.png', ...entry}]
    await fs.writeFile(folder + '/Contents.json', JSON.stringify({images, info}, null, 2) + '\n')
  }
}

async function draw() {
  await fs.mkdir(root, {recursive:true})
  await fs.writeFile(root + '/Contents.json', JSON.stringify({info},null,2) + '\n')
  await icon('AppIcon', ['F2EBE2', '977AB1', '513A68', 'D28970', 'CBB7DE'])
  await icon('OceanIcon', ['E1E7F0', '7595BF', '294968', 'D98A7F', 'ADC6DC'])
  await icon('ForestIcon', ['EBEEE2', '95A775', '395841', 'CA8450', 'BCCBA7'])
}
draw().catch(error => { console.error(error); process.exitCode = 1 })
