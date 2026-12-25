(() => {
  const notice = document.querySelector(".not-latest-notice");
  if (!notice) return;
  const { latestUrl, historyUrl } = notice.dataset;
  if (!latestUrl || typeof fetch !== "function") return;
  const pathname = location.pathname;
  const trimmed = pathname.endsWith("/")
    ? pathname.slice(0, -1)
    : pathname.slice(0, pathname.lastIndexOf("/"));
  const rawFolder = trimmed.slice(trimmed.lastIndexOf("/") + 1);
  if (!rawFolder) return;
  let currentFolder;
  try {
    currentFolder = decodeURIComponent(rawFolder);
  } catch {
    return;
  }
  const basePath = historyUrl ? historyUrl.slice(0, historyUrl.lastIndexOf("/") + 1) : "../";
  fetch(latestUrl, { cache: "no-cache" })
    .then(response => (response.ok ? response.json() : null))
    .then(latest => {
      if (
        !latest || typeof latest.folder !== "string" || !latest.folder ||
        latest.folder.includes("/") || latest.folder === "." || latest.folder === ".." ||
        latest.folder === currentFolder
      ) {
        return;
      }
      const strong = document.createElement("strong");
      strong.textContent = "Not the latest commit.";
      const detail = document.createElement("span");
      const label = latest.commit || latest.folder;
      detail.textContent = latest.unavailable
        ? `Latest commit ${label} has no coverage data (${latest.unavailable}).`
        : `Viewing an earlier commit; latest is ${label}.`;
      const links = document.createElement("span");
      links.className = "notice-links";
      const latestLink = document.createElement("a");
      latestLink.href = `${basePath}${encodeURIComponent(latest.folder)}/index.html`;
      latestLink.textContent = "View latest commit";
      links.append(latestLink);
      if (historyUrl) {
        const historyLink = document.createElement("a");
        historyLink.href = historyUrl;
        historyLink.textContent = "View history";
        links.append(historyLink);
      }
      notice.replaceChildren(strong, detail, links);
      notice.hidden = false;
    })
    .catch(() => {});
})();
