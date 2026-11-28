// Engine-compatible math types. Field-for-field layout parity with the
// engine's Vec*/Quat/Mat* so values cross the FFI boundary directly.

pub struct Vec2 {
    pub x: f32;
    pub y: f32;
    
    pub fn dot(self, o: Vec2) f32 { return self.x * o.x + self.y * o.y; }
    pub fn length(self) f32 { return sqrt(self.dot(self)); }
    pub fn length_sq(self) f32 { return self.dot(self); }    
    pub fn add(self, o: Vec2) Vec2 { return Vec2 { x: self.x + o.x, y: self.y + o.y }; }
    pub fn sub(self, o: Vec2) Vec2 { return Vec2 { x: self.x - o.x, y: self.y - o.y }; }
    pub fn scale(self, s: f32) Vec2 { return Vec2 { x: self.x * s, y: self.y * s }; }

    pub fn normalized(self) Vec2 {
        let l = self.length();
        if (l == 0.0) { return self; }
        return Vec2 { x: self.x / l, y: self.y / l };
    }
    
    pub fn lerp(self, o: Vec2, t: f32) Vec2 {
        return Vec2 { x: self.x + (o.x - self.x) * t, y: self.y + (o.y - self.y) * t };
    }
}

pub struct Vec3 {
    pub x: f32;
    pub y: f32;
    pub z: f32;
    
    pub fn dot(self, o: Vec3) f32 { return self.x * o.x + self.y * o.y + self.z * o.z; }
    pub fn length(self) f32 { return sqrt(self.dot(self)); }
    pub fn length_sq(self) f32 { return self.dot(self); }
    pub fn add(self, o: Vec3) Vec3 { return Vec3 { x: self.x+o.x, y: self.y+o.y, z: self.z+o.z }; }
    pub fn sub(self, o: Vec3) Vec3 { return Vec3 { x: self.x-o.x, y: self.y-o.y, z: self.z-o.z }; }
    pub fn scale(self, s: f32) Vec3 { return Vec3 { x: self.x*s, y: self.y*s, z: self.z*s }; }
    pub fn distance(self, o: Vec3) f32 { return self.sub(o).length(); }

    pub fn cross(self, o: Vec3) Vec3 {
        return Vec3 {
            x: self.y * o.z - self.z * o.y,
            y: self.z * o.x - self.x * o.z,
            z: self.x * o.y - self.y * o.x,
        };
    }    

    pub fn normalized(self) Vec3 {
        let l = self.length();
        if (l == 0.0) { return self; }
        return Vec3 { x: self.x / l, y: self.y / l, z: self.z / l };
    }

    pub fn lerp(self, o: Vec3, t: f32) Vec3 {
        return Vec3 { x: self.x+(o.x-self.x)*t, y: self.y+(o.y-self.y)*t, z: self.z+(o.z-self.z)*t };
    }
}

pub struct Vec4 {
    pub x: f32;
    pub y: f32;
    pub z: f32;
    pub w: f32;
    
    pub fn dot(self, o: Vec4) f32 { return self.x*o.x + self.y*o.y + self.z*o.z + self.w*o.w; }
    pub fn length(self) f32 { return sqrt(self.dot(self)); }
    pub fn length_sq(self) f32 { return self.dot(self); }
    pub fn add(self, o: Vec4) Vec4 { return Vec4 { x: self.x+o.x, y: self.y+o.y, z: self.z+o.z, w: self.w+o.w }; }
    pub fn sub(self, o: Vec4) Vec4 { return Vec4 { x: self.x-o.x, y: self.y-o.y, z: self.z-o.z, w: self.w-o.w }; }
    pub fn scale(self, s: f32) Vec4 { return Vec4 { x: self.x*s, y: self.y*s, z: self.z*s, w: self.w*s }; }

    pub fn normalized(self) Vec4 {
        let l = self.length();
        if (l == 0.0) { return self; }
        return Vec4 { x: self.x/l, y: self.y/l, z: self.z/l, w: self.w/l };
    }
}

pub struct Quat {
    pub x: f32;
    pub y: f32;
    pub z: f32; 
    pub w: f32;
    
    pub fn length(self) f32 { return sqrt(self.x*self.x + self.y*self.y + self.z*self.z + self.w*self.w); }

    pub fn normalized(self) Quat {
        let l = self.length();
        if (l == 0.0) { return self; }
        return Quat { x: self.x/l, y: self.y/l, z: self.z/l, w: self.w/l };
    }
    
    pub fn mul(self, o: Quat) Quat {
        return Quat {
            x: self.w*o.x + self.x*o.w + self.y*o.z - self.z*o.y,
            y: self.w*o.y - self.x*o.z + self.y*o.w + self.z*o.x,
            z: self.w*o.z + self.x*o.y - self.y*o.x + self.z*o.w,
            w: self.w*o.w - self.x*o.x - self.y*o.y - self.z*o.z,
        };
    }
}

pub struct RVec3 {
   pub x: f64;
   pub y: f64; 
   pub z: f64;
}

pub struct AxisAngle {
    pub axis: Vec3;
    pub angle: f32;
}

pub struct Plane {
    pub normal: Vec3;
    pub dist: f32;
}

pub struct Mat3 { 
    pub c0: Vec3; 
    pub c1: Vec3; 
    pub c2: Vec3;
}

pub struct Mat4 { 
    pub c0: Vec4; 
    pub c1: Vec4; 
    pub c2: Vec4; 
    pub c3: Vec4;
}

pub struct Frustum {
    pub p0: Vec4; pub p1: Vec4; pub p2: Vec4;
    pub p3: Vec4; pub p4: Vec4; pub p5: Vec4;
}

pub struct Transform {
    pub position: Vec3;
    pub rotation: Quat;
    pub scale: Vec3;
}
