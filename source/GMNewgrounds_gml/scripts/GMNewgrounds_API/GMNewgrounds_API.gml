// GMNewgrounds: the Newgrounds.io API (gateway v3) for GameMaker, in GML. HTML5 first; the same code runs on
// Windows, macOS, Linux, Android and iOS. Every function starts with newgrounds_. Guide: docs/GUIDE.md.
//
// - Every function that takes a callback calls it exactly once, never during the call itself (always in a later
//   step), also when it fails. The callback gets one struct: success, error ("" or one of the codes below),
//   error_code (Newgrounds' number, or 0), message, and the function's own fields (always there, empty on failure).
// - Calls made in the same step travel together (up to 10 in one request), one request at a time.
// - Answers arrive through a hidden persistent instance (__obj_newgrounds) that GMNewgrounds makes itself.
//   Don't destroy it (instance_destroy(all) does); GMNewgrounds makes a new one, but answers on their way are lost.

#macro NEWGROUNDS_VERSION "1.0.0"
#macro NEWGROUNDS_GATEWAY "https://www.newgrounds.io/gateway_v3.php"

// newgrounds_get_status()
#macro NEWGROUNDS_STATUS_OFF 0          // not started (or shut down)
#macro NEWGROUNDS_STATUS_STARTING 1     // asking for a session
#macro NEWGROUNDS_STATUS_GUEST 2        // a session, nobody signed in
#macro NEWGROUNDS_STATUS_WAITING 3      // Passport is open, waiting for the player
#macro NEWGROUNDS_STATUS_SIGNED_IN 4    // a player is signed in
#macro NEWGROUNDS_STATUS_OFFLINE 5      // Newgrounds couldn't be reached: tries again by itself

// scoreboard periods
#macro NEWGROUNDS_PERIOD_DAY "D"
#macro NEWGROUNDS_PERIOD_WEEK "W"
#macro NEWGROUNDS_PERIOD_MONTH "M"
#macro NEWGROUNDS_PERIOD_YEAR "Y"
#macro NEWGROUNDS_PERIOD_ALL "A"

// newgrounds_open_url / newgrounds_get_url
#macro NEWGROUNDS_URL_AUTHOR "Loader.loadAuthorUrl"
#macro NEWGROUNDS_URL_MORE_GAMES "Loader.loadMoreGames"
#macro NEWGROUNDS_URL_NEWGROUNDS "Loader.loadNewgrounds"
#macro NEWGROUNDS_URL_OFFICIAL "Loader.loadOfficialUrl"
#macro NEWGROUNDS_URL_REFERRAL "Loader.loadReferral"

// error codes (the callback's error field)
#macro NEWGROUNDS_ERROR_NOT_INITIALIZED "NOT_INITIALIZED"
#macro NEWGROUNDS_ERROR_BAD_ARGUMENT "BAD_ARGUMENT"
#macro NEWGROUNDS_ERROR_LOGIN_REQUIRED "LOGIN_REQUIRED"
#macro NEWGROUNDS_ERROR_BUSY "BUSY"
#macro NEWGROUNDS_ERROR_CANCELLED "CANCELLED"
#macro NEWGROUNDS_ERROR_OFFLINE "OFFLINE"
#macro NEWGROUNDS_ERROR_NETWORK "NETWORK"
#macro NEWGROUNDS_ERROR_TIMEOUT "TIMEOUT"
#macro NEWGROUNDS_ERROR_BAD_RESPONSE "BAD_RESPONSE"
#macro NEWGROUNDS_ERROR_SESSION_EXPIRED "SESSION_EXPIRED"
#macro NEWGROUNDS_ERROR_INVALID_APP "INVALID_APP"
#macro NEWGROUNDS_ERROR_ENCRYPTION "ENCRYPTION"
#macro NEWGROUNDS_ERROR_INVALID_ID "INVALID_ID"
#macro NEWGROUNDS_ERROR_TOO_MANY "TOO_MANY"
#macro NEWGROUNDS_ERROR_SERVER "SERVER"
#macro NEWGROUNDS_ERROR_IMAGE "IMAGE"
#macro NEWGROUNDS_ERROR_SHUTDOWN "SHUTDOWN"

// ---------------------------------------------------------------------------------------------------------------
// Start, stop, state

/// Starts GMNewgrounds. _app_id and _key come from your project's API Tools page on Newgrounds (App ID and the
/// Base64 encryption key; leave the key "" when encryption is off there). _options (all optional):
///   cipher "aes" (default with a key) | "rc4" | "none";  encoder "base64" (default) | "hex"   (match API Tools)
///   on_event function(_e)   _e.type: "ready", "signed_in", "signed_out", "session_lost", "offline", "medal_unlocked"
///   log_view true           counts one view (App.logView) once the session is there
///   remember true           keeps a "remember me" session between runs (Passport's checkbox decides)
///   debug false             Newgrounds' debug mode: answers carry more, and nothing is really saved
///   host ""                 the host name sent with logView, events and the site check (found by itself)
///   gateway                 another gateway address (tests)
///   timeout 20              seconds before a request counts as lost
///   open_url function(_url) opens Passport and the Loader pages your own way (default: a new browser tab)
/// Returns false (with the reason in newgrounds_get_last_error()) when the arguments are wrong.
function newgrounds_init(_app_id, _key = "", _options = {}) {
    var _s = __newgrounds();
    if (_s.initialized) newgrounds_shutdown();
    _s.last_error = "";
    if (!is_string(_app_id) || _app_id == "") return __newgrounds_refuse("newgrounds_init: the app id must be text");
    if (!is_string(_key)) return __newgrounds_refuse("newgrounds_init: the key must be text");
    if (!is_struct(_options)) _options = {};
    var _cipher = string_lower(string(_options[$ "cipher"] ?? (_key == "" ? "none" : "aes")));
    var _encoder = string_lower(string(_options[$ "encoder"] ?? "base64"));
    if (_cipher != "aes" && _cipher != "rc4" && _cipher != "none") return __newgrounds_refuse("newgrounds_init: cipher must be aes, rc4 or none");
    if (_encoder != "base64" && _encoder != "hex") return __newgrounds_refuse("newgrounds_init: encoder must be base64 or hex");
    var _key_bytes = [];
    if (_cipher != "none") {
        _key_bytes = __newgrounds_unbase64(_key);
        if (_key_bytes == undefined || array_length(_key_bytes) == 0) return __newgrounds_refuse("newgrounds_init: the key is not Base64 (copy it from API Tools)");
        if (_cipher == "aes" && array_length(_key_bytes) != 16) return __newgrounds_refuse("newgrounds_init: an AES-128 key is 16 bytes (24 Base64 letters); this one is " + string(array_length(_key_bytes)));
    }
    var _on_event = _options[$ "on_event"];
    var _open = _options[$ "open_url"];
    _s.app_id = _app_id;
    _s.key = _key_bytes;
    _s.cipher = _cipher;
    _s.encoder = _encoder;
    _s.on_event = __newgrounds_callable(_on_event) ? _on_event : undefined;
    _s.open_url = __newgrounds_callable(_open) ? _open : undefined;
    _s.debug = bool(_options[$ "debug"] ?? false);
    _s.remember = bool(_options[$ "remember"] ?? true);
    _s.gateway = string(_options[$ "gateway"] ?? NEWGROUNDS_GATEWAY);
    _s.timeout = clamp(real(_options[$ "timeout"] ?? 20), 2, 120) * 1000;
    _s.host = string(_options[$ "host"] ?? "");
    if (_s.host == "") _s.host = __newgrounds_find_host();
    _s.log_view = bool(_options[$ "log_view"] ?? true);
    _s.view_logged = false;
    _s.initialized = true;
    _s.status = NEWGROUNDS_STATUS_STARTING;
    _s.session = undefined;
    _s.medals = [];
    _s.medal_score = 0;
    _s.retry_at = 0;
    _s.retry_wait = 5000;
    _s.generation++;
    _s.last_activity = current_time;
    __newgrounds_object();
    // Which session: the one Newgrounds gives the page, else a remembered one, else a new one.
    var _sid = "";
    if (os_browser != browser_not_a_browser) _sid = __newgrounds_js_param("ngio_session_id");
    if (_sid == "" && _s.remember) _sid = __newgrounds_load_remembered();
    if (_sid != "") __newgrounds_check_existing(_sid); else __newgrounds_start_session(false);
    return true;
}

/// Stops GMNewgrounds. Callbacks still waiting get error SHUTDOWN (in the next step). Doesn't sign the player out.
function newgrounds_shutdown() {
    var _s = __newgrounds();
    if (!_s.initialized) return false;
    _s.initialized = false;
    _s.generation++;
    var _calls = _s.queue;
    _s.queue = [];
    if (_s.inflight != undefined) {
        for (var i = 0; i < array_length(_s.inflight.calls); i++) array_push(_calls, _s.inflight.calls[i]);
        _s.inflight = undefined;
    }
    for (var i = 0; i < array_length(_calls); i++) __newgrounds_fail_call(_calls[i], NEWGROUNDS_ERROR_SHUTDOWN, 0, "GMNewgrounds was shut down");
    var _keys = variable_struct_get_names(_s.downloads);
    for (var i = 0; i < array_length(_keys); i++) {
        var _d = _s.downloads[$ _keys[i]];
        __newgrounds_deliver(_d.cb, _d.empty, NEWGROUNDS_ERROR_SHUTDOWN, 0, "GMNewgrounds was shut down");
    }
    _s.downloads = {};
    if (_s.login != undefined) {
        __newgrounds_deliver(_s.login.cb, { user: undefined }, NEWGROUNDS_ERROR_SHUTDOWN, 0, "GMNewgrounds was shut down");
        _s.login = undefined;
    }
    _s.status = NEWGROUNDS_STATUS_OFF;
    _s.session = undefined;
    return true;
}

function newgrounds_is_initialized() { return __newgrounds().initialized; }

/// NEWGROUNDS_STATUS_*
function newgrounds_get_status() { return __newgrounds().status; }

/// True once there is a session (signed in or not).
function newgrounds_is_ready() {
    var _st = __newgrounds().status;
    return _st == NEWGROUNDS_STATUS_GUEST || _st == NEWGROUNDS_STATUS_WAITING || _st == NEWGROUNDS_STATUS_SIGNED_IN;
}

function newgrounds_is_signed_in() { return __newgrounds().status == NEWGROUNDS_STATUS_SIGNED_IN; }

/// The signed-in player { id, name, supporter, url, icons: { small, medium, large } }, or undefined.
function newgrounds_get_user() {
    var _s = __newgrounds();
    if (_s.session == undefined || _s.session.user == undefined) return undefined;
    var _u = _s.session.user;
    return { id: _u.id, name: _u.name, supporter: _u.supporter, url: _u.url, icons: { small: _u.icons.small, medium: _u.icons.medium, large: _u.icons.large } };
}

function newgrounds_get_session_id() {
    var _s = __newgrounds();
    return _s.session == undefined ? "" : _s.session.id;
}

/// The host name GMNewgrounds sends (the page's host on HTML5, "<AppView>" in an app).
function newgrounds_get_host() { return __newgrounds().host; }

/// True when the game runs on Newgrounds' own servers (HTML5 only).
function newgrounds_host_is_newgrounds() {
    var _h = string_lower(__newgrounds().host);
    var _ends = ["newgrounds.com", "ungrounded.net", "ngfiles.com"];
    for (var i = 0; i < array_length(_ends); i++) {
        var _e = _ends[i];
        if (_h == _e) return true;
        var _n = string_length(_h) - string_length(_e);
        if (_n > 0 && string_copy(_h, _n, string_length(_e) + 1) == "." + _e) return true;
    }
    return false;
}

/// Why the last newgrounds_ function returned false.
function newgrounds_get_last_error() { return __newgrounds().last_error; }

// ---------------------------------------------------------------------------------------------------------------
// Signing in with Newgrounds Passport

/// Opens Passport (a new browser tab) and waits until the player signs in or closes it. On HTML5 call it from a
/// button press: browsers block windows opened without one (if blocked, it opens on the next press or key).
/// _callback({ success, error, user }). Already signed in: success at once. error CANCELLED when the player
/// says no or newgrounds_login_cancel() is called; TIMEOUT after 10 minutes.
function newgrounds_login(_callback = undefined) {
    var _s = __newgrounds(), _empty = { user: undefined };
    if (!_s.initialized) return __newgrounds_deliver(_callback, _empty, NEWGROUNDS_ERROR_NOT_INITIALIZED, 0, "call newgrounds_init first");
    if (_s.login != undefined) return __newgrounds_deliver(_callback, _empty, NEWGROUNDS_ERROR_BUSY, 0, "a sign-in is already waiting");
    if (_s.status == NEWGROUNDS_STATUS_SIGNED_IN) {
        __newgrounds_deliver_ok(_callback, { user: newgrounds_get_user() });
        return true;
    }
    _s.login = { cb: _callback, started: current_time, next_check: 0, opened: false, checking: false };
    if (_s.status == NEWGROUNDS_STATUS_GUEST && _s.session != undefined && _s.session.passport_url != "") {
        __newgrounds_open_passport();
    } else if (_s.status != NEWGROUNDS_STATUS_STARTING) {
        __newgrounds_start_session(true);   // no usable session: a new one, then Passport
    }
    return true;
}

/// Stops waiting for Passport: the login callback gets CANCELLED. Ends that session and starts a new one.
function newgrounds_login_cancel() {
    var _s = __newgrounds();
    if (!_s.initialized || _s.login == undefined) return false;
    var _l = _s.login;
    _s.login = undefined;
    __newgrounds_deliver(_l.cb, { user: undefined }, NEWGROUNDS_ERROR_CANCELLED, 0, "sign-in cancelled");
    if (_s.session != undefined) __newgrounds_internal("App.endSession", {}, false, undefined);
    __newgrounds_start_session(true);
    return true;
}

/// Signs the player out (App.endSession), forgets a remembered session and starts a new guest session.
/// _callback({ success, error }).
function newgrounds_logout(_callback = undefined) {
    var _s = __newgrounds();
    if (!_s.initialized) return __newgrounds_deliver(_callback, {}, NEWGROUNDS_ERROR_NOT_INITIALIZED, 0, "call newgrounds_init first");
    if (_s.login != undefined) newgrounds_login_cancel();
    var _was = _s.status == NEWGROUNDS_STATUS_SIGNED_IN;
    __newgrounds_forget_remembered();
    if (_s.session == undefined) {
        __newgrounds_deliver_ok(_callback, {});
        return true;
    }
    __newgrounds_queue({ component: "App.endSession", params: {}, secure: false, session: true, user: false, cb: _callback, empty: {},
        done: function(_d, _c) {
            __newgrounds_after_logout(_c.was);
            return {};
        }, failed: function(_c) { __newgrounds_after_logout(_c.was); }, was: _was });
    return true;
}

/// The Passport address of the current session ("" when signed in or none yet), for games that show it themselves.
function newgrounds_get_passport_url() {
    var _s = __newgrounds();
    return _s.session == undefined ? "" : _s.session.passport_url;
}

// ---------------------------------------------------------------------------------------------------------------
// Medals

/// All medals of the game. _callback({ success, error, medals: [ { id, name, description, value, difficulty,
/// secret, unlocked, icon } ] }). unlocked is right only for a signed-in player. Keeps a copy for newgrounds_medal_get.
function newgrounds_medal_list(_callback = undefined, _app_id = "") {
    var _p = {};
    if (_app_id != "") _p.app_id = string(_app_id);
    return __newgrounds_queue({ component: "Medal.getList", params: _p, secure: false, session: false, user: false, cb: _callback,
        empty: { medals: [] }, done: function(_d, _c) {
            var _list = __newgrounds_list(_d[$ "medals"], __newgrounds_medal);
            if (_c.params[$ "app_id"] == undefined) __newgrounds().medals = _list;
            return { medals: __newgrounds_copy_medals(_list) };
        } });
}

/// Unlocks a medal (a signed-in player only). _callback({ success, error, medal, medal_score, already }).
/// A medal the cached list already shows as unlocked answers at once (already = true) without asking the server.
function newgrounds_medal_unlock(_medal_id, _callback = undefined) {
    var _empty = { medal: undefined, medal_score: 0, already: false };
    if (!is_numeric(_medal_id) || _medal_id != floor(_medal_id) || _medal_id < 1) return __newgrounds_bad(_callback, _empty, "medal id must be a whole number above 0");
    var _s = __newgrounds();
    if (_s.initialized && _s.status == NEWGROUNDS_STATUS_SIGNED_IN) {
        var _m = __newgrounds_find_medal(_medal_id);
        if (_m != undefined && _m.unlocked) {
            __newgrounds_deliver_ok(_callback, { medal: __newgrounds_copy_medal(_m), medal_score: _s.medal_score, already: true });
            return true;
        }
    }
    return __newgrounds_queue({ component: "Medal.unlock", params: { id: _medal_id }, secure: true, session: true, user: true, cb: _callback,
        empty: _empty, done: function(_d, _c) {
            var _s = __newgrounds(), _m = __newgrounds_medal(_d[$ "medal"]);
            _s.medal_score = __newgrounds_int(_d[$ "medal_score"], _s.medal_score);
            var _known = __newgrounds_find_medal(_m.id);
            if (_known != undefined) _known.unlocked = true; else array_push(_s.medals, _m);
            _m.unlocked = true;
            __newgrounds_event({ type: "medal_unlocked", medal: __newgrounds_copy_medal(_m), medal_score: _s.medal_score });
            return { medal: __newgrounds_copy_medal(_m), medal_score: _s.medal_score, already: false };
        } });
}

/// The player's medal points. _callback({ success, error, medal_score }).
function newgrounds_medal_get_score(_callback = undefined) {
    return __newgrounds_queue({ component: "Medal.getMedalScore", params: {}, secure: false, session: true, user: true, cb: _callback,
        empty: { medal_score: 0 }, done: function(_d, _c) {
            var _s = __newgrounds();
            _s.medal_score = __newgrounds_int(_d[$ "medal_score"], 0);
            return { medal_score: _s.medal_score };
        } });
}

/// A medal from the last newgrounds_medal_list (a copy), or undefined.
function newgrounds_medal_get(_medal_id) {
    var _m = __newgrounds_find_medal(_medal_id);
    return _m == undefined ? undefined : __newgrounds_copy_medal(_m);
}

/// Copies of all medals from the last newgrounds_medal_list.
function newgrounds_medal_get_all() { return __newgrounds_copy_medals(__newgrounds().medals); }

function newgrounds_medal_is_unlocked(_medal_id) {
    var _m = __newgrounds_find_medal(_medal_id);
    return _m != undefined && _m.unlocked;
}

/// Loads a picture (a medal's icon, a player's icon) as a sprite. _what: a medal id or a picture address.
/// _callback({ success, error, sprite }). The same address gives the same sprite (kept until shutdown; don't
/// delete it). Newgrounds' medal icons are WebP: browsers show them, the desktop and phone runners may not (error IMAGE).
function newgrounds_load_icon(_what, _callback = undefined) {
    var _s = __newgrounds(), _empty = { sprite: -1 };
    var _url = "";
    if (is_numeric(_what)) {
        var _m = __newgrounds_find_medal(_what);
        if (_m == undefined) return __newgrounds_deliver(_callback, _empty, NEWGROUNDS_ERROR_INVALID_ID, 0, "no such medal in the list: call newgrounds_medal_list first");
        _url = _m.icon;
    } else if (is_string(_what)) {
        _url = _what;
    }
    if (_url == "" || (string_pos("http://", _url) != 1 && string_pos("https://", _url) != 1 && string_pos("//", _url) != 1))
        return __newgrounds_bad(_callback, _empty, "not a picture address");
    if (string_pos("//", _url) == 1) _url = "https:" + _url;
    var _known = _s.icons[$ _url];
    if (_known != undefined && _known.sprite >= 0 && _known.ready) {
        __newgrounds_deliver_ok(_callback, { sprite: _known.sprite });
        return true;
    }
    if (_known != undefined && !_known.ready) {
        array_push(_known.waiting, _callback);
        return true;
    }
    __newgrounds_object();
    var _spr = sprite_add(_url, 1, false, false, 0, 0);
    if (_spr < 0) return __newgrounds_deliver(_callback, _empty, NEWGROUNDS_ERROR_IMAGE, 0, "the picture could not be loaded");
    _s.icons[$ _url] = { sprite: _spr, ready: false, waiting: [_callback], started: current_time };
    return true;
}

// ---------------------------------------------------------------------------------------------------------------
// Scoreboards

/// All scoreboards. _callback({ success, error, scoreboards: [ { id, name } ] }).
function newgrounds_scoreboard_list(_callback = undefined) {
    return __newgrounds_queue({ component: "ScoreBoard.getBoards", params: {}, secure: false, session: false, user: false, cb: _callback,
        empty: { scoreboards: [] }, done: function(_d, _c) { return { scoreboards: __newgrounds_list(_d[$ "scoreboards"], __newgrounds_board) }; } });
}

/// Posts a score (a signed-in player only). _value: a whole number (cut toward zero, kept in -2147483648..2147483647).
/// _tag: "" or up to 32 letters, digits, _ . : -  _callback({ success, error, score, scoreboard }).
function newgrounds_score_post(_board_id, _value, _tag = "", _callback = undefined) {
    var _empty = { score: undefined, scoreboard: undefined };
    if (!is_numeric(_board_id) || _board_id != floor(_board_id) || _board_id < 1) return __newgrounds_bad(_callback, _empty, "scoreboard id must be a whole number above 0");
    if (!is_numeric(_value) || is_nan(_value) || is_infinity(_value)) return __newgrounds_bad(_callback, _empty, "the score must be a number");
    if (!is_string(_tag) || string_length(_tag) > 32) return __newgrounds_bad(_callback, _empty, "the tag must be text of 32 letters at most");
    var _v = _value < 0 ? -floor(-_value) : floor(_value);
    _v = clamp(_v, -2147483648, 2147483647);
    var _p = { id: _board_id, value: _v };
    if (_tag != "") _p.tag = _tag;
    return __newgrounds_queue({ component: "ScoreBoard.postScore", params: _p, secure: true, session: true, user: true, cb: _callback,
        empty: _empty, done: function(_d, _c) { return { score: __newgrounds_score(__newgrounds_score_field(_d)), scoreboard: __newgrounds_board(_d[$ "scoreboard"]) }; } });
}

/// Reads scores. _options (all optional): period (NEWGROUNDS_PERIOD_*, default day), limit (1-100, default 10),
/// skip (0), social (false: only the player and friends), tag (""), user (a name or id: that player's best),
/// app_id (another game that allows it).
/// _callback({ success, error, scores: [ { value, formatted_value, tag, user } ], scoreboard, period, limit, skip, social, user }).
function newgrounds_score_get(_board_id, _options = {}, _callback = undefined) {
    if (__newgrounds_callable(_options) && _callback == undefined) { _callback = _options; _options = {}; }
    var _empty = { scores: [], scoreboard: undefined, period: "", limit: 0, skip: 0, social: false, user: undefined };
    if (!is_numeric(_board_id) || _board_id != floor(_board_id) || _board_id < 1) return __newgrounds_bad(_callback, _empty, "scoreboard id must be a whole number above 0");
    if (!is_struct(_options)) return __newgrounds_bad(_callback, _empty, "the options must be a struct");
    var _p = { id: _board_id };
    var _period = string_upper(string(_options[$ "period"] ?? "D"));
    if (_period != "D" && _period != "W" && _period != "M" && _period != "Y" && _period != "A") return __newgrounds_bad(_callback, _empty, "period must be one of NEWGROUNDS_PERIOD_*");
    _p.period = _period;
    var _limit = _options[$ "limit"] ?? 10, _skip = _options[$ "skip"] ?? 0;
    if (!is_numeric(_limit) || !is_numeric(_skip)) return __newgrounds_bad(_callback, _empty, "limit and skip must be numbers");
    _p.limit = clamp(floor(_limit), 1, 100);
    _p.skip = max(0, floor(_skip));
    if (bool(_options[$ "social"] ?? false)) _p.social = true;
    var _tag = _options[$ "tag"] ?? "";
    if (_tag != "") _p.tag = string(_tag);
    var _user = _options[$ "user"];
    if (_user != undefined && _user != "") _p.user = is_numeric(_user) ? _user : string(_user);
    var _app = _options[$ "app_id"] ?? "";
    if (_app != "") _p.app_id = string(_app);
    return __newgrounds_queue({ component: "ScoreBoard.getScores", params: _p, secure: false, session: false, user: false, cb: _callback,
        empty: _empty, done: function(_d, _c) {
            var _u = _d[$ "user"];
            return { scores: __newgrounds_list(_d[$ "scores"], __newgrounds_score), scoreboard: __newgrounds_board(_d[$ "scoreboard"]),
                period: string(_d[$ "period"] ?? _c.params.period), limit: __newgrounds_int(_d[$ "limit"], _c.params.limit),
                skip: __newgrounds_int(_d[$ "skip"], _c.params.skip), social: bool(_d[$ "social"] ?? false),
                user: is_struct(_u) ? __newgrounds_user(_u) : undefined };
        } });
}

// ---------------------------------------------------------------------------------------------------------------
// Cloud saves (a signed-in player only)

/// All save slots. _callback({ success, error, slots: [ { id, size, datetime, timestamp, url, empty } ] }).
function newgrounds_save_list(_callback = undefined) {
    return __newgrounds_queue({ component: "CloudSave.loadSlots", params: {}, secure: false, session: true, user: true, cb: _callback,
        empty: { slots: [] }, done: function(_d, _c) { return { slots: __newgrounds_list(_d[$ "slots"], __newgrounds_slot) }; } });
}

/// Saves text in a slot (replaces what was there). _callback({ success, error, slot }).
function newgrounds_save_set(_slot_id, _data, _callback = undefined) {
    var _empty = { slot: undefined };
    if (!is_numeric(_slot_id) || _slot_id != floor(_slot_id) || _slot_id < 1) return __newgrounds_bad(_callback, _empty, "slot id must be a whole number above 0");
    if (!is_string(_data)) return __newgrounds_bad(_callback, _empty, "save data must be text (json_stringify a struct)");
    // not encrypted: Newgrounds asks for that only on medals and scores, and encrypting a big save in GML stops the game
    // (300 KB: 1.7 s on a laptop, 6 to 35 s on a Linux VM)
    return __newgrounds_queue({ component: "CloudSave.setData", params: { id: _slot_id, data: _data }, secure: false, session: true, user: true, cb: _callback,
        empty: _empty, done: function(_d, _c) { return { slot: __newgrounds_slot(_d[$ "slot"]) }; } });
}

/// Loads a slot's text: asks for the slot, then downloads it. _callback({ success, error, slot, data, empty }).
/// An empty slot: success with empty = true and data "".
function newgrounds_save_load(_slot_id, _callback = undefined) {
    var _empty = { slot: undefined, data: "", empty: true };
    if (!is_numeric(_slot_id) || _slot_id != floor(_slot_id) || _slot_id < 1) return __newgrounds_bad(_callback, _empty, "slot id must be a whole number above 0");
    return __newgrounds_queue({ component: "CloudSave.loadSlot", params: { id: _slot_id }, secure: false, session: true, user: true, cb: _callback,
        empty: _empty, later: true, done: function(_d, _c) {
            var _slot = __newgrounds_slot(_d[$ "slot"]);
            if (_slot.url == "") {
                __newgrounds_deliver_ok(_c.cb, { slot: _slot, data: "", empty: true });
                return undefined;
            }
            __newgrounds_download(_slot.url, _c.cb, _c.empty, _slot);
            return undefined;
        } });
}

/// Empties a slot. _callback({ success, error, slot }).
function newgrounds_save_clear(_slot_id, _callback = undefined) {
    var _empty = { slot: undefined };
    if (!is_numeric(_slot_id) || _slot_id != floor(_slot_id) || _slot_id < 1) return __newgrounds_bad(_callback, _empty, "slot id must be a whole number above 0");
    return __newgrounds_queue({ component: "CloudSave.clearSlot", params: { id: _slot_id }, secure: false, session: true, user: true, cb: _callback,
        empty: _empty, done: function(_d, _c) { return { slot: __newgrounds_slot(_d[$ "slot"]) }; } });
}

// ---------------------------------------------------------------------------------------------------------------
// Events, views, links, checks

/// Counts an event you made in Referrals & Events. _callback({ success, error, event_name }).
function newgrounds_log_event(_event_name, _callback = undefined) {
    var _empty = { event_name: "" };
    if (!is_string(_event_name) || _event_name == "") return __newgrounds_bad(_callback, _empty, "the event name must be text");
    return __newgrounds_queue({ component: "Event.logEvent", params: { event_name: _event_name, host: __newgrounds().host }, secure: false, session: false, user: false,
        cb: _callback, empty: _empty, done: function(_d, _c) { return { event_name: string(_d[$ "event_name"] ?? _c.params.event_name) }; } });
}

/// Counts a view (App.logView). newgrounds_init does it once by itself unless log_view is false.
function newgrounds_log_view(_callback = undefined) {
    __newgrounds().view_logged = true;
    return __newgrounds_queue({ component: "App.logView", params: { host: __newgrounds().host }, secure: false, session: false, user: false,
        cb: _callback, empty: {}, done: function(_d, _c) { return {}; } });
}

/// Opens one of the Loader pages in a new tab: NEWGROUNDS_URL_AUTHOR, _MORE_GAMES, _NEWGROUNDS, _OFFICIAL, or
/// _REFERRAL with _referral_name. Newgrounds counts the click and sends the player on. Returns false on wrong input.
function newgrounds_open_url(_kind, _referral_name = "") {
    var _s = __newgrounds();
    var _p = __newgrounds_loader_params(_kind, _referral_name);
    if (_p == undefined) return false;
    if (!_s.initialized) return __newgrounds_refuse("newgrounds_open_url: call newgrounds_init first");
    var _req = { app_id: _s.app_id, execute: { component: _kind, parameters: _p } };
    if (_s.session != undefined) _req.session_id = _s.session.id;
    __newgrounds_open(_s.gateway + "?request=" + __newgrounds_urlencode(json_stringify(_req)));
    return true;
}

/// The address a Loader page leads to, without opening it. _callback({ success, error, url }).
function newgrounds_get_url(_kind, _referral_name = "", _callback = undefined) {
    if (__newgrounds_callable(_referral_name) && _callback == undefined) { _callback = _referral_name; _referral_name = ""; }
    var _p = __newgrounds_loader_params(_kind, _referral_name);
    if (_p == undefined) return __newgrounds_bad(_callback, { url: "" }, __newgrounds().last_error);
    _p.redirect = false;
    _p.log_stat = false;
    return __newgrounds_queue({ component: _kind, params: _p, secure: false, session: false, user: false, cb: _callback,
        empty: { url: "" }, done: function(_d, _c) { return { url: string(_d[$ "url"] ?? "") }; } });
}

/// Is this version still current? _version: "X.Y.Z". _callback({ success, error, current_version, client_deprecated }).
function newgrounds_check_version(_version, _callback = undefined) {
    var _empty = { current_version: "", client_deprecated: false };
    if (!is_string(_version) || _version == "") return __newgrounds_bad(_callback, _empty, "the version must be text such as \"1.0.2\"");
    return __newgrounds_queue({ component: "App.getCurrentVersion", params: { version: _version }, secure: false, session: false, user: false,
        cb: _callback, empty: _empty, done: function(_d, _c) {
            return { current_version: string(_d[$ "current_version"] ?? ""), client_deprecated: bool(_d[$ "client_deprecated"] ?? false) };
        } });
}

/// Site lock: may the game run on this host? (Set the allowed hosts in API Tools.) _host: "" for this page's host.
/// _callback({ success, error, host, host_approved }). newgrounds_check_host(_callback) works too.
function newgrounds_check_host(_host = "", _callback = undefined) {
    if (__newgrounds_callable(_host) && _callback == undefined) { _callback = _host; _host = ""; }
    if (!is_string(_host)) return __newgrounds_bad(_callback, { host: "", host_approved: false }, "the host must be text");
    var _h = _host == "" ? __newgrounds().host : _host;
    return __newgrounds_queue({ component: "App.getHostLicense", params: { host: _h }, secure: false, session: false, user: false,
        cb: _callback, empty: { host: _h, host_approved: false }, done: function(_d, _c) {
            return { host: _c.params.host, host_approved: bool(_d[$ "host_approved"] ?? false) };
        } });
}

/// Newgrounds' clock. _callback({ success, error, datetime, timestamp }).
function newgrounds_get_datetime(_callback = undefined) {
    return __newgrounds_queue({ component: "Gateway.getDatetime", params: {}, secure: false, session: false, user: false, cb: _callback,
        empty: { datetime: "", timestamp: 0 }, done: function(_d, _c) {
            return { datetime: string(_d[$ "datetime"] ?? ""), timestamp: __newgrounds_int(_d[$ "timestamp"], 0) };
        } });
}

/// The gateway's version. _callback({ success, error, version }).
function newgrounds_get_gateway_version(_callback = undefined) {
    return __newgrounds_queue({ component: "Gateway.getVersion", params: {}, secure: false, session: false, user: false, cb: _callback,
        empty: { version: "" }, done: function(_d, _c) { return { version: string(_d[$ "version"] ?? "") }; } });
}

/// Gateway.ping (keeps the session alive; GMNewgrounds already does it every 5 minutes). _callback({ success, error, pong }).
function newgrounds_ping(_callback = undefined) {
    return __newgrounds_queue({ component: "Gateway.ping", params: {}, secure: false, session: false, user: false, cb: _callback,
        empty: { pong: "" }, done: function(_d, _c) { return { pong: string(_d[$ "pong"] ?? "") }; } });
}

/// Any component, for what has no function of its own. _params: a struct. _secure: encrypt it.
/// _callback({ success, error, data }) with data the component's answer as Newgrounds sent it.
function newgrounds_call(_component, _params = {}, _secure = false, _callback = undefined) {
    var _empty = { data: undefined };
    if (!is_string(_component) || string_pos(".", _component) < 2) return __newgrounds_bad(_callback, _empty, "component must be text such as \"Gateway.ping\"");
    if (!is_struct(_params)) return __newgrounds_bad(_callback, _empty, "params must be a struct");
    return __newgrounds_queue({ component: _component, params: _params, secure: bool(_secure), session: false, user: false, cb: _callback,
        empty: _empty, done: function(_d, _c) { return { data: _d }; } });
}

// ---------------------------------------------------------------------------------------------------------------
// Inside (names with two underscores are not for games)

function __newgrounds() {
    static _s = {
        initialized: false, app_id: "", key: [], cipher: "none", encoder: "base64", gateway: NEWGROUNDS_GATEWAY, debug: false, remember: true,
        timeout: 20000, host: "", log_view: true, view_logged: false, on_event: undefined, open_url: undefined,
        status: NEWGROUNDS_STATUS_OFF, session: undefined, queue: [], inflight: undefined, bodies: [], deliveries: [], downloads: {}, icons: {},
        medals: [], medal_score: 0, login: undefined, last_activity: 0, retry_at: 0, retry_wait: 5000, last_error: "", generation: 0,
        requests: 0, starting: false, instance: noone
    };
    return _s;
}

function __newgrounds_refuse(_why) {
    __newgrounds().last_error = _why;
    show_debug_message("[GMNewgrounds] " + _why);
    return false;
}

/// The hidden instance that receives answers (made when needed, kept across rooms).
function __newgrounds_object() {
    var _s = __newgrounds();
    if (!instance_exists(_s.instance)) {
        if (instance_number(__obj_newgrounds) > 0) _s.instance = instance_find(__obj_newgrounds, 0);
        else _s.instance = instance_create_depth(0, 0, 0, __obj_newgrounds);
    }
    return _s.instance;
}

/// A callback for a later step. Always returns false (for "return __newgrounds_deliver(...)" on failures).
function __newgrounds_deliver(_cb, _fields, _error, _code, _message) {
    // set by name with dots: fields such as "score" can't be copied by text on HTML5
    var _r = is_struct(_fields) ? _fields : {};
    _r.success = _error == "";
    _r.error = _error;
    _r.error_code = _code;
    _r.message = _message;
    if (_error != "") show_debug_message("[GMNewgrounds] " + _error + (_message != "" ? ": " + _message : ""));
    if (__newgrounds_callable(_cb)) {
        array_push(__newgrounds().deliveries, { cb: _cb, r: _r });
        __newgrounds_object();
    }
    return false;
}

function __newgrounds_deliver_ok(_cb, _fields) { __newgrounds_deliver(_cb, _fields, "", 0, ""); }

function __newgrounds_bad(_cb, _empty, _why) {
    __newgrounds().last_error = _why;
    return __newgrounds_deliver(_cb, _empty, NEWGROUNDS_ERROR_BAD_ARGUMENT, 0, _why);
}

function __newgrounds_event(_e) {
    var _s = __newgrounds();
    show_debug_message("[GMNewgrounds] event " + _e.type);
    if (_s.on_event != undefined) array_push(_s.deliveries, { cb: _s.on_event, r: _e });
}

/// Puts a call in line. Returns true when it was taken (its callback will run), false when refused at once
/// (the callback still runs, with the error).
function __newgrounds_queue(_c) {
    var _s = __newgrounds();
    if (!_s.initialized) return __newgrounds_deliver(_c.cb, _c.empty, NEWGROUNDS_ERROR_NOT_INITIALIZED, 0, "call newgrounds_init first");
    if (_c.cb != undefined && !__newgrounds_callable(_c.cb)) {
        show_debug_message("[GMNewgrounds] " + _c.component + ": the callback is not a function; ignored");
        _c.cb = undefined;
    }
    _c.generation = _s.generation;
    if (!variable_struct_exists(_c, "failed")) _c.failed = undefined;
    if (!variable_struct_exists(_c, "later")) _c.later = false;
    array_push(_s.queue, _c);
    __newgrounds_object();
    return true;
}

/// A call GMNewgrounds makes for itself.
function __newgrounds_internal(_component, _params, _session, _done, _failed = undefined) {
    var _s = __newgrounds();
    // bound to GMNewgrounds' own state, so that an answer never needs the instance that happened to be running when the
    // call was made (method(undefined, ...) would do too, but breaks the HTML5 build of runtime 2024.14.4)
    var _c = { component: _component, params: _params, secure: false, session: _session, user: false, cb: undefined, empty: {},
        done: method(_s, _done ?? function(_d, _c) { return {}; }), failed: _failed == undefined ? undefined : method(_s, _failed),
        internal: true, generation: _s.generation, later: false };
    array_push(_s.queue, _c);
    __newgrounds_object();
    return _c;
}

function __newgrounds_fail_call(_c, _error, _code, _message) {
    if (__newgrounds_callable(_c[$ "failed"])) _c.failed(_c, _error, _code);
    __newgrounds_deliver(_c.cb, _c.empty, _error, _code, _message);
}

function __newgrounds_start_session(_then_login) {
    var _s = __newgrounds();
    if (_s.starting) return;
    _s.starting = true;
    _s.status = NEWGROUNDS_STATUS_STARTING;
    __newgrounds_internal("App.startSession", { force: true }, false, function(_d, _c) {
        var _s = __newgrounds();
        _s.starting = false;
        if (_s.login != undefined) _s.login.opened = false;   // a new session needs its own Passport window
        __newgrounds_set_session(_d[$ "session"]);
        return {};
    }, function(_c, _error, _code) {
        __newgrounds().starting = false;
        __newgrounds_went_offline(_error, _code);
    });
}

/// A session id from the page or from last time: check it, else start a new one.
function __newgrounds_check_existing(_sid) {
    var _s = __newgrounds();
    _s.starting = true;
    _s.session = __newgrounds_session({ id: _sid });
    _s.status = NEWGROUNDS_STATUS_STARTING;
    __newgrounds_internal("App.checkSession", {}, true, function(_d, _c) {
        var _s = __newgrounds();
        _s.starting = false;
        __newgrounds_set_session(_d[$ "session"]);
        return {};
    }, function(_c, _error, _code) {
        var _s = __newgrounds();
        _s.starting = false;
        _s.session = undefined;
        if (_error == NEWGROUNDS_ERROR_NETWORK || _error == NEWGROUNDS_ERROR_TIMEOUT || _error == NEWGROUNDS_ERROR_BAD_RESPONSE) {
            __newgrounds_went_offline(_error, _code);
        } else {
            __newgrounds_forget_remembered();
            __newgrounds_start_session(false);
        }
    });
}

function __newgrounds_went_offline(_error, _code) {
    var _s = __newgrounds();
    if (!_s.initialized) return;
    _s.status = NEWGROUNDS_STATUS_OFFLINE;
    _s.session = undefined;
    _s.retry_at = current_time + _s.retry_wait;
    _s.retry_wait = min(_s.retry_wait * 2, 60000);
    // calls that need a session can't go now
    var _keep = [];
    for (var i = 0; i < array_length(_s.queue); i++) {
        var _c = _s.queue[i];
        if (_c.session && !(_c[$ "internal"] ?? false)) __newgrounds_fail_call(_c, NEWGROUNDS_ERROR_OFFLINE, 0, "no session: Newgrounds can't be reached");
        else array_push(_keep, _c);
    }
    _s.queue = _keep;
    if (_s.login != undefined && _error == NEWGROUNDS_ERROR_INVALID_APP) {
        var _l = _s.login;
        _s.login = undefined;
        __newgrounds_deliver(_l.cb, { user: undefined }, _error, _code, "Newgrounds refused the app id");
    }
    __newgrounds_event({ type: "offline", error: _error, error_code: _code });
}

/// A Session object from the server arrived: take it over and tell the game what changed.
function __newgrounds_set_session(_raw) {
    var _s = __newgrounds();
    var _new = __newgrounds_session(_raw);
    var _had_user = _s.session != undefined && _s.session.user != undefined;
    var _old_status = _s.status;
    if (_new.id == "" || _new.expired) {
        _s.session = undefined;
        if (_old_status == NEWGROUNDS_STATUS_SIGNED_IN) __newgrounds_event({ type: "session_lost" });
        __newgrounds_forget_remembered();
        __newgrounds_start_session(_s.login != undefined);
        return;
    }
    _s.session = _new;
    _s.retry_wait = 5000;
    if (_new.user != undefined) {
        _s.status = NEWGROUNDS_STATUS_SIGNED_IN;
        if (_new.remember && _s.remember) __newgrounds_save_remembered(_new.id);
        if (_s.login != undefined) {
            var _l = _s.login;
            _s.login = undefined;
            __newgrounds_deliver_ok(_l.cb, { user: newgrounds_get_user() });
        }
        if (!_had_user) {
            if (_old_status == NEWGROUNDS_STATUS_STARTING) __newgrounds_event({ type: "ready", signed_in: true });
            __newgrounds_event({ type: "signed_in", user: newgrounds_get_user() });
            if (array_length(_s.medals) > 0) newgrounds_medal_list();   // unlocked marks are per player
        }
    } else {
        if (_had_user) __newgrounds_event({ type: "signed_out" });
        _s.status = _s.login != undefined ? NEWGROUNDS_STATUS_WAITING : NEWGROUNDS_STATUS_GUEST;
        if (_old_status == NEWGROUNDS_STATUS_STARTING) __newgrounds_event({ type: "ready", signed_in: false });
        if (_s.login != undefined && !_s.login.opened) __newgrounds_open_passport();
    }
    if (_s.log_view && !_s.view_logged) newgrounds_log_view();
}

function __newgrounds_open_passport() {
    var _s = __newgrounds();
    if (_s.login == undefined || _s.session == undefined) return;
    if (_s.session.passport_url == "") {
        __newgrounds_start_session(true);
        return;
    }
    _s.login.opened = true;
    _s.login.next_check = current_time + 5000;
    _s.status = NEWGROUNDS_STATUS_WAITING;
    __newgrounds_open(_s.session.passport_url);
}

function __newgrounds_open(_url) {
    var _s = __newgrounds();
    if (_s.open_url != undefined) { _s.open_url(_url); return; }
    if (os_browser != browser_not_a_browser) __newgrounds_js_open(_url); else url_open(_url);
}

function __newgrounds_after_logout(_was) {
    var _s = __newgrounds();
    if (!_s.initialized) return;
    _s.session = undefined;
    _s.status = NEWGROUNDS_STATUS_GUEST;
    if (_was) __newgrounds_event({ type: "signed_out" });
    for (var i = 0; i < array_length(_s.medals); i++) _s.medals[i].unlocked = false;
    _s.medal_score = 0;
    __newgrounds_start_session(false);
}

function __newgrounds_loader_params(_kind, _referral_name) {
    var _ok = [NEWGROUNDS_URL_AUTHOR, NEWGROUNDS_URL_MORE_GAMES, NEWGROUNDS_URL_NEWGROUNDS, NEWGROUNDS_URL_OFFICIAL, NEWGROUNDS_URL_REFERRAL];
    if (!is_string(_kind) || !array_contains(_ok, _kind)) { __newgrounds_refuse("use one of NEWGROUNDS_URL_*"); return undefined; }
    var _p = { host: __newgrounds().host };
    if (_kind == NEWGROUNDS_URL_REFERRAL) {
        if (!is_string(_referral_name) || _referral_name == "") { __newgrounds_refuse("NEWGROUNDS_URL_REFERRAL needs the referral's name"); return undefined; }
        _p.referral_name = _referral_name;
    }
    return _p;
}

// --- remembered session (a small file in the save area; localStorage on HTML5)

function __newgrounds_remember_file() {
    var _id = __newgrounds().app_id, _f = "";
    for (var i = 1; i <= string_length(_id); i++) {
        var _c = string_char_at(_id, i);
        _f += (string_lettersdigits(_c) == _c) ? _c : "_";
    }
    return "newgrounds_" + _f + ".session";
}

function __newgrounds_load_remembered() {
    var _f = __newgrounds_remember_file();
    if (!file_exists(_f)) return "";
    var _h = file_text_open_read(_f);
    if (_h < 0) return "";
    var _sid = string_trim(file_text_read_string(_h));
    file_text_close(_h);
    return _sid;
}

function __newgrounds_save_remembered(_sid) {
    var _h = file_text_open_write(__newgrounds_remember_file());
    if (_h < 0) return;
    file_text_write_string(_h, _sid);
    file_text_close(_h);
}

function __newgrounds_forget_remembered() {
    var _f = __newgrounds_remember_file();
    if (file_exists(_f)) file_delete(_f);
}

// --- the host name

function __newgrounds_find_host() {
    if (os_browser != browser_not_a_browser) return __newgrounds_js_host();
    return "<AppView>";
}

// --- reading Newgrounds' objects (missing fields get sensible values)

/// A function to call: a method or a function reference. A plain number is not (is_callable(12) is true: built-in function 12).
function __newgrounds_callable(_f) {
    if (is_method(_f)) return true;
    if (is_numeric(_f)) return false;   // a number may name any built-in function: never call it
    return is_callable(_f);
}

/// .id and .score by dot: on HTML5 a lookup by text ([$ "id"], struct_get) misses names GameMaker uses itself.
function __newgrounds_id(_st) { var _v = undefined; try { _v = _st.id; } catch (_e) { _v = undefined; } return _v; }
function __newgrounds_score_field(_st) { var _v = undefined; try { _v = _st.score; } catch (_e) { _v = undefined; } return _v; }

function __newgrounds_int(_v, _default) { return is_numeric(_v) ? floor(_v) : _default; }
function __newgrounds_text(_v) { return is_string(_v) ? _v : (_v == undefined ? "" : string(_v)); }

function __newgrounds_list(_a, _fn) {
    if (!is_array(_a)) return [];
    var _out = array_create(array_length(_a));
    for (var i = 0; i < array_length(_a); i++) _out[i] = _fn(_a[i]);
    return _out;
}

function __newgrounds_medal(_m) {
    if (!is_struct(_m)) _m = {};
    var _icon = __newgrounds_text(_m[$ "icon"]);
    if (string_pos("//", _icon) == 1) _icon = "https:" + _icon;
    return { id: __newgrounds_int(__newgrounds_id(_m), 0), name: __newgrounds_text(_m[$ "name"]), description: __newgrounds_text(_m[$ "description"]),
        value: __newgrounds_int(_m[$ "value"], 0), difficulty: __newgrounds_int(_m[$ "difficulty"], 0), secret: bool(_m[$ "secret"] ?? false),
        unlocked: bool(_m[$ "unlocked"] ?? false), icon: _icon };
}

function __newgrounds_copy_medal(_m) {
    return { id: _m.id, name: _m.name, description: _m.description, value: _m.value, difficulty: _m.difficulty, secret: _m.secret, unlocked: _m.unlocked, icon: _m.icon };
}

function __newgrounds_copy_medals(_list) {
    var _out = array_create(array_length(_list));
    for (var i = 0; i < array_length(_list); i++) _out[i] = __newgrounds_copy_medal(_list[i]);
    return _out;
}

function __newgrounds_find_medal(_medal_id) {
    var _list = __newgrounds().medals;
    for (var i = 0; i < array_length(_list); i++) if (_list[i].id == _medal_id) return _list[i];
    return undefined;
}

function __newgrounds_board(_b) {
    if (!is_struct(_b)) return { id: 0, name: "" };
    return { id: __newgrounds_int(__newgrounds_id(_b), 0), name: __newgrounds_text(_b[$ "name"]) };
}

function __newgrounds_user(_u) {
    if (!is_struct(_u)) return undefined;
    var _i = _u[$ "icons"];
    if (!is_struct(_i)) _i = {};
    return { id: __newgrounds_int(__newgrounds_id(_u), 0), name: __newgrounds_text(_u[$ "name"]), supporter: bool(_u[$ "supporter"] ?? false),
        url: __newgrounds_text(_u[$ "url"]), icons: { small: __newgrounds_text(_i[$ "small"]), medium: __newgrounds_text(_i[$ "medium"]), large: __newgrounds_text(_i[$ "large"]) } };
}

function __newgrounds_score(_sc) {
    if (!is_struct(_sc)) _sc = {};
    var _u = _sc[$ "user"];
    return { value: __newgrounds_int(_sc[$ "value"], 0), formatted_value: __newgrounds_text(_sc[$ "formatted_value"]), tag: __newgrounds_text(_sc[$ "tag"]),
        user: is_struct(_u) ? __newgrounds_user(_u) : newgrounds_get_user() };
}

function __newgrounds_slot(_sl) {
    if (!is_struct(_sl)) _sl = {};
    var _url = __newgrounds_text(_sl[$ "url"]);
    if (string_pos("//", _url) == 1) _url = "https:" + _url;
    return { id: __newgrounds_int(__newgrounds_id(_sl), 0), size: __newgrounds_int(_sl[$ "size"], 0), datetime: __newgrounds_text(_sl[$ "datetime"]),
        timestamp: __newgrounds_int(_sl[$ "timestamp"], 0), url: _url, empty: _url == "" };
}

function __newgrounds_session(_raw) {
    if (!is_struct(_raw)) _raw = {};
    var _u = _raw[$ "user"];
    return { id: __newgrounds_text(__newgrounds_id(_raw)), expired: bool(_raw[$ "expired"] ?? false), remember: bool(_raw[$ "remember"] ?? false),
        passport_url: __newgrounds_text(_raw[$ "passport_url"]), user: is_struct(_u) ? __newgrounds_user(_u) : undefined };
}

// --- downloading a save slot's text

function __newgrounds_download(_url, _cb, _empty, _slot) {
    var _s = __newgrounds();
    __newgrounds_object();
    var _id = http_get(_url);
    if (_id < 0) { __newgrounds_deliver(_cb, _empty, NEWGROUNDS_ERROR_NETWORK, 0, "the download could not start"); return; }
    _s.downloads[$ string(_id)] = { cb: _cb, empty: _empty, slot: _slot, started: current_time, generation: _s.generation };
}

// ---------------------------------------------------------------------------------------------------------------
// Called by __obj_newgrounds

function __newgrounds_step() {
    var _s = __newgrounds();
    // 1. callbacks due
    if (array_length(_s.deliveries) > 0) {
        var _due = _s.deliveries;
        _s.deliveries = [];
        for (var i = 0; i < array_length(_due); i++) {
            try {
                _due[i].cb(_due[i].r);
            } catch (_e) {
                show_debug_message("[GMNewgrounds] a callback failed: " + string(_e[$ "message"] ?? _e));
            }
        }
    }
    var _now = current_time;
    // 2. lost requests and downloads
    if (_s.inflight != undefined && _now - _s.inflight.sent > _s.timeout) {
        var _calls = _s.inflight.calls;
        _s.inflight = undefined;
        for (var i = 0; i < array_length(_calls); i++) __newgrounds_fail_call(_calls[i], NEWGROUNDS_ERROR_TIMEOUT, 0, "no answer from Newgrounds");
    }
    var _keys = variable_struct_get_names(_s.downloads);
    for (var i = 0; i < array_length(_keys); i++) {
        var _d = _s.downloads[$ _keys[i]];
        if (_now - _d.started > _s.timeout) {
            variable_struct_remove(_s.downloads, _keys[i]);
            __newgrounds_deliver(_d.cb, _d.empty, NEWGROUNDS_ERROR_TIMEOUT, 0, "the save download took too long");
        }
    }
    var _ikeys = variable_struct_get_names(_s.icons);
    for (var i = 0; i < array_length(_ikeys); i++) {
        var _ic = _s.icons[$ _ikeys[i]];
        if (!_ic.ready && _now - _ic.started > _s.timeout) __newgrounds_icon_done(_ikeys[i], false);
    }
    if (!_s.initialized) return;
    // 3. Passport: ask every 5 seconds whether the player has signed in (Newgrounds asks for no more)
    if (_s.login != undefined) {
        if (_now - _s.login.started > 600000) {
            var _l = _s.login;
            _s.login = undefined;
            if (_s.status == NEWGROUNDS_STATUS_WAITING) _s.status = NEWGROUNDS_STATUS_GUEST;
            __newgrounds_deliver(_l.cb, { user: undefined }, NEWGROUNDS_ERROR_TIMEOUT, 0, "the player didn't sign in within 10 minutes");
        } else if (_s.login.opened && !_s.login.checking && _s.session != undefined && _now >= _s.login.next_check) {
            _s.login.checking = true;
            __newgrounds_internal("App.checkSession", {}, true, function(_d, _c) {
                var _s = __newgrounds();
                if (_s.login != undefined) { _s.login.checking = false; _s.login.next_check = current_time + 5000; }
                __newgrounds_set_session(_d[$ "session"]);
                return {};
            }, function(_c, _error, _code) {
                var _s = __newgrounds();
                if (_s.login == undefined) return;
                _s.login.checking = false;
                _s.login.next_check = current_time + 5000;
                if (_code == 111 || _error == NEWGROUNDS_ERROR_SESSION_EXPIRED) {
                    var _l = _s.login;
                    _s.login = undefined;
                    __newgrounds_deliver(_l.cb, { user: undefined }, _code == 111 ? NEWGROUNDS_ERROR_CANCELLED : _error, _code, _code == 111 ? "the player closed Passport" : "the session ended");
                    __newgrounds_start_session(false);
                }
            });
        }
    }
    // 4. offline: try again later
    if (_s.status == NEWGROUNDS_STATUS_OFFLINE && !_s.starting && _now >= _s.retry_at) __newgrounds_start_session(_s.login != undefined);
    // 5. keep the session alive
    if (_s.session != undefined && _s.status != NEWGROUNDS_STATUS_STARTING && _now - _s.last_activity > 300000 && _s.inflight == undefined && array_length(_s.queue) == 0) {
        __newgrounds_internal("Gateway.ping", {}, true, undefined);
    }
    // 6. send what is waiting
    if (_s.inflight == undefined && array_length(_s.queue) > 0) __newgrounds_send();
}

/// Takes up to 10 calls that can go now and sends them in one request.
function __newgrounds_send() {
    var _s = __newgrounds();
    var _take = [], _keep = [];
    var _session_ready = _s.session != undefined && !_s.starting;
    for (var i = 0; i < array_length(_s.queue); i++) {
        var _c = _s.queue[i];
        var _internal = _c[$ "internal"] ?? false;
        var _ready = true;
        if (_c.session || _c.user) {
            if (_internal) {
                _ready = _s.session != undefined;
            } else if (_s.status == NEWGROUNDS_STATUS_STARTING) {
                _ready = false;   // wait for the session
            } else if (_s.session == undefined) {
                __newgrounds_fail_call(_c, NEWGROUNDS_ERROR_OFFLINE, 0, "no session: Newgrounds can't be reached");
                continue;
            } else if (_c.user && _s.status != NEWGROUNDS_STATUS_SIGNED_IN) {
                __newgrounds_fail_call(_c, NEWGROUNDS_ERROR_LOGIN_REQUIRED, 110, "the player must sign in first (newgrounds_login)");
                continue;
            }
        } else if (_s.status == NEWGROUNDS_STATUS_STARTING && !_internal) {
            _ready = false;   // so that the answer knows the player (medals' unlocked marks)
        }
        // a session call can't share a request with the call that makes the session
        if (_ready && array_length(_take) < 10 && (array_length(_take) == 0 || _take[0].component != "App.startSession")) {
            if (_c.component == "App.startSession" && array_length(_take) > 0) array_push(_keep, _c);
            else array_push(_take, _c);
        } else {
            array_push(_keep, _c);
        }
    }
    _s.queue = _keep;
    if (array_length(_take) == 0) return;
    var _exec = array_create(array_length(_take));
    for (var i = 0; i < array_length(_take); i++) {
        var _c = _take[i];
        var _e = { component: _c.component, parameters: _c.params };
        if (_c.secure && _s.cipher != "none") _e = { secure: __newgrounds_seal(json_stringify(_e), _s.key, _s.cipher, _s.encoder) };
        _exec[i] = _e;
    }
    var _req = { app_id: _s.app_id, execute: _exec };
    if (_s.session != undefined && _s.session.id != "" && _take[0].component != "App.startSession") _req.session_id = _s.session.id;
    if (_s.debug) _req.debug = true;
    var _body = "request=" + __newgrounds_urlencode(json_stringify(_req));
    var _headers = ds_map_create();
    _headers[? "Content-Type"] = "application/x-www-form-urlencoded";
    var _send = _body;
    if (os_type == os_linux) {
        // the Linux runner reads past the end of a big text body (over ~128 KB) and sends freed memory: give it a buffer.
        // Buffers stay alive for 2 minutes, in case the runner still reads one after a timeout.
        for (var i = array_length(_s.bodies) - 1; i >= 0; i--) {
            if (current_time - _s.bodies[i].time > 120000) { buffer_delete(_s.bodies[i].buffer); array_delete(_s.bodies, i, 1); }
        }
        _send = buffer_create(string_byte_length(_body), buffer_fixed, 1);
        buffer_write(_send, buffer_text, _body);
        array_push(_s.bodies, { buffer: _send, time: current_time });
    }
    var _id = http_request(_s.gateway, "POST", _headers, _send);
    ds_map_destroy(_headers);
    _s.requests++;
    _s.last_activity = current_time;
    if (_id < 0) {
        for (var i = 0; i < array_length(_take); i++) __newgrounds_fail_call(_take[i], NEWGROUNDS_ERROR_NETWORK, 0, "the request could not start");
        return;
    }
    _s.inflight = { id: _id, calls: _take, sent: current_time, generation: _s.generation };
}

/// Async - HTTP
function __newgrounds_http() {
    var _s = __newgrounds();
    var _id = async_load[? "id"], _status = async_load[? "status"];
    if (_status > 0) return;   // still downloading
    var _key = string(_id);
    var _dl = _s.downloads[$ _key];
    if (_dl != undefined) {
        variable_struct_remove(_s.downloads, _key);
        var _hs = async_load[? "http_status"] ?? 0;
        if (_status < 0 || (_hs != 0 && (_hs < 200 || _hs > 299))) {
            __newgrounds_deliver(_dl.cb, _dl.empty, NEWGROUNDS_ERROR_NETWORK, _hs, "the save could not be downloaded");
        } else {
            var _txt = async_load[? "result"];
            __newgrounds_deliver_ok(_dl.cb, { slot: _dl.slot, data: is_string(_txt) ? _txt : "", empty: false });
        }
        return;
    }
    if (_s.inflight == undefined || _s.inflight.id != _id) return;
    var _calls = _s.inflight.calls;
    _s.inflight = undefined;
    var _hs = async_load[? "http_status"] ?? 0;
    if (_status < 0 || (_hs != 0 && (_hs < 200 || _hs > 299))) {
        for (var i = 0; i < array_length(_calls); i++) __newgrounds_fail_call(_calls[i], NEWGROUNDS_ERROR_NETWORK, _hs, "Newgrounds can't be reached (http " + string(_hs) + ")");
        return;
    }
    var _res = undefined;
    try { _res = json_parse(async_load[? "result"]); } catch (_e) { _res = undefined; }
    if (!is_struct(_res)) {
        for (var i = 0; i < array_length(_calls); i++) __newgrounds_fail_call(_calls[i], NEWGROUNDS_ERROR_BAD_RESPONSE, 0, "the answer isn't JSON");
        return;
    }
    if (!bool(_res[$ "success"] ?? false)) {
        var _err = _res[$ "error"];
        var _code = is_struct(_err) ? __newgrounds_int(_err[$ "code"], 0) : 0;
        var _msg = is_struct(_err) ? __newgrounds_text(_err[$ "message"]) : "the request was refused";
        __newgrounds_session_trouble(_code);
        for (var i = 0; i < array_length(_calls); i++) __newgrounds_fail_call(_calls[i], __newgrounds_error_name(_code), _code, _msg);
        return;
    }
    var _results = _res[$ "result"];
    if (is_struct(_results)) _results = [_results];
    if (!is_array(_results)) _results = [];
    for (var i = 0; i < array_length(_calls); i++) {
        var _c = _calls[i];
        if (_c.generation != _s.generation && !(_c[$ "internal"] ?? false)) { __newgrounds_fail_call(_c, NEWGROUNDS_ERROR_SHUTDOWN, 0, "GMNewgrounds was started again"); continue; }
        if (_c.generation != _s.generation) continue;
        var _r = i < array_length(_results) ? _results[i] : undefined;
        var _d = is_struct(_r) ? _r[$ "data"] : undefined;
        if (!is_struct(_d)) { __newgrounds_fail_call(_c, NEWGROUNDS_ERROR_BAD_RESPONSE, 0, "no answer for " + _c.component); continue; }
        if (!bool(_d[$ "success"] ?? false)) {
            var _err = _d[$ "error"];
            var _code = is_struct(_err) ? __newgrounds_int(_err[$ "code"], 0) : 0;
            var _msg = is_struct(_err) ? __newgrounds_text(_err[$ "message"]) : _c.component + " failed";
            if (!(_c[$ "internal"] ?? false) || _c.component != "App.checkSession") __newgrounds_session_trouble(_code);
            __newgrounds_fail_call(_c, __newgrounds_error_name(_code), _code, _msg);
            continue;
        }
        var _out = undefined;
        try {
            _out = _c.done(_d, _c);
        } catch (_e) {
            show_debug_message("[GMNewgrounds] reading " + _c.component + " failed: " + string(_e[$ "message"] ?? _e));
            __newgrounds_fail_call(_c, NEWGROUNDS_ERROR_BAD_RESPONSE, 0, "the answer to " + _c.component + " could not be read");
            continue;
        }
        if (!_c.later && _out != undefined) __newgrounds_deliver_ok(_c.cb, _out);
    }
}

/// Async - Image Loaded
function __newgrounds_image() {
    var _s = __newgrounds();
    var _spr = async_load[? "id"];
    var _keys = variable_struct_get_names(_s.icons);
    for (var i = 0; i < array_length(_keys); i++) {
        var _ic = _s.icons[$ _keys[i]];
        if (_ic.sprite == _spr && !_ic.ready) {
            __newgrounds_icon_done(_keys[i], (async_load[? "status"] ?? -1) >= 0 && sprite_exists(_spr) && sprite_get_width(_spr) > 0);
            return;
        }
    }
}

function __newgrounds_icon_done(_url, _ok) {
    var _s = __newgrounds();
    var _ic = _s.icons[$ _url];
    var _waiting = _ic.waiting;
    _ic.waiting = [];
    if (_ok) {
        _ic.ready = true;
        for (var i = 0; i < array_length(_waiting); i++) __newgrounds_deliver_ok(_waiting[i], { sprite: _ic.sprite });
    } else {
        if (sprite_exists(_ic.sprite)) sprite_delete(_ic.sprite);
        variable_struct_remove(_s.icons, _url);
        for (var i = 0; i < array_length(_waiting); i++) __newgrounds_deliver(_waiting[i], { sprite: -1 }, NEWGROUNDS_ERROR_IMAGE, 0, "the picture could not be loaded (desktop and phone runners can't read WebP)");
    }
}

/// An error that means the session is gone.
function __newgrounds_session_trouble(_code) {
    var _s = __newgrounds();
    if (!_s.initialized) return;
    if (_code == 104 || _code == 111) {
        var _was = _s.status == NEWGROUNDS_STATUS_SIGNED_IN;
        _s.session = undefined;
        __newgrounds_forget_remembered();
        if (_was) __newgrounds_event({ type: "session_lost" });
        __newgrounds_start_session(_s.login != undefined);
    } else if (_code == 110 && _s.status == NEWGROUNDS_STATUS_SIGNED_IN && _s.session != undefined) {
        _s.session.user = undefined;
        _s.status = NEWGROUNDS_STATUS_GUEST;
        __newgrounds_forget_remembered();
        __newgrounds_event({ type: "signed_out" });
    }
}

function __newgrounds_error_name(_code) {
    switch (_code) {
        case 104: return NEWGROUNDS_ERROR_SESSION_EXPIRED;
        case 105: return NEWGROUNDS_ERROR_SESSION_EXPIRED;
        case 110: return NEWGROUNDS_ERROR_LOGIN_REQUIRED;
        case 111: return NEWGROUNDS_ERROR_CANCELLED;
        case 106: case 107: case 108: return NEWGROUNDS_ERROR_TOO_MANY;
        case 109: return NEWGROUNDS_ERROR_TIMEOUT;
        case 200: return NEWGROUNDS_ERROR_INVALID_APP;
        case 201: return NEWGROUNDS_ERROR_ENCRYPTION;
        case 202: case 203: return NEWGROUNDS_ERROR_INVALID_ID;
        case 100: case 101: case 102: case 103: return NEWGROUNDS_ERROR_BAD_ARGUMENT;
    }
    return NEWGROUNDS_ERROR_SERVER;
}

// --- HTML5 helpers live in GMNewgrounds.js; elsewhere these stand-ins are used

function __newgrounds_js_param(_name) {
    if (os_browser == browser_not_a_browser) return "";
    return __newgrounds_js_param_web(_name);
}
function __newgrounds_js_utf8(_text) {
    if (os_browser == browser_not_a_browser) return [];
    return __newgrounds_js_utf8_web(_text);
}
function __newgrounds_js_from_utf8(_b64) {
    if (os_browser == browser_not_a_browser) return "";
    return __newgrounds_js_from_utf8_web(_b64);
}
function __newgrounds_js_host() {
    if (os_browser == browser_not_a_browser) return "<AppView>";
    return __newgrounds_js_host_web();
}
function __newgrounds_js_open(_url) {
    if (os_browser == browser_not_a_browser) { url_open(_url); return 1; }
    return __newgrounds_js_open_web(_url);
}
