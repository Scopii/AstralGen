const ClearColor = @import("../render/types/pass/AttachmentUse.zig").ClearColor;
const EntityGpuData = @import("../entity/Entity.zig").EntityGpuData;
const ViewportGpuData = @import("../viewport/ViewportTypes.zig").ViewportGpuData;
const TexDesc = @import("../render/types/res/Texture.zig").TexDesc;
const BufDesc = @import("../render/types/res/Buffer.zig").BufDesc;
const CamGpuData = @import("../camera/CameraSys.zig").CamGpuData;
const vhT = @import("../render/help/Types.zig");
const vk = @import("../.modules/vk.zig").c;

pub const ENTITY_COUNT = 30;
pub const ENTITY_MAX = 512;

pub const CAMERA_MAX = 4;

// Vulkan Validation Layers
pub const VALIDATION = true;
pub const GPU_VALIDATION = true;
pub const BEST_PRACTICES = false;
pub const ROBUST_VALIDATION = false;

// Normal Profiling
pub const GPU_TIMERS = true;
pub const GPU_STATS = false;

pub const GPU_QUERY_INTERVAL = 1;
pub const GPU_TIME_QUERYS = 63;
pub const GPU_STATS_QUERYS: u8 = 32;
pub const STATS_MASK: vk.VkQueryPipelineStatisticFlagBits =
    // vk.VK_QUERY_PIPELINE_STATISTIC_CLIPPING_INVOCATIONS_BIT |
    // vk.VK_QUERY_PIPELINE_STATISTIC_CLIPPING_PRIMITIVES_BIT |
    vk.VK_QUERY_PIPELINE_STATISTIC_COMPUTE_SHADER_INVOCATIONS_BIT |
    vk.VK_QUERY_PIPELINE_STATISTIC_FRAGMENT_SHADER_INVOCATIONS_BIT;
// vk.VK_QUERY_PIPELINE_STATISTIC_TASK_SHADER_INVOCATIONS_BIT_EXT |
// vk.VK_QUERY_PIPELINE_STATISTIC_MESH_SHADER_INVOCATIONS_BIT_EXT;

pub const GPU_READBACK = false;
pub const CPU_PROFILING = false;
pub const SWAPCHAIN_PROFILING = false;

pub const FRAME_LIMIT = 15000;

// Additional Debug Prints
pub const BARRIER_DEBUG = false;
pub const RESOURCE_DEBUG = true;
pub const DESCRIPTOR_DEBUG = true;
pub const COMPOSITE_DEBUG = false;

// NEW RENDER GRAPH EDITOR SIZES!
pub const PASS_LINK_MAX = 32;
pub const VIEWPORT_LINK_MAX = 32;
pub const WINDOW_LINK_MAX = 32;
pub const MAX_COMPOSITE_LAYERS = 8;
pub const MAX_CAMERA_AREAS = 4;
pub const RENDER_GRAPH_QUEUE_MAX = 128;

// FINAL

pub const MAX_INPUTS_PER_SHADER_LAYOUT = 16;
pub const MAX_INPUTS_PER_PASS = 16;
pub const MAX_SHADER_LAYOUT_PER_SHADER = 4;
pub const SHADER_LAYOUT_MAX = 100;
pub const SHADER_MAX = 100;
pub const MAX_PASSES = 64;
pub const MAX_COLOR_ATTS = 12;
pub const MAX_VERTEX_BUFS = 4;
pub const MAX_VERTEX_ATTRIBS = 12;

// FINAL

// Frame Graph and Pass System
pub const PASS_MAX = 32;
pub const MAX_SHADER_SLOTS = 16;
pub const MAX_PASS_ATTRIBUTES = 40;
pub const PASS_EXTRACTION_DEBUG = false;

pub const FRAME_GRAPH_PASS_DEPENDENCY_MAX = 10; // 10 is a reasonable guess!
pub const FRAME_GRAPH_DEBUG = false;
pub const FRAME_GRAPH_TIMERS = false;
pub const FRAME_GRAPH_SORT_DEBUG = false;

pub const FRAME_GRAPH_SKIP_OPTIMIZE = false;
pub const FRAME_GRAPH_SKIP_SHARING = false;
pub const FRAME_GRAPH_AGGRESSIVE_TEXTURE_SHARE = true;
pub const FRAME_GRAPH_PREFER_EXACT_TEXTURE_SHARE = true;
pub const FRAME_GRAPH_INSERT_MANUAL_DEPENDENCY_PASSES = false;
pub const FRAME_GRAPH_TRANSIENTS_PER_FRAME_IN_FLIGHT = false;
pub const FRAME_GRAPH_USE_GRAPH_LEVEL_LIFETIMES = true;

pub const FRAME_GRAPH_ALLOW_LOAD_OP_CLEAR = true;

// pub const FRAME_GRAPH_OPTIMIZE_CLEARS = false;
// pub const FRAME_GRAPH_OPTIMIZE_COMPOSITES = false;

pub const USE_MEM_BARRIERS_ON_BUFFERS = true;
pub const USE_MEM_BARRIER_ON_IMAGES = true;
pub const USE_RESOURCE_BARRIER_READ_TRACK = true;

pub const FRAME_GRAPH_TEXTURE_READS_RESIZE_PRODUCERS = true;
pub const FRAME_BUILDS_TILL_TRANSIENT_DELETION = 0;

pub const RENDER_ASSIGNER_DEBUG = false;
pub const RENDER_COMPILER_DEBUG = false;

// Rendering, Swapchains and Windows
pub const EARLY_GPU_WAIT = true; // (Reflex Mode)
pub const MAX_IN_FLIGHT: u16 = 2; // (Frames)
pub const DESIRED_SWAPCHAIN_IMAGES: u8 = MAX_IN_FLIGHT + 1;
pub const DISPLAY_MODE = vk.VK_PRESENT_MODE_IMMEDIATE_KHR; //vk.VK_PRESENT_MODE_IMMEDIATE_KHR
pub const INITIAL_SWAPCHAIN_COLOR: ClearColor = .{ .R = 0.0, .G = 0.0, .B = 0.1, .A = 1.0 };
pub const COMPOSITE_TEX_STRETCH = false;

pub const MAX_WINDOWS = 8; // Shouldnt be too large!
pub const MAX_WINDOW_KEYSPACE = MAX_WINDOWS + 32; // Leniency for higher SDL Keys

pub const MAX_COMPOSITES_PER_VIEWPORT = 4;
pub const MAX_COMPOSITES = MAX_WINDOWS * MAX_COMPOSITES_PER_VIEWPORT * MAX_VIEWPORTS_PER_WINDOW;
pub const MAX_VIEWPORTS_PER_WINDOW = 4;
pub const MAX_VIEWPORTS = MAX_WINDOWS * MAX_VIEWPORTS_PER_WINDOW;

pub const MAX_RENDER_GRAPH_NODES = PASS_MAX + MAX_COMPOSITES;

// Resource Information
pub const BUF_MAX = 63;
pub const STORAGE_TEX_MAX = 31;
pub const SAMPLED_TEX_MAX = 31;
pub const TEX_MAX = STORAGE_TEX_MAX + SAMPLED_TEX_MAX;
pub const RESOURCE_MAX = TEX_MAX + BUF_MAX;
pub const STAGING_BUF_SIZE = 32 * 1024 * 1024; // Bytes
pub const SAMPLER_LINEAR_CLAMP_INDEX: u31 = 0;
pub const SAMPLER_NEAREST_CLAMP_INDEX: u31 = 1;
pub const SAMPLER_MAX: u32 = 2;

pub const RENDERER_CONFIG = struct {};

//////////////// RESOURCE DESCRIPTIONS ///////////////

// Buffers
pub const INDIRECT_SB = BufDesc{ .share = .transient, .mem = .Gpu, .typ = .Indirect, .len = 1, .elementSize = @sizeOf(vhT.IndirectData), .update = .PerFrame };
pub const READBACK_SB = BufDesc{ .share = .persistent, .mem = .CpuRead, .typ = .Storage, .len = 1, .elementSize = @sizeOf(vhT.ReadbackData), .update = .PerFrame };

pub const ENTITY_SB = BufDesc{ .share = .persistent, .mem = .Gpu, .typ = .Storage, .len = ENTITY_COUNT, .elementSize = @sizeOf(EntityGpuData), .update = .Rarely, .resize = .Fit };
pub const CAMERA_UB = BufDesc{ .share = .persistent, .mem = .Gpu, .typ = .Uniform, .len = 1, .elementSize = @sizeOf(CamGpuData), .update = .Often, .resize = .Fit };

pub const IMGUI_VB = BufDesc{ .share = .persistent, .mem = .Gpu, .typ = .Vertex, .len = 1024 * 1024, .elementSize = 1, .update = .Often, .resize = .Grow };
pub const IMGUI_IB = BufDesc{ .share = .persistent, .mem = .Gpu, .typ = .Index, .len = 1024 * 1024, .elementSize = 1, .update = .Often, .resize = .Grow };

pub const VIEWPORT_SB = BufDesc{ .share = .persistent, .mem = .Gpu, .typ = .Storage, .len = MAX_VIEWPORTS, .elementSize = @sizeOf(ViewportGpuData), .update = .Rarely, .resize = .Fit };
pub const FRAME_SB = BufDesc{ .share = .persistent, .mem = .Gpu, .typ = .Storage, .len = 1, .elementSize = @sizeOf(vhT.GpuFrameData), .update = .PerFrame, .resize = .Fit };

// Textures Presets
pub const TRANSIENT_COLOR_TEX = TexDesc.makeTransient(.Gpu, .Color16, 16, 9, 1);
pub const TRANSIENT_ATT_TEX = TexDesc.makeTransient(.Gpu, .Color16, 16, 9, 1);
pub const TRANSIENT_DEPTH_TEX = TexDesc.makeTransient(.Gpu, .Depth32, 16, 9, 1);

pub const PERSISTENT_COLOR_TEX = TexDesc.makePersistent(.Gpu, .Color16, 1, 1, 1, .{ .storage = true, .sampled = true });
pub const IMGUI_FONT_TEX = TexDesc.makePersistent(.Gpu, .Color8, 1, 1, 1, .{ .colorAtt = true, .sampled = true });
