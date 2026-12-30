const InputQueue = @import("../input/InputQueue.zig").InputQueue;
const ModMask = @import("../input/InputQueue.zig").ModMask;
const WindowData = @import("../window/WindowData.zig").WindowData;
const Window = @import("../window/Window.zig").Window;
const AppEvent = @import("../.configs/appConfig.zig").AppEvent;
const InputData = @import("../input/InputData.zig").InputData;
const UiData = @import("../ui/Ui.zig").UiData;
const sdl = @import("../.modules/sdl.zig").c;
const ac = @import("../.configs/appConfig.zig");
const std = @import("std");

pub const InputDevice = enum { keyboard, mouse };
pub const Trigger = enum { pressed, held, released };

pub const InputContext = union(enum) {
    globalHard,
    uiTab: Window.UiTags.Tag,
    ui,
    viewport,
    globalSoft,
};

pub const KeyBinding = struct {
    context: InputContext,
    device: InputDevice,
    key: c_uint,
    mods: ?ModMask = .{}, // null ignores modifiers (held movement); non-null requires exact modifier mask
    trigger: Trigger,
    action: AppEvent,
};

const ContextTier = enum { globalHard, uiTab, ui, viewport, globalSoft };

pub const InputSys = struct {
    pub fn update(inputData: *InputData, inputQueue: *InputQueue, windowData: *const WindowData, uiData: *const UiData) void {
        updatePhysicalState(inputData, inputQueue, windowData);
        resolveActions(inputData, windowData, uiData);
    }

    fn updatePhysicalState(inputData: *InputData, inputQueue: *InputQueue, windowData: *const WindowData) void {
        inputData.resetFrameDeltas();

        for (inputQueue.get()) |inputEvent| {
            switch (inputEvent) {
                .focusChanged => |ev| {
                    if (inputData.focusedWindowId != ev.focusedWindowId) {
                        inputData.focusedWindowId = ev.focusedWindowId;
                        inputData.clearPhysicalKeys();
                    }
                },
                .key => |ev| {
                    if (ev.scancode >= InputData.SDL_KEY_MAX) {
                        std.debug.print("Key {} Invalid\n", .{ev.scancode});
                        continue;
                    }
                    inputData.mods = ev.mods;
                    const idx: usize = @intCast(ev.scancode);
                    if (ev.pressed) {
                        if (!ev.repeat and !inputData.keysDown[idx]) inputData.keysPressed[idx] = true;
                        inputData.keysDown[idx] = true;
                        if (ac.KEY_EVENT_INFO == true) std.debug.print("Key {} pressed\n", .{ev.scancode});
                    } else {
                        if (inputData.keysDown[idx]) inputData.keysReleased[idx] = true;
                        inputData.keysDown[idx] = false;
                    }
                },
                .mouseButton => |ev| {
                    if (ev.button >= InputData.SDL_MOUSE_MAX) {
                        std.debug.print("Mouse Button {} Invalid\n", .{ev.button});
                        continue;
                    }
                    const idx: usize = InputData.SDL_KEY_MAX + @as(usize, ev.button);
                    inputData.mouseWindowId = ev.windowId;
                    inputData.cursorX = ev.x;
                    inputData.cursorY = ev.y;
                    if (ev.pressed) {
                        if (!inputData.keysDown[idx]) inputData.keysPressed[idx] = true;
                        inputData.keysDown[idx] = true;
                    } else {
                        if (inputData.keysDown[idx]) inputData.keysReleased[idx] = true;
                        inputData.keysDown[idx] = false;
                    }
                },
                .mouseMove => |ev| {
                    inputData.mouseWindowId = ev.windowId;
                    inputData.cursorX = ev.x;
                    inputData.cursorY = ev.y;
                    inputData.mouseMoveX += ev.dx;
                    inputData.mouseMoveY += ev.dy;
                },
                .mouseWheel => |ev| {
                    inputData.mouseWindowId = ev.windowId;
                    inputData.mouseWheelX += ev.dx;
                    inputData.mouseWheelY += ev.dy;
                },
            }
        }
        inputQueue.clear();

        if (inputData.focusedWindowId != windowData.focusedWindowId) {
            inputData.focusedWindowId = windowData.focusedWindowId;
            inputData.clearPhysicalKeys();
        }
    }

    fn resolveActions(inputData: *InputData, windowData: *const WindowData, uiData: *const UiData) void {
        inputData.resetActions();

        const focusedWin = windowData.getFocusedWindow();
        const uiSnap = uiData.getWindowInput(windowData.focusedWindowId);
        inputData.uiInput = uiSnap;

        const inViewport = if (focusedWin) |w| w.viewportCaptured else false;
        const inUi = if (focusedWin) |w| w.drawsUi() and !w.viewportCaptured else false;
        const inTextInput = inUi and uiSnap.wantTextInput;

        inputData.focusMode = if (focusedWin == null)
            .none
        else if (inTextInput)
            .textInput
        else if (inViewport)
            .viewport
        else if (inUi)
            .ui
        else
            .none;

        inputData.viewportInputActive = inViewport;
        if (inViewport) {
            inputData.viewportLookX = inputData.mouseMoveX;
            inputData.viewportLookY = inputData.mouseMoveY;
        }

        const mouseOnUi = uiSnap.anyPopupOpen or (if (uiSnap.hasTransparentHost) uiSnap.anyWidgetActiveOrHovered else uiSnap.wantCaptureMouse);
        const canClickViewport = if (focusedWin) |w|
            w.isRender() and w.hasViewports() and !w.viewportCaptured and !mouseOnUi and inputData.mouseWindowId == w.id
        else
            false;

        const lmbIdx: usize = InputData.SDL_KEY_MAX + @as(usize, @intCast(sdl.SDL_BUTTON_LEFT));
        const rmbIdx: usize = InputData.SDL_KEY_MAX + @as(usize, @intCast(sdl.SDL_BUTTON_RIGHT));

        inputData.viewportSelectClick = canClickViewport and (inputData.keysPressed[lmbIdx] or inputData.keysPressed[rmbIdx]);
        inputData.viewportHoldCaptureStart = canClickViewport and inputData.keysPressed[rmbIdx];
        inputData.viewportHoldCaptureActive = inputData.keysDown[rmbIdx];

        const uiReady = inUi and !inTextInput and !uiSnap.anyPopupOpen;
        const globalSoftReady = !inTextInput and !uiSnap.anyPopupOpen;

        const activeTiers = [_]struct { tier: ContextTier, active: bool }{
            .{ .tier = .globalHard, .active = true },
            .{ .tier = .uiTab, .active = uiReady and uiSnap.activeTab != null },
            .{ .tier = .ui, .active = uiReady },
            .{ .tier = .viewport, .active = inViewport },
            .{ .tier = .globalSoft, .active = globalSoftReady },
        };

        for (activeTiers) |entry| {
            if (!entry.active) continue;
            evalTier(inputData, entry.tier, uiSnap.activeTab);
        }
    }

    fn evalTier(inputData: *InputData, tier: ContextTier, activeTab: ?Window.UiTags.Tag) void {
        // Evaluate explicit modifier bindings before wildcard (mods == null) so chords always win regardless of table order
        inline for (.{ true, false }) |exactPass| {
            for (ac.keyMap) |binding| {
                if ((binding.mods != null) != exactPass) continue;
                if (!contextMatches(binding.context, tier, activeTab)) continue;

                const actualKey: usize = switch (binding.device) {
                    .keyboard => @intCast(binding.key),
                    .mouse => InputData.SDL_KEY_MAX + @as(usize, @intCast(binding.key)),
                };
                if (actualKey >= InputData.KEY_COUNT) continue;
                if (inputData.consumedKeys[actualKey]) continue;
                if (!modsMatches(binding.mods, inputData.mods)) continue;
                if (!triggerMatches(inputData, actualKey, binding.trigger)) continue;

                inputData.consumedKeys[actualKey] = true;
                inputData.setAction(binding.action);

                switch (binding.action) {
                    .toggleRenderGraphDebug => inputData.renderGraphDebug = !inputData.renderGraphDebug,
                    .toggleRenderAssignerDebug => inputData.renderAssignerDebug = !inputData.renderAssignerDebug,
                    .toggleRenderCompilerDebug => inputData.renderCompilerDebug = !inputData.renderCompilerDebug,
                    else => {},
                }
            }
        }
    }

    fn contextMatches(ctx: InputContext, tier: ContextTier, activeTab: ?Window.UiTags.Tag) bool {
        return switch (tier) {
            .globalHard => ctx == .globalHard,
            .uiTab => switch (ctx) {
                .uiTab => |tag| activeTab != null and activeTab.? == tag,
                else => false,
            },
            .ui => ctx == .ui,
            .viewport => ctx == .viewport,
            .globalSoft => ctx == .globalSoft,
        };
    }

    fn modsMatches(required: ?ModMask, current: ModMask) bool {
        const req = required orelse return true;
        return ModMask.eql(req, current);
    }

    fn triggerMatches(inputData: *const InputData, code: usize, trigger: Trigger) bool {
        return switch (trigger) {
            .pressed => inputData.keysPressed[code],
            .held => inputData.keysDown[code],
            .released => inputData.keysReleased[code],
        };
    }
};
