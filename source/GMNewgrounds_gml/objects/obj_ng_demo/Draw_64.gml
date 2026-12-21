var _u = ui_begin(#1B1D24), U = _u.u, W = _u.w, H = _u.h;
var _narrow = W < H;
var _x = U, _y = U * 0.6;
ui_text(_x, _y, "GMNewgrounds", U * 1.5, #FDC50F);
_y += U * 2.2;
var _names = ["off", "starting", "guest", "waiting for Passport", "signed in", "offline"];
var _st = _names[newgrounds_get_status()];
var _user = newgrounds_get_user();
ui_text(_x, _y, (_user != undefined ? _user.name + (_user.supporter ? " (supporter)" : "") : "Not signed in") + "  ·  " + _st + "  ·  host " + newgrounds_get_host() + " " + host_ok, U * 0.8, #C9D1DC, W - 2 * U);
_y += U * 1.5;
// buttons
var _bw = _narrow ? (W - 3 * U) / 2 : U * 7.5, _bh = U * 2, _gap = U * 0.5, _col = 0, _cols = _narrow ? 2 : 4, _bx = _x;
var _buttons = [
    [newgrounds_is_signed_in() ? "Sign out" : (newgrounds_get_status() == NEWGROUNDS_STATUS_WAITING ? "Cancel sign-in" : "Sign in"), #E8502E],
    ["Unlock medal", #3B7DD8], ["Post score", #3B7DD8], ["Scores: " + period_names[period], #4A5568],
    ["Save to cloud", #2F9E6E], ["Load from cloud", #2F9E6E], ["Log event", #4A5568], ["More games", #4A5568]];
for (var i = 0; i < array_length(_buttons); i++) {
    var _bxx = _bx + _col * (_bw + _gap);
    if (ui_button(_bxx, _y, _bw, _bh, _buttons[i][0], _buttons[i][1])) {
        switch (i) {
            case 0:
                if (newgrounds_is_signed_in()) newgrounds_logout(function(_r) { ui_log("signed out: " + (_r.success ? "ok" : _r.error)); });
                else if (newgrounds_get_status() == NEWGROUNDS_STATUS_WAITING) newgrounds_login_cancel();
                else newgrounds_login(function(_r) { ui_log(_r.success ? "Hello, " + _r.user.name : "sign-in: " + _r.error); });
                break;
            case 1:
                var _mid = DEMO_MEDAL_ID;
                if (_mid == 0) for (var k = 0; k < array_length(medals); k++) if (!medals[k].unlocked) { _mid = medals[k].id; break; }
                if (_mid == 0 && array_length(medals) > 0) _mid = medals[0].id;
                newgrounds_medal_unlock(_mid, function(_r) {
                    ui_log(_r.success ? "medal: " + _r.medal.name + (_r.already ? " (already)" : "") + ", " + string(_r.medal_score) + " points" : "unlock: " + _r.error);
                    if (_r.success) medals = newgrounds_medal_get_all();
                });
                break;
            case 2:
                newgrounds_score_post(board_id(), irandom_range(100, 99999), "demo", function(_r) { ui_log(_r.success ? "posted " + _r.score.formatted_value : "post: " + _r.error); if (_r.success) load_scores(); });
                break;
            case 3: period = (period + 1) mod 5; load_scores(); break;
            case 4:
                saves++;
                newgrounds_save_set(1, json_stringify({ saves: saves, when: date_datetime_string(date_current_datetime()) }), function(_r) { ui_log(_r.success ? "saved, " + string(_r.slot.size) + " bytes" : "save: " + _r.error); });
                break;
            case 5:
                newgrounds_save_load(1, function(_r) { ui_log(_r.success ? (_r.empty ? "slot 1 is empty" : "loaded: " + _r.data) : "load: " + _r.error); });
                break;
            case 6: newgrounds_log_event("play_start", function(_r) { ui_log("event: " + (_r.success ? "counted" : _r.error)); }); break;
            case 7: newgrounds_open_url(NEWGROUNDS_URL_MORE_GAMES); break;
        }
    }
    _col++;
    if (_col >= _cols) { _col = 0; _y += _bh + _gap; }
}
if (_col != 0) _y += _bh + _gap;
_y += U * 0.4;
// medals and scores side by side (stacked on a phone)
var _pw = _narrow ? W - 2 * U : (W - 3 * U) / 2;
var _py = _y, _sz = U * 2.2;
ui_text(_x, _py, "Medals", U, #FDC50F);
_py += U * 1.5;
for (var i = 0; i < array_length(medals) && i < 6; i++) {
    var _m = medals[i], _spr = icons[$ string(_m.id)];
    draw_set_alpha(_m.unlocked ? 1 : 0.35);
    if (_spr != undefined && sprite_exists(_spr)) draw_sprite_stretched(_spr, 0, _x, _py, _sz, _sz);
    else { draw_set_color(#3A3F4B); draw_rectangle(_x, _py, _x + _sz, _py + _sz, false); }
    draw_set_alpha(1);
    ui_text(_x + _sz + U * 0.5, _py, _m.name + "  (" + string(_m.value) + ")", U * 0.8, _m.unlocked ? c_white : #9AA4B2, _pw - _sz - U, fa_left, 1);
    ui_text(_x + _sz + U * 0.5, _py + U * 1.05, _m.secret && !_m.unlocked ? "secret" : _m.description, U * 0.65, #9AA4B2, _pw - _sz - U, fa_left, 1);
    _py += _sz + U * 0.4;
}
var _sx = _narrow ? _x : _x + _pw + U, _sy = _narrow ? _py + U * 0.5 : _y;
ui_text(_sx, _sy, "Scores, " + period_names[period], U, #FDC50F);
_sy += U * 1.5;
for (var i = 0; i < array_length(scores); i++) {
    ui_text(_sx, _sy, string(i + 1) + ". " + scores[i].user.name, U * 0.8, c_white);
    ui_text(_sx + _pw, _sy, scores[i].formatted_value, U * 0.8, #C9D1DC, -1, fa_right);
    _sy += U * 1.2;
}
ui_draw_log(_x, max(_py, _sy) + U * 0.5, W - 2 * U, H - max(_py, _sy) - U, U * 0.7);
