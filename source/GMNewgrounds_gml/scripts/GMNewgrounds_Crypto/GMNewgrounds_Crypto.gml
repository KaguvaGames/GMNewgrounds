// GMNewgrounds: the encryption Newgrounds.io asks for, in plain GML (works the same on every platform, HTML5 too).
// AES-128-CBC with PKCS#7 padding and a fresh 16-byte IV in front, or RC4; then Base64 or hex. Byte arrays throughout.
// Newgrounds says it plainly: this only hides the traffic, it is no protection. Never send secrets with it.

/// AES-128-CBC. _key and _iv: arrays of 16 bytes. _data: array of bytes. Returns the encrypted bytes (padded).
function __newgrounds_aes128_cbc(_key, _iv, _data) {
    var _w = __newgrounds_aes_expand(_key);
    var _n = array_length(_data), _pad = 16 - (_n mod 16);
    var _in = array_create(_n + _pad, _pad);
    array_copy(_in, 0, _data, 0, _n);
    var _out = array_create(_n + _pad, 0);
    var _prev = array_create(16, 0);
    array_copy(_prev, 0, _iv, 0, 16);
    var _block = array_create(16, 0);
    for (var _b = 0; _b < _n + _pad; _b += 16) {
        for (var i = 0; i < 16; i++) _block[i] = _in[_b + i] ^ _prev[i];
        __newgrounds_aes_block(_w, _block);
        array_copy(_out, _b, _block, 0, 16);
        array_copy(_prev, 0, _block, 0, 16);
    }
    return _out;
}

/// AES-128 decryption of CBC data with PKCS#7 padding (the tests use it; the API never needs it). undefined when broken.
function __newgrounds_aes128_cbc_decrypt(_key, _iv, _data) {
    var _n = array_length(_data);
    if (_n == 0 || (_n mod 16) != 0) return undefined;
    var _w = __newgrounds_aes_expand(_key);
    var _out = array_create(_n, 0), _prev = array_create(16, 0), _block = array_create(16, 0), _keep = array_create(16, 0);
    array_copy(_prev, 0, _iv, 0, 16);
    for (var _b = 0; _b < _n; _b += 16) {
        array_copy(_block, 0, _data, _b, 16);
        array_copy(_keep, 0, _block, 0, 16);
        __newgrounds_aes_block_inv(_w, _block);
        for (var i = 0; i < 16; i++) _out[_b + i] = _block[i] ^ _prev[i];
        array_copy(_prev, 0, _keep, 0, 16);
    }
    var _pad = _out[_n - 1];
    if (_pad < 1 || _pad > 16) return undefined;
    for (var i = _n - _pad; i < _n; i++) if (_out[i] != _pad) return undefined;
    array_resize(_out, _n - _pad);
    return _out;
}

function __newgrounds_aes_sbox() {
    static _s = [
        0x63,0x7c,0x77,0x7b,0xf2,0x6b,0x6f,0xc5,0x30,0x01,0x67,0x2b,0xfe,0xd7,0xab,0x76,0xca,0x82,0xc9,0x7d,0xfa,0x59,0x47,0xf0,0xad,0xd4,0xa2,0xaf,0x9c,0xa4,0x72,0xc0,
        0xb7,0xfd,0x93,0x26,0x36,0x3f,0xf7,0xcc,0x34,0xa5,0xe5,0xf1,0x71,0xd8,0x31,0x15,0x04,0xc7,0x23,0xc3,0x18,0x96,0x05,0x9a,0x07,0x12,0x80,0xe2,0xeb,0x27,0xb2,0x75,
        0x09,0x83,0x2c,0x1a,0x1b,0x6e,0x5a,0xa0,0x52,0x3b,0xd6,0xb3,0x29,0xe3,0x2f,0x84,0x53,0xd1,0x00,0xed,0x20,0xfc,0xb1,0x5b,0x6a,0xcb,0xbe,0x39,0x4a,0x4c,0x58,0xcf,
        0xd0,0xef,0xaa,0xfb,0x43,0x4d,0x33,0x85,0x45,0xf9,0x02,0x7f,0x50,0x3c,0x9f,0xa8,0x51,0xa3,0x40,0x8f,0x92,0x9d,0x38,0xf5,0xbc,0xb6,0xda,0x21,0x10,0xff,0xf3,0xd2,
        0xcd,0x0c,0x13,0xec,0x5f,0x97,0x44,0x17,0xc4,0xa7,0x7e,0x3d,0x64,0x5d,0x19,0x73,0x60,0x81,0x4f,0xdc,0x22,0x2a,0x90,0x88,0x46,0xee,0xb8,0x14,0xde,0x5e,0x0b,0xdb,
        0xe0,0x32,0x3a,0x0a,0x49,0x06,0x24,0x5c,0xc2,0xd3,0xac,0x62,0x91,0x95,0xe4,0x79,0xe7,0xc8,0x37,0x6d,0x8d,0xd5,0x4e,0xa9,0x6c,0x56,0xf4,0xea,0x65,0x7a,0xae,0x08,
        0xba,0x78,0x25,0x2e,0x1c,0xa6,0xb4,0xc6,0xe8,0xdd,0x74,0x1f,0x4b,0xbd,0x8b,0x8a,0x70,0x3e,0xb5,0x66,0x48,0x03,0xf6,0x0e,0x61,0x35,0x57,0xb9,0x86,0xc1,0x1d,0x9e,
        0xe1,0xf8,0x98,0x11,0x69,0xd9,0x8e,0x94,0x9b,0x1e,0x87,0xe9,0xce,0x55,0x28,0xdf,0x8c,0xa1,0x89,0x0d,0xbf,0xe6,0x42,0x68,0x41,0x99,0x2d,0x0f,0xb0,0x54,0xbb,0x16];
    return _s;
}

function __newgrounds_aes_inv_sbox() {
    static _inv = undefined;
    if (_inv == undefined) {
        var _s = __newgrounds_aes_sbox();
        _inv = array_create(256, 0);
        for (var i = 0; i < 256; i++) _inv[_s[i]] = i;
    }
    return _inv;
}

function __newgrounds_xtime(_b) { return ((_b << 1) ^ ((_b & 0x80) != 0 ? 0x1b : 0)) & 0xff; }

/// GF(2^8) product, for the inverse mix.
function __newgrounds_gmul(_a, _b) {
    var _p = 0;
    for (var i = 0; i < 8; i++) {
        if ((_b & 1) != 0) _p = _p ^ _a;
        _a = __newgrounds_xtime(_a);
        _b = _b >> 1;
    }
    return _p;
}

/// The 176 bytes of round keys.
function __newgrounds_aes_expand(_key) {
    var _s = __newgrounds_aes_sbox();
    var _w = array_create(176, 0);
    array_copy(_w, 0, _key, 0, 16);
    var _rcon = 1, _t = array_create(4, 0);
    for (var i = 16; i < 176; i += 4) {
        for (var k = 0; k < 4; k++) _t[k] = _w[i - 4 + k];
        if ((i mod 16) == 0) {
            var _first = _t[0];
            _t[0] = _s[_t[1]] ^ _rcon;
            _t[1] = _s[_t[2]];
            _t[2] = _s[_t[3]];
            _t[3] = _s[_first];
            _rcon = __newgrounds_xtime(_rcon);
        }
        for (var k = 0; k < 4; k++) _w[i + k] = _w[i - 16 + k] ^ _t[k];
    }
    return _w;
}

/// Encrypts one 16-byte block in place. The state is column by column, as in FIPS-197.
/// One block, in place. Written out without inner loops or calls: a big cloud save has thousands of blocks.
/// _s2 and _s3 are the S-box times 2 and times 3.
function __newgrounds_aes_block(_w, _st) {
    static _s = __newgrounds_aes_sbox();
    static _s2 = array_map(_s, function(_v) { return __newgrounds_xtime(_v); });
    static _s3 = array_map(_s, function(_v) { return __newgrounds_xtime(_v) ^ _v; });
    var _a0 = _st[0] ^ _w[0], _a1 = _st[1] ^ _w[1], _a2 = _st[2] ^ _w[2], _a3 = _st[3] ^ _w[3], _a4 = _st[4] ^ _w[4], _a5 = _st[5] ^ _w[5], _a6 = _st[6] ^ _w[6], _a7 = _st[7] ^ _w[7], _a8 = _st[8] ^ _w[8], _a9 = _st[9] ^ _w[9], _a10 = _st[10] ^ _w[10], _a11 = _st[11] ^ _w[11], _a12 = _st[12] ^ _w[12], _a13 = _st[13] ^ _w[13], _a14 = _st[14] ^ _w[14], _a15 = _st[15] ^ _w[15];
    var _b0, _b1, _b2, _b3, _b4, _b5, _b6, _b7, _b8, _b9, _b10, _b11, _b12, _b13, _b14, _b15;
    for (var _o = 16; _o < 160; _o += 16) {
        _b0 = _s2[_a0] ^ _s3[_a5] ^ _s[_a10] ^ _s[_a15] ^ _w[_o + 0];
        _b1 = _s[_a0] ^ _s2[_a5] ^ _s3[_a10] ^ _s[_a15] ^ _w[_o + 1];
        _b2 = _s[_a0] ^ _s[_a5] ^ _s2[_a10] ^ _s3[_a15] ^ _w[_o + 2];
        _b3 = _s3[_a0] ^ _s[_a5] ^ _s[_a10] ^ _s2[_a15] ^ _w[_o + 3];
        _b4 = _s2[_a4] ^ _s3[_a9] ^ _s[_a14] ^ _s[_a3] ^ _w[_o + 4];
        _b5 = _s[_a4] ^ _s2[_a9] ^ _s3[_a14] ^ _s[_a3] ^ _w[_o + 5];
        _b6 = _s[_a4] ^ _s[_a9] ^ _s2[_a14] ^ _s3[_a3] ^ _w[_o + 6];
        _b7 = _s3[_a4] ^ _s[_a9] ^ _s[_a14] ^ _s2[_a3] ^ _w[_o + 7];
        _b8 = _s2[_a8] ^ _s3[_a13] ^ _s[_a2] ^ _s[_a7] ^ _w[_o + 8];
        _b9 = _s[_a8] ^ _s2[_a13] ^ _s3[_a2] ^ _s[_a7] ^ _w[_o + 9];
        _b10 = _s[_a8] ^ _s[_a13] ^ _s2[_a2] ^ _s3[_a7] ^ _w[_o + 10];
        _b11 = _s3[_a8] ^ _s[_a13] ^ _s[_a2] ^ _s2[_a7] ^ _w[_o + 11];
        _b12 = _s2[_a12] ^ _s3[_a1] ^ _s[_a6] ^ _s[_a11] ^ _w[_o + 12];
        _b13 = _s[_a12] ^ _s2[_a1] ^ _s3[_a6] ^ _s[_a11] ^ _w[_o + 13];
        _b14 = _s[_a12] ^ _s[_a1] ^ _s2[_a6] ^ _s3[_a11] ^ _w[_o + 14];
        _b15 = _s3[_a12] ^ _s[_a1] ^ _s[_a6] ^ _s2[_a11] ^ _w[_o + 15];
        _a0 = _b0; _a1 = _b1; _a2 = _b2; _a3 = _b3; _a4 = _b4; _a5 = _b5; _a6 = _b6; _a7 = _b7; _a8 = _b8; _a9 = _b9; _a10 = _b10; _a11 = _b11; _a12 = _b12; _a13 = _b13; _a14 = _b14; _a15 = _b15;
    }
    _st[@ 0] = _s[_a0] ^ _w[160];
    _st[@ 1] = _s[_a5] ^ _w[161];
    _st[@ 2] = _s[_a10] ^ _w[162];
    _st[@ 3] = _s[_a15] ^ _w[163];
    _st[@ 4] = _s[_a4] ^ _w[164];
    _st[@ 5] = _s[_a9] ^ _w[165];
    _st[@ 6] = _s[_a14] ^ _w[166];
    _st[@ 7] = _s[_a3] ^ _w[167];
    _st[@ 8] = _s[_a8] ^ _w[168];
    _st[@ 9] = _s[_a13] ^ _w[169];
    _st[@ 10] = _s[_a2] ^ _w[170];
    _st[@ 11] = _s[_a7] ^ _w[171];
    _st[@ 12] = _s[_a12] ^ _w[172];
    _st[@ 13] = _s[_a1] ^ _w[173];
    _st[@ 14] = _s[_a6] ^ _w[174];
    _st[@ 15] = _s[_a11] ^ _w[175];
}

function __newgrounds_aes_block_inv(_w, _st) {
    var _si = __newgrounds_aes_inv_sbox();
    for (var i = 0; i < 16; i++) _st[i] = _st[i] ^ _w[160 + i];
    for (var _r = 9; _r >= 0; _r--) {
        // inverse shift rows
        var _t = _st[13]; _st[13] = _st[9]; _st[9] = _st[5]; _st[5] = _st[1]; _st[1] = _t;
        _t = _st[2]; _st[2] = _st[10]; _st[10] = _t;
        _t = _st[6]; _st[6] = _st[14]; _st[14] = _t;
        _t = _st[7]; _st[7] = _st[11]; _st[11] = _st[15]; _st[15] = _st[3]; _st[3] = _t;
        for (var i = 0; i < 16; i++) _st[i] = _si[_st[i]];
        var _o = _r * 16;
        for (var i = 0; i < 16; i++) _st[i] = _st[i] ^ _w[_o + i];
        if (_r > 0) {
            for (var c = 0; c < 16; c += 4) {
                var _a0 = _st[c], _a1 = _st[c + 1], _a2 = _st[c + 2], _a3 = _st[c + 3];
                _st[c] = __newgrounds_gmul(_a0, 14) ^ __newgrounds_gmul(_a1, 11) ^ __newgrounds_gmul(_a2, 13) ^ __newgrounds_gmul(_a3, 9);
                _st[c + 1] = __newgrounds_gmul(_a0, 9) ^ __newgrounds_gmul(_a1, 14) ^ __newgrounds_gmul(_a2, 11) ^ __newgrounds_gmul(_a3, 13);
                _st[c + 2] = __newgrounds_gmul(_a0, 13) ^ __newgrounds_gmul(_a1, 9) ^ __newgrounds_gmul(_a2, 14) ^ __newgrounds_gmul(_a3, 11);
                _st[c + 3] = __newgrounds_gmul(_a0, 11) ^ __newgrounds_gmul(_a1, 13) ^ __newgrounds_gmul(_a2, 9) ^ __newgrounds_gmul(_a3, 14);
            }
        }
    }
}

/// RC4 (the same function encrypts and decrypts). _key and _data: byte arrays.
function __newgrounds_rc4(_key, _data) {
    var _s = array_create(256, 0), _kn = array_length(_key);
    for (var i = 0; i < 256; i++) _s[i] = i;
    var j = 0;
    if (_kn > 0) {
        for (var i = 0; i < 256; i++) {
            j = (j + _s[i] + _key[i mod _kn]) & 0xff;
            var _t = _s[i]; _s[i] = _s[j]; _s[j] = _t;
        }
    }
    var _n = array_length(_data), _out = array_create(_n, 0), a = 0;
    j = 0;
    for (var k = 0; k < _n; k++) {
        a = (a + 1) & 0xff;
        j = (j + _s[a]) & 0xff;
        var _t = _s[a]; _s[a] = _s[j]; _s[j] = _t;
        _out[k] = _data[k] ^ _s[(_s[a] + _s[j]) & 0xff];
    }
    return _out;
}

/// Random bytes for the IV, from GMNewgrounds' own generator (never the game's random(), so a game's
/// random_set_seed sequence stays as it was). Not cryptographic, which Newgrounds' scheme doesn't need.
function __newgrounds_random_bytes(_n) {
    static _st = { s: undefined, i: 0, j: 0, count: 0 };
    if (_st.s == undefined) {
        var _seed = __newgrounds_utf8(string(current_time) + "|" + string(get_timer()) + "|" + string(date_current_datetime()) + "|" + string(current_second) + string(fps_real));
        _st.s = array_create(256, 0);
        for (var i = 0; i < 256; i++) _st.s[i] = i;
        var j = 0, _kn = array_length(_seed);
        for (var i = 0; i < 256; i++) {
            j = (j + _st.s[i] + _seed[i mod _kn]) & 0xff;
            var _t = _st.s[i]; _st.s[i] = _st.s[j]; _st.s[j] = _t;
        }
        repeat (768) __newgrounds_random_bytes_next(_st);   // drop the weak start of RC4
    }
    // stir in the time of every call, so two games started in the same millisecond still part ways
    _st.count++;
    var _mix = (get_timer() + _st.count) & 0xff;
    _st.j = (_st.j + _mix) & 0xff;
    var _out = array_create(_n, 0);
    for (var k = 0; k < _n; k++) _out[k] = __newgrounds_random_bytes_next(_st);
    return _out;
}

function __newgrounds_random_bytes_next(_st) {
    _st.i = (_st.i + 1) & 0xff;
    _st.j = (_st.j + _st.s[_st.i]) & 0xff;
    var _t = _st.s[_st.i]; _st.s[_st.i] = _st.s[_st.j]; _st.s[_st.j] = _t;
    return _st.s[(_st.s[_st.i] + _st.s[_st.j]) & 0xff];
}

/// Text -> its UTF-8 bytes.
function __newgrounds_utf8(_text) {
    if (_text == "") return [];
    if (os_browser != browser_not_a_browser) {
        // the HTML5 runner writes emoji into a buffer in its own way: the browser makes the UTF-8 bytes, as an array
        return __newgrounds_js_utf8(_text);
    }
    var _b = buffer_create(max(1, string_byte_length(_text)), buffer_grow, 1);
    buffer_write(_b, buffer_text, _text);
    var _n = buffer_tell(_b), _out = array_create(_n, 0);
    buffer_seek(_b, buffer_seek_start, 0);
    for (var i = 0; i < _n; i++) _out[i] = buffer_read(_b, buffer_u8);
    buffer_delete(_b);
    return _out;
}

/// UTF-8 bytes -> text.
function __newgrounds_from_utf8(_bytes) {
    var _n = array_length(_bytes);
    if (_n == 0) return "";
    // the HTML5 runner reads some letters (emoji) out of a buffer as "": the browser decodes them instead
    if (os_browser != browser_not_a_browser) return __newgrounds_js_from_utf8(__newgrounds_base64(_bytes));
    var _b = buffer_create(_n + 1, buffer_fixed, 1);
    for (var i = 0; i < _n; i++) buffer_write(_b, buffer_u8, _bytes[i]);
    buffer_write(_b, buffer_u8, 0);
    buffer_seek(_b, buffer_seek_start, 0);
    var _s = buffer_read(_b, buffer_string);
    buffer_delete(_b);
    return _s;
}

function __newgrounds_base64(_bytes) {
    var _n = array_length(_bytes);
    if (_n == 0) return "";
    var _b = buffer_create(_n, buffer_fixed, 1);
    for (var i = 0; i < _n; i++) buffer_write(_b, buffer_u8, _bytes[i]);
    var _s = buffer_base64_encode(_b, 0, _n);
    buffer_delete(_b);
    return _s;
}

/// Base64 -> bytes. Spaces and line ends are ignored; URL-safe letters (- _) and missing padding are accepted.
/// undefined when the text isn't Base64.
function __newgrounds_unbase64(_text) {
    var _t = string_replace_all(string_replace_all(string_replace_all(string_replace_all(_text, " ", ""), "\n", ""), "\r", ""), "\t", "");
    _t = string_replace_all(string_replace_all(_t, "-", "+"), "_", "/");
    var _len = string_length(_t);
    if (_len == 0) return [];
    var _abc = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    var _out = [], _acc = 0, _bits = 0, _ended = false;
    for (var i = 1; i <= _len; i++) {
        var _c = string_char_at(_t, i);
        if (_c == "=") { _ended = true; continue; }
        if (_ended) return undefined;
        var _v = string_pos(_c, _abc) - 1;
        if (_v < 0) return undefined;
        _acc = ((_acc << 6) | _v) & 0xffffff;
        _bits += 6;
        if (_bits >= 8) {
            _bits -= 8;
            array_push(_out, (_acc >> _bits) & 0xff);
        }
    }
    if (_bits >= 6) return undefined;   // a lone letter at the end
    return _out;
}

function __newgrounds_hex(_bytes) {
    static _d = "0123456789abcdef";
    var _n = array_length(_bytes);
    var _b = buffer_create(_n * 2 + 1, buffer_fixed, 1);
    for (var i = 0; i < _n; i++) {
        buffer_write(_b, buffer_u8, ord(string_char_at(_d, (_bytes[i] >> 4) + 1)));
        buffer_write(_b, buffer_u8, ord(string_char_at(_d, (_bytes[i] & 15) + 1)));
    }
    buffer_write(_b, buffer_u8, 0);
    buffer_seek(_b, buffer_seek_start, 0);
    var _s = buffer_read(_b, buffer_string);
    buffer_delete(_b);
    return _s;
}

/// Hex -> bytes, undefined when it isn't hex.
function __newgrounds_unhex(_text) {
    var _t = string_lower(_text), _len = string_length(_t);
    if ((_len mod 2) != 0) return undefined;
    var _out = array_create(_len div 2, 0);
    for (var i = 0; i < _len div 2; i++) {
        var _hi = string_pos(string_char_at(_t, i * 2 + 1), "0123456789abcdef") - 1;
        var _lo = string_pos(string_char_at(_t, i * 2 + 2), "0123456789abcdef") - 1;
        if (_hi < 0 || _lo < 0) return undefined;
        _out[i] = _hi * 16 + _lo;
    }
    return _out;
}

/// Text -> application/x-www-form-urlencoded value (every byte that isn't A-Z a-z 0-9 - _ . ~ becomes %XX).
function __newgrounds_urlencode(_text) {
    static _codes = undefined;   // byte -> 0 (stays as it is) or its two hex letters
    if (_codes == undefined) {
        _codes = array_create(256, 0);
        var _d = "0123456789ABCDEF";
        for (var i = 0; i < 256; i++) {
            if ((i >= 48 && i <= 57) || (i >= 65 && i <= 90) || (i >= 97 && i <= 122) || i == 45 || i == 95 || i == 46 || i == 126) continue;
            _codes[i] = ord(string_char_at(_d, (i >> 4) + 1)) | (ord(string_char_at(_d, (i & 15) + 1)) << 8);
        }
    }
    var _bytes = __newgrounds_utf8(_text), _n = array_length(_bytes);
    var _dst = buffer_create(_n * 3 + 1, buffer_fixed, 1);
    for (var i = 0; i < _n; i++) {
        var _c = _bytes[i], _h = _codes[_c];
        if (_h == 0) {
            buffer_write(_dst, buffer_u8, _c);
        } else {
            buffer_write(_dst, buffer_u8, 37);
            buffer_write(_dst, buffer_u16, _h);
        }
    }
    buffer_write(_dst, buffer_u8, 0);
    buffer_seek(_dst, buffer_seek_start, 0);
    var _s = buffer_read(_dst, buffer_string);
    buffer_delete(_dst);
    return _s;
}

/// The "secure" text Newgrounds wants for one call: JSON -> cipher -> encoder.
/// _cipher "aes" (IV in front), "rc4" or "none"; _encoder "base64" or "hex".
function __newgrounds_seal(_json, _key, _cipher, _encoder) {
    var _plain = __newgrounds_utf8(_json), _bytes;
    if (_cipher == "aes") {
        var _iv = __newgrounds_random_bytes(16);
        var _ct = __newgrounds_aes128_cbc(_key, _iv, _plain);
        _bytes = array_create(16 + array_length(_ct), 0);
        array_copy(_bytes, 0, _iv, 0, 16);
        array_copy(_bytes, 16, _ct, 0, array_length(_ct));
    } else if (_cipher == "rc4") {
        _bytes = __newgrounds_rc4(_key, _plain);
    } else {
        _bytes = _plain;
    }
    return _encoder == "hex" ? __newgrounds_hex(_bytes) : __newgrounds_base64(_bytes);
}

/// The other way round (for the tests). undefined when it can't be opened.
function __newgrounds_unseal(_text, _key, _cipher, _encoder) {
    var _bytes = _encoder == "hex" ? __newgrounds_unhex(_text) : __newgrounds_unbase64(_text);
    if (_bytes == undefined) return undefined;
    if (_cipher == "aes") {
        if (array_length(_bytes) < 32) return undefined;
        var _iv = array_create(16, 0), _ct = array_create(array_length(_bytes) - 16, 0);
        array_copy(_iv, 0, _bytes, 0, 16);
        array_copy(_ct, 0, _bytes, 16, array_length(_ct));
        _bytes = __newgrounds_aes128_cbc_decrypt(_key, _iv, _ct);
        if (_bytes == undefined) return undefined;
    } else if (_cipher == "rc4") {
        _bytes = __newgrounds_rc4(_key, _bytes);
    }
    return __newgrounds_from_utf8(_bytes);
}
