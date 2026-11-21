Fair, that's a solid setup. What you're describing is escape analysis plus last-use move/copy decisions plus injected alloc/free. I can't see your repo from here, and I don't know Coral or Mu syntax, so I'd need you to paste the relevant code. I won't guess at your language.

**Where I'd expect the real gains:**
- **Interprocedural summaries.** For each function, record whether each parameter escapes, is returned, or is stored in the heap. Compute these bottom-up over the call graph. Without them, every call boundary forces a conservative heap allocation.
- **Per-frame or per-script-instance heaps.** mimalloc has `mi_heap_new` and `mi_heap_destroy`, which frees everything in a heap at once with no per-object frees. That gets you most of Goose's "free is one store" benefit, and it makes unloading or hot-reloading a script trivial.
- **Last-use analysis for move vs copy.** Move on last use, copy otherwise. Conditional moves need drop flags, or you'll get double frees on branches.
- **Realloc growth.** Use `mi_usable_size` so you spend the slack you already have, and try in-place expansion before copying.

mimalloc itself is already fast, so most wins will come from allocations that never happen, not from a faster malloc. Measure allocations per frame before and after.

**On the borrow checker:** no raw pointers doesn't mean you can skip it. If you have slices, views, or iterators, then `push` during a `for` loop over the same array invalidates them after a realloc. A small rule like "no mutation of a container while a loop or view borrows it" probably covers most of the cases. The extern boundary also needs ownership annotations (owned, borrowed, out), and both sides must use the same mimalloc, or you'll get cross-allocator frees.

To start, paste the pass that decides stack vs heap, plus a few extern declarations.

Ordered by how much I think they matter for a compiled game scripting language:

**Highest value**
- **An allocation explainer.** A flag like `--explain-alloc` that reports why each allocation went to the heap ("escapes via return", "stored in field of X", "captured by coroutine"). You can't improve your escape analysis without this, and it makes script authors' lives easier too.
- **A verifier for your injected frees.** A pass that checks every allocation has exactly one free on every path. Pair it with a debug mode that poisons freed memory, and differential testing: run each test with the injected frees and again with frees disabled (leak everything), and compare the output. Any difference means your analysis freed something live. Since the compiler writes the frees, this is your main safety net.
- **Hot reload with state migration.** Compiled scripts make iteration speed your biggest usability risk. You need a stable data layout per type, a version tag, and a rule for what happens to live instances when a struct changes.
- **Fast incremental compilation.** If a script edit takes more than a second or two, people will stop iterating. Cache per module and recompile only what changed.

**Gameplay features**
- **Coroutines.** `wait 2.0`, `wait_until cond`, and `yield` across frames, compiled to state machines. Their frames should live in the per-script-instance heap so killing a script frees everything at once.
- **Generational entity handles** instead of references to engine objects. A despawned entity then returns "dead" instead of dangling, which is the safe way to cross the engine boundary.
- **Typed events and messages**, checked at compile time.
- **Auto-derived serialization and reflection** from type definitions, for save games, the editor inspector, and network replication.

**Robustness**
- **Per-script budgets** for instructions, allocation bytes, and heap size, with a trap on exceed. This is essential if you ever allow mods.
- **Deterministic execution mode** (no randomized hash ordering, fixed-point or controlled floats) if you want replays or lockstep netcode.
- **Debug info**: source maps, breakpoints, and a way to inspect a live script's heap.

**Performance, later**
- Bounds-check elimination with a debug toggle.
- SoA layouts and ECS-style query syntax for hot loops.
- SIMD vector types.

I'd start with the allocation explainer, the free verifier, and coroutines. The first two make everything else safer to build, and coroutines are what make a scripting language feel like one.