// String helpers over the builtin `str` type.
//
// Primitives (contains/startsWith/endsWith/indexOf/substring/toLower/
// toUpper/trim/reverse/byteAt/+ /comparisons) lower to the engine's
// __mu_str_* runtime. Everything below is composed Mu code on top —
// no new engine surface needed.

// usize max — indexOf returns this on miss (see muscr __mu_str_indexOf)
fn npos() usize { return 18446744073709551615usize; }

// ---- predicates ----

pub fn contains(s: str, needle: str) bool { return s.contains(needle); }
pub fn startsWith(s: str, prefix: str) bool { return s.startsWith(prefix); }
pub fn endsWith(s: str, suffix: str) bool { return s.endsWith(suffix); }
pub fn equals(a: str, b: str) bool { return a == b; }
pub fn isEmpty(s: str) bool { return s.len() == 0; }
pub fn len(s: str) usize { return s.len(); }

// first match index or npos()
pub fn indexOf(s: str, needle: str) usize { return s.indexOf(needle); }
// last match: scan forward keeping the last hit
pub fn lastIndexOf(s: str, needle: str) usize {
    var i = s.indexOf(needle);
    if (i == npos()) { return npos(); }
    var last = i;
    var from = i + needle.len();
    while (true) {
        var j = s.substring(from, s.len() - from).indexOf(needle);
        if (j == npos()) { return last; }
        last = from + j;
        from = last + needle.len();
    }
    return last;
}
// count non-overlapping occurrences
pub fn count(s: str, needle: str) usize {
    if (needle.len() == 0) { return 0; }
    var n = 0usize;
    var from = 0usize;
    while (from <= s.len()) {
        var j = s.substring(from, s.len() - from).indexOf(needle);
        if (j == npos()) { return n; }
        n = n + 1;
        from = from + j + needle.len();
    }
    return n;
}

// ---- views / case ----

pub fn substring(s: str, start: usize, count: usize) str { return s.substring(start, count); }
pub fn toLower(s: str) str { return s.toLower(); }
pub fn toUpper(s: str) str { return s.toUpper(); }
pub fn trim(s: str) str { return s.trim(); }
pub fn reverse(s: str) str { return s.reverse(); }
pub fn concat(a: str, b: str) str { return a + b; }

// first/last single-char strings; "" on empty
pub fn firstChar(s: str) str { return s.substring(0usize, 1usize); }
pub fn lastChar(s: str) str { return s.substring(s.len() - 1usize, 1usize); }
// char at index as a 1-char string ("" if out of range)
pub fn charAt(s: str, i: usize) str { return s.substring(i, 1usize); }

// ---- construction ----

// s repeated n times
pub fn repeat(s: str, n: usize) str {
    var out = "";
    var i = 0usize;
    while (i < n) { out = out + s; i = i + 1; }
    return out;
}
// pad to width with `pad` (single char expected; longer pads may exceed width)
pub fn padLeft(s: str, width: usize, pad: str) str {
    if (s.len() >= width) { return s; }
    var out = repeat(pad, width - s.len());
    out += s;
    return out;
}
pub fn padRight(s: str, width: usize, pad: str) str {
    if (s.len() >= width) { return s; }
    var out = s;
    out += repeat(pad, width - s.len());
    return out;
}
pub fn padCenter(s: str, width: usize, pad: str) str {
    if (s.len() >= width) { return s; }
    var d = width - s.len();
    var lp = d / 2;
    var rp = d - lp;
    var out = repeat(pad, lp);
    out += s;
    out += repeat(pad, rp);
    return out;
}

// ---- split / join ----

// split on a separator str
pub fn split(s: str, sep: str) Array<str> {
    var out: Array<str> = Array::new();
    if (s.len() == 0) { return out; }
    if (sep.len() == 0) {
        out.push(s);
        return out;
    }
    var from = 0usize;
    while (from <= s.len()) {
        var j = s.substring(from, s.len() - from).indexOf(sep);
        if (j == npos()) { break; }
        out.push(s.substring(from, j));
        from = from + j + sep.len();
    }
    out.push(s.substring(from, s.len() - from));
    return out;
}
pub fn splitChar(s: str, c: str) Array<str> { return split(s, c); }
pub fn lines(s: str) Array<str> { return split(s, "\n"); }
pub fn words(s: str) Array<str> { return split(s, " "); }

// join an Array<str> or str[] with a separator
pub fn join(parts: Array<str>, sep: str) str {
    var out = "";
    var i = 0usize;
    while (i < parts.len()) {
        if (i > 0) { out = out + sep; }
        out = out + parts.get(i);
        i = i + 1;
    }
    return out;
}
pub fn joinSlice(parts: str[], sep: str) str {
    var out = "";
    var i = 0usize;
    while (i < parts.len) {
        if (i > 0) { out = out + sep; }
        out = out + parts[i];
        i = i + 1;
    }
    return out;
}

// ---- replace / edit ----

// replace all occurrences of `from` with `to`
pub fn replace(s: str, from: str, to: str) str {
    if (from.len() == 0) { return s; }
    var out = "";
    var pos = 0usize;
    while (pos <= s.len()) {
        var j = s.substring(pos, s.len() - pos).indexOf(from);
        if (j == npos()) { break; }
        out += s.substring(pos, j);
        out += to;
        pos = pos + j + from.len();
    }
    out += s.substring(pos, s.len() - pos);
    return out;
}
// replace first occurrence only; returns s unchanged if absent
pub fn replaceFirst(s: str, from: str, to: str) str {
    var j = s.indexOf(from);
    if (j == npos()) { return s; }
    var head = s.substring(0usize, j);
    var tail = s.substring(j + from.len(), s.len() - j - from.len());
    head += to;
    head += tail;
    return head;
}
// remove all occurrences of `sub`
pub fn remove(s: str, sub: str) str { return replace(s, sub, ""); }
// keep only the first `count` chars
pub fn take(s: str, count: usize) str { return s.substring(0usize, count); }
// drop the first `count` chars
pub fn drop(s: str, count: usize) str {
    if (count >= s.len()) { return ""; }
    return s.substring(count, s.len() - count);
}
