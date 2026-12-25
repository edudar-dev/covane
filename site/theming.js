// Report theming overview, .covane.json palette picker and CLI options.

const PALETTES = [
  {
    id: "plum",
    label: "Plum",
    hue: 320,
    page: "light-dark(#fffafa, #181018)",
    link: "light-dark(#651a60, oklch(76% 0.095 320))",
    high: "light-dark(#1c7c54, #5fd19a)",
    partial: "light-dark(#9a5b04, #eab308)",
    low: "light-dark(#b91c1c, #f87171)",
    config: `{
  "hue": 320,
  "coverageThresholds": {
    "high": 90,
    "medium": 75
  },
  "light": {
    "page": "#fffafa",
    "link": "#651a60"
  },
  "dark": {"page": "#181018"},
  "icon": "assets/project.svg"
}`
  },
  {
    id: "forest",
    label: "Forest",
    hue: 150,
    page: "light-dark(oklch(97.5% 0.010 150), #0f1713)",
    link: "light-dark(oklch(45% 0.115 150), oklch(76% 0.095 150))",
    high: "light-dark(#0b6b50, #4fd1a5)",
    partial: "light-dark(#9a5b04, #eab308)",
    low: "light-dark(#b91c1c, #f87171)",
    config: `{
  "hue": 150,
  "coverageThresholds": {
    "high": 85,
    "medium": 65
  },
  "light": {"high": "#0b6b50"},
  "dark": {
    "page": "#0f1713",
    "high": "#4fd1a5"
  },
  "icon": "assets/project.svg"
}`
  },
  {
    id: "slate",
    label: "Slate",
    hue: 245,
    page: "light-dark(oklch(97.5% 0.010 245), oklch(15% 0.014 245))",
    link: "light-dark(#2b5b84, #7db1dd)",
    high: "light-dark(#1c7c54, #5fd19a)",
    partial: "light-dark(#9a5b04, #eab308)",
    low: "light-dark(#b91c1c, #f87171)",
    config: `{
  "hue": 245,
  "coverageThresholds": {
    "high": 90,
    "medium": 75
  },
  "light": {"link": "#2b5b84"},
  "dark": {"link": "#7db1dd"},
  "icon": "assets/project.svg"
}`
  }
];

const palette = ({ id, label, hue, page, link, high, partial, low, config }, position) =>
  `<input type="radio" name="palette" id="palette-${id}"${position === 0 ? " checked" : ""}><label for="palette-${id}">${label}</label>
<div>
<figure class="theme-sample" style="--sw-hue:${hue};--sw-page:${page};--sw-link:${link};--sw-high:${high};--sw-partial:${partial};--sw-low:${low}">
<span class="theme-head"><span class="theme-mark" aria-hidden="true"></span><strong>Coverage</strong><span class="theme-link">Files</span></span>
<span class="theme-bars">
<span><i style="width:92%;background:var(--sw-high)"></i><b>92%</b></span>
<span><i style="width:78%;background:var(--sw-partial)"></i><b>78%</b></span>
<span><i style="width:54%;background:var(--sw-low)"></i><b>54%</b></span>
</span>
</figure>
<pre><code>${config}</code></pre>
</div>`;

const STYLES = `
#theming .choices { margin-bottom: .5rem; }
#theming pre { margin-bottom: .65rem; }
#theming p code, #theming li code { white-space: nowrap; }
.theme-list { margin-bottom: .9rem; }
.theme-sample {
  --sw-surface: light-dark(oklch(100% 0 var(--sw-hue)), oklch(20% 0.016 var(--sw-hue)));
  --sw-border: light-dark(oklch(87% 0.016 var(--sw-hue)), oklch(29% 0.020 var(--sw-hue)));
  --sw-text: light-dark(oklch(22% 0.020 var(--sw-hue)), oklch(93% 0.010 var(--sw-hue)));
  --sw-track: light-dark(oklch(92% 0.012 var(--sw-hue)), oklch(26% 0.016 var(--sw-hue)));
  margin: 0 0 .7rem; padding: .65rem .8rem; border-radius: .35rem;
  background: var(--sw-page); color: var(--sw-text); border: 1px solid var(--sw-border);
  forced-color-adjust: none;
}
.theme-head {
  display: flex; align-items: center; gap: .45rem; padding-bottom: .45rem; margin-bottom: .5rem;
  border-bottom: 1px solid var(--sw-border); font-size: .84rem; line-height: 1.2;
}
.theme-mark {
  width: .75rem; height: .75rem; border-radius: .15rem; flex: none;
  background: var(--sw-link);
}
.theme-link {
  margin-left: auto; color: var(--sw-link); font-weight: 600; text-decoration: underline;
  text-underline-offset: .18rem;
}
.theme-bars {
  display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: .55rem;
  font: 600 .78rem/1.3 var(--mono);
}
.theme-bars span { display: grid; gap: .22rem; }
.theme-bars i {
  display: block; height: .36rem; border-radius: .18rem;
  box-shadow: inset 0 0 0 1px var(--sw-border);
}
.theme-bars b { font-weight: 600; }
.theme-note { color: var(--muted); font-size: .88rem; margin: 0; }
`;

/** The Theme a report row sections and the styles they need. */
export function theming(repository) {
  return {
    styles: STYLES,
    sections: `<section>
<h2>Theme a report</h2>
<p>Place a <code>.covane.json</code> file in your working directory to match a report to your
project's colours, coverage thresholds and icon.</p>
<ul class="theme-list">
<li><b>Hue and colours</b> <code>hue</code> (0–359) sets the OKLCH palette in both themes.
<code>light</code> and <code>dark</code> override <code>page</code>, <code>surface</code>,
<code>code</code>, <code>text</code>, <code>link</code>, coverage tiers
(<code>high</code>, <code>partial</code>, <code>low</code>), deltas
(<code>increase</code>, <code>decrease</code>) and chart series
(<code>lines</code>, <code>regions</code>, <code>branches</code>,
<code>conditions</code>).</li>
<li><b>Thresholds</b> <code>coverageThresholds</code> sets the <code>high</code> and
<code>medium</code> percentages (defaults: 90 and 75).</li>
<li><b>Icon</b> <code>icon</code> points to a UTF-8 SVG (relative to the settings file) used
for the masthead and favicon.</li>
</ul>
<p>Run <code>covane colors</code> to print the colours a report would get, including
automatic series colours. Override individual settings from the command line with
<code>--config</code>, <code>--hue</code>, <code>--icon</code>,
<code>--light-&lt;role&gt;</code> or <code>--dark-&lt;role&gt;</code>. See
<a href="${repository}#personalise-a-report">Personalise a report</a> in the README for all
colour roles, contrast checks and defaults.</p>
</section>
<section>
<h2>.covane.json</h2>
<div class="choices" role="group" aria-label="Theme palette example">
${PALETTES.map(palette).join("\n")}
</div>
<pre><code>covane colors</code></pre>
<p class="theme-note">Prints the resolved <code>.covane.json</code> colour block for the
current directory and branding options.</p>
</section>`
  };
}
