// Parses the Markdown scenario files. The block format is described in ../README.md.

const SCENARIO_HEADING = /^### `([a-z0-9]+(?:-[a-z0-9]+)*)` · (\S.*)$/;
const FIELD = /^- ([A-Za-z]+): (\S.*)$/;
const CONTINUATION = /^ {2,}\S/;
const PREAMBLE_PROSE = /^[^#\s-]/;
const FIELD_NAMES = ["Status", "Spec", "Given", "When", "Then"];
const REQUIRED_FIELDS = ["Spec", "Given", "Then"];
const WRITTEN_STATUS = /^(gap$|swift-owned$|off(?= \(.+\)$|$))/;
const SPEC_LINK = /^\[[^\]]+\]\(\.\.\/\.\.\/\.\.\/docs\/spec\/[a-z-]+\.md(#[a-z0-9-]+)?\)$/;

/**
 * Parses catalog files into scenarios and the problems found in them. A scenario with a
 * valid heading is returned even when its block is faulty, so that its test is not also
 * reported as naming an unknown ID.
 *
 * @param {{ name: string, text: string }[]} files
 * @returns {{ scenarios: Scenario[], errors: string[] }}
 *
 * @typedef {object} Scenario
 * @property {string} id
 * @property {string} title
 * @property {string} area file name without `.md`
 * @property {"active" | "gap" | "off" | "swift-owned"} status
 * @property {string} location `file:line` of the heading
 * @property {number} line 1-based line number of the heading
 * @property {string} spec Spec Markdown link field
 * @property {string} given Given field text
 * @property {string | null} when optional When field text
 * @property {string} then Then field text
 */
export function parseCatalog(files) {
  const scenarios = new Map();
  const errors = [];
  for (const { name, text } of files) {
    for (const block of readBlocks(name, text, errors)) {
      const scenario = toScenario(block, name.replace(/\.md$/, ""), errors);
      const first = scenarios.get(scenario.id);
      if (first) {
        errors.push(`${scenario.location}: duplicate scenario ID \`${scenario.id}\`, first at ${first.location}`);
      } else {
        scenarios.set(scenario.id, scenario);
      }
    }
  }
  return { scenarios: [...scenarios.values()], errors };
}

function readBlocks(name, text, errors) {
  const blocks = [];
  let block = null;
  let openField = null;
  for (const [index, line] of text.split(/\r?\n/).entries()) {
    const location = `${name}:${index + 1}`;
    if (line.trim() === "") {
      openField = null;
    } else if (line.startsWith("### ")) {
      const [, id, title] = SCENARIO_HEADING.exec(line) ?? [];
      if (!id) errors.push(`${location}: malformed scenario heading`);
      // Fields under a malformed heading are collected and dropped, to report it only once.
      block = { id, title, location, line: index + 1, fields: new Map() };
      openField = null;
      if (id) blocks.push(block);
    } else if (!block) {
      const isTitle = index === 0 && line.startsWith("# ");
      if (!isTitle && !PREAMBLE_PROSE.test(line)) errors.push(`${location}: unexpected line`);
    } else if (FIELD.test(line)) {
      const [, field, value] = FIELD.exec(line);
      if (!FIELD_NAMES.includes(field)) errors.push(`${location}: unknown field ${field}`);
      if (block.fields.has(field)) errors.push(`${location}: repeated field ${field}`);
      block.fields.set(field, value.trim());
      openField = field;
    } else if (openField && CONTINUATION.test(line)) {
      block.fields.set(openField, `${block.fields.get(openField)} ${line.trim()}`);
    } else {
      errors.push(`${location}: unexpected line`);
    }
  }
  return blocks;
}

function toScenario({ id, title, location, line, fields }, area, errors) {
  for (const field of REQUIRED_FIELDS) {
    if (!fields.has(field)) errors.push(`${location}: scenario \`${id}\` has no ${field} field`);
  }
  if (fields.has("Spec") && !SPEC_LINK.test(fields.get("Spec"))) {
    errors.push(`${location}: scenario \`${id}\`: Spec must link to a file in docs/spec/`);
  }
  let status = "active";
  if (fields.has("Status")) {
    const written = fields.get("Status");
    status = WRITTEN_STATUS.exec(written)?.[1];
    if (!status) errors.push(`${location}: unknown status "${written}"`);
  }
  return {
    id,
    title,
    area,
    status,
    location,
    line,
    spec: fields.get("Spec") ?? "",
    given: fields.get("Given") ?? "",
    when: fields.get("When") ?? null,
    then: fields.get("Then") ?? "",
  };
}
