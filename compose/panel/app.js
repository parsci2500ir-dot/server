
(function () {
  const tabs = document.querySelectorAll(".tabs button");
  const panels = document.querySelectorAll("main .tab");
  tabs.forEach((btn) => {
    btn.addEventListener("click", () => {
      tabs.forEach((b) => b.classList.remove("active"));
      panels.forEach((p) => p.classList.remove("active"));
      btn.classList.add("active");
      document.getElementById(btn.dataset.tab).classList.add("active");
    });
  });
  const clock = document.getElementById("clock");
  function tick() {
    const now = new Date();
    clock.textContent = now.toLocaleString("fa-IR", {
      dateStyle: "medium",
      timeStyle: "medium",
      hourCycle: "h23",
    });
  }
  tick();
  setInterval(tick, 1000);
})();
