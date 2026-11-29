const BufferStringLink = @import("../../../renderGraph/components.zig").BufferStringLink;
const BufferLink = @import("../../../renderGraph/components.zig").BufferLink;
const BufId = @import("../../../.configs/idConfig.zig").BufId;
const vk = @import("../../../.modules/vk.zig").c;
const vhE = @import("../../help/Enums.zig");

pub fn IndexBuffer(comptime BufType: type) type {
    return struct {
        buf: BufType,
        access: vhE.PipeAccess = .IndexRead,
        stage: vhE.PipeStage = .VertexInput,
        indexType: vk.VkIndexType = vk.VK_INDEX_TYPE_UINT32,

        pub fn swapBuf(self: @This(), newBuf: anytype) IndexBuffer(@TypeOf(newBuf)) {
            return .{ .buf = newBuf, .access = self.access, .stage = self.stage, .indexType = self.indexType };
        }
    };
}

pub const IndexBufSlot = IndexBuffer(BufferStringLink);
pub const IndexBufFill = IndexBuffer(BufferLink);
pub const IndexBufUse = IndexBuffer(BufId);
