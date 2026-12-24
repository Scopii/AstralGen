const RendererOutQueue = @import("../RendererOutQueue.zig").RendererOutQueue;
const WindowExtent = @import("../../window/Window.zig").Window.WindowExtent;
const LinkedMap = @import("../../.structures/LinkedMap.zig").LinkedMap;
const SimpleMap = @import("../../.structures/SimpleMap.zig").SimpleMap;
const Swapchain = @import("../types/base/Swapchain.zig").Swapchain;
const TexPassId = @import("../../.configs/idConfig.zig").TexPassId;
const WindowId = @import("../../.configs/idConfig.zig").WindowId;
const Window = @import("../../window/Window.zig").Window;
const rc = @import("../../.configs/renderConfig.zig");
const sdl = @import("../../.modules/sdl.zig").c;
const Context = @import("Context.zig").Context;
const vk = @import("../../.modules/vk.zig").c;
const vhF = @import("../help/Functions.zig");
const Allocator = std.mem.Allocator;
const std = @import("std");

pub const SwapchainMan = struct {
    alloc: Allocator,
    gpi: vk.VkDevice,
    gpu: vk.VkPhysicalDevice,
    queueHandle: vk.VkQueue,
    instance: vk.VkInstance,
    swapchains: LinkedMap(Swapchain, rc.MAX_WINDOWS, WindowId, rc.MAX_WINDOW_KEYSPACE) = .{},
    targetIndices: SimpleMap(u32, rc.MAX_WINDOWS, WindowId, rc.MAX_WINDOW_KEYSPACE) = .{},
    hiddenSwapchains: LinkedMap(u8, rc.MAX_WINDOWS, WindowId, rc.MAX_WINDOW_KEYSPACE) = .{},

    pub fn init(alloc: Allocator, context: *const Context) !SwapchainMan {
        return .{
            .alloc = alloc,
            .gpi = context.gpi,
            .gpu = context.gpu,
            .queueHandle = context.graphicsQ.handle,
            .instance = context.instance,
        };
    }

    pub fn deinit(self: *SwapchainMan) void {
        for (self.swapchains.getItems()) |*swapchain| {
            swapchain.deinit(self.alloc, self.gpi, self.instance, .withSurface);
        }
    }

    pub fn updateTargets(self: *SwapchainMan, flightId: u8, activeWindows: []const WindowId, io: std.Io) !bool {
        self.targetIndices.clear();

        var needsWaitDeviceIdle = false;

        for (activeWindows) |windowId| {
            const start = if (rc.SWAPCHAIN_PROFILING == true) std.Io.Timestamp.now(io, .awake).nanoseconds else 0;

            const swapchain = self.swapchains.getPtrByKey(windowId);

            if (swapchain.needsRecreation == true) {
                needsWaitDeviceIdle = true;
            } else {
                const result1 = swapchain.acquireNextImage(self.gpi, flightId);

                switch (result1) {
                    vk.VK_SUCCESS, vk.VK_SUBOPTIMAL_KHR => {
                        const mapIndex = self.swapchains.getIndexByKey(windowId);
                        self.targetIndices.upsert(windowId, mapIndex);

                        if (result1 == vk.VK_SUBOPTIMAL_KHR) swapchain.needsRecreation = true;
                    },
                    vk.VK_TIMEOUT, vk.VK_NOT_READY => {
                        std.debug.print("ERROR: OS could not provide Swapchain Image in Time \n", .{});
                    },
                    vk.VK_ERROR_OUT_OF_DATE_KHR => {
                        std.debug.print("ERROR: Swapchain Out of Date \n", .{});

                        swapchain.needsRecreation = true;
                        needsWaitDeviceIdle = true;
                    },
                    else => try vhF.check(result1, "ERROR: Could not acquire swapchain image with unknown error"),
                }
            }

            if (rc.SWAPCHAIN_PROFILING == true) {
                const end = std.Io.Timestamp.now(io, .awake).nanoseconds;
                std.debug.print("Swapchain (ID {}) Acquire {d:.3} ms\n", .{ windowId.val(), @as(f64, @floatFromInt(end - start)) / 1_000_000.0 });
            }
        }

        return needsWaitDeviceIdle;
    }

    pub fn updateMissingTargets(self: *SwapchainMan, flightId: u8, activeWindows: []const WindowId) !void {
        for (activeWindows) |windowId| {
            const swapchain = self.swapchains.getPtrByKey(windowId);

            if (self.targetIndices.isKeyUsed(windowId) == false and swapchain.needsRecreation == true) {
                try swapchain.recreate(self.alloc, self.gpi, self.gpu, self.instance, swapchain.extent);
                const result2 = swapchain.acquireNextImage(self.gpi, flightId);

                switch (result2) {
                    vk.VK_TIMEOUT, vk.VK_NOT_READY, vk.VK_ERROR_OUT_OF_DATE_KHR => {
                        std.debug.print("ERROR: Swapchain Second Try: OS could not provide Swapchain Image in Time (Err {})\n", .{result2});
                        continue;
                    },
                    vk.VK_SUCCESS => {
                        std.debug.print("Resolved Error for Swapchain Error {} (ID {}) {}", .{ result2, windowId.val(), swapchain.* });
                    },
                    vk.VK_SUBOPTIMAL_KHR => {
                        swapchain.needsRecreation = true;
                        std.debug.print("ERROR: Swapchain Second Try: Using Suboptimal Swapchain regardless!\n", .{});
                    },
                    else => try vhF.check(result2, "ERROR: Swapchain Second Try: Could not acquire swapchain image with unknown error"),
                }

                const mapIndex = self.swapchains.getIndexByKey(windowId);
                self.targetIndices.upsert(windowId, mapIndex);
            }
        }
    }

    pub fn getTargetsIndices(self: *SwapchainMan) []const u32 {
        return self.targetIndices.getConstItems();
    }

    pub fn getTargetByIndex(self: *SwapchainMan, swapchainIndex: u32) *Swapchain {
        return self.swapchains.getPtrByIndex(swapchainIndex);
    }

    pub fn getTargetIndex(self: *SwapchainMan, windowId: WindowId) ?u32 {
        if (self.targetIndices.isKeyUsed(windowId) == true) return self.targetIndices.getByKey(windowId) else return null;
    }

    pub fn changeState(self: *SwapchainMan, windowId: WindowId, inUse: bool) void {
        self.swapchains.getPtrByKey(windowId).inUse = inUse;
    }

    pub fn createSwapchain(self: *SwapchainMan, window: Window) !void {
        const surface = try createSurface(window.handle, self.instance);
        const swapchain = try Swapchain.init(self.alloc, self.gpi, surface, .{ .width = @intCast(window.extent.width), .height = @intCast(window.extent.height) }, self.gpu, null, window.id);
        self.hiddenSwapchains.upsert(window.id, rc.MAX_IN_FLIGHT);
        self.swapchains.upsert(window.id, swapchain);
        std.debug.print("Swapchain added to Window {}\n", .{window.id.val()});
    }

    pub fn recreateSwapchain(self: *SwapchainMan, windowId: WindowId, newExtent: WindowExtent) !void {
        const swapchainPtr = self.swapchains.getPtrByKey(windowId);
        try swapchainPtr.recreate(self.alloc, self.gpi, self.gpu, self.instance, .{ .height = @intCast(newExtent.height), .width = @intCast(newExtent.width) });
        self.hiddenSwapchains.upsert(windowId, rc.MAX_IN_FLIGHT);
        std.debug.print("Swapchain recreated\n", .{});
    }

    pub fn incrementHiddenSwapchains(self: *SwapchainMan, rendererOutQueue: *RendererOutQueue) void {
        const len = self.hiddenSwapchains.getLen(); // capture before
        var i: u32 = len;

        while (i > 0) {
            i -= 1;
            const framesLeft = self.hiddenSwapchains.getPtrByIndex(i);
            if (framesLeft.* == 0) {
                const windowId = self.hiddenSwapchains.getKeyByIndex(i);
                rendererOutQueue.append(.{ .framePresentedForWindow = windowId });
                self.hiddenSwapchains.removeIndex(i);
            } else {
                framesLeft.* -= 1;
            }
        }
    }

    pub fn removeSwapchains(self: *SwapchainMan, windowId: WindowId) void {
        if (self.swapchains.isKeyUsed(windowId) == true) {
            const swapchain = self.swapchains.getPtrByKey(windowId);
            swapchain.deinit(self.alloc, self.gpi, self.instance, .withSurface);
            self.swapchains.remove(windowId);

            std.debug.print("Swapchain Key {} destroyed\n", .{windowId.val()});
        } else std.debug.print("Swapchain to destroy missing.\n", .{});
    }
};

fn createSurface(window: *sdl.SDL_Window, instance: vk.VkInstance) !vk.VkSurfaceKHR {
    var surface: vk.VkSurfaceKHR = undefined;
    if (sdl.SDL_Vulkan_CreateSurface(window, @ptrCast(instance), null, @ptrCast(&surface)) == false) {
        std.log.err("Unable to create Vulkan surface: {s}\n", .{sdl.SDL_GetError()});
        return error.VkSurface;
    }
    return surface;
}
