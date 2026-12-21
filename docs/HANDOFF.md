# GMNewgrounds hand-over notes

## Layout
- `source/GMNewgrounds_gml/`: the demo project. What a game needs is in its **GMNewgrounds** folder: scripts
  `GMNewgrounds_API` (API, queue, session, Passport) and `GMNewgrounds_Crypto` (AES-128, RC4, Base64, hex, form encoding),
  object `__obj_newgrounds` (Begin Step, Async HTTP, Async Image Loaded), extension `GMNewgrounds` (one JS file, HTML5 only:
  page parameter, host name, opening a tab, UTF-8 both ways).
- Demo: `obj_ng_demo` (room `rm_demo`), values in `scripts/scr_demo_config`. Self-test: `obj_ng_tests` (room `rm_tests`),
  started with `NEWGROUNDS_AUTOTEST=1` or `?autotest=1`.
- `tools/gen_project.py` writes every .yy and the .yyp (never `gm-cli resourcetool`). Run it after adding an event,
  script or JS function.
- `tools/mock/ngio_mock.mjs`: the pretend gateway. `tools/run_tests.mjs` starts it, runs a command, waits for `RESULT=`
  in the game's log (the game posts its log to `/mock/log`). Per platform: `tools/windows/run_windows.ps1`,
  `tools/web/run_web.ps1`, `tools/mac/run_mac.sh`, `tools/linux/run_linux.sh`, `tools/android/apk.ps1 -Autotest` and then
  `run_emulator.sh`, `tools/mac/run_ios_sim.sh`. Build folders go to the temporary folder unless you name one. To test on
  another computer, start the gateway here and give it to the other one with `ssh -R <port>:127.0.0.1:<port> <host>`.
- Phones have no environment variables: the test scripts add an included file `demo_switches.txt` (`autotest=1`) to their
  copy of the project.

## Decisions
- **All GML, no native library.** The API is HTTP + JSON; `http_request` works on every target, HTML5 included, and the
  encryption is small. One code path everywhere, nothing to compile or sign.
- **One request at a time, up to 10 calls each.** Calls of one step go together; Newgrounds blocks clients that spam.
  Session-needing calls wait while the session is made.
- **Callbacks always in a later step** (Begin Step of `__obj_newgrounds`), exactly once, with fixed fields.
- **The IV generator is our own RC4 stream**, seeded from timers, so `random_set_seed` games keep their sequence.
- **Encrypted: unlock and postScore only**, the two Newgrounds asks for. Cloud saves go plain: AES in GML takes 1.7 s for
  300 KB on a laptop, 3-4 s in a browser and 6 to 35 s on the Linux VM (depending on how busy it is).
- **The key is read as Base64 for AES and RC4.** Newgrounds' JS library reads it as Base64 for AES; RC4 is a guess.
- **Struct fields `id` and `score` are read with dots** (`__newgrounds_id`, `__newgrounds_score_field`): on HTML5 a
  lookup by text misses names GameMaker uses itself. Result structs are filled with dots for the same reason.
- **Functions written inside a struct literal belong to that struct.** Internal callbacks are bound to the state struct
  (`method(_s, ...)`); the demo and the test make their `on_event` outside the literal.
- **Linux sends the body as a buffer.** With a text body over about 128 KB (a big save), the Linux runner (2024.14.4)
  sent freed memory after the first part. Buffers are kept for 2 minutes, then deleted.
- **Linux sends one request at a time for the whole game.** While a server doesn't answer, every other `http_request` of the
  game waits too. GMNewgrounds still reports `TIMEOUT` on time; the calls after it start when the connection ends.
- **On HTML5 the browser makes and reads UTF-8** (`TextEncoder`, `TextDecoder`). The runner writes emoji into buffers in
  its own way, reads them back as "", and `string_byte_length` counts them differently; `buffer_base64_decode` gave wrong
  bytes for a short text. `string_char_at` over a long text is very slow there.

## HTML5 export: check the script
Now and then the HTML5 export of runtime 2024.14.4 writes one of the runner's own functions without its brackets
(`function _DU2{}`). The page then stays black with "Unexpected token '{'" in the console. The same source, built again,
came out right. `tools/web/run_web.ps1` checks the script and builds again, up to 3 times.

## Open
- The self-test counts its waits in frames; an overloaded machine makes it fail with "no answer: mock reset" first and many
  LOGIN_REQUIRED after. Run it again before looking for a bug.
- Everything with the real Newgrounds (see the checklist in the guide): Passport, real encryption key, save and icon
  servers, CORS of the real gateway and save server for HTML5 pages on other hosts.
- Finger taps on the demo's buttons: headless Edge hung three times when mouse clicks were sent as touches; mouse clicks at
  phone size, and touch mode without clicks, both work.
- Real phones: only the Android emulator and the iOS simulator ran the self-test (both pass, WebP icons included).
- The real `window.open` on HTML5: the self-test fetches the Passport address instead (a new window pauses the game page).
- Newgrounds' Terms of Use page could not be read automatically.
