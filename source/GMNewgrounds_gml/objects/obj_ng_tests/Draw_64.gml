var _u = ui_begin(#14161C);
var _t = global.gtest;
ui_text(_u.u, _u.u, "GMNewgrounds self-test", _u.u * 1.4, #FDC50F);
ui_text(_u.u, _u.u * 3.2, "passed " + string(_t.passed) + "   failed " + string(_t.failed) + "   step " + string(_t.at + 1) + " of " + string(array_length(_t.steps)), _u.u, _t.failed == 0 ? #9BE07A : #FF6B6B);
ui_text(_u.u, _u.u * 4.8, _t.over ? (_t.failed == 0 ? "RESULT=PASS" : "RESULT=FAIL") : "running against the pretend gateway...", _u.u, c_white);
