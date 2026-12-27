const FixedList = @import("../.structures/FixedList.zig").FixedList;
const String = @import("../globalHelper.zig").String;
const vk = @import("../.modules/vk.zig").c;
const rc = @import("../.configs/renderConfig.zig");

pub const TexDim = enum {
    // Tex1D,
    Tex2D,
    // Tex3D,
    // TexCube,
    // Tex2DArray,
};
pub const TexElemType = enum {
    Float,
    Float2,
    Float4,
    Half4,
    Uint,
    Int,
};

pub const ColorAttAccess = enum {
    Write, // overwrite / clear (no read of previous contents)
    ReadWrite, // load existing contents / alpha blend over previous pass

    pub fn toPipeStage(_: ColorAttAccess) PipeStage {
        return .ColorAtt;
    }

    pub fn toPipeAccess(self: ColorAttAccess) PipeAccess {
        return switch (self) {
            .Write => .ColorAttWrite,
            .ReadWrite => .ColorAttReadWrite,
        };
    }

    pub fn toImageLayout(_: ColorAttAccess) ImageLayout {
        return .Attachment;
    }

    pub fn toTexUsage(_: ColorAttAccess) TexUsage {
        return .{ .colorAtt = true };
    }
};

pub const DepthStencilAttAccess = enum {
    ReadOnly, // depth/stencil test only (depthWrite = false, no clear, allows simultaneous sampling)
    Write, // clear / write depth without reading prior contents
    ReadWrite, // depth test + depth write

    pub fn toPipeStage(_: DepthStencilAttAccess) PipeStage {
        return .EarlyAndLateFragTest;
    }

    pub fn toPipeAccess(self: DepthStencilAttAccess) PipeAccess {
        return switch (self) {
            .ReadOnly => .DepthStencilRead,
            .Write => .DepthStencilWrite,
            .ReadWrite => .DepthStencilReadWrite,
        };
    }

    pub fn toImageLayout(self: DepthStencilAttAccess) ImageLayout {
        return switch (self) {
            .ReadOnly => .ReadOnly,
            .Write, .ReadWrite => .Attachment,
        };
    }

    pub fn toTexUsage(_: DepthStencilAttAccess) TexUsage {
        return .{ .depthAtt = true };
    }

    pub fn toStoreOp(self: DepthStencilAttAccess) vk.VkAttachmentStoreOp {
        return switch (self) {
            .ReadOnly => vk.VK_ATTACHMENT_STORE_OP_NONE,
            .Write, .ReadWrite => vk.VK_ATTACHMENT_STORE_OP_STORE,
        };
    }
};

pub const ShaderColorAttAccess = enum {
    AttRead,
    AttReadWrite,
};

pub const ShaderBufAccess = enum {
    UniformRead,
    StorageRead,
    StorageWrite,
    StorageReadWrite,

    pub fn toPipeAccess(self: ShaderBufAccess) PipeAccess {
        return switch (self) {
            .UniformRead => .UniformRead,
            .StorageRead => .StorageRead,
            .StorageWrite => .StorageWrite,
            .StorageReadWrite => .StorageReadWrite,
        };
    }
};

pub const ShaderTexAccess = enum {
    SampledRead,
    StorageRead,
    StorageWrite,
    StorageReadWrite,

    pub fn toPipeAccess(self: ShaderTexAccess) PipeAccess {
        return switch (self) {
            .SampledRead => .SampledRead,
            .StorageRead => .StorageRead,
            .StorageWrite => .StorageWrite,
            .StorageReadWrite => .StorageReadWrite,
        };
    }

    pub fn toImageLayout(self: ShaderTexAccess) ImageLayout {
        return switch (self) {
            .SampledRead => .ReadOnly,
            .StorageRead, .StorageWrite, .StorageReadWrite => .General,
        };
    }

    pub fn toTexDescriptor(self: ShaderTexAccess) TexDescriptor {
        return switch (self) {
            .SampledRead => .Sampled,
            .StorageRead, .StorageWrite, .StorageReadWrite => .Storage,
        };
    }

    pub fn toTexUsage(self: ShaderTexAccess) TexUsage {
        return switch (self) {
            .SampledRead => .{ .sampled = true },
            .StorageRead, .StorageWrite, .StorageReadWrite => .{ .storage = true },
        };
    }
};

pub const VertexFormat = enum {
    F32,
    Vec2f,
    Vec3f,
    Vec4f,
    Vec2h,
    Vec4h,
    U32,
    Vec4u8Norm,
    Vec4u8,
    Vec2i16Norm,

    pub fn toVkFlag(self: VertexFormat) vk.VkFormat {
        return switch (self) {
            .F32 => vk.VK_FORMAT_R32_SFLOAT,
            .Vec2f => vk.VK_FORMAT_R32G32_SFLOAT,
            .Vec3f => vk.VK_FORMAT_R32G32B32_SFLOAT,
            .Vec4f => vk.VK_FORMAT_R32G32B32A32_SFLOAT,
            .Vec2h => vk.VK_FORMAT_R16G16_SFLOAT,
            .Vec4h => vk.VK_FORMAT_R16G16B16A16_SFLOAT,
            .U32 => vk.VK_FORMAT_R32_UINT,
            .Vec4u8Norm => vk.VK_FORMAT_R8G8B8A8_UNORM,
            .Vec4u8 => vk.VK_FORMAT_R8G8B8A8_UINT,
            .Vec2i16Norm => vk.VK_FORMAT_R16G16_SNORM,
        };
    }
};

pub const VertexInputRate = enum {
    Vertex,
    Instance,

    pub fn toVkFlag(self: VertexInputRate) vk.VkVertexInputRate {
        return switch (self) {
            .Vertex => vk.VK_VERTEX_INPUT_RATE_VERTEX,
            .Instance => vk.VK_VERTEX_INPUT_RATE_INSTANCE,
        };
    }
};

pub const IndexType = enum {
    U16,
    U32,

    pub fn toVkFlag(self: IndexType) vk.VkIndexType {
        return switch (self) {
            .U16 => vk.VK_INDEX_TYPE_UINT16,
            .U32 => vk.VK_INDEX_TYPE_UINT32,
        };
    }
};

pub const TexUsageFlags = packed struct {
    colorAtt: bool = false,
    depthAtt: bool = false,
    storage: bool = false,
    sampled: bool = false,
    transferSrc: bool = false,
    transferDst: bool = true,
};

pub const ShareMode = enum {
    persistent,
    transient,
};

pub const ShaderStage = enum {
    comp,
    vert,
    // tessControl,
    // tessEval,
    // geometry,
    task,
    meshWithTask,
    meshNoTask,
    frag,

    pub fn toPipeStage(self: ShaderStage) PipeStage {
        return switch (self) {
            .comp => .Compute,
            .vert => .Vertex,
            .task => .Task,
            .meshWithTask, .meshNoTask => .Mesh,
            .frag => .Fragment,
        };
    }

    // Mutually exclusive slot index per active shader combination:
    // 0 = task, 1 = vert/mesh/comp, 2 = frag
    pub fn toParamSlotIndex(self: ShaderStage) u8 {
        return switch (self) {
            .task => 0,
            .vert, .meshWithTask, .meshNoTask, .comp => 1,
            .frag => 2,
        };
    }
};

pub const UpdateType = enum {
    Rarely, // Resource once in Memory, updates create a new Resource
    Often, // Resource Created for Every Frame in Flight, keeps Reference to Subresource if Buffer does not change
    PerFrame, // Resource Created for Every Frame in Flight, Descriptor Reference cycles through Sub-Resources always

    // Async, // Resource Created Twice, Collecting + Cycling Between Front and Back Representations to start next batch update when previous update is done (maybe multiple Frames)

    pub fn getCount(self: UpdateType) u8 {
        return switch (self) {
            .Rarely => 1,
            .Often => rc.MAX_IN_FLIGHT,
            .PerFrame => rc.MAX_IN_FLIGHT,
        };
    }
};

pub const ResizeType = enum {
    Block, // Can never Resize
    Grow, // Keeps growing
    Fit, // Resizes on every update
};

pub const TexFormat = enum {
    Color16,
    Color8,
    Swapchain,
    Depth32,
    Stencil8,

    pub fn getFormat(self: TexFormat) vk.VkFormat {
        return switch (self) {
            .Color16 => vk.VK_FORMAT_R16G16B16A16_SFLOAT,
            .Color8 => vk.VK_FORMAT_R8G8B8A8_UNORM,
            .Swapchain => vk.VK_FORMAT_R8G8B8A8_UNORM,
            .Depth32 => vk.VK_FORMAT_D32_SFLOAT,
            .Stencil8 => vk.VK_FORMAT_S8_UINT,
        };
    }

    pub fn getImageAspectFlags(self: TexFormat) vk.VkImageAspectFlags {
        return switch (self) {
            .Color16, .Color8, .Swapchain => vk.VK_IMAGE_ASPECT_COLOR_BIT,
            .Depth32 => vk.VK_IMAGE_ASPECT_DEPTH_BIT,
            .Stencil8 => vk.VK_IMAGE_ASPECT_STENCIL_BIT,
        };
    }

    pub fn bytesPerPixel(self: TexFormat) u32 {
        return switch (self) {
            .Color16 => 8, // R16G16B16A16_SFLOAT
            .Color8 => 4, // R8G8B8A8_UNORM
            .Swapchain => 4,
            .Depth32 => 4, // D32_SFLOAT
            .Stencil8 => 1, // S8_UINT
        };
    }
};

pub const TexDescriptor = enum {
    Storage,
    Sampled,
};

pub const TexDescriptorUsage = enum {
    StorageOnly,
    SampledOnly,
    StorageSampled,
    None,
};

pub const TexUsage = packed struct {
    colorAtt: bool = false, // VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT
    depthAtt: bool = false, // VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT
    storage: bool = false, // VK_IMAGE_USAGE_STORAGE_BIT
    sampled: bool = false, // VK_IMAGE_USAGE_SAMPLED_BIT
    transferSrc: bool = false, // Always?
    transferDst: bool = true, // Always?

    pub fn getDescriptorUsage(self: TexUsage) TexDescriptorUsage {
        if (self.sampled and self.storage) return .StorageSampled;
        if (self.storage) return .StorageOnly;
        if (self.sampled) return .SampledOnly;
        return .None;
    }

    pub fn merge(self: *TexUsage, mask: TexUsage) void {
        self.colorAtt |= mask.colorAtt;
        self.depthAtt |= mask.depthAtt;
        self.storage |= mask.storage;
        self.sampled |= mask.sampled;
        self.transferSrc |= mask.transferSrc;
        self.transferDst |= mask.transferDst;
    }

    pub fn getImageUse(self: *const TexUsage) vk.VkImageUsageFlags {
        var flags: vk.VkImageUsageFlags = 0;
        if (self.colorAtt) flags |= vk.VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT;
        if (self.depthAtt) flags |= vk.VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT;
        if (self.storage) flags |= vk.VK_IMAGE_USAGE_STORAGE_BIT;
        if (self.sampled) flags |= vk.VK_IMAGE_USAGE_SAMPLED_BIT;
        if (self.transferSrc) flags |= vk.VK_IMAGE_USAGE_TRANSFER_SRC_BIT;
        if (self.transferDst) flags |= vk.VK_IMAGE_USAGE_TRANSFER_DST_BIT;
        return flags;
    }
};

pub const MemUsage = enum {
    Gpu,
    CpuWrite,
    CpuRead,
};

pub const BufferType = enum {
    Storage,
    Uniform,
    IndexStorage,
    Index,
    VertexStorage,
    Vertex,
    Staging,
    Indirect,
};

pub const ImageLayout = enum {
    Undefined,
    General,
    Attachment,
    ReadOnly,
    TransferSrc,
    TransferDst,
    PresentSrc,
    //more exist

    pub fn toVkFlag(self: ImageLayout) vk.VkImageLayout {
        return switch (self) {
            .Undefined => vk.VK_IMAGE_LAYOUT_UNDEFINED,
            .General => vk.VK_IMAGE_LAYOUT_GENERAL, // for Storage Images / Compute Writes
            .Attachment => vk.VK_IMAGE_LAYOUT_ATTACHMENT_OPTIMAL, // Replaces All Attachments (Outputs)
            .ReadOnly => vk.VK_IMAGE_LAYOUT_READ_ONLY_OPTIMAL, // // Any read-only access: sampled, depth read-only, input attachments
            .TransferSrc => vk.VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL,
            .TransferDst => vk.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL,
            .PresentSrc => vk.VK_IMAGE_LAYOUT_PRESENT_SRC_KHR,
        };
    }
};

pub const PipeStage = enum {
    None,

    // Graphics pipeline (logical execution order)
    DrawIndirect,
    IndexInput,
    VertexAttributeInput,
    VertexInput,
    Vertex,
    Task,
    Mesh,
    PreRasterizationShaders,
    EarlyFragTest,
    Fragment,
    LateFragTest,
    EarlyAndLateFragTest,
    ColorAtt,
    AllGraphics,

    // Compute pipeline (independent of graphics; ordered after DrawIndirect for indirect dispatch)
    Compute,

    // Transfer pipeline (independent of graphics and compute)
    Copy,
    Blit,
    Clear,
    Transfer, // Copy | Blit | Resolve | Clear

    // Whole queue / Host pseudo-stage
    AllCmds,
    Host,

    pub fn toVkFlag(self: PipeStage) vk.VkPipelineStageFlagBits2 {
        return switch (self) {
            .None => vk.VK_PIPELINE_STAGE_2_NONE,

            // Graphics pipeline (logical execution order)
            .DrawIndirect => vk.VK_PIPELINE_STAGE_2_DRAW_INDIRECT_BIT,
            .IndexInput => vk.VK_PIPELINE_STAGE_2_INDEX_INPUT_BIT,
            .VertexAttributeInput => vk.VK_PIPELINE_STAGE_2_VERTEX_ATTRIBUTE_INPUT_BIT,
            .VertexInput => vk.VK_PIPELINE_STAGE_2_VERTEX_INPUT_BIT, // IndexInput | VertexAttributeInput
            .Vertex => vk.VK_PIPELINE_STAGE_2_VERTEX_SHADER_BIT,
            .Task => vk.VK_PIPELINE_STAGE_2_TASK_SHADER_BIT_EXT,
            .Mesh => vk.VK_PIPELINE_STAGE_2_MESH_SHADER_BIT_EXT,
            .PreRasterizationShaders => vk.VK_PIPELINE_STAGE_2_PRE_RASTERIZATION_SHADERS_BIT, // Vertex | Task | Mesh
            .EarlyFragTest => vk.VK_PIPELINE_STAGE_2_EARLY_FRAGMENT_TESTS_BIT,
            .Fragment => vk.VK_PIPELINE_STAGE_2_FRAGMENT_SHADER_BIT,
            .LateFragTest => vk.VK_PIPELINE_STAGE_2_LATE_FRAGMENT_TESTS_BIT,
            .EarlyAndLateFragTest => vk.VK_PIPELINE_STAGE_2_EARLY_FRAGMENT_TESTS_BIT | vk.VK_PIPELINE_STAGE_2_LATE_FRAGMENT_TESTS_BIT,
            .ColorAtt => vk.VK_PIPELINE_STAGE_2_COLOR_ATTACHMENT_OUTPUT_BIT,
            .AllGraphics => vk.VK_PIPELINE_STAGE_2_ALL_GRAPHICS_BIT,

            // Compute pipeline (independent of graphics; ordered after DrawIndirect for indirect dispatch)
            .Compute => vk.VK_PIPELINE_STAGE_2_COMPUTE_SHADER_BIT,

            // Transfer pipeline (independent of graphics and compute)
            .Copy => vk.VK_PIPELINE_STAGE_2_COPY_BIT,
            .Blit => vk.VK_PIPELINE_STAGE_2_BLIT_BIT,
            .Clear => vk.VK_PIPELINE_STAGE_2_CLEAR_BIT,
            .Transfer => vk.VK_PIPELINE_STAGE_2_ALL_TRANSFER_BIT, // Copy | Blit | Resolve | Clear

            // Whole queue / Host pseudo-stage
            .AllCmds => vk.VK_PIPELINE_STAGE_2_ALL_COMMANDS_BIT,
            .Host => vk.VK_PIPELINE_STAGE_2_HOST_BIT,
        };
    }
};

pub const PipeAccess = enum {
    None,

    // Fixed-function pre-shader input (DrawIndirect / IndexInput / VertexAttributeInput)
    IndirectRead,
    IndexRead,
    VertexAttributeRead,

    // Descriptor heaps (any shader stage)
    ResourceHeapRead,
    SamplerHeapRead,

    // Shader stages (Vertex / Task / Mesh / Fragment / Compute)
    UniformRead,
    SampledRead,
    StorageRead,
    StorageWrite,
    StorageReadWrite,

    // Fragment tests (EarlyFragTest / LateFragTest)
    DepthStencilRead,
    DepthStencilWrite,
    DepthStencilReadWrite,

    // Color attachment output (ColorAtt)
    ColorAttRead,
    ColorAttWrite,
    ColorAttReadWrite,

    // Transfer (Copy / Blit / Clear / Transfer)
    TransferRead,
    TransferWrite,
    TransferReadWrite,

    // Host pseudo-stage (Host)
    HostRead,
    HostWrite,

    // Generic fallback (any stage)
    MemoryRead,
    MemoryWrite,
    MemoryReadWrite,

    pub fn toVkFlag(self: PipeAccess) vk.VkAccessFlagBits2 {
        return switch (self) {
            .None => vk.VK_ACCESS_2_NONE,

            // Fixed-function pre-shader input (DrawIndirect / IndexInput / VertexAttributeInput)
            .IndirectRead => vk.VK_ACCESS_2_INDIRECT_COMMAND_READ_BIT,
            .IndexRead => vk.VK_ACCESS_2_INDEX_READ_BIT,
            .VertexAttributeRead => vk.VK_ACCESS_2_VERTEX_ATTRIBUTE_READ_BIT,

            // Descriptor heaps (any shader stage)
            .ResourceHeapRead => vk.VK_ACCESS_2_RESOURCE_HEAP_READ_BIT_EXT,
            .SamplerHeapRead => vk.VK_ACCESS_2_SAMPLER_HEAP_READ_BIT_EXT,

            // Shader stages (Vertex / Task / Mesh / Fragment / Compute)
            .UniformRead => vk.VK_ACCESS_2_UNIFORM_READ_BIT,
            .SampledRead => vk.VK_ACCESS_2_SHADER_SAMPLED_READ_BIT,
            .StorageRead => vk.VK_ACCESS_2_SHADER_STORAGE_READ_BIT,
            .StorageWrite => vk.VK_ACCESS_2_SHADER_STORAGE_WRITE_BIT,
            .StorageReadWrite => vk.VK_ACCESS_2_SHADER_STORAGE_READ_BIT | vk.VK_ACCESS_2_SHADER_STORAGE_WRITE_BIT,

            // Fragment tests (EarlyFragTest / LateFragTest)
            .DepthStencilRead => vk.VK_ACCESS_2_DEPTH_STENCIL_ATTACHMENT_READ_BIT,
            .DepthStencilWrite => vk.VK_ACCESS_2_DEPTH_STENCIL_ATTACHMENT_WRITE_BIT,
            .DepthStencilReadWrite => vk.VK_ACCESS_2_DEPTH_STENCIL_ATTACHMENT_READ_BIT | vk.VK_ACCESS_2_DEPTH_STENCIL_ATTACHMENT_WRITE_BIT,

            // Color attachment output (ColorAtt)
            .ColorAttRead => vk.VK_ACCESS_2_COLOR_ATTACHMENT_READ_BIT,
            .ColorAttWrite => vk.VK_ACCESS_2_COLOR_ATTACHMENT_WRITE_BIT,
            .ColorAttReadWrite => vk.VK_ACCESS_2_COLOR_ATTACHMENT_READ_BIT | vk.VK_ACCESS_2_COLOR_ATTACHMENT_WRITE_BIT,

            // Transfer (Copy / Blit / Clear / Transfer)
            .TransferRead => vk.VK_ACCESS_2_TRANSFER_READ_BIT,
            .TransferWrite => vk.VK_ACCESS_2_TRANSFER_WRITE_BIT,
            .TransferReadWrite => vk.VK_ACCESS_2_TRANSFER_READ_BIT | vk.VK_ACCESS_2_TRANSFER_WRITE_BIT,

            // Host pseudo-stage (Host)
            .HostRead => vk.VK_ACCESS_2_HOST_READ_BIT,
            .HostWrite => vk.VK_ACCESS_2_HOST_WRITE_BIT,

            // Generic fallback (any stage)
            .MemoryRead => vk.VK_ACCESS_2_MEMORY_READ_BIT,
            .MemoryWrite => vk.VK_ACCESS_2_MEMORY_WRITE_BIT,
            .MemoryReadWrite => vk.VK_ACCESS_2_MEMORY_READ_BIT | vk.VK_ACCESS_2_MEMORY_WRITE_BIT,
        };
    }

    pub fn isReadOnly(self: PipeAccess) bool {
        return switch (self) {
            .IndirectRead,
            .IndexRead,
            .VertexAttributeRead,
            .ResourceHeapRead,
            .SamplerHeapRead,
            .UniformRead,
            .SampledRead,
            .StorageRead,
            .DepthStencilRead,
            .ColorAttRead,
            .TransferRead,
            .HostRead,
            .MemoryRead,
            => true,
            .None,
            .StorageWrite,
            .StorageReadWrite,
            .DepthStencilWrite,
            .DepthStencilReadWrite,
            .ColorAttWrite,
            .ColorAttReadWrite,
            .TransferWrite,
            .TransferReadWrite,
            .HostWrite,
            .MemoryWrite,
            .MemoryReadWrite,
            => false,
        };
    }

    pub fn isWrite(self: PipeAccess) bool {
        return self.writeOnlyBits() != 0;
    }

    pub fn writeOnlyBits(self: PipeAccess) vk.VkAccessFlagBits2 {
        const writeMask: vk.VkAccessFlagBits2 =
            vk.VK_ACCESS_2_SHADER_STORAGE_WRITE_BIT |
            vk.VK_ACCESS_2_DEPTH_STENCIL_ATTACHMENT_WRITE_BIT |
            vk.VK_ACCESS_2_COLOR_ATTACHMENT_WRITE_BIT |
            vk.VK_ACCESS_2_TRANSFER_WRITE_BIT |
            vk.VK_ACCESS_2_HOST_WRITE_BIT |
            vk.VK_ACCESS_2_MEMORY_WRITE_BIT;
        return self.toVkFlag() & writeMask;
    }
};
