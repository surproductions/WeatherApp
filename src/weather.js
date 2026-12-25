// Forecast data: fetching, sample fallback, and turning numbers into words and scene states.

export const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v));
export const lerp = (a, b, t) => a + (b - a) * t;
const RAD = Math.PI / 180;

export const DEFAULT_PLACES = [
  { id: 'tokyo', name: 'Tokyo', region: 'Japan', lat: 35.68, lon: 139.69, scene: 'city' },
  { id: 'zermatt', name: 'Zermatt', region: 'Switzerland', lat: 46.02, lon: 7.75, scene: 'alpine' },
  { id: 'peggys-cove', name: 'Peggy’s Cove', region: 'Nova Scotia', lat: 44.49, lon: -63.92, scene: 'coast' },
  { id: 'marfa', name: 'Marfa', region: 'Texas', lat: 30.31, lon: -104.02, scene: 'desert' },
];

// ---------- fetching ----------

async function getJSON(url, again = true) {
  try {
    const res = await fetch(url, { signal: AbortSignal.timeout(10000) });
    if (!res.ok) throw Object.assign(new Error(`The service answered ${res.status}`), { status: res.status });
    return await res.json();
  } catch (err) {
    // phones often drop the first request after a pause, so a quick failure gets a second try
    const hiccup = err.status ? err.status >= 500 : err instanceof TypeError && globalThis.navigator?.onLine !== false;
    if (!again || !hiccup) throw err;
    await new Promise((done) => setTimeout(done, 700));
    return getJSON(url, false);
  }
}

export async function fetchForecast({ lat, lon }) {
  const q = new URLSearchParams({
    latitude: lat, longitude: lon, timezone: 'auto', forecast_days: 7,
    hourly: 'temperature_2m,apparent_temperature,precipitation_probability,precipitation,snowfall,snow_depth,weather_code,cloud_cover,wind_speed_10m',
    daily: 'weather_code,temperature_2m_max,temperature_2m_min,precipitation_sum,snowfall_sum',
  });
  return parseForecast(await getJSON(`https://api.open-meteo.com/v1/forecast?${q}`));
}

export function parseForecast(j) {
  const h = j.hourly, d = j.daily;
  if (!h.time.length || !d.time.length) throw new Error('The service sent an empty forecast');
  return {
    sample: false,
    loaded: Date.now(),
    offset: j.utc_offset_seconds / 3600,
    hours: h.time.map((time, i) => ({
      time,
      temp: h.temperature_2m[i] ?? 0,
      feels: h.apparent_temperature[i] ?? h.temperature_2m[i] ?? 0,
      prob: h.precipitation_probability?.[i] ?? 0,
      precip: h.precipitation[i] ?? 0,
      snow: h.snowfall[i] ?? 0,
      depth: (h.snow_depth?.[i] ?? 0) * 100,
      code: h.weather_code[i] ?? 0,
      cloud: (h.cloud_cover[i] ?? 0) / 100,
      wind: h.wind_speed_10m[i] ?? 0,
    })),
    days: d.time.map((date, i) => ({
      date,
      code: d.weather_code[i] ?? 0,
      max: d.temperature_2m_max[i] ?? 0,
      min: d.temperature_2m_min[i] ?? 0,
      precip: d.precipitation_sum[i] ?? 0,
      snow: d.snowfall_sum[i] ?? 0,
    })),
  };
}

/** The part of a forecast that isn't over, so that its first day is always today. Null once nothing is left. */
export function fromToday(wx, now = Date.now()) {
  const today = new Date(now + wx.offset * 3600e3).toISOString().slice(0, 10), over = wx.days.findIndex((d) => d.date >= today);
  if (over < 0 || over * 24 >= wx.hours.length) return null;
  return over ? { ...wx, days: wx.days.slice(over), hours: wx.hours.slice(over * 24) } : wx;
}

/** How long ago a forecast was downloaded, in words. Null while it is less than an hour. */
export function ageOf(wx, now = Date.now()) {
  const hours = Math.floor((now - wx.loaded) / 3600e3);
  return hours < 1 ? null : hours === 1 ? 'an hour ago' : hours < 48 ? `${hours} hours ago` : `${Math.floor(hours / 24)} days ago`;
}

/**
 * What to look up, in order, until something is found. The directory is picky: it knows "Peggys Cove", "Paris, Texas"
 * and "Washington", but not "Peggy's Cove", "Paris Texas" or "Washington DC".
 */
export function spellings(text) {
  const plain = text.replace(/['’‘`]/g, ''), words = plain.split(' ').filter(Boolean), last = words.pop();
  const all = plain === text ? [text] : [text, plain];
  if (!words.length) return all;
  // "San Francisco CA" comes first with its comma, since without one it finds villages in Mexico
  if (!plain.includes(',')) all.splice(last.length === 2 ? 0 : all.length, 0, `${words.join(' ')}, ${last}`);
  return [...all, words.join(' ').replace(/[,.]+$/, '')];
}

export async function searchPlaces(text) {
  const language = (globalThis.navigator?.language ?? 'en').split('-')[0]; // names are matched, and returned, in this language
  for (const name of spellings(text)) {
    const q = new URLSearchParams({ name, count: 6, language });
    const { results = [] } = await getJSON(`https://geocoding-api.open-meteo.com/v1/search?${q}`);
    if (results.length) return results.map((r) => ({
      id: String(r.id),
      name: r.name,
      region: [r.admin1, r.country].filter((x) => x && x !== r.name).join(', '),
      lat: r.latitude,
      lon: r.longitude,
      scene: guessScene(r),
    }));
  }
  return [];
}

const DRY = new Set(['SA', 'AE', 'QA', 'KW', 'OM', 'YE', 'EG', 'LY', 'DZ', 'NE', 'TD', 'ML', 'MR', 'SD', 'NA', 'BW', 'JO', 'IQ', 'TM']);
const DRY_STATES = new Set(['Arizona', 'Nevada', 'New Mexico', 'Utah', 'Northern Territory']);

/** Picks the diorama that suits a geocoding result best. People can change it afterwards. */
export function guessScene({ population = 0, elevation = 0, country_code, admin1 }) {
  if (population >= 400000) return 'city';
  if (DRY.has(country_code) || DRY_STATES.has(admin1)) return 'desert';
  // a few deep basins are hot and dry; otherwise low places, including those listed at 0 or -9999, are by the sea
  if (elevation < -40 && elevation > -1000) return 'desert';
  if (elevation <= 25) return 'coast';
  return elevation >= 400 || population < 10000 ? 'alpine' : 'city';
}

// ---------- sample forecasts (used only when the service can't be reached) ----------

const SAMPLES = {
  city: { base: 17, swing: 4, codes: [61, 2, 0, 61, 3, 1, 0], wet: [9, 0, 0, 14, 0, 0, 0], wind: 11, from: 19 },
  alpine: { base: -1, swing: 4, codes: [0, 73, 75, 2, 0, 71, 1], wet: [0, 6, 14, 0, 0, 4, 0], wind: 9, from: 8, snow: true, drift: [2, 0, -3, -5, -6, -2, 3] },
  coast: { base: 8, swing: 3, codes: [2, 61, 3, 45, 0, 95, 2], wet: [0, 11, 0, 0, 0, 18, 0], wind: 48, from: 13 },
  desert: { base: 22, swing: 9, codes: [0, 0, 1, 0, 0, 2, 0], wet: [0, 0, 0, 0, 0, 0, 0], wind: 16, from: 0 },
};

export function sampleForecast({ scene, lon }, now = Date.now()) {
  const s = SAMPLES[scene] ?? SAMPLES.city;
  const offset = Math.round(lon / 15);
  const today = new Date(now + offset * 3600e3).toISOString().slice(0, 10);
  const hours = [], days = [];
  let depth = 0;
  for (let d = 0; d < 7; d++) {
    const date = new Date(Date.parse(`${today}T00:00Z`) + d * 864e5).toISOString().slice(0, 10);
    const drift = s.drift?.[d] ?? Math.sin(d * 1.7) * 1.8;
    for (let h = 0; h < 24; h++) {
      // Wet days: precipitation runs from `from` for 8 hours, easing in and out.
      const p = s.wet[d] ? Math.max(0, Math.sin(((h - s.from + 0.5) / 8) * Math.PI)) * (h >= s.from && h < s.from + 8) : 0;
      const amount = (p * s.wet[d]) / 5;
      const wetDay = s.codes[d] >= 50;
      const code = amount > 0.05 ? s.codes[d] : wetDay ? 2 : s.codes[d];
      const snow = s.snow ? amount : 0;
      depth = Math.max(0, depth + snow - (s.snow ? 0.04 : 1));
      const temp = s.base + drift + s.swing * Math.cos(((h - 15) / 12) * Math.PI);
      const cloud = amount > 0.05 ? 0.95 : { 0: 0.05, 1: 0.2, 2: 0.45, 3: 0.95, 45: 0.8 }[code] ?? 0.5;
      hours.push({
        time: `${date}T${String(h).padStart(2, '0')}:00`, temp, feels: temp - s.wind / 15, prob: amount > 0.05 ? 85 : wetDay ? 25 : 5,
        precip: amount, snow, depth, code, cloud, wind: s.wind * (0.8 + 0.3 * Math.sin(h / 3 + d)),
      });
    }
    const slice = hours.slice(-24), sum = (k) => slice.reduce((a, x) => a + x[k], 0);
    days.push({ date, code: s.codes[d], max: Math.max(...slice.map((x) => x.temp)), min: Math.min(...slice.map((x) => x.temp)), precip: sum('precip'), snow: sum('snow') });
  }
  return { sample: true, offset, hours, days };
}

// ---------- words ----------

export const isSnow = (c) => (c >= 71 && c <= 77) || c === 85 || c === 86;
export const isStorm = (c) => c >= 95;
export const isRain = (c) => (c >= 51 && c <= 67) || (c >= 80 && c <= 82) || isStorm(c);
export const isFog = (c) => c === 45 || c === 48;

export function describe(code, night = false) {
  if (code === 0) return night ? 'Clear' : 'Sunny';
  if (code === 1) return night ? 'Mostly clear' : 'Mostly sunny';
  if (code === 2) return 'Some clouds';
  if (code === 3) return 'Overcast';
  if (isFog(code)) return 'Foggy';
  if (code <= 57) return 'Drizzle';
  if (isStorm(code)) return 'Thunderstorms';
  if (isSnow(code)) return code === 75 || code === 86 ? 'Heavy snow' : 'Snow';
  return code === 65 || code === 82 ? 'Heavy rain' : 'Rain';
}

export function hourLabel(h) {
  const x = ((Math.floor(h) % 24) + 24) % 24;
  if (x % 12 === 0) return x ? 'noon' : 'midnight';
  return `${x % 12} ${x < 12 ? 'AM' : 'PM'}`;
}

export function clockLabel(h) {
  let m = Math.round(h * 60) % 1440;
  const hh = Math.floor(m / 60);
  return `${hh % 12 || 12}:${String(m % 60).padStart(2, '0')} ${hh < 12 ? 'AM' : 'PM'}`;
}

const kindOf = (x) => (isSnow(x.code) ? 'Snow' : isStorm(x.code) ? 'Storms' : isRain(x.code) ? 'Rain' : null);

/** What is falling, or else how likely that is. Showing both could read "Snow" and "2% chance of snow" at once. */
export const wetness = (c) => (kindOf(c) ? describe(c.code) : `${Math.round(c.prob)}% chance of ${c.temp < 1 ? 'snow' : 'rain'}`);

/** What the next 18 hours hold: a short fact, plus a bit of advice. */
export function outlook(hours, i) {
  const ahead = hours.slice(i, i + 18);
  if (!ahead.length) return { fact: '', tip: '' };
  const start = ahead.findIndex(kindOf);
  const windy = Math.max(...ahead.map((x) => x.wind));
  const tips = { Snow: 'Wear proper boots.', Storms: 'Best stay in.', Rain: 'Take the umbrella.' };
  if (start >= 0) {
    const kind = kindOf(ahead[start]);
    if (start > 0) return { fact: `${kind} from ${hourLabel(+ahead[start].time.slice(11, 13))}`, tip: tips[kind] };
    const end = ahead.findIndex((x) => !kindOf(x));
    return { fact: end < 0 ? `${kind} all day` : `${kind} until ${hourLabel(+ahead[end].time.slice(11, 13))}`, tip: tips[kind] };
  }
  if (windy >= 60) return { fact: 'Gale coming', tip: 'Hold on to your hat.' };
  // the service works out the chance of rain separately, and it can be high while no hour is wet
  const maybe = ahead.findIndex((x) => x.prob >= 50);
  if (maybe >= 0) {
    const kind = ahead[maybe].temp < 1 ? 'Snow' : 'Rain';
    return { fact: `${kind} possible${maybe ? ` from ${hourLabel(+ahead[maybe].time.slice(11, 13))}` : ''}`, tip: tips[kind] };
  }
  if (windy >= 40) return { fact: 'Strong wind', tip: 'Zip up your jacket.' };
  if (ahead.some((x) => isFog(x.code))) return { fact: 'Fog about', tip: 'Take it slow.' };
  const cloud = ahead.reduce((a, x) => a + x.cloud, 0) / ahead.length;
  const t = Math.max(...ahead.map((x) => x.temp));
  const fact = cloud < 0.25 ? 'Clear skies ahead' : cloud < 0.65 ? 'Clouds come and go' : 'Grey but dry';
  const tip = t >= 28 ? 'Drink plenty of water.' : t <= 6 ? 'Wrap up warm.' : 'No umbrella needed.';
  return { fact, tip };
}

// ---------- sun and scene state ----------

/** Sun altitude in degrees and hour angle in degrees, from place, date and local clock hour. */
export function sun({ lat, lon }, offset, date, hour) {
  const start = Date.parse(`${date.slice(0, 4)}-01-01T00:00Z`);
  const doy = (Date.parse(`${date}T00:00Z`) - start) / 864e5 + 1;
  const dec = -23.44 * Math.cos(((360 / 365) * (doy + 10)) * RAD);
  let angle = (hour - offset + lon / 15 - 12) * 15;
  angle = ((((angle + 180) % 360) + 360) % 360) - 180;
  const s = Math.sin(lat * RAD) * Math.sin(dec * RAD) + Math.cos(lat * RAD) * Math.cos(dec * RAD) * Math.cos(angle * RAD);
  return { alt: Math.asin(clamp(s, -1, 1)) / RAD, angle };
}

export function localNow(wx, now = Date.now()) {
  const t = new Date(now + wx.offset * 3600e3).toISOString();
  const day = wx.days.findIndex((d) => d.date === t.slice(0, 10));
  return { day: Math.max(0, day), hour: +t.slice(11, 13) + +t.slice(14, 16) / 60 };
}

/** Interpolated conditions at a fractional hour of a day. */
export function conditions(wx, day, hour) {
  const f = clamp(day * 24 + hour, 0, wx.hours.length - 1);
  const a = wx.hours[Math.floor(f)], b = wx.hours[Math.ceil(f)], t = f % 1;
  const out = { code: a.code, index: Math.floor(f) };
  for (const k of ['temp', 'feels', 'prob', 'precip', 'snow', 'depth', 'cloud', 'wind']) out[k] = lerp(a[k], b[k], t);
  return out;
}

export function sceneAt(place, wx, day, hour) {
  const c = conditions(wx, day, hour);
  // the code decides, as it does for the words; the amounts are already on their way to the next hour's
  const snowing = isSnow(c.code), raining = isRain(c.code);
  return {
    ...sun(place, wx.offset, wx.days[day].date, hour),
    // nothing falls out of a blue sky, even where the forecast says so
    cloud: snowing || raining ? Math.max(c.cloud, 0.6) : c.cloud,
    rain: raining ? clamp(0.25 + Math.sqrt(c.precip / 5)) : 0,
    snow: snowing ? clamp(0.3 + c.snow / 2) : 0,
    cover: clamp(c.depth / 6),
    wind: clamp(c.wind / 60),
    fog: isFog(c.code) ? 1 : 0,
    storm: isStorm(c.code) ? 1 : 0,
  };
}

/** Whether a day's total is given as snow, in line with how the day is described. A dry day counts as no snow in a snowy week or in frost. */
export const fellAsSnow = (wx, d) => isSnow(d.code) || (!isRain(d.code) && (d.snow >= 0.1 || (d.precip < 0.1 && (d.max < 1 || wx.days.some((x) => x.snow >= 0.5)))));

// only the letters count, since the place directory writes "Peggys Cove"
const plainName = (p) => p.name.normalize('NFD').replace(/[^\p{L}]/gu, '').toLowerCase();
export const samePlace = (a, b) => a.id === b.id || (a.id !== 'here' && b.id !== 'here' && plainName(a) === plainName(b) && Math.abs(a.lat - b.lat) < 0.2 && Math.abs(a.lon - b.lon) < 0.2);

/** One picture for a whole day: early afternoon light with the day's main weather. */
export function sceneForDay(place, wx, day) {
  const d = wx.days[day], s = sceneAt(place, wx, day, 13);
  const wet = isRain(d.code), snowy = isSnow(d.code);
  return {
    ...s,
    cloud: wet || snowy || d.code === 3 ? 0.9 : [0.05, 0.2, 0.45][d.code] ?? s.cloud,
    rain: wet ? clamp(0.3 + Math.sqrt(d.precip / 20)) : 0,
    snow: snowy ? clamp(0.35 + d.snow / 15) : 0,
    cover: clamp(Math.max(conditions(wx, day, 18).depth / 6, snowy ? d.snow / 5 : 0)),
    fog: isFog(d.code) ? 1 : 0,
    storm: isStorm(d.code) ? 1 : 0,
  };
}

// ---------- sky ----------

const SKY = [
  [-14, [20, 25, 62], [66, 47, 112]],
  [-5, [62, 66, 132], [214, 130, 138]],
  [2, [118, 148, 212], [250, 200, 158]],
  [12, [138, 186, 238], [243, 228, 204]],
  [35, [116, 184, 242], [230, 241, 246]],
];
const mix = (a, b, t) => a.map((v, i) => lerp(v, b[i], t));
export const css = (c) => `rgb(${c.map(Math.round).join(' ')})`;
const lum = (c) => {
  const [r, g, b] = c.map((v) => ((v /= 255) <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4));
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
};
/** Dark or white text, whichever reads better on the colour. */
export const inkOn = (c) => (1.05 / (lum(c) + 0.05) > (lum(c) + 0.05) / 0.061 ? '#ffffff' : '#141a33');

export function skyFor(s) {
  let i = SKY.findIndex(([a]) => a > s.alt);
  if (i < 0) i = SKY.length;
  const lo = SKY[Math.max(0, i - 1)], hi = SKY[Math.min(SKY.length - 1, i)];
  const t = hi[0] === lo[0] ? 0 : (s.alt - lo[0]) / (hi[0] - lo[0]);
  const day = clamp((s.alt + 8) / 18);
  const grey = clamp(s.cloud * 0.35 + Math.max(s.rain, s.fog, s.snow * 0.5) * 0.45);
  const top = mix(mix(lo[1], hi[1], t), mix([28, 32, 58], [138, 158, 186], day), grey);
  const bottom = mix(mix(lo[2], hi[2], t), mix([54, 56, 92], [212, 217, 222], day), grey);
  return { top, bottom };
}
