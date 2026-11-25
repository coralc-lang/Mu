use std::io::println;

fn main()
{
    var a: Array<i32> = Array::new();
    a.push(1);
    a.push(2);
    a.push(3);
    println("len={}", a.len());
    println("first={}", a.first());
    println("pop={}", a.pop());
    println("len={}", a.len());
}
