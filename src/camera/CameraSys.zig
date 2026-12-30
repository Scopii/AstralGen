const RenderAssignerQueue = @import("../renderAssigner/RenderAssignerQueue.zig").RenderAssignerQueue;
const MemoryManager = @import("../core/MemoryManager.zig").MemoryManager;
const ViewportData = @import("../viewport/Viewport.zig").ViewportData;
const LinkedMap = @import("../.structures/LinkedMap.zig").LinkedMap;
const SimpleMap = @import("../.structures/SimpleMap.zig").SimpleMap;
const InputData = @import("../input/InputData.zig").InputData;
const KeyPool = @import("../.structures/KeyPool.zig").KeyPool;
const CameraId = @import("../.configs/idConfig.zig").CameraId;
const CameraQueue = @import("CameraQueue.zig").CameraQueue;
const rc = @import("../.configs/renderConfig.zig");
const ac = @import("../.configs/appConfig.zig");
const comp = @import("../Components.zig");
const zm = @import("zmath");
const std = @import("std");

const M_PI = 3.14159;
const TWO_PI = 2 * M_PI;

pub const Camera = struct {
    transformData: comp.TransformComp,
    cameraData: comp.CameraComp,
};

// The memory layout of the Shader Buffer
pub const CamGpuData = extern struct {
    viewProj: [4][4]f32,
    camPosAndFov: [4]f32,
    camDirAndAspectRatio: [4]f32,
    frustumCorners: [8][4]f32,
    frustumPlanes: [6][4]f32,
    nearAndFar: [2]f32,
};

pub const CameraData = struct {
    cameraPool: KeyPool(u8, rc.ENTITY_MAX) = .{},
    cameras: LinkedMap(Camera, rc.CAMERA_MAX, CameraId, rc.CAMERA_MAX) = .{},
    dirtyCameras: LinkedMap(void, rc.CAMERA_MAX, CameraId, rc.CAMERA_MAX) = .{},
};

pub const CameraSys = struct {
    pub fn createCamera(self: *CameraData, transformData: comp.TransformComp, cameraData: comp.CameraComp) !CameraId {
        const key = self.cameraPool.tryReserveKey() orelse return error.EntityKeyPoolEmpty;
        const camId: CameraId = .id(key);
        const camera = Camera{ .cameraData = cameraData, .transformData = transformData };
        self.cameras.upsert(camId, camera);
        self.dirtyCameras.upsert(camId, {});
        return camId;
    }

    pub fn destroyCamera(self: *CameraData, camId: CameraId) void {
        self.cameras.remove(camId);
        if (self.dirtyCameras.isKeyUsed(camId)) self.dirtyCameras.remove(camId);
        self.cameraPool.freeKey(camId.val());
    }

    pub fn update(
        self: *CameraData,
        cameraQueue: *CameraQueue,
        dt: f64,
        viewportData: *const ViewportData,
        inputData: *const InputData,
        assignerQueue: *RenderAssignerQueue,
        memoryMan: *MemoryManager,
    ) !void {
        // Process Queue
        for (cameraQueue.get()) |_| {
            // switch (cameraEvent) {
            //     .createDefault => createCamera(self, .{}, .{ .bufName = "Test" }),
            //     .delete => |inf| destroyCamera(self, inf.id),
            //     .setPosX => |inf| self.,
            //     .setPosY => |inf| {},
            //     .setPosZ => |inf| {},
            //     .setPitch => |inf| {},
            //     .setYaw => |inf| {},
            //     .setFov => |inf| {},
            //     .setAspectWidth => |inf| {},
            //     .setAspectHeight => |inf| {},
            //     .setNearPlane => |inf| {},
            //     .setFarPlane => |inf| {},
            // }
        }

        // PROCESS STATE (Movement)
        var activeCamId: ?CameraId = null;

        if (viewportData.selectedViewportId) |viewId| {
            if (viewportData.viewports.isKeyUsed(viewId)) {
                const viewport = viewportData.viewports.getConstPtrByKey(viewId);
                if (viewport.viewCamId) |viewCamId| activeCamId = viewCamId;
            }
        }

        if (activeCamId != null and inputData.viewportInputActive) {
            const camId = activeCamId.?;

            const camera = self.cameras.getPtrByKey(camId);
            var transform = &camera.transformData;
            var cam = &camera.cameraData;

            const input = inputData;

            // Handle Rotation
            if (input.viewportLookX != 0 or input.viewportLookY != 0) {
                transform.yaw -= input.viewportLookX * ac.CAM_SENS;
                transform.pitch -= input.viewportLookY * ac.CAM_SENS;

                transform.pitch = std.math.clamp(transform.pitch, -M_PI * 0.48, M_PI * 0.48);
                if (transform.yaw > M_PI) transform.yaw -= TWO_PI;
                if (transform.yaw < -M_PI) transform.yaw += TWO_PI;

                self.dirtyCameras.upsert(camId, {});
            }

            // Handle Movement
            const forward = getForward(transform.pitch, transform.yaw);
            const right = zm.normalize3(zm.cross3(forward, transform.up));
            const baseSpeed: f32 = if (input.hasAction(.speedMode)) 3.0 else 1.0; // Speed increase Mode
            const speed = @as(f32, @floatCast(ac.CAM_SPEED * dt * baseSpeed));

            if (input.hasAction(.camForward)) {
                transform.pos += forward * zm.splat(zm.Vec, speed);
                self.dirtyCameras.upsert(camId, {});
            }
            if (input.hasAction(.camBackward)) {
                transform.pos -= forward * zm.splat(zm.Vec, speed);
                self.dirtyCameras.upsert(camId, {});
            }
            if (input.hasAction(.camLeft)) {
                transform.pos -= right * zm.splat(zm.Vec, speed);
                self.dirtyCameras.upsert(camId, {});
            }
            if (input.hasAction(.camRight)) {
                transform.pos += right * zm.splat(zm.Vec, speed);
                self.dirtyCameras.upsert(camId, {});
            }
            if (input.hasAction(.camUp)) {
                transform.pos += transform.up * zm.splat(zm.Vec, speed);
                self.dirtyCameras.upsert(camId, {});
            }
            if (input.hasAction(.camDown)) {
                transform.pos -= transform.up * zm.splat(zm.Vec, speed);
                self.dirtyCameras.upsert(camId, {});
            }

            // Handle FOV
            if (input.hasAction(.camFovIncrease)) {
                if (cam.fov < 140) cam.fov += @floatCast(ac.CAM_FOV_CHANGE * dt);
                self.dirtyCameras.upsert(camId, {});
            }
            if (input.hasAction(.camFovDecrease)) {
                if (cam.fov > 40) cam.fov -= @floatCast(ac.CAM_FOV_CHANGE * dt);
                self.dirtyCameras.upsert(camId, {});
            }
        }

        // EXTRACT STATE TO RENDERER

        for (0..self.dirtyCameras.getLen()) |index| {
            const camId = self.dirtyCameras.getKeyByIndex(@intCast(index));

            const camera = self.cameras.getPtrByKey(camId);
            const transform = &camera.transformData;
            const camComp = &camera.cameraData;

            // Calculate all GPU matrices based on raw component data
            const camData = calculateCameraData(transform.*, camComp.*);

            // Queue to renderer
            const arena = memoryMan.getGlobalArena();
            const camDataPtr = try arena.create(CamGpuData);
            camDataPtr.* = camData;

            try assignerQueue.append(.{ .updateBuffer = .{ .bufName = try .string(camComp.bufName), .data = std.mem.asBytes(camDataPtr) } });
        }

        self.dirtyCameras.clear();
    }

    // PURE MATH HELPERS

    inline fn getForward(pitch: f32, yaw: f32) zm.Vec {
        return zm.normalize3(zm.f32x4(
            @cos(pitch) * @sin(yaw),
            @sin(pitch),
            @cos(pitch) * @cos(yaw),
            0,
        ));
    }

    fn calculateCameraData(transform: comp.TransformComp, cam: comp.CameraComp) CamGpuData {
        const forward = getForward(transform.pitch, transform.yaw);
        const right = zm.normalize3(zm.cross3(forward, transform.up));
        const camUp = zm.normalize3(zm.cross3(right, forward));

        // Matrices
        const target = transform.pos + forward;
        const view = zm.lookAtRh(transform.pos, target, transform.up);

        // For normal Z
        // var proj = zm.perspectiveFovRh(cam.fov * (std.math.pi / 180.0), cam.aspectRatio, cam.near, cam.far);
        // proj[1][1] *= -1.0;

        // For reverse Z
        var proj = zm.perspectiveFovRhGl(cam.fov * (std.math.pi / 180.0), cam.aspectRatio, cam.near, cam.far);
        proj[1][1] *= -1.0;
        proj[2][2] = 0.0; // reverse Z
        proj[2][3] = -1.0;
        proj[3][2] = cam.near; // near maps to 1.0
        proj[3][3] = 0.0;

        const viewProj = zm.mul(view, proj);

        // Frustum Corners
        const visFar: f32 = cam.far;
        const tanHalf = std.math.tan(cam.fov * (std.math.pi / 180.0) * 0.5);
        const nearH = cam.near * tanHalf;
        const nearW = nearH * cam.aspectRatio;
        const farH = visFar * tanHalf;
        const farW = farH * cam.aspectRatio;

        const nc = transform.pos + forward * zm.splat(zm.Vec, cam.near);
        const fc = transform.pos + forward * zm.splat(zm.Vec, visFar);

        const pts = [8]zm.Vec{
            nc - right * zm.splat(zm.Vec, nearW) - camUp * zm.splat(zm.Vec, nearH),
            nc + right * zm.splat(zm.Vec, nearW) - camUp * zm.splat(zm.Vec, nearH),
            nc - right * zm.splat(zm.Vec, nearW) + camUp * zm.splat(zm.Vec, nearH),
            nc + right * zm.splat(zm.Vec, nearW) + camUp * zm.splat(zm.Vec, nearH),
            fc - right * zm.splat(zm.Vec, farW) - camUp * zm.splat(zm.Vec, farH),
            fc + right * zm.splat(zm.Vec, farW) - camUp * zm.splat(zm.Vec, farH),
            fc - right * zm.splat(zm.Vec, farW) + camUp * zm.splat(zm.Vec, farH),
            fc + right * zm.splat(zm.Vec, farW) + camUp * zm.splat(zm.Vec, farH),
        };

        var corners: [8][4]f32 = undefined;
        for (pts, &corners) |p, *corn| corn.* = .{ p[0], p[1], p[2], 1.0 };

        return .{
            .viewProj = .{ viewProj[0], viewProj[1], viewProj[2], viewProj[3] },
            .camPosAndFov = .{ transform.pos[0], transform.pos[1], transform.pos[2], cam.fov },
            .camDirAndAspectRatio = .{ forward[0], forward[1], forward[2], cam.aspectRatio },
            .frustumCorners = corners,
            .frustumPlanes = cornersToPlanes(corners),
            .nearAndFar = .{ cam.near, cam.far },
        };
    }

    fn makePlane(p0: zm.Vec, p1: zm.Vec, p2: zm.Vec, centroid: zm.Vec) [4]f32 {
        var n = zm.normalize3(zm.cross3(p1 - p0, p2 - p0));
        if (zm.dot3(n, centroid - p0)[0] < 0) n = -n;
        return .{ n[0], n[1], n[2], -zm.dot3(n, p0)[0] };
    }

    fn cornersToPlanes(c: [8][4]f32) [6][4]f32 {
        var cx: f32 = 0;
        var cy: f32 = 0;
        var cz: f32 = 0;
        for (c) |p| {
            cx += p[0];
            cy += p[1];
            cz += p[2];
        }
        const cent = zm.f32x4(cx / 8, cy / 8, cz / 8, 0);

        const v = struct {
            fn get(p: [4]f32) zm.Vec {
                return zm.f32x4(p[0], p[1], p[2], 0);
            }
        }.get;

        var planes: [6][4]f32 = undefined;
        planes[0] = makePlane(v(c[0]), v(c[4]), v(c[2]), cent); // left
        planes[1] = makePlane(v(c[1]), v(c[3]), v(c[5]), cent); // right
        planes[2] = makePlane(v(c[0]), v(c[1]), v(c[4]), cent); // bottom
        planes[3] = makePlane(v(c[2]), v(c[6]), v(c[3]), cent); // top
        planes[4] = makePlane(v(c[0]), v(c[2]), v(c[1]), cent); // near
        planes[5] = makePlane(v(c[4]), v(c[5]), v(c[6]), cent); // far
        return planes;
    }
};
