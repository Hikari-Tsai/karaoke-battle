// The silent feature clips play only while on screen, and not at all for
// visitors who asked for reduced motion (they get the controls instead).
(function () {
  var loops = Array.prototype.slice.call(document.querySelectorAll("video.loop"));
  if (!loops.length) return;
  var reduce = window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  if (reduce || !("IntersectionObserver" in window)) {
    loops.forEach(function (v) { v.controls = true; });
    return;
  }
  var io = new IntersectionObserver(function (entries) {
    entries.forEach(function (e) {
      var v = e.target;
      if (e.isIntersecting) {
        var p = v.play();
        // Blocked autoplay gets the controls; a play() interrupted by
        // scrolling away (AbortError) does not.
        if (p && p.catch) p.catch(function (err) { if (err && err.name === "NotAllowedError") v.controls = true; });
      } else {
        v.pause();
      }
    });
  }, { threshold: 0.35 });
  loops.forEach(function (v) { io.observe(v); });
})();

// The score bars grow to the right the first time they scroll into view.
// Without JavaScript, or with reduced motion, they are simply full.
(function () {
  var list = document.querySelector(".scores");
  if (!list || !("IntersectionObserver" in window)) return;
  if (window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;
  list.classList.add("anim");
  var io = new IntersectionObserver(function (entries) {
    if (!entries[0].isIntersecting) return;
    list.classList.add("in");
    io.disconnect();
  }, { threshold: 0.4 });
  io.observe(list);
})();

// The demo score cards: the bars grow and the numbers count up from 0 the
// first time each card scrolls into view. Without JavaScript, or with
// reduced motion, they show the final values.
(function () {
  // A big play button over each demo poster; the native controls come back once it plays.
  document.querySelectorAll(".demo-video").forEach(function (box) {
    var v = box.querySelector("video"), b = box.querySelector(".demo-play");
    if (!v || !b) return;
    v.controls = false;
    b.hidden = false;
    b.addEventListener("click", function () {
      v.controls = true;
      b.hidden = true;
      var p = v.play();
      if (p && p.catch) p.catch(function () {});
    });
    v.addEventListener("play", function () {
      document.querySelectorAll(".demo-video video").forEach(function (o) { if (o !== v) o.pause(); });
    });
  });
  var cards = Array.prototype.slice.call(document.querySelectorAll(".demo-score"));
  if (!cards.length || !("IntersectionObserver" in window)) return;
  if (window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;
  function count(el, delay) {
    var to = parseFloat(el.getAttribute("data-to"));
    var dp = (el.getAttribute("data-to").split(".")[1] || "").length;
    var t0 = null, dur = 1400;
    el.textContent = (0).toFixed(dp);
    function step(now) {
      if (t0 === null) t0 = now + delay;
      var u = Math.min(Math.max((now - t0) / dur, 0), 1);
      el.textContent = (to * (1 - Math.pow(1 - u, 3))).toFixed(dp);
      if (u < 1) requestAnimationFrame(step);
    }
    requestAnimationFrame(step);
  }
  cards.forEach(function (c) {
    c.classList.add("anim");
    c.querySelectorAll("[data-to]").forEach(function (el) { el.textContent = (0).toFixed((el.getAttribute("data-to").split(".")[1] || "").length); });
  });
  var io = new IntersectionObserver(function (entries) {
    entries.forEach(function (e) {
      if (!e.isIntersecting) return;
      var c = e.target;
      io.unobserve(c);
      c.classList.add("in");
      count(c.querySelector(".demo-total b"), 0);
      c.querySelectorAll(".demo-bars li").forEach(function (li, i) {
        var em = li.querySelector("em[data-to]");
        if (em) count(em, i * 100);
      });
    });
  }, { threshold: 0.35 });
  cards.forEach(function (c) { io.observe(c); });
})();

// The star buttons show the repository's current star count, read from the
// GitHub API (no sign-in; 60 requests an hour per visitor, so the number is
// kept for ten minutes). If the request fails the buttons just have no number.
(function () {
  var els = Array.prototype.slice.call(document.querySelectorAll("[data-stars]"));
  if (!els.length) return;
  var KEY = "kb-stars", TTL = 10 * 60 * 1000;
  function show(n) {
    els.forEach(function (el) { el.textContent = n.toLocaleString("en-US"); el.hidden = false; });
  }
  var cached = null;
  try { cached = JSON.parse(localStorage.getItem(KEY)); } catch (e) {}
  if (cached && typeof cached.n === "number") {
    show(cached.n);
    if (Date.now() - cached.t < TTL) return;
  }
  if (!window.fetch) return;
  fetch("https://api.github.com/repos/Hikari-Tsai/karaoke-battle", { headers: { Accept: "application/vnd.github+json" } })
    .then(function (r) { return r.ok ? r.json() : Promise.reject(r.status); })
    .then(function (d) {
      if (typeof d.stargazers_count !== "number") return;
      show(d.stargazers_count);
      try { localStorage.setItem(KEY, JSON.stringify({ n: d.stargazers_count, t: Date.now() })); } catch (e) {}
    })
    .catch(function () {});
})();

// "Downloaded N times": the download counts of the app's files (the DMG and
// the Windows zip) in every v* release, added up from the GitHub API. Like the
// stars, kept for ten minutes; if the request fails the line stays hidden.
(function () {
  var els = Array.prototype.slice.call(document.querySelectorAll("[data-downloads]"));
  if (!els.length) return;
  var KEY = "kb-downloads", TTL = 10 * 60 * 1000;
  var API = "https://api.github.com/repos/Hikari-Tsai/karaoke-battle/releases?per_page=100&page=";
  function show(n) {
    els.forEach(function (el) {
      el.querySelector(".dl-n").textContent = n.toLocaleString("en-US");
      el.hidden = false;
    });
  }
  var cached = null;
  try { cached = JSON.parse(localStorage.getItem(KEY)); } catch (e) {}
  if (cached && typeof cached.n === "number") {
    show(cached.n);
    if (Date.now() - cached.t < TTL) return;
  }
  if (!window.fetch) return;
  function page(p, total) {
    return fetch(API + p, { headers: { Accept: "application/vnd.github+json" } })
      .then(function (r) { return r.ok ? r.json() : Promise.reject(r.status); })
      .then(function (list) {
        list.forEach(function (rel) {
          if (!/^v/.test(rel.tag_name || "")) return; // not the sample files
          (rel.assets || []).forEach(function (a) {
            if (/\.(dmg|zip)$/i.test(a.name)) total += a.download_count || 0;
          });
        });
        return list.length === 100 && p < 10 ? page(p + 1, total) : total;
      });
  }
  page(1, 0)
    .then(function (n) {
      if (!n) return;
      show(n);
      try { localStorage.setItem(KEY, JSON.stringify({ n: n, t: Date.now() })); } catch (e) {}
    })
    .catch(function () {});
})();
