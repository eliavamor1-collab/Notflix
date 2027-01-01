// שרת מקומי וזמני לעורך הקטלוג (סרטים + סדרות).
// אפס תלויות חיצוניות. מריץ שרת על 127.0.0.1, מגיש את editor.html
// ושומר ישירות לקבצי content/movies.json ו-content/series.json עם גיבוי אוטומטי.
import http from 'node:http';
import fs from 'node:fs';
import fsp from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { spawn } from 'node:child_process';

const HERE = path.dirname(fileURLToPath(import.meta.url));
// The editor lives at <Notflix>/catalog-editor, so the catalog is ../content.
// The older layout (editor as a sibling folder of Notflix) is still supported.
function resolveDefaultContent() {
  const candidates = [
    path.resolve(HERE, '..', 'content'),
    path.resolve(HERE, '..', 'Notflix', 'content'),
  ];
  return candidates.find((p) => fs.existsSync(path.join(p, 'movies.json'))) || candidates[0];
}
const DEFAULT_CONTENT = resolveDefaultContent();
const CONTENT = path.resolve(process.env.CATALOG_DIR || DEFAULT_CONTENT);
const MOVIES_PATH = path.join(CONTENT, 'movies.json');
const SERIES_PATH = path.join(CONTENT, 'series.json');
const BACKUPS_DIR = path.resolve(process.env.BACKUPS_DIR || path.join(HERE, 'backups'));
const EDITOR_PATH = path.join(HERE, 'editor.html');
const MAX_BACKUPS = 30;
const BASE_PORT = Number(process.env.PORT || 4173);
const OPEN_BROWSER = process.env.NO_OPEN !== '1' && !process.argv.includes('--no-open');

const JSON_LIMIT = 80 * 1024 * 1024;

// ---------------------------------------------------------------------------
// Catalog files
// ---------------------------------------------------------------------------

function readJsonFile(file, label) {
  let raw;
  try {
    raw = fs.readFileSync(file, 'utf8');
  } catch (error) {
    throw new Error(`לא ניתן לקרוא את ${label}: ${error.message}`);
  }
  try {
    const data = JSON.parse(raw);
    if (!Array.isArray(data)) throw new Error('הקובץ אינו מערך');
    return data;
  } catch (error) {
    throw new Error(`${label} אינו JSON תקין: ${error.message}`);
  }
}

function readCatalog() {
  return {
    movies: readJsonFile(MOVIES_PATH, 'movies.json'),
    series: readJsonFile(SERIES_PATH, 'series.json'),
  };
}

function pretty(items) {
  return JSON.stringify(items, null, 2);
}

async function atomicWrite(file, text) {
  const tmp = `${file}.${process.pid}.${Date.now()}.tmp`;
  await fsp.writeFile(tmp, text, 'utf8');
  await fsp.rename(tmp, file);
}

function timestampName(date = new Date()) {
  const p = (n) => String(n).padStart(2, '0');
  return `${date.getFullYear()}-${p(date.getMonth() + 1)}-${p(date.getDate())}_${p(date.getHours())}-${p(date.getMinutes())}-${p(date.getSeconds())}`;
}

async function createBackup(note = '') {
  await fsp.mkdir(BACKUPS_DIR, { recursive: true });
  let name = timestampName();
  let suffix = 2;
  while (fs.existsSync(path.join(BACKUPS_DIR, name))) {
    name = `${timestampName()}-${suffix++}`;
  }
  const dir = path.join(BACKUPS_DIR, name);
  await fsp.mkdir(dir, { recursive: true });
  const movies = readJsonFile(MOVIES_PATH, 'movies.json');
  const series = readJsonFile(SERIES_PATH, 'series.json');
  await Promise.all([
    fsp.copyFile(MOVIES_PATH, path.join(dir, 'movies.json')),
    fsp.copyFile(SERIES_PATH, path.join(dir, 'series.json')),
  ]);
  const info = {
    name,
    createdAt: new Date().toISOString(),
    note,
    movies: movies.length,
    series: series.length,
  };
  await fsp.writeFile(path.join(dir, 'info.json'), JSON.stringify(info, null, 2), 'utf8');
  await pruneBackups();
  return info;
}

async function listBackups() {
  if (!fs.existsSync(BACKUPS_DIR)) return [];
  const entries = await fsp.readdir(BACKUPS_DIR, { withFileTypes: true });
  const result = [];
  for (const entry of entries) {
    if (!entry.isDirectory()) continue;
    const dir = path.join(BACKUPS_DIR, entry.name);
    let info = null;
    try {
      info = JSON.parse(await fsp.readFile(path.join(dir, 'info.json'), 'utf8'));
    } catch {
      // Older / partial backup: describe it from the files themselves.
    }
    if (!info) {
      let movies = 0;
      let series = 0;
      try {
        movies = JSON.parse(await fsp.readFile(path.join(dir, 'movies.json'), 'utf8')).length;
      } catch {}
      try {
        series = JSON.parse(await fsp.readFile(path.join(dir, 'series.json'), 'utf8')).length;
      } catch {}
      info = { name: entry.name, createdAt: null, note: '', movies, series };
    }
    result.push(info);
  }
  return result.sort((a, b) => b.name.localeCompare(a.name));
}

async function pruneBackups() {
  const all = await listBackups();
  for (const old of all.slice(MAX_BACKUPS)) {
    await fsp.rm(path.join(BACKUPS_DIR, old.name), { recursive: true, force: true });
  }
}

// ---------------------------------------------------------------------------
// Validation (server-side safety net beside the editor's own checks)
// ---------------------------------------------------------------------------

const DURATION_RE = /^(?:\d{1,2}):[0-5]\d:[0-5]\d$|^[0-5]?\d:[0-5]\d$/;
const YEAR_MIN = 1880;
const YEAR_MAX = 2100;

function validateCatalog(movies, series) {
  const errors = [];
  if (!Array.isArray(movies)) errors.push('movies.json חייב להיות מערך.');
  if (!Array.isArray(series)) errors.push('series.json חייב להיות מערך.');
  if (errors.length) return errors;

  const seen = new Map();
  const check = (collection, label) => {
    const list = collection === 'movies' ? movies : series;
    for (let i = 0; i < list.length; i++) {
      const item = list[i];
      const where = `${label} #${i + 1}`;
      if (!item || typeof item !== 'object' || Array.isArray(item)) {
        errors.push(`${where}: רשומה לא תקינה.`);
        continue;
      }
      const id = item.id;
      const idText = typeof id === 'string' ? id.trim() : String(id ?? '');
      const title = typeof item.title === 'string' ? item.title.trim() : '';
      const name = title ? `"${title}"` : where;
      if (!idText) errors.push(`${name}: מזהה (id) חסר.`);
      if (!title) errors.push(`${where}: כותרת חסרה.`);
      if (idText) {
        if (seen.has(idText)) {
          errors.push(`${name}: מזהה ${idText} כפול (גם ב-${seen.get(idText)}).`);
        } else {
          seen.set(idText, label);
        }
      }
      if (item.year !== undefined && item.year !== null && item.year !== '') {
        if (!Number.isInteger(item.year) || item.year < YEAR_MIN || item.year > YEAR_MAX) {
          errors.push(`${name}: שנה לא תקינה (${JSON.stringify(item.year)}) - צריכה להיות מספר בין ${YEAR_MIN} ל-${YEAR_MAX}.`);
        }
      }
      if (item.duration !== undefined && item.duration !== null && item.duration !== '') {
        if (typeof item.duration !== 'string' || !DURATION_RE.test(item.duration.trim())) {
          errors.push(`${name}: משך לא תקין (${JSON.stringify(item.duration)}) - הפורמט הוא H:MM:SS או MM:SS.`);
        }
        if (collection === 'series') {
          errors.push(`${name}: לפרק בסדרה לא אמור להיות משך - השאר את השדה ריק.`);
        }
      }
      if (item.driveLink !== undefined && item.driveLink !== null && typeof item.driveLink !== 'string') {
        errors.push(`${name}: קישור Drive חייב להיות טקסט.`);
      }
      if (item.featured !== undefined && typeof item.featured !== 'boolean') {
        errors.push(`${name}: featured חייב להיות true/false.`);
      }
      if (item.subtitleStatus !== undefined && item.subtitleStatus !== null && String(item.subtitleStatus).trim() !== '') {
        const sub = String(item.subtitleStatus).trim();
        if (!['external', 'embedded', 'none'].includes(sub)) {
          errors.push(`${name}: subtitleStatus לא חוקי (${JSON.stringify(sub)}) - מותר: external / embedded / none.`);
        }
        if (item.subtitleUrl !== undefined && item.subtitleUrl !== null && String(item.subtitleUrl).trim() !== '') {
          const url = String(item.subtitleUrl).trim();
          const ok = /^https?:\/\//i.test(url) || /^[A-Za-z0-9_-]{10,}$/.test(url);
          if (!ok) errors.push(`${name}: קישור קובץ הכתוביות לא תקין - הדבק קישור Drive או מזהה קובץ.`);
        }
      }
      if (item.versions !== undefined && item.versions !== null) {
        if (!Array.isArray(item.versions)) {
          errors.push(`${name}: versions חייב להיות מערך.`);
        } else {
          item.versions.forEach((v, vi) => {
            const whereV = `${name} · גרסה ${vi + 1}`;
            if (!v || typeof v !== 'object' || Array.isArray(v)) {
              errors.push(`${whereV}: רשומת גרסה לא תקינה.`);
              return;
            }
            if (!String(v.label || '').trim()) errors.push(`${whereV}: חסר שם/תווית לגרסה.`);
            const link = String(v.driveLink || '').trim();
            if (!link) errors.push(`${whereV}: חסר קישור Drive לגרסה.`);
            else if (!/^https?:\/\//i.test(link) && !/^[A-Za-z0-9_-]{10,}$/.test(link)) {
              errors.push(`${whereV}: קישור הגרסה לא תקין.`);
            }
            if (String(v.duration || '').trim() && !DURATION_RE.test(String(v.duration).trim())) {
              errors.push(`${whereV}: משך גרסה לא תקין (${JSON.stringify(v.duration)}).`);
            }
            if (v.subtitleStatus && !['external', 'embedded', 'none'].includes(String(v.subtitleStatus))) {
              errors.push(`${whereV}: subtitleStatus לא חוקי.`);
            }
          });
        }
      }
      if (item.description !== undefined && item.description !== null && typeof item.description !== 'string') {
        errors.push(`${name}: תיאור חייב להיות טקסט.`);
      }
      if (errors.length > 40) {
        errors.push('… ועוד שגיאות. תקן את השגיאות הראשונות ונסה שוב.');
        return;
      }
    }
  };
  check('movies', 'סרטים');
  if (errors.length <= 40) check('series', 'סדרות');
  return errors;
}

// ---------------------------------------------------------------------------
// Duration probing straight from Google Drive (HTTP Range)
// ---------------------------------------------------------------------------

function extractDriveId(link) {
  if (typeof link !== 'string') return null;
  const byPath = /\/d\/([A-Za-z0-9_-]{10,})/.exec(link);
  if (byPath) return byPath[1];
  const byQuery = /[?&]id=([A-Za-z0-9_-]{10,})/.exec(link);
  return byQuery ? byQuery[1] : null;
}

const UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36';

async function fetchRange(url, from, to) {
  const wanted = to - from + 1;
  const res = await fetch(url, {
    headers: { Range: `bytes=${from}-${to}`, 'User-Agent': UA },
    redirect: 'follow',
    signal: AbortSignal.timeout(30000),
  });
  const chunks = [];
  let length = 0;
  if (res.body) {
    const reader = res.body.getReader();
    while (length < wanted) {
      const { done, value } = await reader.read();
      if (done) break;
      const take = value.subarray(0, Math.min(value.length, wanted - length));
      chunks.push(take);
      length += take.length;
    }
    // Never download more than the requested slice, even if Range was ignored.
    try {
      await reader.cancel();
    } catch {}
  }
  const buf = Buffer.concat(chunks);
  const cr = res.headers.get('content-range');
  let total = null;
  if (cr) {
    const m = /\/(\d+)\s*$/.exec(cr);
    if (m) total = Number(m[1]);
  } else if (res.status === 200) {
    total = buf.length;
  }
  return {
    status: res.status,
    contentType: res.headers.get('content-type') || '',
    buf,
    total,
  };
}

const looksHtml = (buf) =>
  buf.length >= 2 && buf[0] === 0x3c && (buf[1] === 0x21 || buf[1] === 0x68); // "<!" or "<h"

function uuidFromHtml(htmlText) {
  return (
    /name="uuid"\s+value="([^"]+)"/.exec(htmlText)?.[1] ||
    /uuid=([0-9a-fA-F-]{8,})/.exec(htmlText)?.[1] ||
    null
  );
}

function saneSeconds(seconds) {
  if (!Number.isFinite(seconds)) return null;
  const rounded = Math.round(seconds);
  if (rounded < 10 || rounded > 8 * 3600) return null;
  return rounded;
}

function formatHms(seconds) {
  const h = Math.floor(seconds / 3600);
  const m = Math.floor((seconds % 3600) / 60);
  const s = seconds % 60;
  return `${h}:${String(m).padStart(2, '0')}:${String(s).padStart(2, '0')}`;
}

function* walkAtoms(buf, start, end, total) {
  let pos = start;
  let guard = 0;
  while (pos + 8 <= end && guard++ < 64) {
    let size = buf.readUInt32BE(pos);
    const name = buf.toString('latin1', pos + 4, pos + 8);
    let header = 8;
    if (size === 1) {
      if (pos + 16 > end) return;
      size = Number(buf.readBigUInt64BE(pos + 8));
      header = 16;
    } else if (size === 0) {
      size = (total ?? end) - pos;
    }
    if (!Number.isFinite(size) || size < header) return;
    yield { name, pos, header, size };
    pos += size;
  }
}

function parseMvhd(payload) {
  if (!payload || payload.length < 24) return null;
  const version = payload[0];
  let timescale;
  let duration;
  if (version === 0) {
    timescale = payload.readUInt32BE(12);
    duration = payload.readUInt32BE(16);
  } else if (version === 1) {
    if (payload.length < 36) return null;
    timescale = payload.readUInt32BE(20);
    const big = payload.readBigUInt64BE(24);
    if (big > BigInt(Number.MAX_SAFE_INTEGER)) return null;
    duration = Number(big);
  } else {
    return null;
  }
  if (!timescale || !duration) return null;
  return saneSeconds(duration / timescale);
}

function findMoovDuration(buf, start, total) {
  for (const atom of walkAtoms(buf, start, buf.length, total)) {
    if (atom.name !== 'moov') continue;
    const payloadStart = atom.pos + atom.header;
    const payloadEnd = Math.min(buf.length, atom.pos + atom.size);
    for (const child of walkAtoms(buf, payloadStart, payloadEnd, total)) {
      if (child.name !== 'mvhd') continue;
      const payload = buf.subarray(child.pos + child.header, Math.min(payloadEnd, child.pos + child.size));
      const seconds = parseMvhd(payload);
      if (seconds) return seconds;
    }
  }
  return null;
}

function probeMkv(buf) {
  let scale = 1000000;
  for (let i = 0; i + 6 < buf.length; i++) {
    if (buf[i] !== 0x2a || buf[i + 1] !== 0xd7 || buf[i + 2] !== 0xb1) continue;
    const mask = buf[i + 3];
    const widths = { 0x81: 1, 0x82: 2, 0x83: 3, 0x84: 4 };
    const width = widths[mask];
    if (!width || i + 4 + width > buf.length) break;
    let value = 0;
    for (let k = 0; k < width; k++) value = value * 256 + buf[i + 4 + k];
    if (value > 0) scale = value;
    break;
  }
  for (let i = 0; i + 11 < buf.length; i++) {
    if (buf[i] !== 0x44 || buf[i + 1] !== 0x89) continue;
    const size = buf[i + 2];
    if (size === 0x84) {
      const value = buf.readFloatBE(i + 3);
      const seconds = saneSeconds((value * scale) / 1e9);
      if (seconds) return seconds;
    } else if (size === 0x88) {
      const value = buf.readDoubleBE(i + 3);
      const seconds = saneSeconds((value * scale) / 1e9);
      if (seconds) return seconds;
    }
  }
  return null;
}

function probeAvi(buf) {
  const at = buf.indexOf('avih');
  if (at < 0 || at + 28 > buf.length) return null;
  const microsPerFrame = buf.readUInt32LE(at + 8);
  const totalFrames = buf.readUInt32LE(at + 24);
  if (!microsPerFrame || !totalFrames) return null;
  return saneSeconds((microsPerFrame * totalFrames) / 1e6);
}

async function probeMp4(getRange, headBuf, total) {
  // 1. moov at the start of the file ("faststart").
  const fromHead = findMoovDuration(headBuf, 0, total);
  if (fromHead) return fromHead;

  // 2. Usually moov sits right after mdat: walk top-level atoms to its end.
  let mdatEnd = null;
  for (const atom of walkAtoms(headBuf, 0, headBuf.length, total)) {
    if (atom.name === 'mdat') mdatEnd = atom.pos + atom.size;
    if (atom.name === 'moov') break;
  }
  if (mdatEnd != null && mdatEnd < total) {
    const moovBuf = await getRange(mdatEnd, Math.min(total - 1, mdatEnd + 262143));
    if (moovBuf) {
      const seconds = findMoovDuration(moovBuf, 0, total - mdatEnd);
      if (seconds) return seconds;
    }
  }

  // 3. Last resort: the tail of the file.
  const tailStart = Math.max(0, total - 262144);
  const tail = tailStart === 0 ? headBuf : await getRange(tailStart, total - 1);
  if (tail) {
    const seconds = findMoovDuration(tail, 0, total - tailStart);
    if (seconds) return seconds;
    // Very tolerant fallback for odd layouts: scan for a plausible mvhd.
    for (let i = 0; i + 40 < tail.length; i++) {
      if (tail[i] !== 0x6d || tail[i + 1] !== 0x76 || tail[i + 2] !== 0x68 || tail[i + 3] !== 0x64) continue;
      const seconds2 = parseMvhd(tail.subarray(i + 4, Math.min(tail.length, i + 4 + 40)));
      if (seconds2) return seconds2;
    }
  }
  return null;
}

async function probeDuration(link) {
  const id = extractDriveId(link);
  if (!id) throw new Error('לא זוהה מזהה קובץ בקישור Drive.');
  let url = `https://drive.usercontent.google.com/download?id=${id}&export=download&confirm=t`;

  let head = await fetchRange(url, 0, 65535);
  if (head.status === 404) throw new Error('הקובץ לא נמצא ב-Drive (404) - הקישור כנראה שבור.');
  if (head.status !== 206 && head.status !== 200) throw new Error(`Drive החזיר סטטוס ${head.status}.`);
  if (looksHtml(head.buf)) {
    const htmlText = head.buf.toString('utf8');
    if (/permission to download|Can(?:&#39;|')t download file/i.test(htmlText)) {
      throw new Error('הבעלים של הקובץ ב-Drive חסם הורדה (הקובץ ניתן רק לצפייה), ולכן אי אפשר לקרוא ממנו את המשך.');
    }
    const uuid = uuidFromHtml(htmlText);
    if (!uuid) throw new Error('Drive החזיר דף אישור הורדה במקום את הווידאו.');
    url += `&uuid=${encodeURIComponent(uuid)}`;
    head = await fetchRange(url, 0, 65535);
    if (head.status !== 206 && head.status !== 200) {
      throw new Error(`Drive החזיר סטטוס ${head.status} אחרי אישור ההורדה.`);
    }
    if (looksHtml(head.buf)) throw new Error('Drive עדיין מחזיר דף אישור במקום את הווידאו.');
  }
  const total = head.total ?? head.buf.length;
  if (!total || total <= 0) throw new Error('לא התקבל גודל קובץ מ-Drive.');
  const buf = head.buf;
  const getRange = async (from, to) => {
    const r = await fetchRange(url, from, to);
    if (r.status !== 206 && r.status !== 200) return null;
    if (looksHtml(r.buf)) return null;
    return r.buf;
  };

  let seconds = null;
  if (buf.length >= 4 && buf[0] === 0x1a && buf[1] === 0x45 && buf[2] === 0xdf && buf[3] === 0xa3) {
    // Matroska / WebM - the Info element with Duration is near the start.
    const more = await getRange(0, Math.min(total - 1, 524287));
    seconds = probeMkv(more || buf);
  } else if (buf.length >= 12 && buf.toString('latin1', 0, 4) === 'RIFF' && buf.toString('latin1', 8, 12) === 'AVI ') {
    const more = await getRange(0, Math.min(total - 1, 65535));
    seconds = probeAvi(more || buf);
  } else {
    seconds = await probeMp4(getRange, buf, total);
  }
  if (!seconds) throw new Error('לא נמצא משך צפייה בכותרת הקובץ (ייתכן שזה לא וידאו MP4/MKV/AVI תקין).');
  return { seconds, duration: formatHms(seconds), fileId: id, totalBytes: total };
}

// ---------------------------------------------------------------------------
// HTTP helpers
// ---------------------------------------------------------------------------

function sendJson(res, status, body) {
  const text = JSON.stringify(body);
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Cache-Control': 'no-store',
  });
  res.end(text);
}

async function readBody(req) {
  const chunks = [];
  let length = 0;
  for await (const chunk of req) {
    length += chunk.length;
    if (length > JSON_LIMIT) throw new Error('הבקשה גדולה מדי.');
    chunks.push(chunk);
  }
  if (!length) return {};
  try {
    return JSON.parse(Buffer.concat(chunks).toString('utf8'));
  } catch {
    throw new Error('גוף הבקשה אינו JSON תקין.');
  }
}

const ALLOWED_HOSTS = new Set(['localhost', '127.0.0.1', '[::1]']);

function hostAllowed(req) {
  const host = (req.headers.host || '').replace(/:\d+$/, '');
  return ALLOWED_HOSTS.has(host);
}

async function handleRequest(req, res) {
  try {
    if (!hostAllowed(req)) {
      sendJson(res, 403, { ok: false, error: 'Host not allowed' });
      return;
    }
    const url = new URL(req.url, 'http://127.0.0.1');
    const pathname = url.pathname;

    if (req.method === 'GET' && (pathname === '/' || pathname === '/editor.html')) {
      const html = await fsp.readFile(EDITOR_PATH);
      res.writeHead(200, {
        'Content-Type': 'text/html; charset=utf-8',
        'Cache-Control': 'no-store',
      });
      res.end(html);
      return;
    }

    if (req.method === 'GET' && pathname === '/api/data') {
      const { movies, series } = readCatalog();
      sendJson(res, 200, {
        ok: true,
        movies,
        series,
        meta: {
          contentDir: CONTENT,
          moviesFile: MOVIES_PATH,
          seriesFile: SERIES_PATH,
          backupsDir: BACKUPS_DIR,
          backups: (await listBackups()).length,
        },
      });
      return;
    }

    if (req.method === 'GET' && pathname === '/api/backups') {
      sendJson(res, 200, { ok: true, backups: await listBackups(), backupsDir: BACKUPS_DIR });
      return;
    }

    if (req.method === 'POST' && pathname === '/api/save') {
      const body = await readBody(req);
      const errors = validateCatalog(body.movies, body.series);
      if (errors.length) {
        sendJson(res, 400, { ok: false, error: 'הנתונים לא עברו בדיקה - לא נשמר דבר.', details: errors });
        return;
      }
      const backup = await createBackup('שמירה מהעורך');
      await atomicWrite(MOVIES_PATH, pretty(body.movies));
      await atomicWrite(SERIES_PATH, pretty(body.series));
      sendJson(res, 200, {
        ok: true,
        savedAt: new Date().toISOString(),
        backup,
        movies: body.movies.length,
        series: body.series.length,
      });
      return;
    }

    if (req.method === 'POST' && pathname === '/api/restore') {
      const body = await readBody(req);
      const name = String(body.name || '');
      if (!/^[0-9A-Za-z_-]+$/.test(name)) {
        sendJson(res, 400, { ok: false, error: 'שם גיבוי לא תקין.' });
        return;
      }
      const dir = path.join(BACKUPS_DIR, name);
      if (!fs.existsSync(dir)) {
        sendJson(res, 404, { ok: false, error: 'הגיבוי לא נמצא.' });
        return;
      }
      const backupMovies = path.join(dir, 'movies.json');
      const backupSeries = path.join(dir, 'series.json');
      if (!fs.existsSync(backupMovies) || !fs.existsSync(backupSeries)) {
        sendJson(res, 400, { ok: false, error: 'הגיבוי חסר קבצים.' });
        return;
      }
      const current = createBackup(`לפני שחזור לגיבוי ${name}`);
      await fsp.copyFile(backupMovies, MOVIES_PATH);
      await fsp.copyFile(backupSeries, SERIES_PATH);
      const { movies, series } = readCatalog();
      sendJson(res, 200, { ok: true, movies, series, restoredFrom: name, safetyBackup: current.name });
      return;
    }

    if (req.method === 'POST' && pathname === '/api/probe-duration') {
      const body = await readBody(req);
      try {
        const result = await probeDuration(body.driveLink);
        sendJson(res, 200, { ok: true, ...result });
      } catch (error) {
        sendJson(res, 200, { ok: false, error: error.message || String(error) });
      }
      return;
    }

    sendJson(res, 404, { ok: false, error: 'Not found' });
  } catch (error) {
    sendJson(res, 500, { ok: false, error: error.message || String(error) });
  }
}

function openBrowser(url) {
  try {
    if (process.platform === 'win32') {
      spawn('cmd', ['/c', 'start', '', url], { detached: true, stdio: 'ignore', windowsHide: true }).unref();
    } else if (process.platform === 'darwin') {
      spawn('open', [url], { detached: true, stdio: 'ignore' }).unref();
    } else {
      spawn('xdg-open', [url], { detached: true, stdio: 'ignore' }).unref();
    }
  } catch {
    // Opening the browser is a convenience; the URL is printed anyway.
  }
}

function startServer(port, attempt = 0) {
  const server = http.createServer(handleRequest);
  server.on('error', (error) => {
    if (error.code === 'EADDRINUSE' && attempt < 20) {
      startServer(port + 1, attempt + 1);
      return;
    }
    console.error('שגיאה בהפעלת השרת:', error.message);
    process.exit(1);
  });
  server.listen(port, '127.0.0.1', () => {
    const url = `http://127.0.0.1:${port}/`;
    console.log('');
    console.log('  עורך הקטלוג פועל עכשיו:');
    console.log(`  ${url}`);
    console.log('');
    console.log(`  קבצי הקטלוג: ${CONTENT}`);
    console.log(`  גיבויים:      ${BACKUPS_DIR}`);
    console.log('');
    console.log('  לסגירה: סגור את החלון הזה או לחץ Ctrl+C');
    console.log('');
    if (OPEN_BROWSER) openBrowser(url);
  });
}

// Fail early with a clear Hebrew message if the catalog files are missing.
try {
  readCatalog();
} catch (error) {
  console.error('');
  console.error('  לא ניתן להפעיל את העורך:');
  console.error(`  ${error.message}`);
  console.error(`  תיקיית הקטלוג שנסרקה: ${CONTENT}`);
  console.error('  אפשר להגדיר תיקייה אחרת במשתנה הסביבה CATALOG_DIR.');
  console.error('');
  process.exit(1);
}

startServer(BASE_PORT);
