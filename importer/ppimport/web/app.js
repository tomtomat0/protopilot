"use strict";
const $ = (id) => document.getElementById(id);
const S = { list: null, sources: [], pics: {}, shown: 0, pick: null, run: null, picJob: null, view: null, gen: 0, dead: false };
const PAGE = 24, SMALL = 50;      // builds under 50 blocks are loose parts, mostly of something bigger

function el(tag, attrs, ...kids) {
  const e = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs || {})) {
    if (v === null || v === undefined || v === false) continue;
    if (k.startsWith("on")) e.addEventListener(k.slice(2), v);
    else if (k === "class") e.className = v;
    else e.setAttribute(k, v === true ? "" : v);
  }
  for (const k of kids.flat()) if (k !== null && k !== undefined && k !== "") e.append(k);
  return e;
}
const clear = (e, ...kids) => { e.replaceChildren(...kids); return e; };
const note = (text, kind) => el("p", { class: "note " + (kind || "") }, text);

async function api(name, q) {
  let r;
  try {
    r = await fetch("api/" + name, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(q || {}) });
  } catch (_) {
    throw new Error("The program does not answer any more. Was its window closed? Start Protopilot Import again.");
  }
  const a = await r.json().catch(() => ({ error: "The program gave an answer I cannot read." }));
  if (!r.ok) { const e = new Error(a.error || "That did not work."); e.more = a; throw e; }
  return a;
}
// asks until the job has ended; on(event) for everything that happens on the way
async function follow(job, on, wanted) {
  let n = 0;
  for (;;) {
    const a = await api("job", { job, after: n });
    if (wanted && !wanted()) return null;
    n = a.next;
    for (const e of a.events) on(e, a);
    if (a.state !== "running") return a;
    await new Promise((r) => setTimeout(r, 150));
  }
}
const go = (id) => { const h = $(id); h.scrollIntoView({ block: "start" }); h.focus({ preventScroll: true }); };

// ------------------------------------------------------------------ pictures
function draw(pic, view, marks) {
  const g = pic[view], pad = marks ? 3 : 1;
  const k = Math.max(2, Math.min(12, Math.floor((marks ? 1100 : 520) / (g.w + 2 * pad))));
  const c = el("canvas", { role: "img", "aria-label": view === "top" ? "The aircraft from above" : "The aircraft from the side" });
  c.width = (g.w + 2 * pad) * k; c.height = (g.h + 2 * pad) * k;
  const x = c.getContext("2d");
  let at = 0;
  for (let i = 0; i < g.runs.length; i += 2) {
    let n = g.runs[i + 1];
    while (n > 0) {
      const u = at % g.w, v = Math.floor(at / g.w), m = Math.min(n, g.w - u);
      if (g.runs[i]) { x.fillStyle = pic.colors[g.runs[i]]; x.fillRect((u + pad) * k, (v + pad) * k, m * k, k); }
      at += m; n -= m;
    }
  }
  if (marks) {
    const r = Math.max(14, c.width / 45);
    x.font = "700 " + Math.round(r * 1.25) + "px system-ui, sans-serif"; x.textAlign = "center"; x.textBaseline = "middle";
    for (const [no, m] of marks) {
      const px = (m.u + pad) * k, py = ((view === "top" ? m.v : m.w) + pad) * k;
      x.beginPath(); x.arc(px, py, r, 0, 7); x.fillStyle = "#c00000"; x.fill(); x.lineWidth = r / 6; x.strokeStyle = "#fff"; x.stroke();
      x.fillStyle = "#fff"; x.fillText(String(no), px, py + r * 0.08);
    }
  }
  return c;
}
function bigPicture(pic, marks) {
  if (!pic) return [];
  const nose = pic.frame.known ? "nose to the left" : "where the nose is, is found out in the analysis";
  return [
    el("figure", {}, draw(pic, "top", marks), el("figcaption", {}, "From above, " + nose)),
    el("figure", {}, draw(pic, "side", marks), el("figcaption", {}, pic.frame.known ? "From the side" : "From one side, or from the front")),
    el("ul", { class: "legend" }, pic.legend.map((l) => { const s = el("span", { class: "sw" }); s.style.background = l.color; return el("li", {}, s, l.name); })),
  ];
}

// ------------------------------------------------------------------ step 1
const freshness = (t) => "The game last saved these aircraft on " + new Date(t * 1000).toLocaleString([], { dateStyle: "medium", timeStyle: "short" }) + ". Changed something since then? Pause the game once (Esc), so that it saves, then choose the world again.";
const ago = (t) => {
  const d = (Date.now() / 1000 - t) / 86400;
  return d < 1 ? "played today" : d < 2 ? "played yesterday" : d < 60 ? "played " + Math.round(d) + " days ago" : "last played in " + new Date(t * 1000).toLocaleDateString([], { month: "long", year: "numeric" });
};
function choice(label, sub, path) {
  return el("button", { type: "button", "aria-pressed": "false", onclick: (e) => {
    for (const b of document.querySelectorAll("#places button")) b.setAttribute("aria-pressed", "false");
    e.currentTarget.setAttribute("aria-pressed", "true"); list(path, label);
  } }, label, el("small", {}, sub));
}
function showPlaces(P, own) {
  if (!P.length) {
    clear($("places"), note("I found no Minecraft folder with worlds or schematics. Open \"It is somewhere else\" and paste the path of your world."));
    $("own").open = true; return;
  }
  const one = (p) => {
    const L = p.worlds.map((w) => choice(w.name, "World, " + ago(w.played), w.path));
    if (p.schematics) L.unshift(choice("Schematics", p.schematicCount + (p.schematicCount === 1 ? " file" : " files"), p.schematics));
    const rest = L.splice(7);
    const box = el("div", { class: "choices" }, L);
    if (rest.length) box.append(el("button", { type: "button", onclick: (e) => { e.currentTarget.replaceWith(...rest); rest[0].focus(); } }, rest.length + " more worlds"));
    return el("div", { class: "game" }, el("b", {}, p.name), el("div", { class: "soft small" }, p.launcher === p.name ? p.path : p.launcher), box);
  };
  const first = P.slice(0, own ? 50 : 3), more = P.slice(first.length);
  clear($("places"), ...first.map(one));
  if (more.length) $("places").append(el("button", { class: "quiet", type: "button", onclick: (e) => e.currentTarget.replaceWith(...more.map(one)) }, "Show " + more.length + " more Minecraft folders"));
}
$("lookForm").addEventListener("submit", async (e) => {
  e.preventDefault(); clear($("lookMsg"));
  try {
    const a = await api("look", { path: $("path").value });
    if (a.places) { showPlaces(a.places, true); go("h1"); $("places").scrollIntoView({ block: "center" }); } else list(a.path, a.label);
  } catch (x) { clear($("lookMsg"), note(x.message, "bad")); }
});

// ------------------------------------------------------------------ step 2
async function list(path, label) {
  const gen = ++S.gen;
  S.pick = null; S.pics = {}; S.sources = []; S.picJob = null; S.run = null;
  for (const i of ["s3", "s4", "s5"]) $(i).hidden = true;
  $("s2").hidden = false; $("filterRow").hidden = true; $("more").hidden = $("small").hidden = true; $("filter").value = ""; clear($("crafts"));
  clear($("listMsg"), el("p", {}, "Looking into " + label + " ..."), el("progress", { "aria-label": "Looking for aircraft" }));
  go("h2");
  try {
    const { job } = await api("list", { path });
    const a = await follow(job, () => {}, () => gen === S.gen);
    if (!a || gen !== S.gen) return;
    if (a.state === "failed") { clear($("listMsg"), note(a.error, "bad")); return; }
    if (a.state !== "done") return;
    S.list = job; S.sources = a.sources.map((s, i) => ({ ...s, index: i }));
    if (!S.sources.length) {
      clear($("listMsg"), note("There is no aircraft in " + label + ". In a world I look for assembled aircraft (built with Create Aeronautics and put together, so that they move). If you built one just now, pause the game once (Esc), so that it saves, then choose the world again."));
      return;
    }
    S.small = !S.sources.some((s) => !s.error && !isSmall(s));      // nothing but small ones: then show them
    const big = S.sources.filter((s) => !s.error && (S.small || !isSmall(s))).length, t = Math.max(...S.sources.map((s) => (s.kind === "sublevel" && s.saved) || 0));
    clear($("listMsg"), el("p", {}, !big ? "None of these can be read." : big === 1 ? "I found one. Click it." : "I found " + big + ". Click yours."), t ? el("p", { class: "soft small" }, freshness(t)) : "");
    $("filterRow").hidden = S.sources.length < 9; S.shown = PAGE; showList();
  } catch (x) { if (gen === S.gen) clear($("listMsg"), note(x.message, "bad")); }
}
const nameOf = (s) => s.name || (s.kind === "sublevel" ? "Aircraft without a name" + (s.blocks ? " (" + s.blocks + " blocks)" : "") : s.id);
const sizeText = (z) => z ? z.map((v) => Math.round(v)) : null;
function card(s) {
  const p = S.pics[s.index], z = sizeText((p && p.size) || s.size), n = s.blocks || (p && p.blocks);
  const facts = [z ? Math.max(z[0], z[2]) + " long or wide, " + Math.min(z[0], z[2]) + " the other way, " + z[1] + " high" : "", n ? n + " blocks" : ""].filter(Boolean).join(" · ");
  const thumb = el("span", { class: "thumb" }), broken = !!s.error;
  if (p && p.picture) thumb.append(draw(p.picture, "top"), draw(p.picture, "side"));
  else thumb.append(el("span", { class: "soft small" }, broken ? "No picture" : p ? (p.error || "No picture") : "Picture comes ..."));
  return el("li", { "data-i": s.index }, el("button", { type: "button", class: "craft", disabled: broken, "aria-pressed": S.pick === s.index ? "true" : "false", onclick: () => pick(s) }, thumb,
    el("span", { class: "t" }, el("strong", {}, nameOf(s)), el("span", { class: "soft" }, facts),
      broken ? el("span", { class: "why" }, el("br"), "Cannot be read: " + s.error) : s.hint ? el("span", { class: "soft" }, el("br"), s.hint) : "", s.dim && !/overworld/.test(s.dim) ? el("span", { class: "soft" }, el("br"), "in " + s.dim.replace(/^.*:/, "").replace(/_/g, " ")) : "")));
}
const isSmall = (s) => !s.error && (s.blocks || 0) < SMALL;
function hits() {
  const f = $("filter").value.trim().toLowerCase();
  return S.sources.filter((s) => (S.small || !isSmall(s)) && (!f || ((s.name || "") + " " + (s.hint || "") + " " + s.id).toLowerCase().includes(f)));
}
function showList() {
  const L = hits(), now = L.slice(0, S.shown);
  clear($("crafts"), ...now.map(card));
  if (!L.length) $("crafts").append(el("li", {}, "Nothing has this name."));
  $("more").hidden = L.length <= S.shown;
  const n = S.small ? 0 : S.sources.filter(isSmall).length;
  $("small").hidden = !n; $("small").textContent = "Show " + n + (n === 1 ? " small part" : " small parts") + " (under " + SMALL + " blocks)";
  $("more").textContent = "Show " + Math.min(PAGE, L.length - S.shown) + " more";
  pictures(now.filter((s) => !s.error && !(s.index in S.pics)).map((s) => s.index));
}
async function pictures(which) {
  const gen = S.gen, list = S.list, me = (S.picTurn = (S.picTurn || 0) + 1);
  if (!which.length) return;
  try {
    const { job } = await api("pictures", { list, which });
    await follow(job, (e) => {
      if (e.ev !== "picture") return;
      S.pics[e.index] = e;
      const li = document.querySelector('#crafts li[data-i="' + e.index + '"]');
      if (li) { const had = li.contains(document.activeElement); const c = card(S.sources[e.index]); li.replaceWith(c); if (had) c.firstChild.focus(); }
    }, () => gen === S.gen && me === S.picTurn);
  } catch (_) { /* pictures are only decoration */ }
}
$("filter").addEventListener("input", () => { S.shown = PAGE; showList(); });
$("small").addEventListener("click", () => { S.small = true; showList(); });
$("more").addEventListener("click", () => { S.shown += PAGE; showList(); });

// ------------------------------------------------------------------ step 3
function pick(s) {
  if (S.run) { api("stop", { job: S.run }).catch(() => {}); S.run = null; idle(); }
  S.pick = s.index;
  for (const li of document.querySelectorAll("#crafts li")) if (li.firstChild.setAttribute) li.firstChild.setAttribute("aria-pressed", li.dataset.i === String(s.index) ? "true" : "false");
  $("s4").hidden = $("s5").hidden = true; $("s3").hidden = false; $("work").hidden = true; clear($("runMsg"));
  clear($("chosen"), "You picked ", el("b", {}, nameOf(s)), ".");
  $("name").value = s.kind === "schematic" ? (s.name || "").replace(/_/g, " ").toUpperCase().slice(0, 20) : (s.name || "").slice(0, 20);
  const p = S.pics[s.index]; clear($("chosenPic"), ...(p ? bigPicture(p.picture) : []));
  go("h3"); $("run").focus({ preventScroll: true });
}
function idle() { $("run").hidden = false; $("stop").hidden = true; $("flights").disabled = false; }
$("run").addEventListener("click", async () => {
  const s = S.sources.find((q) => q.index === S.pick); if (!s) return;
  const gen = S.gen; let job = null;
  $("run").hidden = true; $("stop").hidden = false; $("flights").disabled = true; $("stop").focus();
  $("s4").hidden = $("s5").hidden = true; clear($("runMsg")); clear($("log")); $("work").hidden = false; $("now").textContent = "Starting ...";
  $("bar").removeAttribute("value"); let stage = null, last = "", t0 = Date.now();
  const mark = (name) => { stage = name; let on = false; for (const li of $("stages").children) { const me = li.dataset.s === name; li.className = me ? "on" : on ? "" : "ok"; if (me) on = true; } };
  mark("read");
  const tick = setInterval(() => { if (S.run === job && job) $("now").textContent = last + "  (" + Math.round((Date.now() - t0) / 1000) + " s)"; }, 1000);
  try {
    job = (await api("run", { list: S.list, index: s.index, flights: $("flights").checked, name: $("name").value })).job; S.run = job;
    const a = await follow(job, (e) => {
      if (e.ev === "picture") { clear($("chosenPic"), ...bigPicture(e.picture)); return; }
      if (e.stage) { mark(e.stage); $("bar").removeAttribute("value"); }
      if (typeof e.share === "number") $("bar").value = e.share;
      if (e.text) { last = e.text; $("now").textContent = last; $("log").append(el("div", {}, e.t.toFixed(0) + " s  " + e.text)); $("log").scrollTop = $("log").scrollHeight; }
    }, () => S.run === job && gen === S.gen);
    if (!a) return;
    idle(); S.run = null;
    if (a.state === "done") {
      $("bar").value = 1; for (const li of $("stages").children) li.className = "ok"; $("now").textContent = "Done after " + Math.round(a.seconds) + " seconds.";
      S.done = job; result(a.view, a.place);
    } else if (a.state === "stopped") { $("work").hidden = true; clear($("runMsg"), note("Stopped. Nothing was saved.")); $("run").focus(); }
    else {
      $("work").hidden = true;
      clear($("runMsg"), note(a.error, "bad"), a.detail ? el("details", {}, el("summary", {}, "Technical details (for asking for help)"), el("pre", {}, a.detail)) : ""); $("run").focus();
    }
  } catch (x) { if (!job || S.run === job) { idle(); S.run = null; $("work").hidden = true; clear($("runMsg"), note(x.message, "bad")); } }
  finally { clearInterval(tick); }
});
$("stop").addEventListener("click", () => { $("now").textContent = "Stopping ..."; if (S.run) api("stop", { job: S.run }).catch(() => {}); });

// ------------------------------------------------------------------ step 4
const LV = { error: "Fix this", warn: "Careful", info: "Good to know" };
function finding(f) {
  return el("div", { class: "find " + f.level }, el("span", { class: "lv" }, LV[f.level]), " ", f.marks.flatMap((m) => [el("span", { class: "dot", title: "Marked with this number in the picture" }, String(m.n)), " "]), el("p", {}, f.text), f.fix ? el("p", {}, el("b", {}, "What to do: "), f.fix) : "");
}
function rows(L) { return el("table", {}, el("tbody", {}, L)); }
function fold(title, open, ...kids) { return el("details", { open }, el("summary", {}, title), ...kids); }
function result(v, place) {
  S.view = v;
  const marks = v.findings.flatMap((f) => f.marks.map((m) => [m.n, m]));
  const must = v.findings.filter((f) => f.level !== "info"), info = v.findings.filter((f) => f.level === "info");
  const R = clear($("result"), el("div", { class: "verdict " + v.verdict.level }, el("b", {}, v.verdict.title), v.verdict.text));
  if (v.saved && v.source.kind === "sublevel") R.append(el("p", { class: "soft small" }, freshness(v.saved).replace("these aircraft", "this aircraft")));
  if (v.picture) R.append(el("div", { class: "pics" }, bigPicture(v.picture, marks)));
  if (must.length) R.append(el("h3", {}, "What to look at first"), ...must.map(finding));
  if (v.numbers.length) R.append(el("h3", {}, "What it can do"), rows(v.numbers.map((n) => el("tr", {}, el("th", { scope: "row" }, n.label, n.help ? el("div", { class: "soft small" }, n.help) : ""), el("td", { class: "n" }, n.value + (n.unit ? " " + n.unit : ""))))),
    el("p", { class: "soft small" }, "1 block is 1 metre. 10 m/s is 36 km/h."));
  if (v.flights.length) R.append(fold("Simulated flights (" + v.flights.length + ")", v.flights.some((f) => f.good === false), rows(v.flights.map((f) => el("tr", {}, el("th", { scope: "row" }, f.name), el("td", {}, f.result))))));
  if (v.set.length) R.append(fold("What was set automatically (" + v.set.length + ")", false, rows(v.set.map((s) => el("tr", {}, el("th", { scope: "row" }, s.label), el("td", {}, s.value, s.sure && s.sure !== "sure" ? el("span", { class: "soft" }, " (" + s.sure + ")") : ""))))));
  if (v.later.length) R.append(fold("What is still measured in the game (" + v.later.length + ")", true, el("ul", {}, v.later.map((u) => el("li", {}, el("b", {}, u.what), u.why ? ": " + u.why : "")))));
  if (info.length) R.append(fold("Good to know (" + info.length + ")", !must.length, ...info.map(finding)));
  if (v.notes.length) R.append(fold("Assumptions (" + v.notes.length + ")", false, el("ul", {}, v.notes.map((n) => el("li", {}, n)))));
  if (v.log) R.append(fold("Log of the tuning", false, el("pre", {}, v.log)));
  $("s4").hidden = $("s5").hidden = false; $("place").value = place; clear($("saveMsg")); clear($("install"));
  clear($("chosenPic")); go("h4");
}

// ------------------------------------------------------------------ step 5
$("saveForm").addEventListener("submit", async (e) => {
  e.preventDefault(); clear($("saveMsg")); clear($("install"));
  const b = e.target.querySelector("button"); b.disabled = true;
  try {
    const a = await api("save", { job: S.done, path: $("place").value });
    const open = a.canOpen ? el("button", { type: "button", class: "quiet", onclick: () => api("open", { saved: a.saved }).catch((x) => $("saveMsg").append(note(x.message, "bad"))) }, "Open the folder") : "";
    clear($("saveMsg"), note("Saved: " + a.path, "good"), open);
    clear($("install"), el("h3", {}, "How it gets into the game (also in INSTALL.txt)"), el("pre", { tabindex: "0" }, a.install));
  } catch (x) {
    clear($("saveMsg"), note(x.message, "bad"));
    if (x.more && x.more.better) $("saveMsg").append(el("button", { type: "button", onclick: () => { $("place").value = x.more.better; $("saveForm").requestSubmit(); } }, "Save as “" + x.more.better.split(/[\\/]/).pop() + "”"));
  } finally { b.disabled = false; }
});

$("quit").addEventListener("click", async () => {
  await api("quit").catch(() => {});
  document.querySelector("main").replaceChildren(note("The program has ended. You can close this page.", "good")); $("quit").hidden = true;
});
api("places").then((a) => showPlaces(a.places)).catch((x) => clear($("places"), note(x.message, "bad")));
