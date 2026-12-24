import test from 'node:test';
import assert from 'node:assert/strict';
import * as w from '../src/weather.js';

const hrs = (codes, extra = {}) =>
  codes.map((code, i) => ({ time: `2026-06-01T${String(i % 24).padStart(2, '0')}:00`, code, temp: 15, wind: 5, cloud: 0.1, ...extra }));

test('outlook names when rain starts and stops', () => {
  const dry = Array(5).fill(0), wet = Array(4).fill(61);
  assert.equal(w.outlook(hrs([...dry, ...wet]), 0).fact, 'Rain from 5 AM');
  assert.equal(w.outlook(hrs([...wet, ...dry]), 0).fact, 'Rain until 4 AM');
  assert.equal(w.outlook(hrs(dry), 0).tip, 'No umbrella needed.');
  assert.equal(w.outlook(hrs(dry, { wind: 70 }), 0).fact, 'Gale coming');
});

test('clock labels wrap correctly', () => {
  assert.equal(w.clockLabel(0), '12:00 AM');
  assert.equal(w.clockLabel(15.5), '3:30 PM');
  assert.equal(w.clockLabel(23.999), '12:00 AM');
  assert.equal(w.hourLabel(12), 'noon');
  assert.equal(w.hourLabel(24), 'midnight');
});

test('sun is high at noon, below the horizon at midnight, and up all day in polar summer', () => {
  const tokyo = w.DEFAULT_PLACES[0];
  assert.ok(Math.abs(w.sun(tokyo, 9, '2026-06-21', 11.7).alt - 77.7) < 1);
  assert.ok(w.sun(tokyo, 9, '2026-06-21', 0).alt < -25);
  assert.ok(w.sun({ lat: 78, lon: 15 }, 1, '2026-06-21', 0).alt > 0);
});

test('sample forecasts cover 7 full days for every scene', () => {
  for (const p of w.DEFAULT_PLACES) {
    const wx = w.sampleForecast(p, Date.parse('2026-12-24T12:00Z'));
    assert.equal(wx.hours.length, 168);
    assert.equal(wx.days.length, 7);
    for (let d = 0; d < 7; d++) for (const s of [w.sceneAt(p, wx, d, 23.9), w.sceneForDay(p, wx, d)])
      for (const v of Object.values(s)) assert.ok(Number.isFinite(v));
  }
});

test('live responses are parsed, with gaps filled', () => {
  const j = { utc_offset_seconds: 3600,
    hourly: { time: ['2026-01-01T00:00'], temperature_2m: [3], apparent_temperature: [null], precipitation_probability: [null], precipitation: [0], snowfall: [0], snow_depth: [0.12], weather_code: [3], cloud_cover: [80], wind_speed_10m: [9] },
    daily: { time: ['2026-01-01'], weather_code: [3], temperature_2m_max: [5], temperature_2m_min: [1], precipitation_sum: [0], snowfall_sum: [0] } };
  const wx = w.parseForecast(j);
  assert.equal(wx.offset, 1);
  assert.equal(wx.hours[0].feels, 3);
  assert.equal(wx.hours[0].depth, 12);
  assert.equal(wx.hours[0].cloud, 0.8);
});

test('scene guesses', () => {
  assert.equal(w.guessScene({ population: 9e6, elevation: 40 }), 'city');
  assert.equal(w.guessScene({ population: 5000, elevation: 1600 }), 'alpine');
  assert.equal(w.guessScene({ population: 5000, elevation: 4 }), 'coast');
  assert.equal(w.guessScene({ population: 5000, elevation: 700, admin1: 'Arizona' }), 'desert');
});

test('a wet day in a snowy week counts as rain', () => {
  const days = [{ snow: 6, precip: 5 }, { snow: 0, precip: 4 }, { snow: 0, precip: 0 }], wx = { days };
  assert.deepEqual(days.map((d) => w.fellAsSnow(wx, d)), [true, false, true]);
  assert.equal(w.fellAsSnow({ days: [days[2]] }, days[2]), false);
});

test('a search result for a place already on the list is recognised', () => {
  const tokyo = w.DEFAULT_PLACES[0];
  assert.ok(w.samePlace(tokyo, { id: '1850147', name: 'Tokyo', lat: 35.6895, lon: 139.69171 }));
  assert.ok(!w.samePlace({ id: '1', name: 'Paris', lat: 48.85, lon: 2.35 }, { id: '2', name: 'Paris', lat: 33.66, lon: -95.56 }));
});
