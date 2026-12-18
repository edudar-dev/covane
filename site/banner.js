import { circuits } from "./circuits.js";

// Pine positions and layers follow the supplied panorama.
function forest(trees) {
  return trees.map(([x, y, scale]) =>
    `<use href="#landscape-pine" transform="translate(${x} ${y}) scale(${scale})"/>`).join("");
}

export const banner = `<div class="spread">
  <h2 class="headline">Coverage reports<br>and <em>history for LLVM</em></h2>
  <div class="panorama"><svg class="scene" viewBox="0 0 480 180" shape-rendering="crispEdges" aria-hidden="true">
  <defs>
    <path id="landscape-pine" d="M0 0h1v5h1v3h2v2h-2v2h2v2h2v2h-3v2h2v2h2v2h2v2h-7v6h-3v-6h-7v-2h2v-2h2v-2h2v-2h-3v-2h2v-2h2v-2h-2v-2h2v-3h1z"/>
    <path id="landscape-cloud" d="M0 0h6v-2h8v-3h4v-4h4v-2h9v2h5v4h5v-2h7v2h4v3h9v2h7v2h-68zM-9 5h13v1h-13zM9 5h22v2h-22zM53 6h9v1h-9z"/>
    <g id="landscape-bloom">
      <path fill="var(--tile)" d="M0 0v-6h2v3h2v-2h2v3h-2v2zM-4 0v-3h-3v-2h4v2h1v3z"/>
      <path fill="var(--brand)" d="M-1-9h4v3h-4zM6-5h3v2h-3zM-7-7h2v2h-2z"/>
      <path fill="var(--mark)" d="M0-10h2v2h-2zM-5-6h1v2h-1z"/>
    </g>
    <path id="landscape-star" d="M0-4h1v3h1v1h2v1h-2v1h-1v3h-1v-3h-1v-1h-2v-1h2v-1h1z"/>
  </defs>
  <g fill="var(--cloud)">
    <use href="#landscape-cloud" transform="translate(238 49) scale(.6)"/>
    <use href="#landscape-cloud" transform="translate(378 53) scale(.85)"/>
    <use href="#landscape-cloud" x="241" y="74"/>
    <use href="#landscape-cloud" x="438" y="71"/>
    <use href="#landscape-cloud" x="-48" y="103"/>
  </g>
  <g fill="oklch(99% 0.005 var(--hue))">
    <path d="M257 88h5v-4h6v-2h18v2h6v4h5v4h4v7h2v17h-2v7h-4v4h-5v4h-6v2h-18v-2h-6v-4h-5v-4h-4v-7h-2v-17h2v-7h4z"/>
    <use class="high-stars" href="#landscape-star" x="300" y="32"/>
    <use href="#landscape-star" x="361" y="74"/>
    <use class="high-stars" href="#landscape-star" x="419" y="55"/>
    <use href="#landscape-star" x="248" y="91"/>
    <path class="high-stars" d="M264 23h2v2h-2zM335 19h2v2h-2zM368 38h2v2h-2zM400 91h2v2h-2z"/>
  </g>
  <path fill="var(--haze)" d="M239 106h7v-2h16v2h7v2h-30zM288 99h29v2h-29zM274 116h41v2h-41z"/>
  <path fill="var(--far)" d="M-800 142H96v5h58v-4h21v-3h9v-4h12v-5h8v-4h8v-5h6v-3h7v4h4v3h6v4h10v3h8v-5h6v-3h6v-4h4v3h5v4h8v3h19v-8h78v-8h14v-6h9v-4h6v-5h4v-4h7v5h6v4h8v5h12v-8h9v-4h9v-6h7v-7h8v-4H1200v99H-800z"/>
  <path fill="var(--ridge)" d="M-800 132H1v4h10v4h11v5h9v3h13v5h25v4h43v-2h19v-3h15v-3h20v2h12v3h21v-3h8v-4h9v-3h8v-3h10v-3h10v4h9v4h11v4h24v-6h8v-6h12v-7h16v-4h88v-7h11v-4h8v-4h10v-4h9v-5h7v-4H1200v81H-800z"/>
  <g fill="var(--ridge)">
${forest([[-75, 71, 3], [-53, 98, 1.5], [-43, 86, 2], [17, 127, 0.8], [29, 137, 0.6], [213, 135, 0.6], [224, 127, 0.8], [232, 132, 0.6], [417, 101, 1], [427, 89, 1.4], [436, 99, 0.8], [457, 69, 1.5], [466, 80, 1], [514, 57, 2], [539, 31, 3], [562, 46, 2]])}  </g>
  <path fill="var(--woods)" d="M-800 144H15v5h12v4h8v4h11v4h21v4h36v4h30v4h39v-3h25v-4h13v-4h23v-3h13v-4h11v-4h17v-9h133v-9h22v-6h19v-8h10v-6H1200v67H-800z"/>
  <g fill="var(--woods)">
${forest([[-102, 35, 4.7], [-68, 102, 2], [-44, 66, 3.5], [-20, 78, 3], [2, 89, 2.5], [15, 127, 1.2], [27, 142, 0.7], [37, 140, 0.9], [49, 142, 1], [69, 154, 0.6], [84, 150, 0.8], [193, 158, 0.6], [230, 143, 0.9], [244, 135, 1], [257, 111, 1.7], [270, 127, 1], [424, 97, 1.8], [444, 64, 2.8], [463, 77, 1.8], [486, 36, 3.4], [510, 68, 2], [527, 56, 2.6], [560, 14, 4.5]])}  </g>
  <path fill="var(--tile)" d="M-800 157H13v5h11v5h17v5h21v3h25v3h24v2H-800zM237 180v-5h8v-6h11v-5h12v-9h-5v-12h6v-5h17v-4h21v-2h92v3h17v4h22v-5h13v-5H1200v51z"/>
  <g fill="var(--tile)">
${forest([[-88, 79, 3.6], [-57, 57, 4.2], [-30, 121, 2], [-13, 97, 3], [12, 125, 1.6], [23, 148, 1], [456, 93, 2], [480, 53, 3.5], [501, 79, 2.3], [533, 68, 3], [570, 53, 4]])}  </g>
  <path fill="oklch(41% 0.066 var(--hue))" d="M263 143h6v-5h17v-4h21v-2h92v3h17v4h22v5h-42v-3h-15v4h-48v-3h-19v4h-17v4h-11v9h-6v-6h-7v-3h-10zM269 157h5v6h-5zM304 152h12v4h-12zM296 156h5v8h-5zM356 150h21v3h-21z"/>
  <path fill="var(--brand)" d="M263 143h6v-5h17v-4h21v-2h92v3h17v4h-26v-3h-71v2h-23v4h-17v3h-16zM272 147h6v3h-6zM292 145h5v2h-5z"/>
  <path fill="var(--mark)" d="M269 138h17v-4h21v-2h47v2h-45v2h-17v4h-23zM263 143h9v2h-9z"/>
  <path fill="oklch(33% 0.05 var(--hue))" d="M309 132h42v2h-42zM375 132h16v2h-16zM337 159h6v3h-6zM326 163h6v9h-3v-5h-3zM396 147h9v3h-9zM409 147h8v6h-4v6h-4zM269 172h9v3h-9zM366 167h21v2h-21z"/>
  <use href="#landscape-bloom" x="299" y="135"/>
  <use href="#landscape-bloom" x="410" y="137"/>
  <use href="#landscape-bloom" transform="translate(281 139) scale(.65)"/>
  <use href="#landscape-bloom" transform="translate(424 140) scale(.7)"/>

  <g class="lookout" transform="translate(331 92) scale(.625)" fill="var(--ink)">
    <path d="M8 0h4v4h5v3h5V5h20v2h5V4h5V0h4v20h3v17h3v16h-6v-3h-3v6h-6v6H17v-6h-6v-6H8v3H2V37h3V20h3z"/>
    <path fill="oklch(53% .085 var(--hue))" d="M11 7h3v4h10V8h16v3h10V7h3v15h3v17h-4v7h-4v7H16v-7h-4v-7H8V22h3z"/>
    <path fill="var(--accent)" d="M13 20h4v-4h10v3h10v-3h10v4h4v16h-5v17H18V36h-5z"/>
    <g id="lens">
      <path d="M8 18h4v-4h16v4h5v16h-5v4H12v-4H8z"/>
      <path fill="var(--paper)" d="M11 20h4v-3h11v3h4v12h-4v3H15v-3h-4z"/>
    </g>
    <use href="#lens" x="23"/>
    <g class="pupil">
      <g id="iris">
      <path d="M16 22h3v-2h5v3h2v7h-3v2h-5v-2h-2z"/>
      <path fill="var(--paper)" d="M17 22h4v4h-4z"/>
      </g>
      <use href="#iris" x="23"/>
    </g>
    <path fill="var(--paper)" d="M28 35h8v4h-2v3h-4v-3h-2zM17 59h9v5h-9zM38 59h9v5h-9z"/>
    <path d="M12 42h40v17H12z"/>
    <path fill="var(--accent)" d="M17 52h6v-4h7v3h7v-5h9v2h-7v5H28v-3h-3v4h-8z"/>
    <path fill="oklch(65% .085 var(--hue))" d="M8 38h4v5h6v6h-7v-4H8zM52 38h4v7h-3v4h-7v-6h6z"/>
  </g>
</svg>
<div class="bank">${circuits.header}</div>
</div>
</div>`;

export const bannerStyles = `
header { border: none; padding-block: 1rem; }
header .icon { flex: none; }
header .icon { width: 2.35rem; height: auto; }
h1 { font-size: 2.65rem; }
.version { font: 600 .83rem var(--mono); text-decoration: none; }
.version:hover { text-decoration: underline; }

.spread {
  --ink: oklch(30% .045 var(--hue)); --accent: oklch(74% .085 var(--hue)); --paper: oklch(94% .010 var(--hue));
  --cloud: light-dark(var(--surface), oklch(33% .045 var(--hue)));
  --haze: light-dark(oklch(88% .05 var(--hue)), oklch(59% .09 var(--hue)));
  --far: light-dark(oklch(81% .06 var(--hue)), oklch(46% .08 var(--hue)));
  --ridge: light-dark(oklch(69% .075 var(--hue)), oklch(38% .06 var(--hue)));
  --woods: light-dark(oklch(48% .07 var(--hue)), oklch(30% .05 var(--hue)));
  --twilight: light-dark(var(--page), var(--tile));
  --shade: light-dark(var(--code), var(--page));
}
.panorama { background: linear-gradient(var(--shade), var(--twilight) 35%, var(--haze) 92%); }
.scene {
  position: absolute; width: min(100vw, 1328px); height: auto; left: 50%; transform: translateX(-50%);
  bottom: max(-4vw, -53px); overflow: visible;
}
@media (prefers-color-scheme: dark) {
  .spread em { color: oklch(85% .08 var(--hue)); }
}
@media (max-width: 39rem) {
  .scene { width: min(140vw, 706px); bottom: max(-6vw, -28px); left: 27%; }
  .scene .high-stars { display:none; }
}

.spread {
  position: relative; isolation: isolate; height: clamp(190px, 24vw, 315px);
  display: flex; align-items: center; padding: 0 0 2% 5%;
}
.panorama { position: absolute; inset: 0 calc(50% - 50vw); overflow: hidden; z-index: -1; border-block: 1px solid var(--text); }
.headline { margin: 0; font: bold min(4.3vw,57px)/1.04 var(--serif); letter-spacing: -.05em; }
.headline em { color: var(--link); font-weight: normal; }
.bank {
  position:absolute; bottom:0; left:0; width:calc(var(--reach) + 36px); height:clamp(44px,5vw,68px);
  background:var(--tile);
  clip-path:polygon(0 0,32% 0,32% 6%,48% 6%,48% 12%,64% 12%,64% 8%,78% 8%,78% 14%,88% 14%,88% 21%,max(93%,calc(100% - 32px)) 21%,max(93%,calc(100% - 32px)) 34%,
    max(96%,calc(100% - 20px)) 34%,max(96%,calc(100% - 20px)) 55%,
    max(98%,calc(100% - 10px)) 55%,max(98%,calc(100% - 10px)) 78%,100% 78%,100% 100%,0 100%);
}
.inlet { position:absolute; bottom:0; width:var(--reach); height:100%; --lines: #72dfcb; --regions: #8fb8eb; --page: var(--tile); }
@media(max-width: 57rem) {
  .headline { font-size: min(4.3vw,32px); }
  h1 { font-size: 2rem; }
}
@media(max-width: 39rem) {
  .spread { padding: 0; align-items: start; justify-content: center; height: clamp(170px,50vw,254px); }
  .headline { font-size: min(8vw,41px); text-align: center; margin-top: min(4vw,20px); }
  header { justify-content: flex-start; gap: .45rem; padding-block: .6rem; }
  header .icon { width: 1.7rem; }
  h1 { font-size: 1.8rem; }
  .version { font-size: .7rem; }
  nav { margin-left: auto; margin-right: -12px; gap: 0; flex-wrap: nowrap; }
  nav a { justify-content: center; width: 44px; height: 44px; }
  nav a:hover { color: var(--link); }
  nav a span { display: none; }
  nav .mobile-icon, nav a svg { display: block; width: 20px; height: 20px; }
}
@media (max-width: 22rem) {
  header { gap: .32rem; }
  h1 { font-size: 1.55rem; }
  nav a { width: 42px; }
  nav { margin-right: -12px; }
}
`;
