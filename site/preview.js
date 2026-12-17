// The published report, embedded as it is so that new runs show without a site change.

const REPORT = "https://edudar-dev.github.io/covane/";

const STYLES = `
.preview-head { display: flex; flex-wrap: wrap; align-items: baseline; gap: .4rem 1rem; }
.preview-head h2 { margin-right: auto; }
.expander input { position: absolute; opacity: 0; pointer-events: none; }
.expander { position: relative; font-size: .94rem; font-weight: 550; color: var(--link); }
.expander label { display: flex; align-items: center; gap: .4rem; border-radius: .2rem; }
.expander input:checked + label { color: var(--link); background: transparent; }
.expander input:checked + label .expand, .expander input:not(:checked) + label .reduce { display: none; }
.latest { font-size: .94rem; font-weight: 550; }
/* The report is drawn smaller in the narrow column, so that its file table shows. */
.screen {
  height: 35rem; overflow: hidden; background: var(--surface);
  border: 1px solid var(--border); border-radius: .4rem;
}
iframe {
  display: block; border: 0; width: calc(100% / var(--zoom)); height: calc(100% / var(--zoom));
  transform: scale(var(--zoom)); transform-origin: 0 0; --zoom: .8;
}
.row:has(#expand:checked) > #report {
  grid-column: 1 / -1; order: -1; padding: 0 0 1.8rem; border: 0;
}
.row:has(#expand:checked) .screen { height: max(35rem, 85vh); }
.row:has(#expand:checked) iframe { --zoom: 1; }
@media (max-width: 57rem) {
  .expander { display: none; }
  .row:has(#expand:checked) > #report { order: 0; padding: 1.55rem 0; }
  .screen, .row:has(#expand:checked) .screen { height: 37rem; }
  .row:has(#expand:checked) iframe { --zoom: .8; }
}
@supports not selector(:has(*)) {
  .expander { display: none; }
}
`;

export const preview = {
  styles: STYLES,
  section: `<section id="report">
<div class="preview-head">
<h2>Report preview</h2>
<span class="expander"><input type="checkbox" id="expand" aria-label="Expanded report preview">
<label for="expand"><svg width="14" height="14" viewBox="0 0 14 14" fill="none" stroke="currentColor"
stroke-width="2" aria-hidden="true"><path d="M1 5V1h4M9 1h4v4M13 9v4H9M5 13H1V9"/></svg><span
class="expand">Expand</span><span class="reduce">Reduce</span></label></span>
<a class="latest" href="${REPORT}">Open latest ↗</a>
</div>
<div class="screen">
<iframe src="${REPORT}" title="covane's latest coverage report"
sandbox="allow-scripts allow-same-origin allow-popups allow-popups-to-escape-sandbox"></iframe>
</div>
</section>`,
};
