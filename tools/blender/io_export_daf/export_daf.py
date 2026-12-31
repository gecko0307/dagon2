import re
import sys
import hashlib
import tempfile
from pathlib import Path
from typing import Iterable, List, Optional, Sequence, Tuple
from mathutils import Matrix, Quaternion

import bpy
import numpy as np
from bpy_extras.io_utils import ExportHelper
from bpy.props import StringProperty, BoolProperty
from bpy.types import Operator
from mathutils import Quaternion

from .daf import (
    DAFAsset,
    DAFEntity,
    DAFMesh,
    DAFMaterial,
    DAFTexture,
    DAFTextureSemantic,
    BlendMode,
)


_BASIS_MATRIX = Matrix((
    (1.0,  0.0,  0.0),
    (0.0,  0.0,  1.0),
    (0.0, -1.0,  0.0),
))

_BASIS_MATRIX_INV = _BASIS_MATRIX.inverted()


def _transform_position(pos: Tuple[float, float, float]) -> Tuple[float, float, float]:
    x, y, z = pos
    return (x, z, -y)

def _transform_scale(scale):
    x, y, z = scale
    return (x, z, y)

def _transform_vector(vec: Tuple[float, float, float]) -> Tuple[float, float, float]:
    x, y, z = vec
    return (x, z, -y)

def _transform_quaternion(quat: Quaternion) -> Quaternion:
    rot_matrix = quat.to_matrix()
    converted = (
        _BASIS_MATRIX @
        rot_matrix @
        _BASIS_MATRIX_INV
    )
    return converted.to_quaternion()


def _get_object_quaternion(obj: bpy.types.Object) -> Quaternion:
    if obj.rotation_mode == 'QUATERNION':
        return obj.rotation_quaternion.copy()
    if obj.rotation_mode == 'AXIS_ANGLE':
        angle, x, y, z = obj.rotation_axis_angle
        return Quaternion((x, y, z), angle)
    return obj.rotation_euler.to_quaternion()


def _get_object_classes(obj: bpy.types.Object) -> List[str]:
    raw = obj.get('daf_classes')
    if isinstance(raw, (list, tuple)):
        return [str(item) for item in raw if item is not None]
    if raw is not None:
        return [str(raw)]
    return []

def _read(collection, attr, dtype, width=1):
    """Reads an attribute of a whole Blender collection in a single call."""
    data = np.empty(len(collection) * width, dtype=dtype)
    collection.foreach_get(attr, data)
    return data.reshape(-1, width) if width > 1 else data


def _build_mesh_from_object(
    obj: bpy.types.Object,
    mesh: bpy.types.Mesh,
    material_map: dict[bpy.types.Material, int]
) -> DAFMesh:

    mesh.calc_loop_triangles()

    # One entry per triangle corner
    corners = _read(mesh.loop_triangles, "loops", np.int32, 3).ravel()
    vertex_of_corner = _read(mesh.loops, "vertex_index", np.int32)[corners]

    # Columns: position (3), normal (3), UV (2)
    data = np.zeros((len(corners), 8), dtype=np.float64)

    co = _read(mesh.vertices, "co", np.float32, 3)[vertex_of_corner]
    data[:, 0] = co[:, 0]
    data[:, 1] = co[:, 2]
    data[:, 2] = -co[:, 1]
    del co

    normal = _read(mesh.corner_normals, "vector", np.float32, 3)[corners]
    data[:, 3] = normal[:, 0]
    data[:, 4] = normal[:, 2]
    data[:, 5] = -normal[:, 1]
    del normal

    if mesh.uv_layers.active:
        uv = _read(mesh.uv_layers.active.uv, "vector", np.float32, 2)[corners]
        data[:, 6] = uv[:, 0]
        data[:, 7] = 1.0 - uv[:, 1].astype(np.float64)
        del uv

    # Weld identical corners. Quantize slightly to avoid floating point noise,
    # adding 0.0 turns -0.0 into 0.0 so that both compare equal.
    keys = np.ascontiguousarray(np.round(data, 6) + 0.0)
    keys = keys.view(np.dtype((np.void, keys.itemsize * 8))).ravel()
    _, first, inverse = np.unique(keys, return_index=True, return_inverse=True)
    del keys

    # np.unique sorts the keys, restore the order of first appearance
    order = np.argsort(first)
    rank = np.empty_like(order)
    rank[order] = np.arange(len(order))
    triangles = rank[inverse.ravel()].reshape(-1, 3)
    unique = data[first[order]]

    # Material slot index -> DAF material index, the last entry is "no material"
    slot_materials = np.array(
        [material_map.get(slot.material, -1) for slot in obj.material_slots] + [-1],
        dtype=np.int32,
    )
    polygon_slot = _read(mesh.polygons, "material_index", np.int32)
    polygon_slot = np.minimum(polygon_slot, len(obj.material_slots))
    triangle_polygon = _read(mesh.loop_triangles, "polygon_index", np.int32)
    face_materials = slot_materials[polygon_slot[triangle_polygon]]

    return DAFMesh(
        name=obj.name,
        vertices=unique[:, 0:3].astype("<f4"),
        normals=unique[:, 3:6].astype("<f4"),
        texcoords=unique[:, 6:8].astype("<f4"),
        triangles=triangles.astype("<u4"),
        classes=_get_object_classes(obj),
        flags=0,
        face_materials=face_materials,
    )

def _build_entity_from_object(
    index_map: dict[bpy.types.Object, int],
    mesh_index_map: dict[bpy.types.Object, int],
    obj: bpy.types.Object) -> DAFEntity:
    
    rotation = _transform_quaternion(_get_object_quaternion(obj))
    position = _transform_position((obj.location.x, obj.location.y, obj.location.z))
    scale = _transform_scale((obj.scale.x, obj.scale.y, obj.scale.z))
    parent_index = -1
    if obj.parent in index_map:
        parent_index = index_map[obj.parent]
    mesh_index= -1
    if obj.type == 'MESH':
        mesh_index = mesh_index_map[obj]
    
    return DAFEntity(
        name=obj.name,
        class_names=_get_object_classes(obj),
        flags=0,
        parent=parent_index,
        position=position,
        rotation=(rotation.x, rotation.y, rotation.z, rotation.w),
        scale=scale,
        mesh=mesh_index,
        pose_table=-1,
        user_data=[],
    )

def _find_principled_bsdf(material: bpy.types.Material):
    if not material.use_nodes:
        return None

    for node in material.node_tree.nodes:
        if node.type == 'BSDF_PRINCIPLED':
            return node

    return None

def linear_to_gamma22(rgba_tuple):
    r, g, b, a = rgba_tuple
    r_gamma = max(0.0, r) ** (1.0 / 2.2)
    g_gamma = max(0.0, g) ** (1.0 / 2.2)
    b_gamma = max(0.0, b) ** (1.0 / 2.2)
    return (r_gamma, g_gamma, b_gamma, a)

def _find_image_texture_node(socket):
    if socket is None or not socket.is_linked:
        return None

    for link in socket.links:
        node = link.from_node

        if node.type == 'TEX_IMAGE':
            return node

        # Normal Map node passthrough
        if node.type == 'NORMAL_MAP':
            return _find_image_texture_node(node.inputs.get("Color"))

        # Separate RGB / reroutes / etc
        for input_socket in node.inputs:
            tex = _find_image_texture_node(input_socket)
            if tex:
                return tex

    return None

def _get_image_from_socket(socket):
    tex_node = _find_image_texture_node(socket)

    if tex_node is None:
        return None

    return tex_node.image

# Image formats Dagon can load that can be recognized by their first bytes
def _detect_extension(data):
    if data.startswith(b"\x89PNG"):
        return ".png"
    if data.startswith(b"\xff\xd8\xff"):
        return ".jpg"
    if data.startswith(b"BM"):
        return ".bmp"
    if data.startswith(b"RIFF") and data[8:12] == b"WEBP":
        return ".webp"
    if data.startswith((b"II*\x00", b"MM\x00*")):
        return ".tif"
    if data.startswith(b"DDS "):
        return ".dds"
    if data.startswith((b"#?RADIANCE", b"#?RGBE")):
        return ".hdr"
    if data[4:12] in (b"ftypavif", b"ftypavis"):
        return ".avif"
    return None

_IMAGE_EXTENSIONS = {
    ".png", ".jpg", ".jpeg", ".bmp", ".tga", ".hdr", ".webp", ".avif",
    ".tif", ".tiff", ".dds", ".svg", ".exr", ".gif", ".psd",
}

def _safe_filename(name):
    return re.sub(r'[<>:"/\\|?*\x00-\x1f]', "_", name)

def _source_path(image):
    """Absolute path of the image's file on disk, or None."""
    if image.source != 'FILE' or not image.filepath:
        return None
    path = Path(bpy.path.abspath(image.filepath, library=image.library))
    return path.resolve() if path.is_file() else None

def _encode_png(image):
    """
    Encodes the image as it is in Blender's memory. Doesn't change
    the image's path, format or unsaved state.
    """
    file_format = image.file_format
    with tempfile.TemporaryDirectory() as temp_dir:
        path = Path(temp_dir) / "image.png"
        try:
            image.file_format = 'PNG'
            image.save(filepath=str(path), save_copy=True)
        finally:
            image.file_format = file_format
        return path.read_bytes()

def _image_data(image):
    """Returns (file contents, extension) of the texture to export."""
    # Unsaved edits (e.g. texture painting) exist only in memory
    if not image.is_dirty:
        data = None
        suffix = Path(image.filepath).suffix.lower()

        if image.packed_file:
            data = image.packed_file.data
        else:
            source = _source_path(image)
            if source:
                data = source.read_bytes()

        if data is not None:
            extension = _detect_extension(data)
            if extension == ".jpg" and suffix == ".jpeg":
                extension = suffix
            # These formats have no reliable signature
            if extension is None and suffix in (".tga", ".svg"):
                extension = suffix
            if extension:
                return data, extension

    # Generated, edited, or in a format that Dagon can't load
    return _encode_png(image), ".png"

class _TextureWriter:
    """Writes the textures of one export, giving each one its own file name."""

    def __init__(self, export_dir):
        self.export_dir = Path(export_dir).resolve()
        self.export_dir.mkdir(parents=True, exist_ok=True)
        self.taken = set()  # lowercase, as some file systems ignore case
        self.saved = {}     # image -> file name

        # Source images that live in the export folder must not be overwritten
        self.sources = set()
        for image in bpy.data.images:
            path = _source_path(image)
            if path and path.parent == self.export_dir:
                self.sources.add(path.name.lower())

    def write(self, stem, extension, data):
        stem = _safe_filename(stem)
        number = 1
        while True:
            filename = f"{stem}{extension}" if number == 1 else f"{stem}_{number}{extension}"
            number += 1
            if filename.lower() in self.taken:
                continue
            path = self.export_dir / filename
            unchanged = path.is_file() and path.read_bytes() == data
            if unchanged or filename.lower() not in self.sources:
                break

        if not unchanged:
            path.write_bytes(data)
        self.taken.add(filename.lower())
        return filename

    def save_image(self, image):
        # Different image datablocks may use the same file
        source = None if image.is_dirty or image.packed_file else _source_path(image)
        key = source or image

        if key not in self.saved:
            stem = image.name
            if Path(stem).suffix.lower() in _IMAGE_EXTENSIONS:
                stem = Path(stem).stem
            data, extension = _image_data(image)
            self.saved[key] = self.write(stem, extension, data)

        return self.saved[key]

def _add_texture(texture_map, asset, filename, semantic):
    key = (filename, semantic)

    if key not in texture_map:
        texture_map[key] = len(asset.textures)
        asset.add_texture(DAFTexture(filename=filename, semantic=semantic))

    return texture_map[key]

def _get_texture_index(texture_map, asset, image, semantic, writer):
    if image is None:
        return -1

    return _add_texture(texture_map, asset, writer.save_image(image), semantic)

def _make_packed_texture_name(material_name, roughness_image, metallic_image):
    roughness_name = (roughness_image.name if roughness_image else "constR")
    metallic_name = (metallic_image.name if metallic_image else "constM")
    source = f"{material_name}_{roughness_name}_{metallic_name}"
    digest = hashlib.md5(
        source.encode("utf-8")
    ).hexdigest()[:8]
    safe_name = material_name.replace(" ", "_")
    return f"{safe_name}_rm_{digest}"

def _read_red_channel(image, width, height):
    """
    Returns the red channel of the image as a (height, width) float32 array,
    resampled (nearest) if the image has a different size.
    """
    # Pick up changes made to the file since Blender has loaded it
    if image.has_data and not image.is_dirty and not image.packed_file and _source_path(image):
        image.reload()

    was_loaded = image.has_data
    source_width, source_height = image.size
    pixels = np.empty(source_width * source_height * image.channels, dtype=np.float32)
    image.pixels.foreach_get(pixels)
    red = pixels[::image.channels].reshape(source_height, source_width).copy()

    # Release the pixel cache if we were the ones who filled it
    if not was_loaded and not image.is_dirty:
        image.buffers_free()

    if (source_width, source_height) != (width, height):
        rows = np.arange(height) * source_height // height
        columns = np.arange(width) * source_width // width
        red = red[rows[:, None], columns]

    return red

def _build_packed_roughness_metallic_texture(
    material,
    roughness_image,
    roughness_constant,
    metallic_image,
    metallic_constant,
    writer
):
    """Writes the packed texture and returns its file name."""

    size_source = roughness_image or metallic_image
    width, height = size_source.size

    packed = np.ones((height, width, 4), dtype=np.float32)
    packed[:, :, 1] = (roughness_constant if roughness_image is None
                       else _read_red_channel(roughness_image, width, height))
    packed[:, :, 2] = (metallic_constant if metallic_image is None
                       else _read_red_channel(metallic_image, width, height))

    name = _make_packed_texture_name(material.name, roughness_image, metallic_image)
    image = bpy.data.images.new(name, width=width, height=height, alpha=True)
    try:
        image.pixels.foreach_set(packed.ravel())
        data = _encode_png(image)
    finally:
        # Don't keep a temporary image in the user's .blend
        bpy.data.images.remove(image)

    return writer.write(name, ".png", data)

def _get_normal_texture_from_principled(principled):
    normal_input = principled.inputs["Normal"]
    if not normal_input.is_linked:
        return None
    
    link = normal_input.links[0]
    node = link.from_node

    # CASE 1: Normal Map node
    if node.type == 'NORMAL_MAP':
        tex_input = node.inputs["Color"]
        return _get_image_from_socket(tex_input)

    # CASE 2: Bump node
    #if node.type == 'BUMP':
    #    tex_input = node.inputs["Height"]
    #    return _get_image_from_socket(tex_input)

    return None

def _build_material_from_blender_material(material: bpy.types.Material, asset, texture_map, writer) -> DAFMaterial:
    base_color = (1.0, 1.0, 1.0, 1.0)
    base_color_texture = -1
    normal_texture = -1
    height_texture = -1
    roughness = 0.5
    metallic = 0.0
    roughness_image = None
    roughness_metallic_image = None
    roughness_metallic_texture = -1
    emission_color = (0.0, 0.0, 0.0, 1.0)
    emission_texture = -1
    emission_energy = 0.0
    opacity = 1.0
    alpha_clip = 0.5
    blend_mode = BlendMode.Opaque
    principled = _find_principled_bsdf(material)
    
    if principled is not None:
        base_color_input = principled.inputs["Base Color"]
        base_color_image = _get_image_from_socket(base_color_input)
        if base_color_image:
            base_color_texture = _get_texture_index(texture_map, asset, base_color_image, DAFTextureSemantic.BaseColor, writer)
        else:
            base_color = linear_to_gamma22(tuple(base_color_input.default_value))
        
        normal_image = _get_normal_texture_from_principled(principled)
        if normal_image is not None:
            normal_texture = _get_texture_index(texture_map, asset, normal_image, DAFTextureSemantic.Normal, writer)
        
        roughness_input = principled.inputs["Roughness"]
        if roughness_input.is_linked:
            linked_node = roughness_input.links[0].from_node
            if linked_node.bl_idname == 'ShaderNodeSeparateColor':
                color_input = linked_node.inputs['Color']
                if color_input.is_linked:
                    texture_node = color_input.links[0].from_node
                    if texture_node.bl_idname == 'ShaderNodeTexImage':
                        roughness_metallic_image = texture_node.image
            else:
                roughness_image = _get_image_from_socket(roughness_input)
        else:
            roughness = roughness_input.default_value
        
        metallic_input = principled.inputs["Metallic"]
        metallic_image = _get_image_from_socket(metallic_input)
        if metallic_image is None:
            metallic = metallic_input.default_value
        
        if roughness_metallic_image is None and (roughness_image is not None or metallic_image is not None):
            filename = _build_packed_roughness_metallic_texture(material, roughness_image, roughness, metallic_image, metallic, writer)
            roughness_metallic_texture = _add_texture(texture_map, asset, filename, DAFTextureSemantic.RoughnessMetallic)
        else:
            roughness_metallic_texture = _get_texture_index(texture_map, asset, roughness_metallic_image, DAFTextureSemantic.RoughnessMetallic, writer)
        
        emission_input = principled.inputs["Emission Color"]
        emission_image = _get_image_from_socket(emission_input)
        if emission_image:
            emission_texture = _get_texture_index(texture_map, asset, emission_image, DAFTextureSemantic.Emission, writer)
            emission_color = (1.0, 1.0, 1.0, 1.0)
        else:
            emission_color = linear_to_gamma22(tuple(emission_input.default_value))
        
        emission_energy = principled.inputs["Emission Strength"].default_value
        opacity = principled.inputs["Alpha"].default_value
        
        # TODO: check Alpha input and set blend_mode = BlendMode.Transparent if not 1.0
        # TODO: support alpha clipping ("Greater than" node in Alpha input)

    return DAFMaterial(
        name=material.name,
        baseColor=base_color,
        roughness=roughness,
        metallic=metallic,
        emissionColor=emission_color,
        emissionEnergy=emission_energy,
        opacity=opacity,
        alphaClipThreshold=alpha_clip,
        blendMode=int(blend_mode),
        baseColorTexture=base_color_texture,
        normalTexture=normal_texture,
        heightTexture=height_texture,
        roughnessMetallicTexture=roughness_metallic_texture,
        emissionTexture=emission_texture
    )

class EXPORT_SCENE_OT_dagon_daf(Operator, ExportHelper):
    bl_idname = "export_scene.dagon_daf"
    bl_label = "Export DAF"
    bl_options = {'REGISTER'}

    filename_ext: StringProperty(
        default=".daf",
        options={'HIDDEN'},
    )

    filter_glob: StringProperty(
        default="*.daf",
        options={'HIDDEN'},
    )

    export_selected_only: BoolProperty(
        name="Selected Objects",
        description="Export only selected objects",
        default=False,
    )

    def _export_steps(self, context):
        """
        Does the export as a generator. It yields (progress, description) before
        each heavy step, so that Blender can redraw between the steps.
        """
        writer = _TextureWriter(Path(self.filepath).parent)
        objects = list(context.selected_objects if self.export_selected_only else context.scene.objects)
        material_map: dict[bpy.types.Material, int] = {}
        texture_map = {}

        used_materials = []
        for obj in objects:
            for slot in obj.material_slots:
                material = slot.material
                if material is None:
                    continue
                if material not in material_map:
                    material_map[material] = len(used_materials)
                    used_materials.append(material)

        asset = DAFAsset()

        mesh_objects = [obj for obj in objects if obj.type == 'MESH']
        total = len(mesh_objects) + len(used_materials) + 1
        done = 0

        mesh_index_map = {}
        for obj in mesh_objects:
            yield done / total, f"Mesh: {obj.name}"
            done += 1
            obj_eval = obj.evaluated_get(context.evaluated_depsgraph_get())
            mesh = obj_eval.to_mesh()
            if mesh is None:
                continue
            try:
                mesh_index_map[obj] = len(asset.meshes)
                asset.add_mesh(_build_mesh_from_object(obj, mesh, material_map))
            finally:
                obj_eval.to_mesh_clear()

        index_map = {obj: i for i, obj in enumerate(objects)}
        for obj in objects:
            asset.add_entity(_build_entity_from_object(index_map, mesh_index_map, obj))

        for material in used_materials:
            yield done / total, f"Material: {material.name}"
            done += 1
            asset.add_material(_build_material_from_blender_material(material, asset, texture_map, writer))

        yield done / total, "Writing file"
        asset.write(self.filepath)

    def execute(self, context):
        objects = context.selected_objects if self.export_selected_only else context.scene.objects
        if not objects:
            self.report({'WARNING'}, "No objects found to export.")
            return {'CANCELLED'}

        self._steps = self._export_steps(context)
        self._timer = None

        # Without a window (command line export) just run all steps at once
        if bpy.app.background or context.window is None:
            try:
                for _ in self._steps:
                    pass
            except Exception as exc:
                return self._fail(exc)
            self.report({'INFO'}, f"Export complete: {self.filepath}")
            return {'FINISHED'}

        wm = context.window_manager
        wm.progress_begin(0, 100)
        self._timer = wm.event_timer_add(0.05, window=context.window)
        wm.modal_handler_add(self)
        return {'RUNNING_MODAL'}

    def modal(self, context, event):
        if event.type == 'ESC':
            self._steps.close()
            self._finish(context)
            self.report({'WARNING'}, "DAF export cancelled.")
            return {'CANCELLED'}

        # Swallow other events, so the scene can't be edited mid-export
        if event.type != 'TIMER':
            return {'RUNNING_MODAL'}

        try:
            progress, description = next(self._steps)
        except StopIteration:
            self._finish(context)
            self.report({'INFO'}, f"Export complete: {self.filepath}")
            return {'FINISHED'}
        except Exception as exc:
            self._finish(context)
            return self._fail(exc)

        context.window_manager.progress_update(int(progress * 100))
        context.workspace.status_text_set(f"Exporting DAF ({progress:.0%}) {description}. Esc to cancel")
        return {'RUNNING_MODAL'}

    def cancel(self, context):
        # Called by Blender if it has to abort the operator (e.g. on quit)
        self._steps.close()
        self._finish(context)

    def _finish(self, context):
        wm = context.window_manager
        wm.event_timer_remove(self._timer)
        wm.progress_end()
        context.workspace.status_text_set(None)

    def _fail(self, exc):
        import traceback
        traceback.print_exception(exc)
        self.report({'ERROR'}, f"DAF export failed: {exc}")
        return {'CANCELLED'}


def menu_func_export(self, context):
    self.layout.operator(EXPORT_SCENE_OT_dagon_daf.bl_idname, text="Dagon 2.0 Asset (.daf)")


def register():
    bpy.utils.register_class(EXPORT_SCENE_OT_dagon_daf)
    bpy.types.TOPBAR_MT_file_export.append(menu_func_export)


def unregister():
    bpy.utils.unregister_class(EXPORT_SCENE_OT_dagon_daf)
    bpy.types.TOPBAR_MT_file_export.remove(menu_func_export)
