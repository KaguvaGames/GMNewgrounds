# GMNewgrounds

The Newgrounds.io API for GameMaker: functions that start with `newgrounds_`.

- Sessions and signing in with Newgrounds Passport, "remember me", the session the Newgrounds page brings.
- Medals: list, unlock, points, icons as sprites.
- Scoreboards: post (with tags), read by period, tag, player or friends, in pages.
- Cloud saves in slots.
- Events, views, Loader links (author, more games, referrals), version check, site lock (host check), server clock.
- The encryption Newgrounds asks for on medals and scores: AES-128-CBC or RC4, Base64 or hex, in plain GML.
- Every callback runs exactly once, always in a later step, also on failure. Calls of one step travel in one request.
- All GML (five small browser helpers for HTML5): the same code on HTML5, Windows, macOS, Linux, Android and iOS.
- A pretend Newgrounds gateway (Node, no packages) for tests without an account.

[Guide](docs/GUIDE.md) with every function, Newgrounds' rules and the **checklist for your own app id and key**.
[Hand-over notes](docs/HANDOFF.md).

![The demo in a browser, signed in to the pretend gateway: medals, today's scores and a cloud save](docs/pictures/demo.png)

<img src="docs/pictures/phone.png" width="260" alt="The same demo at phone size">

## When to use it

**A good choice for:**

- Games published on Newgrounds that want medals, scoreboards and cloud saves there, also in the computer version.
- Writing the code before you have an account: a pretend Newgrounds server for tests comes with it.

**Better with something else:**

- A Newgrounds game without medals, scores or cloud saves: upload the normal web export and add nothing.
- Games on other sites or stores: use that store's own medals and scores, or GMSupabase for a leaderboard of your own.
- Scores with a prize: Newgrounds itself says not to trust its encryption for security, because players can cheat it.

## Tests

All tests run against the pretend gateway in `tools/mock`, built from Newgrounds' public documentation. It opens secure
calls with Node's own AES (OpenSSL), so the GML encryption is checked against another implementation, and it reports
when the client breaks one of Newgrounds' rules (Passport polled faster than every 5 s, more than 10 calls in a request, a
view counted twice, request spam, a plain call that must be secure).

| Where | Result |
|---|---|
| Pretend gateway's own check (`node tools/mock/selftest.mjs`) | 10 passed, 0 failed |
| Windows | 210 passed, 0 failed |
| HTML5, headless Edge, page opened on its own | 208 passed, 0 failed |
| HTML5, headless Edge, page opened with a session in its address (as Newgrounds does) | 210 passed, 0 failed |
| macOS | 210 passed, 0 failed |
| Linux (Ubuntu 24.04, virtual machine) | 209 passed, 0 failed |
| Android emulator (arm64) | 210 passed, 0 failed |
| iOS simulator | 210 passed, 0 failed |

An earlier Windows run on a busy laptop failed 39 checks: the first was the pretend gateway's own reset, which got no
answer in time, and the steps after it ran out of order. The same code passed when run again. The self-test counts its
waiting time in frames, so run it on a machine that isn't overloaded.

**Never tried:** the real Newgrounds gateway, a real app id and key, a real Passport sign-in, the real save and icon
servers. That needs a Newgrounds account and a project: see the checklist in the guide. Also never tried: a real
Android phone or iPhone, and the new browser tab that HTML5 opens for Passport and links (the self-test fetches the
address instead, because a new window pauses the game page). The demo's
buttons were pressed with a mouse only, never with a finger (the phone self-tests press nothing). macOS and Linux ran
just before a last small change to the demo's start-up switch; the library is the same.

## Research (2026-12-20)

- **YoYo Games:** no Newgrounds extension. Nothing in YoYo's GitHub organisation (108 public repositories, search
  "newgrounds": none), nothing official in the Marketplace search results.
- **Newgrounds:** the official libraries are JavaScript ([NewgroundsIO-JS](https://github.com/PsychoGoldfishNG/NewgroundsIO-JS),
  MIT, CryptoJS inside). Other engines have community libraries (Haxe, Godot, Construct, GDevelop).
- **Community GameMaker libraries:**
  - `ngio-gms2-api` (GitHub, by Dungeonation / PsychoGoldfishNG): a GameMaker Studio 2 package that wraps Newgrounds'
    older JavaScript library, so HTML5 only. Medals, scores, cloud saves, events, Loader links. No licence shown, no
    change in over two years.
  - An itch.io extension whose page says it doesn't work from GameMaker 2023.8 on.
  - Neither runs on desktop or phones, and neither encrypts in GML.
- **The protocol** (newgrounds.io/help): one POST address, a form field `request` with JSON, up to 10 calls, secure calls
  encrypted with the project's key (AES-128 by default, IV in front, Base64), session ids, Passport by polling
  `App.checkSession` about every 5 seconds. GMNewgrounds follows it, and follows Newgrounds' JavaScript library where the
  documentation says nothing (the key is Base64; CBC with PKCS#7 padding; the host name it sends).
- **Newgrounds' rules:** the API is free for any developer with a Newgrounds account and a game project ("future updates
  may introduce" paid features). Don't spam requests (Newgrounds blocks the player), poll Passport no faster than every
  5 seconds, don't rely on the encryption for security, don't send sensitive data. **Not read:** Newgrounds' Terms of Use
  page (https://www.newgrounds.com/wiki/help-information/terms-of-use) refused automated reading; please read it before
  publishing. No naming or logo rules for third-party tools were found. The name "GMNewgrounds" says what it works with;
  this project is not made, approved or supported by Newgrounds.

## Support

GMNewgrounds is free, also in games that you sell (see the licence). If it helps your game, you can support Kaguva Games
on Ko-fi: https://ko-fi.com/kaguva. Tips pay for new extensions and test devices. They are never required.

## Licence

Free to use, also in games you sell: put "Uses GMNewgrounds by Kaguva Games" in the credits. See [LICENSE](LICENSE) and
[LICENSE-THIRD-PARTY.txt](LICENSE-THIRD-PARTY.txt). No Newgrounds code is included. Newgrounds is a trademark of
Newgrounds.com, Inc.
