// errors: E0205
fn run(v: u32) {
    let x = switch (v) {
        i8 => 1,
        else => 2,
    };
}
