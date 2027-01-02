# Source page

Header, gutter, gap navigation and the minimap.

### `source-gap-buttons` · Previous and Next walk every gap

- Spec: [Source page](../../../docs/spec/report-ui.md#source-page)
- Given: a file with four gaps
- When: Next is pressed through the last gap and Previous once
- Then: each gap lands 56 px from the top, the count and address follow, and the buttons
  are disabled at the ends

### `source-gap-keys` · N and P move between gaps

- Spec: [Source page](../../../docs/spec/report-ui.md#source-page)
- Given: a file with gaps
- When: n, Shift+N, Control+n and p are pressed
- Then: unmodified keys move between gaps and modified ones do nothing

### `source-target-highlight` · The target highlight follows every way of jumping

- Spec: [Source page](../../../docs/spec/report-ui.md#source-page)
- Given: a file with gaps
- When: the minimap, the buttons, the keys and Enter on a focused button jump to lines
- Then: only the target line is highlighted, browser history does not grow with gap
  moves, and a focused button keeps focus

### `source-minimap-anchors` · Minimap links and reloads land below the gap bar

- Spec: [Source page](../../../docs/spec/report-ui.md#source-page)
- Given: a file with gaps
- When: a minimap link is followed and the page reloaded
- Then: the highlighted line lands below the sticky bar with the matching gap count

### `source-gutter-pinned` · Line numbers and counts stay during horizontal scroll

- Spec: [Source page](../../../docs/spec/report-ui.md#source-page)
- Given: a file with a very long line
- When: the code is scrolled sideways
- Then: both gutter columns stay put and the page does not overflow

### `source-gap-count-states` · Files with no, empty or one gap

- Spec: [Source page](../../../docs/spec/report-ui.md#source-page)
- Given: a covered file, an empty file and a file with one gap
- Then: files without gaps say `No gaps` without buttons or minimap, one gap reads `1 gap`,
  and only pages with gaps add bottom padding

### `source-incomplete-notice` · Incomplete coverage is noted on source pages

- Spec: [Coverage page notices](../../../docs/spec/report-ui.md#coverage-page)
- Given: a run whose tests failed, with and without a Tests page
- Then: the notice links the Tests page only when there is one

### `source-inert-text` · Hostile source text stays literal

- Spec: [Static site layout](../../../docs/spec/report-ui.md#static-site-layout)
- Given: source lines containing markup and script
- Then: they display as text and nothing runs

### `source-header-layout` · Header order and typography follow the width

- Spec: [Source page](../../../docs/spec/report-ui.md#source-page)
- Given: a source page at 571 and 570 px
- Then: tabs, return link, path, totals, gap bar and code follow in order, code and path
  shrink on phones, and the return link leads to Coverage

### `source-theme-layout` · Source pages lay out in both themes

- Spec: [Source page](../../../docs/spec/report-ui.md#source-page)
- Given: a file with gaps and non-ASCII text
- Then: at wide and phone widths in light and dark, the page and gap bar do not overflow

### `source-gutter-pixels` · The gutter matches its baseline

- Spec: [Source page](../../../docs/spec/report-ui.md#source-page)
- Given: the pinned container, a wide viewport, light or dark
- Then: the first lines match the reviewed screenshot

### `source-script-disabled` · Source navigation works without scripts

- Spec: [Source page](../../../docs/spec/report-ui.md#source-page)
- Given: JavaScript disabled
- When: minimap links and line numbers are followed
- Then: the gap count is static, no buttons show, and lines land below the gap bar

### `source-invalid-fragment` · Non-selector fragments keep gap navigation working

- Spec: [Source page](../../../docs/spec/report-ui.md#source-page)
- Given: a file with four gaps
- When: the page is opened with `#40`, `#L6:2`, `#section.1`, `#%E0%A4%A` and `#L40`
- Then: non-selector fragments keep gap buttons, N/P keys and the count working without
  page errors, and `#L40` still lands line 40 at the landing line

### `source-coarse-landing-line` · Coarse pointers land lines 68 px from the top

- Status: gap
- Spec: [Source page](../../../docs/spec/report-ui.md#source-page)
- Given: a coarse pointer
- When: a gap, line anchor or minimap link is followed
- Then: the line lands below the taller gap bar, 68 px from the top

### `source-column-tint` · Uncovered columns of a partly covered line are tinted

- Status: gap
- Spec: [Source page](../../../docs/spec/report-ui.md#source-page)
- Given: a partly covered line with zero-count column ranges
- When: the line is hovered or selected
- Then: the ranges keep a stronger tint than the line

### `source-count-follows-scroll` · The gap count follows manual scrolling

- Status: gap
- Spec: [Source page](../../../docs/spec/report-ui.md#source-page)
- Given: a file with gaps
- When: the page is scrolled without using the controls
- Then: the count and disabled buttons match the last gap at or above the landing line
