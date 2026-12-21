// Starts the pretend gateway, runs a command that builds/starts the self-test, and waits for RESULT= in the game's log.
//   node tools/run_tests.mjs [--port 18950] [--site <built HTML5 folder>] [--log <file>] [--timeout 900] [--session] -- <command ...>
// The game sends its log to the gateway (/mock/log). Exit code 0: RESULT=PASS and no [mock-rule] line.
// --grace <seconds>: after RESULT, let the command end by itself for that long (phones: it still has to close the app).
// --stop-on-errors-in <file>: stop when that browser log shows an uncaught error.
// --cleanup <folder> is removed at the end (a browser profile).
// --session makes a signed-in session first and puts its id in NGIO_PAGE_SESSION (for ?ngio_session_id= on HTML5).
import { spawn } from "node:child_process";
import { startMock, mockState } from "./mock/ngio_mock.mjs";
const argv = process.argv.slice(2), sep = argv.indexOf("--");
const opts = sep >= 0 ? argv.slice(0, sep) : argv, cmd = sep >= 0 ? argv.slice(sep + 1) : [];
const opt = (n, d) => { const i = opts.indexOf("--" + n); return i >= 0 ? opts[i + 1] : d; };
const port = Number(opt("port", 18950)), timeout = Number(opt("timeout", 900)) * 1000;
let result = null, rules = 0;
const errFile = opt("stop-on-errors-in", "");   // a browser's log: stop at the first uncaught error
const server = await startMock({ port, site: opt("site", ""), log: opt("log", ""), quiet: false, onLog: (l) => { const m = l.match(/RESULT=(PASS|FAIL).*/); if (m) result = m[0]; } });
const origRule = console.log;
console.log = (...a) => { if (String(a[0]).startsWith("[mock-rule]")) rules++; origRule(...a); };
if (opts.includes("--session")) {
  const { state, config } = mockState();
  const r = await (await fetch(`http://127.0.0.1:${port}/gateway_v3.php`, { method: "POST", body: new URLSearchParams({ request: JSON.stringify({ app_id: config.app_id, execute: { component: "App.startSession" } }) }) })).json();
  const sid = r.result.data.session.id;
  state.sessions.get(sid).user = true; state.sessions.get(sid).keep = true;
  process.env.NGIO_PAGE_SESSION = sid;
  console.log("[run] a signed-in session for the page: " + sid);
}
let child = null, exited = false;
if (cmd.length) {
  child = spawn(cmd[0], cmd.slice(1), { stdio: "inherit" });
  child.on("exit", (c) => { exited = true; console.log(`[run] command ended (${c})`); });
}
const t0 = Date.now();
let endedAt = 0;
while (!result && Date.now() - t0 < timeout) {
  if (exited && !endedAt) endedAt = Date.now();
  if (endedAt && Date.now() - endedAt > 5000) break;   // the command is over and no result came
  if (errFile) { try { const t = (await import("node:fs")).readFileSync(errFile, "utf8"); const m = t.match(/.*Uncaught.*/); if (m) { console.log("[run] page error: " + m[0]); break; } } catch {} }
  await new Promise((r) => setTimeout(r, 250));
}
if (!result) console.log("[run] no RESULT line" + (exited ? " (the command ended first)" : " (timeout)"));
await new Promise((r) => setTimeout(r, 1500));
for (const end = Date.now() + Number(opt("grace", 0)) * 1000; child && !exited && Date.now() < end;) await new Promise((r) => setTimeout(r, 250));
if (child && !exited) {
  if (process.platform === "win32") spawn("taskkill", ["/PID", String(child.pid), "/T", "/F"], { stdio: "ignore" });
  else child.kill();
}
server.close();
const cleanup = opt("cleanup", "");
if (cleanup) {   // a browser profile: wait until its programs have let go of it
  const fs = await import("node:fs");
  for (let i = 0; i < 20; i++) { try { fs.rmSync(cleanup, { recursive: true, force: true }); break; } catch { await new Promise((r) => setTimeout(r, 500)); } }
}
const ok = result && result.startsWith("RESULT=PASS") && rules === 0;
console.log(`ALL=${ok ? "PASS" : "FAIL"} ${result || "no result"}${rules ? `, ${rules} rule(s) broken` : ""}`);
process.exit(ok ? 0 : 1);
