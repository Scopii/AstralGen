const VertexAttribute = @import("../render/types/pass/VertexAttribute.zig").VertexAttribute;
const FixedList = @import("../.structures/FixedList.zig").FixedList;
const rc = @import("../.configs/renderConfig.zig");
const vk = @import("../.modules/vk.zig").c;
const vhE = @import("../render/help/Enums.zig");
const std = @import("std");

pub const ShaderBufKind = enum {
    UniformRead,
    StorageRead,
    StorageWrite,
    StorageReadWrite,

    pub fn toPipeAccess(self: ShaderBufKind) vhE.PipeAccess {
        return switch (self) {
            .UniformRead => .UniformRead,
            .StorageRead => .StorageRead,
            .StorageWrite => .StorageWrite,
            .StorageReadWrite => .StorageReadWrite,
        };
    }

    pub fn slangResourceType(self: ShaderBufKind) []const u8 {
        return switch (self) {
            .UniformRead => "ConstantBuffer",
            .StorageRead => "StructuredBuffer",
            .StorageWrite, .StorageReadWrite => "RWStructuredBuffer",
        };
    }

    pub fn slangHeapPrefix(self: ShaderBufKind) []const u8 {
        return switch (self) {
            .UniformRead => "_heap_ubo_",
            .StorageRead => "_heap_ssbo_",
            .StorageWrite, .StorageReadWrite => "_heap_rwssbo_",
        };
    }
};

pub const ShaderTexKind = enum {
    SampledRead,
    StorageRead,
    StorageWrite,
    StorageReadWrite,

    pub fn toPipeAccess(self: ShaderTexKind) vhE.PipeAccess {
        return switch (self) {
            .SampledRead => .SampledRead,
            .StorageRead => .StorageRead,
            .StorageWrite => .StorageWrite,
            .StorageReadWrite => .StorageReadWrite,
        };
    }

    pub fn toImageLayout(self: ShaderTexKind) vhE.ImageLayout {
        return switch (self) {
            .SampledRead => .ReadOnly,
            .StorageRead, .StorageWrite, .StorageReadWrite => .General,
        };
    }

    pub fn toTexDescriptor(self: ShaderTexKind) vhE.TexDescriptor {
        return switch (self) {
            .SampledRead => .Sampled,
            .StorageRead, .StorageWrite, .StorageReadWrite => .Storage,
        };
    }

    pub fn toTexUsage(self: ShaderTexKind) vhE.TexUsage {
        return switch (self) {
            .SampledRead => .{ .sampled = true },
            .StorageRead, .StorageWrite, .StorageReadWrite => .{ .storage = true },
        };
    }

    pub fn slangResourceType(self: ShaderTexKind) []const u8 {
        return switch (self) {
            .SampledRead => "Texture2D",
            .StorageRead, .StorageWrite, .StorageReadWrite => "RWTexture2D",
        };
    }

    pub fn slangHeapPrefix(self: ShaderTexKind) []const u8 {
        return switch (self) {
            .SampledRead => "_heap_tex_",
            .StorageRead, .StorageWrite, .StorageReadWrite => "_heap_rwtex_",
        };
    }
};

pub const ShaderSlot = union(enum) {
    buf: BufSlot,
    tex: TexSlot,
    colorOut: ColorOutSlot,
    depthOut: DepthOutSlot,
    vertexBuf: VertexBufSlot,
    vertexAttrib: VertexAttribute,

    pub const BufSlot = struct {
        name: []const u8,
        kind: ShaderBufKind,
        slangType: []const u8,
    };

    pub const TexSlot = struct {
        name: []const u8,
        kind: ShaderTexKind,
        slangType: []const u8,
    };

    pub const ColorOutSlot = struct {
        name: []const u8,
        location: u8,
    };

    pub const DepthOutSlot = struct {
        name: []const u8,
    };

    pub const VertexBufSlot = struct {
        name: []const u8,
        binding: u32,
        stride: u32,
        inputRate: vk.VkVertexInputRate = vk.VK_VERTEX_INPUT_RATE_VERTEX,
    };

    pub fn initBuf(name: []const u8, kind: ShaderBufKind, slangType: []const u8) ShaderSlot {
        return .{ .buf = .{ .name = name, .kind = kind, .slangType = slangType } };
    }

    pub fn initTex(name: []const u8, kind: ShaderTexKind, slangType: []const u8) ShaderSlot {
        return .{ .tex = .{ .name = name, .kind = kind, .slangType = slangType } };
    }

    pub fn initColorOut(name: []const u8, location: u8) ShaderSlot {
        return .{ .colorOut = .{ .name = name, .location = location } };
    }

    pub fn initDepthOut(name: []const u8) ShaderSlot {
        return .{ .depthOut = .{ .name = name } };
    }

    pub fn initVertexBuf(name: []const u8, binding: u32, stride: u32, inputRate: vk.VkVertexInputRate) ShaderSlot {
        return .{ .vertexBuf = .{ .name = name, .binding = binding, .stride = stride, .inputRate = inputRate } };
    }

    pub fn initVertexAttrib(location: u32, binding: u32, format: vk.VkFormat, offset: u32) ShaderSlot {
        return .{ .vertexAttrib = .{ .location = location, .binding = binding, .format = format, .offset = offset } };
    }
};

pub const ShaderDef = struct {
    typ: vhE.ShaderStage,
    shaderFilePath: []const u8,
    spvFile: []const u8,
    slots: FixedList(ShaderSlot, rc.MAX_SHADER_SLOTS) = .{},
    paramWordCount: u16 = 0,

    pub fn init(typ: vhE.ShaderStage, shaderFilePath: []const u8, spvFile: []const u8, slots: []const ShaderSlot) ShaderDef {
        var shaderDef = ShaderDef{
            .typ = typ,
            .shaderFilePath = shaderFilePath,
            .spvFile = spvFile,
        };
        std.debug.assert(slots.len <= rc.MAX_SHADER_SLOTS);
        shaderDef.slots.appendSliceAssumeCapacity(slots);

        var wordCount: u16 = 0;
        for (slots) |slot| {
            switch (slot) {
                .buf, .tex => wordCount += 1,
                .colorOut, .depthOut, .vertexBuf, .vertexAttrib => {},
            }
        }
        shaderDef.paramWordCount = wordCount;
        return shaderDef;
    }
};
