const RenderCompilerData = @import("../renderCompiler/RenderCompilerData.zig").RenderCompilerData;
const RenderRegistryData = @import("../renderRegistry/RenderRegistryData.zig").RenderRegistryData;
const RendererQueue = @import("../render/RendererQueue.zig").RendererQueue;
const MemoryManager = @import("../core/MemoryManager.zig").MemoryManager;
const AlignedShaderData = @import("ShaderData.zig").AlignedShaderData;
const CompileResult = @import("ShaderData.zig").CompileResult;
const ShaderId = @import("../.configs/idConfig.zig").ShaderId;
const ShaderQueue = @import("ShaderQueue.zig").ShaderQueue;
const ShaderData = @import("ShaderData.zig").ShaderData;
const ShaderDef = @import("ShaderDef.zig").ShaderDef;
const sc = @import("../.configs/shaderConfig.zig");
const vkE = @import("../render/help/Enums.zig");
const Allocator = std.mem.Allocator;
const std = @import("std");

const SPIRV_MAGIC: u32 = 0x07230203;

pub const ShaderSys = struct {
    pub fn init(self: *ShaderData, alloc: Allocator, io: std.Io) !void {
        // Assign paths
        const root = try resolveProjectRoot(alloc, io, sc.ROOT_PATH);
        defer alloc.free(root);
        std.debug.print("Root Path {s}\n", .{root});

        const shaderPath = try joinPath(alloc, root, sc.SHADER_PATH);
        errdefer alloc.free(shaderPath);
        std.debug.print("Shader Path {s}\n", .{shaderPath});

        const shaderOutputPath = try joinPath(alloc, root, sc.SPRV_PATH);
        errdefer alloc.free(shaderOutputPath);
        std.debug.print("Shader Output Path {s}\n", .{shaderOutputPath});

        const shaderDir = try std.Io.Dir.cwd().openDir(io, shaderPath, .{});
        errdefer shaderDir.close(io);

        const shaderOutputDir = try std.Io.Dir.cwd().createDirPathOpen(io, shaderOutputPath, .{});
        errdefer shaderOutputDir.close(io);

        const completedBuf = try alloc.alloc(CompileResult, sc.SHADER_MAX);
        errdefer alloc.free(completedBuf);

        self.shaderPath = shaderPath;
        self.shaderOutputPath = shaderOutputPath;
        self.shaderDir = shaderDir;
        self.shaderOutputDir = shaderOutputDir;
        self.completedBuf = completedBuf;
        self.completedQueue = .init(completedBuf);
    }

    pub fn deinit(self: *ShaderData, alloc: Allocator, io: std.Io) void {
        if (self.completedBuf.len > 0) self.completedQueue.close(io);
        self.compileGroup.cancel(io);
        if (self.completedBuf.len > 0) alloc.free(self.completedBuf);
        self.completedBuf = &.{};

        if (self.shaderDir) |dir| dir.close(io);
        if (self.shaderOutputDir) |dir| dir.close(io);
        self.shaderDir = null;
        self.shaderOutputDir = null;

        if (self.shaderPath.len > 0) alloc.free(self.shaderPath);
        if (self.shaderOutputPath.len > 0) alloc.free(self.shaderOutputPath);
        for (self.shaderData.getConstItems()) |allocatedData| alloc.free(allocatedData);
    }

    pub fn compile(self: *ShaderData, renderRegistry: *const RenderRegistryData, shaderName: []const u8) !void {
        const shaderId = try renderRegistry.getShaderId(shaderName);
        const shaderDef = try renderRegistry.getShaderDefinition(shaderId);
        self.shadersToCompile.upsert(shaderId, .{ .shaderId = shaderId, .shaderDef = shaderDef });
    }

    pub fn compileAll(self: *ShaderData, renderRegistry: *const RenderRegistryData) void {
        for (renderRegistry.shaderDefs.getConstItems(), 0..) |shaderDef, index| {
            const shaderId = renderRegistry.shaderDefs.getKeyByIndex(@intCast(index));
            self.shadersToCompile.upsert(shaderId, .{ .shaderId = shaderId, .shaderDef = shaderDef });
        }
    }

    pub fn update(
        self: *ShaderData,
        _: *ShaderQueue,
        renderRegistry: *const RenderRegistryData,
        renderCompiler: *const RenderCompilerData,
        rendererQueue: *RendererQueue,
        memoryMan: *MemoryManager,
        io: std.Io,
    ) !void {
        const alloc = memoryMan.getAllocator();
        const shaderDir = self.shaderDir.?;
        const shaderOutputDir = self.shaderOutputDir.?;

        // Drain completed background hot-reloads without blocking the frame loop
        try drainCompleted(self, alloc, shaderOutputDir, rendererQueue, io);

        if (sc.SHADER_ENSURE_FILE or sc.SHADER_COMPILE_FIRST_USE or sc.SHADER_HOTLOAD) {
            // Iterate Used Shaders
            for (renderCompiler.usedShaders.getConstItems()) |shaderId| {
                const shaderDef = try renderRegistry.getShaderDefinition(shaderId);

                // Force Compilation on missing File
                if (sc.SHADER_ENSURE_FILE == true and self.shaders.isKeyUsed(shaderId) == false) {
                    if (try pathExists(shaderOutputDir, io, shaderDef.spvFile) == false) {
                        self.shadersToCompile.upsert(shaderId, .{ .shaderId = shaderId, .shaderDef = shaderDef });
                        continue;
                    }
                }

                // Compile Shaders on first Use
                if (sc.SHADER_COMPILE_FIRST_USE == true and self.shadersToCompile.isKeyUsed(shaderId) == false) {
                    if (self.shaders.isKeyUsed(shaderId) == false) {
                        self.shadersToCompile.upsert(shaderId, .{ .shaderId = shaderId, .shaderDef = shaderDef });
                    }
                }

                // Hotload (skip while already compiling so rapid saves wait cleanly and re-trigger after)
                if (sc.SHADER_HOTLOAD == true and self.shadersToCompile.isKeyUsed(shaderId) == false and !self.shadersInFlight[shaderId.val()]) {
                    const stat = shaderDir.statFile(io, shaderDef.shaderFilePath, .{}) catch |err| {
                        // Ignore transient save/rename errors on already-loaded shaders
                        if (self.shaders.isKeyUsed(shaderId)) continue;
                        return err;
                    };
                    const newTimeStamp = stat.mtime;

                    // Update Timestamp
                    if (self.shaderTimeStamps.getPtrByKeySave(shaderId)) |timeStamp| {
                        if (timeStamp.nanoseconds < newTimeStamp.nanoseconds) {
                            timeStamp.* = newTimeStamp;
                            self.shadersToCompile.upsert(shaderId, .{ .shaderId = shaderId, .shaderDef = shaderDef });
                        }
                    } else {
                        self.shaderTimeStamps.upsert(shaderId, newTimeStamp);
                    }
                }
            }
        }

        // Compile Shaders in Parallel:
        // - Unloaded shaders block via a local fork-join Group (startup / first use).
        // - Already-loaded shaders hot-reload asynchronously via compileGroup + completedQueue.
        var blockingGroup: std.Io.Group = .init;
        defer blockingGroup.cancel(io);
        var blockingFailed: std.atomic.Value(bool) = .init(false);

        for (self.shadersToCompile.getConstItems()) |job| {
            if (self.shaders.isKeyUsed(job.shaderId)) {
                if (self.shadersInFlight[job.shaderId.val()]) continue;
                self.shadersInFlight[job.shaderId.val()] = true;

                const args = .{ alloc, io, self.shaderPath, self.shaderOutputPath, job.shaderId, job.shaderDef, &self.completedQueue };
                self.compileGroup.concurrent(io, hotloadTask, args) catch |err| switch (err) {
                    error.ConcurrencyUnavailable => self.compileGroup.async(io, hotloadTask, args),
                };
            } else {
                blockingGroup.async(io, compileTask, .{ alloc, io, self.shaderPath, self.shaderOutputPath, job.shaderDef, &blockingFailed });
            }
        }
        try blockingGroup.await(io);
        if (blockingFailed.load(.acquire)) return error.CouldNotCompileShaders;

        // Load Missing Shaders
        for (renderCompiler.usedShaders.getConstItems()) |shaderId| {
            if (self.shaders.isKeyUsed(shaderId) == false) {
                const shaderDef = try renderRegistry.getShaderDefinition(shaderId);
                try uploadShader(self, alloc, shaderOutputDir, io, shaderId, shaderDef, rendererQueue);
                std.debug.print("Loaded: {s}\n", .{shaderDef.shaderFilePath});
            }
        }

        self.shadersToCompile.clear();
    }
};

fn drainCompleted(self: *ShaderData, alloc: Allocator, shaderOutputDir: std.Io.Dir, rendererQueue: *RendererQueue, io: std.Io) !void {
    var batch: [16]CompileResult = undefined;

    while (true) {
        const count = self.completedQueue.get(io, &batch, 0) catch |err| switch (err) {
            error.Closed => return,
            error.Canceled => return err,
        };

        if (count == 0) return;

        for (batch[0..count]) |res| {
            self.shadersInFlight[res.shaderId.val()] = false;

            if (!res.ok) {
                std.debug.print("Hot-reload failed for {s}; keeping previous shader\n", .{res.shaderDef.shaderFilePath});
                continue;
            }

            uploadShader(self, alloc, shaderOutputDir, io, res.shaderId, res.shaderDef, rendererQueue) catch |err| {
                std.debug.print("Failed to load hot-reloaded shader {s} ({t}); keeping previous shader\n", .{ res.shaderDef.shaderFilePath, err });
                continue;
            };

            std.debug.print("Hotloaded: {s}\n", .{res.shaderDef.shaderFilePath});
        }
    }
}

fn uploadShader(
    self: *ShaderData,
    alloc: Allocator,
    shaderOutputDir: std.Io.Dir,
    io: std.Io,
    shaderId: ShaderId,
    shaderDef: ShaderDef,
    rendererQueue: *RendererQueue,
) !void {
    const newData = try loadShader(alloc, shaderOutputDir, io, shaderDef.spvFile);

    if (self.shaderData.isKeyUsed(shaderId) == true) {
        const data = self.shaderData.getPtrByKey(shaderId);
        alloc.free(data.*);
        data.* = newData;
    } else self.shaderData.upsert(shaderId, newData);

    self.shaders.upsert(shaderId, shaderDef);
    try rendererQueue.append(.{ .addShader = .{ .shaderId = shaderId, .shaderDef = shaderDef, .data = newData } });
}

fn pathExists(dir: std.Io.Dir, io: std.Io, subPath: []const u8) !bool {
    dir.access(io, subPath, .{}) catch |err| switch (err) {
        error.FileNotFound => return false,
        else => return err,
    };
    return true;
}

fn loadShader(alloc: Allocator, dir: std.Io.Dir, io: std.Io, spvFile: []const u8) !AlignedShaderData {
    const file = try dir.openFile(io, spvFile, .{});
    defer file.close(io);

    const size: usize = std.math.cast(usize, try file.length(io)) orelse return error.FileTooBig;
    if (size < @sizeOf(u32) or size % @sizeOf(u32) != 0) return error.InvalidSpirvFile;

    const words = try alloc.alloc(u32, size / @sizeOf(u32));
    errdefer alloc.free(words);

    const bytes = std.mem.sliceAsBytes(words);
    if (try file.readPositionalAll(io, bytes, 0) != bytes.len) return error.UnexpectedEndOfFile;
    if (words[0] != SPIRV_MAGIC) return error.InvalidSpirvFile;

    return bytes;
}

pub fn resolveProjectRoot(alloc: Allocator, io: std.Io, relativePath: []const u8) ![]u8 {
    const exeDir = try std.process.executableDirPathAlloc(io, alloc);
    defer alloc.free(exeDir);
    return std.Io.Dir.path.resolveAlloc(alloc, &.{ exeDir, relativePath });
}

pub fn joinPath(alloc: Allocator, path1: []const u8, path2: []const u8) ![]u8 {
    return std.Io.Dir.path.join(alloc, &.{ path1, path2 });
}

fn compileTask(alloc: Allocator, io: std.Io, absShaderPath: []const u8, absShaderOutputPath: []const u8, shader: ShaderDef, failed: *std.atomic.Value(bool)) void {
    compileFromDirs(alloc, io, absShaderPath, absShaderOutputPath, shader) catch {
        failed.store(true, .release);
    };
}

fn hotloadTask(
    alloc: Allocator,
    io: std.Io,
    absShaderPath: []const u8,
    absShaderOutputPath: []const u8,
    shaderId: ShaderId,
    shader: ShaderDef,
    completedQueue: *std.Io.Queue(CompileResult),
) void {
    const ok = if (compileFromDirs(alloc, io, absShaderPath, absShaderOutputPath, shader)) true else |_| false;
    completedQueue.putOneUncancelable(io, .{
        .shaderId = shaderId,
        .shaderDef = shader,
        .ok = ok,
    }) catch {};
}

fn compileFromDirs(alloc: Allocator, io: std.Io, absShaderPath: []const u8, absShaderOutputPath: []const u8, shader: ShaderDef) !void {
    const src = try joinPath(alloc, absShaderPath, shader.shaderFilePath);
    defer alloc.free(src);
    const dst = try joinPath(alloc, absShaderOutputPath, shader.spvFile);
    defer alloc.free(dst);

    try compileShader(alloc, io, src, dst, shader.typ, absShaderPath);
}

const ShaderFormat = enum {
    hlsl,
    glsl,
    slang,

    const extMap = std.StaticStringMap(ShaderFormat).initComptime(.{
        .{ ".hlsl", .hlsl },
        .{ ".glsl", .glsl },
        .{ ".slang", .slang },
    });

    fn fromPath(path: []const u8) ?ShaderFormat {
        return extMap.get(std.Io.Dir.path.extension(path));
    }
};

const StageSpec = struct {
    name: []const u8,
    glsl_flag: []const u8,
    hlsl_profile: []const u8,

    fn fromStage(stage: vkE.ShaderStage) StageSpec {
        return switch (stage) {
            .comp => .{ .name = "compute", .glsl_flag = "-fshader-stage=compute", .hlsl_profile = "cs_6_6" },
            .vert => .{ .name = "vertex", .glsl_flag = "-fshader-stage=vertex", .hlsl_profile = "vs_6_6" },
            .frag => .{ .name = "fragment", .glsl_flag = "-fshader-stage=fragment", .hlsl_profile = "ps_6_6" },
            .task => .{ .name = "task", .glsl_flag = "-fshader-stage=task", .hlsl_profile = "as_6_6" },
            .meshWithTask, .meshNoTask => .{ .name = "mesh", .glsl_flag = "-fshader-stage=mesh", .hlsl_profile = "ms_6_6" },
        };
    }
};

fn compileShader(alloc: Allocator, io: std.Io, srcPath: []const u8, spvPath: []const u8, stage: vkE.ShaderStage, includePath: []const u8) !void {
    const format = ShaderFormat.fromPath(srcPath) orelse {
        std.debug.print("Could not find Shader Format for {s}!\n", .{srcPath});
        return error.UnsupportedShaderFormat;
    };
    const spec = StageSpec.fromStage(stage);
    const start = std.Io.Timestamp.now(io, .awake);

    const argv: []const []const u8 = switch (format) {
        .slang => &.{
            "slangc",
            srcPath,
            "-target",
            "spirv",
            "-profile",
            "sm_6_6",
            "-fvk-use-scalar-layout",
            "-matrix-layout-column-major",
            "-stage",
            spec.name,
            "-entry",
            "main",
            "-I",
            includePath,
            "-o",
            spvPath,
            "-fvk-use-entrypoint-name",
        },
        .glsl => &.{ "glslc", "--target-env=vulkan1.3", spec.glsl_flag, srcPath, "-o", spvPath },
        .hlsl => &.{ "dxc", "-spirv", "-T", spec.hlsl_profile, "-E", "main", "-fspv-target-env=vulkan1.3", srcPath, "-Fo", spvPath },
    };

    try runCompiler(alloc, io, argv);
    std.debug.print("[{f}] Compiled {s} -> {s}\n", .{ start.untilNow(io, .awake), srcPath, spvPath });
}

fn runCompiler(alloc: Allocator, io: std.Io, argv: []const []const u8) !void {
    const result = std.process.run(alloc, io, .{ .argv = argv }) catch |err| {
        if (err != error.Canceled) std.debug.print("Failed to run {s}: {t}\n", .{ argv[0], err });
        return err;
    };
    defer alloc.free(result.stdout);
    defer alloc.free(result.stderr);

    if (result.term != .exited or result.term.exited != 0) {
        std.debug.print("Shader Compilation Failed ({s}, {f}):\n{s}\n", .{
            argv[0],
            result.term,
            if (result.stderr.len > 0) result.stderr else result.stdout,
        });
        return error.ShaderCompilationFailed;
    }
}
