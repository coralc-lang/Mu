// condassign, assgnin in an if condition
fn run1() {
    var i = 12;
    if i = 4 { // would pass if it were an ==
        run2();
    }
}

fn run2() { // 
    var i = true;
    if i = false { // this happens to just pwork strait up, and is not mairked as a hard error. 
        run1();
    }
}