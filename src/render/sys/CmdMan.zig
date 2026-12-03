const Cmd = @import("../types/base/Cmd.zig").Cmd;
const Context = @import("Context.zig").Context;
const vk = @import("../../.modules/vk.zig").c;
const vhF = @import("../help/Functions.zig");
const Allocator = std.mem.Allocator;
const std = @import("std");

pub const CmdMan = struct {
    alloc: Allocator,
    gpi: vk.VkDevice,
    cmdPools: []vk.VkCommandPool,
    cmds: []Cmd,

    timestampPeriod: f32,

    pub fn init(alloc: Allocator, context: *const Context, maxInFlight: u8) !CmdMan {
        const gpi = context.gpi;

        const cmdPools = try alloc.alloc(vk.VkCommandPool, maxInFlight);
        const cmds = try alloc.alloc(Cmd, maxInFlight);
        for (0..maxInFlight) |i| {
            cmdPools[i] = try createCmdPool(gpi, context.graphicsQ.family);
            cmds[i] = try Cmd.init(cmdPools[i], vk.VK_COMMAND_BUFFER_LEVEL_PRIMARY, gpi);
        }

        var props: vk.VkPhysicalDeviceProperties = undefined;
        vk.vkGetPhysicalDeviceProperties(context.gpu, &props);

        return .{
            .alloc = alloc,
            .gpi = gpi,
            .cmdPools = cmdPools,
            .cmds = cmds,
            .timestampPeriod = props.limits.timestampPeriod,
        };
    }

    pub fn deinit(self: *CmdMan) void {
        for (self.cmds) |*cmd| cmd.deinit(self.gpi);
        self.alloc.free(self.cmds);
        for (self.cmdPools) |pool| vk.vkDestroyCommandPool(self.gpi, pool, null);
        self.alloc.free(self.cmdPools);
    }

    pub fn getCmd(self: *CmdMan, flightId: u8) !*Cmd {
        const cmd = &self.cmds[flightId];
        try cmd.printTimeResults(self.gpi, self.timestampPeriod);
        try cmd.printStatsResults(self.gpi);
        try vhF.check(vk.vkResetCommandPool(self.gpi, self.cmdPools[flightId], 0), "Could not reset Cmd Pool");
        return cmd;
    }
};

fn createCmdPool(gpi: vk.VkDevice, familyIndex: u32) !vk.VkCommandPool {
    const poolInf = vk.VkCommandPoolCreateInfo{
        .sType = vk.VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO,
        .flags = vk.VK_COMMAND_POOL_CREATE_TRANSIENT_BIT, // Removed RESET_COMMAND_BUFFER_BIT
        .queueFamilyIndex = familyIndex,
    };
    var pool: vk.VkCommandPool = undefined;
    try vhF.check(vk.vkCreateCommandPool(gpi, &poolInf, null, &pool), "Could not create Cmd Pool");
    return pool;
}