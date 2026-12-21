// GMNewgrounds demo: sign in with Passport, medals with their icons, scores, a cloud save, events and links.
if (ui_has_switch("autotest") || environment_get_variable("NEWGROUNDS_AUTOTEST") == "1") { room_goto(rm_tests); exit; }
web = os_browser != browser_not_a_browser;
mock = DEMO_APP_ID == "";
var _gw = web ? __newgrounds_js_param("gateway") : environment_get_variable("NEWGROUNDS_TEST_GATEWAY");
if (_gw == "") _gw = "http://127.0.0.1:18950/gateway_v3.php";
// made here, not inside the struct below: a function written in a struct literal belongs to that struct
var _on_event = function(_e) {
    ui_log("event: " + _e.type + (_e.type == "medal_unlocked" ? " " + _e.medal.name : ""));
    if (_e.type == "ready" || _e.type == "signed_in") refresh();
};
var _o = { on_event: _on_event, remember: true };
if (mock) _o.gateway = _gw;
newgrounds_init(mock ? "com.kaguva.gmnewgrounds:mock" : DEMO_APP_ID, mock ? "a2FndXZhLW1vY2sta2V5IQ==" : DEMO_KEY, _o);
ui_log(mock ? "No app id in scr_demo_config: using the pretend gateway" : "Connecting to Newgrounds...");
medals = [];
icons = {};
boards = [];
scores = [];
period = 0;
periods = [NEWGROUNDS_PERIOD_DAY, NEWGROUNDS_PERIOD_WEEK, NEWGROUNDS_PERIOD_MONTH, NEWGROUNDS_PERIOD_YEAR, NEWGROUNDS_PERIOD_ALL];
period_names = ["today", "this week", "this month", "this year", "all time"];
saves = 0;
host_ok = "?";

refresh = function() {
    newgrounds_medal_list(function(_r) {
        if (!_r.success) { ui_log("medals: " + _r.error); return; }
        medals = _r.medals;
        var _icons = icons;
        for (var i = 0; i < array_length(medals); i++) {
            var _id = medals[i].id;
            newgrounds_load_icon(_id, method({ table: _icons, key: string(_id) }, function(_ri) {
                if (_ri.success) table[$ key] = _ri.sprite; else ui_log("icon " + key + ": " + _ri.error);
            }));
        }
    });
    newgrounds_scoreboard_list(function(_r) { if (_r.success) { boards = _r.scoreboards; load_scores(); } });
    newgrounds_check_host(function(_r) { host_ok = _r.success ? (_r.host_approved ? "allowed" : "NOT allowed") : _r.error; });
};
board_id = function() { return DEMO_SCOREBOARD_ID != 0 ? DEMO_SCOREBOARD_ID : (array_length(boards) > 0 ? boards[0].id : 0); };
load_scores = function() {
    if (board_id() == 0) return;
    newgrounds_score_get(board_id(), { period: periods[period], limit: 5 }, function(_r) { if (_r.success) scores = _r.scores; else ui_log("scores: " + _r.error); });
};
