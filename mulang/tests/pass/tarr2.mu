use std::io::println;
fn take(a: Array<i32>) usize { return a.len(); }
fn main()
{
    var a: Array<i32> = Array::new();
    var b: Array<f32> = Array::new();
    a.push(1); a.push(2);
    b.push(1.5);
    println("{}", a.len());
    println("{}", b.len());
    println("{}", take(a));
}
