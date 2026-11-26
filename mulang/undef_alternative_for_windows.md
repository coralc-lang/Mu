A Windows DLL can't have truly undefined symbols the way an ELF `.so` can. PE/COFF has no equivalent of ELF's "allow undefined, resolve at load time from whatever is loaded." That's why your linker says `allowDynUndef` is ELF-only. Every import in a PE file is bound to a *specific module name* at link time.

So you have to pick one of these approaches.

## 1. Callbacks (the most portable)

The exe hands the DLL its function pointers at startup, so the DLL never references the exe's symbols directly.

```c
// dll
typedef void (*log_fn)(const char*);
static log_fn host_log;
__declspec(dllexport) void dll_init(log_fn l) { host_log = l; }

// exe
dll_init(&my_log);
```

## 2. Resolve at runtime with GetProcAddress

The exe exports the function, and the DLL looks it up:

```c
// exe: export it
__declspec(dllexport) void host_func(int x) { ... }

// dll: look it up
typedef void (*host_func_t)(int);
host_func_t host_func =
    (host_func_t)GetProcAddress(GetModuleHandle(NULL), "host_func");
```

`GetModuleHandle(NULL)` returns the exe that loaded you.

## 3. Link the DLL against an import library for the exe (closest to what you want)

An exe can export symbols and have its own import library, and the DLL can import from it. This is how Apache modules and similar plugin systems work.

1. Export the symbols from the exe (`__declspec(dllexport)` or a `.def` file).
2. Generate an import lib for the exe:
   - MSVC/lld-link: `/IMPLIB:host.lib` when linking the exe
   - MinGW: `-Wl,--out-implib,libhost.a`
   - Or write a `.def` file and run `dlltool -d host.def -l host.lib`. The `.def` must start with `LIBRARY host.exe` so the import binds to the exe's filename.
3. Link the DLL against that lib. The symbols are now resolved at link time, and the Windows loader binds them to the exe at load.

This only works if the exe's filename is fixed, since the import records the module name.

## Chicken-and-egg problem

If the DLL needs the exe's lib and the exe needs the DLL's lib, build the exe first with its exports. Since the exe's import lib doesn't need the DLL to exist, you can then build the DLL, then link the exe against the DLL's import lib. You can also have the exe load the DLL with `LoadLibrary` to avoid the cycle.

If you tell me which toolchain you're using (MSVC, MinGW, clang/lld, Zig), I can give you the exact flags.