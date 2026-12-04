pub const PassAttrib = @import("../../../src/render/types/pass/PassDefinition.zig").PassAttribute;
pub const VertexAttribute = @import("../../../src/render/types/pass/VertexAttribute.zig").VertexAttribute;
pub const PassDefinition = @import("../../../src/render/types/pass/PassDefinition.zig").PassDefinition;

pub const ComputeExec = @import("../../../src/render/types/pass/PassDefinition.zig").ComputeExec;
pub const ComputeIndirectExec = @import("../../../src/render/types/pass/PassDefinition.zig").ComputeIndirectExec;
pub const TaskOrMeshIndirectExec = @import("../../../src/render/types/pass/PassDefinition.zig").TaskOrMeshIndirectExec;
pub const VertexExec = @import("../../../src/render/types/pass/PassDefinition.zig").VertexExec;
pub const VertexIndexedExec = @import("../../../src/render/types/pass/PassDefinition.zig").VertexIndexedExec;

pub const VertexBufferSlot = @import("../../../src/render/types/pass/VertexBufferUse.zig").VertexBufSlot;
pub const IndexBufferSlot = @import("../../../src/render/types/pass/IndexBufferUse.zig").IndexBufSlot;
pub const ColorAttSlot = @import("../../../src/render/types/pass/AttachmentUse.zig").ColorAttSlot;
pub const DepthStencilAttSlot = @import("../../../src/render/types/pass/AttachmentUse.zig").DepthStencilAttSlot;
pub const TextureSlot = @import("../../../src/render/types/pass/TextureUse.zig").TextureSlot;
pub const BufferSlot = @import("../../../src/render/types/pass/BufferUse.zig").BufferSlot;

pub const TextureStringLink = @import("../../../src/renderGraph/components.zig").TextureStringLink;
pub const BufferStringLink = @import("../../../src/renderGraph/components.zig").BufferStringLink;

pub const ShaderDef = @import("../../../src/shader/ShaderDef.zig").ShaderDef;

pub const BufPassId = @import("../../.configs/idConfig.zig").BufPassId;
pub const TexPassId = @import("../../.configs/idConfig.zig").TexPassId;
pub const TexId = @import("../../.configs/idConfig.zig").TexId;
pub const BufId = @import("../../.configs/idConfig.zig").BufId;
