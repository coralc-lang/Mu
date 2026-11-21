fn control(count: u32, flag: bool) {
    var total = 0u32;
    var i = 0u32;
    while i < count {
        i += 1u32;
    }
    if flag {
        total = total + 1u32;
    } else {
        total = total + 2u32;
    }
    for x in 0..10u32 {
        total = total + x;
    }
    if i == 0u32 && flag || !flag {
        total = 0u32;
    }
    print("ok");
}
