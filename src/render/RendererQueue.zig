const AlignedShaderData = @import("../shader/ShaderData.zig").AlignedShaderData;
const UnionList = @import("../.structures/UnionList.zig").UnionList;
const TexDesc = @import("../render/types/res/Texture.zig").TexDesc;
const BufDesc = @import("../render/types/res/Buffer.zig").BufDesc;
const ShaderDef = @import("../shader/ShaderDef.zig").ShaderDef;
const ShaderId = @import("../.configs/idConfig.zig").ShaderId;
const TexId = @import("../.configs/idConfig.zig").TexId;
const BufId = @import("../.configs/idConfig.zig").BufId;
const Window = @import("../window/Window.zig").Window;
const vk = @import("../.modules/vk.zig").c;

pub const RendererQueue = UnionList(RendererEvent, 127);

pub const RendererEvent = union(enum) {
    toggleGpuProfiling,

    addTexture: struct { texId: TexId, texDesc: TexDesc, data: ?[]const u8 },
    addBuffer: struct { bufId: BufId, bufDesc: BufDesc, data: ?[]const u8 },
    updateBuffer: struct { bufId: BufId, data: []const u8 },
    updateBufferSegment: struct { bufId: BufId, data: []const u8, elementOffset: u32 },
    updateTexture: struct { texId: TexId, data: []const u8 },
    removeTexture: TexId,
    removeBuffer: BufId,
    updateWindowState: Window,

    addShader: struct { shaderId: ShaderId, shaderDef: ShaderDef, data: AlignedShaderData },
};
