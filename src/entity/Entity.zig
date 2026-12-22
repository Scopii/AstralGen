const RenderAssignerQueue = @import("../renderAssigner/RenderAssignerQueue.zig").RenderAssignerQueue;
const MemoryManager = @import("../core/MemoryManager.zig").MemoryManager;
const LinkedMap = @import("../.structures/LinkedMap.zig").LinkedMap;
const RNGenerator = @import("../core/RNGenerator.zig").RNGenerator;
const EntityId = @import("../.configs/idConfig.zig").EntityId;
const KeyPool = @import("../.structures/KeyPool.zig").KeyPool;
const rc = @import("../.configs/renderConfig.zig");
const comp = @import("../Components.zig");
const zm = @import("zmath");
const std = @import("std");

pub const Entity = struct {
    transformData: comp.TransformComp,
    renderData: comp.RenderableComp,
};

pub const EntityGpuData = extern struct {
    posAndSize: [4]f32, // x, y, z, size
    colorAndSdf: [4]f32, // r, g, b, sdfId
};

pub const EntityData = struct {
    entityKeyPool: KeyPool(u32, rc.ENTITY_MAX) = .{},
    entities: LinkedMap(Entity, rc.ENTITY_MAX, EntityId, rc.ENTITY_MAX) = .{},
    dirtyEntities: LinkedMap(void, rc.ENTITY_MAX, EntityId, rc.ENTITY_MAX) = .{},
};

pub const EntitySys = struct {
    pub fn createRandomRenderEntity(self: *EntityData, rng: *RNGenerator) !EntityId {
        const key = self.entityKeyPool.tryReserveKey() orelse return error.EntityKeyPoolEmpty;
        const entityId: EntityId = .id(key);

        const entity = Entity{ .transformData = .{
            .pos = zm.f32x4(
                rng.floatFixed(f32) * 30 - 15,
                rng.floatFixed(f32) * 30 - 15,
                rng.floatFixed(f32) * 30 - 15,
                0,
            ),
            .scale = zm.f32x4(
                rng.floatFixed(f32) + 0.2,
                rng.floatFixed(f32) + 0.2,
                rng.floatFixed(f32) + 0.2,
                0,
            ),
        }, .renderData = .{
            .sdfId = @fromBackingInt(rng.intRangeFixed(u32, 0, 2)),
            .colorR = rng.floatFixed(f32),
            .colorG = rng.floatFixed(f32),
            .colorB = rng.floatFixed(f32),
            .size = rng.floatFixed(f32) + 0.2,
        } };

        self.entities.upsert(entityId, entity);
        self.dirtyEntities.upsert(entityId, {});

        return entityId;
    }

    pub fn destroyEntity(self: *EntityData, id: EntityId) void {
        self.entities.remove(id);
        if (self.dirtyEntities.isKeyUsed(id)) self.dirtyEntities.remove(id);
        self.entityKeyPool.freeKey(id.val());
    }

    pub fn update(self: *EntityData, assignerQueue: *RenderAssignerQueue, memoryMan: *MemoryManager) !void {
        if (self.dirtyEntities.getLen() > 0) {
            // Allocate the dense array for this frame
            const arena = memoryMan.getGlobalArena();
            const gpuDataArray = try arena.alloc(EntityGpuData, rc.ENTITY_COUNT);

            // for (0..self.dirtyEntities.getLen()) |index| {
            //     const entityId = self.dirtyEntities.getKeyByIndex(@intCast(index));
            // }

            for (self.entities.getConstItems(), 0..) |entity, i| {
                const transform = entity.transformData;
                const renderData = entity.renderData;

                gpuDataArray[i] = .{
                    .posAndSize = .{ transform.pos[0], transform.pos[1], transform.pos[2], renderData.size },
                    .colorAndSdf = .{ renderData.colorR, renderData.colorG, renderData.colorB, @floatFromInt(@backingInt(renderData.sdfId)) },
                };
            }

            // Send the packed array to the Renderer Queue
            try assignerQueue.append(.{ .updateBuffer = .{ .bufName = try .string("EntitySB"), .data = std.mem.sliceAsBytes(gpuDataArray) } });
        }

        self.dirtyEntities.clear();
    }
};
