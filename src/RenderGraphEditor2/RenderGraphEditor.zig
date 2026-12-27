const ResourceRegistryQueue = @import("ResourceRegistryQueue.zig").ResourceRegistryQueue;
const UnionList = @import("../.structures/UnionList.zig").UnionList;
const FixedList = @import("../.structures/FixedList.zig").FixedList;
const LinkedMap = @import("../.structures/LinkedMap.zig").LinkedMap;
const RingList = @import("../.structures/RingList.zig").RingList;
const TexVirtualId = @import("../.configs/idConfig.zig").TexVirtualId;
const BufVirtualId = @import("../.configs/idConfig.zig").BufVirtualId;
const TexDesc = @import("../render/types/res/Texture.zig").TexDesc;
const BufDesc = @import("../render/types/res/Buffer.zig").BufDesc;
const KeyPool = @import("../.structures/KeyPool.zig").KeyPool;
const String = @import("../globalHelper.zig").String;
const rc = @import("../.configs/renderConfig.zig");
const std = @import("std");

const EntityGpuData = @import("../entity/Entity.zig").EntityGpuData;
const ViewportGpuData = @import("../viewport/ViewportTypes.zig").ViewportGpuData;
const CamGpuData = @import("../camera/CameraSys.zig").CamGpuData;
const vhT = @import("../render/help/Types.zig");

pub const ResourceRegistryData = struct {
    bufVirtualPool: KeyPool(u16, rc.BUF_MAX) = .{},
    bufNodes: LinkedMap(BufDesc, rc.BUF_MAX, BufVirtualId, rc.BUF_MAX) = .{},

    texVirtualPool: KeyPool(u16, rc.TEX_MAX) = .{},
    texNodes: LinkedMap(TexDesc, rc.TEX_MAX, TexVirtualId, rc.TEX_MAX) = .{},
};

pub const ResourceRegistrySys = struct {
    fn init(_: *ResourceRegistryData) !void {}

    pub fn update(self: *ResourceRegistryData, selfQueue: *ResourceRegistryQueue) !void {
        for (0..selfQueue.length()) |i| {
            const event = selfQueue.get(i);
            switch (event) {
                .createBufPreset => |inf| _ = addBufVirtual(self, inf.name, inf.bufDesc),
                .deleteBufPreset => |inf| removeBufVirtual(self, inf.id),
                .createTexPreset => |inf| _ = addTexVirtual(self, inf.name, inf.bufDesc),
                .deleteTexPreset => |inf| removeBufVirtual(self, inf.id),
            }
        }
        selfQueue.clear();
    }

    pub fn addBufVirtual(self: *ResourceRegistryData, name: []const u8, bufDesc: BufDesc) !BufVirtualId {
        const key = self.bufPresetPool.tryReserveKey();
        const bufNamePtr = &self.bufPresetNames[key];
        try bufNamePtr.set(name);
        const id: BufVirtualId = .id(key);
        self.bufNodes.upsert(id, bufDesc);
    }

    pub fn removeBufVirtual(self: *ResourceRegistryData, presetId: BufVirtualId) void {
        if (self.bufNodes.isKeyUsed(presetId)) {
            self.bufNodes.remove(presetId);
            self.bufPresetPool.freeKey(presetId.val());
        }
    }

    pub fn addTexVirtual(self: *ResourceRegistryData, name: []const u8, texDesc: TexDesc) !TexVirtualId {
        const key = self.texPresetPool.tryReserveKey();
        const texNamePtr = &self.texPresetNames[key];
        try texNamePtr.set(name);
        const id: TexVirtualId = .id(key);
        self.texNodes.upsert(id, texDesc);
    }

    pub fn removeTexVirtual(self: *ResourceRegistryData, presetId: TexVirtualId) void {
        if (self.texNodes.isKeyUsed(presetId)) {
            self.texNodes.remove(presetId);
            self.texPresetPool.freeKey(presetId.val());
        }
    }
};
