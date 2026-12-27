const ResourceRegistryQueue = @import("ResourceRegistryQueue.zig").ResourceRegistryQueue;
const UnionList = @import("../.structures/UnionList.zig").UnionList;
const FixedList = @import("../.structures/FixedList.zig").FixedList;
const LinkedMap = @import("../.structures/LinkedMap.zig").LinkedMap;
const RingList = @import("../.structures/RingList.zig").RingList;
const TexPresetId = @import("../.configs/idConfig.zig").TexPresetId;
const BufPresetId = @import("../.configs/idConfig.zig").BufPresetId;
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

pub const PresetRegistryData = struct {
    bufPresetPool: KeyPool(u16, rc.BUF_MAX) = .{},
    bufPresetNames: [rc.BUF_MAX]String(30, "BUFFER_NAME_EMPTY") = @splat(.{}),
    bufPresets: LinkedMap(BufDesc, rc.BUF_MAX, BufPresetId, rc.BUF_MAX) = .{},

    texPresetPool: KeyPool(u16, rc.TEX_MAX) = .{},
    texPresetNames: [rc.TEX_MAX]String(30, "TEXTURE_NAME_EMPTY") = @splat(.{}),
    texPresets: LinkedMap(TexDesc, rc.TEX_MAX, TexPresetId, rc.TEX_MAX) = .{},

    // All Engine Presets
    frameSbPreset: ?BufPresetId = null,

    viewportSbPreset: ?BufPresetId = null,
    cameraPreset: ?BufPresetId = null,

    imguiVbPreset: ?BufPresetId = null,
    imguiIbPreset: ?BufPresetId = null,
    imguiFontTex: ?TexPresetId = null,

    indirectSbPreset: ?BufPresetId = null,
    readbackSbPreset: ?BufPresetId = null,

    transientColorTex: ?TexPresetId = null,
    transientAttTex: ?TexPresetId = null,
    transientDepthTex: ?TexPresetId = null,
    persistentColorTex: ?TexPresetId = null,

    pub fn getBufPresetName(self: *const PresetRegistryData, id: BufPresetId) []const u8 {
        return self.bufPresetNames[id.val()].get();
    }

    pub fn getTexPresetName(self: *const PresetRegistryData, id: TexPresetId) []const u8 {
        return self.texPresetNames[id.val()].get();
    }
};

pub const PresetRegistrySys = struct {
    fn init(self: *PresetRegistryData) !void {
        // Buffers
        const INDIRECT_SB = BufDesc{ .share = .transient, .mem = .Gpu, .typ = .Indirect, .len = 1, .elementSize = @sizeOf(vhT.IndirectData), .update = .PerFrame };
        self.indirectSbPreset = addBufPreset(self, "INDIRECT_SB", INDIRECT_SB);

        const READBACK_SB = BufDesc{ .share = .persistent, .mem = .CpuRead, .typ = .Storage, .len = 1, .elementSize = @sizeOf(vhT.ReadbackData), .update = .PerFrame };
        self.readbackSbPreset = addBufPreset(self, "READBACK_SB", READBACK_SB);

        const ENTITY_SB = BufDesc{ .share = .persistent, .mem = .Gpu, .typ = .Storage, .len = rc.ENTITY_COUNT, .elementSize = @sizeOf(EntityGpuData), .update = .Rarely, .resize = .Fit };
        self.entitySbPreset = addBufPreset(self, "ENTITY_SB", ENTITY_SB);

        const CAMERA_UB = BufDesc{ .share = .persistent, .mem = .Gpu, .typ = .Uniform, .len = 1, .elementSize = @sizeOf(CamGpuData), .update = .Often, .resize = .Fit };
        self.cameraUbPreset = addBufPreset(self, "CAMERA_UB", CAMERA_UB);

        const IMGUI_VB = BufDesc{ .share = .persistent, .mem = .Gpu, .typ = .Vertex, .len = 1024 * 1024, .elementSize = 1, .update = .Often, .resize = .Grow };
        self.imguiVbPreset = addBufPreset(self, "IMGUI_VB", IMGUI_VB);

        const IMGUI_IB = BufDesc{ .share = .persistent, .mem = .Gpu, .typ = .Index, .len = 1024 * 1024, .elementSize = 1, .update = .Often, .resize = .Grow };
        self.imguiIbPreset = addBufPreset(self, "IMGUI_IB", IMGUI_IB);

        const VIEWPORT_SB = BufDesc{ .share = .persistent, .mem = .Gpu, .typ = .Storage, .len = rc.MAX_VIEWPORTS, .elementSize = @sizeOf(ViewportGpuData), .update = .Rarely, .resize = .Fit };
        self.viewportSbPreset = addBufPreset(self, "VIEWPORT_SB", VIEWPORT_SB);

        const FRAME_SB = BufDesc{ .share = .persistent, .mem = .Gpu, .typ = .Storage, .len = 1, .elementSize = @sizeOf(vhT.GpuFrameData), .update = .PerFrame, .resize = .Fit };
        self.frameSbPreset = addBufPreset(self, "FRAME_SB", FRAME_SB);

        // Textures Presets
        const TRANSIENT_COLOR_TEX = TexDesc.makeTransient(.Gpu, .Color16, 16, 9, 1);
        self.transientColorTex = addTexPreset(self, "TRANSIENT_COLOR_TEX", TRANSIENT_COLOR_TEX);

        const TRANSIENT_ATT_TEX = TexDesc.makeTransient(.Gpu, .Color16, 16, 9, 1);
        self.transientAttTex = addTexPreset(self, "TRANSIENT_ATT_TEX", TRANSIENT_ATT_TEX);

        const TRANSIENT_DEPTH_TEX = TexDesc.makeTransient(.Gpu, .Depth32, 16, 9, 1);
        self.transientDepthTex = addTexPreset(self, "TRANSIENT_DEPTH_TEX", TRANSIENT_DEPTH_TEX);

        const PERSISTENT_COLOR_TEX = TexDesc.makePersistent(.Gpu, .Color16, 1, 1, 1, .{ .storage = true, .sampled = true });
        self.persistentColorTex = addTexPreset(self, "PERSISTENT_COLOR_TEX", PERSISTENT_COLOR_TEX);

        const IMGUI_FONT_TEX = TexDesc.makePersistent(.Gpu, .Color8, 1, 1, 1, .{ .colorAtt = true, .sampled = true });
        self.imguiFontTex = addTexPreset(self, "IMGUI_FONT_TEX", IMGUI_FONT_TEX);
    }

    pub fn update(self: *PresetRegistryData, selfQueue: *ResourceRegistryQueue) !void {
        for (0..selfQueue.length()) |i| {
            const event = selfQueue.get(i);
            switch (event) {
                .createBufPreset => |inf| _ = addBufPreset(self, inf.name, inf.bufDesc),
                .deleteBufPreset => |inf| removeBufPreset(self, inf.id),
                .createTexPreset => |inf| _ = addTexPreset(self, inf.name, inf.bufDesc),
                .deleteTexPreset => |inf| removeBufPreset(self, inf.id),
            }
        }
        selfQueue.clear();
    }

    pub fn addBufPreset(self: *PresetRegistryData, name: []const u8, bufDesc: BufDesc) !BufPresetId {
        const key = self.bufPresetPool.tryReserveKey();
        const bufNamePtr = &self.bufPresetNames[key];
        try bufNamePtr.set(name);
        const id: BufPresetId = .id(key);
        self.bufPresets.upsert(id, bufDesc);
    }

    pub fn removeBufPreset(self: *PresetRegistryData, presetId: BufPresetId) void {
        if (self.bufPresets.isKeyUsed(presetId)) {
            self.bufPresets.remove(presetId);
            self.bufPresetPool.freeKey(presetId.val());
        }
    }

    pub fn addTexPreset(self: *PresetRegistryData, name: []const u8, texDesc: TexDesc) !TexPresetId {
        const key = self.texPresetPool.tryReserveKey();
        const texNamePtr = &self.texPresetNames[key];
        try texNamePtr.set(name);
        const id: BufPresetId = .id(key);
        self.texPresets.upsert(id, texDesc);
    }

    pub fn removeTexPreset(self: *PresetRegistryData, presetId: BufPresetId) void {
        if (self.texPresets.isKeyUsed(presetId)) {
            self.texPresets.remove(presetId);
            self.texPresetPool.freeKey(presetId.val());
        }
    }
};
