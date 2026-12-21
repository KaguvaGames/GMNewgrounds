# GMNewgrounds guide

The Newgrounds.io API (gateway v3) for GameMaker. All of it is GML (plus five small browser helpers for HTML5), so the same
code runs on HTML5, Windows, macOS, Linux, Android and iOS.

- [Set up](#set-up)
- [How calls work](#how-calls-work)
- [Start and state](#start-and-state)
- [Signing in (Passport)](#signing-in-passport)
- [Medals](#medals)
- [Scoreboards](#scoreboards)
- [Cloud saves](#cloud-saves)
- [Events, views, links and checks](#events-views-links-and-checks)
- [Errors](#errors)
- [Encryption](#encryption)
- [Newgrounds' rules](#newgrounds-rules)
- [Your app id and key: checklist](#your-app-id-and-key-checklist)

## Set up

1. Copy the `GMNewgrounds` folder of the demo project into your game: the scripts `GMNewgrounds_API` and `GMNewgrounds_Crypto`,
   the object `__obj_newgrounds` and the extension `GMNewgrounds` (its JavaScript file is only used on HTML5).
   Or open `source/GMNewgrounds_gml` and drag that folder into your project.
2. On Newgrounds: your project > API Tools. Copy the **App ID** and the **Encryption Key**, and look at the encryption
   settings (default: AES-128 and Base64).
3. Start it once, early (a controller object's Create event):

```gml
newgrounds_init("12345:AbCdEfGh", "your Base64 key", {
    on_event: function(_e) { if (_e.type == "medal_unlocked") show_medal_popup(_e.medal); },
});
```

Don't put a real key in a public repository. It still ends up inside the game (Newgrounds' own libraries do the same):
the encryption only hides the traffic; Newgrounds says so itself.

## How calls work

- A function that takes a callback calls it **exactly once**, always in a later step, never during the call itself,
  also when it fails. The callback gets one struct with `success`, `error` (`""` or one of the [error codes](#errors)),
  `error_code` (Newgrounds' number, or 0), `message` and the function's own fields. Those fields are always there:
  empty (`[]`, `""`, `0`, `undefined`) when the call failed.
- The callback is optional. A value that isn't a function is ignored (with a message in the output).
- Calls made in the same step travel together, up to 10 in one request (Newgrounds' limit), one request at a time.
- Calls made while the session is being made wait for it.
- Answers arrive through a hidden persistent instance, `__obj_newgrounds`, which GMNewgrounds makes when it needs it.
  Don't destroy it (`instance_destroy(all)` does). If it is gone, GMNewgrounds makes a new one, but answers that were on
  their way are lost (their callbacks get `TIMEOUT`).
- The functions that start, stop and read the state answer at once and return values.
- A callback bound to an instance that no longer exists is caught: GMNewgrounds writes a line in the output and goes on.

## Start and state

### newgrounds_init(app_id, key = "", options = {})
Starts GMNewgrounds and makes a session: the page's own (`ngio_session_id`, which Newgrounds adds to its game pages), a
remembered one from the last run, or a new one. Returns `false` (reason in `newgrounds_get_last_error()`) when the
arguments are wrong. Calling it again first shuts the old start down.

| Option | Default | What |
|---|---|---|
| `cipher` | `"aes"` with a key, `"none"` without | `"aes"`, `"rc4"` or `"none"`: as set in API Tools |
| `encoder` | `"base64"` | `"base64"` or `"hex"`: as set in API Tools |
| `on_event` | none | `function(_e)`, see below |
| `log_view` | `true` | counts one view (App.logView) once the session is there |
| `remember` | `true` | keeps a "remember me" session between runs (the player ticks it in Passport) |
| `debug` | `false` | Newgrounds' debug mode: answers carry more, and nothing is really saved |
| `host` | found by itself | the host sent with views, events and the site check |
| `gateway` | Newgrounds' | another address (tests: the pretend gateway) |
| `timeout` | `20` | seconds before a request counts as lost (2 to 120) |
| `open_url` | a new browser tab | `function(_url)`: opens Passport and the Loader pages your own way |

The key is the Base64 text from API Tools. An AES-128 key is 16 bytes (24 Base64 letters ending in `==`).

`on_event` gets `_e.type`:
- `"ready"`: the first session is there (`_e.signed_in` says whether a player came with it).
- `"signed_in"` (`_e.user`), `"signed_out"`.
- `"session_lost"`: the server ended a signed-in session (expired after an hour without calls, or ended elsewhere).
  GMNewgrounds starts a new guest session by itself.
- `"offline"`: Newgrounds couldn't be reached. GMNewgrounds tries again by itself (after 5, 10, 20... up to 60 seconds).
- `"medal_unlocked"` (`_e.medal`, `_e.medal_score`): for your own medal popup.

### newgrounds_shutdown()
Stops. Callbacks still waiting get `SHUTDOWN` (in the next step). Doesn't sign the player out.

### Reading the state (answer at once)
| Function | Returns |
|---|---|
| `newgrounds_is_initialized()` | true between init and shutdown |
| `newgrounds_get_status()` | `NEWGROUNDS_STATUS_OFF`, `_STARTING`, `_GUEST`, `_WAITING` (Passport open), `_SIGNED_IN`, `_OFFLINE` |
| `newgrounds_is_ready()` | true when there is a session (signed in or not) |
| `newgrounds_is_signed_in()` | true when a player is signed in |
| `newgrounds_get_user()` | `{ id, name, supporter, url, icons: { small, medium, large } }` or `undefined` |
| `newgrounds_get_session_id()` | the session id, or `""` |
| `newgrounds_get_passport_url()` | the session's Passport address (`""` when signed in) |
| `newgrounds_get_host()` | the host name sent: the page's host on HTML5, `"<AppView>"` in an app, `"<LocalHost>"` for a page opened from disk |
| `newgrounds_host_is_newgrounds()` | true on newgrounds.com, ungrounded.net or ngfiles.com |
| `newgrounds_get_last_error()` | why the last function returned false |

## Signing in (Passport)

### newgrounds_login(callback)
Opens Passport in a new browser tab and asks every 5 seconds (Newgrounds asks for no more) whether the player has signed
in. `callback({ success, error, user })`. Already signed in: success at once. `error` is `CANCELLED` when the player
closes Passport or you call `newgrounds_login_cancel()`, `TIMEOUT` after 10 minutes, `BUSY` while another login waits.

On HTML5 call it from a button press: browsers block tabs that no press opened. If the tab was blocked, GMNewgrounds opens it
on the player's next press or key. On a phone or desktop app, `url_open` opens the system browser; the player signs in
there and comes back to the game.

### newgrounds_login_cancel()
Stops waiting: the login callback gets `CANCELLED`. Ends that session (App.endSession, as Newgrounds advises) and starts
a new one. Returns false when nothing was waiting.

### newgrounds_logout(callback)
App.endSession, forgets the remembered session, starts a new guest session. `callback({ success, error })`.

## Medals

Make the medals on Newgrounds (API Tools > Medals); each has a number (its id).

| Function | Callback fields |
|---|---|
| `newgrounds_medal_list(callback, app_id = "")` | `medals: [ { id, name, description, value, difficulty, secret, unlocked, icon } ]` |
| `newgrounds_medal_unlock(medal_id, callback)` | `medal`, `medal_score` (the player's new total), `already` |
| `newgrounds_medal_get_score(callback)` | `medal_score` |
| `newgrounds_load_icon(medal_id or address, callback)` | `sprite` |

- `unlocked` is only right for a signed-in player. After signing in GMNewgrounds loads the list again by itself (if you
  had loaded it).
- Unlocking needs a signed-in player (`LOGIN_REQUIRED` otherwise) and goes encrypted. A medal the list already shows as
  unlocked answers at once with `already = true`, without a request.
- `difficulty`: 1 easy, 2 moderate, 3 challenging, 4 difficult, 5 brutal. Secret medals have no description.
- From the last list, at once: `newgrounds_medal_get(id)` (a copy or `undefined`), `newgrounds_medal_get_all()`,
  `newgrounds_medal_is_unlocked(id)`.
- `newgrounds_load_icon`: the same address gives the same sprite, kept until the game ends; don't delete it. Newgrounds'
  medal icons are **WebP**: a small WebP picture showed on every platform tested, the Android emulator and
  the iOS simulator included (runtime 2024.14.4).
  Real phones were not tried. If a picture can't be read, the error is `IMAGE`: draw your own medal picture then.

## Scoreboards

| Function | Callback fields |
|---|---|
| `newgrounds_scoreboard_list(callback)` | `scoreboards: [ { id, name } ]` |
| `newgrounds_score_post(board_id, value, tag = "", callback)` | `score: { value, formatted_value, tag, user }`, `scoreboard` |
| `newgrounds_score_get(board_id, options = {}, callback)` | `scores`, `scoreboard`, `period`, `limit`, `skip`, `social`, `user` |

- Posting needs a signed-in player and goes encrypted. `value` is cut toward zero and kept within -2147483648 to
  2147483647 (Newgrounds stores whole numbers: post milliseconds, not seconds). The board's settings on Newgrounds decide
  how `formatted_value` looks and whether lower is better.
- `tag`: up to 32 letters, digits and `_ . : -`, for separate lists on one board (levels, modes).
- `newgrounds_score_get` options: `period` (`NEWGROUNDS_PERIOD_DAY` default, `_WEEK`, `_MONTH`, `_YEAR`, `_ALL`),
  `limit` (1 to 100, default 10), `skip` (paging), `social` (only the player and friends), `tag`, `user` (a name or id:
  that player's best scores), `app_id` (another game that allows it). `newgrounds_score_get(id, callback)` works too.

## Cloud saves

Set the number of slots on Newgrounds (API Tools > Cloud Saves). A signed-in player only.

| Function | Callback fields |
|---|---|
| `newgrounds_save_list(callback)` | `slots: [ { id, size, datetime, timestamp, url, empty } ]` |
| `newgrounds_save_set(slot_id, text, callback)` | `slot` |
| `newgrounds_save_load(slot_id, callback)` | `slot`, `data` (the text), `empty` |
| `newgrounds_save_clear(slot_id, callback)` | `slot` |

Save text: `json_stringify` a struct. `newgrounds_save_load` asks for the slot and then downloads its file. Newgrounds
publishes no size limit for a slot; keep saves small. Preparing a 300 KB save took about 0.2 s
on a laptop and 5 s on a slow Linux VM, so don't save large data in the middle of play. In debug mode nothing is really written.

## Events, views, links and checks

| Function | What | Callback fields |
|---|---|---|
| `newgrounds_log_event(name, callback)` | counts an event you made in Referrals & Events | `event_name` |
| `newgrounds_log_view(callback)` | counts a view (init does it once unless `log_view: false`) | |
| `newgrounds_open_url(kind, referral_name = "")` | opens a Loader page in a new tab (Newgrounds counts the click); returns false on wrong input | |
| `newgrounds_get_url(kind, referral_name = "", callback)` | the address it leads to, not opened, not counted | `url` |
| `newgrounds_check_version(version, callback)` | is `"X.Y.Z"` still current (set it in API Tools) | `current_version`, `client_deprecated` |
| `newgrounds_check_host(host = "", callback)` | site lock: may the game run on this host (allowed hosts in API Tools) | `host`, `host_approved` |
| `newgrounds_get_datetime(callback)` | Newgrounds' clock | `datetime`, `timestamp` |
| `newgrounds_get_gateway_version(callback)` | the gateway's version | `version` |
| `newgrounds_ping(callback)` | keeps the session alive (GMNewgrounds does it after 5 quiet minutes) | `pong` |
| `newgrounds_call(component, params, secure, callback)` | any other component | `data` (as Newgrounds sent it) |

Loader kinds: `NEWGROUNDS_URL_AUTHOR`, `_MORE_GAMES`, `_NEWGROUNDS`, `_OFFICIAL`, `_REFERRAL` (needs the referral's name).

**Site lock.** `newgrounds_check_host()` asks Newgrounds whether this page's host is allowed. Decide yourself what to do
when it isn't (show a link to the game's page on Newgrounds and stop). On HTML5 the host comes from the page; in an
app it is `"<AppView>"`. A copied game can remove any check from its code: this stops simple copying only.

## Errors

| `error` | When |
|---|---|
| `NOT_INITIALIZED` | before `newgrounds_init` |
| `BAD_ARGUMENT` | wrong input (no request is sent), or Newgrounds codes 100-103 |
| `LOGIN_REQUIRED` | the call needs a signed-in player (code 110) |
| `BUSY` | a login is already waiting |
| `CANCELLED` | the player closed Passport, or `newgrounds_login_cancel` (code 111) |
| `OFFLINE` | there is no session because Newgrounds can't be reached |
| `NETWORK` | the request failed (no connection, HTTP error: `error_code` holds the HTTP status) |
| `TIMEOUT` | no answer in time (option `timeout`), or code 109 |
| `BAD_RESPONSE` | the answer couldn't be read |
| `SESSION_EXPIRED` | codes 104, 105: GMNewgrounds starts a new session |
| `INVALID_APP` | code 200: wrong app id |
| `ENCRYPTION` | code 201: key, cipher or encoder don't match API Tools |
| `INVALID_ID` | codes 202, 203: no such medal or scoreboard |
| `TOO_MANY` | codes 106-108 |
| `SERVER` | any other Newgrounds error (403, 504...) |
| `IMAGE` | a picture couldn't be loaded |
| `SHUTDOWN` | `newgrounds_shutdown` (or a new `newgrounds_init`) came first |

## Encryption

Newgrounds asks for these calls to be encrypted when encryption is on in API Tools: medal unlocks and score posts.
Everything
else goes as plain JSON over HTTPS, cloud saves too (encrypting a big one in GML would stop the game for seconds); use
`newgrounds_call(component, params, true, callback)` to encrypt a call yourself. For a secure call it turns
`{"component": ..., "parameters": {...}}` into JSON, encrypts it with AES-128-CBC (PKCS#7 padding, a new random 16-byte
IV in front of the encrypted bytes) or RC4, and writes the result as Base64 or hex, as Newgrounds' documentation and its
JavaScript library describe. The IV comes from GMNewgrounds' own generator, so your game's `random()` sequence (and
`random_set_seed`) is untouched.

## Newgrounds' rules

From Newgrounds.io's documentation:
- Don't call the API in every step: Newgrounds treats request spam like an attack and blocks the player.
  GMNewgrounds groups calls and sends one request at a time, but calling a function every step still makes a request
  every step.
- Ask whether a Passport sign-in is done no more than every 5 seconds (GMNewgrounds does exactly that).
- Never use the encryption as security, and never send sensitive information.
- At most 10 calls in one request (GMNewgrounds splits bigger groups).

Read Newgrounds' Terms of Use yourself before you publish:
https://www.newgrounds.com/wiki/help-information/terms-of-use

## Your app id and key: checklist

GMNewgrounds was tested only against a pretend gateway that follows Newgrounds' documentation (see the README). With your
own game on Newgrounds:

1. On newgrounds.com: Projects > your project > API Tools. Note the App ID and the Encryption Key, and the cipher and
   encoder (default AES-128 / Base64; "Advanced" shows them).
2. Make a medal, a scoreboard, 1-3 cloud save slots and an event called `play_start` (Referrals & Events). Add your
   hosts to the allowed list and set a version.
3. Put the values in the demo's `scripts/scr_demo_config` (or your own game; never in a public repository) and set
   `DEMO_MEDAL_ID` / `DEMO_SCOREBOARD_ID`.
4. Build for HTML5, upload it as your project's game (it can stay unpublished) and open its page on Newgrounds:
   - The demo says "signed in" at once if you are logged in to Newgrounds (the page's `ngio_session_id`).
   - Unlock medal, Post score, Save, Load, Log event, More games: each should say ok; check the medal, the score and the
     event in API Tools.
   - Sign out, then Sign in: Passport opens in a new tab.
   - The host line should say "allowed".
5. Run the same build from your own computer (`localhost`): Sign in must open Passport; the host line shows whether
   localhost is allowed.
6. Desktop (Windows/macOS/Linux) and phone builds: Sign in opens the system browser; come back to the game and wait up
   to 5 seconds. Medal icons (WebP) should show there too; they did in the tests.
7. If secure calls fail with `ENCRYPTION`: check `cipher` / `encoder` against API Tools. GMNewgrounds reads the key as
   Base64 for both AES and RC4 (as Newgrounds' JavaScript library does for AES); RC4 with a real key is not tried.
8. Tell us what differed from this guide.
