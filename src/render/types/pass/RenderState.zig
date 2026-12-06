const vk = @import("../../../.modules/vk.zig").c;

pub const VulkanBool = enum {
    False,
    True,

    pub fn toVkFlag(self: VulkanBool) vk.VkBool32 {
        return switch (self) {
            .False => vk.VK_FALSE,
            .True => vk.VK_TRUE,
        };
    }
};

pub const PrimitiveRestart = VulkanBool;
pub const RasterDiscard = VulkanBool;
pub const DepthBoundsTest = VulkanBool;
pub const DepthBias = VulkanBool;
pub const DepthClamp = VulkanBool;
pub const DepthTest = VulkanBool;
pub const DepthWrite = VulkanBool;
pub const StencilTest = VulkanBool;
pub const ColorBlend = VulkanBool;
pub const AlphaToOne = VulkanBool;
pub const AlphaToCoverage = VulkanBool;
pub const LogicOp = VulkanBool;

pub const PolygonMode = enum {
    Fill,

    pub fn toVkFlag(self: PolygonMode) vk.VkPolygonMode {
        return switch (self) {
            .Fill => vk.VK_POLYGON_MODE_FILL,
        };
    }
};

pub const CullMode = enum {
    Front,
    None,
    Back,

    pub fn toVkFlag(self: CullMode) vk.VkCullModeFlags {
        return switch (self) {
            .Front => vk.VK_CULL_MODE_FRONT_BIT,
            .None => vk.VK_CULL_MODE_NONE,
            .Back => vk.VK_CULL_MODE_BACK_BIT,
        };
    }
};

pub const FrontFace = enum {
    Clockwise,
    CounterClockwise,

    pub fn toVkFlag(self: FrontFace) vk.VkFrontFace {
        return switch (self) {
            .Clockwise => vk.VK_FRONT_FACE_CLOCKWISE,
            .CounterClockwise => vk.VK_FRONT_FACE_COUNTER_CLOCKWISE,
        };
    }
};

pub const Topology = enum {
    TriangleList,

    pub fn toVkFlag(self: Topology) vk.VkPrimitiveTopology {
        return switch (self) {
            .TriangleList => vk.VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST,
        };
    }
};

pub const RasterSamples = enum(vk.VkSampleCountFlagBits) {
    OneBit,

    pub fn toVkFlag(self: RasterSamples) vk.VkSampleCountFlagBits {
        return switch (self) {
            .OneBit => vk.VK_SAMPLE_COUNT_1_BIT,
        };
    }
};

pub const Sample = struct {
    sampling: RasterSamples,

    sampleMask: enum {
        White,

        pub fn toVkFlag(self: @This()) vk.VkSampleMask {
            return switch (self) {
                .White => 0xFFFFFFFF,
            };
        }
    },
};

pub const DepthCompare = enum {
    Greater,
    Less,

    pub fn toVkFlag(self: @This()) vk.VkCompareOp {
        return switch (self) {
            .Greater => vk.VK_COMPARE_OP_GREATER,
            .Less => vk.VK_COMPARE_OP_LESS,
        };
    }
};

pub const DepthValues = struct {
    constant: f32 = 0.0,
    clamp: f32 = 0.0,
    slope: f32 = 0.0,
};

pub const StencilOp = struct {
    faceMask: enum {
        FaceFrontAndBack,

        pub fn toVkFlag(self: @This()) vk.VkStencilFaceFlags {
            return switch (self) {
                .FaceFrontAndBack => vk.VK_STENCIL_FACE_FRONT_AND_BACK,
            };
        }
    },

    failOp: enum {
        Keep,

        pub fn toVkFlag(self: @This()) vk.VkStencilOp {
            return switch (self) {
                .Keep => vk.VK_STENCIL_OP_KEEP,
            };
        }
    },

    passOp: enum(vk.VkStencilOp) {
        Keep,

        pub fn toVkFlag(self: @This()) vk.VkStencilOp {
            return switch (self) {
                .Keep => vk.VK_STENCIL_OP_KEEP,
            };
        }
    },

    depthFailOp: enum(vk.VkStencilOp) {
        Keep,

        pub fn toVkFlag(self: @This()) vk.VkStencilOp {
            return switch (self) {
                .Keep => vk.VK_STENCIL_OP_KEEP,
            };
        }
    },

    compareOp: enum {
        Always,

        pub fn toVkFlag(self: @This()) vk.VkCompareOp {
            return switch (self) {
                .Always => vk.VK_COMPARE_OP_ALWAYS,
            };
        }
    },
};

pub const StencilCompare = struct {
    faceMask: enum {
        FaceFrontAndBack,

        pub fn toVkFlag(self: @This()) vk.VkStencilFaceFlags {
            return switch (self) {
                .FaceFrontAndBack => vk.VK_STENCIL_FACE_FRONT_AND_BACK,
            };
        }
    },
    mask: u32,
};

pub const StencilWrite = struct {
    faceMask: enum {
        FaceFrontAndBack,

        pub fn toVkFlag(self: @This()) vk.VkStencilFaceFlags {
            return switch (self) {
                .FaceFrontAndBack => vk.VK_STENCIL_FACE_FRONT_AND_BACK,
            };
        }
    },
    mask: u32,
};

pub const StencilReference = struct {
    faceMask: enum {
        FaceFrontAndBack,

        pub fn toVkFlag(self: @This()) vk.VkStencilFaceFlags {
            return switch (self) {
                .FaceFrontAndBack => vk.VK_STENCIL_FACE_FRONT_AND_BACK,
            };
        }
    },
    mask: u32,
};

pub const ColorBlendEquation = struct {
    srcColor: BlendFactor,

    dstColor: BlendFactor,

    colorOperation: enum {
        Add,

        pub fn toVkFlag(self: @This()) vk.VkBlendOp {
            return switch (self) {
                .Add => vk.VK_BLEND_OP_ADD,
            };
        }
    },

    srcAlpha: BlendFactor,

    dstAlpha: BlendFactor,
    
    alphaOperation: enum {
        Add,

        pub fn toVkFlag(self: @This()) vk.VkBlendOp {
            return switch (self) {
                .Add => vk.VK_BLEND_OP_ADD,
            };
        }
    },

    pub const BlendFactor = enum {
        SrcAlpha,
        OneMinusSrcAlpha,
        One,
        Zero,

        pub fn toVkFlag(self: @This()) vk.VkBlendFactor {
            return switch (self) {
                .SrcAlpha => vk.VK_BLEND_FACTOR_SRC_ALPHA,
                .OneMinusSrcAlpha => vk.VK_BLEND_FACTOR_ONE_MINUS_SRC_ALPHA,
                .One => vk.VK_BLEND_FACTOR_ONE,
                .Zero => vk.VK_BLEND_FACTOR_ZERO,
            };
        }
    };
};

pub const BlendConstants = struct {
    red: f32 = 0.0,
    green: f32 = 0.0,
    blue: f32 = 0.0,
    alpha: f32 = 0.0,
};

pub const ColorWriteMask = enum {
    RGBA,

    pub fn toVkFlag(self: @This()) vk.VkColorComponentFlags {
        return switch (self) {
            .RGBA => vk.VK_COLOR_COMPONENT_R_BIT | vk.VK_COLOR_COMPONENT_G_BIT | vk.VK_COLOR_COMPONENT_B_BIT | vk.VK_COLOR_COMPONENT_A_BIT,
        };
    }
};

pub const LogicOpType = enum {
    Copy,

    pub fn toVkFlag(self: @This()) vk.VkLogicOp {
        return switch (self) {
            .Copy => vk.VK_LOGIC_OP_COPY,
        };
    }
};

pub const ConservativeRasterMode = enum {
    ConservativeRasterDisabled,

    pub fn toVkFlag(self: @This()) vk.VkConservativeRasterizationModeEXT {
        return switch (self) {
            .ConservativeRasterDisabled => vk.VK_CONSERVATIVE_RASTERIZATION_MODE_DISABLED_EXT,
        };
    }
};

pub const FragShadingRate = struct {
    width: u32 = 1,
    height: u32 = 1,
    operation1: enum {
        Keep,

        pub fn toVkFlag(self: @This()) vk.VkFragmentShadingRateCombinerOpKHR {
            return switch (self) {
                .Keep => vk.VK_FRAGMENT_SHADING_RATE_COMBINER_OP_KEEP_KHR,
            };
        }
    },
    operation2: enum {
        Keep,

        pub fn toVkFlag(self: @This()) vk.VkFragmentShadingRateCombinerOpKHR {
            return switch (self) {
                .Keep => vk.VK_FRAGMENT_SHADING_RATE_COMBINER_OP_KEEP_KHR,
            };
        }
    },
};

// Full Render State Struct
pub const RenderState = struct {
    // Rasterization & Geometry
    polygonMode: PolygonMode = .Fill,
    cullMode: CullMode = .Front,
    frontFace: FrontFace = .Clockwise,
    topology: Topology = .TriangleList,

    primitiveRestart: PrimitiveRestart = .False,
    rasterDiscard: RasterDiscard = .False,
    rasterSamples: RasterSamples = .OneBit,

    sample: Sample = .{ .sampling = .OneBit, .sampleMask = .White },

    // Depth & Stencil
    depthBoundsTest: DepthBoundsTest = .False,
    depthBias: DepthBias = .False,
    depthClamp: DepthClamp = .False,
    depthTest: DepthTest = .False,
    depthWrite: DepthWrite = .False,
    depthCompare: DepthCompare = .Greater, // LESS, for normal Z
    depthValues: DepthValues = .{},

    stencilTest: StencilTest = .False,
    stencilOp: StencilOp = .{ .faceMask = .FaceFrontAndBack, .failOp = .Keep, .passOp = .Keep, .depthFailOp = .Keep, .compareOp = .Always },
    stencilCompare: StencilCompare = .{ .faceMask = .FaceFrontAndBack, .mask = 0xFFFFFFFF },
    stencilWrite: StencilWrite = .{ .faceMask = .FaceFrontAndBack, .mask = 0xFFFFFFFF },
    stencilReference: StencilReference = .{ .faceMask = .FaceFrontAndBack, .mask = 0 },

    // Color & Blending
    colorBlend: ColorBlend = .True,

    colorBlendEquation: ColorBlendEquation = .{
        .srcColor = .SrcAlpha,
        .dstColor = .OneMinusSrcAlpha,
        .colorOperation = .Add,
        .srcAlpha = .One,
        .dstAlpha = .Zero,
        .alphaOperation = .Add,
    },

    blendConstants: BlendConstants = .{},
    colorWriteMask: ColorWriteMask = .RGBA,

    alphaToOne: AlphaToOne = .False,
    alphaToCoverage: AlphaToCoverage = .False,

    logicOp: LogicOp = .False,
    logicOpType: LogicOpType = .Copy,

    // Advanced / Debug
    lineWidth: f32 = 2.0,
    conservativeRasterMode: ConservativeRasterMode = .ConservativeRasterDisabled,

    fragShadingRate: FragShadingRate = .{ .width = 1, .height = 1, .operation1 = .Keep, .operation2 = .Keep },
};

// Full RenderState Union
pub const RenderStateUnion = union(enum) {
    // Rasterization & Geometry
    polygonMode: PolygonMode,
    cullMode: CullMode,
    frontFace: FrontFace,
    topology: Topology,

    primitiveRestart: PrimitiveRestart,
    rasterDiscard: RasterDiscard,
    rasterSamples: RasterSamples,

    sample: Sample,

    // Depth & Stencil
    depthBoundsTest: DepthBoundsTest,
    depthBias: DepthBias,
    depthClamp: DepthClamp,
    depthTest: DepthTest,
    depthWrite: DepthWrite,
    depthCompare: DepthCompare,
    depthValues: DepthValues,

    stencilTest: StencilTest,
    stencilOp: StencilOp,
    stencilCompare: StencilCompare,
    stencilWrite: StencilWrite,
    stencilReference: StencilReference,

    // Color & Blending
    colorBlend: ColorBlend,

    colorBlendEquation: ColorBlendEquation,

    blendConstants: BlendConstants,
    colorWriteMask: ColorWriteMask,

    alphaToOne: AlphaToOne,
    alphaToCoverage: AlphaToCoverage,

    logicOp: LogicOp,
    logicOpType: LogicOpType,

    // Advanced / Debug
    lineWidth: f32,
    conservativeRasterMode: ConservativeRasterMode,

    fragShadingRate: FragShadingRate,
};
