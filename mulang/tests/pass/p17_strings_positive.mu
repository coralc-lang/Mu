fn strings(a: string) {
    let t = a + a;
    var u = "x";
    u = u + "y";
    u += "!";
    if a < u || a <= u || a > u || a >= u {
        print("cmp");
    }
    if a == u && a != u {
        print("eq");
    }
}
