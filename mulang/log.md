# `log(...)` — compile-time-unrolled engine logging

A built-in variadic-looking call that the compiler lowers to a sequence of
typed `__mu_log_*` intrinsic calls. The engine implements the intrinsics;
Mu code never sees them.

```
log(1);
log("hello", 43, 1024f64);
log(true, 'x', 3.5f32);
```

## 1. Why unrolled calls, not a format string

- **No format engine in Mu.** `println("{}", x)` style requires a
  comptime format-string interpreter, allocation for pieces, and a
  mini-language inside strings. `log` args are *values* — the compiler
  already knows each static type, so it picks the right entry point at
  compile time. Zero runtime parsing, zero formatting code in the
  language.
- **Type-directed output.** `log(43)` prints `43`; `log(43u8)` can print
  `43` too — the *engine* decides per-type rendering (hex for pointers,
  quotes for strings, etc.). The script doesn't care.
- **Strings print literally.** `log("a={} b")` outputs `a={} b` —
  `log` never interprets `{}` or `%`. If you want formatting, the engine
  provides `@extern` format functions; `log` is the debug tap, not the
  printf.

## 2. Surface syntax

`log`
```
log();                  // just a newline
log(expr);              // one value
log(expr, expr, ...);   // any number of args, any mix of supported types
```

- Statement position only (it returns `void`; using it as a value is a
  type error).
- Arguments are arbitrary expressions — evaluated **left to right**, each
  exactly once.
- A user-defined `fn log` shadows the built-in for that scope (normal
  name resolution); the built-in is only the fallback when no `log`
  binding exists.
- `log` is not `println`: `println` is an engine binding with whatever
  signature the engine registers; `log` is a *compiler intrinsic* — its
  lowering is fixed by this document and cannot be overridden per-engine.
  Engines that want rich output implement the `__mu_log_*` entry points.

## 3. Lowering

For each argument, the compiler emits one call to the type-matched
intrinsic, then a single line terminator:

```
log("hello", 43, 1024f64);
```

descends to (conceptually — real names per §5):

```
__mu_log_str("hello");
__mu_log_i32(43);
__mu_log_f64(1024.0);
__mu_log_nl();
```

`log()` with no args emits just `__mu_log_nl();`.

Evaluation order is preserved: arg expressions evaluate in order, each
intrinsic call happens immediately after its argument's value is
produced, and `__mu_log_nl` runs last. If an argument expression traps
(bounds check, `__mu_trap`), earlier arguments have already been logged —
matching "each arg is its own call" semantics. There is no buffering and
no rollback.

## 4. Type coverage

| Mu type | intrinsic | notes |
|---|---|---|
| `i8 i16 i32 i64` | `__mu_log_i8/16/32/64` | decimal |
| `u8 u16 u32 u64 usize` | `__mu_log_u8/16/32/64/size` | decimal |
| `isize` | `__mu_log_isize` | decimal |
| `f32 f64` | `__mu_log_f32/f64` | engine chooses `%g`-style shortest round-trip |
| `bool` | `__mu_log_bool` | `true`/`false` |
| `char` | `__mu_log_char` | the character, engine decides quoting |
| `str` | `__mu_log_str` | fat pointer `{ptr,len}` — engine reads `len`, never NUL-scans |
| `cstr`/raw `ptr` | `__mu_log_ptr` | hex address |
| `Option<T>`/`Result` | `__mu_log_opt`/`__mu_log_res` | engine prints `Some(..)`/`Ok(..)` shell; payload via a second intrinsic or hex dump — v1 may print discriminant only |
| aggregates (`struct`, `Array<T>`, tuples, variants) | — | **compile error** in v1 (see §6) |

Width variants exist so the engine can print the *exact* type — no
implicit widening before the call. `i32` stays `i32`; the intrinsic
signature uses the matching scalar IR type.

## 5. Intrinsic signatures

All are `@dynlink` externs (see `dynlink.md`) — mangled Mu names would be
noise; these are engine ABI, declared once in the prelude/library:

```mu
@dynlink fn __mu_log_i8(v: i8);
@dynlink fn __mu_log_i16(v: i16);
@dynlink fn __mu_log_i32(v: i32);
@dynlink fn __mu_log_i64(v: i64);
@dynlink fn __mu_log_u8(v: u8);
@dynlink fn __mu_log_u16(v: u16);
@dynlink fn __mu_log_u32(v: u32);
@dynlink fn __mu_log_u64(v: u64);
@dynlink fn __mu_log_usize(v: usize);
@dynlink fn __mu_log_isize(v: isize);
@dynlink fn __mu_log_f32(v: f32);
@dynlink fn __mu_log_f64(v: f64);
@dynlink fn __mu_log_bool(v: bool);
@dynlink fn __mu_log_char(v: char);
@dynlink fn __mu_log_str(v: str);
@dynlink fn __mu_log_ptr(v: ptr);
@dynlink fn __mu_log_nl();
```

(`no_mangle` on each — the `__mu_` prefix is the engine contract.)

Argument separation: each intrinsic writes its value followed by **one
space**; `__mu_log_nl` writes the newline and flushes the line. Engines
may instead treat each call as an independent log event — the contract is
only "concatenation of the calls produces the line," so engines should
buffer per `__mu_log_nl`.

## 6. Aggregates — deliberate v1 exclusion

`log(myStruct)` is a **compile error** (new E04xx): there is no
reflection in v1, so the compiler cannot know field names/types at the
`log` call. Options, in order of likely adoption:

1. User logs fields: `log(s.x, s.y, s.name)` — works today.
2. `@derive(log)` / `@log` attribute on structs later — compiler
   synthesizes `__mu_log_struct_<mangled>` that logs fields in order.
3. Engine-side `__mu_log_mem(ptr, size)` hex dump for opaque blobs.

Error message should say: `log: cannot log type 'Vec3' — log its fields or mark it @log`.

## 7. Engine side

The engine implements `__mu_log_*` once, exports them into the process
global scope (that's what `@dynlink` means — see `dynlink.md`), and the
Mu `.so` binds at load. Typical implementation: format into a per-context
line buffer, emit on `__mu_log_nl` to the engine console / debug log /
script-output channel. Cost when unused: one undefined dynamic symbol
lookup per intrinsic actually referenced — `log` in hot code is a real
call, same as any `@extern`.

## 8. Non-goals

- No `log("fmt {}", x)` — ever. Formatting is comptime territory.
- No return value, no `log` in expressions, no `log` overloads by arity
  (the unroll handles arity).
- No compile-time evaluation — `log(CONST)` still emits the runtime
  calls; if it folds to nothing useful the engine sees the constant,
  which is fine.
