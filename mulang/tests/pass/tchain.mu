use std::io::println;
fn main()
{
    var v = Vec3 { x: 1.0, y: 2.0, z: 3.0 };
    println("{}", v.normalized().length());
    println("{}", v.add(Vec3 { x: 1.0, y: 0.0, z: 0.0 }).x);
}
