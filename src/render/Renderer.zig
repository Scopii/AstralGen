const RenderNodeRing = @import("../renderCompiler/RenderCompilerData.zig").RenderCompilerData.RenderNodeRing;
const AlignedShaderData = @import("../shader/ShaderData.zig").AlignedShaderData;
const RendererOutQueue = @import("RendererOutQueue.zig").RendererOutQueue;
const MemoryManager = @import("../core/MemoryManager.zig").MemoryManager;
const RenderNode = @import("types/pass/RenderNode.zig").RenderNode;
const SwapchainMan = @import("sys/SwapchainMan.zig").SwapchainMan;
const RendererQueue = @import("RendererQueue.zig").RendererQueue;
const ShaderDef = @import("../shader/ShaderDef.zig").ShaderDef;
const ResourceMan = @import("sys/ResourceMan.zig").ResourceMan;
const CmdRecorder = @import("sys/CmdRecorder.zig").CmdRecorder;
const WindowId = @import("../.configs/idConfig.zig").WindowId;
const ShaderId = @import("../.configs/idConfig.zig").ShaderId;
const UiNode = @import("types/pass/RenderNode.zig").UiNode;
const ShaderMan = @import("sys/ShaderMan.zig").ShaderMan;
const Scheduler = @import("sys/Scheduler.zig").Scheduler;
const TexId = @import("../.configs/idConfig.zig").TexId;
const BufId = @import("../.configs/idConfig.zig").BufId;
const Window = @import("../window/Window.zig").Window;
const Context = @import("sys/Context.zig").Context;
const rc = @import("../.configs/renderConfig.zig");
const FrameData = @import("../App.zig").FrameData;
const vk = @import("../.modules/vk.zig").c;
const std = @import("std");
const Allocator = std.mem.Allocator;

pub const Renderer = struct {
    alloc: Allocator,
    arenaAlloc: Allocator,
    io: std.Io,
    context: Context,
    resMan: ResourceMan,
    cmdRecorder: CmdRecorder,
    shaderMan: ShaderMan,
    swapMan: SwapchainMan,
    scheduler: Scheduler,

    pub fn init(memoryMan: *MemoryManager, io: std.Io) !Renderer {
        const alloc = memoryMan.getAllocator();
        const context = try Context.init(alloc);
        const resMan = try ResourceMan.init(alloc, &context);

        return .{
            .alloc = alloc,
            .arenaAlloc = memoryMan.getGlobalArena(),
            .io = io,
            .context = context,
            .resMan = resMan,
            .cmdRecorder = try CmdRecorder.init(alloc, &context),
            .shaderMan = try ShaderMan.init(&context),
            .scheduler = try Scheduler.init(&context, rc.MAX_IN_FLIGHT),
            .swapMan = try SwapchainMan.init(alloc, &context),
        };
    }

    pub fn deinit(self: *Renderer) void {
        _ = vk.vkDeviceWaitIdle(self.context.gpi);
        self.scheduler.deinit();
        self.swapMan.deinit();
        self.shaderMan.deinit();
        self.resMan.deinit();
        self.cmdRecorder.deinit();
        self.context.deinit();
    }

    pub fn update(self: *Renderer, rendererQueue: *RendererQueue) !void {
        for (0..rendererQueue.length()) |i| {
            const rendererEvent = rendererQueue.get(@intCast(i));
            // std.debug.print("Renderer Queue Event: {s}\n", .{@tagName(rendererEvent)});
            switch (rendererEvent) {
                .toggleGpuProfiling => self.cmdRecorder.toggleGpuProfiling(),
                .addTexture => |inf| try self.resMan.addTex(inf.texId, inf.texDesc, self.scheduler.totalFrames, self.scheduler.flightId, inf.data),
                .addBuffer => |inf| try self.resMan.addBuf(inf.bufId, inf.bufDesc, self.scheduler.totalFrames, self.scheduler.flightId, inf.data),
                .updateBuffer => |inf| try self.resMan.updateBuf(inf.bufId, self.scheduler.totalFrames, self.scheduler.flightId, inf.data),
                .updateBufferSegment => |inf| try self.resMan.updateBufSegment(inf.bufId, self.scheduler.flightId, inf.data, inf.elementOffset),
                .updateTexture => |inf| try self.resMan.updateTex(inf.texId, self.scheduler.totalFrames, self.scheduler.flightId, inf.data),
                .addShader => |inf| try self.addShaders(inf.shaderId, inf.shaderDef, inf.data),
                .removeTexture => |texId| try self.resMan.removeTex(texId, self.scheduler.totalFrames),
                .removeBuffer => |bufId| try self.resMan.removeBuf(bufId, self.scheduler.totalFrames),
                .updateWindowState => |window| try self.updateWindowStates(&[_]Window{window}),
            }
        }
        rendererQueue.clear();
    }

    fn updateWindowStates(self: *Renderer, tempWindows: []const Window) !void {
        for (tempWindows) |tempWindow| {
            if (tempWindow.state == .needDelete or tempWindow.state == .needUpdate) {
                _ = vk.vkDeviceWaitIdle(self.context.gpi);
                break;
            }
        }

        for (tempWindows) |window| {
            switch (window.state) {
                .needCreation => try self.swapMan.createSwapchain(window),
                .needUpdate => try self.swapMan.recreateSwapchain(window.id, window.extent),
                .needDelete => self.swapMan.removeSwapchains(window.id),
                .needActive, .needInactive => self.swapMan.changeState(window.id, if (window.state == .needActive) true else false),
                else => std.debug.print("Warning: Window State {s} cant be handled in Renderer\n", .{@tagName(window.state)}),
            }
        }
    }

    pub fn waitForGpu(self: *Renderer) !void {
        try self.scheduler.waitForGPU(self.io);
    }

    pub fn draw(self: *Renderer, renderNodes: RenderNodeRing, pushData: []const u8, activeWindows: []const WindowId, rendererOutQueue: *RendererOutQueue) !void {
        const flightId = try self.scheduler.beginFrame();
        try self.resMan.update(flightId, self.scheduler.totalFrames, self.io);

        const needsGpuIdle = try self.swapMan.updateTargets(flightId, activeWindows, self.io);
        if (needsGpuIdle) {
            _ = vk.vkDeviceWaitIdle(self.context.gpi);
            try self.swapMan.updateMissingTargets(flightId, activeWindows);
        }

        const cmd = try self.cmdRecorder.recordFrame(&renderNodes, flightId, self.scheduler.totalFrames, &self.swapMan, &self.resMan, &self.shaderMan, self.context.meshTaskSupp, pushData);

        try self.scheduler.queueSubmit(cmd, &self.swapMan, self.context.graphicsQ);
        try self.scheduler.queuePresent(&self.swapMan, self.context.graphicsQ);

        self.swapMan.incrementHiddenSwapchains(rendererOutQueue);

        self.scheduler.endFrame();
    }

    fn addShaders(self: *Renderer, shaderId: ShaderId, shaderDef: ShaderDef, data: AlignedShaderData) !void {
        const shaderTyp = shaderDef.typ;
        const isSpecial = if (shaderTyp == .meshNoTask or shaderTyp == .meshWithTask or shaderTyp == .task) true else false;

        if (self.context.meshTaskSupp == false and isSpecial == true) {
            std.debug.print("Mesh/Task Shaders not Supported by Device! Shaders ignored!\n", .{});
            return;
        }

        if (self.shaderMan.isShaderIdUsed(shaderId) == true) {
            _ = vk.vkDeviceWaitIdle(self.context.gpi);
        }
        try self.shaderMan.createShaders(shaderId, shaderDef, data, &self.resMan);
    }
};
