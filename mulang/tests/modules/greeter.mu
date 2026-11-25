pub struct Greeter {
    name: str;
}

pub fn greet(g: Greeter) str {
    return "hi " + g.name;
}

pub fn newGreeter(n: str) Greeter {
    return Greeter { name: n };
}
