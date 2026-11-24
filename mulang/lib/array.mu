// Owning dynamic array over the builtin slice `T[]` plus element capacity.

pub struct Array<T> {
    pub data: T[];
    pub cap: usize;

    pub fn new() Array<T> { return Array { data: [], cap: 0 }; }
    pub fn with_capacity(cap: usize) Array<T> { return Array { data: [], cap: cap }; }

    pub fn len(self) usize { return self.data.len; }
    pub fn isEmpty(self) bool { return self.data.len == 0; }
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
    pub fn push(self, v: T) { self.data[self.data.len] = v; }
    pub fn clear(self) { self.data.len = 0; }
}
