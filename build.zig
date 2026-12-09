const std = @import("std");
const Translator = @import("translate_c").Translator;
// const sc = @import("src/.configs/shaderConfig.zig");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const check = b.step("check", "check everything");

    const translate_c = b.dependency("translate_c", .{});
    
    const c_translate: Translator = .init(translate_c, .{
        .c_source_file = b.path("include/c.h"),
        .target = target,
        .optimize = optimize,
        .default_init = true,
    });
    const c_module = c_translate.mod;

    const root_mod = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
    });

    const exe = b.addExecutable(.{
        .name = "AstralGen",
        .root_module = root_mod,
    });

    const exe_check = b.addExecutable(.{
        .name = "AstralGen",
        .root_module = root_mod,
    });
    check.dependOn(&exe_check.step);

    exe.root_module.addImport("c", c_module);

    exe.root_module.addCSourceFile(.{
        .file = b.path("src/.modules/imgui_ctx.cpp"),
        .flags = &.{ "-std=c++17", "-DIMGUI_DISABLE_OBSOLETE_FUNCTIONS" },
    });

    exe.root_module.link_libcpp = true;
    exe.root_module.link_libc = true;

    // 2. Add dependencies
    const zgui_dep = b.dependency("zgui", .{
        .target = target,
        .optimize = optimize,
        .backend = .no_backend,
        // .vulkan_include = b.path("include").getPath(b),
    });
    exe.root_module.addImport("zgui", zgui_dep.module("root"));
    exe.root_module.linkLibrary(zgui_dep.artifact("imgui"));
    exe.root_module.addIncludePath(zgui_dep.path("libs/imgui"));
    exe.root_module.addCSourceFile(.{
        .file = zgui_dep.path("libs/imgui/backends/imgui_impl_sdl3.cpp"),
        .flags = &.{
            "-std=c++17",
            "-fno-sanitize=undefined",
            "-Wno-elaborated-enum-base",
            "-Wno-error=date-time",
            "-DIMGUI_DISABLE_OBSOLETE_FUNCTIONS",
            "-DIMGUI_IMPL_API=extern \"C\"",
        },
    });

    // 3. Setup Include Paths
    const local_include_path = b.path("include"); // Cause imgui_bridge.h

    const include_paths = [_]std.Build.LazyPath{
        local_include_path,
    };

    for (include_paths) |path| {
        exe.root_module.addIncludePath(path);
        c_translate.addIncludePath(path);
    }

    const vma_dep = b.dependency("vma", .{});
    exe.root_module.addIncludePath(vma_dep.path("include"));
    c_translate.addIncludePath(vma_dep.path("include"));

    exe.root_module.addCSourceFile(.{
        .file = b.path("src/.modules/vmaLink.cpp"),
        .flags = &.{"-std=c++17"}, //"-O3", "-g0"
    });

    // 5. Link Libraries

    const vk_dep = b.dependency("vulkan_headers", .{});
    exe.root_module.addIncludePath(vk_dep.path("include"));
    c_translate.addIncludePath(vk_dep.path("include"));
    exe.root_module.addLibraryPath(b.path("libs/vulkan"));

    const sdl3_dep = b.dependency("sdl3", .{});
    exe.root_module.addIncludePath(sdl3_dep.path("include"));
    c_translate.addIncludePath(sdl3_dep.path("include"));
    exe.root_module.addLibraryPath(b.path("libs/SDL3"));
    exe.root_module.linkSystemLibrary("SDL3", .{});

    // Link Vulkan library
    if (target.result.os.tag == .windows) {
        exe.root_module.addObjectFile(b.path("AstralGen.res")); // Windows Exe Metadata
        exe.root_module.linkSystemLibrary("vulkan-1", .{});
    } else {
        exe.root_module.linkSystemLibrary("vulkan", .{});
    }

    // GameDev Libs:

    // Tracy
    const options = .{
        .enable_ztracy = b.option(bool, "enable_ztracy", "Enable Tracy profile markers") orelse false,
        .enable_fibers = b.option(bool, "enable_fibers", "Enable Tracy fiber support") orelse false,
        .on_demand = b.option(bool, "on_demand", "Build tracy with TRACY_ON_DEMAND") orelse false,
    };
    const ztracy = b.dependency("ztracy", .{
        .target = target,
        .optimize = optimize,
        .enable_ztracy = options.enable_ztracy,
        .enable_fibers = options.enable_fibers,
        .on_demand = options.on_demand,
    });
    exe.root_module.addImport("ztracy", ztracy.module("root"));
    exe.root_module.linkLibrary(ztracy.artifact("tracy"));

    const zmath_dep = b.dependency("zmath", .{ .target = target, .optimize = optimize });
    exe.root_module.addImport("zmath", zmath_dep.module("root"));

    if (target.result.os.tag == .windows) {
        b.installFile("libs/SDL3/SDL3.dll", "bin/SDL3.dll");
    }

    b.installArtifact(exe);

    const run_cmd = b.addRunArtifact(exe);
    run_cmd.step.dependOn(b.getInstallStep());

    run_cmd.addPassthruArgs();

    const run_step = b.step("run", "Run the app");
    run_step.dependOn(&run_cmd.step);

    const exe_unit_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .target = target,
            .optimize = optimize,
        }),
    });

    const run_exe_unit_tests = b.addRunArtifact(exe_unit_tests);

    const test_step = b.step("test", "Run unit tests");
    test_step.dependOn(&run_exe_unit_tests.step);
}
