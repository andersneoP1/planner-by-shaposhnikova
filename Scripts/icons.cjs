// Optional rasterization of the original path artwork. Build uses the committed RGB PNGs.
const fs = require('node:fs/promises')
const sharp = require('sharp')
const root = 'Resources/Assets.xcassets'
const info = { author: 'xcode', version: 1 }

async function icon(name, [sky, dusk, shade, sun, edge]) {
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
    <defs>
      <linearGradient id="sky" x1="0" x2="0.76" y1="0" y2="1">
        <stop stop-color="#${sky}"/><stop offset="1" stop-color="#${dusk}"/>
      </linearGradient>
      <linearGradient id="paper" x2="0.34" y2="1">
        <stop stop-color="#fff"/><stop offset="1" stop-color="#${edge}"/>
      </linearGradient>
      <linearGradient id="disc" x2="0.2" y2="1">
        <stop stop-color="#fff3ca"/><stop offset="1" stop-color="#${sun}"/>
      </linearGradient>
    </defs>
    <rect width="1024" height="1024" fill="url(#sky)"/>
    <circle cx="468" cy="374" r="189" fill="url(#disc)"/>
    <path d="M170 424C274 404 408 445 506 561Q529 589 538 681L539 843C443 748 342 715 207 709Q159 708 159 659V455Q159 432 170 424" fill="#${shade}" opacity=".28"/>
    <path d="M185 381C291 386 416 437 501 536L501 805C415 723 316 679 190 673Q149 671 149 628V419Q149 379 185 381" fill="url(#paper)"/>
    <path d="M501 805L501 536L763 280Q811 235 834 276Q850 308 822 348L596 785Q562 850 501 805" fill="#${shade}" opacity=".40"/>
    <path d="M501 805C536 824 580 816 606 783L874 342C915 273 838 217 785 271L501 536Z" fill="#fff"/>
    <path d="M501 805C532 735 600 626 768 581L821 571L742 704C650 723 579 757 501 805Z" fill="#${edge}" opacity=".8"/>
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
  await icon('AppIcon', ['B6ABFF', '45349D', '251E6F', 'FFAF6D', 'DDD9FF'])
  await icon('OceanIcon', ['51CDE7', '085298', '07336F', 'FFAC67', 'BDEAFF'])
  await icon('ForestIcon', ['69C7A1', '0A453F', '063630', 'FFC652', 'C5F6DE'])
}
draw().catch(error => { console.error(error); process.exitCode = 1 })
