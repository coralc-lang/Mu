fn classify(score: u16) string {
    return switch (score) {
        0                        => "none",
        1, 2                     => "tiny",
        3..=9 if score % 2 == 0  => "small even",
        else                     => "big",
    };
}