/// The stylesheet every page of the site links, written once next to `index.html`.
///
/// Every colour is a token with a light and a dark value; the page follows the
/// viewer's system setting. Covered code stays plain to read: only the 3 px stripe
/// beside the count says it ran, and only missed lines get a background
/// (docs/DECISIONS.md, D4).
public enum SiteStylesheet {
    public static let fileName = "report.css"
    public static let contents = EmbeddedWebAssets.stylesheet
}
