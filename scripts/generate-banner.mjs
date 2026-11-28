import fs from 'node:fs'
import sharp from 'sharp'

const source = fs.readFileSync('public/references/aabb-location.png').toString('base64')
const svg = `
<svg width="1600" height="900" viewBox="0 0 1600 900" xmlns="http://www.w3.org/2000/svg">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="1" y2="1"><stop stop-color="#003196"/><stop offset=".62" stop-color="#003196"/><stop offset="1" stop-color="#003196"/></linearGradient>
    <linearGradient id="sand" x1="0" y1="0" x2="1" y2="0"><stop stop-color="#fff100"/><stop offset="1" stop-color="#fff100"/></linearGradient>
    <filter id="shadow" x="-30%" y="-30%" width="160%" height="170%"><feDropShadow dx="0" dy="18" stdDeviation="20" flood-color="#061321" flood-opacity=".38"/></filter>
    <clipPath id="screen"><rect x="430" y="188" width="670" height="382" rx="5"/></clipPath>
    <clipPath id="tabletScreen"><rect x="1140" y="385" width="268" height="360" rx="4"/></clipPath>
    <clipPath id="phoneScreen"><rect x="210" y="485" width="150" height="285" rx="10"/></clipPath>
  </defs>
  <rect width="1600" height="900" fill="url(#bg)"/>
  <circle cx="1370" cy="70" r="300" fill="#2c89d4" opacity=".2"/>
  <path d="M0 760 Q420 610 760 760 T1600 680 V900 H0Z" fill="#0b2843" opacity=".6"/>
  <path d="M0 820 Q400 700 800 820 T1600 760" fill="none" stroke="#f3bd22" stroke-width="3" opacity=".6"/>
  <text x="82" y="104" fill="#fff100" font-family="Arial,sans-serif" font-size="25" font-weight="700" letter-spacing="5">AABB COROMANDEL</text>
  <text x="80" y="225" fill="white" font-family="Arial,sans-serif" font-size="72" font-weight="900">VÔLEI NA AABB</text>
  <text x="80" y="301" fill="#fff100" font-family="Arial,sans-serif" font-size="76" font-weight="900">COROMANDEL, MG.</text>
  <rect x="80" y="340" width="485" height="7" fill="url(#sand)"/>
  <text x="80" y="397" fill="white" font-family="Arial,sans-serif" font-size="28" font-weight="700">AV. GOV. ISRAEL PINHEIRO, 710</text>
  <text x="80" y="438" fill="#d9e8f4" font-family="Arial,sans-serif" font-size="22">Centro • Coromandel, Minas Gerais</text>
  <rect x="80" y="490" width="430" height="78" rx="2" fill="#fff100"/>
  <text x="108" y="540" fill="#605b00" font-family="Arial,sans-serif" font-size="27" font-weight="900">VÔLEI • ESPORTE • COMUNIDADE</text>
  <text x="80" y="650" fill="#b7d5ea" font-family="Arial,sans-serif" font-size="17" font-weight="700" letter-spacing="2">ACESSE E ACOMPANHE</text>
  <text x="80" y="682" fill="white" font-family="Arial,sans-serif" font-size="24" font-weight="700">AABB COROMANDEL</text>

  <g filter="url(#shadow)">
    <rect x="400" y="150" width="730" height="455" rx="12" fill="#152331"/>
    <rect x="430" y="188" width="670" height="382" fill="#ffffff"/>
    <image href="data:image/png;base64,${source}" x="430" y="188" width="670" height="382" preserveAspectRatio="xMidYMid slice" opacity=".35" clip-path="url(#screen)"/>
    <rect x="430" y="188" width="670" height="382" fill="#003196" opacity=".82"/>
    <text x="470" y="240" fill="#fff100" font-family="Arial,sans-serif" font-size="16" font-weight="700">AABB COROMANDEL</text>
    <text x="470" y="310" fill="white" font-family="Arial,sans-serif" font-size="38" font-weight="900">Esporte e encontro</text>
    <text x="470" y="351" fill="#fff100" font-family="Arial,sans-serif" font-size="38" font-weight="900">em Coromandel.</text>
    <rect x="470" y="397" width="185" height="43" fill="#fff100"/>
    <text x="490" y="425" fill="#605b00" font-family="Arial,sans-serif" font-size="14" font-weight="700">ENCONTRE A AABB</text>
    <rect x="470" y="482" width="220" height="8" fill="#fff100"/><rect x="704" y="482" width="180" height="8" fill="#003196"/><rect x="898" y="482" width="150" height="8" fill="#605b00"/>
    <rect x="710" y="605" width="110" height="18" rx="9" fill="#152331"/>
  </g>
  <g filter="url(#shadow)">
    <rect x="1120" y="350" width="308" height="440" rx="19" fill="#172430"/>
    <rect x="1140" y="385" width="268" height="360" fill="#ffffff"/>
    <image href="data:image/png;base64,${source}" x="1140" y="385" width="268" height="360" preserveAspectRatio="xMidYMid slice" opacity=".22" clip-path="url(#tabletScreen)"/>
    <rect x="1140" y="385" width="268" height="360" fill="#003196" opacity=".88"/>
    <text x="1162" y="425" fill="#fff100" font-family="Arial,sans-serif" font-size="12" font-weight="700">AABB COROMANDEL</text>
    <text x="1162" y="478" fill="white" font-family="Arial,sans-serif" font-size="27" font-weight="900">PRÓXIMO</text>
    <text x="1162" y="507" fill="#fff100" font-family="Arial,sans-serif" font-size="27" font-weight="900">PONTO.</text>
    <rect x="1162" y="552" width="215" height="1" fill="#ffffff" opacity=".4"/><text x="1162" y="590" fill="white" font-family="Arial,sans-serif" font-size="15" font-weight="700">AABB  •  COROMANDEL</text><rect x="1162" y="625" width="120" height="32" fill="#fff100"/><text x="1177" y="646" fill="#605b00" font-family="Arial,sans-serif" font-size="11" font-weight="700">ACOMPANHAR</text>
  </g>
  <g filter="url(#shadow)">
    <rect x="185" y="450" width="200" height="370" rx="26" fill="#003196"/><rect x="210" y="485" width="150" height="285" fill="#ffffff"/>
    <image href="data:image/png;base64,${source}" x="210" y="485" width="150" height="285" preserveAspectRatio="xMidYMid slice" opacity=".18" clip-path="url(#phoneScreen)"/>
    <rect x="210" y="485" width="150" height="285" fill="#fff100" opacity=".94"/>
    <text x="230" y="535" fill="#605b00" font-family="Arial,sans-serif" font-size="12" font-weight="900">AABB</text><text x="230" y="566" fill="#605b00" font-family="Arial,sans-serif" font-size="23" font-weight="900">CORO</text><text x="230" y="591" fill="#003196" font-family="Arial,sans-serif" font-size="23" font-weight="900">MANDEL</text><rect x="230" y="625" width="104" height="2" fill="#605b00"/><text x="230" y="662" fill="#605b00" font-family="Arial,sans-serif" font-size="12" font-weight="700">COROMANDEL</text><text x="230" y="684" fill="#605b00" font-family="Arial,sans-serif" font-size="10">MINAS GERAIS</text>
  </g>
  <text x="1460" y="840" fill="#d9e8f4" font-family="Arial,sans-serif" font-size="14" text-anchor="end">COMPARTILHE NO WHATSAPP</text>
</svg>`

await sharp(Buffer.from(svg)).jpeg({ quality: 92, chromaSubsampling: '4:4:4' }).toFile('public/references/aabb-banner.jpg')
console.log('Banner criado em public/references/aabb-banner.jpg')
