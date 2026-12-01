const FixedList = @import("../../../.structures/FixedList.zig").FixedList;
const SimpleMap = @import("../../../.structures/SimpleMap.zig").SimpleMap;
const BufTransfer = @import("../../sys/ResourceUpdater.zig").BufTransfer;
const RenderState = @import("../pass/RenderState.zig").RenderState;
const rc = @import("../../../.configs/renderConfig.zig");
const vkFn = @import("../../../.modules/vk.zig").vkFn;
const vk = @import("../../../.modules/vk.zig").c;
const vhF = @import("../../help/Functions.zig");
const vhE = @import("../../help/Enums.zig");
const Shader = @import("Shader.zig").Shader;
const std = @import("std");

pub const QueryPair = struct {
    name: FixedList(u8, 30) = .{},
    typ: QueryTyp,
    startIndex: u8 = 0,
    endIndex: u8 = 0,

    pub const QueryTyp = enum { Pass, Blit, Other, Composite, Ui };
};

pub const Cmd = struct {
    handle: vk.VkCommandBuffer,
    flightId: u8 = 0,
    frame: u64 = 0,
    renderState: ?RenderState = null,

    timeQueryPool: ?vk.VkQueryPool = null,
    timeQueryCounter: u8 = 0,
    timeQueries: SimpleMap(QueryPair, rc.GPU_TIME_QUERYS, u8, rc.GPU_TIME_QUERYS) = .{},

    statQueryPool: ?vk.VkQueryPool = null,
    statQueries: FixedList(QueryPair, rc.GPU_STATS_QUERYS) = .{},
    activeStatQuery: ?QueryPair = null,

    stateChanges: u32 = 0,
    barrierCalls: u32 = 0,
    memBarriers: usize = 0,
    bufBarriers: usize = 0,
    imgBarriers: usize = 0,

    pub fn init(cmdPool: vk.VkCommandPool, level: vk.VkCommandBufferLevel, gpi: vk.VkDevice) !Cmd {
        const allocInf = vk.VkCommandBufferAllocateInfo{
            .sType = vk.VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO,
            .commandPool = cmdPool,
            .level = level,
            .commandBufferCount = 1,
        };
        var cmd: vk.VkCommandBuffer = undefined;
        try vhF.check(vk.vkAllocateCommandBuffers(gpi, &allocInf, &cmd), "Could not create Cmd");

        return .{
            .handle = cmd,
        };
    }

    pub fn deinit(self: *const Cmd, gpi: vk.VkDevice) void {
        if (self.timeQueryPool) |qPool| vk.vkDestroyQueryPool(gpi, qPool, null);
        if (self.statQueryPool) |qPool| vk.vkDestroyQueryPool(gpi, qPool, null);
    }

    pub fn beginLabel(self: *const Cmd, label: [:0]const u8, color: ?[4]f32) void {
        if (rc.VALIDATION == true) {
            const labelInf = vk.VkDebugUtilsLabelEXT{
                .sType = vk.VK_STRUCTURE_TYPE_DEBUG_UTILS_LABEL_EXT,
                .pLabelName = label.ptr,
                .color = if (color) |col| col else [4]f32{ 1.0, 1.0, 1.0, 1.0 },
            };
            vkFn.vkCmdBeginDebugUtilsLabelEXT.?(self.handle, &labelInf);
        }
    }

    pub fn endLabel(self: *const Cmd) void {
        if (rc.VALIDATION == true) vkFn.vkCmdEndDebugUtilsLabelEXT.?(self.handle);
    }

    pub fn enableTimeQuerys(self: *Cmd, gpi: vk.VkDevice) !void {
        if (self.timeQueryPool == null) {
            const poolInfo = vk.VkQueryPoolCreateInfo{
                .sType = vk.VK_STRUCTURE_TYPE_QUERY_POOL_CREATE_INFO,
                .queryType = vk.VK_QUERY_TYPE_TIMESTAMP,
                .queryCount = rc.GPU_TIME_QUERYS * 2,
            };
            var tempQueryPool: vk.VkQueryPool = undefined;
            try vhF.check(vk.vkCreateQueryPool(gpi, &poolInfo, null, &tempQueryPool), "Could not init Cmd QueryPool");
            self.timeQueryPool = tempQueryPool;
        }
    }

    pub fn disableTimeQuerys(self: *Cmd, gpi: vk.VkDevice) void {
        if (self.timeQueryPool) |qPool| {
            vk.vkDestroyQueryPool(gpi, qPool, null);
            self.timeQueryPool = null;
        }
    }

    pub fn begin(self: *Cmd, flightId: u8, frame: u64) !void {
        const beginInf = vk.VkCommandBufferBeginInfo{
            .sType = vk.VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO,
            .flags = vk.VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT, //vk.VK_COMMAND_BUFFER_USAGE_SIMULTANEOUS_USE_BIT
            .pInheritanceInfo = null,
        };
        self.flightId = flightId;
        self.frame = frame;
        self.renderState = null;
        self.stateChanges = 0;
        self.barrierCalls = 0;
        self.imgBarriers = 0;
        self.bufBarriers = 0;
        self.memBarriers = 0;

        try vhF.check(vk.vkResetCommandBuffer(self.handle, 0), "could not reset Cmd");
        try vhF.check(vk.vkBeginCommandBuffer(self.handle, &beginInf), "could not Begin Cmd");
    }

    pub fn end(self: *const Cmd) !void {
        try vhF.check(vk.vkEndCommandBuffer(self.handle), "Could not End Cmd Buffer");
    }

    fn writeTimestamp(self: *const Cmd, pool: vk.VkQueryPool, stage: vk.VkPipelineStageFlagBits2, queryIndex: u32) void {
        vk.vkCmdWriteTimestamp2(self.handle, stage, pool, queryIndex);
    }

    pub fn startTimerWithId(self: *Cmd, pipeStage: vhE.PipeStage, name: []const u8, typ: @FieldType(QueryPair, "typ"), queryId: u8) !void {
        if (self.timeQueryPool) |qPool| {
            const queryPairs: u8 = queryId;
            if (queryPairs >= rc.GPU_TIME_QUERYS) {
                std.debug.print("GPU Querys Pairs full\n", .{});
                return;
            }

            const index = self.timeQueryCounter;
            if (index >= rc.GPU_TIME_QUERYS * 2) {
                std.debug.print("GPU Querys full\n", .{});
                return;
            }

            self.writeTimestamp(qPool, @intFromEnum(pipeStage), index);

            var queryPair = QueryPair{ .typ = typ, .startIndex = index };
            queryPair.name.appendSliceAssumeCapacity(name);

            self.timeQueries.upsert(queryPairs, queryPair);
            self.timeQueryCounter += 1;
            return;
        }
        return;
    }

    pub fn startTimer(self: *Cmd, pipeStage: vhE.PipeStage, name: []const u8, typ: @FieldType(QueryPair, "typ")) ?u8 {
        if (self.timeQueryPool) |qPool| {
            const queryPairs: u8 = @intCast(self.timeQueries.getLen());
            if (queryPairs >= rc.GPU_TIME_QUERYS) {
                std.debug.print("GPU Querys Pairs full\n", .{});
                return null;
            }

            const index = self.timeQueryCounter;
            if (index >= rc.GPU_TIME_QUERYS * 2) {
                std.debug.print("GPU Querys full\n", .{});
                return null;
            }

            self.writeTimestamp(qPool, @intFromEnum(pipeStage), index);

            var queryPair = QueryPair{ .typ = typ, .startIndex = index };
            queryPair.name.appendSliceAssumeCapacity(name);

            self.timeQueries.upsert(queryPairs, queryPair);
            self.timeQueryCounter += 1;
            return queryPairs;
        }
        return null;
    }

    pub fn endTimer(self: *Cmd, pipeStage: vhE.PipeStage, queryId: ?u8) void {
        const id = queryId orelse return;

        if (self.timeQueryPool) |qPool| {
            if (self.timeQueries.isKeyUsed(id) == false) {
                std.debug.print("Cmd Error: QueryId {} not registered", .{id});
                return;
            }

            const index = self.timeQueryCounter;
            if (index >= rc.GPU_TIME_QUERYS * 2) {
                std.debug.print("GPU Querys full\n", .{});
                return;
            }

            self.writeTimestamp(qPool, @intFromEnum(pipeStage), index);
            const query = self.timeQueries.getPtrByKey(id);
            query.endIndex = index;
            self.timeQueryCounter += 1;
        }
    }

    pub fn printTimeResults(self: *Cmd, gpi: vk.VkDevice, timestampPeriod: f32) !void {
        if (self.timeQueryPool) |qPool| {
            const count = self.timeQueryCounter;
            if (count == 0 or count > rc.GPU_TIME_QUERYS * 2 or self.timeQueries.getLen() == 0) {
                std.debug.print("No Querys in Cmd to print\n", .{});
                return;
            }

            var results: [rc.GPU_TIME_QUERYS * 2]u64 = undefined;
            const flags = vk.VK_QUERY_RESULT_64_BIT; // | vk.VK_QUERY_RESULT_WAIT_BIT
            try vhF.check(vk.vkGetQueryPoolResults(gpi, qPool, 0, count, @sizeOf(@TypeOf(results)), &results, @sizeOf(u64), flags), "Failed getting Cmd Queries");

            const Interval = struct { start: u64, end: u64 };
            var intervals: [rc.GPU_TIME_QUERYS]Interval = undefined;
            var intervalCount: usize = 0;

            var frameStart: u64 = std.math.maxInt(u64);
            var frameEnd: u64 = 0;
            var sumTicks: u64 = 0;

            for (self.timeQueries.getItems()) |query| {
                const startTick = results[query.startIndex];
                const endTick = @max(results[query.endIndex], startTick);
                frameStart = @min(frameStart, startTick);
                frameEnd = @max(frameEnd, endTick);
                sumTicks += (endTick - startTick);
                intervals[intervalCount] = .{ .start = startTick, .end = endTick };
                intervalCount += 1;
            }

            // Sort intervals by startTick to merge overlaps
            for (1..intervalCount) |i| {
                const key = intervals[i];
                var j = i;
                while (j > 0 and intervals[j - 1].start > key.start) : (j -= 1) {
                    intervals[j] = intervals[j - 1];
                }
                intervals[j] = key;
            }

            var coveredTicks: u64 = 0;
            var curStart = intervals[0].start;
            var curEnd = intervals[0].end;
            for (intervals[1..intervalCount]) |iv| {
                if (iv.start <= curEnd) {
                    curEnd = @max(curEnd, iv.end);
                } else {
                    coveredTicks += (curEnd - curStart);
                    curStart = iv.start;
                    curEnd = iv.end;
                }
            }
            coveredTicks += (curEnd - curStart);

            const nsPerTick: f64 = @floatCast(timestampPeriod);
            const totalTicks = frameEnd - frameStart;
            const untrackedTicks = totalTicks - coveredTicks;
            const overlapTicks = sumTicks - coveredTicks;

            const gpuFrameMs = (@as(f64, @floatFromInt(totalTicks)) * nsPerTick) / 1_000_000.0;
            const untrackedMs = (@as(f64, @floatFromInt(untrackedTicks)) * nsPerTick) / 1_000_000.0;
            const overlapMs = (@as(f64, @floatFromInt(overlapTicks)) * nsPerTick) / 1_000_000.0;
            const denomMs = if (gpuFrameMs > 0.0) gpuFrameMs else 1.0;

            std.debug.print("GPU Frame {} (FlightID {}) ({}/{} Queries)\n", .{ self.frame, self.flightId, self.timeQueries.getLen(), rc.GPU_TIME_QUERYS });
            std.debug.print("{d:.3} ms ({d:.1} FPS) ({} GPU Ticks) | Overlap: {d:.3} ms:\n", .{ gpuFrameMs, 1000.0 / denomMs, totalTicks, overlapMs });

            for (self.timeQueries.getItems()) |query| {
                const startTick = results[query.startIndex];
                const endTick = @max(results[query.endIndex], startTick);
                const startOffMs = (@as(f64, @floatFromInt(startTick - frameStart)) * nsPerTick) / 1_000_000.0;
                const durMs = (@as(f64, @floatFromInt(endTick - startTick)) * nsPerTick) / 1_000_000.0;
                std.debug.print(" - [+{d:.3} ms] {d:.3} ms ({d:5.2} %) {}: {s}\n", .{ startOffMs, durMs, (durMs / denomMs) * 100.0, query.typ, query.name.constSlice() });
            }
            std.debug.print("Untracked {d:.3} ms ({d:5.2} %)\n", .{ untrackedMs, (untrackedMs / denomMs) * 100.0 });
        }
    }

    pub fn resetTimeQuerys(self: *Cmd) void {
        if (self.timeQueryPool) |qPool| {
            vk.vkCmdResetQueryPool(self.handle, qPool, 0, rc.GPU_TIME_QUERYS * 2);
            self.timeQueryCounter = 0;
            self.timeQueries.clear();
        }
    }

    pub fn enableStatsQuerys(self: *Cmd, gpi: vk.VkDevice) !void {
        if (self.statQueryPool != null) return;
        const poolInfo = vk.VkQueryPoolCreateInfo{
            .sType = vk.VK_STRUCTURE_TYPE_QUERY_POOL_CREATE_INFO,
            .queryType = vk.VK_QUERY_TYPE_PIPELINE_STATISTICS,
            .queryCount = rc.GPU_STATS_QUERYS,
            .pipelineStatistics = rc.STATS_MASK, // tells driver which counters to collect
        };
        var pool: vk.VkQueryPool = undefined;
        try vhF.check(vk.vkCreateQueryPool(gpi, &poolInfo, null, &pool), "Could not create Stats QueryPool");
        self.statQueryPool = pool;
    }

    pub fn disableStatsQuerys(self: *Cmd, gpi: vk.VkDevice) void {
        if (self.statQueryPool) |pool| {
            vk.vkDestroyQueryPool(gpi, pool, null);
            self.statQueryPool = null;
        }
    }

    pub fn resetStatsQuerys(self: *Cmd) void {
        if (self.statQueryPool) |pool| {
            vk.vkCmdResetQueryPool(self.handle, pool, 0, rc.GPU_STATS_QUERYS);
            self.statQueries.clear();
            self.activeStatQuery = null;
        }
    }

    pub fn copyBufferToImage(self: *const Cmd, srcBuffer: vk.VkBuffer, dstImage: vk.VkImage, layout: vk.VkImageLayout, width: u32, height: u32, offset: u64) void {
        const region = vk.VkBufferImageCopy2{
            .sType = vk.VK_STRUCTURE_TYPE_BUFFER_IMAGE_COPY_2,
            .bufferOffset = offset,
            .bufferRowLength = 0,
            .bufferImageHeight = 0,
            .imageSubresource = .{ .aspectMask = vk.VK_IMAGE_ASPECT_COLOR_BIT, .mipLevel = 0, .baseArrayLayer = 0, .layerCount = 1 },
            .imageOffset = .{ .x = 0, .y = 0, .z = 0 },
            .imageExtent = .{ .width = width, .height = height, .depth = 1 },
        };
        const copyInf = vk.VkCopyBufferToImageInfo2{
            .sType = vk.VK_STRUCTURE_TYPE_COPY_BUFFER_TO_IMAGE_INFO_2,
            .srcBuffer = srcBuffer,
            .dstImage = dstImage,
            .dstImageLayout = layout,
            .regionCount = 1,
            .pRegions = &region,
        };
        vk.vkCmdCopyBufferToImage2(self.handle, &copyInf);
    }

    pub fn startStatistics(self: *Cmd, name: []const u8) void {
        if (self.statQueryPool) |pool| {
            if (self.activeStatQuery) |_| {
                std.debug.print("Cmd Error: Stats query already active\n", .{});
            } else {
                const index: u8 = @intCast(self.statQueries.len);
                if (self.statQueries.len >= rc.GPU_STATS_QUERYS) {
                    std.debug.print("Stats slots full\n", .{});
                    return;
                }
                vk.vkCmdBeginQuery(self.handle, pool, index, 0);

                var queryPair = QueryPair{ .startIndex = index, .typ = .Other };
                queryPair.name.appendSliceAssumeCapacity(name);
                self.activeStatQuery = queryPair;
            }
        }
    }

    pub fn endStatistics(self: *Cmd) void {
        if (self.statQueryPool) |pool| {
            const index = self.statQueries.len;
            if (index >= rc.GPU_STATS_QUERYS) {
                std.debug.print("GPU Stat Querys full\n", .{});
                return;
            }

            if (self.activeStatQuery) |activeStatQuery| {
                const statQuery = activeStatQuery;
                vk.vkCmdEndQuery(self.handle, pool, statQuery.startIndex);
                self.statQueries.append(statQuery) catch std.debug.print("ERROR: Could not append Stat Query\n", .{});
                self.activeStatQuery = null;
            } else {
                std.debug.print("Cmd Error: No active stats query to end\n", .{});
            }
        }
    }

    pub fn printStatsResults(self: *Cmd, gpi: vk.VkDevice) !void {
        const pool = self.statQueryPool orelse return;
        const count: u32 = @intCast(self.statQueries.len);
        if (count == 0) return;

        const statCount = @popCount(rc.STATS_MASK);

        // results layout: [slot0_stat0, slot0_stat1, ..., slot1_stat0, ...]
        var results: [rc.GPU_STATS_QUERYS * statCount]u64 = undefined;
        const stride = @sizeOf(u64) * statCount; // stride per slot
        const flags = vk.VK_QUERY_RESULT_64_BIT; // | vk.VK_QUERY_RESULT_WAIT_BIT
        const dataSize = @as(usize, count) * @as(usize, statCount) * @sizeOf(u64);
        try vhF.check(vk.vkGetQueryPoolResults(gpi, pool, 0, count, dataSize, &results, stride, flags), "Failed getting Stats Query results");

        // Ordered by Vulkan spec bit position — must match STATS_MASK bit order
        const statLabels = [13]struct { bit: u32, name: []const u8 }{
            .{ .bit = vk.VK_QUERY_PIPELINE_STATISTIC_INPUT_ASSEMBLY_VERTICES_BIT, .name = "Input Assembly Vertices" },
            .{ .bit = vk.VK_QUERY_PIPELINE_STATISTIC_INPUT_ASSEMBLY_PRIMITIVES_BIT, .name = "Input Assembly Primitives" },
            .{ .bit = vk.VK_QUERY_PIPELINE_STATISTIC_VERTEX_SHADER_INVOCATIONS_BIT, .name = "Vertex Invocations" },
            .{ .bit = vk.VK_QUERY_PIPELINE_STATISTIC_GEOMETRY_SHADER_INVOCATIONS_BIT, .name = "Geometry Invocations" },
            .{ .bit = vk.VK_QUERY_PIPELINE_STATISTIC_GEOMETRY_SHADER_PRIMITIVES_BIT, .name = "Geometry Primitives" },
            .{ .bit = vk.VK_QUERY_PIPELINE_STATISTIC_CLIPPING_INVOCATIONS_BIT, .name = "Clipping Invocations" },
            .{ .bit = vk.VK_QUERY_PIPELINE_STATISTIC_CLIPPING_PRIMITIVES_BIT, .name = "Clipping Primitives" },
            .{ .bit = vk.VK_QUERY_PIPELINE_STATISTIC_FRAGMENT_SHADER_INVOCATIONS_BIT, .name = "Fragment Invocations" },
            .{ .bit = vk.VK_QUERY_PIPELINE_STATISTIC_TESSELLATION_CONTROL_SHADER_PATCHES_BIT, .name = "Tesselation Control Patches" },
            .{ .bit = vk.VK_QUERY_PIPELINE_STATISTIC_TESSELLATION_EVALUATION_SHADER_INVOCATIONS_BIT, .name = "Tesselation Evaluation Invocations" },
            .{ .bit = vk.VK_QUERY_PIPELINE_STATISTIC_COMPUTE_SHADER_INVOCATIONS_BIT, .name = "Compute Invocations" },
            .{ .bit = vk.VK_QUERY_PIPELINE_STATISTIC_TASK_SHADER_INVOCATIONS_BIT_EXT, .name = "Task5 Invocations" },
            .{ .bit = vk.VK_QUERY_PIPELINE_STATISTIC_MESH_SHADER_INVOCATIONS_BIT_EXT, .name = "Mesh Invocations" },
        };

        std.debug.print("Pipeline Stats ({} passes):\n", .{count});
        for (self.statQueries.constSlice()) |query| {
            std.debug.print(" {s}:\n", .{query.name.constSlice()});
            var resultIndex: u8 = 0;
            for (statLabels) |def| {
                if (rc.STATS_MASK & @as(u32, @bitCast(def.bit)) != 0) {
                    std.debug.print("   {d}: {s}\n", .{ results[query.startIndex * statCount + resultIndex], def.name });
                    resultIndex += 1;
                }
            }
        }
        std.debug.print("Graphics State Changes: {}\n", .{self.stateChanges});
        std.debug.print("Barrier Calls: {} (Mem Barriers: {}, Buf Barriers: {}, Img Barriers: {})\n", .{ self.barrierCalls, self.memBarriers, self.bufBarriers, self.imgBarriers });
    }

    pub fn bakeBarriers(self: *Cmd, imgBarriers: []const vk.VkImageMemoryBarrier2, bufBarriers: []const vk.VkBufferMemoryBarrier2, memBarriers: []const vk.VkMemoryBarrier2) !void {
        if (imgBarriers.len == 0 and bufBarriers.len == 0 and memBarriers.len == 0) {
            return error.BakeBarriersShouldNotBeCalledWithoutAnyBarriers;
        }

        self.barrierCalls += 1;
        self.memBarriers += memBarriers.len;
        self.bufBarriers += bufBarriers.len;
        self.imgBarriers += imgBarriers.len;

        const depInf = vk.VkDependencyInfo{
            //.dependencyFlags =
            .sType = vk.VK_STRUCTURE_TYPE_DEPENDENCY_INFO,
            .imageMemoryBarrierCount = @intCast(imgBarriers.len),
            .pImageMemoryBarriers = imgBarriers.ptr,
            .bufferMemoryBarrierCount = @intCast(bufBarriers.len),
            .pBufferMemoryBarriers = bufBarriers.ptr,
            .memoryBarrierCount = @intCast(memBarriers.len),
            .pMemoryBarriers = memBarriers.ptr,
        };
        vk.vkCmdPipelineBarrier2(self.handle, &depInf);
    }

    pub fn setPushData(self: *const Cmd, dataPtr: ?*const anyopaque, size: u32, offset: u32) void {
        const pushDataInf = vk.VkPushDataInfoEXT{
            .sType = vk.VK_STRUCTURE_TYPE_PUSH_DATA_INFO_EXT,
            .offset = offset,
            .data = .{ .address = dataPtr, .size = size },
        };
        vkFn.vkCmdPushDataEXT.?(self.handle, &pushDataInf);
    }

    pub fn draw(self: *const Cmd, vertexCount: u32, instanceCount: u32, firstVertex: u32, firstInstance: u32) void {
        vk.vkCmdDraw(self.handle, vertexCount, instanceCount, firstVertex, firstInstance);
    }

    pub fn drawIndirect(self: *const Cmd, buffer: vk.VkBuffer, offset: u64, drawCount: u32, stride: u32) void {
        vk.vkCmdDrawIndirect(self.handle, buffer, offset, drawCount, stride);
    }

    pub fn drawMeshTasks(self: *const Cmd, workgroupsX: u32, workgroupsY: u32, workgroupsZ: u32) void {
        vkFn.vkCmdDrawMeshTasksEXT.?(self.handle, workgroupsX, workgroupsY, workgroupsZ);
    }

    pub fn drawMeshTasksIndirect(self: *const Cmd, buffer: vk.VkBuffer, offset: u64, drawCount: u32, stride: u32) void {
        vkFn.vkCmdDrawMeshTasksIndirectEXT.?(self.handle, buffer, offset, drawCount, stride);
    }

    pub fn endRendering(self: *const Cmd) void {
        vk.vkCmdEndRendering(self.handle);
    }

    pub fn bindDescriptorHeap(self: *const Cmd, heapAddress: u64, heapSize: u64, reservedSize: u64) void {
        const bindInf = vk.VkBindHeapInfoEXT{
            .sType = vk.VK_STRUCTURE_TYPE_BIND_HEAP_INFO_EXT,
            .heapRange = .{ .address = heapAddress, .size = heapSize },
            .reservedRangeOffset = 0,
            .reservedRangeSize = reservedSize,
        };
        vkFn.vkCmdBindResourceHeapEXT.?(self.handle, &bindInf);
    }

    pub fn bindSamplerHeap(self: *const Cmd, heapAddress: u64, heapSize: u64, reservedSize: u64) void {
        const bindInf = vk.VkBindHeapInfoEXT{
            .sType = vk.VK_STRUCTURE_TYPE_BIND_HEAP_INFO_EXT,
            .heapRange = .{ .address = heapAddress, .size = heapSize },
            .reservedRangeOffset = 0,
            .reservedRangeSize = reservedSize,
        };
        vkFn.vkCmdBindSamplerHeapEXT.?(self.handle, &bindInf);
    }

    pub fn blit(self: *const Cmd, srcImg: vk.VkImage, srcExtent: vk.VkExtent3D, dstImg: vk.VkImage, dstExtent: vk.VkExtent3D, dstOffset: vk.VkOffset3D, stretch: bool) void {
        const blitOffsets = calculateBlitOffsets(srcExtent, dstExtent, dstOffset, stretch);

        const blitRegion = vk.VkImageBlit2{
            .sType = vk.VK_STRUCTURE_TYPE_IMAGE_BLIT_2,
            .srcSubresource = createSubresourceLayers(vk.VK_IMAGE_ASPECT_COLOR_BIT, 0, 0, 1),
            .srcOffsets = blitOffsets.srcOffsets,
            .dstSubresource = createSubresourceLayers(vk.VK_IMAGE_ASPECT_COLOR_BIT, 0, 0, 1),
            .dstOffsets = blitOffsets.dstOffsets,
        };
        const blitInf = vk.VkBlitImageInfo2{
            .sType = vk.VK_STRUCTURE_TYPE_BLIT_IMAGE_INFO_2,
            .dstImage = dstImg,
            .dstImageLayout = vk.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL,
            .srcImage = srcImg,
            .srcImageLayout = vk.VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL,
            .filter = if (stretch) vk.VK_FILTER_LINEAR else vk.VK_FILTER_NEAREST, // Linear for stretch, Nearest for pixel-perfect
            .regionCount = 1,
            .pRegions = &blitRegion,
        };
        vk.vkCmdBlitImage2(self.handle, &blitInf);
    }

    pub fn setVertexInput(self: *const Cmd, bindings: ?[]const vk.VkVertexInputBindingDescription2EXT, attributes: ?[]const vk.VkVertexInputAttributeDescription2EXT) void {
        const bindingCount = if (bindings) |binds| binds.len else 0;
        const bindingPtr = if (bindings) |binds| binds.ptr else null;
        const attributeCount = if (attributes) |atts| atts.len else 0;
        const attributePtr = if (attributes) |atts| atts.ptr else null;
        vkFn.vkCmdSetVertexInputEXT.?(self.handle, @intCast(bindingCount), bindingPtr, @intCast(attributeCount), attributePtr);
    }

    pub fn bindVertexBuffers(self: *const Cmd, firstBinding: u32, buffers: []const vk.VkBuffer, offsets: []const vk.VkDeviceSize) void {
        vk.vkCmdBindVertexBuffers(self.handle, firstBinding, @intCast(buffers.len), buffers.ptr, offsets.ptr);
    }

    pub fn bindIndexBuffer(self: *const Cmd, buffer: vk.VkBuffer, offset: u64, indexType: vk.VkIndexType) void {
        vk.vkCmdBindIndexBuffer(self.handle, buffer, offset, indexType);
    }

    pub fn drawIndexed(self: *const Cmd, indexCount: u32, instanceCount: u32, firstIndex: u32, vertexOffset: i32, firstInstance: u32) void {
        vk.vkCmdDrawIndexed(self.handle, indexCount, instanceCount, firstIndex, vertexOffset, firstInstance);
    }

    pub fn setScissor(self: *const Cmd, x: f32, y: f32, width: f32, height: f32) void {
        const scissor = vk.VkRect2D{
            .offset = .{ .x = @intFromFloat(x), .y = @intFromFloat(y) },
            .extent = .{ .width = @intFromFloat(width), .height = @intFromFloat(height) },
        };
        vk.vkCmdSetScissorWithCount(self.handle, 1, &scissor);
    }

    pub fn setViewport(self: *const Cmd, x: f32, y: f32, width: f32, height: f32) void {
        const viewport = vk.VkViewport{
            .x = x,
            .y = y,
            .width = width,
            .height = height,
            .minDepth = 0.0,
            .maxDepth = 1.0,
        };
        vk.vkCmdSetViewportWithCount(self.handle, 1, &viewport);
    }

    pub fn beginRendering(
        self: *const Cmd,
        width: u32,
        height: u32,
        colorInfs: []const vk.VkRenderingAttachmentInfo,
        depthInf: ?*const vk.VkRenderingAttachmentInfo,
        stencilInf: ?*const vk.VkRenderingAttachmentInfo,
    ) void {
        const scissor = vk.VkRect2D{
            .offset = .{ .x = 0, .y = 0 },
            .extent = .{ .width = width, .height = height },
        };

        const renderInf = vk.VkRenderingInfo{
            .sType = vk.VK_STRUCTURE_TYPE_RENDERING_INFO,
            .flags = 0,
            .renderArea = scissor,
            .layerCount = 1,
            .viewMask = 0,
            .colorAttachmentCount = @intCast(colorInfs.len),
            .pColorAttachments = colorInfs.ptr,
            .pDepthAttachment = if (depthInf != null) depthInf.? else null,
            .pStencilAttachment = if (stencilInf != null) stencilInf.? else null,
        };

        vk.vkCmdBeginRendering(self.handle, &renderInf);
    }

    pub fn bindShaders(self: *const Cmd, shaders: []const Shader) void {
        const allStages = [5]vk.VkShaderStageFlagBits{
            vk.VK_SHADER_STAGE_VERTEX_BIT,
            // vk.VK_SHADER_STAGE_TESSELLATION_CONTROL_BIT,
            // vk.VK_SHADER_STAGE_TESSELLATION_EVALUATION_BIT,
            // vk.VK_SHADER_STAGE_GEOMETRY_BIT,
            vk.VK_SHADER_STAGE_FRAGMENT_BIT,
            vk.VK_SHADER_STAGE_COMPUTE_BIT,
            vk.VK_SHADER_STAGE_TASK_BIT_EXT,
            vk.VK_SHADER_STAGE_MESH_BIT_EXT,
        };
        var handles: [allStages.len]vk.VkShaderEXT = .{null} ** 5;

        for (shaders) |shader| {
            const activeStageBit = vhF.getShaderBit(shader.stage);

            for (0..allStages.len) |i| {
                if (allStages[i] == activeStageBit) {
                    handles[i] = shader.handle;
                    break;
                }
            }
        }
        vkFn.vkCmdBindShadersEXT.?(self.handle, allStages.len, &allStages, &handles);
    }

    pub fn dispatch(self: *const Cmd, groupCountX: u32, groupCountY: u32, groupCountZ: u32) void {
        vk.vkCmdDispatch(self.handle, groupCountX, groupCountY, groupCountZ);
    }

    pub fn dispatchIndirect(self: *const Cmd, buffer: vk.VkBuffer, offset: u64) void {
        vk.vkCmdDispatchIndirect(self.handle, buffer, offset);
    }

    pub fn fillBuffer(self: *const Cmd, buffer: vk.VkBuffer, offset: u64, size: u64, data: u32) void {
        vk.vkCmdFillBuffer(self.handle, buffer, offset, size, data);
    }

    pub fn clearColorImage(self: *const Cmd, img: vk.VkImage, red: f32, green: f32, blue: f32, alpha: f32) void {
        const clearColor = vk.VkClearColorValue{ .float32 = .{ red, green, blue, alpha } };
        const subRange = vhF.createSubresourceRange(vk.VK_IMAGE_ASPECT_COLOR_BIT, 0, 1, 0, 1);
        vk.vkCmdClearColorImage(self.handle, img, vk.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, &clearColor, 1, &subRange);
    }

    pub fn clearDepthImage(self: *const Cmd, img: vk.VkImage, depth: f32, stencil: u32) void {
        const clearValues = vk.VkClearDepthStencilValue{ .depth = depth, .stencil = stencil };
        const subRange = vhF.createSubresourceRange(vk.VK_IMAGE_ASPECT_DEPTH_BIT, 0, 1, 0, 1);
        vk.vkCmdClearDepthStencilImage(self.handle, img, vk.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, &clearValues, 1, &subRange);
    }

    pub fn copyBuffer(self: *const Cmd, srcBuffer: vk.VkBuffer, transfer: BufTransfer, dstBuffer: vk.VkBuffer) void {
        const copy = vk.VkBufferCopy{ .srcOffset = transfer.srcOffset, .dstOffset = transfer.dstOffset, .size = transfer.size };
        vk.vkCmdCopyBuffer(self.handle, srcBuffer, dstBuffer, 1, &copy);
    }

    pub fn updateRenderState(self: *Cmd, new: RenderState) void {
        const cmd = self.handle;
        var stateChanges: u32 = 0;

        var cur: RenderState = undefined;
        var force = false;
        if (self.renderState) |renderState| cur = renderState else force = true;

        // Rasterization & Geometry
        if (force or cur.polygonMode != new.polygonMode) {
            vkFn.vkCmdSetPolygonModeEXT.?(cmd, @intFromEnum(new.polygonMode));
            stateChanges += 1;
        }
        if (force or cur.cullMode != new.cullMode) {
            vk.vkCmdSetCullMode(cmd, @intFromEnum(new.cullMode));
            stateChanges += 1;
        }
        if (force or cur.frontFace != new.frontFace) {
            vk.vkCmdSetFrontFace(cmd, @intFromEnum(new.frontFace));
            stateChanges += 1;
        }
        if (force or cur.topology != new.topology) {
            vk.vkCmdSetPrimitiveTopology(cmd, @intFromEnum(new.topology));
            stateChanges += 1;
        }

        if (force or cur.primitiveRestart != new.primitiveRestart) {
            vk.vkCmdSetPrimitiveRestartEnable(cmd, @intFromEnum(new.primitiveRestart));
            stateChanges += 1;
        }
        if (force or cur.rasterDiscard != new.rasterDiscard) {
            vk.vkCmdSetRasterizerDiscardEnable(cmd, @intFromEnum(new.rasterDiscard));
            stateChanges += 1;
        }
        if (force or cur.rasterSamples != new.rasterSamples) {
            vkFn.vkCmdSetRasterizationSamplesEXT.?(cmd, @intFromEnum(new.rasterSamples));
            stateChanges += 1;
        }

        const sampleMask: u32 = @intFromEnum(new.sample.sampleMask);
        if (force or !std.meta.eql(cur.sample, new.sample)) {
            vkFn.vkCmdSetSampleMaskEXT.?(cmd, @intFromEnum(new.sample.sampling), &sampleMask);
            stateChanges += 1;
        }

        // Depth & Stencil
        if (force or cur.depthBoundsTest != new.depthBoundsTest) {
            vk.vkCmdSetDepthBoundsTestEnable(cmd, @intFromEnum(new.depthBoundsTest));
            stateChanges += 1;
        }
        if (force or cur.depthBias != new.depthBias) {
            vk.vkCmdSetDepthBiasEnable(cmd, @intFromEnum(new.depthBias));
            stateChanges += 1;
        }
        if (force or cur.depthClamp != new.depthClamp) {
            vkFn.vkCmdSetDepthClampEnableEXT.?(cmd, @intFromEnum(new.depthClamp));
            stateChanges += 1;
        }

        if (force or cur.depthTest != new.depthTest) {
            vk.vkCmdSetDepthTestEnable(cmd, @intFromEnum(new.depthTest));
            stateChanges += 1;
        }
        if (force or cur.depthWrite != new.depthWrite) {
            vk.vkCmdSetDepthWriteEnable(cmd, @intFromEnum(new.depthWrite));
            stateChanges += 1;
        }
        if (force or cur.depthCompare != new.depthCompare) {
            vk.vkCmdSetDepthCompareOp(cmd, @intFromEnum(new.depthCompare));
            stateChanges += 1;
        }
        if (force or !std.meta.eql(cur.depthValues, new.depthValues)) {
            vk.vkCmdSetDepthBias(cmd, new.depthValues.constant, new.depthValues.clamp, new.depthValues.slope);
            stateChanges += 1;
        }

        if (force or cur.stencilTest != new.stencilTest) {
            vk.vkCmdSetStencilTestEnable(cmd, @intFromEnum(new.stencilTest));
            stateChanges += 1;
        }
        if (force or !std.meta.eql(cur.stencilOp, new.stencilOp)) {
            vk.vkCmdSetStencilOp(
                cmd,
                @intFromEnum(new.stencilOp.faceMask),
                @intFromEnum(new.stencilOp.failOp),
                @intFromEnum(new.stencilOp.passOp),
                @intFromEnum(new.stencilOp.depthFailOp),
                @intFromEnum(new.stencilOp.compareOp),
            );
            stateChanges += 1;
        }
        if (force or !std.meta.eql(cur.stencilCompare, new.stencilCompare)) {
            vk.vkCmdSetStencilCompareMask(cmd, @intFromEnum(new.stencilCompare.faceMask), new.stencilCompare.mask);
            stateChanges += 1;
        }
        if (force or !std.meta.eql(cur.stencilWrite, new.stencilWrite)) {
            vk.vkCmdSetStencilWriteMask(cmd, @intFromEnum(new.stencilWrite.faceMask), new.stencilWrite.mask);
            stateChanges += 1;
        }
        if (force or !std.meta.eql(cur.stencilReference, new.stencilReference)) {
            vk.vkCmdSetStencilReference(cmd, @intFromEnum(new.stencilReference.faceMask), new.stencilReference.mask);
            stateChanges += 1;
        }

        // Color & Blending
        const blendEnable = @intFromEnum(new.colorBlend);
        const colorBlendAttachments = [8]vk.VkBool32{ blendEnable, blendEnable, blendEnable, blendEnable, blendEnable, blendEnable, blendEnable, blendEnable };
        if (force or cur.colorBlend != new.colorBlend) {
            vkFn.vkCmdSetColorBlendEnableEXT.?(cmd, 0, 8, &colorBlendAttachments);
            stateChanges += 1;
        }

        const oldBlendEquation = vk.VkColorBlendEquationEXT{
            .srcColorBlendFactor = @intFromEnum(cur.colorBlendEquation.srcColor),
            .dstColorBlendFactor = @intFromEnum(cur.colorBlendEquation.dstColor),
            .colorBlendOp = @intFromEnum(cur.colorBlendEquation.colorOperation),
            .srcAlphaBlendFactor = @intFromEnum(cur.colorBlendEquation.srcAlpha),
            .dstAlphaBlendFactor = @intFromEnum(cur.colorBlendEquation.dstAlpha),
            .alphaBlendOp = @intFromEnum(cur.colorBlendEquation.alphaOperation),
        };

        const blendEquation = vk.VkColorBlendEquationEXT{
            .srcColorBlendFactor = @intFromEnum(new.colorBlendEquation.srcColor),
            .dstColorBlendFactor = @intFromEnum(new.colorBlendEquation.dstColor),
            .colorBlendOp = @intFromEnum(new.colorBlendEquation.colorOperation),
            .srcAlphaBlendFactor = @intFromEnum(new.colorBlendEquation.srcAlpha),
            .dstAlphaBlendFactor = @intFromEnum(new.colorBlendEquation.dstAlpha),
            .alphaBlendOp = @intFromEnum(new.colorBlendEquation.alphaOperation),
        };
        const equations = [8]vk.VkColorBlendEquationEXT{ blendEquation, blendEquation, blendEquation, blendEquation, blendEquation, blendEquation, blendEquation, blendEquation };
        if (force or !std.meta.eql(oldBlendEquation, blendEquation)) {
            vkFn.vkCmdSetColorBlendEquationEXT.?(cmd, 0, 8, &equations);
            stateChanges += 1;
        }

        const oldBlendConsts = [4]f32{ cur.blendConstants.red, cur.blendConstants.green, cur.blendConstants.blue, cur.blendConstants.alpha };
        const blendConsts = [4]f32{ new.blendConstants.red, new.blendConstants.green, new.blendConstants.blue, new.blendConstants.alpha };
        if (force or !std.meta.eql(oldBlendConsts, blendConsts)) {
            vk.vkCmdSetBlendConstants(cmd, &blendConsts);
            stateChanges += 1;
        }

        if (force or cur.colorWriteMask != new.colorWriteMask) {
            const colMask = @intFromEnum(new.colorWriteMask);
            const colWriteMasks = [8]vk.VkColorComponentFlags{ colMask, colMask, colMask, colMask, colMask, colMask, colMask, colMask };
            vkFn.vkCmdSetColorWriteMaskEXT.?(cmd, 0, 8, &colWriteMasks);
            stateChanges += 1;
        }

        if (force or cur.alphaToOne != new.alphaToOne) {
            vkFn.vkCmdSetAlphaToOneEnableEXT.?(cmd, @intFromEnum(new.alphaToOne));
            stateChanges += 1;
        }
        if (force or cur.alphaToCoverage != new.alphaToCoverage) {
            vkFn.vkCmdSetAlphaToCoverageEnableEXT.?(cmd, @intFromEnum(new.alphaToCoverage));
            stateChanges += 1;
        }

        if (force or cur.logicOp != new.logicOp) {
            vkFn.vkCmdSetLogicOpEnableEXT.?(cmd, @intFromEnum(new.logicOp));
            stateChanges += 1;
        }
        if (force or cur.logicOpType != new.logicOpType) {
            vkFn.vkCmdSetLogicOpEXT.?(cmd, @intFromEnum(new.logicOpType));
            stateChanges += 1;
        }

        // Advanced / Debug
        if (force or cur.lineWidth != new.lineWidth) {
            vk.vkCmdSetLineWidth(cmd, new.lineWidth);
            stateChanges += 1;
        }
        if (force or cur.conservativeRasterMode != new.conservativeRasterMode) {
            vkFn.vkCmdSetConservativeRasterizationModeEXT.?(cmd, @intFromEnum(new.conservativeRasterMode));
            stateChanges += 1;
        }

        const combinerOps = [2]vk.VkFragmentShadingRateCombinerOpKHR{ @intFromEnum(new.fragShadingRate.operation1), @intFromEnum(new.fragShadingRate.operation2) };
        const extent = vk.VkExtent2D{ .width = new.fragShadingRate.width, .height = new.fragShadingRate.height };
        if (force or !std.meta.eql(cur.fragShadingRate, new.fragShadingRate)) {
            vkFn.vkCmdSetFragmentShadingRateKHR.?(cmd, &extent, &combinerOps);
            stateChanges += 1;
        }

        self.stateChanges += stateChanges;
        self.renderState = new;
    }

    pub fn createSubmitInfo(self: *const Cmd) vk.VkCommandBufferSubmitInfo {
        return vk.VkCommandBufferSubmitInfo{ .sType = vk.VK_STRUCTURE_TYPE_COMMAND_BUFFER_SUBMIT_INFO, .commandBuffer = self.handle };
    }
};

fn createSubresourceLayers(mask: u32, mipLevel: u32, arrayLayer: u32, layerCount: u32) vk.VkImageSubresourceLayers {
    return vk.VkImageSubresourceLayers{ .aspectMask = mask, .mipLevel = mipLevel, .baseArrayLayer = arrayLayer, .layerCount = layerCount };
}

fn calculateBlitOffsets(srcExtent: vk.VkExtent3D, dstExtent: vk.VkExtent3D, dstOffset: vk.VkOffset3D, stretch: bool) struct { srcOffsets: [2]vk.VkOffset3D, dstOffsets: [2]vk.VkOffset3D } {
    var srcOffsets: [2]vk.VkOffset3D = undefined;
    var dstOffsets: [2]vk.VkOffset3D = undefined;

    if (stretch == true) {
        // Stretch: Source is full image, Dest is full window
        srcOffsets[0] = .{ .x = 0, .y = 0, .z = 0 };
        srcOffsets[1] = .{ .x = @intCast(srcExtent.width), .y = @intCast(srcExtent.height), .z = 1 };
        dstOffsets[0] = .{ .x = dstOffset.x, .y = dstOffset.y, .z = 0 };
        const winW: i32 = @intCast(dstExtent.width);
        const winH: i32 = @intCast(dstExtent.height);
        dstOffsets[1] = .{ .x = winW + dstOffset.x, .y = winH + dstOffset.y, .z = 1 };
    } else {
        // No Stretch (Center / Crop)
        const srcW: i32 = @intCast(srcExtent.width);
        const srcH: i32 = @intCast(srcExtent.height);
        const winW: i32 = @intCast(dstExtent.width);
        const winH: i32 = @intCast(dstExtent.height);
        // Determine the size of the region to copy (smaller of the two dimensions)
        const blitW = @min(srcW, winW);
        const blitH = @min(srcH, winH);

        // Center the region on the SOURCE
        // If Source < Window, this is 0. If Source > Window, this crops the center.
        const srcX = @divFloor(srcW - blitW, 2);
        const srcY = @divFloor(srcH - blitH, 2);
        srcOffsets[0] = .{ .x = srcX, .y = srcY, .z = 0 };
        srcOffsets[1] = .{ .x = srcX + blitW, .y = srcY + blitH, .z = 1 };

        // Center the region on the DESTINATION
        // If Window > Source, this centers the image on screen. If Window < Source, this is 0.
        const dstX = @divFloor(winW - blitW, 2);
        const dstY = @divFloor(winH - blitH, 2);
        dstOffsets[0] = .{ .x = dstX + dstOffset.x, .y = dstY + dstOffset.y, .z = 0 };

        dstOffsets[1] = .{ .x = dstX + blitW + dstOffset.x, .y = dstY + blitH + dstOffset.y, .z = 1 };
    }
    return .{ .srcOffsets = srcOffsets, .dstOffsets = dstOffsets };
}
