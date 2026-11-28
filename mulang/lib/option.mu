pub variant Option<T> {
    None,
    Some(T),
}

extend Option<T> {
    pub fn isSome(self) bool {
        return switch (self) {
            Some(_) => true,
            None => false,
        };
    }

    pub fn isNone(self) bool {
        return switch (self) {
            Some(_) => false,
            None => true,
        };
    }

    // unwrap the payload; panics on None
    pub fn unwrap(self) T {
        return switch (self) {
            Some(v) => v,
            None => panic("Option::unwrap on None"),
        };
    }

    // unwrap with a custom panic message
    pub fn expect(self, msg: str) T {
        return switch (self) {
            Some(v) => v,
            None => panic(msg),
        };
    }

    pub fn unwrapOr(self, default: T) T {
        return switch (self) {
            Some(v) => v,
            None => default,
        };
    }

    pub fn orElse(self, other: T) T { return self.unwrapOr(other); }

    // unwrap_or_else equivalent without closures: take a thunk-free
    // fallback already evaluated by the caller when needed is not
    // possible — callers should use unwrapOr or match themselves.

}
