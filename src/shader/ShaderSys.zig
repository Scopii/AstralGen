const RenderCompilerData = @import("../renderCompiler/RenderCompilerData.zig").RenderCompilerData;
const RenderRegistryData = @import("../renderRegistry/RenderRegistryData.zig").RenderRegistryData;
const RendererQueue = @import("../render/RendererQueue.zig").RendererQueue;
const MemoryManager = @import("../core/MemoryManager.zig").MemoryManager;
const AlignedShaderData = @import("ShaderData.zig").AlignedShaderData;
const ShaderQueue = @import("ShaderQueue.zig").ShaderQueue;
const ShaderData = @import("ShaderData.zig").ShaderData;
const ShaderDef = @import("ShaderDef.zig").ShaderDef;
const sc = @import("../.configs/shaderConfig.zig");
const vkE = @import("../render/help/Enums.zig");
const Allocator = std.mem.Allocator;
const std = @import("std");

pub const ShaderSys = struct {
    pub fn init(self: *ShaderData, alloc: Allocator) !void {
        // Assign paths
        const root = try resolveProjectRoot(alloc, sc.ROOT_PATH);
        std.debug.print("Root Path {s}\n", .{root});
        const shaderPath = try joinPath(alloc, root, sc.SHADER_PATH);
        std.debug.print("Shader Path {s}\n", .{shaderPath});
        const shaderOutputPath = try joinPath(alloc, root, sc.SPRV_PATH);
        std.debug.print("Shader Output Path {s}\n", .{shaderOutputPath});

        self.rootPath = root;
        self.shaderPath = shaderPath;
        self.shaderOutputPath = shaderOutputPath;
    }

    pub fn deinit(self: *const ShaderData, alloc: Allocator) void {
        alloc.free(self.rootPath);
        alloc.free(self.shaderPath);
        alloc.free(self.shaderOutputPath);
        for (self.shaderData.getConstItems()) |allocatedData| alloc.free(allocatedData);
    }

    pub fn compile(self: *ShaderData, renderRegistry: *const RenderRegistryData, shaderName: []const u8) !void {
        const shaderId = try renderRegistry.getShaderId(shaderName);
        const shaderDef = try renderRegistry.getShaderDefinition(shaderId);
        self.shadersToCompile.upsert(shaderId, shaderDef);
    }

    pub fn compileAll(self: *ShaderData, renderRegistry: *const RenderRegistryData) void {
        for (renderRegistry.shaderDefinitions.getConstItems(), 0..) |shaderDef, index| {
            const shaderId = renderRegistry.shaderDefinitions.getKeyByIndex(@intCast(index));
            self.shadersToCompile.upsert(shaderId, shaderDef);
        }
    }

    pub fn update(
        self: *ShaderData,
        _: *ShaderQueue,
        renderRegistry: *const RenderRegistryData,
        renderCompiler: *const RenderCompilerData,
        rendererQueue: *RendererQueue,
        memoryMan: *MemoryManager,
    ) !void {
        const alloc = memoryMan.getAllocator();

        if (sc.SHADER_ENSURE_FILE or sc.SHADER_COMPILE_FIRST_USE or sc.SHADER_HOTLOAD) {
            // Iterate Used Shaders
            for (renderCompiler.usedShaders.getConstItems()) |shaderId| {
                const shaderDef = try renderRegistry.getShaderDefinition(shaderId);

                // Force Compilation on missing File
                if (sc.SHADER_ENSURE_FILE == true) {
                    const shaderOutputPath = try joinPath(alloc, self.shaderOutputPath, shaderDef.spvFile);
                    defer alloc.free(shaderOutputPath);

                    if (try pathExists(shaderOutputPath) == false) {
                        self.shadersToCompile.upsert(shaderId, shaderDef);
                        continue;
                    }
                }

                // Compile Shaders on first Use
                if (sc.SHADER_COMPILE_FIRST_USE == true and self.shadersToCompile.isKeyUsed(shaderId) == false) {
                    if (self.shaders.isKeyUsed(shaderId) == false) {
                        self.shadersToCompile.upsert(shaderId, shaderDef);
                    }
                }

                // Hotload
                if (sc.SHADER_HOTLOAD == true and self.shadersToCompile.isKeyUsed(shaderId) == false) {
                    const filePath = try joinPath(alloc, self.shaderPath, shaderDef.shaderFilePath);
                    defer alloc.free(filePath);
                    const newTimeStamp = try getFileTimeStamp(filePath);

                    // Update Timestamp
                    if (self.shaderTimeStamps.getPtrByKeySave(shaderId)) |timeStamp| {
                        if (timeStamp.* < newTimeStamp) {
                            timeStamp.* = newTimeStamp;
                            self.shadersToCompile.upsert(shaderId, shaderDef);
                        }
                    }
                    self.shaderTimeStamps.upsert(shaderId, newTimeStamp);
                }
            }
        }

        // Compile Shaders in Parallel
        compileShadersParallel(alloc, self.shaderPath, self.shaderOutputPath, self.shadersToCompile.getConstItems()) catch |err| {
            std.debug.print("Tried updating Shader but compilation failed {}\n", .{err});
            return error.CouldNotCompileShaders;
        };

        // Load Missing Shaders
        for (renderCompiler.usedShaders.getConstItems()) |shaderId| {
            if (self.shaders.isKeyUsed(shaderId) == false or self.shadersToCompile.isKeyUsed(shaderId) == true) {
                const shaderDef = try renderRegistry.getShaderDefinition(shaderId);

                // Load Data
                const shaderOutputPath = try joinPath(alloc, self.shaderOutputPath, shaderDef.spvFile);
                defer alloc.free(shaderOutputPath);
                const newData = try loadShader(alloc, shaderOutputPath);

                // Update Data
                if (self.shaderData.isKeyUsed(shaderId) == true) {
                    const data = self.shaderData.getPtrByKey(shaderId);
                    alloc.free(data.*);
                    data.* = newData;
                } else self.shaderData.upsert(shaderId, newData);

                self.shaders.upsert(shaderId, shaderDef);

                // Send Renderer Shader
                try rendererQueue.append(.{ .addShader = .{ .shaderId = shaderId, .shaderDef = shaderDef, .data = newData } });
                std.debug.print("Hotloaded: {s}\n", .{shaderDef.shaderFilePath});
            }
        }

        self.shadersToCompile.clear();
    }
};

fn pathExists(path: []const u8) !bool {
    std.fs.cwd().access(path, .{}) catch |err| switch (err) {
        error.FileNotFound => return false,
        else => return err,
    };
    return true;
}

fn loadShader(alloc: Allocator, spvPath: []const u8) !AlignedShaderData {
    const file = try std.fs.cwd().openFile(spvPath, .{});
    defer file.close();

    const size = try file.getEndPos();
    const wordCount = std.math.divCeil(usize, size, 4) catch unreachable;
    const words = try alloc.alloc(u32, wordCount);
    errdefer alloc.free(words);

    const bytes = std.mem.sliceAsBytes(words);
    _ = try file.readAll(bytes[0..size]);

    return bytes[0..size];
}

pub fn resolveProjectRoot(alloc: Allocator, relativePath: []const u8) ![]u8 {
    const exeDir = try std.fs.selfExeDirPathAlloc(alloc);
    defer alloc.free(exeDir);
    return std.fs.path.resolve(alloc, &.{ exeDir, relativePath });
}

pub fn joinPath(alloc: Allocator, path1: []const u8, path2: []const u8) ![]u8 {
    return std.fs.path.join(alloc, &[_][]const u8{ path1, path2 });
}

pub fn getFileTimeStamp(src: []const u8) !i128 {
    const cwd = std.fs.cwd();
    const stat = try cwd.statFile(src);
    return stat.mtime; // return / 1_000_000 nanoseconds -> milliseconds
}

fn threadCompile(src: []const u8, dst: []const u8, stage: vkE.ShaderStage, includePath: []const u8, failedBool: *std.atomic.Value(bool)) void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){}; // Thread Save
    defer _ = gpa.deinit();
    const alloc = gpa.allocator();

    //transpileSlang(alloc, src, dst, "hlsl")
    compileShader(alloc, src, dst, stage, includePath) catch {
        failedBool.store(true, .release);
    };

    std.heap.page_allocator.free(src);
    std.heap.page_allocator.free(dst);
}

pub fn compileShadersParallel(alloc: std.mem.Allocator, absShaderPath: []const u8, absShaderOutputPath: []const u8, shaders: []const ShaderDef) !void {
    var failed = std.atomic.Value(bool).init(false);

    var threads = try std.array_list.Managed(std.Thread).initCapacity(alloc, shaders.len);
    defer threads.deinit();

    for (shaders) |shader| {
        const src = try joinPath(std.heap.page_allocator, absShaderPath, shader.shaderFilePath);
        const dst = try joinPath(std.heap.page_allocator, absShaderOutputPath, shader.spvFile);
        const t = try std.Thread.spawn(.{}, threadCompile, .{ src, dst, shader.typ, absShaderPath, &failed });
        try threads.append(t);
    }
    for (threads.items) |thread| thread.join();

    if (failed.load(.seq_cst)) return error.ShaderCompilationFailed;
}

fn compileShader(alloc: Allocator, srcPath: []const u8, spvPath: []const u8, stage: vkE.ShaderStage, includePath: []const u8) !void {
    var shaderFormat: u8 = 0;
    if (std.mem.endsWith(u8, srcPath, ".hlsl")) shaderFormat = 1;
    if (std.mem.endsWith(u8, srcPath, ".glsl")) shaderFormat = 2;
    if (std.mem.endsWith(u8, srcPath, ".slang")) shaderFormat = 3;

    const timeBefore = std.time.milliTimestamp();

    switch (shaderFormat) {
        1 => try compileHLSL(alloc, srcPath, spvPath, stage),
        2 => try compileGLSL(alloc, srcPath, spvPath, stage),
        3 => try compileSLANG(alloc, srcPath, spvPath, stage, includePath),
        else => {
            std.debug.print("Could not find Shader Format for {s}!\n", .{srcPath});
            return error.ShaderCompilationFailed;
        },
    }
    std.debug.print("[{d}ms] Compiled {s} -> {s}\n", .{ std.time.milliTimestamp() - timeBefore, srcPath, spvPath });
}

fn compileGLSL(alloc: Allocator, srcPath: []const u8, spvPath: []const u8, stage: vkE.ShaderStage) !void {
    var stageString: []const u8 = "compute";
    if (stage == .vert) stageString = "vertex";
    if (stage == .frag) stageString = "fragment";
    if (stage == .meshWithTask or stage == .meshNoTask) stageString = "mesh";
    if (stage == .task) stageString = "task";

    const stageFlag = try std.fmt.allocPrint(alloc, "-fshader-stage={s}", .{stageString});
    defer alloc.free(stageFlag);

    const result = std.process.Child.run(.{
        .allocator = alloc,
        .argv = &[_][]const u8{ "glslc", "--target-env=vulkan1.3", stageFlag, srcPath, "-o", spvPath },
    }) catch |err| {
        std.debug.print("Failed to run GLSLC: {}\n", .{err});
        return err;
    };
    defer alloc.free(result.stdout);
    defer alloc.free(result.stderr);

    if (result.term != .Exited or result.term.Exited != 0) {
        std.debug.print("Shader Compilation Failed:\n{s}\n", .{result.stderr});
        return error.ShaderCompilationFailed;
    }
}

fn compileSLANG(alloc: Allocator, srcPath: []const u8, spvPath: []const u8, stage: vkE.ShaderStage, includePath: []const u8) !void {
    var stageString: []const u8 = "compute";
    if (stage == .vert) stageString = "vertex";
    if (stage == .frag) stageString = "fragment";
    if (stage == .meshWithTask or stage == .meshNoTask) stageString = "mesh";
    if (stage == .task) stageString = "task";

    const result = std.process.Child.run(.{
        .allocator = alloc,
        .argv = &[_][]const u8{
            "slangc",
            srcPath,
            "-target",
            "spirv",
            "-profile",
            "sm_6_6",
            "-fvk-use-scalar-layout",
            "-matrix-layout-column-major",
            "-stage",
            stageString,
            "-entry",
            "main",
            "-I",
            includePath,
            "-o",
            spvPath,
            "-fvk-use-entrypoint-name",
        },
    }) catch |err| {
        std.debug.print("Failed to run SlangC: {}\n", .{err});
        return err;
    };
    defer alloc.free(result.stdout);
    defer alloc.free(result.stderr);

    if (result.term != .Exited or result.term.Exited != 0) {
        std.debug.print("Shader Compilation Failed:\n{s}\n", .{result.stderr});
        return error.ShaderCompilationFailed;
    }
}

// fn transpileSlang(alloc: Allocator, srcPath: []const u8, dstPath: []const u8, format: []const u8) !void {
//     // Format is "hlsl" or "glsl"
//     const result = std.process.Child.run(.{
//         .allocator = alloc,
//         .argv = &[_][]const u8{ "slangc", srcPath, "-target", format, "-entry", "main", "-o", dstPath },
//     }) catch |err| {
//         std.debug.print("Failed to run SlangC: {}\n", .{err});
//         return err;
//     };
//     defer alloc.free(result.stdout);
//     defer alloc.free(result.stderr);

//     if (result.term != .Exited or result.term.Exited != 0) {
//         std.debug.print("Shader Compilation Failed:\n{s}\n", .{result.stderr});
//         return error.ShaderTranspileFailed;
//     }
// }

fn compileHLSL(alloc: Allocator, srcPath: []const u8, spvPath: []const u8, stage: vkE.ShaderStage) !void {
    var profile: []const u8 = "cs_6_6"; // default compute
    if (stage == .vert) profile = "vs_6_6";
    if (stage == .frag) profile = "ps_6_6";
    if (stage == .meshWithTask or stage == .meshNoTask) profile = "ms_6_6";
    if (stage == .task) profile = "as_6_6";

    const result = std.process.Child.run(.{
        .allocator = alloc,
        .argv = &[_][]const u8{
            "dxc",
            "-spirv", // Output SPIR-V
            "-T", profile, // Target Profile
            "-E",                         "main", // Entry point
            "-fspv-target-env=vulkan1.3", srcPath,
            "-Fo",                        spvPath,
        },
    }) catch |err| {
        std.debug.print("Failed to run DXC: {}\n", .{err});
        return err;
    };
    defer alloc.free(result.stdout);
    defer alloc.free(result.stderr);

    if (result.term != .Exited or result.term.Exited != 0) {
        std.debug.print("Shader Compilation Failed:\n{s}\n", .{result.stderr});
        return error.ShaderCompilationFailed;
    }
}
