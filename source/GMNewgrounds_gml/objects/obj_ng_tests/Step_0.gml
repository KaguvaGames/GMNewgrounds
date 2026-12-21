frames++;
test_step();
// send the new log lines to the pretend gateway every half second, and at once after RESULT
var _lines = variable_global_exists("test_lines") ? global.test_lines : [];
if (log_post < 0 && array_length(_lines) > log_sent && (frames mod 30 == 0 || global.gtest.over)) {
    var _n = array_length(_lines), _text = "";
    for (var i = log_sent; i < _n; i++) _text += _lines[i] + "\n";
    var _h = ds_map_create();
    _h[? "Content-Type"] = "text/plain; charset=utf-8";
    log_post = http_request(base + "/mock/log", "POST", _h, _text);
    ds_map_destroy(_h);
    log_pending = _n;
}
// leave once everything is out (native runs; a browser tab is closed by the harness)
if (global.gtest.over && log_post < 0 && log_sent >= array_length(_lines) && !web) {
    if (!variable_instance_exists(id, "end_at")) end_at = frames + 30;
    if (frames >= end_at) game_end();
}
