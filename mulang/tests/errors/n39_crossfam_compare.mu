// errors: E0371, E0372
fn run(x: u16, y: i32, z: u32, w: f32, v: f64) {
    let a = x < y;
    let b = x <= z;
    let c = z >= y;
    let d = w < v;
    let e = 1i32 == true;
    let f = x != y;
}
