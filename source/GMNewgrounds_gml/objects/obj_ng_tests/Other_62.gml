// answers from the pretend gateway's control address and log
var _id = async_load[? "id"];
if (async_load[? "status"] > 0) exit;
if (_id == log_post) {
    log_post = -1;
    if (async_load[? "status"] == 0) log_sent = log_pending;
    exit;
}
var _k = string(_id);
var _fn = controls[$ _k];
if (_fn == undefined) exit;
variable_struct_remove(controls, _k);
var _a = undefined;
try { _a = json_parse(async_load[? "result"]); } catch (_e) { _a = undefined; }
if (!is_struct(_a)) { test_check(false, "the pretend gateway's control address answered (" + string(async_load[? "http_status"]) + ")"); _a = { stats: { rules: [], components: {}, max_batch: 0, logviews: 0, secure: 0 } }; }
_fn(_a);
