// GMNewgrounds: the few things GML can't do in a browser. Everything else (requests, encryption) is GML.
// Called only on HTML5, through the stand-ins in scripts/GMNewgrounds_API.

/// A parameter of the page's address ("" when missing), e.g. ngio_session_id, which Newgrounds adds to its game pages.
function __newgrounds_js_param_web(name) {
    try {
        var v = new URLSearchParams(window.location.search).get(String(name));
        return v == null ? "" : String(v);
    } catch (e) {
        return "";
    }
}

/// Text -> an array of its UTF-8 bytes (GML arrays are JavaScript arrays on HTML5). The HTML5 runner writes emoji into
/// buffers in its own way, and string_byte_length counts them differently, so the browser makes the bytes.
function __newgrounds_js_utf8_web(text) {
    try {
        return Array.from(new TextEncoder().encode(String(text)));
    } catch (e) {
        return [];
    }
}

/// Base64 of UTF-8 bytes -> text. The HTML5 runner's buffer_read(buffer_string) gives "" for some letters (emoji).
function __newgrounds_js_from_utf8_web(b64) {
    try {
        var bin = atob(String(b64)), bytes = new Uint8Array(bin.length);
        for (var i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
        return new TextDecoder("utf-8").decode(bytes);
    } catch (e) {
        return "";
    }
}

/// The host name, as Newgrounds' own JavaScript library sends it.
function __newgrounds_js_host_web() {
    try {
        var l = window.location;
        if (l.hostname) return String(l.hostname).toLowerCase();
        if (String(l.href).indexOf("file:") == 0) return "<LocalHost>";
        return "<Unknown>";
    } catch (e) {
        return "<AppView>";
    }
}

var __newgrounds_waiting_url = null;
var __newgrounds_armed = false;

function __newgrounds_open_waiting(ev) {
    if (!__newgrounds_waiting_url) return;
    var url = __newgrounds_waiting_url;
    __newgrounds_waiting_url = null;
    try { window.open(url, "_blank"); } catch (e) {}
}

/// Opens a new tab. Browsers block tabs that no press opened: then it opens on the next press or key (returns 0).
function __newgrounds_js_open_web(url) {
    var w = null;
    try { w = window.open(String(url), "_blank"); } catch (e) { w = null; }
    if (w) { __newgrounds_waiting_url = null; return 1; }
    __newgrounds_waiting_url = String(url);
    if (!__newgrounds_armed) {
        __newgrounds_armed = true;
        // pointerup / touchend / keyup count as a press for window.open in every browser
        ["pointerup", "touchend", "mouseup", "keyup"].forEach(function (t) { window.addEventListener(t, __newgrounds_open_waiting, true); });
    }
    return 0;
}
