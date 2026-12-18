const ShaderSlot = @import("../shader/ShaderDef.zig").ShaderSlot;
const ShaderDef = @import("../shader/ShaderDef.zig").ShaderDef;

// Shader Compilation
pub const SHADER_ENSURE_FILE = true;
pub const SHADER_HOTLOAD = true;
pub const SHADER_LAUNCH_COMPILE_ALL = false;
pub const SHADER_COMPILE_FIRST_USE = false;
pub const SHADER_MAX = 64;

// Paths
pub const ROOT_PATH: []const u8 = "../..";
pub const SHADER_PATH: []const u8 = "src/.assets/passes";
pub const GENERATED_SHADER_SUBDIR: []const u8 = ".generated";
pub const SPRV_PATH: []const u8 = "zig-out/shaders";

// Shaders
pub const quantComp = ShaderDef.init(.comp, "quant/comp.slang", "quantComp.spv");
pub const quantGrid = ShaderDef.init(.meshNoTask, "quant/mesh.slang", "quantMesh.spv");
pub const quantPlane = ShaderDef.init(.meshNoTask, "quant/mesh2.slang", "quantMesh2.spv");
pub const frustumMesh = ShaderDef.init(.meshNoTask, "quant/frustumMesh.slang", "frustumMesh.spv");
pub const quantFrag = ShaderDef.init(.frag, "quant/frag.slang", "quantFrag.spv");
pub const editorGridMesh = ShaderDef.init(.meshNoTask, "editorGrid/mesh.slang", "editorGridMesh.spv");
pub const editorGridFrag = ShaderDef.init(.frag, "editorGrid/frag.slang", "editorGridFrag.spv");
pub const compRayMarch = ShaderDef.init(.comp, "compTest/comp.slang", "t1Comp.spv");
pub const depthViewComp = ShaderDef.init(.comp, "depthView/reverseZcomp.slang", "depthViewComp.spv");

// Built-in renderer shaders (use dedicated inline push constants)
pub const imguiVert = ShaderDef.init(.vert, "Imgui/vertex.slang", "imguiVertex.spv");
pub const imguiFrag = ShaderDef.init(.frag, "Imgui/frag.slang", "imguiFrag.spv");

pub const compositeVert = ShaderDef.init(.vert, "composite/vert.slang", "compositeVert.spv");
pub const compositeFrag = ShaderDef.init(.frag, "composite/frag.slang", "compositeFrag.spv");
