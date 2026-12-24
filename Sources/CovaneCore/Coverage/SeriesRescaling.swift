import Foundation

/// Refits the history chart's axis to the series its legend leaves on. The stylesheet
/// does the hiding; without scripts the axis stays fitted to every series.
enum SeriesRescaling {
    /// How the chart shows one choice of series: the transform that moves their points
    /// from the full axis to one fitted to them, that axis's labels, top first, and where
    /// each shown series' name then sits, keyed by the series.
    struct Scale: Codable, Equatable {
        let transform: String
        let values: [String]
        let ends: [String: String]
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

    static var script: String { EmbeddedWebAssets.Scripts.seriesRescaling }
}
