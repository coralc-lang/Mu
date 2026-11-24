// Owning dynamic array over the builtin slice `T[]` plus element capacity.
// Growth goes through the slice `reserve` builtin, which reallocs the data
// pointer via the engine allocator (__mu_realloc).

pub struct Array<T> {
    pub data: T[];
    pub cap: usize;

    pub fn new() Array<T> { return Array { data: [], cap: 0 }; }

    pub fn withCapacity(n: usize) Array<T> {
        var a: Array<T> = Array { data: [], cap: n };
        a.data.reserve(n);
        return a;
    }

    pub fn len(self) usize { return self.data.len; }
    pub fn isEmpty(self) bool { return self.data.len == 0; }
    pub fn capacity(self) usize { return self.cap; }
    pub fn get(self, i: usize) T { return self.data[i]; }
    pub fn set(self, i: usize, v: T) { self.data[i] = v; }
    pub fn first(self) T { return self.data[0]; }
    pub fn last(self) T { return self.data[self.data.len - 1]; }

    pub fn contains(self, v: T) bool {
        var i = 0;
        while (i < self.data.len) {
            if (self.data[i] == v) { return true; }
            i = i + 1;
        }
        return false;
    }

    fn _grow(self) {
        var nc = self.cap * 2;
        if (nc < 4) { nc = 4; }
        self.data.reserve(nc);
        self.cap = nc;
    }

    pub fn push(self, v: T) {
        if (self.data.len >= self.cap) { self._grow(); }
        self.data[self.data.len] = v;
        self.data.setLen(self.data.len + 1);
    }

    pub fn pop(self) T {
        var n = self.data.len - 1;
        var v = self.data[n];
        self.data.setLen(n);
        return v;
    }

    pub fn clear(self) { self.data.setLen(0); }
}
