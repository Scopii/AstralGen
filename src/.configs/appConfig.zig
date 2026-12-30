const KeyBinding = @import("../input/InputSys.zig").KeyBinding;
const sdl = @import("../.modules/sdl.zig").c;

// Dev Mode
pub const CLOSE_WITH_CONSOLE = false;

// All Events of the Application
pub const AppEvent = enum {
    camForward,
    camBackward,
    camLeft,
    camRight,
    camUp,
    camDown,
    camFovIncrease,
    camFovDecrease,
    toggleFullscreen,
    closeApp,
    toggleImgui,
    toggleGpuProfiling,

    toggleRenderGraphDebug,
    toggleRenderAssignerDebug,
    toggleRenderCompilerDebug,

    speedMode,
    uiCancel,
};

pub const MOUSE_MOVEMENT_INFO = false;
pub const KEY_EVENT_INFO = false;

// Camera
pub const CAM_SPEED = 0.00000001;
pub const CAM_SENS = 0.0003;
pub const CAM_INIT_FOV = 100;
pub const CAM_FOV_CHANGE = 0.0000001;

// Central Layered Input Bindings (evaluated top-down by InputContext priority with per-key consumption)
pub const keyMap = [_]KeyBinding{
    // Global Hard (active even inside ImGui text inputs)
    .{ .context = .globalHard, .device = .keyboard, .key = sdl.SDL_SCANCODE_F11, .mods = .{}, .trigger = .pressed, .action = .toggleFullscreen },
    .{ .context = .globalHard, .device = .keyboard, .key = sdl.SDL_SCANCODE_Q, .mods = .{ .ctrl = true }, .trigger = .pressed, .action = .closeApp },

    // UI (active when focused window draws UI without viewport capture, text input, or open popup)
    .{ .context = .ui, .device = .keyboard, .key = sdl.SDL_SCANCODE_ESCAPE, .mods = .{}, .trigger = .pressed, .action = .uiCancel },

    // Viewport (active when focused window has viewport capture)
    .{ .context = .viewport, .device = .keyboard, .key = sdl.SDL_SCANCODE_W, .mods = null, .trigger = .held, .action = .camForward },
    .{ .context = .viewport, .device = .keyboard, .key = sdl.SDL_SCANCODE_S, .mods = null, .trigger = .held, .action = .camBackward },
    .{ .context = .viewport, .device = .keyboard, .key = sdl.SDL_SCANCODE_A, .mods = null, .trigger = .held, .action = .camLeft },
    .{ .context = .viewport, .device = .keyboard, .key = sdl.SDL_SCANCODE_D, .mods = null, .trigger = .held, .action = .camRight },
    .{ .context = .viewport, .device = .keyboard, .key = sdl.SDL_SCANCODE_Q, .mods = null, .trigger = .held, .action = .camUp },
    .{ .context = .viewport, .device = .keyboard, .key = sdl.SDL_SCANCODE_E, .mods = null, .trigger = .held, .action = .camDown },
    .{ .context = .viewport, .device = .keyboard, .key = sdl.SDL_SCANCODE_DOWN, .mods = null, .trigger = .held, .action = .camFovIncrease },
    .{ .context = .viewport, .device = .keyboard, .key = sdl.SDL_SCANCODE_UP, .mods = null, .trigger = .held, .action = .camFovDecrease },
    .{ .context = .viewport, .device = .mouse, .key = sdl.SDL_BUTTON_LEFT, .mods = null, .trigger = .held, .action = .speedMode },
    .{ .context = .viewport, .device = .keyboard, .key = sdl.SDL_SCANCODE_ESCAPE, .mods = .{}, .trigger = .pressed, .action = .closeApp },

    // Global Soft (active whenever not typing in a text field or open popup)
    .{ .context = .globalSoft, .device = .keyboard, .key = sdl.SDL_SCANCODE_R, .mods = .{}, .trigger = .pressed, .action = .toggleImgui },
    .{ .context = .globalSoft, .device = .keyboard, .key = sdl.SDL_SCANCODE_P, .mods = .{}, .trigger = .pressed, .action = .toggleGpuProfiling },
    .{ .context = .globalSoft, .device = .keyboard, .key = sdl.SDL_SCANCODE_J, .mods = .{}, .trigger = .pressed, .action = .toggleRenderGraphDebug },
    .{ .context = .globalSoft, .device = .keyboard, .key = sdl.SDL_SCANCODE_K, .mods = .{}, .trigger = .pressed, .action = .toggleRenderAssignerDebug },
    .{ .context = .globalSoft, .device = .keyboard, .key = sdl.SDL_SCANCODE_L, .mods = .{}, .trigger = .pressed, .action = .toggleRenderCompilerDebug },
};
