const BufferStringLink = @import("../../../renderGraph/components.zig").BufferStringLink;
const BufferLink = @import("../../../renderGraph/components.zig").BufferLink;
const BufId = @import("../../../.configs/idConfig.zig").BufId;
const vk = @import("../../../.modules/vk.zig").c;
const vhE = @import("../../help/Enums.zig");

pub fn VertexBuffer(comptime BufType: type) type {
    return struct {
        buf: BufType,
        binding: u32,
        stride: u32,
        access: vhE.PipeAccess = .VertexAttributeRead,
        stage: vhE.PipeStage = .VertexAttributeInput,
        inputRate: vk.VkVertexInputRate = vk.VK_VERTEX_INPUT_RATE_VERTEX,

        pub fn swapBuf(self: @This(), newBuf: anytype) VertexBuffer(@TypeOf(newBuf)) {
            return .{ .buf = newBuf, .binding = self.binding, .stride = self.stride, .access = self.access, .stage = self.stage, .inputRate = self.inputRate };
        }
    };
}

pub const VertexBufSlot = VertexBuffer(BufferStringLink);
pub const VertexBufFill = VertexBuffer(BufferLink);
pub const VertexBufUse = VertexBuffer(BufId);
