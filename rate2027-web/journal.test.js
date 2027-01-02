import assert from "node:assert/strict";
import { test } from "node:test";
import * as j from "./journal.js";

/** Ratings from 1 January on; null is an unrated day. */
const stats = (ratings, { tags = {}, elapsed = ratings.length } = {}) => {
  const entries = {};
  ratings.forEach((rating, i) => { if (rating) entries[j.iso(i + 1)] = { rating, note: "", tags: tags[i + 1] ?? [] }; });
  return j.computeStats(entries, elapsed);
};
const many = (value, count) => Array(count).fill(value);

test("days match the real calendar", () => {
  for (let d = 1; d <= 365; d++) {
    const date = new Date(Date.UTC(2027, 0, d));
    assert.equal(j.iso(d), date.toISOString().slice(0, 10));
    assert.equal(j.weekday(d), date.getUTCDay());
    assert.equal(j.parseIso(j.iso(d)), d);
  }
  for (const bad of ["2026-12-31", "2027-02-29", "2027-13-01", "2027-1-1", ""]) assert.equal(j.parseIso(bad), null);
});

test("phase before, during and after 2027", () => {
  assert.deepEqual(j.phaseAt(new Date(2026, 11, 31, 23, 59)), { today: null, elapsed: 0, daysUntil: 1 });
  assert.equal(j.phaseAt(new Date(2027, 0, 1, 0, 0)).today, 1);
  assert.equal(j.phaseAt(new Date(2027, 11, 31, 23, 59)).today, 365);
  assert.equal(j.phaseAt(new Date(2028, 0, 1)).elapsed, 365);
});

test("empty year", () => {
  for (const elapsed of [0, 1, 365]) {
    const s = stats([], { elapsed });
    assert.equal(s.average, null);
    assert.equal(s.median, null);
    assert.equal(s.currentStreak, 0);
    assert.equal(s.bestWeek, null);
    assert.equal(s.longestStreak, null);
    assert.deepEqual(s.trend, []);
  }
});

test("overview", () => {
  const s = stats([2, 4, null, 10, 8]);
  assert.equal(s.average, 6);
  assert.equal(s.median, 6);
  assert.equal(s.completion, 0.8);
  assert.equal(s.spread, Math.sqrt(10));
  assert.deepEqual(s.distribution, [0, 1, 0, 1, 0, 0, 0, 1, 0, 1]);
  assert.equal(s.goodShare, 0.5);
  assert.equal(s.lowShare, 0.5);
});

test("streaks and runs", () => {
  assert.equal(stats([5, null, 5, 5, 5]).currentStreak, 3);
  assert.equal(stats([5, null, 5, 5, null]).currentStreak, 2);
  assert.equal(stats([5, 5, 5, null, null]).currentStreak, 0);
  const s = stats([7, 8, null, 9, 7, 10, 3, 4, 6]);
  assert.deepEqual(s.longestStreak, { start: 4, end: 9, length: 6 });
  assert.deepEqual(s.longestGood, { start: 4, end: 6, length: 3 });
  assert.deepEqual(s.longestLow, { start: 7, end: 8, length: 2 });
});

test("swings only compare neighbouring days", () => {
  const s = stats([1, null, 10, 4, 6]);
  assert.deepEqual(s.biggestRise, { day: 5, change: 2 });
  assert.deepEqual(s.biggestDrop, { day: 4, change: -6 });
});

test("periods, trend and weeks", () => {
  const s = stats([4, 8, 10, 6]); // Friday to Monday
  assert.equal(s.weekend, 9);
  assert.equal(s.weekdays, 5);
  assert.deepEqual(s.byWeekday[5], { average: 4, count: 1 });
  assert.deepEqual(s.byMonth[1], { average: null, count: 0 });
  const gap = stats([6, 6, 9, ...many(null, 10), 3, 3, 3]).trend;
  assert.equal(gap.length, 2);
  assert.deepEqual(gap[0][0], { day: 3, value: 7 });
  const weeks = stats([...many(3, 7), ...many(9, 7)]);
  assert.deepEqual(weeks.bestWeek, { start: 8, end: 14, average: 9 });
  assert.deepEqual(weeks.worstWeek, { start: 1, end: 7, average: 3 });
  assert.equal(stats([...many(5, 30), ...many(7, 30)]).recentChange, 2);
  assert.equal(stats(many(5, 30)).recentChange, null);
});

test("tags need 3 days with and without", () => {
  const s = stats([9, 9, 9, 5, 5, 5], { tags: { 1: ["Friends"], 2: ["Friends"], 3: ["Friends", "Rare"] } });
  assert.deepEqual(s.tags, [{ tag: "Friends", average: 9, count: 3, difference: 4 }]);
});

test("backups round-trip and reject bad data", () => {
  const journal = j.demoJournal(100);
  assert.deepEqual(j.decode(j.encode(journal)), journal);
  const file = (day, rating) => JSON.stringify({ version: 1, tags: [], entries: { [day]: { rating, note: "", tags: [] } } });
  assert.ok(j.decode(file("2027-01-01", 4)));
  for (const bad of ["{oops", "null", "{}", file("2026-01-01", 4), file("2027-01-01", 42), file("2027-01-01", "4")]) {
    assert.throws(() => j.decode(bad), /backup/);
  }
});

test("CSV quoting", () => {
  const journal = { tags: [], entries: {
    "2027-01-02": { rating: 7, note: 'a "b", c', tags: ["Work", "Rest"] }, "2027-01-01": { rating: 5, note: "", tags: [] } } };
  assert.equal(j.csv(journal), 'date,rating,tags,note\r\n2027-01-01,5,"",""\r\n2027-01-02,7,"Work; Rest","a ""b"", c"\r\n');
});
