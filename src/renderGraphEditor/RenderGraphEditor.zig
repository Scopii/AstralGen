const LinkedMap = @import("../.structures/LinkedMap.zig").LinkedMap;
// const Viewport = @import("../viewport/Viewport.zig").Viewport;
const KeyPool = @import("../.structures/KeyPool.zig").KeyPool;
const String = @import("../globalHelper.zig").String;
const rc = @import("../.configs/renderConfig.zig");
const sc = @import("../.configs/shaderConfig.zig");
const ic = @import("../.configs/idConfig.zig");
const std = @import("std");

const PassId = ic.PassId;
const PassDefId = ic.PassDefId;
// const BufPassId = ic.BufPassId;
// const TexPassId = ic.TexPassId;
// const ShaderId = ic.ShaderId;
// const ViewportId = ic.ViewportId;
// const WindowId = ic.WindowId;

// const PassDef = @import("GraphTypes.zig").PassDef;
// const TextureDef = @import("GraphTypes.zig").TextureDef;
// const BufferDef = @import("GraphTypes.zig").BufferDef;
// const WindowNode = @import("GraphTypes.zig").WindowNode;

// const ShaderDef = @import("../shader/ShaderDef.zig").ShaderDef;

// pub const MAX_SLOT_LINKS: u16 = 256;
// pub const MAX_COMPOSITE_LINKS: u16 = 128;
// pub const MAX_VIEWPORT_WINDOW_LINKS: u16 = 64;

// windowPool: KeyPool(u8, rc.MAX_WINDOWS) = .{},
// windowNodes: LinkedMap(WindowNode, rc.MAX_WINDOWS, u8, rc.MAX_WINDOW_KEYSPACE) = .{},

// viewportPool: KeyPool(u8, rc.MAX_VIEWPORTS) = .{},
// viewports: LinkedMap(Viewport, rc.MAX_VIEWPORTS, u8, rc.MAX_VIEWPORTS) = .{},

// passPool: KeyPool(u8, rc.PASS_MAX) = .{},
// passes: LinkedMap(PassDef, rc.PASS_MAX, u8, rc.PASS_MAX) = .{},

// texturePool: KeyPool(u16, rc.TEX_MAX) = .{},
// textures: LinkedMap(TextureDef, rc.TEX_MAX, TexPassId, rc.TEX_MAX) = .{},

// bufferPool: KeyPool(u16, rc.BUF_MAX) = .{},
// buffers: LinkedMap(BufferDef, rc.BUF_MAX, BufPassId, rc.BUF_MAX) = .{},

// shaderPool: KeyPool(u16, sc.SHADER_MAX) = .{},
// shaders: LinkedMap(ShaderDef, sc.SHADER_MAX, ShaderId, sc.SHADER_MAX) = .{},

// compositeLinkPool: KeyPool(u16, sc.SHADER_MAX) = .{},
// compositeLinks: LinkedMap(ShaderDef, sc.SHADER_MAX, ShaderId, sc.SHADER_MAX) = .{},

// slotLinkPool: KeyPool(u16, sc.SHADER_MAX) = .{},
// slotLinks: LinkedMap(ShaderDef, sc.SHADER_MAX, ShaderId, sc.SHADER_MAX) = .{},

// windowLinkPool: KeyPool(u16, sc.SHADER_MAX) = .{},
// windowLinks: LinkedMap(ShaderDef, sc.SHADER_MAX, ShaderId, sc.SHADER_MAX) = .{},

pub const Pass = struct {
    name: String(30, "Pass") = .{},
    
};

pub const RenderGraphEditorData = struct {
    updateCounter: u64 = 0,

    passLinks: LinkedMap(PassDefId, rc.PASS_MAX, PassId, rc.PASS_MAX) = .{},
};

pub const RenderGraphEditorSys = struct {};
