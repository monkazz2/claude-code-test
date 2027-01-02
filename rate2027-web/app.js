import { DAYS, WORDS, computeStats, csv, dayFrom, decode, demoJournal, emptyJournal, encode, iso, parseIso, parts, phaseAt, weekday } from "./journal.js";

const KEY = "rate2027.journal";
const $ = (id) => document.getElementById(id);
const esc = (text) => String(text).replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);

// --- State ---

const demo = new URLSearchParams(location.search).get("demo");
const now = () => {
  const day = demo === null ? null : parseIso(demo) ?? 261;
  return day ? new Date(2027, 0, day, 12) : new Date();
};
let phase = phaseAt(now());
let journal = emptyJournal();
/** False when saved data couldn't be read. Saving then would wipe it. */
let canSave = true;
let tab = "today";
let layout = "grid";
let sheetDay = null;
let addingTag = false;
/** Today shows a "Saved" card unless this is true. */
let editingToday = false;

function load() {
  if (demo !== null) { journal = demoJournal(phase.elapsed); return; }
  let text;
  try { text = localStorage.getItem(KEY); } catch {
    canSave = false;
    toast("This browser is blocking storage, so ratings can't be saved. Turn off private browsing and try again.");
    return;
  }
  if (text === null) { journal = emptyJournal(); return; }
  try { journal = decode(text); } catch {
    try {
      localStorage.setItem(`${KEY}.damaged-${Date.now()}`, text);
      localStorage.removeItem(KEY);
      toast("Your saved ratings were damaged and have been set aside. You can restore a backup in Settings.");
    } catch {
      canSave = false;
      toast("Your saved ratings couldn't be opened, so editing is off to protect them.");
    }
  }
}

/** Applies an edit and saves it. If saving fails, the edit is undone so the screen stays truthful. */
function change(edit) {
  if (!canSave) return false;
  const copy = structuredClone(journal);
  edit(copy);
  if (demo === null) {
    try { localStorage.setItem(KEY, encode(copy)); } catch {
      toast("That change couldn't be saved. Your iPhone may be out of storage.");
      return false;
    }
  }
  journal = copy;
  return true;
}

const entryOf = (day) => journal.entries[iso(day)];
const open = (day) => canSave && day <= phase.elapsed;

let toastTimer;
function toast(text) {
  $("toast").textContent = text;
  // As a popover it also shows above an open day.
  $("toast").hidePopover?.();
  $("toast").showPopover?.();
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => { $("toast").textContent = ""; }, 6000);
}

// --- Formatting. The app is in English but follows the region's date order and week start. ---

const locale = /^en/i.test(navigator.language) ? navigator.language : "en-GB";
const formatter = (options) => new Intl.DateTimeFormat(locale, { timeZone: "UTC", ...options });
const formats = {
  long: formatter({ weekday: "long", day: "numeric", month: "long" }),
  medium: formatter({ weekday: "short", day: "numeric", month: "short" }),
  short: formatter({ day: "numeric", month: "short" }),
  month: formatter({ month: "long" }), mon: formatter({ month: "short" }), m: formatter({ month: "narrow" }),
  weekday: formatter({ weekday: "long" }), wed: formatter({ weekday: "short" }), w: formatter({ weekday: "narrow" }),
};
const name = (day, style = "medium") => formats[style].format(Date.UTC(2027, 0, day));
const monthName = (month, style = "month") => name(dayFrom(month, 1), style);
const weekdayName = (w, style) => name(3 + w, style); // 3 January 2027 is a Sunday
const weekOrder = (() => {
  let first = 1;
  try {
    const region = new Intl.Locale(navigator.language);
    first = (region.getWeekInfo?.() ?? region.weekInfo)?.firstDay ?? 1;
  } catch { /* Monday */ }
  return [0, 1, 2, 3, 4, 5, 6].map((i) => (first + i) % 7);
})();
const one = (x) => x.toFixed(1);
const signed = (x, digits = 1) => {
  const size = Math.abs(x).toFixed(digits);
  return Number(size) === 0 ? size : (x > 0 ? "+" : "−") + size;
};
const percent = (x) => `${Math.round(x * 100)}%`;
const plural = (n, word) => `${n} ${word}${n === 1 ? "" : "s"}`;

// --- Views ---

const card = (title, body, subtitle = "") => `<section class="card">${title ? `<div><h2>${title}</h2>${subtitle}</div>` : ""}${body}</section>`;
const note = (text) => `<p class="muted small">${text}</p>`;
/** A button that runs actions[act](arg). */
const button = (act, arg, label, attrs = "") => `<button type="button" data-act="${act}" data-arg="${esc(arg)}" ${attrs}>${label}</button>`;

function editor(day) {
  const entry = entryOf(day);
  const ratings = WORDS.map((word, i) => button("rate", `${day}:${i + 1}`, i + 1,
    `class="r${i + 1}" aria-label="${i + 1}, ${word}" aria-pressed="${entry?.rating === i + 1}" ${open(day) ? "" : "disabled"}`)).join("");
  const head = card("", `<div class="row"><p class="word">${entry ? WORDS[entry.rating - 1] : "How was it?"}</p>
    ${entry ? `<span class="muted">${entry.rating}/10</span>` : ""}</div>
    <div class="ratings ${entry ? "rated" : ""}">${ratings}</div>`);
  if (!entry) return head + note("Pick a rating to add tags and a note.");
  const chips = journal.tags.map((tag) => button("tag", `${day}:${tag}`, esc(tag), `class="chip" aria-pressed="${entry.tags.includes(tag)}"`)).join("");
  const add = addingTag
    ? `<form data-form="tag" data-day="${day}"><input type="text" name="tag" aria-label="New tag" placeholder="New tag" maxlength="30" autocomplete="off"><button class="button">Add</button></form>` : "";
  return head
    + card("What shaped it?", `<div class="chips">${chips}${addingTag ? "" : button("addTag", "", "+ New tag", 'class="chip add"')}</div>${add}`)
    + card("Note", `<textarea data-note="${day}" aria-label="Note" placeholder="What happened?">${esc(entry.note)}</textarea>`)
    + button("save", day, "Save day", 'class="button wide"');
}

function savedCard(day) {
  const { rating, tags, note: text } = entryOf(day);
  return card("", `<div class="row"><p class="saved"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>Day saved</p>${button("edit", day, "Edit", 'class="link" aria-label="Day saved. Edit"')}</div>
    <div class="day"><span class="badge r${rating}">${rating}</span><span class="word">${WORDS[rating - 1]}</span></div>
    ${tags.length ? `<p class="muted wrap">${tags.map(esc).join(", ")}</p>` : ""}${text ? `<p class="wrap">${esc(text)}</p>` : ""}`);
}

function installHint() {
  const isPhone = /iPhone|iPad/.test(navigator.userAgent);
  const installed = navigator.standalone || matchMedia("(display-mode: standalone)").matches;
  if (!isPhone || installed || demo !== null) return "";
  return card("Add this to your Home Screen first",
    `<p>Tap <b>Share</b> in Safari, then <b>Add to Home Screen</b>. Open it from there before you start rating: the Home Screen app keeps its own ratings, separate from Safari.</p>`);
}

function todayView() {
  const { today, elapsed, daysUntil } = phase;
  let body;
  if (daysUntil) {
    body = `<h1>Rate 2027</h1>${card(`2027 starts in ${plural(daysUntil, "day")}`, "<p>Come back on 1 January to rate your first day.</p>")}`;
  } else if (today) {
    const streak = computeStats(journal.entries, elapsed).currentStreak;
    body = `<h1>${name(today, "long")}</h1>
      <div class="muted small"><div class="row" style="margin-bottom:8px"><span>Day ${today} of 365</span>${streak ? `<span>${streak}-day streak</span>` : ""}</div>
      <div class="progress"><i style="width:${today / DAYS * 100}%"></i></div></div>${installHint()}${entryOf(today) && !editingToday ? savedCard(today) : editor(today)}`;
  } else {
    const count = Object.keys(journal.entries).length;
    body = `<h1>That was 2027</h1>${card("", `<p>You rated ${count} of 365 days.</p>${button("tab", "stats", "See your year in stats", 'class="button"')}`)}`;
  }
  const missed = [];
  for (let d = today ? today - 1 : elapsed; d >= 1; d--) if (!entryOf(d)) missed.push(d);
  if (missed.length) {
    body += card(`${plural(missed.length, "day")} to catch up on`,
      `<div class="scroll">${missed.slice(0, 30).map((d) => button("open", d, name(d), 'class="chip"')).join("")}</div>`);
  }
  return body;
}

function cell(day, label) {
  const rating = entryOf(day)?.rating;
  const style = rating ? `r${rating}` : open(day) ? "cell missed" : "cell";
  const status = rating ? `rated ${rating}` : open(day) ? "not rated" : "not here yet";
  return button("open", day, label, `class="${style}${day === phase.today ? " today" : ""}" aria-label="${name(day, "long")}, ${status}" ${open(day) ? "" : "disabled"}`);
}

function yearView() {
  const segment = (id, label) => button("layout", id, label, `aria-pressed="${layout === id}"`);
  let body;
  if (layout === "grid") {
    let cells = "<span></span>";
    for (let m = 1; m <= 12; m++) cells += `<span aria-hidden="true">${monthName(m, "m")}</span>`;
    for (let d = 1; d <= 31; d++) {
      cells += `<span aria-hidden="true">${d}</span>`;
      for (let m = 1; m <= 12; m++) { const day = dayFrom(m, d); cells += day ? cell(day, "") : "<span></span>"; }
    }
    const legend = WORDS.map((_, i) => `<span class="r${i + 1}">${i + 1}</span>`).join("");
    body = card("", `<div class="year">${cells}</div><div class="legend" role="img" aria-label="Colours run from 1, red, to 10, green">${legend}</div>`);
  } else {
    const { byMonth } = computeStats(journal.entries, phase.elapsed);
    body = byMonth.map(({ average }, i) => {
      const first = dayFrom(i + 1, 1);
      const last = i === 11 ? DAYS : dayFrom(i + 2, 1) - 1;
      let cells = weekOrder.map((w) => `<span aria-hidden="true">${weekdayName(w, "w")}</span>`).join("")
        + "<span></span>".repeat(weekOrder.indexOf(weekday(first)));
      for (let d = first; d <= last; d++) cells += cell(d, parts(d).day);
      return `<section class="card" id="month${i + 1}"><div class="row"><h2>${monthName(i + 1)}</h2>${average === null ? "" : `<span class="muted small">Average ${one(average)}</span>`}</div><div class="month">${cells}</div></section>`;
    }).join("");
  }
  return `<h1>2027</h1><div class="segments">${segment("grid", "Whole year")}${segment("months", "Months")}</div>${body}`;
}

const tile = (value, label) => `<div><b>${value}</b><span class="muted small">${label}</span></div>`;
const stat = (label, value, detail = "") =>
  `<div class="row"><span>${label}</span><span class="right"><b>${value}</b>${detail ? `<br><span class="muted small">${detail}</span>` : ""}</span></div>`;

/** items: [label, full name, value, text]. Bars share a fixed maximum so they compare fairly. */
const bars = (items, max) => `<div class="bars" role="list">${items.map(([label, full, value, text]) =>
  `<div role="listitem" aria-label="${full}: ${value ? text : "none"}">${value ? text : ""}<i style="height:${value ? value / max * 118 : 0}px"></i><span>${label}</span></div>`).join("")}</div>`;

const TREND = { width: 340, height: 190, left: 2, right: 20, top: 6, bottom: 20 };
const trendEnd = () => Math.max(phase.elapsed, 31);
const trendX = (day) => TREND.left + (day - 1) / (trendEnd() - 1) * (TREND.width - TREND.left - TREND.right);
const trendY = (value) => TREND.top + (10.3 - value) / 9.6 * (TREND.height - TREND.top - TREND.bottom);
const TREND_HINT = "Dots are days, the line is the 7-day average. Drag to inspect.";

function trendChart(stats) {
  const { width, height, right, bottom } = TREND;
  let svg = "";
  for (const v of [1, 4, 7, 10]) {
    svg += `<line class="grid" x1="0" x2="${width - right}" y1="${trendY(v)}" y2="${trendY(v)}"/><text x="${width}" y="${trendY(v) + 4}" text-anchor="end">${v}</text>`;
  }
  const months = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12].filter((m) => dayFrom(m, 1) <= trendEnd() - 5);
  for (const m of months) svg += `<text x="${trendX(dayFrom(m, 1))}" y="${height - bottom + 16}">${monthName(m, months.length > 6 ? "m" : "mon")}</text>`;
  for (const d of stats.days) svg += `<circle class="dot" cx="${trendX(d.day).toFixed(1)}" cy="${trendY(d.rating).toFixed(1)}" r="1.8"/>`;
  for (const stretch of stats.trend) {
    svg += `<polyline class="line" points="${stretch.map((p) => `${trendX(p.day).toFixed(1)},${trendY(p.value).toFixed(1)}`).join(" ")}"/>`;
  }
  return `<svg class="trend" viewBox="0 0 ${width} ${height}" role="img" aria-label="7-day average across the year">${svg}<line class="rule" y1="0" y2="${height - bottom}" visibility="hidden"/></svg>`;
}

function inspectTrend(event) {
  const svg = event.target.closest?.(".trend");
  if (!svg) return;
  const box = svg.getBoundingClientRect();
  const x = (event.clientX - box.left) / box.width * TREND.width;
  const ratio = (x - TREND.left) / (TREND.width - TREND.left - TREND.right);
  const day = Math.min(phase.elapsed, Math.max(1, Math.round(ratio * (trendEnd() - 1)) + 1));
  const rule = svg.querySelector(".rule");
  rule.setAttribute("x1", trendX(day));
  rule.setAttribute("x2", trendX(day));
  rule.setAttribute("visibility", "visible");
  const rating = entryOf(day)?.rating;
  const average = computeStats(journal.entries, phase.elapsed).trend.flat().find((p) => p.day === day);
  $("trendText").textContent = `${name(day, "short")}: ${rating ? `rated ${rating}` : "not rated"}${average ? `, 7-day average ${one(average.value)}` : ""}`;
}

function statsView() {
  const s = computeStats(journal.entries, phase.elapsed);
  if (!s.count) return `<h1>Stats</h1>${card("No stats yet", "<p>Rate your first day and your numbers will show up here.</p>")}`;
  const c = s.recentChange;
  const change = c === null ? "" : `<p class="muted small">${Math.abs(c) < 0.05 ? "Last 30 days: level with the 30 before"
    : `Last 30 days: ${one(Math.abs(c))} ${c > 0 ? "higher" : "lower"} than the 30 before`}</p>`;
  const span = (r) => (r.start === r.end ? name(r.start, "short") : `${name(r.start, "short")} – ${name(r.end, "short")}`);
  const run = (label, r) => stat(label, r ? plural(r.length, "day") : "None yet", r ? span(r) : "");
  const ratedMonths = s.byMonth.map((b, i) => ({ ...b, month: i + 1 })).filter((b) => b.count);
  const bestMonth = ratedMonths.reduce((a, b) => (b.average > a.average ? b : a));
  const averageBar = (b, label, full) => [label, full, b.average, b.count ? one(b.average) : ""];
  const list = (title, days) => card(title, days.map((d) => button("open", d.day,
    `<span class="badge r${d.rating}">${d.rating}</span><span>${name(d.day)}${d.note ? `<br><span class="muted small">${esc(d.note)}</span>` : ""}</span>`, 'class="day"')).join(""));
  const highs = [
    s.bestWeek && stat("Best 7 days", one(s.bestWeek.average), span(s.bestWeek)),
    s.worstWeek && stat("Toughest 7 days", one(s.worstWeek.average), span(s.worstWeek)),
    s.biggestRise && stat("Biggest jump overnight", signed(s.biggestRise.change, 0), name(s.biggestRise.day)),
    s.biggestDrop && stat("Biggest drop overnight", signed(s.biggestDrop.change, 0), name(s.biggestDrop.day)),
  ].filter(Boolean).join("");

  return `<h1>Stats</h1>`
    + card("", `<div><p class="muted small">Average day</p><p><span class="hero">${s.average.toFixed(2)}</span> <span class="muted">out of 10</span></p>${change}</div>
      <div class="tiles">${tile(s.count, "Days rated")}${tile(percent(s.completion), "Of days so far")}${tile(s.median, "Median")}
      ${tile(percent(s.goodShare), "Good (7+)")}${tile(percent(s.lowShare), "Low (1–4)")}${tile(s.spread === null ? "–" : `±${one(s.spread)}`, "Typical swing")}</div>`)
    + card("Trend", s.trend.length ? trendChart(s) : note("Rate at least 3 days within a week to see your trend."),
      s.trend.length ? `<p class="muted small" id="trendText">${TREND_HINT}</p>` : "")
    + card("How often you gave each rating", bars(s.distribution.map((n, i) => [i + 1, `Rating ${i + 1}`, n, n]), Math.max(...s.distribution)))
    + card("Average by month", bars(s.byMonth.map((b, i) => averageBar(b, monthName(i + 1, "m"), monthName(i + 1))), 10),
      ratedMonths.length > 1 ? note(`${monthName(bestMonth.month)} is your best month so far`) : "")
    + card("Average by weekday", bars(weekOrder.map((w) => averageBar(s.byWeekday[w], weekdayName(w, "wed"), weekdayName(w, "weekday"))), 10)
      + (s.weekend !== null && s.weekdays !== null ? `<div class="tiles two">${tile(one(s.weekdays), "Monday to Friday")}${tile(one(s.weekend), "Weekends")}</div>` : ""))
    + card("What goes with better days", s.tags.length
      ? s.tags.map((t) => stat(`${esc(t.tag)}<br><span class="muted small">${t.count} days, average ${one(t.average)}</span>`, signed(t.difference))).join("")
      : note("Use a tag on at least 3 days to see how those days compare."),
      s.tags.length ? note("Average with each tag, compared with days without it") : "")
    + card("Streaks", stat("Rating streak now", plural(s.currentStreak, "day")) + run("Longest rating streak", s.longestStreak)
      + run("Longest good run (7+)", s.longestGood) + run("Longest low run (1–4)", s.longestLow))
    + (highs ? card("Highs and lows", highs) : "")
    + list("Best days", s.best) + list("Toughest days", s.worst);
}

function settingsView() {
  return `<h1>Settings</h1>
    <section class="card list">${button("backup", "", "Save backup", 'class="link"')}${button("restore", "", "Restore backup", 'class="link"')}${button("csv", "", "Export spreadsheet (CSV)", 'class="link"')}</section>
    ${note("Your ratings are stored only on this device. Save a backup to Files or iCloud now and then: deleting the app or clearing Safari's website data erases them.")}
    ${card("Daily reminder", "<p>This app can't send notifications itself. In the iPhone's Reminders app, add “Rate my day” and set it to repeat daily at a time you like.</p>")}
    <section class="card list">${journal.tags.map((tag) => `<div class="row"><span>${esc(tag)}</span>${button("deleteTag", tag, "Delete", `class="link danger" aria-label="Delete ${esc(tag)}"`)}</div>`).join("") || "<p class='row'>No tags</p>"}</section>
    ${note("You can add tags when you rate a day.")}
    <section class="card list">${button("erase", "", "Erase everything", 'class="link danger"')}</section>`;
}

const TABS = {
  today: ["Today", todayView, '<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M2 12h2M20 12h2M5 5l1.4 1.4M17.6 17.6L19 19M5 19l1.4-1.4M17.6 6.4L19 5"/>'],
  year: ["Year", yearView, '<rect x="3" y="3" width="7" height="7" rx="1.5"/><rect x="14" y="3" width="7" height="7" rx="1.5"/><rect x="3" y="14" width="7" height="7" rx="1.5"/><rect x="14" y="14" width="7" height="7" rx="1.5"/>'],
  stats: ["Stats", statsView, '<path d="M5 20v-7M12 20V4M19 20v-11"/>'],
  settings: ["Settings", settingsView, '<path d="M4 7h9M19 7h1M4 17h1M11 17h9"/><circle cx="16" cy="7" r="3"/><circle cx="8" cy="17" r="3"/>'],
};

function render() {
  const { act, arg } = document.activeElement?.dataset ?? {};
  const scroll = document.querySelector(".scroll")?.scrollLeft;
  $("view").innerHTML = (demo === null ? "" : note("Example data. Nothing here is saved.")) + TABS[tab][1]();
  $("tabs").innerHTML = Object.entries(TABS).map(([id, [label, , icon]]) =>
    button("tab", id, `<svg viewBox="0 0 24 24" aria-hidden="true">${icon}</svg>${label}`, id === tab ? 'aria-current="page"' : "")).join("");
  if (sheetDay) {
    $("sheet").innerHTML = `<div class="sheet"><div class="row">${entryOf(sheetDay) ? button("clear", sheetDay, "Clear", 'class="link danger"') : "<span></span>"}
      <h2>${name(sheetDay)}</h2>${entryOf(sheetDay) ? button("save", sheetDay, "Save", 'class="link"') : button("close", "", "Close", 'class="link"')}</div>${editor(sheetDay)}</div>`;
  }
  const chips = document.querySelector(".scroll");
  if (chips && scroll) chips.scrollLeft = scroll;
  // Keep keyboard and VoiceOver focus on the control that was just used.
  if (act) {
    const scope = sheetDay ? $("sheet") : document;
    scope.querySelector(`[data-act="${act}"][data-arg="${CSS.escape(arg)}"]`)?.focus({ preventScroll: true });
  }
}

// --- Actions ---

async function exportFile(text, fileName, type) {
  const file = new File([text], fileName, { type });
  if (navigator.canShare?.({ files: [file] })) {
    try { await navigator.share({ files: [file] }); return; } catch (error) {
      if (error.name === "AbortError") return; // closed the share sheet
    }
  }
  const link = Object.assign(document.createElement("a"), { href: URL.createObjectURL(file), download: fileName });
  link.click();
  setTimeout(() => URL.revokeObjectURL(link.href), 60000);
}

const split = (arg) => { const at = arg.indexOf(":"); return [Number(arg.slice(0, at)), arg.slice(at + 1)]; };

const actions = {
  tab(id) { tab = id; addingTag = false; render(); scrollTo(0, 0); },
  layout(id) {
    layout = id;
    render();
    if (id === "months" && phase.today) $(`month${parts(phase.today).month}`).scrollIntoView();
  },
  open(arg) {
    sheetDay = Number(arg);
    addingTag = false;
    render();
    $("sheet").showModal();
    $("sheet").scrollTop = 0;
  },
  close() { $("sheet").close(); },
  rate(arg) {
    const [day, rating] = split(arg);
    if (!open(day)) return;
    if (day === phase.today) editingToday = true;
    if (change((j) => { j.entries[iso(day)] = { note: "", tags: [], ...j.entries[iso(day)], rating: Number(rating) }; })) {
      navigator.storage?.persist?.(); // ask the browser not to clear this data
    }
    render();
  },
  /** Edits are stored as they're made. This stores the note once more, then closes the day. */
  save(arg) {
    const day = Number(arg);
    const text = document.querySelector(`[data-note="${day}"]`).value;
    if (!change((j) => { j.entries[iso(day)].note = text; })) return; // change() has shown why
    if (day === phase.today) editingToday = false;
    addingTag = false;
    if (sheetDay) {
      $("sheet").close();
      toast(`${name(day)} saved`);
    } else {
      render();
      scrollTo(0, 0);
      document.querySelector("[data-act=edit]").focus({ preventScroll: true });
    }
  },
  edit() { editingToday = true; render(); document.querySelector(".ratings [aria-pressed=true]").focus({ preventScroll: true }); },
  tag(arg) {
    const [day, tag] = split(arg);
    change((j) => {
      const entry = j.entries[iso(day)];
      entry.tags = entry.tags.includes(tag) ? entry.tags.filter((t) => t !== tag) : [...entry.tags, tag];
    });
    render();
  },
  addTag() {
    addingTag = true;
    render();
    (sheetDay ? $("sheet") : $("view")).querySelector("[name=tag]").focus();
  },
  clear(arg) {
    if (!confirm("Clear this day? This removes its rating, tags and note.")) return;
    change((j) => { delete j.entries[iso(Number(arg))]; });
    render();
  },
  backup() { exportFile(encode(journal), "Rate 2027 backup.json", "application/json"); },
  csv() { exportFile(csv(journal), "Rate 2027.csv", "text/csv"); },
  restore() { $("restore").click(); },
  deleteTag(tag) {
    const used = Object.values(journal.entries).filter((e) => e.tags.includes(tag)).length;
    if (used && !confirm(`Delete “${tag}”? It's also removed from the ${plural(used, "day")} you used it on.`)) return;
    change((j) => {
      j.tags = j.tags.filter((t) => t !== tag);
      for (const entry of Object.values(j.entries)) entry.tags = entry.tags.filter((t) => t !== tag);
    });
    render();
  },
  erase() {
    if (!confirm("Erase everything? This deletes every rating, tag and note. You can't undo it without a backup.")) return;
    change((j) => Object.assign(j, emptyJournal()));
    render();
  },
};

document.addEventListener("click", (event) => {
  if (event.target === $("sheet")) return $("sheet").close(); // tapped outside
  const target = event.target.closest("[data-act]");
  if (target) actions[target.dataset.act](target.dataset.arg);
});
document.addEventListener("pointerdown", inspectTrend);
document.addEventListener("pointermove", inspectTrend);

$("sheet").addEventListener("close", () => { sheetDay = null; addingTag = false; $("sheet").innerHTML = ""; render(); });

// Saves while typing, without redrawing under the cursor.
document.addEventListener("input", (event) => {
  const day = Number(event.target.dataset.note);
  if (day && entryOf(day)) change((j) => { j.entries[iso(day)].note = event.target.value; });
});

document.addEventListener("submit", (event) => {
  event.preventDefault();
  const day = Number(event.target.dataset.day);
  const text = event.target.elements.tag.value.trim();
  addingTag = false;
  if (text) {
    change((j) => {
      const tag = j.tags.find((t) => t.toLowerCase() === text.toLowerCase()) ?? text;
      if (!j.tags.includes(tag)) j.tags.push(tag);
      const entry = j.entries[iso(day)];
      if (!entry.tags.includes(tag)) entry.tags.push(tag);
    });
  }
  render();
});

$("restore").addEventListener("change", async (event) => {
  const file = event.target.files[0];
  event.target.value = "";
  if (!file) return;
  try {
    const backup = decode(await file.text());
    const count = (j) => plural(Object.keys(j.entries).length, "rated day");
    if (!confirm(`The backup has ${count(backup)}. Replace the ${count(journal)} on this device?`)) return;
    if (change((j) => Object.assign(j, backup))) toast("Backup restored.");
    render();
  } catch (error) { toast(error.message); }
});

// A new day may have started while the app was in the background.
function refresh() {
  const next = phaseAt(now());
  if (next.elapsed === phase.elapsed && next.daysUntil === phase.daysUntil) return;
  phase = next;
  editingToday = false;
  render();
}
document.addEventListener("visibilitychange", () => { if (!document.hidden) refresh(); });
setInterval(refresh, 30000);
// Another tab changed the data.
addEventListener("storage", (event) => { if (event.key === KEY && demo === null) { load(); render(); } });

load();
render();
if ("serviceWorker" in navigator) navigator.serviceWorker.register("sw.js").catch(() => {});
