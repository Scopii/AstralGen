pub const ReadbackData = packed struct {
    runtime: f32,
    deltaTime: f32,
    width: u32,
    height: u32,
};

pub const IndirectData = packed struct {
    x: u32,
    y: u32,
    z: u32,
};

pub const SpecData = packed struct {
    threadX: u32,
    threadY: u32,
    threadZ: u32,
};

pub const GpuObjectData = extern struct {
    posAndSize: [4]f32, // x, y, z, size
    colorAndSdf: [4]f32, // r, g, b, sdfId
};

pub const ImGuiPushConstants = extern struct {
    scale: [2]f32,
    translate: [2]f32,
    texDesc: u32,
};

pub const CompositePushData = extern struct {
    SRC_DESC: u32,
    samplerIndex: u32,
    stretch: u32,
    opacity: f32,
    dstWidth: u32,
    dstHeight: u32,
};

// pub const GpuFrameData = extern struct {
//     runtime: f32,
//     deltaTime: f32,
// };

// pub const RootPushData = extern struct {
//     frameDesc: u32,
//     viewBufDesc: u32,
//     viewIndex: u32,
//     passBufDesc: u32,
//     outputWidth: u32,
//     outputHeight: u32,
//     stageWordOffsets: [3]u32,
// };
