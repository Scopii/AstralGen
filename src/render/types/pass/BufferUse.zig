const BufferStringLink = @import("../../../renderGraph/components.zig").BufferStringLink;
const BufferLink = @import("../../../renderGraph/components.zig").BufferLink;
const BufId = @import("../../../.configs/idConfig.zig").BufId;
const vhE = @import("../../help/Enums.zig");

pub fn BufferRaw(comptime BufType: type) type {
    return struct {
        buf: BufType,
        stage: vhE.PipeStage,
        access: vhE.PipeAccess,
        shaderSlot: ?u32,

        pub fn swapBuf(self: @This(), newBuf: anytype) BufferRaw(@TypeOf(newBuf)) {
            return .{ .buf = newBuf, .stage = self.stage, .access = self.access, .shaderSlot = self.shaderSlot };
        }
    };
}

pub const BufferSlot = BufferRaw(BufferStringLink);
pub const BufferFill = BufferRaw(BufferLink);
