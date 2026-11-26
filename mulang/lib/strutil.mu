// String helpers over the builtin `str` type.
//
// `str` methods (contains/startsWith/endsWith/indexOf/substring/toLower/
// toUpper/trim) already lower to the engine's __mu_str_* runtime — these
// free functions give the same surface for functional-style use and for
// places a method call doesn't fit (callbacks, generic helpers).

// predicate wrappers — return the method result unchanged
pub fn contains(s: str, needle: str) bool { return s.contains(needle); }
pub fn startsWith(s: str, prefix: str) bool { return s.startsWith(prefix); }
pub fn endsWith(s: str, suffix: str) bool { return s.endsWith(suffix); }
pub fn indexOf(s: str, needle: str) usize { return s.indexOf(needle); }

// view/case wrappers — return new str values (views share parent bytes)
pub fn substring(s: str, start: usize, count: usize) str { return s.substring(start, count); }
pub fn toLower(s: str) str { return s.toLower(); }
pub fn toUpper(s: str) str { return s.toUpper(); }
pub fn trim(s: str) str { return s.trim(); }

// concat as a function (same lowering as `a + b`)
pub fn concat(a: str, b: str) str { return a + b; }

// length helpers
pub fn len(s: str) usize { return s.len(); }
pub fn isEmpty(s: str) bool { return s.len() == 0; }
