// Days, saved data and stats. No DOM in here, so it can be tested with Node.

export const YEAR = 2027;
export const DAYS = 365;
const MONTH_LENGTHS = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
export const WORDS = ["Awful", "Bad", "Rough", "Meh", "Okay", "Decent", "Good", "Great", "Amazing", "Perfect"];
export const DEFAULT_TAGS = ["Friends", "Family", "Work", "Exercise", "Outdoors", "Travel",
  "Creative", "Rest", "Good sleep", "Bad sleep", "Stress", "Sick"];

// A day is its position in the year, 1 to 365, so time zones can't shift it.
export function dayFrom(month, day) {
  if (!(month >= 1 && month <= 12 && day >= 1 && day <= MONTH_LENGTHS[month - 1])) return null;
  return MONTH_LENGTHS.slice(0, month - 1).reduce((a, b) => a + b, 0) + day;
}

export function parts(ordinal) {
  let rest = ordinal;
  for (let m = 0; m < 12; m++) {
    if (rest <= MONTH_LENGTHS[m]) return { month: m + 1, day: rest };
    rest -= MONTH_LENGTHS[m];
  }
  return null;
}

/** 0 = Sunday ... 6 = Saturday. 1 January 2027 is a Friday. */
export const weekday = (ordinal) => (ordinal - 1 + 5) % 7;
const isWeekend = (ordinal) => weekday(ordinal) % 6 === 0;

export function iso(ordinal) {
  const { month, day } = parts(ordinal);
  return `${YEAR}-${String(month).padStart(2, "0")}-${String(day).padStart(2, "0")}`;
}

export function parseIso(text) {
  const match = /^2027-(\d\d)-(\d\d)$/.exec(text);
  return match ? dayFrom(Number(match[1]), Number(match[2])) : null;
}

/** { today, elapsed, daysUntil } for the phone's local date. */
export function phaseAt(now) {
  const year = now.getFullYear();
  if (year > YEAR) return { today: null, elapsed: DAYS, daysUntil: 0 };
  if (year === YEAR) {
    const today = dayFrom(now.getMonth() + 1, now.getDate());
    return { today, elapsed: today, daysUntil: 0 };
  }
  const start = Date.UTC(YEAR, 0, 1);
  const current = Date.UTC(year, now.getMonth(), now.getDate());
  return { today: null, elapsed: 0, daysUntil: Math.round((start - current) / 86400000) };
}

// --- Saved data. Same format as the iPhone app's backups. ---

export const emptyJournal = () => ({ tags: [...DEFAULT_TAGS], entries: {} });

export const encode = (journal) =>
  JSON.stringify({ version: 1, tags: journal.tags, entries: journal.entries }, null, 2);

/** Throws unless every day and rating is valid. */
export function decode(text) {
  const fail = () => { throw new Error("This file isn't a Rate 2027 backup, or it contains days or ratings that aren't valid."); };
  let file;
  try { file = JSON.parse(text); } catch { fail(); }
  const strings = (list) => Array.isArray(list) && list.every((item) => typeof item === "string");
  if (!file || file.version !== 1 || !strings(file.tags) || !file.entries || typeof file.entries !== "object") fail();
  const entries = {};
  for (const [key, entry] of Object.entries(file.entries)) {
    if (!parseIso(key) || !entry || !Number.isInteger(entry.rating) || entry.rating < 1 || entry.rating > 10
      || typeof entry.note !== "string" || !strings(entry.tags)) fail();
    entries[key] = { rating: entry.rating, note: entry.note, tags: [...entry.tags] };
  }
  return { tags: [...file.tags], entries };
}

export function csv(journal) {
  const quote = (text) => `"${text.replaceAll('"', '""')}"`;
  const rows = Object.keys(journal.entries).sort().map((key) => {
    const { rating, tags, note } = journal.entries[key];
    return `${key},${rating},${quote(tags.join("; "))},${quote(note)}`;
  });
  return ["date,rating,tags,note", ...rows].join("\r\n") + "\r\n";
}

// --- Stats ---

const mean = (values) => (values.length ? values.reduce((a, b) => a + b, 0) / values.length : null);
export const GOOD = 7;
export const LOW = 4;

export function computeStats(entries, elapsed) {
  const days = Object.keys(entries).sort()
    .map((key) => ({ day: parseIso(key), ...entries[key] }))
    .filter((d) => d.day <= elapsed);
  const rating = new Map(days.map((d) => [d.day, d.rating]));
  const ratings = days.map((d) => d.rating);
  const average = mean(ratings);
  const where = (test) => days.filter(test).map((d) => d.rating);
  const share = (test) => (days.length ? ratings.filter(test).length / days.length : 0);
  const bucket = (test) => { const r = where(test); return { average: mean(r), count: r.length }; };

  const sorted = [...ratings].sort((a, b) => a - b);
  const middle = Math.floor(sorted.length / 2);
  const median = !sorted.length ? null : sorted.length % 2 ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2;

  // Average of a day and the six before it.
  const windowAverage = (end, minimum) => {
    const values = [];
    for (let d = end - 6; d <= end; d++) if (rating.has(d)) values.push(rating.get(d));
    return values.length >= minimum ? mean(values) : null;
  };
  const trend = [];   // separate stretches, so the line breaks at gaps
  const weeks = [];
  for (let d = 1; d <= elapsed; d++) {
    const value = windowAverage(d, 3);
    if (value !== null) {
      const stretch = trend.at(-1);
      if (stretch?.at(-1).day === d - 1) stretch.push({ day: d, value });
      else trend.push([{ day: d, value }]);
    }
    const week = d >= 7 ? windowAverage(d, 5) : null;
    if (week !== null) weeks.push({ start: d - 6, end: d, average: week });
  }
  const pick = (list, better) => list.reduce((best, item) => (!best || better(item, best) ? item : best), null);

  const longestRun = (test) => {
    let best = null, length = 0;
    for (let d = 1; d <= elapsed; d++) {
      length = rating.has(d) && test(rating.get(d)) ? length + 1 : 0;
      if (length > (best?.length ?? 0)) best = { start: d - length + 1, end: d, length };
    }
    return best;
  };
  // An unrated today doesn't break the streak yet.
  let currentStreak = 0;
  for (let d = rating.has(elapsed) ? elapsed : elapsed - 1; rating.has(d); d--) currentStreak++;

  const swings = days.filter((d) => rating.has(d.day - 1))
    .map((d) => ({ day: d.day, change: d.rating - rating.get(d.day - 1) }));

  const recent = where((d) => d.day > elapsed - 30);
  const earlier = where((d) => d.day <= elapsed - 30 && d.day > elapsed - 60);

  const tags = [...new Set(days.flatMap((d) => d.tags))].flatMap((tag) => {
    const on = where((d) => d.tags.includes(tag));
    const off = where((d) => !d.tags.includes(tag));
    return on.length >= 3 && off.length >= 3
      ? [{ tag, average: mean(on), count: on.length, difference: mean(on) - mean(off) }] : [];
  }).sort((a, b) => b.difference - a.difference || a.tag.localeCompare(b.tag));

  return {
    days, average, median, count: days.length,
    completion: elapsed ? days.length / elapsed : 0,
    spread: days.length > 1 ? Math.sqrt(mean(ratings.map((r) => (r - average) ** 2))) : null,
    goodShare: share((r) => r >= GOOD),
    lowShare: share((r) => r <= LOW),
    distribution: WORDS.map((_, i) => ratings.filter((r) => r === i + 1).length),
    byMonth: MONTH_LENGTHS.map((_, i) => bucket((d) => parts(d.day).month === i + 1)),
    byWeekday: [0, 1, 2, 3, 4, 5, 6].map((w) => bucket((d) => weekday(d.day) === w)),
    weekend: bucket((d) => isWeekend(d.day)).average,
    weekdays: bucket((d) => !isWeekend(d.day)).average,
    recentChange: recent.length >= 7 && earlier.length >= 7 ? mean(recent) - mean(earlier) : null,
    trend,
    bestWeek: pick(weeks, (a, b) => a.average > b.average),
    worstWeek: pick(weeks, (a, b) => a.average < b.average),
    currentStreak,
    longestStreak: longestRun(() => true),
    longestGood: longestRun((r) => r >= GOOD),
    longestLow: longestRun((r) => r <= LOW),
    biggestRise: pick(swings.filter((s) => s.change > 0), (a, b) => a.change > b.change),
    biggestDrop: pick(swings.filter((s) => s.change < 0), (a, b) => a.change < b.change),
    best: [...days].sort((a, b) => b.rating - a.rating || b.day - a.day).slice(0, 5),
    worst: [...days].sort((a, b) => a.rating - b.rating || b.day - a.day).slice(0, 5),
    tags,
  };
}

/** Made-up ratings for `?demo`. Never saved. */
export function demoJournal(elapsed) {
  const journal = emptyJournal();
  let seed = 2027;
  const random = () => {
    seed = (seed + 0x6d2b79f5) | 0;
    let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
  const effects = [["Friends", 0.22, 1], ["Exercise", 0.3, 0.6], ["Work", 0.45, -0.3],
    ["Bad sleep", 0.15, -1.4], ["Outdoors", 0.2, 0.8], ["Stress", 0.13, -1.2]];
  for (let d = 1; d <= elapsed; d++) {
    if (random() < 0.05 && d <= elapsed - 12) continue;
    let score = 5.8 + 1.3 * Math.sin((d - 60) / 58) + (isWeekend(d) ? 1.1 : 0) + (random() - 0.5) * 4.5;
    const tags = [];
    for (const [tag, chance, effect] of effects) if (random() < chance) { tags.push(tag); score += effect; }
    const rating = Math.min(10, Math.max(1, Math.round(score)));
    journal.entries[iso(d)] = { rating, note: rating === 10 ? "One to remember." : "", tags };
  }
  return journal;
}
