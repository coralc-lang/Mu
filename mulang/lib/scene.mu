// Engine scene/component bridge — typed wrappers over the __mu_scene_*
// and __mu_comp_* dynsym exports (src/script/sceneapi.crl). Struct layouts
// here must match the engine's byte-for-byte; aggregates cross the FFI as
// pointers (Mu's aggregate-arg convention). NOTE: aggregate call args
// currently read as zeros at runtime due to the muvm backend bug —
// scalar scene/component ops work; struct payloads pending that fix.

use math::{ Transform, Vec3, Quat };

@extern fn __mu_scene_create() usize;
@extern fn __mu_scene_alive(id: usize) usize;
@extern fn __mu_scene_count() usize;
@extern fn __mu_scene_destroy(id: usize) usize;
@extern fn __mu_scene_set_parent(child: usize, parent: usize) usize;
@extern fn __mu_scene_get_transform(id: usize, t: Transform) usize;
@extern fn __mu_scene_set_transform(id: usize, t: Transform) usize;
@extern fn __mu_comp_add(id: usize, typeIdx: usize) usize;
@extern fn __mu_comp_has(id: usize, typeIdx: usize) usize;
@extern fn __mu_comp_remove(id: usize, typeIdx: usize) usize;
@extern fn __mu_comp_get(id: usize, typeIdx: usize, out: usize) usize;
@extern fn __mu_comp_set(id: usize, typeIdx: usize, in_: usize) usize;

pub const COMP_CAMERA: usize = 0;
pub const COMP_MESH_RENDERER: usize = 1;
pub const COMP_LIGHT: usize = 2;
pub const COMP_RIGID_BODY: usize = 3;
pub const COMP_COLLIDER: usize = 4;
pub const COMP_CHARACTER: usize = 5;

pub const LIGHT_DIRECTIONAL: i32 = 0;
pub const LIGHT_POINT: i32 = 1;
pub const BODY_STATIC: i32 = 0;
pub const BODY_DYNAMIC: i32 = 1;
pub const BODY_KINEMATIC: i32 = 2;
pub const COLLIDER_BOX: i32 = 0;
pub const COLLIDER_SPHERE: i32 = 1;
pub const COLLIDER_CAPSULE: i32 = 2;

// component payloads — field order matches src/scene/components.crl
pub struct Camera {
    pub fovYRadians: f32;
    pub aspect: f32;
    pub near: f32;
    pub far: f32;
}

pub const PRIM_NONE: u32 = 0;
pub const PRIM_CUBE: u32 = 1;
pub const PRIM_PLANE: u32 = 2;
pub const PRIM_SPHERE: u32 = 3;
pub const PRIM_CAPSULE: u32 = 4;

pub struct MeshRenderer {
    pub mesh: u32;
    pub material: u32;
    pub prim: u32;
}

pub struct Light {
    pub kind: i32;
    pub color: Vec3;
    pub intensity: f32;
}

pub struct RigidBody {
    pub motionType: i32;
    pub mass: f32;
    pub linearVelocity: Vec3;
}

pub struct Collider {
    pub shape: i32;
    pub halfExtent: Vec3;
    pub radius: f32;
}

pub struct Character {
    pub radius: f32;
    pub height: f32;
    pub speed: f32;
}

pub fn create() usize { return __mu_scene_create(); }
pub fn alive(id: usize) bool { return __mu_scene_alive(id) != 0; }
pub fn count() usize { return __mu_scene_count(); }
pub fn destroy(id: usize) { __mu_scene_destroy(id); }
pub fn setParent(child: usize, parent: usize) bool { return __mu_scene_set_parent(child, parent) != 0; }

// transform get/set: Mu struct -> pointer across the FFI boundary
pub fn getTransform(id: usize, t: Transform) usize { return __mu_scene_get_transform(id, t); }
pub fn setTransform(id: usize, t: Transform) usize { return __mu_scene_set_transform(id, t); }

pub fn addComponent(id: usize, typeIdx: usize) bool { return __mu_comp_add(id, typeIdx) != 0; }
pub fn hasComponent(id: usize, typeIdx: usize) bool { return __mu_comp_has(id, typeIdx) != 0; }
pub fn removeComponent(id: usize, typeIdx: usize) { __mu_comp_remove(id, typeIdx); }

// typed component accessors — each extern takes the concrete struct so the
// aggregate crosses as a pointer; wrappers hide the out-param dance
@extern fn __mu_camera_get(id: usize, out: Camera) usize;
@extern fn __mu_camera_set(id: usize, v: Camera) usize;
@extern fn __mu_mesh_get(id: usize, out: MeshRenderer) usize;
@extern fn __mu_mesh_set(id: usize, v: MeshRenderer) usize;
@extern fn __mu_light_get(id: usize, out: Light) usize;
@extern fn __mu_light_set(id: usize, v: Light) usize;
@extern fn __mu_body_get(id: usize, out: RigidBody) usize;
@extern fn __mu_body_set(id: usize, v: RigidBody) usize;
@extern fn __mu_collider_get(id: usize, out: Collider) usize;
@extern fn __mu_collider_set(id: usize, v: Collider) usize;
@extern fn __mu_character_get(id: usize, out: Character) usize;
@extern fn __mu_character_set(id: usize, v: Character) usize;

pub fn cameraGet(id: usize) Camera {
    var c = Camera { fovYRadians: 0.0, aspect: 0.0, near: 0.0, far: 0.0 };
    __mu_camera_get(id, c);
    return c;
}
pub fn cameraSet(id: usize, c: Camera) bool { return __mu_camera_set(id, c) != 0; }
pub fn meshGet(id: usize) MeshRenderer {
    var m = MeshRenderer { mesh: 0, material: 0, prim: 0 };
    __mu_mesh_get(id, m);
    return m;
}
pub fn meshSet(id: usize, m: MeshRenderer) bool { return __mu_mesh_set(id, m) != 0; }
pub fn lightGet(id: usize) Light {
    var l = Light { kind: 0, color: Vec3 { x: 0.0, y: 0.0, z: 0.0 }, intensity: 0.0 };
    __mu_light_get(id, l);
    return l;
}
pub fn lightSet(id: usize, l: Light) bool { return __mu_light_set(id, l) != 0; }
pub fn bodyGet(id: usize) RigidBody {
    var b = RigidBody { motionType: 0, mass: 0.0, linearVelocity: Vec3 { x: 0.0, y: 0.0, z: 0.0 } };
    __mu_body_get(id, b);
    return b;
}
pub fn bodySet(id: usize, b: RigidBody) bool { return __mu_body_set(id, b) != 0; }
pub fn colliderGet(id: usize) Collider {
    var c = Collider { shape: 0, halfExtent: Vec3 { x: 0.0, y: 0.0, z: 0.0 }, radius: 0.0 };
    __mu_collider_get(id, c);
    return c;
}
pub fn colliderSet(id: usize, c: Collider) bool { return __mu_collider_set(id, c) != 0; }
pub fn characterGet(id: usize) Character {
    var c = Character { radius: 0.0, height: 0.0, speed: 0.0 };
    __mu_character_get(id, c);
    return c;
}
pub fn characterSet(id: usize, c: Character) bool { return __mu_character_set(id, c) != 0; }
