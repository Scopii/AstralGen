const MemoryManager = @import("core/MemoryManager.zig").MemoryManager;
const RNGenerator = @import("core/RNGenerator.zig").RNGenerator;
const EngineData = @import("EngineData.zig").EngineData;
const sc = @import(".configs/shaderConfig.zig");
const rc = @import(".configs/renderConfig.zig");
const ic = @import(".configs/idConfig.zig");
const zm = @import("zmath");
const std = @import("std");

const TimeSys = @import("time/TimeSys.zig").TimeSys;

const ShaderQueue = @import("shader/ShaderQueue.zig").ShaderQueue;
const ShaderSys = @import("shader/ShaderSys.zig").ShaderSys;

const WindowQueue = @import("window/WindowQueue.zig").WindowQueue;
const WindowSys = @import("window/WindowSys.zig").WindowSys;

const InputQueue = @import("input/InputQueue.zig").InputQueue;
const InputSys = @import("input/InputSys.zig").InputSys;

const CameraSys = @import("camera/CameraSys.zig").CameraSys;

const EntitySys = @import("entity/Entity.zig").EntitySys;

const ViewportSys = @import("viewport/Viewport.zig").ViewportSys;
const Viewport = @import("viewport/ViewportTypes.zig").Viewport;
const ViewportQueue = @import("viewport/ViewportQueue.zig").ViewportQueue;

const CameraQueue = @import("camera/CameraQueue.zig").CameraQueue;

const RenderRegistrySys = @import("renderRegistry/RenderRegistrySys.zig").RenderRegistrySys;

const RenderAssignerSys = @import("renderAssigner/RenderAssignerSys.zig").RenderAssignerSys;
const RenderAssignerQueue = @import("renderAssigner/RenderAssignerQueue.zig").RenderAssignerQueue;

const RenderGraphSys = @import("renderGraph/RenderGraphSys.zig").RenderGraphSys;

const RenderCompilerSys = @import("renderCompiler/RenderCompilerSys.zig").RenderCompilerSys;

const RendererOutQueue = @import("render/RendererOutQueue.zig").RendererOutQueue;
const RendererQueue = @import("render/RendererQueue.zig").RendererQueue;
const Renderer = @import("render/Renderer.zig").Renderer;

const GpuFrameData = @import("render/help/Types.zig").GpuFrameData;

const UiSys = @import("ui/Ui.zig").UiSys;

const ProfilerUi = @import("profiler/ProfilerUi.zig").ProfilerUi;

const ViewportUi = @import("viewport/ViewportUi.zig").ViewportUi;

const ShaderPassEditorUi = @import("shaderPassEditor/ShaderPassEditorUi.zig").ShaderPassEditorUi;
const ShaderPassEditorSys = @import("shaderPassEditor/ShaderPassEditor.zig").ShaderPassEditorSys;
const ShaderPassQueue = @import("shaderPassEditor/ShaderPassQueue.zig").ShaderPassQueue;

const RenderGraphEditorUi = @import("renderGraphEditor/RenderGraphEditorUi.zig").RenderGraphEditorUi;
const RenderGraphEditorSys = @import("renderGraphEditor/RenderGraphEditor.zig").RenderGraphEditorSys;
const RenderGraphQueue = @import("renderGraphEditor/RenderGraphQueue.zig").RenderGraphQueue;

const DemoUi = @import("demoUi/DemoUi.zig").DemoUi;

const IdAllocator = @import("core/IdAllocator.zig").IdAllocator;

pub const App = struct {
    idAllocator: IdAllocator = .{},
    memoryMan: *MemoryManager,
    io: std.Io,
    rng: RNGenerator,

    data: EngineData,

    inputQueue: InputQueue = .{},
    shaderQueue: ShaderQueue = .{},
    shaderPassQueue: ShaderPassQueue = .{},
    renderGraphQueue: RenderGraphQueue = .{},
    windowQueue: WindowQueue = .{},
    assignerQueue: RenderAssignerQueue = .{},
    rendererQueue: RendererQueue = .{},
    rendererOutQueue: RendererOutQueue = .{},
    viewportQueue: ViewportQueue = .{},
    cameraQueue: CameraQueue = .{},

    renderer: Renderer,

    pub fn init(memoryMan: *MemoryManager, io: std.Io) !App {
        var data: EngineData = .{};

        try RenderRegistrySys.init(&data.renderRegistry, memoryMan.getAllocator());

        WindowSys.init(&data.window) catch |err| {
            std.debug.print("Astral App Error WindowManager could not launch, Err {}\n", .{err});
            return error.WindowManagerFailed;
        };
        errdefer WindowSys.deinit(&data.window);

        ShaderSys.init(&data.shader, memoryMan.getAllocator(), io) catch |err| {
            WindowSys.showErrorBox("Astral App Error", "File Manager could not launch");
            std.debug.print("Err {}\n", .{err});
            return error.ShaderCompilerFailed;
        };
        errdefer ShaderSys.deinit(&data.shader, memoryMan.getAllocator(), io);

        var renderer = Renderer.init(memoryMan, io) catch |err| {
            WindowSys.showErrorBox("Astral App Error", "Renderer could not launch");
            std.debug.print("Err {}\n", .{err});
            return error.RendererManagerFailed;
        };
        errdefer renderer.deinit();

        return .{
            .data = data,
            .memoryMan = memoryMan,
            .io = io,
            .renderer = renderer,
            .rng = RNGenerator.init(std.Random.Xoshiro256, 1000),
        };
    }

    pub fn deinit(self: *App) void {
        UiSys.deinit(&self.data.ui);
        RenderRegistrySys.deinit(&self.data.renderRegistry, self.memoryMan.getAllocator());
        self.renderer.deinit();
        ShaderSys.deinit(&self.data.shader, self.memoryMan.getAllocator(), self.io);
        WindowSys.deinit(&self.data.window);
    }

    pub fn setupEntities(self: *App) !void {
        try RenderRegistrySys.setupDefinitions(&self.data.renderRegistry);

        try ShaderPassEditorSys.init(&self.data.shaderPassEditor, &self.idAllocator);
        try RenderGraphEditorSys.init(&self.data.renderGraphEditor, &self.data.shaderPassEditor, &self.idAllocator);

        if (sc.SHADER_LAUNCH_COMPILE_ALL == true) ShaderSys.compileAll(&self.data.shader, &self.data.renderRegistry);

        // try ShaderSys.compile(&self.data.shader, &self.data.renderRegistry, "imguiVertex.spv");
        // try ShaderSys.compile(&self.data.shader, &self.data.renderRegistry, "imguiFrag.spv");
        // try ShaderSys.compile(&self.data.shader, &self.data.renderRegistry, "compositeVert.spv");
        // try ShaderSys.compile(&self.data.shader, &self.data.renderRegistry, "compositeFrag.spv");

        for (0..rc.ENTITY_COUNT) |_| _ = try EntitySys.createRandomRenderEntity(&self.data.entityData, &self.rng);

        const mainCamId = try CameraSys.createCamera(&self.data.cameraData, .{ .pos = zm.f32x4(0, 5, -20, 0), .yaw = 170 }, .{ .bufName = "MainCamUB", .near = 0.1, .far = 100, .fov = 60 });
        const debugCamId = try CameraSys.createCamera(&self.data.cameraData, .{ .pos = zm.f32x4(0, 20, -45, 0), .yaw = 170 }, .{ .bufName = "DebugCamUB", .near = 0.1, .far = 300, .fov = 110 });

        var addWindow4 = WindowQueue.AddWindowEvent{ .title = try .string("Shader Pass Editor"), .kind = .tool, .w = 1150, .h = 680, .x = 80, .y = 80, .resize = true };
        addWindow4.uiTags.ShaderPassEditor = true;
        self.windowQueue.append(.{ .addWindow = addWindow4 });

        var addWindow5 = WindowQueue.AddWindowEvent{ .title = try .string("Render Graph Editor"), .kind = .tool, .w = 1280, .h = 720, .x = 140, .y = 120, .resize = true };
        addWindow5.uiTags.RenderGraphEditor = true;
        self.windowQueue.append(.{ .addWindow = addWindow5 });

        var viewport1 = Viewport{ .name = try .string("DepthView"), .renderCamId = mainCamId, .viewCamId = debugCamId, .areaX = 0, .areaY = 0, .areaWidth = 1, .areaHeight = 1 };
        try viewport1.outputTuples.append(.{ .texName = try .string("DepthViewTex"), .passName = try .string("DepthView") });
        const viewId1 = try ViewportSys.addViewport(&self.data.viewport, viewport1);

        var addWindow1 = WindowQueue.AddWindowEvent{ .title = try .string("Depth Window"), .w = 16 * 55, .h = 9 * 55, .x = (1920 / 2) / 1 - 10, .y = 40, .resize = true };
        addWindow1.uiTags.BaseUi = true;
        try addWindow1.viewIds.appendSlice(&.{viewId1});
        self.windowQueue.append(.{ .addWindow = addWindow1 });

        var viewport2 = Viewport{ .name = try .string("MainWindow"), .renderCamId = mainCamId, .viewCamId = mainCamId, .areaX = 0.0, .areaY = 0.0, .areaWidth = 1.0, .areaHeight = 1.0 };
        try viewport2.outputTuples.append(.{ .texName = try .string("RayMarchTex"), .passName = try .string("CompRayMarch") });
        const viewId2 = try ViewportSys.addViewport(&self.data.viewport, viewport2);

        var addWindow2 = WindowQueue.AddWindowEvent{ .title = try .string("Main Window"), .w = 16 * 55, .h = 9 * 55, .x = 60, .y = 1080 / 2 - 260, .resize = true };
        addWindow2.uiTags.ViewportOverlay = true;
        try addWindow2.viewIds.appendSlice(&.{viewId2});
        self.windowQueue.append(.{ .addWindow = addWindow2 });

        var viewport3 = Viewport{ .name = try .string("Top Right"), .renderCamId = mainCamId, .viewCamId = mainCamId, .areaX = 0.5, .areaY = 0.0, .areaWidth = 0.5, .areaHeight = 0.5 };
        try viewport3.outputTuples.append(.{ .texName = try .string("GridTex"), .passName = try .string("QuantGridMain") });
        const viewId3 = try ViewportSys.addViewport(&self.data.viewport, viewport3);

        var viewport4 = Viewport{ .name = try .string("Top Left"), .renderCamId = mainCamId, .viewCamId = debugCamId, .areaX = 0.0, .areaY = 0.0, .areaWidth = 0.5, .areaHeight = 0.5 };
        try viewport4.outputTuples.append(.{ .texName = try .string("DebugGridTex"), .passName = try .string("QuantGridDebug") });
        try viewport4.outputTuples.append(.{ .texName = try .string("DebugGridTex"), .passName = try .string("EditorGridGridDebug") });
        const viewId4 = try ViewportSys.addViewport(&self.data.viewport, viewport4);

        var viewport5 = Viewport{ .name = try .string("Bot Left"), .renderCamId = mainCamId, .viewCamId = debugCamId, .areaX = 0.0, .areaY = 0.5, .areaWidth = 0.5, .areaHeight = 0.5 };
        try viewport5.outputTuples.append(.{ .texName = try .string("DebugPlaneTex"), .passName = try .string("QuantPlaneDebug") });
        try viewport5.outputTuples.append(.{ .texName = try .string("DebugPlaneTex"), .passName = try .string("FrustumView") });
        try viewport5.outputTuples.append(.{ .texName = try .string("DebugPlaneTex"), .passName = try .string("EditorGridPlaneDebug") });
        const viewId5 = try ViewportSys.addViewport(&self.data.viewport, viewport5);

        var viewport6 = Viewport{ .name = try .string("Bot Right"), .renderCamId = mainCamId, .viewCamId = mainCamId, .areaX = 0.5, .areaY = 0.5, .areaWidth = 0.5, .areaHeight = 0.5 };
        try viewport6.outputTuples.append(.{ .texName = try .string("PlaneTex"), .passName = try .string("QuantPlaneMain") });
        const viewId6 = try ViewportSys.addViewport(&self.data.viewport, viewport6);

        var addWindow3 = WindowQueue.AddWindowEvent{ .title = try .string("Debug Window"), .w = 16 * 55, .h = 9 * 55, .x = 1920 / 2 - 10, .y = 1080 / 2 + 40, .resize = true };
        addWindow3.uiTags.ViewportOverlay = true;
        addWindow3.uiTags.BaseUi = true;
        try addWindow3.viewIds.appendSlice(&.{ viewId4, viewId3, viewId5, viewId6 });
        self.windowQueue.append(.{ .addWindow = addWindow3 });
    }

    pub fn setupResources(self: *App) !void {
        try RenderGraphSys.activateManualPass(&self.data.renderGraph, &self.data.renderRegistry, "QuantComp"); // Why is this on?

        try self.assignerQueue.append(.{ .createManualBuffer = try .string("ImguiIB") });
        try self.assignerQueue.append(.{ .createManualBuffer = try .string("ImguiVB") });
        try self.assignerQueue.append(.{ .createManualTexture = try .string("ImguiFontTex") });

        try self.assignerQueue.append(.{ .createManualTexture = try .string("TestTileTex") });

        try self.assignerQueue.append(.{ .createManualBuffer = try .string("ReadbackSB") });
        try self.assignerQueue.append(.{ .createManualBuffer = try .string("MainCamUB") });
        try self.assignerQueue.append(.{ .createManualBuffer = try .string("DebugCamUB") });
        try self.assignerQueue.append(.{ .createManualBuffer = try .string("EntitySB") });
        try self.assignerQueue.append(.{ .createManualBuffer = try .string("ViewportSB") });
        try self.assignerQueue.append(.{ .createManualBuffer = try .string("FrameSB") });

        // PROCEDURAL TEXTURE GENERATION
        const arena = self.memoryMan.getGlobalArena();

        const pixels = try arena.alloc([4]f16, 256 * 256);
        for (0..256) |y| {
            for (0..256) |x| {
                const isWhite = ((x / 32) + (y / 32)) % 2 == 0;
                const val: f16 = if (isWhite) 1.0 else 0.2; // 1.0 (white) or 0.2 (dark)

                // RGBA -> Blue checkerboard
                pixels[y * 256 + x] = .{ val, val, 1.0, 1.0 };
            }
        }
        try self.assignerQueue.append(.{
            .updateTexture = .{ .texName = try .string("TestTileTex"), .data = std.mem.sliceAsBytes(pixels), .newExtent = .{ .width = 256, .height = 256, .depth = 1 } },
        });
        // TEXTURE GEN END

        try UiSys.init(&self.data.ui, self.memoryMan, self.io);
    }

    pub fn run(self: *App) !void {
        const renderer = &self.renderer;
        var frameData: GpuFrameData = .{};

        TimeSys.init(&self.data.time, self.io);

        const US_PER_FRAME: u64 = std.time.us_per_s / rc.FRAME_LIMIT;
        var LAST_FRAME: u64 = @intCast(@divTrunc(std.Io.Timestamp.now(self.io, .awake).nanoseconds, std.time.ns_per_us));
        var US_WAITED: u64 = 0;

        while (true) {
            const CUR_TIME: u64 = @intCast(@divTrunc(std.Io.Timestamp.now(self.io, .awake).nanoseconds, std.time.ns_per_us));
            const delta = CUR_TIME - LAST_FRAME;
            LAST_FRAME = CUR_TIME;
            US_WAITED += delta;

            if (US_WAITED >= US_PER_FRAME) {
                US_WAITED = @min(US_WAITED - US_PER_FRAME, US_PER_FRAME);

                if (rc.EARLY_GPU_WAIT == true) try renderer.waitForGpu();

                // Poll OS Events
                WindowSys.pollEvents(&self.data.window, &self.data.ui, &self.inputQueue) catch |err| {
                    std.log.err("Error in pollEvents(): {}", .{err});
                    break;
                };

                // Handle Inputs
                InputSys.update(&self.data.input, &self.inputQueue, &self.data.window, &self.data.ui);
                if (self.data.input.hasAction(.toggleGpuProfiling)) try self.rendererQueue.append(.toggleGpuProfiling);

                try WindowSys.update(&self.data.window, &self.data.input, &self.windowQueue, &self.rendererQueue);

                try WindowSys.updateActiveWindows(&self.data.window);

                try ViewportSys.update(&self.data.viewport, &self.viewportQueue, &self.data.window, &self.data.input, &self.assignerQueue, self.memoryMan);

                // Close Or Idle
                if (self.data.input.hasAction(.closeApp) or self.data.window.appExit or self.data.window.windows.getConstItems().len == 0) return;
                if (self.data.window.openWindows == 0) continue;

                // Update Time
                TimeSys.update(&self.data.time, self.io);
                const dt = TimeSys.getDeltaTime(&self.data.time, .nano, f64);
                frameData.runTime = TimeSys.getRuntime(&self.data.time, .seconds, f32);
                frameData.deltaTime = @floatCast(dt);
                // try self.assignerQueue.append(.{ .updateBuffer = .{ .bufName = try .string("FrameSB"), .data = std.mem.asBytes(&frameData) } });

                try CameraSys.update(&self.data.cameraData, &self.cameraQueue, dt, &self.data.viewport, &self.data.input, &self.assignerQueue, self.memoryMan);

                try EntitySys.update(&self.data.entityData, &self.assignerQueue, self.memoryMan);

                try UiSys.beginUiFrame(&self.data.ui, &self.data);

                ShaderPassEditorUi.draw(&self.data.shaderPassEditor, &self.data.shaderPassEditorUi, &self.shaderPassQueue, &self.idAllocator, &self.data.ui, &self.data.window, &self.data.input);

                RenderGraphEditorUi.draw(&self.data.renderGraphEditor, &self.data.renderGraphEditorUi, &self.data.shaderPassEditor, &self.renderGraphQueue, &self.windowQueue, &self.idAllocator, &self.data.ui, &self.data.window, &self.data.input);
                ProfilerUi.draw(&self.data.profiler, &self.data.ui, &self.data.window, &self.renderer);
                ViewportUi.draw(&self.data.viewportUi, &self.data.ui, &self.data.window, &self.data.viewport);
                DemoUi.draw(&self.data.ui, &self.data.window);

                try UiSys.endUiFrame(&self.data.ui, &self.data, &self.assignerQueue, self.memoryMan);

                ShaderPassEditorSys.update(&self.data.shaderPassEditor, &self.shaderPassQueue, &self.idAllocator);
                RenderGraphEditorSys.update(&self.data.renderGraphEditor, &self.renderGraphQueue, &self.data.shaderPassEditor, &self.data.window, &self.idAllocator);

                if (rc.CPU_PROFILING) std.debug.print("Cpu pre-Renderer Delta {d:.3} ms, ({d:.1} Real FPS)\n", .{ dt * 0.000001, 1.0 / (dt * 0.000000001) });

                // const start = std.time.microTimestamp();
                RenderRegistrySys.updatePasses(&self.data.renderRegistry);
                // std.debug.print("RenderRegistrySys Update: {d:.3} ms\n", .{@as(f64, @floatFromInt(std.time.microTimestamp() - start)) / 1_000.0});

                // const start = std.time.microTimestamp();
                try RenderGraphSys.build(&self.data.renderGraph, &self.data.renderRegistry, &self.data.viewport, &self.data.window, &self.data.input, self.io);
                // std.debug.print("Frame Graph Build: {d:.3} ms\n", .{@as(f64, @floatFromInt(std.time.microTimestamp() - start)) / 1_000.0});

                try RenderAssignerSys.assign(
                    &self.data.renderAssigner,
                    &self.data.renderGraph,
                    &self.data.renderRegistry,
                    &self.assignerQueue,
                    &self.rendererQueue,
                    &self.data.input,
                );

                // const start2 = std.time.microTimestamp();

                try RenderCompilerSys.compileIR(
                    &self.data.renderCompiler,
                    &self.data.renderAssigner,
                    &self.data.renderGraph,
                    &self.data.renderRegistry,
                    &self.data.ui,
                    &self.data.window,
                    &self.data.input,
                    frameData.runTime,
                    frameData.deltaTime,
                );

                // std.debug.print("Render Compiler: {d:.3} ms\n", .{@as(f64, @floatFromInt(std.time.microTimestamp() - start2)) / 1_000.0});

                const sortedRenderNodes = self.data.renderCompiler.renderNodes;
                const renderedSwapchains = self.data.renderCompiler.renderedSwapchains.constSlice();
                const pushData = self.data.renderCompiler.pushData.constSlice();

                if (rc.EARLY_GPU_WAIT == false) try renderer.waitForGpu();

                try ShaderSys.update(&self.data.shader, &self.shaderQueue, &self.data.renderRegistry, &self.data.renderCompiler, &self.rendererQueue, self.memoryMan, self.io);
                try self.renderer.update(&self.rendererQueue);

                renderer.draw(sortedRenderNodes, pushData, renderedSwapchains, &self.rendererOutQueue) catch |err| {
                    std.log.err("Error in renderer.submitDraw(): {}", .{err});
                    break;
                };

                WindowSys.showPresentedWindows(&self.data.window, &self.rendererOutQueue);

                self.idAllocator.flushAll();
                self.memoryMan.resetArena();

                // return error.STOP;

                // if (rc.CPU_PROFILING or renderer.renderGraph.useGpuProfiling or rc.SWAPCHAIN_PROFILING) std.debug.print("\n", .{});
            } else {
                const REMAINING_US = US_PER_FRAME - US_WAITED;
                if (REMAINING_US > 2000) self.io.sleep(.fromNanoseconds(@intCast((REMAINING_US - 1000) * 1000)), .awake) catch {};
            }
        }
    }
};
