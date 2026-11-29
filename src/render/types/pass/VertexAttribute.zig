const vk = @import("../../../.modules/vk.zig").c;

pub const VertexAttribute = struct {
    location: u32,
    binding: u32, // which VertexBufferUse this reads from
    format: vk.VkFormat,
    offset: u32,
};
