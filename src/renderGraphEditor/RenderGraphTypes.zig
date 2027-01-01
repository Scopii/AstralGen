const FixedList = @import("../.structures/FixedList.zig").FixedList;
const String = @import("../globalHelper.zig").String;
const rc = @import("../.configs/renderConfig.zig");
const ic = @import("../.configs/idConfig.zig");
const spt = @import("../shaderPassEditor/ShaderPassTypes.zig");
const spe = @import("../shaderPassEditor/ShaderPassEditor.zig");
const std = @import("std");

pub const NAME_CAP = spe.NAME_CAP;
pub const NameStr = spe.NameStr;
pub const SlangTypeStr = String(48, "");
pub const DiagStr = String(112, "");
pub const PASS_DIAG_MAX = 8;

pub const ResourceOrigin = enum(u8) {
    graph,
    external,
    camera,
};

pub const SlotDomain = enum(u8) {
    buf,
    tex,
};

pub const NodeStatus = enum(u8) {
    active,
    dormant,
    invalid,
};

pub const BufferDef = struct {
    name: NameStr = .{},
    origin: ResourceOrigin = .graph,
    share: spt.ShareMode = .transient,
    mem: spt.MemUsage = .Gpu,
    typ: spt.BufferType = .Storage,
    slangType: SlangTypeStr = .{},
    elementSize: u32 = 4,
    len: u32 = 1,
    update: spt.UpdateType = .Rarely,
    resize: spt.ResizeType = .Block,
};

pub const TextureDef = struct {
    name: NameStr = .{},
    origin: ResourceOrigin = .graph,
    share: spt.ShareMode = .transient,
    mem: spt.MemUsage = .Gpu,
    format: spt.TexFormat = .Color16,
    width: u32 = 16,
    height: u32 = 9,
    depth: u32 = 1,
    fitPass: bool = true,
    update: spt.UpdateType = .Rarely,
    resize: spt.ResizeType = .Block,
    usage: spt.TexUsage = .{},
};

// Static/initial camera authoring config. Live WASD/mouse transform remains solely in CameraSys.
pub const CameraNode = struct {
    name: NameStr = .{},
    bufId: ic.BufVirtualId,
    initPos: [3]f32 = .{ 0.0, 5.0, -20.0 },
    initYaw: f32 = 170.0,
    initPitch: f32 = 0.0,
    fov: f32 = 60.0,
    near: f32 = 0.1,
    far: f32 = 100.0,
    aspectRatio: f32 = 16.0 / 9.0,
};

// --- Option G1 Link Schema (2-way buf | tex domain union, ID-stable GraphSlotKey) ---

pub const GraphSlotKey = union(enum) {
    shaderSlot: spe.PassSlotKey,
    compositeTarget: void,

    pub fn eql(a: GraphSlotKey, b: GraphSlotKey) bool {
        if (std.meta.activeTag(a) != std.meta.activeTag(b)) return false;
        return switch (a) {
            .shaderSlot => |sa| sa.eql(b.shaderSlot),
            .compositeTarget => true,
        };
    }
};

pub const PassOutRef = struct {
    passId: ic.PassId,
    slot: GraphSlotKey,

    pub fn eql(a: PassOutRef, b: PassOutRef) bool {
        return a.passId == b.passId and a.slot.eql(b.slot);
    }
};

pub const BufSource = union(enum) {
    root: ic.BufVirtualId,
    passOut: PassOutRef,

    pub fn eql(a: BufSource, b: BufSource) bool {
        if (std.meta.activeTag(a) != std.meta.activeTag(b)) return false;
        return switch (a) {
            .root => |id| id == b.root,
            .passOut => |ref| ref.eql(b.passOut),
        };
    }
};

pub const TexRoot = union(enum) {
    tex: ic.TexVirtualId,
    swapchain: ic.WindowId,

    pub fn eql(a: TexRoot, b: TexRoot) bool {
        if (std.meta.activeTag(a) != std.meta.activeTag(b)) return false;
        return switch (a) {
            .tex => |id| id == b.tex,
            .swapchain => |id| id == b.swapchain,
        };
    }
};

pub const TexSource = union(enum) {
    root: TexRoot,
    passOut: PassOutRef,

    pub fn eql(a: TexSource, b: TexSource) bool {
        if (std.meta.activeTag(a) != std.meta.activeTag(b)) return false;
        return switch (a) {
            .root => |r| r.eql(b.root),
            .passOut => |ref| ref.eql(b.passOut),
        };
    }
};

pub const ResKey = union(enum) {
    buf: ic.BufVirtualId,
    tex: ic.TexVirtualId,
    swapchain: ic.WindowId,

    pub fn eql(a: ResKey, b: ResKey) bool {
        if (std.meta.activeTag(a) != std.meta.activeTag(b)) return false;
        return switch (a) {
            .buf => |id| id == b.buf,
            .tex => |id| id == b.tex,
            .swapchain => |id| id == b.swapchain,
        };
    }
};

pub const BufLink = struct {
    source: BufSource,
    resolvedRes: ?ic.BufVirtualId = null,
    resolvedDepPass: ?ic.PassId = null,
    isRelay: bool = false,
    isInvalid: bool = false,
};

pub const TexLink = struct {
    source: TexSource,
    resolvedRes: ?TexRoot = null,
    resolvedDepPass: ?ic.PassId = null,
    isRelay: bool = false,
    isInvalid: bool = false,
};

pub const PassLink = struct {
    targetSlot: spe.PassSlotKey,
    payload: Payload,

    pub const Payload = union(enum) {
        buf: BufLink,
        tex: TexLink,
    };

    pub fn isInvalid(self: *const PassLink) bool {
        return switch (self.payload) {
            .buf => |b| b.isInvalid,
            .tex => |t| t.isInvalid,
        };
    }

    pub fn isRelay(self: *const PassLink) bool {
        return switch (self.payload) {
            .buf => |b| b.isRelay,
            .tex => |t| t.isRelay,
        };
    }

    pub fn resolvedDepPass(self: *const PassLink) ?ic.PassId {
        return switch (self.payload) {
            .buf => |b| b.resolvedDepPass,
            .tex => |t| t.resolvedDepPass,
        };
    }

    pub fn passOutRef(self: *const PassLink) ?PassOutRef {
        return switch (self.payload) {
            .buf => |b| switch (b.source) {
                .passOut => |ref| ref,
                .root => null,
            },
            .tex => |t| switch (t.source) {
                .passOut => |ref| ref,
                .root => null,
            },
        };
    }
};

pub const ShaderPassNode = struct {
    passDefId: ?ic.PassDefId = null,
    renderScaling: f32 = 1.0,
    links: FixedList(PassLink, rc.PASS_LINK_MAX) = .{},

    pub fn findLink(self: *const ShaderPassNode, key: spe.PassSlotKey) ?*const PassLink {
        for (self.links.constSlice()) |*lnk| {
            if (lnk.targetSlot.eql(key)) return lnk;
        }
        return null;
    }

    pub fn findLinkMut(self: *ShaderPassNode, key: spe.PassSlotKey) ?*PassLink {
        for (self.links.slice()) |*lnk| {
            if (lnk.targetSlot.eql(key)) return lnk;
        }
        return null;
    }
};

pub const CompositeLayer = struct {
    source: TexLink,
    areaX: f32 = 0.0,
    areaY: f32 = 0.0,
    areaWidth: f32 = 1.0,
    areaHeight: f32 = 1.0,
    opacity: f32 = 1.0,
    stretch: bool = rc.COMPOSITE_TEX_STRETCH,
};

pub const CompositePassNode = struct {
    target: ?TexLink = null,
    layers: FixedList(CompositeLayer, rc.MAX_COMPOSITE_LAYERS) = .{},
};

pub const PassNode = struct {
    name: NameStr = .{},
    kind: Kind,

    pub const Kind = union(enum) {
        shader: ShaderPassNode,
        composite: CompositePassNode,
    };
};

pub const CameraArea = struct {
    cameraId: ?ic.CameraId = null,
    areaX: f32 = 0.0,
    areaY: f32 = 0.0,
    areaWidth: f32 = 1.0,
    areaHeight: f32 = 1.0,
};

pub const WindowNode = struct {
    name: NameStr = .{},
    width: u32 = 880,
    height: u32 = 495,
    open: bool = true,
    cameraAreas: FixedList(CameraArea, rc.MAX_CAMERA_AREAS) = .{},
};

pub const PassDerived = struct {
    status: NodeStatus = .dormant,
    depth: ?u16 = null,
    hasCycle: bool = false,
    diags: FixedList(DiagStr, PASS_DIAG_MAX) = .{},

    pub fn addDiag(self: *PassDerived, msg: []const u8) void {
        for (self.diags.constSlice()) |*existing| {
            if (std.mem.eql(u8, existing.get(), msg)) return;
        }
        var s: DiagStr = .{};
        s.fill(msg);
        self.diags.append(s) catch {};
    }

    pub fn addDiagFmt(self: *PassDerived, comptime fmt: []const u8, args: anytype) void {
        var buf: [112]u8 = undefined;
        const msg = std.fmt.bufPrint(&buf, fmt, args) catch "Diagnostic truncated";
        self.addDiag(msg);
    }
};

// Startup-only Frame-1 WindowId handoff matching render window titles created by WindowSys.
pub const PendingWindowSeed = struct {
    title: NameStr,
    compositePassId: ic.PassId,
    cameraAreas: FixedList(CameraArea, rc.MAX_CAMERA_AREAS) = .{},
};

// --- Vulkan-exact slot/format/buffer compatibility helpers (shared with RenderGraphEditorUi) ---

pub fn slotDomain(kind: spe.SlotKind) SlotDomain {
    return switch (kind) {
        .uniformBuf, .storageBuf, .vertexBuf, .indexBuf, .indirectBuf => .buf,
        .texSampled, .texStorage, .colorAtt, .depthStencilAtt => .tex,
    };
}

pub fn isColorFormat(fmt: spt.TexFormat) bool {
    return fmt == .Color16 or fmt == .Color8;
}

pub fn isDepthFormat(fmt: spt.TexFormat) bool {
    return fmt == .Depth32 or fmt == .Stencil8;
}

// Mirrors exact Vulkan buffer usage flags in src/render/help/Functions.zig.
pub fn bufTypeMatchesSlot(typ: spt.BufferType, kind: spe.SlotKind) bool {
    return switch (kind) {
        .uniformBuf => typ == .Uniform,
        .storageBuf => typ == .Storage or typ == .IndexStorage or typ == .VertexStorage or typ == .Indirect,
        .indirectBuf => typ == .Indirect,
        .vertexBuf => typ == .Vertex or typ == .VertexStorage,
        .indexBuf => typ == .Index or typ == .IndexStorage,
        .texSampled, .texStorage, .colorAtt, .depthStencilAtt => false,
    };
}

pub fn texFormatMatchesSlot(fmt: spt.TexFormat, kind: spe.SlotKind, isCompositeLayer: bool) bool {
    if (isCompositeLayer) return isColorFormat(fmt);
    return switch (kind) {
        .colorAtt => isColorFormat(fmt),
        .depthStencilAtt => isDepthFormat(fmt),
        .texSampled => isColorFormat(fmt) or fmt == .Depth32,
        .texStorage => isColorFormat(fmt),
        .uniformBuf, .storageBuf, .vertexBuf, .indexBuf, .indirectBuf => false,
    };
}
