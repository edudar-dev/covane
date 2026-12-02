/// The history chart's tooltip. A browser's own SVG titles appear after a delay that
/// pages can't set, so with scripts the dots' titles are shown by this one instead.
enum ChartTooltip {
    /// Long enough that a pointer crossing the chart shows nothing, well short of the
    /// second or so browsers wait.
    private static let delayMilliseconds = 300
    /// Between the tooltip and its dot, and the window's edges.
    private static let gapPixels = 10

    static let script = """
        (() => {
          const chart = document.querySelector(".history-chart");
          const tooltip = document.createElement("div");
          tooltip.className = "trend-tooltip";
          tooltip.hidden = true;
          document.body.append(tooltip);
          const gap = \(gapPixels);
          let pending;
          const hide = () => {
            clearTimeout(pending);
            tooltip.hidden = true;
          };
          const show = (dot, text) => {
            tooltip.textContent = text;
            tooltip.style.left = "0";
            tooltip.hidden = false;
            const at = dot.getBoundingClientRect();
            const centred = at.x - tooltip.offsetWidth / 2;
            const rightmost = document.documentElement.clientWidth - tooltip.offsetWidth - gap;
            const above = at.y - tooltip.offsetHeight - gap;
            // The sticky header would cover anything placed behind it.
            const headerBottom = document.querySelector(".page-header").getBoundingClientRect().bottom;
            tooltip.style.left = `${scrollX + Math.max(gap, Math.min(centred, rightmost))}px`;
            tooltip.style.top = `${scrollY + (above < headerBottom ? at.y + gap : above)}px`;
          };
          // The chart's own title would otherwise appear in place of a removed one.
          chart.querySelector("svg > title")?.remove();
          for (const dot of chart.querySelectorAll(".trend-dot")) {
            const title = dot.querySelector("title");
            const text = title.textContent;
            title.remove();
            dot.setAttribute("role", "img");
            dot.setAttribute("aria-label", text);
            dot.addEventListener("pointerenter", () => {
              pending = setTimeout(show, \(delayMilliseconds), dot, text);
            });
            dot.addEventListener("pointerleave", hide);
          }
        })();
        """
}
