use option::Option;

pub variant Result<T, E> {
    Ok(T),
    Err(E),
}

extend Result<T, E> {
    pub fn isOk(self) bool {
        return switch (self) {
            Ok(_) => true,
            Err(_) => false,
        };
    }

    pub fn isErr(self) bool {
        return switch (self) {
            Ok(_) => false,
            Err(_) => true,
        };
    }

    // unwrap the Ok payload; panics on Err (payload dropped)
    pub fn unwrap(self) T {
        return switch (self) {
            Ok(v) => v,
            Err(_) => panic("Result::unwrap on Err"),
        };
    }

    // unwrap with a custom panic message
    pub fn expect(self, msg: str) T {
        return switch (self) {
            Ok(v) => v,
            Err(_) => panic(msg),
        };
    }

    pub fn unwrapOr(self, default: T) T {
        return switch (self) {
            Ok(v) => v,
            Err(_) => default,
        };
    }

    // unwrap the Err payload; panics on Ok
    pub fn unwrapErr(self) E {
        return switch (self) {
            Ok(_) => panic("Result::unwrapErr on Ok"),
            Err(e) => e,
        };
    }

    pub fn orElse(self, other: T) T { return self.unwrapOr(other); }

    // convert to Option<T>: Err -> None
    pub fn ok(self) Option<T> {
        return switch (self) {
            Ok(v) => Some(v),
            Err(_) => None,
        };
    }

    // convert to Option<E>: Ok -> None
    pub fn err(self) Option<E> {
        return switch (self) {
            Ok(_) => None,
            Err(e) => Some(e),
        };
    }
}
