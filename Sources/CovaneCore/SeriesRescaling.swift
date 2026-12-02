import Foundation

/// Refits the history chart's axis to the series its legend leaves on. The stylesheet
/// does the hiding; without scripts the axis stays fitted to every series.
enum SeriesRescaling {
    /// How the chart shows one choice of series: the transform that moves their points
    /// from the full axis to one fitted to them, and that axis's labels, top first.
    struct Scale: Codable, Equatable {
        let transform: String
        let values: [String]
    }

    /// The scales for the script to read, keyed by the shown series' names. Names and
    /// numbers only, so nothing in them can end the element early.
    static func markup(_ scales: [String: Scale]) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let json = try? encoder.encode(scales) else {
            // Strings always encode; without scales the chart keeps its full axis.
            return ""
        }
        return
            #"<script type="application/json" class="trend-scales">\#(String(decoding: json, as: UTF8.self))</script>"#
    }

    static let script = """
        (() => {
          const chart = document.querySelector(".history-chart");
          const data = chart.querySelector(".trend-scales");
          if (!data) return;
          const scales = JSON.parse(data.textContent);
          const labels = chart.querySelectorAll(".trend-value");
          const rescale = () => {
            const shown = [...chart.querySelectorAll("[data-toggle]:checked")]
              .map(toggle => toggle.dataset.toggle)
              .filter(name => chart.querySelector(`[data-series="${name}"]`));
            // With every series hidden there is nothing to fit, and the axis stays.
            const scale = scales[shown.join(" ")];
            if (!scale) return;
            for (const series of chart.querySelectorAll("[data-series]")) {
              series.setAttribute("transform", scale.transform);
            }
            scale.values.forEach((value, index) => labels[index].textContent = value);
          };
          chart.addEventListener("change", rescale);
          // Going back to the page can restore unticked boxes.
          addEventListener("pageshow", rescale);
        })();
        """
}
