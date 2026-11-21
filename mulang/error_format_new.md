### errors

tier one full.
```
error[E0371]: mismatched numeric operand types
  at tests/errors/n07_crossfam_lit.mu:3:17
   |
 2 |     u32 a = 5;
   |     --- u32, declared here
 3 |     i32 c = a + 1;
   |             -   ^ ---- i32
   |             |   |
   |             |   no implicit conversion between types
   |             u32
   = help: cast one side: `(i32)a + 1`
   = help: or change c to u32:
   = docs: coralc --explain ...
```