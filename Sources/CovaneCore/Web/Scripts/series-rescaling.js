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
    for (const series of chart.querySelectorAll("g[data-series]")) {
      series.setAttribute("transform", scale.transform);
    }
    for (const name of shown) {
      chart.querySelector(`.trend-end[data-series="${name}"]`).style.top = `${scale.ends[name]}px`;
    }
    scale.values.forEach((value, index) => labels[index].textContent = value);
  };
  chart.addEventListener("change", rescale);
  // Going back to the page can restore unticked boxes.
  addEventListener("pageshow", rescale);
})();
