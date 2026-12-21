// GMNewgrounds' self-test, against the pretend gateway in tools/mock (never the real Newgrounds).
// The gateway's address: NEWGROUNDS_TEST_GATEWAY (environment) or ?gateway=... (HTML5). Ends with RESULT=PASS/FAIL.
web = os_browser != browser_not_a_browser;
gateway = web ? __newgrounds_js_param("gateway") : environment_get_variable("NEWGROUNDS_TEST_GATEWAY");
if (gateway == "") gateway = "http://127.0.0.1:18950/gateway_v3.php";
base = string_copy(gateway, 1, string_last_pos("/", gateway) - 1);
page_session = web ? __newgrounds_js_param("ngio_session_id") : "";
APP = "com.kaguva.gmnewgrounds:mock";
KEY = "a2FndXZhLW1vY2sta2V5IQ==";   // the pretend gateway's made-up key ("kaguva-mock-key!")
events = [];
controls = {};      // http id -> function(_answer)
log_post = -1;
log_sent = 0;
frames = 0;
var _where = "other";
switch (os_type) { case os_windows: _where = "windows"; break; case os_macosx: _where = "macos"; break; case os_linux: _where = "linux"; break; case os_android: _where = "android"; break; case os_ios: _where = "ios"; break; }
if (web) _where = "html5";
test_log("TEST start " + _where + " gateway " + gateway + " runtime " + GM_runtime_version);

/// steers the pretend gateway (/mock/control); _fn gets its answer struct
mock = function(_cmd, _fn = undefined) {
    var _h = ds_map_create();
    _h[? "Content-Type"] = "application/json";
    var _id = http_request(base + "/mock/control", "POST", _h, json_stringify(_cmd));
    ds_map_destroy(_h);
    controls[$ string(_id)] = test_cb("mock " + _cmd.cmd, _fn ?? function(_a) {});
};
heard = function(_type) { return array_contains(events, _type); };
count_of = function(_type) { var _n = 0; for (var i = 0; i < array_length(events); i++) if (events[i] == _type) _n++; return _n; };
/// how the tests open Passport: on HTML5 the real way (a new tab), elsewhere a download of the page (no browser window)
// Passport and links are fetched instead of shown: a new window would take the focus and pause the game's page.
// (GMNewgrounds.js' window.open is not part of this run.)
opener = function(_url) { http_get(_url); };
// (a function written inside a struct literal belongs to that struct: make it here, where it belongs to this instance)
on_event = function(_e) { array_push(events, _e.type); last_event = _e; };
start = function(_extra = {}) {
    var _o = { gateway: gateway, on_event: on_event, remember: false, open_url: opener };
    var _names = variable_struct_get_names(_extra);
    for (var i = 0; i < array_length(_names); i++) _o[$ _names[i]] = _extra[$ _names[i]];
    events = [];
    return newgrounds_init(APP, _extra[$ "key"] ?? KEY, _o);
};
last_event = undefined;
// a session kept by an earlier, broken run would change the first steps
if (file_exists("newgrounds_com_kaguva_gmnewgrounds_mock.session")) file_delete("newgrounds_com_kaguva_gmnewgrounds_mock.session");
var _ascii = "";
for (var i = 0; i < 4000; i++) _ascii += chr(32 + (i * 7) mod 90);
big = "Ünïcødé 漢字 😀 \"quotes\" \\ back\nnew line\t" + string_repeat(_ascii, 75);   // about 300 KB
NOT_A_FUNCTION = 12;
icon_a = -1;
icon_b = -2;

var _steps = [function() {
    // --- the encryption, against published test vectors
    var _w = __newgrounds_aes_expand(__newgrounds_unhex("000102030405060708090a0b0c0d0e0f"));
    var _b = __newgrounds_unhex("00112233445566778899aabbccddeeff");
    __newgrounds_aes_block(_w, _b);
    test_equal(__newgrounds_hex(_b), "69c4e0d86a7b0430d8cdb78070b4c55a", "AES-128 FIPS-197 C.1");
    __newgrounds_aes_block_inv(_w, _b);
    test_equal(__newgrounds_hex(_b), "00112233445566778899aabbccddeeff", "AES-128 decrypt C.1");
    var _key = __newgrounds_unhex("2b7e151628aed2a6abf7158809cf4f3c"), _iv = __newgrounds_unhex("000102030405060708090a0b0c0d0e0f");
    var _ct = __newgrounds_aes128_cbc(_key, _iv, __newgrounds_unhex("6bc1bee22e409f96e93d7e117393172aae2d8a571e03ac9c9eb76fac45af8e51"));
    var _first = array_create(32);
    array_copy(_first, 0, _ct, 0, 32);
    test_equal(__newgrounds_hex(_first), "7649abac8119b246cee98e9b12e9197d5086cb9b507219ee95db113a917678b2", "AES-128-CBC SP 800-38A F.2.1");
    test_equal(array_length(_ct), 48, "a full block of padding after 32 bytes");
    var _back = __newgrounds_aes128_cbc_decrypt(_key, _iv, _ct);
    test_equal(__newgrounds_hex(_back), "6bc1bee22e409f96e93d7e117393172aae2d8a571e03ac9c9eb76fac45af8e51", "AES-128-CBC decrypt");
    test_equal(__newgrounds_hex(__newgrounds_rc4(__newgrounds_utf8("Key"), __newgrounds_utf8("Plaintext"))), "bbf316e8d940af0ad3", "RC4 Key/Plaintext");
    test_equal(__newgrounds_hex(__newgrounds_rc4(__newgrounds_utf8("Wiki"), __newgrounds_utf8("pedia"))), "1021bf0420", "RC4 Wiki/pedia");
    test_equal(__newgrounds_from_utf8(__newgrounds_unbase64(KEY)), "kaguva-mock-key!", "Base64 key");
    test_equal(__newgrounds_base64(__newgrounds_utf8("kaguva-mock-key!")), KEY, "to Base64");
    test_equal(__newgrounds_hex(__newgrounds_unbase64("-_8")), "fbff", "URL-safe Base64 without padding");
    test_check(__newgrounds_unbase64("ab$d") == undefined && __newgrounds_unbase64("a") == undefined && __newgrounds_unbase64("ab=c") == undefined, "broken Base64");
    test_check(__newgrounds_unhex("abc") == undefined && __newgrounds_unhex("zz") == undefined, "broken hex");
    test_equal(__newgrounds_urlencode("a b&c=ñ/漢~.-_"), "a%20b%26c%3D%C3%B1%2F%E6%BC%A2~.-_", "form encoding");
    test_equal(__newgrounds_from_utf8(__newgrounds_utf8("Ünï 漢字 😀")), "Ünï 漢字 😀", "UTF-8 both ways");
    var _k = __newgrounds_unbase64(KEY), _json = "{\"component\":\"Medal.unlock\",\"parameters\":{\"id\":103,\"t\":\"漢字 😀\"}}";
    var _ciphers = [["aes", "base64"], ["aes", "hex"], ["rc4", "base64"], ["rc4", "hex"], ["none", "base64"]];
    for (var i = 0; i < array_length(_ciphers); i++) {
        var _c = _ciphers[i][0], _e = _ciphers[i][1];
        test_equal(__newgrounds_unseal(__newgrounds_seal(_json, _k, _c, _e), _k, _c, _e), _json, "seal and open " + _c + "/" + _e);
    }
    test_check(__newgrounds_seal(_json, _k, "aes", "base64") != __newgrounds_seal(_json, _k, "aes", "base64"), "a new IV every time");
    test_check(__newgrounds_unseal("AAAA", _k, "aes", "base64") == undefined, "a short secure text is refused");
    random_set_seed(4242);
    var _a = irandom(1000000);
    random_set_seed(4242);
    __newgrounds_seal(_json, _k, "aes", "base64");
    test_equal(irandom(1000000), _a, "the game's random numbers stay as they were");
    // names that HTML5 handles in its own way
    var _p = json_parse("{\"id\":5,\"score\":{\"value\":7,\"formatted_value\":\"7\"},\"name\":\"x\"}");
    test_equal(__newgrounds_id(_p), 5, "reads .id");
    test_equal(__newgrounds_score(__newgrounds_score_field(_p)).value, 7, "reads .score");
    test_equal(__newgrounds_id({}), undefined, "a missing .id");
    test_equal(__newgrounds_medal(json_parse("{\"id\":3,\"icon\":\"//img.example/x.webp\"}")).icon, "https://img.example/x.webp", "an icon without https:");
    test_equal(__newgrounds_id(json_parse(json_stringify({ id: 7 }))), 7, "json_stringify keeps id: " + json_stringify({ id: 7 }));
    // big texts keep their length through every step a 300 KB save takes
    var _bj = json_stringify({ data: big });
    test_equal(json_parse(_bj).data == big, true, "json_stringify of 300 KB comes back");
    var _bb = __newgrounds_utf8(_bj);
    test_equal(array_length(_bb), web ? array_length(_bb) : string_byte_length(_bj), "utf8 bytes of 300 KB (" + string(array_length(_bb)) + ")");
    test_check(array_length(_bb) > 300000, "300 KB of bytes");
    var _b64 = __newgrounds_base64(_bb);
    test_equal(string_length(_b64), ceil(array_length(_bb) / 3) * 4, "base64 of 300 KB has its full length");
    var _t0 = get_timer(), _sealed = __newgrounds_seal(_bj, _k, "aes", "base64"), _t1 = get_timer();
    __newgrounds_urlencode(_sealed);
    test_log("TEST info  time for 300 KB: encrypt " + string(round((_t1 - _t0) / 1000)) + " ms, form encoding " + string(round((get_timer() - _t1) / 1000)) + " ms");
    // (not on HTML5 and Linux: reading 400 KB letter by letter takes minutes there. The gateway opens the big save below anyway)
    if (!web && os_type != os_linux) test_check(__newgrounds_unseal(_sealed, _k, "aes", "base64") == _bj, "300 KB encrypted and opened again");
    var _ue = __newgrounds_urlencode(_bj);
    test_equal(string_length(_ue) > string_byte_length(_bj), true, "urlencode of 300 KB (" + string(string_length(_ue)) + " letters)");
    test_equal(string_copy(_ue, string_length(_ue) - 2, 3), "%7D", "urlencode of 300 KB keeps its end");
    var _long = json_stringify({ request: _sealed });
    test_equal(json_parse(_long).request == _sealed, true, "a 400 KB text inside json_stringify comes back (" + string(string_length(_long)) + " letters)");
}, function() {
    // --- everything before newgrounds_init: a callback each, with NOT_INITIALIZED, never during the call
    var _want = NEWGROUNDS_ERROR_NOT_INITIALIZED;
    test_check(!newgrounds_is_initialized() && newgrounds_get_status() == NEWGROUNDS_STATUS_OFF && !newgrounds_is_ready(), "off at first");
    test_check(newgrounds_get_user() == undefined && newgrounds_get_session_id() == "" && newgrounds_get_passport_url() == "", "no player, no session");
    test_check(!newgrounds_shutdown() && !newgrounds_login_cancel() && !newgrounds_open_url(NEWGROUNDS_URL_MORE_GAMES), "harmless before init");
    var _f = function(_name) { return test_cb(_name, method({ n: _name, w: NEWGROUNDS_ERROR_NOT_INITIALIZED }, function(_r) { test_check(!_r.success && _r.error == w, n + " before init (" + _r.error + ")"); })); };
    test_check(!newgrounds_login(_f("login")), "login returns false");
    newgrounds_logout(_f("logout"));
    newgrounds_medal_list(_f("medal_list"));
    newgrounds_medal_unlock(101, _f("medal_unlock"));
    newgrounds_medal_get_score(_f("medal_get_score"));
    newgrounds_scoreboard_list(_f("scoreboard_list"));
    newgrounds_score_post(201, 5, "", _f("score_post"));
    newgrounds_score_get(201, {}, _f("score_get"));
    newgrounds_save_list(_f("save_list"));
    newgrounds_save_set(1, "a", _f("save_set"));
    newgrounds_save_load(1, _f("save_load"));
    newgrounds_save_clear(1, _f("save_clear"));
    newgrounds_log_event("play_start", _f("log_event"));
    newgrounds_log_view(_f("log_view"));
    newgrounds_get_url(NEWGROUNDS_URL_AUTHOR, "", _f("get_url"));
    newgrounds_check_version("1.0.0", _f("check_version"));
    newgrounds_check_host("", _f("check_host"));
    newgrounds_get_datetime(_f("get_datetime"));
    newgrounds_get_gateway_version(_f("get_gateway_version"));
    newgrounds_ping(_f("ping"));
    newgrounds_call("Gateway.ping", {}, false, _f("call"));
    newgrounds_load_icon(101, test_cb("load_icon", function(_r) { test_check(!_r.success && _r.sprite == -1, "load_icon without a list (" + _r.error + ")"); }));
    newgrounds_medal_list(NOT_A_FUNCTION);   // not a function: ignored, no crash
}, function() {
    // --- wrong start values
    test_check(!newgrounds_init(5) && newgrounds_get_last_error() != "", "app id must be text");
    test_check(!newgrounds_init("") , "empty app id");
    test_check(!newgrounds_init(APP, "not base64!"), "a key that isn't Base64");
    test_check(!newgrounds_init(APP, "AAAA") && string_pos("16 bytes", newgrounds_get_last_error()) > 0, "an AES key of 3 bytes");
    test_check(!newgrounds_init(APP, KEY, { cipher: "des" }) && !newgrounds_init(APP, KEY, { encoder: "base32" }), "unknown cipher and encoder");
    test_check(!newgrounds_is_initialized(), "still off");
    // --- no gateway at all: offline, and it says so
    test_check(newgrounds_init(APP, KEY, { gateway: "http://127.0.0.1:9/gateway_v3.php", timeout: 3, on_event: on_event }), "init with nothing listening");
    newgrounds_medal_unlock(101, test_cb("unlock offline", function(_r) { test_check(_r.error == NEWGROUNDS_ERROR_OFFLINE || _r.error == NEWGROUNDS_ERROR_NETWORK, "unlock with no gateway (" + _r.error + ")"); }));
    test_wait(function() { return heard("offline"); });
}, function() {
    test_check(heard("offline") && newgrounds_get_status() == NEWGROUNDS_STATUS_OFFLINE, "offline event and status");
    newgrounds_ping(test_cb("ping offline", function(_r) { test_check(!_r.success && (_r.error == NEWGROUNDS_ERROR_NETWORK || _r.error == NEWGROUNDS_ERROR_TIMEOUT), "ping with no gateway (" + _r.error + ")"); }));
    newgrounds_save_list(test_cb("save offline", function(_r) { test_equal(_r.error, NEWGROUNDS_ERROR_OFFLINE, "save_list with no session"); test_check(is_array(_r.slots) && array_length(_r.slots) == 0, "empty slots field"); }));
}, function() {
    test_check(newgrounds_shutdown(), "shutdown");
    mock({ cmd: "reset" });
}, function() {
    // --- start for real (against the pretend gateway)
    test_check(start(), "init");
    test_equal(newgrounds_get_status(), page_session != "" ? NEWGROUNDS_STATUS_STARTING : NEWGROUNDS_STATUS_STARTING, "starting");
    test_check(newgrounds_get_host() != "", "host " + newgrounds_get_host());
    if (!web) test_equal(newgrounds_get_host(), "<AppView>", "an app's host");
    test_wait(function() { return heard("ready"); });
}, function() {
    test_check(heard("ready"), "ready event");
    if (page_session != "") {
        // the page brought a signed-in session (?ngio_session_id=...), as Newgrounds' own pages do
        test_equal(newgrounds_get_session_id(), page_session, "the page's session");
        test_check(newgrounds_is_signed_in() && heard("signed_in"), "signed in without Passport");
        newgrounds_logout(test_cb("logout page session", function(_r) { test_check(_r.success, "logout"); }));
        test_wait(function() { return newgrounds_get_status() == NEWGROUNDS_STATUS_GUEST && newgrounds_get_session_id() != page_session && newgrounds_get_session_id() != ""; });
    }
}, function() {
    test_equal(newgrounds_get_status(), NEWGROUNDS_STATUS_GUEST, "a guest session");
    test_check(newgrounds_is_ready() && !newgrounds_is_signed_in() && newgrounds_get_user() == undefined, "ready, nobody signed in");
    test_check(newgrounds_get_session_id() != "" && string_pos("/passport/", newgrounds_get_passport_url()) > 0, "session id and Passport address");
    mock({ cmd: "clear_stats" });
}, function() {
    // --- a guest: everything that needs no player, all in one step (they travel together)
    newgrounds_medal_list(test_cb("medal_list", function(_r) {
        test_check(_r.success && array_length(_r.medals) == 3, "three medals");
        if (array_length(_r.medals) < 3) return;
        var _m = _r.medals[2];
        test_equal(_m.name, "Ünïcødé 漢字 \"quoted\"", "a medal name in many letters");
        test_check(_m.id == 103 && _m.value == 100 && _m.difficulty == 5 && !_m.secret && !_m.unlocked, "medal fields");
        test_check(_r.medals[1].secret && _r.medals[1].description == "", "a secret medal");
        test_check(string_pos("/icons/101.png", _r.medals[0].icon) > 0, "icon address");
    }));
    newgrounds_medal_unlock(101, test_cb("unlock as guest", function(_r) { test_equal(_r.error, NEWGROUNDS_ERROR_LOGIN_REQUIRED, "unlock needs a player"); test_check(_r.medal == undefined && _r.medal_score == 0, "empty fields"); }));
    newgrounds_save_list(test_cb("save as guest", function(_r) { test_equal(_r.error, NEWGROUNDS_ERROR_LOGIN_REQUIRED, "saves need a player"); }));
    newgrounds_scoreboard_list(test_cb("boards", function(_r) { test_check(_r.success && array_length(_r.scoreboards) == 2 && _r.scoreboards[0].id == 201 && _r.scoreboards[1].name == "Fastest runs", "two scoreboards"); }));
    newgrounds_score_get(201, test_cb("scores", function(_r) {
        test_check(_r.success && array_length(_r.scores) == 2 && _r.scores[0].value == 4200 && _r.scores[0].formatted_value == "4,200", "scores");
        test_check(array_length(_r.scores) == 2 && _r.scores[1].user.name == "Other ünï" && _r.scores[0].user.supporter, "score players");
        test_check(_r.period == "D" && _r.limit == 10 && _r.scoreboard.id == 201, "defaults: today, 10");
    }));
    newgrounds_get_datetime(test_cb("datetime", function(_r) { test_check(_r.success && string_length(_r.datetime) > 18 && _r.timestamp > 1700000000, "datetime " + _r.datetime); }));
    newgrounds_get_gateway_version(test_cb("version", function(_r) { test_equal(_r.version, "3.0.0", "gateway version"); }));
    newgrounds_ping(test_cb("ping", function(_r) { test_equal(_r.pong, "pong", "ping"); }));
    newgrounds_check_version("1.0.9", test_cb("old version", function(_r) { test_check(_r.success && _r.client_deprecated && _r.current_version == "1.2.0", "an old version"); }));
    newgrounds_check_version("1.2.0", test_cb("new version", function(_r) { test_check(_r.success && !_r.client_deprecated, "the current version"); }));
    newgrounds_check_host(test_cb("host", function(_r) { test_check(_r.success && _r.host_approved, "this host is allowed (" + _r.host + ")"); }));
    newgrounds_check_host("copycat.example", test_cb("other host", function(_r) { test_check(_r.success && !_r.host_approved && _r.host == "copycat.example", "another host is not"); }));
    newgrounds_log_event("play_start", test_cb("event", function(_r) { test_check(_r.success && _r.event_name == "play_start", "an event"); }));
}, function() {
    newgrounds_log_event("no_such_event", test_cb("bad event", function(_r) { test_check(!_r.success && _r.error == NEWGROUNDS_ERROR_BAD_ARGUMENT && _r.error_code == 103, "an unknown event (" + _r.error + " " + string(_r.error_code) + ")"); }));
    newgrounds_get_url(NEWGROUNDS_URL_MORE_GAMES, test_cb("url", function(_r) { test_check(_r.success && string_pos("/landing/loadMoreGames", _r.url) > 0, "more games address"); }));
    newgrounds_get_url(NEWGROUNDS_URL_REFERRAL, "sequel", test_cb("referral", function(_r) { test_check(_r.success && string_pos("/landing/loadReferral/sequel", _r.url) > 0, "a referral address"); }));
    newgrounds_call("Gateway.getVersion", {}, false, test_cb("call", function(_r) { test_check(_r.success && _r.data.version == "3.0.0", "any component"); }));
    newgrounds_call("Gateway.getVersion", {}, true, test_cb("call secure", function(_r) { test_check(_r.success && _r.data.version == "3.0.0", "any component, secure"); }));
    newgrounds_call("Nope.nothing", {}, false, test_cb("unknown", function(_r) { test_check(!_r.success && _r.error_code == 101, "an unknown component"); }));
    test_check(newgrounds_open_url(NEWGROUNDS_URL_AUTHOR) && !newgrounds_open_url("nope") && !newgrounds_open_url(NEWGROUNDS_URL_REFERRAL), "open_url checks its input");
    // wrong arguments: a callback with BAD_ARGUMENT, no request
    var _bad = function(_name) { return test_cb(_name, method({ n: _name }, function(_r) { test_check(!_r.success && _r.error == NEWGROUNDS_ERROR_BAD_ARGUMENT, n + " (" + _r.message + ")"); })); };
    newgrounds_medal_unlock("x", _bad("medal id as text"));
    newgrounds_medal_unlock(1.5, _bad("medal id 1.5"));
    newgrounds_score_post(201, "abc", "", _bad("score as text"));
    newgrounds_score_post(201, 5, string_repeat("t", 33), _bad("a tag of 33 letters"));
    newgrounds_score_post(0, 5, "", _bad("scoreboard 0"));
    newgrounds_score_get(201, { period: "Q" }, _bad("period Q"));
    newgrounds_score_get(201, 7, _bad("options not a struct"));
    newgrounds_save_set(1, 5, _bad("save a number"));
    newgrounds_save_load(-1, _bad("slot -1"));
    newgrounds_log_event("", _bad("an empty event"));
    newgrounds_get_url("nope", "", _bad("an unknown page"));
    newgrounds_check_version(1, _bad("version as a number"));
    newgrounds_call("nodot", {}, false, _bad("component without a dot"));
    newgrounds_load_icon("ftp://x", _bad("an icon that isn't http"));
}, function() {
    mock({ cmd: "stats" }, function(_a) {
        var _st = _a.stats;
        test_check(_st.max_batch >= 10, "calls of one step went together (largest request " + string(_st.max_batch) + " calls)");
        test_check(_st.max_batch <= 10, "never more than 10 in a request");
        test_check(_st.logviews <= 1, "a view counted once at most (" + string(_st.logviews) + " since the last count)");
        test_equal(array_length(_st.rules), 0, "no rule broken");
        if (array_length(_st.rules) > 0) test_log("TEST rules: " + json_stringify(_st.rules));
    });
}, function() {
    // --- Passport: the player closes it
    mock({ cmd: "set", config: { passport: "cancel" } });
}, function() {
    newgrounds_login(test_cb("login cancelled", function(_r) { test_check(!_r.success && _r.error == NEWGROUNDS_ERROR_CANCELLED && _r.user == undefined, "Passport closed: CANCELLED (" + _r.error + ")"); }));
    test_check(newgrounds_get_status() == NEWGROUNDS_STATUS_WAITING, "waiting for the player");
    newgrounds_login(test_cb("login twice", function(_r) { test_equal(_r.error, NEWGROUNDS_ERROR_BUSY, "a second login while one waits"); }));
}, function() {
    test_wait(function() { return newgrounds_get_status() == NEWGROUNDS_STATUS_GUEST; });
}, function() {
    test_equal(newgrounds_get_status(), NEWGROUNDS_STATUS_GUEST, "a new guest session after the cancel");
    // --- the game gives up waiting itself
    mock({ cmd: "set", config: { passport: "ignore" } });
    newgrounds_login(test_cb("login given up", function(_r) { test_equal(_r.error, NEWGROUNDS_ERROR_CANCELLED, "newgrounds_login_cancel"); }));
    // the step waits for that callback, so the cancel comes from a timer
    call_later(0.5, time_source_units_seconds, function() {
        test_check(newgrounds_login_cancel(), "login_cancel while waiting");
        test_check(!newgrounds_login_cancel(), "nothing to cancel any more");
    });
}, function() {
    test_wait(function() { return newgrounds_get_status() == NEWGROUNDS_STATUS_GUEST; });
}, function() {
    // --- and now the player signs in
    mock({ cmd: "set", config: { passport: "approve", remember: true } });
}, function() {
    events = [];
    newgrounds_login(test_cb("login", function(_r) {
        test_check(_r.success && is_struct(_r.user) && _r.user.name == "KaguvaTester" && _r.user.id == 77700011, "signed in through Passport");
    }));
}, function() {
    test_check(newgrounds_is_signed_in() && heard("signed_in"), "signed_in event");
    var _u = newgrounds_get_user();
    test_check(_u != undefined && _u.name == "KaguvaTester" && _u.url != "" && !_u.supporter && is_struct(_u.icons), "the player's fields");
    test_equal(newgrounds_get_passport_url(), "", "no Passport address once signed in");
    newgrounds_login(test_cb("login again", function(_r) { test_check(_r.success && _r.user.name == "KaguvaTester", "login when signed in answers at once"); }));
    newgrounds_medal_list(test_cb("medals signed in", function(_r) { test_check(_r.success && !_r.medals[0].unlocked, "medals: none unlocked yet"); }));
}, function() {
    events = [];
    newgrounds_medal_unlock(101, test_cb("unlock", function(_r) { test_check(_r.success && _r.medal.id == 101 && _r.medal.unlocked && _r.medal_score == 5 && !_r.already, "unlock a medal (secure call)"); }));
    newgrounds_medal_unlock(999, test_cb("unlock unknown", function(_r) { test_check(_r.error == NEWGROUNDS_ERROR_INVALID_ID && _r.error_code == 202, "an unknown medal"); }));
    newgrounds_score_post(201, 1234.9, "level_1", test_cb("post", function(_r) { test_check(_r.success && _r.score.value == 1234 && _r.score.formatted_value == "1,234" && _r.score.tag == "level_1" && _r.scoreboard.id == 201, "post a score (secure call)"); }));
    newgrounds_score_post(202, -5.7, "", test_cb("post negative", function(_r) { test_check(_r.success && _r.score.value == -5, "a negative score is cut toward zero (" + string(_r.score == undefined ? "-" : _r.score.value) + ")"); }));
    newgrounds_score_post(202, 1000000000000, "", test_cb("post huge", function(_r) { test_check(_r.success && _r.score.value == 2147483647, "a huge score is kept in range"); }));
    newgrounds_score_post(999, 1, "", test_cb("post unknown", function(_r) { test_check(_r.error == NEWGROUNDS_ERROR_INVALID_ID && _r.error_code == 203, "an unknown scoreboard"); }));
}, function() {
    test_check(heard("medal_unlocked") && last_event.medal.id == 101, "medal_unlocked event");
    test_check(newgrounds_medal_is_unlocked(101) && !newgrounds_medal_is_unlocked(102) && newgrounds_medal_get(101).unlocked, "the medal list knows");
    test_check(newgrounds_medal_get(5555) == undefined && array_length(newgrounds_medal_get_all()) == 3, "medal_get and get_all");
    mock({ cmd: "clear_stats" });
    newgrounds_medal_unlock(101, test_cb("unlock again", function(_r) { test_check(_r.success && _r.already && _r.medal_score == 5, "an unlocked medal answers without asking"); }));
    newgrounds_medal_get_score(test_cb("medal score", function(_r) { test_equal(_r.medal_score, 5, "medal points"); }));
    newgrounds_score_get(201, { period: NEWGROUNDS_PERIOD_ALL, tag: "LEVEL_1", limit: 500 }, test_cb("scores tag", function(_r) { test_check(_r.success && array_length(_r.scores) == 1 && _r.scores[0].value == 1234 && _r.limit == 100 && _r.period == "A", "scores by tag, all time, limit 100"); }));
    newgrounds_score_get(201, { limit: 1, skip: 1 }, test_cb("scores page", function(_r) { test_check(_r.success && array_length(_r.scores) == 1 && _r.scores[0].value == 1234, "a page of scores"); }));
    newgrounds_score_get(201, { user: "KaguvaTester" }, test_cb("scores user", function(_r) { test_check(_r.success && array_length(_r.scores) == 1 && _r.user != undefined && _r.user.name == "KaguvaTester", "one player's scores"); }));
    newgrounds_score_get(201, { social: true }, test_cb("scores social", function(_r) { test_check(_r.success && _r.social && array_length(_r.scores) == 2, "the player and friends"); }));
}, function() {
    mock({ cmd: "stats" }, function(_a) { test_equal(variable_struct_exists(_a.stats.components, "Medal.unlock") ? _a.stats.components[$ "Medal.unlock"] : 0, 0, "no request for the medal already unlocked"); });
    // --- cloud saves
    newgrounds_save_list(test_cb("slots", function(_r) { test_check(_r.success && array_length(_r.slots) == 3 && _r.slots[0].empty && _r.slots[0].url == "", "three empty slots"); }));
    newgrounds_save_load(2, test_cb("load empty", function(_r) { test_check(_r.success && _r.empty && _r.data == "", "an empty slot loads empty"); }));
    newgrounds_save_set(1, big, test_cb("save", function(_r) { test_check(_r.success && _r.slot.id == 1 && !_r.slot.empty && _r.slot.size == array_length(__newgrounds_utf8(big)), "save 300 KB with many letters (" + string(_r.slot == undefined ? 0 : _r.slot.size) + " bytes)"); }));
    newgrounds_save_set(9, "x", test_cb("save slot 9", function(_r) { test_check(!_r.success && _r.error_code == 103, "a slot that doesn't exist"); }));
}, function() {
    newgrounds_save_load(1, test_cb("load", function(_r) { test_check(_r.success && !_r.empty && _r.data == big, "load gives back the same text"); test_check(_r.slot != undefined && _r.slot.size > 0, "with its slot"); }));
}, function() {
    newgrounds_save_clear(1, test_cb("clear", function(_r) { test_check(_r.success && _r.slot.empty, "clear a slot"); }));
}, function() {
    newgrounds_save_load(1, test_cb("load cleared", function(_r) { test_check(_r.success && _r.empty, "a cleared slot is empty"); }));
    // --- icons
    newgrounds_load_icon(101, test_cb("icon png", function(_r) { test_check(_r.success && sprite_exists(_r.sprite) && sprite_get_width(_r.sprite) == 64, "a PNG medal icon"); icon_a = _r.sprite; }));
    newgrounds_load_icon(101, test_cb("icon png twice", function(_r) { icon_b = _r.sprite; }));
    newgrounds_load_icon(102, test_cb("icon webp", function(_r) {
        if (web) test_check(_r.success && sprite_exists(_r.sprite), "a WebP icon in a browser");
        else test_check(_r.success || _r.error == NEWGROUNDS_ERROR_IMAGE, "a WebP icon here: " + (_r.success ? "shown" : "not readable (IMAGE)"));
    }));
}, function() {
    test_check(icon_a == icon_b && icon_a >= 0, "the same address gives the same sprite");
    newgrounds_load_icon(101, test_cb("icon cached", function(_r) { test_equal(_r.sprite, icon_a, "a loaded icon answers from the cache"); }));
    // --- a session that ends on the server
    mock({ cmd: "expire" });
}, function() {
    events = [];
    newgrounds_save_list(test_cb("expired", function(_r) { test_check(_r.error == NEWGROUNDS_ERROR_SESSION_EXPIRED && _r.error_code == 104, "an ended session (" + _r.error + ")"); }));
}, function() {
    test_wait(function() { return newgrounds_get_status() == NEWGROUNDS_STATUS_GUEST; });
}, function() {
    test_check(heard("session_lost") && newgrounds_get_status() == NEWGROUNDS_STATUS_GUEST, "session_lost, then a new guest session");
    test_check(!file_exists(__newgrounds_remember_file()), "with remember off nothing was kept");
    // --- remember me: sign in, stop, start again: still signed in, without Passport
    newgrounds_shutdown();
    test_check(start({ remember: true }), "init, remember on");
    test_wait(function() { return heard("ready"); });
}, function() {
    newgrounds_login(test_cb("login remember", function(_r) { test_check(_r.success, "signed in again"); }));
}, function() {
    test_check(file_exists(__newgrounds_remember_file()), "the session is remembered");
    newgrounds_shutdown();
    test_check(start({ remember: true }), "init again, remember on");
    test_wait(function() { return heard("ready"); });
}, function() {
    if (page_session == "") {
        test_check(newgrounds_is_signed_in(), "a remembered session signs in by itself");
    } else {
        // the page's own ?ngio_session_id= wins over a remembered session (it was signed out above)
        test_check(!newgrounds_is_signed_in() && newgrounds_get_session_id() != page_session, "the page's session wins over a remembered one");
    }
    events = [];
    newgrounds_logout(test_cb("logout", function(_r) { test_check(_r.success, "logout"); }));
}, function() {
    if (page_session == "") test_check(heard("signed_out"), "signed_out");
    test_check(!file_exists(__newgrounds_remember_file()), "logout forgets the remembered session");
    test_wait(function() { return newgrounds_get_status() == NEWGROUNDS_STATUS_GUEST; });
}, function() {
    test_equal(newgrounds_get_status(), NEWGROUNDS_STATUS_GUEST, "a guest after logout");
    // --- broken answers
    mock({ cmd: "fault", kind: "garbage" });
}, function() {
    newgrounds_ping(test_cb("garbage", function(_r) { test_equal(_r.error, NEWGROUNDS_ERROR_BAD_RESPONSE, "an answer that isn't JSON"); }));
}, function() {
    mock({ cmd: "fault", kind: "http500" });
}, function() {
    newgrounds_ping(test_cb("500", function(_r) { test_check(_r.error == NEWGROUNDS_ERROR_NETWORK && (_r.error_code == 500 || _r.error_code == 0), "http 500 (" + string(_r.error_code) + ")"); }));
}, function() {
    mock({ cmd: "fault", kind: "drop", count: 8 });   // macOS tries a dropped POST again by itself
}, function() {
    newgrounds_ping(test_cb("dropped", function(_r) { test_equal(_r.error, NEWGROUNDS_ERROR_NETWORK, "a dropped connection"); }));
}, function() {
    mock({ cmd: "clear_faults" });   // drops the runner didn't use (only some runners try again)
}, function() {
    mock({ cmd: "fault", kind: "delay", ms: 1500 });
}, function() {
    newgrounds_ping(test_cb("slow", function(_r) { test_check(_r.success, "a slow answer still arrives"); }));
    newgrounds_get_datetime(test_cb("behind slow", function(_r) { test_check(_r.success, "the call behind it too"); }));
}, function() {
    // --- an answer that never comes (timeout 3 s)
    newgrounds_shutdown();
    test_check(start({ timeout: 3, log_view: false }), "init with a 3 s timeout");   // no view request to take the fault below
    test_wait(function() { return heard("ready"); });
}, function() {
    // the connection drops after 8 s: the Linux runner sends nothing else while one request hangs
    mock({ cmd: "fault", kind: "hang", count: 3, ms: 8000 });   // (count: a runner may try again by itself)
}, function() {
    newgrounds_ping(test_cb("hang", function(_r) { test_equal(_r.error, NEWGROUNDS_ERROR_TIMEOUT, "no answer: TIMEOUT"); }));
}, function() {
    mock({ cmd: "clear_faults" });
}, function() {
    newgrounds_ping(test_cb("after hang", function(_r) { test_check(_r.success, "the next call works"); }));
}, function() {
    // --- shutdown while calls wait: each gets SHUTDOWN once
    newgrounds_ping(test_cb("shut 1", function(_r) { test_equal(_r.error, NEWGROUNDS_ERROR_SHUTDOWN, "a waiting call at shutdown"); }));
    newgrounds_medal_list(test_cb("shut 2", function(_r) { test_check(_r.error == NEWGROUNDS_ERROR_SHUTDOWN && array_length(_r.medals) == 0, "another waiting call"); }));
    newgrounds_login(test_cb("shut login", function(_r) { test_equal(_r.error, NEWGROUNDS_ERROR_SHUTDOWN, "a waiting login"); }));
    newgrounds_shutdown();
    test_check(!newgrounds_is_initialized() && newgrounds_get_status() == NEWGROUNDS_STATUS_OFF, "off");
}, function() {
    // --- other encryption settings: RC4 with hex
    mock({ cmd: "reset", config: { cipher: "rc4", encoder: "hex" } });
}, function() {
    test_check(start({ cipher: "rc4", encoder: "hex" }), "init with RC4 and hex");
    test_wait(function() { return heard("ready"); });
}, function() {
    newgrounds_login(test_cb("login rc4", function(_r) { test_check(_r.success, "signed in (RC4)"); }));
}, function() {
    newgrounds_medal_unlock(103, test_cb("unlock rc4", function(_r) { test_check(_r.success && _r.medal_score == 100, "unlock with RC4/hex"); }));
    newgrounds_score_post(201, 77, "rc4", test_cb("post rc4", function(_r) { test_check(_r.success && _r.score.value == 77, "score with RC4/hex"); }));
    newgrounds_save_set(3, "rc4 save 漢字", test_cb("save rc4", function(_r) { test_check(_r.success, "save with RC4/hex"); }));
}, function() {
    // --- a wrong key: Newgrounds can't open the secure calls
    newgrounds_shutdown();
    test_check(start({ key: "AAAAAAAAAAAAAAAAAAAAAA==", cipher: "aes", remember: true }), "init with the wrong key and cipher");
    test_wait(function() { return heard("ready"); });
}, function() {
    newgrounds_login(test_cb("login wrong key", function(_r) { test_check(_r.success, "signing in needs no encryption"); }));
}, function() {
    mock({ cmd: "clear_stats" });
    newgrounds_medal_unlock(102, test_cb("unlock wrong key", function(_r) { test_check(_r.error == NEWGROUNDS_ERROR_ENCRYPTION && _r.error_code == 201, "wrong key: ENCRYPTION (" + _r.error + ")"); }));
}, function() {
    // --- debug mode: Newgrounds checks but keeps nothing
    newgrounds_shutdown();
    mock({ cmd: "reset" });
}, function() {
    test_check(start({ debug: true, remember: true }), "init in debug mode");
    test_wait(function() { return heard("ready"); });
}, function() {
    newgrounds_login(test_cb("login debug", function(_r) { test_check(_r.success, "signed in (debug)"); }));
}, function() {
    newgrounds_save_set(2, "debug", test_cb("save debug", function(_r) { test_check(_r.success, "a save in debug mode"); }));
    newgrounds_medal_unlock(101, test_cb("unlock debug", function(_r) { test_check(_r.success, "an unlock in debug mode"); }));
}, function() {
    newgrounds_save_load(2, test_cb("load debug", function(_r) { test_check(_r.success && _r.empty, "nothing was really saved in debug mode"); }));
    newgrounds_log_event(string_repeat("long", 2000), test_cb("long event", function(_r) { test_check(!_r.success && _r.error == NEWGROUNDS_ERROR_BAD_ARGUMENT, "an 8000-letter event name is refused by the server"); }));
}, function() {
    newgrounds_logout(test_cb("logout end", function(_r) { test_check(_r.success, "logout at the end"); }));
}, function() {
    newgrounds_shutdown();
    mock({ cmd: "stats" }, function(_a) {
        test_equal(array_length(_a.stats.rules), 0, "no rule broken at the end");
        if (array_length(_a.stats.rules) > 0) test_log("TEST rules: " + json_stringify(_a.stats.rules));
        test_equal(_a.stats.secure, 1, "the medal went encrypted, the save plain");
    });
}];
test_begin(_steps);
log_pending = 0;
