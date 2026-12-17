/** The pixel bot that peeks over the masthead's top rule, in the edition's hue. */
export const mascot = {
  art: `<svg class="edge peek" viewBox="-36 -32 72 41" aria-hidden="true" shape-rendering="crispEdges" xmlns="http://www.w3.org/2000/svg">
<g transform="translate(0 -31)" fill="var(--outline)">
<path d="M-3 0h6v6h-2v4h10v1h3v2h2v5h2v2h1v7h-3v3h-2v2h-28v-2h-2v-3h-3v-7h1v-2h2v-5h2v-2h3v-1h10V6h-2z"/>
<path fill="var(--shade)" d="M-17 20h34v5h-34zM-12 13h24v2h2v13h-2v2h-24v-2h-2v-13h2z"/>
<path fill="var(--brand)" d="M-12 13h22v2h2v12h-2v1h-22v-2h-2v-11h2z"/>
<path fill="var(--gleam)" d="M-1 2h2v2h-2z"/>
<path fill="var(--mark)" d="M-11 12h21v1h-21zM-13 15h2v-2h5v2h-5v3h-2z"/>
<path d="M-10 17h19v1h2v8H9v1h-19v-1h-2v-8h2z"/>
<path class="eyes" fill="var(--mark)" d="M-8 20h3v5h-3zM2 20h3v5H2z"/>
<path fill="var(--accent)" d="M-13 26h3v2h-3zM8 26h3v2H8z"/>
<path d="M-19 30h2v-2h8v2h2v6h-2v2h-8v-2h-2zM7 30h2v-2h8v2h2v6h-2v2H9v-2H7z"/>
<path fill="var(--brand)" d="M-17 31h2v-1h4v1h2v4h-8zM9 31h2v-1h4v1h2v4H9z"/>
<path fill="var(--mark)" d="M-16 31h5v1h-5zM10 31h5v1h-5z"/>
<path fill="var(--shade)" d="M-15 33h1v2h-1zM-12 33h1v2h-1zM11 33h1v2h-1zM14 33h1v2h-1z"/>
</g><path transform="translate(-26 -13) scale(1)" fill="var(--brand)" d="M-1-4h2v3h3v2H1v3h-2V1h-3v-2h3z"/>
<path transform="translate(23 -21) scale(0.75)" fill="var(--accent)" d="M-1-4h2v3h3v2H1v3h-2V1h-3v-2h3z"/>
<path transform="translate(30 -9) scale(0.5)" fill="var(--shade)" d="M-1-4h2v3h3v2H1v3h-2V1h-3v-2h3z"/></svg>`,
  styles: `
body {
  --outline: var(--tile); --shade: oklch(43% .075 var(--hue));
  --accent: oklch(78% .11 calc(var(--hue) - 70)); --gleam: oklch(94% .035 var(--hue));
}
@media (prefers-color-scheme: dark) {
  body { --outline: oklch(33% .05 var(--hue)); --shade: oklch(55% .085 var(--hue)); }
}
@media (prefers-reduced-motion: no-preference) {
  .eyes { transform-origin: center; transform-box: fill-box; animation: blink 3.2s; }
  @keyframes blink {
    45%, 52% { transform: scaleY(1); }
    48% { transform: scaleY(.15); }
  }
}
`,
};
