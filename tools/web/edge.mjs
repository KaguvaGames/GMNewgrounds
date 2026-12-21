// Opens a page in headless Edge with its own profile until stopped (run_tests.mjs stops it and removes the profile).
//   node tools/web/edge.mjs <url> <profile folder> [stderr file]
// NGIO_PAGE_SESSION (set by run_tests.mjs --session) is added to the address as ngio_session_id, as Newgrounds does.
import { spawn } from "node:child_process";
import fs from "node:fs";
let [url, profile, errFile] = process.argv.slice(2);
if (process.env.NGIO_PAGE_SESSION) url += (url.includes("?") ? "&" : "?") + "ngio_session_id=" + encodeURIComponent(process.env.NGIO_PAGE_SESSION);
fs.rmSync(profile, { recursive: true, force: true });
const edge = "C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe";
const args = ["--headless=new", `--user-data-dir=${profile}`, "--no-first-run", "--disable-sync", "--disable-component-update", "--disable-background-networking",
  "--disable-popup-blocking", "--disable-background-timer-throttling", "--disable-renderer-backgrounding", "--autoplay-policy=no-user-gesture-required",
  "--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--mute-audio", "--window-size=1280,720", "--enable-logging=stderr", "--v=0", url];
console.log("[edge] " + url);
const p = spawn(edge, args, { stdio: ["ignore", "ignore", errFile ? fs.openSync(errFile, "w") : "ignore"] });
p.on("exit", (c) => process.exit(c ?? 0));
