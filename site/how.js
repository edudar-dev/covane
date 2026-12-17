// How covane gets from an llvm-cov export to a history of reports, and where to keep it.

const step = (art, name, caption) => `<div><svg aria-hidden="true" viewBox="0 0 56 56"
shape-rendering="crispEdges" fill="var(--tile)">${art}</svg><strong>${name}</strong><small>${caption}</small></div>`;

// An export file, its braces marking JSON.
const EXPORT = `<path d="M9 3h28v3h3v3h3v3h3v3h3v38H9z"/>
<path fill="var(--brand)" d="M13 7h22v11h10v31H13z"/>
<path fill="var(--mark)" d="M14 8h20v3H17v36h-3z"/>
<path d="M21 24h5v3h-2v6h-3v3h3v6h2v3h-5v-3h-2v-6h-3v-3h3v-6h2zM32 24h5v3h2v6h3v3h-3v6h-2v3h-5v-3h2v-6h3v-3h-3v-6h-2zM27 33h4v4h-4z"/>`;

// A weather vane, for the name.
const VANE = `<path d="M26 2h6v6h-6zM27 6h4v44h-4zM19 49h20v3h5v3H14v-3h5zM4 17h8v-4h4v4h28v-6h8v4h-3v4h3v7h-8v-3H16v4h-4v-4H4zM15 31h28v5H15zM13 29h4v9h-4zM41 29h4v9h-4z"/>
<path fill="var(--accent)" d="M16 19h28v3H16zM28 3h2v3h-2z"/>
<path fill="var(--brand)" d="M7 19h9v3H7zM44 14h5v2h-3v7h3v1h-5zM28 8h2v9h-2zM28 24h2v24h-2zM17 33h24v1H17zM21 50h16v2H21z"/>`;

// A report window with its coverage bars.
const CHART = `<path d="M3 8h50v42H3z"/>
<path fill="var(--brand)" d="M6 11h44v8H6z"/>
<path fill="var(--mark)" d="M6 19h44v28H6zM9 13h4v4H9zM15 13h4v4h-4z"/>
<path d="M11 33h6v11h-6zM29 36h6v8h-6z"/>
<path fill="var(--accent)" d="M20 27h6v17h-6zM38 23h6v21h-6z"/>
<path fill="var(--brand)" d="M11 33h6v2h-6zM29 36h6v2h-6z"/>`;

// Where `covane publish` keeps each commit's run, with the destination it takes there.
const STORES = [
  { id: "git", label: "Git", destination: "--pages-ref covane-data",
    note: "Git branch · covane-data" },
  { id: "local", label: "Local", destination: "--output build/pages",
    note: "Local directory · build/pages" },
  { id: "s3", label: "S3", destination: "--output s3://my-bucket/covane",
    note: "Amazon S3 · aws CLI" },
  { id: "gcs", label: "GCS", destination: "--output gs://my-bucket/covane",
    note: "Google Cloud Storage · gcloud CLI" },
  { id: "r2", label: "R2",
    destination: "--output https://ACCOUNT_ID.r2.cloudflarestorage.com/my-bucket/covane",
    note: "Cloudflare R2 · aws CLI" },
  { id: "azure", label: "Azure",
    destination: "--output wasbs://reports@myaccount.blob.core.windows.net/covane",
    note: "Azure Blob Storage · az CLI" }
];

const store = ({ id, label, destination, note }, position) => `<input type="radio" name="store"
id="store-${id}"${position === 0 ? " checked" : ""}><label for="store-${id}">${label}</label>
<div>
<pre><code><span>covane publish</span> --site build/site ${destination}</code></pre>
<p class="note">${note}</p>
</div>`;

const STYLES = `
.flow {
  display: grid; grid-template-columns: 1fr 12% 1fr 12% 1fr; text-align: center; align-items: start;
  margin: 1.45rem 0;
}
.flow div { display: grid; justify-items: center; }
.flow svg { width: 4.25rem; height: 4.25rem; }
.flow strong { font: 600 1.02rem/1.45 var(--mono); margin: .5rem 0 .15rem; }
.flow small { color: var(--muted); font-size: .86rem; line-height: 1.35; text-wrap: balance; }
.flow i { border-top: 2px dashed var(--brand); margin: 2.2rem .2rem 0; position: relative; }
.flow i:after {
  content: ""; width: .52rem; height: .52rem; position: absolute; right: 0; top: -.38rem;
  border-right: 2px solid var(--link); border-top: 2px solid var(--link); transform: rotate(45deg);
}
.history { border-top: 1px solid var(--border); margin-top: 1.8rem; padding-top: 1.3rem; }
.history p { margin-top: .5rem; }
.history pre { margin-bottom: .5rem; }
.history .note { color: var(--muted); font-size: .85rem; margin: 0; }
@media (max-width: 39rem) {
  .flow { grid-template-columns: 1fr 5% 1fr 5% 1fr; margin: 1.15rem 0; }
  .flow i { margin: 1.65rem 0 0; }
  .flow svg { width: 3.25rem; height: 3.25rem; }
  .flow small { font-size: .8rem; }
  .flow strong { font-size: .9rem; }
  .flow i:after { width: .36rem; height: .36rem; top: -.29rem; }
  .history .choices { column-gap: .6rem; }
}
`;

/** The How it works section around the page's own `examples`, and the styles it needs. */
export function howItWorks(examples) {
  return {
    styles: STYLES,
    section: `<section id="how">
<h2>How it works</h2>
<p>covane turns the JSON from <code>llvm-cov export</code> into a browsable HTML report and a
Markdown summary for CI. Compare line and region coverage across commits, then open a file to
see execution counts alongside the source.</p>
<div class="flow">
${step(EXPORT, "llvm-cov", "Exports JSON")}<i></i>
${step(VANE, "covane", "Builds the report")}<i></i>
${step(CHART, "History", "Compares runs")}
</div>
${examples}
<div class="history">
<span class="caption">Report history</span>
<p>Track coverage and test results across commits. Keep each run on a Git branch, in a local
directory or in cloud storage.</p>
<div class="choices" role="group" aria-label="Report history destination">
${STORES.map(store).join("\n")}
</div>
</div>
</section>`,
  };
}
