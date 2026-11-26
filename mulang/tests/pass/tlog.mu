fn main()
{
    log(1, 2.5f64, "hello", true, 'x');
    log(3.14, 1.5f32, 42u8, 7i16, 9i64, 100usize, -3isize);
    var a: Array<i32> = Array::new();
    a.push(10);
    a.push(20);
    a.push(30);
    log(a);
    log("done");
}
