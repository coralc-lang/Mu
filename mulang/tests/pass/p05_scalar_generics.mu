type EntityId = u32;

fn containers() {
    var ids: Set<EntityId> = Set.new();
    var queue: Queue<u8> = Queue.new();
    var bodies: Pool<i64> = Pool.new(8);
    var lookup: Map<string, i32> = Map.new();
    var keyed: Map<str, u64> = Map.new();
    var mask: Bitset = Bitset.new(16);
    var grid: Array<Array<i32>> = [[1, 2]];
    var bytes: Array<u8> = [1u8, 2u8];
    var floats: f64[] = [0.0f64, 1.0f64];
}
