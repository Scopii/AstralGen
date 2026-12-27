const UnionList = @import("../.structures/UnionList.zig").UnionList;
const FixedList = @import("../.structures/FixedList.zig").FixedList;
const TexDesc = @import("../render/types/res/Texture.zig").TexDesc;
const BufDesc = @import("../render/types/res/Buffer.zig").BufDesc;
const TexPassId = @import("../.configs/idConfig.zig").TexPassId;
const BufPassId = @import("../.configs/idConfig.zig").BufPassId;
const BufPresetId = @import("../.configs/idConfig.zig").BufPresetId;
const TexPresetId = @import("../.configs/idConfig.zig").TexPresetId;
const String = @import("../globalHelper.zig").String;
const vk = @import("../.modules/vk.zig").c;
const std = @import("std");

pub const PresetRegistryQueue = UnionList(PresetRegistryEvent, 64);

pub const PresetRegistryEvent = union(enum) {
    createBufPreset: struct { name: String(30, ""), bufDesc: BufDesc },
    deleteBufPreset: struct { id: BufPresetId },
    createTexPreset: struct { name: String(30, ""), texDesc: TexDesc },
    deleteTexPreset: struct { id: TexPresetId },
};
