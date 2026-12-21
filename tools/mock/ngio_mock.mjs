// A pretend Newgrounds.io gateway (v3) for tests, built from Newgrounds' public documentation
// (https://www.newgrounds.io/help/). Node 18+, no packages.   node ngio_mock.mjs [--port 18950] [--site <folder>] [--log <file>]
//
//   POST /gateway_v3.php        the gateway: form field "request" (or a raw JSON body), up to 10 calls, "secure" calls
//                               opened with Node's own AES-128-CBC (OpenSSL) or RC4, Base64 or hex, like the real one
//   GET  /gateway_v3.php?request=...   Loader pages (redirects)
//   GET  /passport/<session>    the pretend Passport: signs the test player in (or cancels, see "passport" below)
//   GET  /saves/<user>/<slot>   save slot files;  GET /icons/<id>.png|.webp  medal icons
//   POST /mock/control          {"cmd": "reset" | "set" | "fault" | "clear_faults" | "expire" | "stats", ...}   (tests steer it)
//   POST /mock/log              text lines from the game under test (printed and kept in --log)
//   GET  /site/...              a built HTML5 game (--site), so a test page needs no other server
//
// It also checks the client: [mock-rule] lines mean the client broke one of Newgrounds' rules (Passport polled faster
// than every 5 seconds, more than 10 calls in a request, a view counted twice within seconds, request spam, a plain call that
// must be secure). Nothing here is Newgrounds' code. The key below is made up and opens nothing real.
import http from "node:http";
import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import zlib from "node:zlib";

export const MOCK_APP_ID = "com.kaguva.gmnewgrounds:mock";
export const MOCK_KEY = "a2FndXZhLW1vY2sta2V5IQ==";   // Base64 of the 16 bytes "kaguva-mock-key!" (not a real key)

const arg = (n, d) => { const i = process.argv.indexOf("--" + n); return i > 0 ? process.argv[i + 1] : d; };

const PLAYER = { id: 77700011, name: "KaguvaTester", supporter: false, url: "https://example.com/player/kaguvatester",
  icons: { small: "", medium: "", large: "" } };
const MEDALS = [
  { id: 101, name: "First steps", description: "Start the game.", value: 5, difficulty: 1, secret: false, icon: "png" },
  { id: 102, name: "Hidden one", description: "", value: 25, difficulty: 3, secret: true, icon: "webp" },
  { id: 103, name: "Ünïcødé 漢字 \"quoted\"", description: "Names may hold any letter.", value: 100, difficulty: 5, secret: false, icon: "png" },
];
const BOARDS = [{ id: 201, name: "High scores" }, { id: 202, name: "Fastest runs" }];
const EVENTS = ["play_start", "level_won"];
const SLOTS = 3;
const SECURE_ONLY = ["Medal.unlock", "ScoreBoard.postScore"];   // "must be sent in a secure call" when encryption is on
const NEEDS_SESSION = ["App.checkSession", "App.endSession", "CloudSave.clearSlot", "CloudSave.loadSlot", "CloudSave.loadSlots",
  "CloudSave.setData", "Medal.getMedalScore", "Medal.unlock", "ScoreBoard.postScore"];
const NEEDS_USER = ["CloudSave.clearSlot", "CloudSave.loadSlot", "CloudSave.loadSlots", "CloudSave.setData", "Medal.getMedalScore",
  "Medal.unlock", "ScoreBoard.postScore"];
const WEBP_ICON = Buffer.from("UklGRiQAAABXRUJQVlA4TBcAAAAvP8APAAdQxmqVu/8BICH8f69F9D/1AwA=", "base64");

let config, state;
function reset(o = {}) {
  config = { app_id: MOCK_APP_ID, key: MOCK_KEY, cipher: "aes", encoder: "base64", passport: "approve", remember: true,
    approved_hosts: ["localhost", "127.0.0.1", "<AppView>", "<LocalHost>"], current_version: "1.2.0", ...o };
  // a session marked keep (the page's own, made by run_tests --session) lives through a reset
  const kept = state === undefined ? [] : [...state.sessions].filter(([, v]) => v.keep);
  state = { sessions: new Map(kept), unlocked: new Set(), scores: [], saves: new Map(), faults: [], stats: newStats(), recent: [],
    nextSession: state === undefined ? 1 : state.nextSession };
}
function newStats() {
  return { requests: 0, executes: 0, max_batch: 0, secure: 0, preflights: 0, logviews: 0, rules: [], components: {}, batches: [] };
}
reset();

function rule(text) {
  state.stats.rules.push(text);
  console.log("[mock-rule] " + text);
}

// --- encryption, the way the docs describe it: JSON -> cipher (AES-128-CBC with the IV in front, or RC4) -> encoder
function rc4(key, data) {
  const s = [...Array(256).keys()]; let j = 0;
  for (let i = 0; i < 256; i++) { j = (j + s[i] + key[i % key.length]) & 255; [s[i], s[j]] = [s[j], s[i]]; }
  const out = Buffer.alloc(data.length); let a = 0; j = 0;
  for (let k = 0; k < data.length; k++) { a = (a + 1) & 255; j = (j + s[a]) & 255; [s[a], s[j]] = [s[j], s[a]]; out[k] = data[k] ^ s[(s[a] + s[j]) & 255]; }
  return out;
}
export function openSecure(text, c = config) {
  if (typeof text !== "string" || !text) throw new Error("empty");
  const bytes = c.encoder === "hex" ? (/^[0-9a-fA-F]*$/.test(text) && text.length % 2 === 0 ? Buffer.from(text, "hex") : null) : Buffer.from(text, "base64");
  if (!bytes || !bytes.length) throw new Error("not " + c.encoder);
  if (c.encoder === "base64" && bytes.toString("base64").replace(/=+$/, "") !== text.replace(/=+$/, "")) throw new Error("not base64");
  const key = Buffer.from(c.key, "base64");
  let plain;
  if (c.cipher === "aes") {
    if (bytes.length < 32 || bytes.length % 16) throw new Error("wrong length " + bytes.length);
    const d = crypto.createDecipheriv("aes-128-cbc", key, bytes.subarray(0, 16));
    plain = Buffer.concat([d.update(bytes.subarray(16)), d.final()]);
  } else if (c.cipher === "rc4") {
    plain = rc4(key, bytes);
  } else throw new Error("encryption is off");
  return JSON.parse(plain.toString("utf8"));
}
export function sealSecure(obj, c = config) {   // what a correct client sends (for the mock's own self-check)
  const key = Buffer.from(c.key, "base64"), plain = Buffer.from(JSON.stringify(obj), "utf8");
  let bytes;
  if (c.cipher === "aes") { const iv = crypto.randomBytes(16), e = crypto.createCipheriv("aes-128-cbc", key, iv); bytes = Buffer.concat([iv, e.update(plain), e.final()]); }
  else bytes = rc4(key, plain);
  return c.encoder === "hex" ? bytes.toString("hex") : bytes.toString("base64");
}

// --- objects
const err = (code, message) => ({ success: false, error: { code, message } });
function userOf(s) { return s && s.user ? { ...PLAYER, icons: { ...PLAYER.icons } } : null; }
function sessionObj(s, base) {
  const o = { id: s.id, expired: s.expired, remember: s.remember, user: userOf(s) };
  if (!s.user && !s.expired) o.passport_url = `${base}/passport/${s.id}`;
  return o;
}
function medalObj(m, s, base) {
  const o = { id: m.id, name: m.name, description: m.secret ? "" : m.description, value: m.value, difficulty: m.difficulty, secret: m.secret,
    icon: `${base}/icons/${m.id}.${m.icon}` };
  if (s && s.user) o.unlocked = state.unlocked.has(m.id);
  return o;
}
function slotObj(id, base) {
  const f = state.saves.get(id);
  const o = { id, size: f ? Buffer.byteLength(f.data) : 0, datetime: f ? new Date(f.time).toISOString() : "", timestamp: f ? Math.floor(f.time / 1000) : 0,
    url: f ? `${base}/saves/${PLAYER.id}/${id}?t=${f.time}` : null };
  return o;
}
const now = () => Date.now();
const fmt = (v) => String(v).replace(/\B(?=(\d{3})+(?!\d))/g, ",");

// --- components
function run(component, p, s, base, debug) {
  const need = (name, type) => {
    if (p[name] === undefined || p[name] === null) return err(102, `Missing required parameter: ${name}`);
    if (type === "int" && !Number.isInteger(p[name])) return err(103, `Invalid parameter: ${name} must be an integer`);
    if (type === "string" && typeof p[name] !== "string") return err(103, `Invalid parameter: ${name} must be a string`);
    return null;
  };
  let e;
  switch (component) {
    case "Gateway.getDatetime": { const now = new Date(); return { success: true, datetime: now.toISOString().replace(/\.\d+Z$/, "+00:00"), timestamp: Math.floor(now / 1000) }; }
    case "Gateway.getVersion": return { success: true, version: "3.0.0" };
    case "Gateway.ping": return { success: true, pong: "pong" };
    case "App.startSession": {
      const id = `mock${String(state.nextSession++).padStart(4, "0")}-${crypto.randomBytes(6).toString("hex")}`;
      const ns = { id, user: null, remember: false, expired: false, cancelled: false, lastCheck: 0, views: 0 };
      state.sessions.set(id, ns);
      return { success: true, session: sessionObj(ns, base) };
    }
    case "App.checkSession": {
      const now = Date.now();
      // Passport polling: a session nobody has signed in to yet, asked again too soon
      if (!s.user && s.lastCheck && now - s.lastCheck < 4500) rule(`App.checkSession ${now - s.lastCheck} ms after the last one (Newgrounds asks for about 5 s)`);
      s.lastCheck = now;
      if (s.cancelled) return err(111, "Session Cancelled");
      return { success: true, session: sessionObj(s, base) };
    }
    case "App.endSession": s.expired = true; s.user = null; return { success: true };
    case "App.getCurrentVersion": {
      const v = typeof p.version === "string" ? p.version : "0.0.0";
      const cmp = (a, b) => { const x = a.split(".").map(Number), y = b.split(".").map(Number); for (let i = 0; i < 3; i++) if ((x[i] || 0) !== (y[i] || 0)) return (x[i] || 0) - (y[i] || 0); return 0; };
      return { success: true, current_version: config.current_version, client_deprecated: cmp(v, config.current_version) < 0 };
    }
    case "App.getHostLicense": if ((e = need("host", "string"))) return e; return { success: true, host_approved: config.approved_hosts.map((h) => h.toLowerCase()).includes(p.host.toLowerCase()) };
    case "App.logView":
      if ((e = need("host", "string"))) return e;
      state.stats.logviews++;
      // a second view within seconds is a double count (a remembered session may well count a view per game start)
      if (s) { if (s.lastView && now() - s.lastView < 3000) rule("App.logView sent twice within 3 s"); s.lastView = now(); }
      return { success: true };
    case "Event.logEvent":
      if ((e = need("event_name", "string")) || (e = need("host", "string"))) return e;
      if (!EVENTS.includes(p.event_name)) return err(103, `Invalid event_name: ${p.event_name}`);
      return { success: true, event_name: p.event_name };
    case "Medal.getList": if (p.app_id && p.app_id !== config.app_id) return err(403, "Forbidden"); return { success: true, medals: MEDALS.map((m) => medalObj(m, s, base)) };
    case "Medal.getMedalScore": return { success: true, medal_score: MEDALS.filter((m) => state.unlocked.has(m.id)).reduce((a, m) => a + m.value, 0) };
    case "Medal.unlock": {
      if ((e = need("id", "int"))) return e;
      const m = MEDALS.find((x) => x.id === p.id);
      if (!m) return err(202, "Invalid Medal ID");
      if (!debug) state.unlocked.add(m.id);
      const medal = medalObj(m, s, base); medal.unlocked = true;
      return { success: true, medal, medal_score: MEDALS.filter((x) => state.unlocked.has(x.id) || (debug && x.id === m.id)).reduce((a, x) => a + x.value, 0) };
    }
    case "ScoreBoard.getBoards": return { success: true, scoreboards: BOARDS };
    case "ScoreBoard.postScore": {
      if ((e = need("id", "int")) || (e = need("value", "int"))) return e;
      const b = BOARDS.find((x) => x.id === p.id);
      if (!b) return err(203, "Invalid Scoreboard ID");
      if (p.tag !== undefined && (typeof p.tag !== "string" || p.tag.length > 32)) return err(103, "Invalid tag");
      const value = Math.max(-2147483648, Math.min(2147483647, Math.trunc(p.value)));
      const sc = { board: b.id, value, tag: p.tag || "", time: Date.now() };
      if (!debug) state.scores.push(sc);
      return { success: true, score: { value, formatted_value: fmt(value), tag: sc.tag }, scoreboard: b };
    }
    case "ScoreBoard.getScores": {
      if ((e = need("id", "int"))) return e;
      const b = BOARDS.find((x) => x.id === p.id);
      if (!b) return err(203, "Invalid Scoreboard ID");
      const period = p.period ?? "D";
      if (!["D", "W", "M", "Y", "A"].includes(period)) return err(103, "Invalid period");
      const limit = Math.min(100, Math.max(1, p.limit ?? 10)), skip = Math.max(0, p.skip ?? 0);
      let list = state.scores.filter((x) => x.board === b.id).map((x) => ({ value: x.value, tag: x.tag, user: PLAYER }));
      // two made-up players so that lists aren't only ours
      list.push({ value: 4200, tag: "", user: { id: 1, name: "Someone", supporter: true, url: "https://example.com/player/someone", icons: PLAYER.icons } });
      list.push({ value: 10, tag: "", user: { id: 2, name: "Other ünï", supporter: false, url: "https://example.com/player/other", icons: PLAYER.icons } });
      if (p.tag !== undefined) list = list.filter((x) => x.tag.toLowerCase() === String(p.tag).toLowerCase());
      if (p.user !== undefined) list = list.filter((x) => x.user.id === p.user || x.user.name === p.user);
      if (p.social) list = list.filter((x) => x.user.id === PLAYER.id || x.user.id === 1);
      list.sort((a, c) => c.value - a.value);
      const scores = list.slice(skip, skip + limit).map((x) => ({ value: x.value, formatted_value: fmt(x.value), tag: x.tag, user: x.user }));
      const o = { success: true, scoreboard: b, scores, period, limit, skip, social: !!p.social };
      if (p.user !== undefined) o.user = list[0]?.user ?? null;
      return o;
    }
    case "CloudSave.loadSlots": return { success: true, slots: Array.from({ length: SLOTS }, (_, i) => slotObj(i + 1, base)) };
    case "CloudSave.loadSlot": if ((e = need("id", "int"))) return e; if (p.id < 1 || p.id > SLOTS) return err(103, "Invalid slot id"); return { success: true, slot: slotObj(p.id, base) };
    case "CloudSave.setData":
      if ((e = need("id", "int")) || (e = need("data", "string"))) return e;
      if (p.id < 1 || p.id > SLOTS) return err(103, "Invalid slot id");
      if (!debug) state.saves.set(p.id, { data: p.data, time: Date.now() });
      return { success: true, slot: slotObj(p.id, base) };
    case "CloudSave.clearSlot":
      if ((e = need("id", "int"))) return e;
      if (p.id < 1 || p.id > SLOTS) return err(103, "Invalid slot id");
      if (!debug) state.saves.delete(p.id);
      return { success: true, slot: slotObj(p.id, base) };
    case "Loader.loadAuthorUrl": case "Loader.loadMoreGames": case "Loader.loadNewgrounds": case "Loader.loadOfficialUrl": case "Loader.loadReferral":
      if ((e = need("host", "string"))) return e;
      if (component === "Loader.loadReferral" && (e = need("referral_name", "string"))) return e;
      return { success: true, url: `${base}/landing/${component.split(".")[1]}${p.referral_name ? "/" + encodeURIComponent(p.referral_name) : ""}` };
  }
  return err(101, `Unknown component: ${component}`);
}

function gateway(body, base) {
  const st = state.stats;
  st.requests++;
  const now = Date.now();
  state.recent = state.recent.filter((t) => now - t < 1000); state.recent.push(now);
  if (state.recent.length > 10) rule(`${state.recent.length} requests within one second`);
  if (!body) return { success: false, error: { code: 100, message: "Missing required request" } };
  let req;
  try { req = JSON.parse(body); } catch { return { success: false, error: { code: 101, message: "Invalid JSON object in request" }, api_version: "3.0.0" }; }
  if (!req || typeof req !== "object") return { success: false, error: { code: 101, message: "Invalid request" }, api_version: "3.0.0" };
  if (req.app_id !== config.app_id) return { success: false, app_id: req.app_id, error: { code: 200, message: "Invalid App ID" }, api_version: "3.0.0" };
  if (req.execute === undefined) return { success: false, app_id: req.app_id, error: { code: 102, message: "Missing required execute" } };
  const many = Array.isArray(req.execute), list = many ? req.execute : [req.execute];
  st.max_batch = Math.max(st.max_batch, list.length);
  if (list.length > 10) { rule(`${list.length} calls in one request (10 at most)`); return { success: false, app_id: req.app_id, error: { code: 107, message: "Max Calls Exceeded" } }; }
  const s = req.session_id ? state.sessions.get(req.session_id) : undefined;
  const debug = !!req.debug;
  const names = [];
  const results = list.map((ex) => {
    st.executes++;
    let component = ex?.component, params = ex?.parameters ?? {}, echo = ex?.echo, secure = false;
    if (ex && ex.secure !== undefined) {
      st.secure++; secure = true;
      if (Object.keys(ex).length !== 1) rule("a secure call carries more than the secure field");
      try { const o = openSecure(ex.secure); component = o.component; params = o.parameters ?? {}; echo = o.echo; }
      catch (e) { names.push("(secure, unreadable)"); return { component: "", data: err(201, "Invalid Encryption: " + e.message) }; }
    }
    names.push((secure ? "secure:" : "") + component);
    st.components[component] = (st.components[component] || 0) + 1;
    const out = { component, data: null };
    if (echo !== undefined) out.echo = echo;
    if (typeof component !== "string" || !component) out.data = err(102, "Missing required component");
    else if (config.cipher !== "none" && SECURE_ONLY.includes(component) && !secure) { rule(`${component} sent without encryption`); out.data = err(201, "Invalid Encryption: this component must be called securely"); }
    else if (NEEDS_SESSION.includes(component) && !req.session_id) out.data = err(102, "Missing required session_id");
    else if (NEEDS_SESSION.includes(component) && (!s || s.expired)) out.data = err(104, "Expired Session");
    else if (NEEDS_USER.includes(component) && !s.user) out.data = err(110, "Login Required");
    else if (typeof params !== "object" || Array.isArray(params)) out.data = err(103, "Invalid parameters");
    else out.data = run(component, params, s && !s.expired ? s : undefined, base, debug);
    if (debug) out.data.debug = true;
    return out;
  });
  st.batches.push(names); if (st.batches.length > 300) st.batches.shift();
  const res = { success: true, app_id: config.app_id, result: many ? results : results[0] };
  if (req.echo !== undefined) res.echo = req.echo;
  if (debug) res.debug = { exec_time: 0.001, request: req };
  return res;
}

// --- a small PNG for medal icons (64x64, one colour per medal)
function png(id) {
  const w = 64, h = 64, raw = Buffer.alloc((w * 4 + 1) * h);
  const c = [(id * 73) & 255, (id * 151) & 255, (id * 199) & 255];
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { const o = y * (w * 4 + 1) + 1 + x * 4, edge = x < 4 || y < 4 || x > 59 || y > 59; raw.set(edge ? [255, 255, 255, 255] : [...c, 255], o); }
  const crcT = Array.from({ length: 256 }, (_, n) => { let k = n; for (let i = 0; i < 8; i++) k = k & 1 ? 0xedb88320 ^ (k >>> 1) : k >>> 1; return k >>> 0; });
  const crc = (b) => { let k = 0xffffffff; for (const x of b) k = crcT[(k ^ x) & 255] ^ (k >>> 8); return (k ^ 0xffffffff) >>> 0; };
  const chunk = (t, d) => { const l = Buffer.alloc(4); l.writeUInt32BE(d.length); const td = Buffer.concat([Buffer.from(t), d]); const cc = Buffer.alloc(4); cc.writeUInt32BE(crc(td)); return Buffer.concat([l, td, cc]); };
  const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr.set([8, 6, 0, 0, 0], 8);
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk("IHDR", ihdr), chunk("IDAT", zlib.deflateSync(raw)), chunk("IEND", Buffer.alloc(0))]);
}

// --- the server
const TYPES = { ".html": "text/html; charset=utf-8", ".js": "text/javascript", ".json": "application/json", ".wasm": "application/wasm", ".png": "image/png",
  ".webp": "image/webp", ".ogg": "audio/ogg", ".mp3": "audio/mpeg", ".ico": "image/x-icon", ".css": "text/css", ".txt": "text/plain" };
const CORS = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "*", "Access-Control-Allow-Methods": "GET, POST, OPTIONS", "Cache-Control": "no-store" };

export function startMock({ port = 18950, site = "", log = "", quiet = false, onLog = null } = {}) {
  const logStream = log ? fs.createWriteStream(log, { flags: "a" }) : null;
  const server = http.createServer((q, r) => {
    const chunks = [];
    q.on("data", (c) => chunks.push(c));
    q.on("end", () => {
      const u = new URL(q.url, "http://x"), body = Buffer.concat(chunks), base = `http://${q.headers.host}`;
      const send = (code, type, data, extra = {}) => { r.writeHead(code, { "Content-Type": type, ...CORS, ...extra }); r.end(data); };
      if (q.method === "OPTIONS") { state.stats.preflights++; return send(204, "text/plain", ""); }
      if (u.pathname === "/mock/log" && q.method === "POST") {
        const text = body.toString("utf8");
        const gap = Date.now() - (startMock.lastLog || Date.now()); startMock.lastLog = Date.now();
        if (gap > 5000 && !quiet) console.log(`[mock-time] ${(gap / 1000).toFixed(0)} s since the last log lines`);
        for (const line of text.split("\n")) if (line) { if (!quiet) console.log(line); if (onLog) onLog(line); }
        if (logStream) logStream.write(text.endsWith("\n") ? text : text + "\n");
        return send(200, "text/plain", "ok");
      }
      if (u.pathname === "/mock/control" && q.method === "POST") {
        let c = {}; try { c = JSON.parse(body.toString("utf8") || "{}"); } catch {}
        if (c.cmd === "reset") reset(c.config || {});
        else if (c.cmd === "set") Object.assign(config, c.config || {});
        else if (c.cmd === "fault") for (let i = 0; i < (c.count || 1); i++) state.faults.push({ kind: c.kind, ms: c.ms || 0 });
        else if (c.cmd === "expire") for (const s of state.sessions.values()) { if (!c.session || s.id === c.session) s.expired = true; }
        else if (c.cmd === "approve") for (const s of state.sessions.values()) { if (s.id === c.session) { s.user = true; s.remember = config.remember; } }
        else if (c.cmd === "clear_stats") state.stats = newStats();
        else if (c.cmd === "clear_faults") state.faults = [];
        return send(200, "application/json", JSON.stringify({ ok: true, config: { ...config, key: undefined }, stats: state.stats }));
      }
      if (u.pathname.endsWith("/gateway_v3.php")) {
        if (q.method === "GET") {   // Loader pages open in a browser tab
          let res; try { res = gateway(u.searchParams.get("request") || "", base); } catch (e) { res = { success: false, error: { code: 101, message: String(e) } }; }
          const d = res.result?.data;
          if (res.success && d?.success && d.url) { r.writeHead(302, { Location: d.url, ...CORS }); return r.end(); }
          return send(200, "application/json", JSON.stringify(res));
        }
        const fault = state.faults.shift();
        const type = String(q.headers["content-type"] || "");
        let text = "";
        if (type.startsWith("application/x-www-form-urlencoded")) text = new URLSearchParams(body.toString("utf8")).get("request") || "";
        else if (type.startsWith("multipart/form-data")) { const m = body.toString("utf8").match(/name="request"\r\n\r\n([\s\S]*?)\r\n--/); text = m ? m[1] : ""; }
        else text = body.toString("utf8");
        try { JSON.parse(text); } catch { console.log(`[mock-bad-body] type=${type} content-length=${q.headers["content-length"]} got=${body.length} text=${text.length} head=${JSON.stringify(body.toString("latin1").slice(0, 80))} tail=${JSON.stringify(body.toString("latin1").slice(-80))}`); }
        const reply = () => {
          if (fault?.kind === "http500") return send(500, "text/plain", "Internal Server Error");
          if (fault?.kind === "garbage") return send(200, "text/html", "<html>not json</html>");
          if (fault?.kind === "drop") return q.socket.destroy();
          let res; try { res = gateway(text, base); } catch (e) { console.log("[mock-error] " + (e.stack || e)); res = { success: false, error: { code: 504, message: "Server Unavailable" } }; }
          send(200, "application/json", JSON.stringify(res));
        };
        if (fault?.kind === "delay") { setTimeout(reply, fault.ms); return; }
        if (fault?.kind === "hang") { if (fault.ms) setTimeout(() => q.socket.destroy(), fault.ms); return; }   // never answers; with ms the connection is dropped after that long
        return reply();
      }
      let m;
      if ((m = u.pathname.match(/^\/passport\/([\w-]+)$/))) {
        const s = state.sessions.get(m[1]);
        if (!s) return send(404, "text/html; charset=utf-8", "<p>No such session.</p>");
        if (config.passport === "approve") { s.user = true; s.remember = config.remember; }
        else if (config.passport === "cancel") s.cancelled = true;
        console.log(`[mock] Passport opened for ${s.id}: ${config.passport}`);
        return send(200, "text/html; charset=utf-8", `<!DOCTYPE html><title>Pretend Passport</title><p>Pretend Newgrounds Passport: ${config.passport}.</p>`);
      }
      if ((m = u.pathname.match(/^\/saves\/(\d+)\/(\d+)$/))) {
        const f = state.saves.get(Number(m[2]));
        if (!f || Number(m[1]) !== PLAYER.id) return send(404, "text/plain", "not found");
        return send(200, "text/plain; charset=utf-8", f.data);
      }
      if ((m = u.pathname.match(/^\/icons\/(\d+)\.(png|webp)$/))) return send(200, "image/" + m[2], m[2] === "png" ? png(Number(m[1])) : WEBP_ICON);
      if (u.pathname.startsWith("/landing/")) return send(200, "text/html; charset=utf-8", `<!DOCTYPE html><title>landing</title><p>${u.pathname}</p>`);
      if (site && u.pathname.startsWith("/site/")) {
        const f = path.resolve(site, "." + decodeURIComponent(u.pathname.slice(5)));
        if (!f.startsWith(path.resolve(site)) || !fs.existsSync(f) || fs.statSync(f).isDirectory()) return send(404, "text/plain", "not found");
        return send(200, TYPES[path.extname(f).toLowerCase()] || "application/octet-stream", fs.readFileSync(f));
      }
      send(404, "text/plain", "not found");
    });
  });
  return new Promise((ok) => server.listen(port, "127.0.0.1", () => { if (!quiet) console.log(`[mock] Newgrounds.io pretend gateway on http://127.0.0.1:${port}/gateway_v3.php`); ok(server); }));
}

export const mockState = () => ({ config, state });

if (import.meta.url === `file:///${process.argv[1].replace(/\\/g, "/").replace(/^\//, "")}` || process.argv[1]?.endsWith("ngio_mock.mjs")) {
  startMock({ port: Number(arg("port", 18950)), site: arg("site", ""), log: arg("log", "") });
}
