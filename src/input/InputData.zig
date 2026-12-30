const UiInputSnapshot = @import("../ui/Ui.zig").UiInputSnapshot;
const AppEvent = @import("../.configs/appConfig.zig").AppEvent;
const WindowId = @import("../.configs/idConfig.zig").WindowId;
const ModMask = @import("InputQueue.zig").ModMask;
const rc = @import("../.configs/renderConfig.zig");

pub const FocusMode = enum { none, viewport, ui, textInput };

pub const InputData = struct {
    pub const SDL_KEY_MAX = 512;
    pub const SDL_MOUSE_MAX = 24;
    pub const KEY_COUNT = SDL_KEY_MAX + SDL_MOUSE_MAX;
    pub const ACTION_COUNT = @typeInfo(AppEvent).@"enum".field_names.len;

    // Stage 1: Unconditional physical device state (never mutated by action resolution)
    focusedWindowId: ?WindowId = null,
    mouseWindowId: ?WindowId = null,
    mods: ModMask = .{},
    keysDown: [KEY_COUNT]bool = @splat(false),
    keysPressed: [KEY_COUNT]bool = @splat(false),
    keysReleased: [KEY_COUNT]bool = @splat(false),
    cursorX: f32 = 0,
    cursorY: f32 = 0,
    mouseMoveX: f32 = 0,
    mouseMoveY: f32 = 0,
    mouseWheelX: f32 = 0,
    mouseWheelY: f32 = 0,

    // Stage 2: Resolved frame context, per-key consumption, and logical actions
    focusMode: FocusMode = .none,
    uiInput: UiInputSnapshot = .{},
    viewportInputActive: bool = false,
    viewportLookX: f32 = 0,
    viewportLookY: f32 = 0,
    viewportSelectClick: bool = false,
    viewportHoldCaptureStart: bool = false,
    viewportHoldCaptureActive: bool = false,
    consumedKeys: [KEY_COUNT]bool = @splat(false),
    actions: [ACTION_COUNT]bool = @splat(false),

    // Persistent debug flags (read by legacy render* systems)
    renderGraphDebug: bool = rc.FRAME_GRAPH_DEBUG,
    renderAssignerDebug: bool = rc.RENDER_ASSIGNER_DEBUG,
    renderCompilerDebug: bool = rc.RENDER_COMPILER_DEBUG,

    pub inline fn hasAction(self: *const InputData, action: AppEvent) bool {
        return self.actions[@intFromEnum(action)];
    }

    pub inline fn setAction(self: *InputData, action: AppEvent) void {
        self.actions[@intFromEnum(action)] = true;
    }

    pub inline fn isKeyConsumed(self: *const InputData, code: usize) bool {
        return code < KEY_COUNT and self.consumedKeys[code];
    }

    pub fn clearPhysicalKeys(self: *InputData) void {
        for (&self.keysDown, &self.keysReleased) |*down, *released| {
            if (down.*) {
                down.* = false;
                released.* = true;
            }
        }
        self.keysPressed = @splat(false);
        self.mods = .{};
    }

    pub fn resetFrameDeltas(self: *InputData) void {
        self.keysPressed = @splat(false);
        self.keysReleased = @splat(false);
        self.mouseMoveX = 0;
        self.mouseMoveY = 0;
        self.mouseWheelX = 0;
        self.mouseWheelY = 0;
    }

    pub fn resetActions(self: *InputData) void {
        self.focusMode = .none;
        self.uiInput = .{};
        self.viewportInputActive = false;
        self.viewportLookX = 0;
        self.viewportLookY = 0;
        self.viewportSelectClick = false;
        self.viewportHoldCaptureStart = false;
        self.viewportHoldCaptureActive = false;
        self.consumedKeys = @splat(false);
        self.actions = @splat(false);
    }
};
