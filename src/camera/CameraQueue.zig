const FixedList = @import("../.structures/FixedList.zig").FixedList;
const CameraId = @import("../.configs/idConfig.zig").CameraId;
const Window = @import("../window/Window.zig").Window;
const rc = @import("../.configs/renderConfig.zig");
const std = @import("std");

pub const CameraQueue = struct {
    events: FixedList(CameraEvent, rc.CAMERA_MAX * 2) = .{},

    pub fn append(self: *CameraQueue, rendererEvent: CameraEvent) void {
        self.events.append(rendererEvent) catch |err| std.debug.print("RendererOutQueue.appendEvent failed: {}\n", .{err});
    }

    pub fn get(self: *CameraQueue) []const CameraEvent {
        return self.events.constSlice();
    }

    pub fn clear(self: *CameraQueue) void {
        self.events.clear();
    }

    pub const CameraEvent = union(enum) {
        createDefault: void,
        delete: Delete,
        setPosX: SetPosX,
        setPosY: SetPosY,
        setPosZ: SetPosZ,
        setPitch: SetPitch,
        setYaw: SetYaw,
        setFov: SetFov,
        setAspectWidth: SetAspectWidth,
        setAspectHeight: SetAspectHeight,
        setNearPlane: SetNearPlane,
        setFarPlane: SetFarPlane,
    };

    pub const Delete = struct { id: CameraId };
    pub const SetPosX = struct { id: CameraId, x: f32 };
    pub const SetPosY = struct { id: CameraId, y: f32 };
    pub const SetPosZ = struct { id: CameraId, z: f32 };
    pub const SetPitch = struct { id: CameraId, pitch: f32 };
    pub const SetYaw = struct { id: CameraId, yaw: f32 };
    pub const SetFov = struct { id: CameraId, fov: f32 };
    pub const SetAspectWidth = struct { id: CameraId, aspectWidth: f32 };
    pub const SetAspectHeight = struct { id: CameraId, aspectHeight: f32 };
    pub const SetNearPlane = struct { id: CameraId, near: f32 };
    pub const SetFarPlane = struct { id: CameraId, far: f32 };
};
