# 森林大關（levels/forest）的場景模型（本組自製）：
#   木屋 cabin：狼外婆的家。門朝 +Z，尺寸跟 forest_world.gd 的 house_half_x（3.0）、house_half_z（2.55）、door_half（1.2）對齊
#   小紅帽 red_hood
#   樹：針葉樹 pine_a（大）／pine_b（小）／pine_c（細高）、闊葉樹 round_a／round_b
#   地面：灌木 bush_a（有莓果）／bush_b、蕨類 fern、蘑菇 mushroom_red／mushroom_brown、苔蘚石 rock_moss_a／rock_moss_b、
#         大石頭 rock_big、小石子 pebbles、野花 flowers_white／flowers_yellow／flowers_purple、樹墩 stump、原木 log
#   池塘：蘆葦 reeds、睡蓮葉 lily_pad、睡蓮花 lily_flower
#
#   Blender --background --factory-startup --python build_forest_props.py -- <輸出資料夾> [只做哪幾個，逗號分隔]
#
# 顏色都畫在頂點色（Col）上：一個模型只有一兩種材質（solid 一般、glow 窗子和燈籠會發光），
# Godot 那邊用 levels/forest/shaders/forest_prop.gdshader 讀頂點色、上卡通光影，一個模型只要一兩次繪製。
# Blender 是 Z 向上；匯出時轉成 Y 向上（Blender 的 -Y = Godot 的 +Z = 模型的正面）。
import bpy, bmesh, sys, math, random
from mathutils import Vector, Matrix, noise

argv = sys.argv[sys.argv.index("--") + 1:]
outdir = argv[0]
only = set(argv[1].split(",")) if len(argv) > 1 and argv[1] else None


# ---------------------------------------------------------------- 小工具

def clear():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for c in (bpy.data.meshes, bpy.data.materials):
        for x in list(c):
            c.remove(x)


def mat(name):
    """頂點色接到底色（glow 也接到發光），glTF 匯出時才會帶著頂點色"""
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    p = nt.nodes["Principled BSDF"]
    vc = nt.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    nt.links.new(vc.outputs["Color"], p.inputs["Base Color"])
    p.inputs["Roughness"].default_value = 1.0
    if name.startswith("glow"):
        nt.links.new(vc.outputs["Color"], p.inputs["Emission Color"])
        p.inputs["Emission Strength"].default_value = 1.0
    return m


def T(x, y, z):
    return Matrix.Translation((x, y, z))


def R(axis, ang):
    return Matrix.Rotation(ang, 4, axis)


def S(x, y=None, z=None):
    if y is None:
        y = z = x
    return Matrix.Diagonal((x, y, z, 1.0))


def cl(v):
    return max(0.0, min(1.0, v))


def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def mk(bm, name="part", smooth=False):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    for p in me.polygons:
        p.use_smooth = smooth
    return o


def paint(o, col, mat_name="solid", jitter=0.0, seed=0, fn=None):
    """上頂點色。col 是 sRGB；fn(co, normal) 回傳顏色（逐頂點）；jitter 讓每一面亮一點暗一點"""
    me = o.data
    attr = me.color_attributes.get("Col") or me.color_attributes.new("Col", 'BYTE_COLOR', 'CORNER')
    rnd = random.Random(seed)
    for p in me.polygons:
        f = 1.0 + (rnd.uniform(-jitter, jitter) if jitter else 0.0)
        for li in p.loop_indices:
            c = fn(me.vertices[me.loops[li].vertex_index].co, p.normal) if fn else col
            attr.data[li].color_srgb = (cl(c[0] * f), cl(c[1] * f), cl(c[2] * f), 1.0)
    me.materials.clear()
    me.materials.append(mat(mat_name))
    return o


def part(build, col, mat_name="solid", smooth=False, jitter=0.0, seed=0, fn=None):
    bm = bmesh.new()
    build(bm)
    o = mk(bm, "part", smooth)
    return paint(o, col, mat_name, jitter, seed, fn)


def cyl(r1, r2, h, seg, M, caps=True):
    """圓柱（底面在 z=0、往 +Z 長 h），再套 M"""
    def b(bm):
        bmesh.ops.create_cone(bm, cap_ends=caps, cap_tris=False, segments=seg, radius1=r1, radius2=r2, depth=h,
                              matrix=M @ T(0, 0, h * 0.5))
    return b


def box(sx, sy, sz, M):
    def b(bm):
        bmesh.ops.create_cube(bm, size=1.0, matrix=M @ S(sx, sy, sz))
    return b


def ico(r, sub, M):
    def b(bm):
        bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=r, matrix=M)
    return b


def uvs(r, u, v, M):
    def b(bm):
        bmesh.ops.create_uvsphere(bm, u_segments=u, v_segments=v, radius=r, matrix=M)
    return b


def lathe(profile, seg, M=Matrix.Identity(4), a0=0.0, a1=math.tau):
    """把 (半徑, 高度) 的輪廓繞 Z 軸轉一圈（a0~a1，0 = 正面 -Y）。半徑 0 的點只放一個頂點"""
    def b(bm):
        full = abs((a1 - a0) - math.tau) < 1e-6
        n_ang = seg if full else seg + 1
        shared = {}
        rings = []
        for k in range(n_ang):
            th = a0 + (a1 - a0) * k / seg
            ring = []
            for i, (r, z) in enumerate(profile):
                if r < 1e-6:
                    if i not in shared:
                        shared[i] = bm.verts.new((0.0, 0.0, z))
                    ring.append(shared[i])
                else:
                    ring.append(bm.verts.new((r * math.sin(th), -r * math.cos(th), z)))
            rings.append(ring)
        for k in range(seg):
            k2 = (k + 1) % n_ang if full else k + 1
            for i in range(len(profile) - 1):
                vs = [rings[k][i], rings[k2][i], rings[k2][i + 1], rings[k][i + 1]]
                u = []
                for v in vs:
                    if v not in u:
                        u.append(v)
                if len(u) >= 3:
                    try:
                        bm.faces.new(u)
                    except ValueError:
                        pass
        bmesh.ops.transform(bm, matrix=M, verts=bm.verts)
    return b


def ribbon(pts, widths, side):
    """沿著一串點拉出一條扁帶子（葉子、蘆葦）：side 是帶子寬度的方向"""
    def b(bm):
        prev = None
        for i, p in enumerate(pts):
            w = widths[i]
            if w < 1e-6:
                cur = [bm.verts.new(p)]
            else:
                cur = [bm.verts.new(p - side * w), bm.verts.new(p + side * w)]
            if prev:
                u = prev + cur[::-1]
                if len(u) >= 3:
                    bm.faces.new(u)
            prev = cur
    return b


def join(objs, name):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = name
    o.data.name = name
    return o


def active(o):
    bpy.ops.object.select_all(action='DESELECT')
    o.select_set(True)
    bpy.context.view_layer.objects.active = o


def apply_mod(o, m):
    active(o)
    bpy.ops.object.modifier_apply(modifier=m.name)


def remesh(o, voxel):
    m = o.modifiers.new("rm", 'REMESH')
    m.mode = 'VOXEL'
    m.voxel_size = voxel
    apply_mod(o, m)


def smooth_mod(o, it, f=0.6):
    m = o.modifiers.new("sm", 'SMOOTH')
    m.iterations = it
    m.factor = f
    apply_mod(o, m)


def decimate(o, ratio):
    m = o.modifiers.new("dc", 'DECIMATE')
    m.ratio = ratio
    apply_mod(o, m)


def displace(o, amp, freq, seed):
    off = Vector((seed * 1.31, seed * 2.17, seed * 0.73))
    me = o.data
    for v in me.vertices:
        n = noise.noise(v.co * freq + off)
        v.co += v.normal * n * amp


def cut_below(o, z):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    bmesh.ops.bisect_plane(bm, geom=geom, plane_co=(0, 0, z), plane_no=(0, 0, 1), clear_inner=True)
    bm.to_mesh(o.data)
    bm.free()


def blob(spheres, voxel, smooth_it, amp, freq, seed, cut=None, ratio=0.3):
    """幾顆球黏在一起 → 重新包成一顆 → 抹平：圓滾滾、不規則的一坨（樹冠、灌木、石頭）"""
    objs = [part(ico(r, 3, T(*c) @ S(*sc)), (1, 1, 1)) for c, r, sc in spheres]
    o = join(objs, "blob")
    remesh(o, voxel)
    displace(o, amp, freq, seed)
    smooth_mod(o, smooth_it)
    if cut is not None:
        cut_below(o, cut)
    if ratio < 1.0:
        decimate(o, ratio)
    return o


def set_smooth(o, on):
    for p in o.data.polygons:
        p.use_smooth = on


def export(name, objs):
    o = join(objs, name)
    bpy.ops.object.select_all(action='DESELECT')
    o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=outdir + "/" + name + ".glb", export_format='GLB', export_yup=True,
                              export_apply=True, use_selection=True, export_vertex_color='MATERIAL',
                              export_materials='EXPORT')
    tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
    print("EXPORTED", name, "tris", tris)


# ---------------------------------------------------------------- 顏色（sRGB）

LOG_A = (0.56, 0.36, 0.21)
LOG_B = (0.47, 0.30, 0.17)
LOG_END = (0.80, 0.62, 0.42)
DARK_WOOD = (0.30, 0.19, 0.11)
PLANK = (0.64, 0.46, 0.28)
ROOF_A = (0.62, 0.31, 0.23)
ROOF_B = (0.52, 0.26, 0.20)
MOSS = (0.46, 0.56, 0.30)
STONE = (0.66, 0.64, 0.60)
GLOW = (1.0, 0.80, 0.48)
SHUTTER = (0.30, 0.50, 0.40)
WHITE = (0.96, 0.94, 0.88)
RED = (0.86, 0.13, 0.16)
BARK = (0.38, 0.24, 0.14)


# ---------------------------------------------------------------- 木屋

def cabin():
    hx, hz, dh = 3.0, 2.55, 1.2
    r = 0.19                # 原木半徑
    base = 0.30             # 石頭地基高度
    step = 0.35             # 一圈原木的間距
    rows = 6
    ext = 0.30              # 原木在屋角伸出去的長度
    door_top = 2.05
    pitch = math.radians(31.0)
    eave_out = 0.6          # 屋簷伸出側牆
    gable_out = 0.55        # 屋簷伸出前後牆
    side_top = base + r + (rows - 1) * step + step * 0.5 + r   # 側牆最上面
    roof_u = side_top + 0.02                                  # 屋頂底面在側牆中心線的高度
    tan = math.tan(pitch)
    ridge_u = roof_u + hx * tan                               # 屋脊（底面）
    P = []
    rnd = random.Random(7)

    def log_x(y, z, x0, x1, seed):
        # 沿 X 的原木（端面亮一點，像剛鋸開的木頭）
        c = LOG_A if seed % 2 == 0 else LOG_B
        L = x1 - x0
        o = part(cyl(r, r, L, 14, T(x0, y, z) @ R('Y', math.pi * 0.5)), c, smooth=True,
                 fn=lambda co, n, c=c: LOG_END if abs(n.x) > 0.8 else mix(c, DARK_WOOD, 0.15 * (0.5 + 0.5 * noise.noise(co * 3.0))))
        P.append(o)

    def log_y(x, z, y0, y1, seed):
        c = LOG_B if seed % 2 == 0 else LOG_A
        L = y1 - y0
        o = part(cyl(r, r, L, 14, T(x, y0, z) @ R('X', -math.pi * 0.5)), c, smooth=True,
                 fn=lambda co, n, c=c: LOG_END if abs(n.y) > 0.8 else mix(c, DARK_WOOD, 0.15 * (0.5 + 0.5 * noise.noise(co * 3.0))))
        P.append(o)

    # 地基：一圈圓石頭＋裡面的石板
    P.append(part(box(hx * 2 + 0.3, hz * 2 + 0.3, base, T(0, 0, base * 0.5)), mix(STONE, (0.4, 0.38, 0.36), 0.3)))
    for (ax, ay, bx, by) in [(-hx, -hz, hx, -hz), (hx, -hz, hx, hz), (hx, hz, -hx, hz), (-hx, hz, -hx, -hz)]:
        L = math.hypot(bx - ax, by - ay)
        n = int(L / 0.46)
        for i in range(n):
            t = (i + 0.5) / n
            x = ax + (bx - ax) * t
            y = ay + (by - ay) * t
            if abs(y + hz) < 0.01 and abs(x) < dh:
                continue        # 門口不擺（門前有石階）
            s = rnd.uniform(0.2, 0.27)
            o = part(ico(1.0, 1, T(x + rnd.uniform(-0.04, 0.04), y + rnd.uniform(-0.04, 0.04), 0.12) @ R('Z', rnd.uniform(0, 6.28)) @ S(s * 1.25, s, s * 0.75)),
                     STONE, jitter=0.12, seed=rnd.randint(0, 999))
            P.append(o)
    # 地板：一條一條木板
    nb = int(hz * 2 / 0.32)
    for i in range(nb):
        y = -hz + (i + 0.5) * (hz * 2 / nb)
        c = mix(PLANK, LOG_B, rnd.uniform(0.0, 0.35))
        P.append(part(box(hx * 2 - 0.1, hz * 2 / nb - 0.025, 0.05, T(0, y, base + 0.025)), c))
    # 牆：一圈一圈原木。前後牆（沿 X）跟側牆（沿 Y）錯開半圈，屋角看起來是卡在一起的
    for i in range(rows):
        zx = base + r + i * step
        zy = zx + step * 0.5
        log_x(hz, zx, -hx - ext, hx + ext, i)
        if zx - r < door_top:
            log_x(-hz, zx, -hx - ext, -dh, i)
            log_x(-hz, zx, dh, hx + ext, i + 1)
        else:
            log_x(-hz, zx, -hx - ext, hx + ext, i)
        log_y(-hx, zy, -hz - ext, hz + ext, i)
        log_y(hx, zy, -hz - ext, hz + ext, i + 1)
    # 門上的那一圈（門頂以上的原木一整條）
    front_top = base + r + (rows - 1) * step + r
    # 山牆（前後兩面的三角形）：直的木板，中間一扇圓窗
    for yy in (-hz, hz):
        def gable(bm, yy=yy):
            t = 0.12
            z0 = front_top - 0.02
            pts = [(-hx, z0), (hx, z0), (hx, roof_u), (0.0, ridge_u + 0.05), (-hx, roof_u)]
            vs_f = [bm.verts.new((x, yy - t * 0.5, z)) for x, z in pts]
            vs_b = [bm.verts.new((x, yy + t * 0.5, z)) for x, z in pts]
            bm.faces.new(vs_f)
            bm.faces.new(vs_b[::-1])
            n = len(pts)
            for k in range(n):
                k2 = (k + 1) % n
                bm.faces.new([vs_f[k], vs_f[k2], vs_b[k2], vs_b[k]])
        P.append(part(gable, PLANK))
        # 木板的縫：一條一條深色壓條
        side = -1 if yy < 0 else 1
        x = -hx + 0.35
        while x < hx - 0.2:
            top = ridge_u - abs(x) * tan - 0.08
            h = top - front_top
            if h > 0.12:
                P.append(part(box(0.06, 0.04, h, T(x, yy + side * 0.075, front_top + h * 0.5)), mix(PLANK, DARK_WOOD, 0.45)))
            x += 0.42
        # 圓窗（會亮）＋窗框
        wz = front_top + (ridge_u - front_top) * 0.42
        P.append(part(cyl(0.3, 0.3, 0.1, 18, T(0, yy + side * 0.04, wz) @ R('X', math.pi * 0.5 * side)), DARK_WOOD))
        P.append(part(cyl(0.22, 0.22, 0.1, 18, T(0, yy + side * 0.07, wz) @ R('X', math.pi * 0.5 * side)), GLOW, "glow"))
        P.append(part(box(0.44, 0.05, 0.05, T(0, yy + side * 0.13, wz)), DARK_WOOD))
        P.append(part(box(0.05, 0.05, 0.44, T(0, yy + side * 0.13, wz)), DARK_WOOD))
    # 屋頂：兩片底板＋一排一排的木瓦（每片稍微翹起、顏色深淺不一，偶爾一片長了青苔）
    L_slope = (hx + eave_out) / math.cos(pitch)
    Ly = hz * 2 + gable_out * 2
    for side in (-1, 1):
        rot = R('Y', pitch * side)
        d = Vector((math.cos(pitch) * side, 0, -math.sin(pitch)))
        nrm = Vector((math.sin(pitch) * side, 0, math.cos(pitch)))
        top = Vector((0, 0, ridge_u))
        c = top + d * (L_slope * 0.5) + nrm * 0.06
        P.append(part(box(L_slope, Ly, 0.12, Matrix.Translation(c) @ rot), ROOF_B))
        rows_n = int(L_slope / 0.36)
        n_sh = int(Ly / 0.44)
        w = Ly / n_sh
        tilt = R('Y', (pitch - math.radians(7.0)) * side)
        for k in range(rows_n):
            s = L_slope - (k + 0.5) * (L_slope / rows_n)          # 從屋簷往上
            if k % 2 == 0:
                edges = [-Ly * 0.5 + j * w for j in range(n_sh + 1)]
            else:
                edges = [-Ly * 0.5] + [-Ly * 0.5 + w * 0.5 + j * w for j in range(n_sh)] + [Ly * 0.5]
            for j in range(len(edges) - 1):
                y = (edges[j] + edges[j + 1]) * 0.5
                ww = edges[j + 1] - edges[j] - 0.03
                pos = top + d * s + nrm * 0.15 + Vector((0, y, 0))
                col = ROOF_A if rnd.random() < 0.5 else ROOF_B
                if rnd.random() < 0.035:
                    col = mix(ROOF_B, MOSS, 0.7)
                P.append(part(box(L_slope / rows_n + 0.12, ww, 0.06, Matrix.Translation(pos) @ tilt @ R('X', rnd.uniform(-0.04, 0.04))),
                              col, jitter=0.08, seed=rnd.randint(0, 9999)))
        # 封簷板：山牆那兩端的屋頂邊（深色，屋頂輪廓才清楚）
        for yy in (-Ly * 0.5 + 0.05, Ly * 0.5 - 0.05):
            cc = top + d * (L_slope * 0.5) + nrm * 0.02 + Vector((0, yy, 0))
            P.append(part(box(L_slope + 0.05, 0.1, 0.3, Matrix.Translation(cc) @ (R('Y', pitch) if side > 0 else R('Y', -pitch))), DARK_WOOD))
    # 屋脊：一根圓木蓋住兩片屋頂的接縫
    P.append(part(cyl(0.16, 0.16, Ly + 0.1, 12, T(0, -Ly * 0.5 - 0.05, ridge_u + 0.22) @ R('X', -math.pi * 0.5)), DARK_WOOD, smooth=True,
                  fn=lambda co, n: LOG_END if abs(n.y) > 0.8 else DARK_WOOD))
    # 煙囪：石頭砌的方柱（表面幾塊凸出來的石頭），從屋頂左後方冒出來
    cx, cy = -1.45, 1.2
    z0 = roof_u + 0.2
    zt = ridge_u + 0.75
    P.append(part(box(0.62, 0.62, zt - z0, T(cx, cy, (z0 + zt) * 0.5)), mix(STONE, (0.45, 0.43, 0.4), 0.35)))
    k = 0
    z = z0 + 0.12
    while z < zt - 0.1:
        for face in range(4):
            if rnd.random() < 0.55:
                continue
            ang = face * math.pi * 0.5
            off = Vector((math.cos(ang), math.sin(ang), 0)) * 0.31
            along = Vector((-math.sin(ang), math.cos(ang), 0)) * rnd.uniform(-0.15, 0.15)
            c = Vector((cx, cy, z)) + off + along
            P.append(part(box(0.26, 0.26, 0.15, Matrix.Translation(c) @ R('Z', ang + rnd.uniform(-0.1, 0.1))), STONE, jitter=0.1, seed=rnd.randint(0, 9999)))
        z += 0.2
        k += 1
    P.append(part(box(0.78, 0.78, 0.1, T(cx, cy, zt + 0.02)), mix(STONE, DARK_WOOD, 0.4)))
    P.append(part(box(0.46, 0.46, 0.06, T(cx, cy, zt + 0.08)), (0.12, 0.1, 0.09)))
    # 門框、雙開的門（往外開，貼在門兩旁）
    fy = -hz - r
    P.append(part(box(0.2, 0.34, door_top - base + 0.05, T(-dh - 0.06, -hz, (door_top + base) * 0.5)), DARK_WOOD))
    P.append(part(box(0.2, 0.34, door_top - base + 0.05, T(dh + 0.06, -hz, (door_top + base) * 0.5)), DARK_WOOD))
    P.append(part(box(dh * 2 + 0.6, 0.4, 0.2, T(0, -hz - 0.02, door_top + 0.06)), DARK_WOOD))
    for sgn in (-1, 1):
        ang = math.radians(-115.0) if sgn < 0 else math.radians(115.0)
        hinge = T(sgn * dh, fy, base + 0.02) @ R('Z', ang)
        W = dh - 0.06
        dirx = 1.0 if sgn < 0 else -1.0
        for b in range(3):
            x0 = dirx * (b + 0.5) * (W / 3)
            c = mix(PLANK, LOG_B, 0.25 + 0.15 * b)
            P.append(part(box(W / 3 - 0.02, 0.07, 1.95, hinge @ T(x0, 0, 0.975)), c))
        for zz in (0.35, 1.6):
            P.append(part(box(W - 0.05, 0.05, 0.12, hinge @ T(dirx * W * 0.5, -0.06, zz)), DARK_WOOD))
        P.append(part(box(0.1, 0.05, 1.45, hinge @ T(dirx * W * 0.5, -0.06, 0.98) @ R('Y', dirx * math.atan2(W - 0.2, 1.25))), DARK_WOOD))
        P.append(part(ico(0.05, 1, hinge @ T(dirx * (W - 0.15), -0.08, 1.0)), (0.2, 0.2, 0.22)))
    # 門前石階
    P.append(part(box(dh * 2 + 0.5, 0.75, 0.16, T(0, -hz - 0.62, 0.08) @ R('Z', 0.02)), STONE, jitter=0.06, seed=3))
    P.append(part(box(dh * 2 - 0.2, 0.5, 0.1, T(0.05, -hz - 1.12, 0.03) @ R('Z', -0.04)), mix(STONE, (0.45, 0.43, 0.4), 0.4)))
    # 窗：前牆門兩邊各一扇、左右側牆各一扇。窗框、十字窗格、會亮的玻璃、綠色百葉、窗台花箱
    def window(c, out, w=0.72, h=0.66):
        # c 窗中心、out 往外的方向（單位向量，水平）
        out = Vector(out)
        side = Vector((-out.y, out.x, 0))
        M = T(*c) @ Matrix(((side.x, out.x, 0, 0), (side.y, out.y, 0, 0), (0, 0, 1, 0), (0, 0, 0, 1)))     # 局部座標：x = 沿牆、y = 往外、z = 上
        P.append(part(box(w + 0.18, 0.12, h + 0.18, M @ T(0, 0.0, 0)), DARK_WOOD))
        P.append(part(box(w, 0.06, h, M @ T(0, 0.05, 0)), GLOW, "glow"))
        P.append(part(box(w, 0.05, 0.05, M @ T(0, 0.1, 0)), DARK_WOOD))
        P.append(part(box(0.05, 0.05, h, M @ T(0, 0.1, 0)), DARK_WOOD))
        for s in (-1, 1):
            P.append(part(box(w * 0.5, 0.05, h + 0.08, M @ T(s * (w * 0.5 + 0.24), 0.08, 0) @ R('Z', s * 0.25)), SHUTTER, jitter=0.05, seed=5))
            for zz in (-0.18, 0.0, 0.18):
                P.append(part(box(w * 0.42, 0.03, 0.04, M @ T(s * (w * 0.5 + 0.24), 0.12, zz) @ R('Z', s * 0.25)), mix(SHUTTER, (0.1, 0.2, 0.15), 0.4)))
        # 花箱
        P.append(part(box(w + 0.2, 0.26, 0.2, M @ T(0, 0.17, -h * 0.5 - 0.17)), LOG_B))
        for k in range(7):
            fx = -w * 0.5 + (k + 0.5) * (w / 7)
            P.append(part(ico(0.075, 1, M @ T(fx, 0.2, -h * 0.5 - 0.04) @ S(1, 1, 0.8)), (0.3, 0.55, 0.24), jitter=0.1, seed=k))
            fc = [(0.95, 0.42, 0.52), (0.98, 0.86, 0.32), (0.96, 0.95, 0.92)][k % 3]
            P.append(part(ico(0.05, 1, M @ T(fx + 0.02, 0.24 + 0.03 * (k % 2), -h * 0.5 + 0.03)), fc))
    wz = base + 1.2
    window((-2.18, -hz - r - 0.02, wz), (0, -1, 0), 0.6, 0.6)
    window((2.18, -hz - r - 0.02, wz), (0, -1, 0), 0.6, 0.6)
    window((-hx - r - 0.02, -0.2, wz + 0.1), (-1, 0, 0))
    window((hx + r + 0.02, 0.3, wz + 0.1), (1, 0, 0))
    # 門邊的油燈（掛在鐵架上）
    lx, ly = dh + 0.62, -hz - r - 0.05
    P.append(part(box(0.06, 0.4, 0.06, T(lx, ly - 0.15, 2.0)), (0.15, 0.13, 0.12)))
    P.append(part(box(0.04, 0.04, 0.16, T(lx, ly - 0.32, 1.92)), (0.15, 0.13, 0.12)))
    P.append(part(box(0.2, 0.2, 0.04, T(lx, ly - 0.32, 1.83)), (0.15, 0.13, 0.12)))
    P.append(part(box(0.15, 0.15, 0.2, T(lx, ly - 0.32, 1.71)), GLOW, "glow"))
    P.append(part(box(0.2, 0.2, 0.04, T(lx, ly - 0.32, 1.59)), (0.15, 0.13, 0.12)))
    # 屋裡：床、圓桌和凳子、地毯、牆上的架子
    bx, by = -1.5, 1.15          # Godot 的 (-1.5, -1.15)
    P.append(part(box(1.45, 0.82, 0.3, T(bx, by, base + 0.2)), DARK_WOOD))
    P.append(part(box(0.1, 0.86, 0.7, T(bx - 0.72, by, base + 0.4)), DARK_WOOD))
    P.append(part(box(1.35, 0.74, 0.14, T(bx + 0.02, by, base + 0.42)), WHITE))
    P.append(part(box(0.92, 0.8, 0.08, T(bx + 0.24, by, base + 0.5)), (0.82, 0.24, 0.26), fn=lambda co, n: (0.82, 0.24, 0.26) if (int((co.x + 5) * 6) + int((co.y + 5) * 6)) % 2 else (0.95, 0.85, 0.75)))
    P.append(part(ico(1.0, 2, T(bx - 0.45, by, base + 0.56) @ S(0.2, 0.3, 0.09)), WHITE, smooth=True))
    tx, ty = 1.35, 0.15
    P.append(part(cyl(0.48, 0.48, 0.06, 20, T(tx, ty, base + 0.72)), PLANK))
    P.append(part(cyl(0.07, 0.06, 0.72, 8, T(tx, ty, base)), DARK_WOOD))
    P.append(part(cyl(0.25, 0.22, 0.05, 12, T(tx, ty, base)), DARK_WOOD))
    P.append(part(cyl(0.16, 0.14, 0.07, 14, T(tx - 0.1, ty + 0.05, base + 0.78)), (0.9, 0.66, 0.3)))     # 派
    P.append(part(cyl(0.04, 0.04, 0.14, 8, T(tx + 0.22, ty - 0.12, base + 0.78)), (1.0, 0.95, 0.8), "glow"))   # 蠟燭
    for (sx, sy) in [(tx - 0.72, ty + 0.2), (tx + 0.1, ty + 0.75)]:
        P.append(part(cyl(0.2, 0.2, 0.06, 12, T(sx, sy, base + 0.42)), PLANK))
        for (ox, oy) in [(-0.1, -0.1), (0.1, -0.1), (0.0, 0.12)]:
            P.append(part(cyl(0.03, 0.03, 0.42, 6, T(sx + ox, sy + oy, base)), DARK_WOOD))
    P.append(part(cyl(1.0, 1.0, 0.02, 28, T(0.1, -0.7, base + 0.05)), (0.72, 0.26, 0.22),
                  fn=lambda co, n: (0.92, 0.78, 0.45) if 0.55 < math.hypot(co.x - 0.1, co.y + 0.7) < 0.7 else (0.72, 0.26, 0.22)))
    P.append(part(box(1.4, 0.26, 0.05, T(0.6, hz - r - 0.14, base + 1.45)), PLANK))
    for k, c in enumerate([(0.5, 0.7, 0.85), (0.85, 0.55, 0.3), (0.7, 0.3, 0.35), (0.85, 0.82, 0.6)]):
        P.append(part(cyl(0.07, 0.06, 0.18 + 0.04 * (k % 2), 10, T(0.1 + k * 0.33, hz - r - 0.14, base + 1.48)), c, smooth=True))
    export("cabin", P)


# ---------------------------------------------------------------- 小紅帽

def red_hood():
    SKIN = (0.98, 0.80, 0.68)
    DRESS = (0.97, 0.94, 0.86)
    BOD = (0.36, 0.22, 0.14)
    HAIR = (0.45, 0.26, 0.13)
    SHOE = (0.26, 0.15, 0.10)
    RED_D = (0.66, 0.08, 0.12)
    P = []
    for sx in (-1, 1):
        P.append(part(ico(0.06, 2, T(sx * 0.075, -0.025, 0.035) @ S(0.85, 1.3, 0.6)), SHOE, smooth=True))
        P.append(part(cyl(0.034, 0.03, 0.2, 8, T(sx * 0.075, 0, 0.05)), DRESS, smooth=True))
    # 裙子：外擴的鐘形，下擺一圈紅邊
    P.append(part(lathe([(0.0, 0.2), (0.27, 0.2), (0.27, 0.24), (0.22, 0.38), (0.15, 0.55), (0.12, 0.64), (0.0, 0.64)], 20),
                  DRESS, smooth=True, fn=lambda co, n: RED if co.z < 0.255 else DRESS))
    # 上身：咖啡色背心
    P.append(part(lathe([(0.0, 0.6), (0.125, 0.6), (0.13, 0.7), (0.11, 0.8), (0.06, 0.87), (0.0, 0.88)], 16), BOD, smooth=True))
    # 泡泡袖、手臂、手
    for sx in (-1, 1):
        P.append(part(ico(0.07, 2, T(sx * 0.14, 0, 0.78) @ S(1, 1, 0.9)), DRESS, smooth=True))
        P.append(part(cyl(0.03, 0.028, 0.2, 8, T(sx * 0.16, -0.03, 0.56) @ R('Y', sx * 0.15)), SKIN, smooth=True))
        P.append(part(ico(0.04, 2, T(sx * 0.17, -0.04, 0.55)), SKIN, smooth=True))
    # 頭：大大的頭（小孩的比例）、瀏海、兩條辮子、眼睛、臉頰
    P.append(part(ico(0.17, 3, T(0, 0, 1.0) @ S(1.05, 1.0, 1.0)), SKIN, smooth=True))
    P.append(part(ico(0.175, 3, T(0, 0.03, 1.04) @ S(1.04, 0.95, 0.98)), HAIR, smooth=True))
    P.append(part(ico(0.12, 2, T(0, -0.1, 1.1) @ S(1.25, 0.55, 0.45)), HAIR, smooth=True))
    for sx in (-1, 1):
        for k in range(3):
            P.append(part(ico(0.045 - k * 0.006, 2, T(sx * (0.17 - k * 0.01), 0.02, 0.92 - k * 0.07)), HAIR, smooth=True))
        P.append(part(ico(0.022, 2, T(sx * 0.062, -0.158, 1.0) @ S(1, 0.5, 1.3)), (0.08, 0.06, 0.06), smooth=True))
        P.append(part(ico(0.03, 2, T(sx * 0.105, -0.14, 0.955) @ S(1, 0.4, 0.7)), (0.98, 0.6, 0.6), smooth=True))
    # 兜帽：頭後面一個殼，前面開口，後面一個小尖
    def hood(bm):
        lathe([(0.0, 1.28), (0.1, 1.265), (0.18, 1.21), (0.22, 1.11), (0.22, 1.0), (0.2, 0.9), (0.15, 0.84)], 18,
              T(0, 0.02, 0), a0=math.radians(62), a1=math.radians(298))(bm)
        bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=0.025)
    P.append(part(hood, RED, smooth=True, fn=lambda co, n: mix(RED, RED_D, 0.35 * cl((1.2 - co.z) * 2.0))))
    P.append(part(cyl(0.05, 0.0, 0.12, 8, T(0, 0.2, 1.17) @ R('X', -1.1)), RED, smooth=True))
    # 斗篷：從脖子披到膝蓋，前面開口
    def cape(bm):
        lathe([(0.12, 0.9), (0.17, 0.82), (0.24, 0.66), (0.31, 0.48), (0.36, 0.34)], 22,
              a0=math.radians(48), a1=math.radians(312))(bm)
        bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=0.02)
    P.append(part(cape, RED, smooth=True, fn=lambda co, n: mix(RED, RED_D, cl((0.75 - co.z) * 1.0))))
    # 籃子（右手提著）：藤編的籃身、把手、蓋著紅白格子布
    bx, by, bz = 0.22, -0.1, 0.42
    P.append(part(cyl(0.1, 0.12, 0.1, 14, T(bx, by, bz)), (0.72, 0.52, 0.27), jitter=0.12, seed=11))
    P.append(part(lambda bm: bmesh.ops.create_cone(bm, cap_ends=False, segments=12, radius1=0.11, radius2=0.11, depth=0.01,
                                                   matrix=T(bx, by, bz + 0.1)), (0.55, 0.38, 0.2)))
    arc = [Vector((bx + 0.1 * math.cos(a), by, bz + 0.1 + 0.11 * math.sin(a))) for a in [i * math.pi / 10 for i in range(11)]]
    for i in range(10):
        a, b = arc[i], arc[i + 1]
        d = b - a
        M = Matrix.Translation(a) @ d.to_track_quat('Z', 'Y').to_matrix().to_4x4()
        P.append(part(cyl(0.012, 0.012, d.length, 6, M), (0.6, 0.42, 0.22)))
    P.append(part(ico(1.0, 2, T(bx, by, bz + 0.11) @ S(0.11, 0.11, 0.035)), WHITE,
                  fn=lambda co, n: RED if (int((co.x + 3) * 28) + int((co.y + 3) * 28)) % 2 else WHITE))
    export("red_hood", P)


# ---------------------------------------------------------------- 樹

PINE_DARK = (0.15, 0.36, 0.22)
PINE_LIGHT = (0.46, 0.70, 0.36)


def pine(name, tiers, seed):
    """tiers：[(底高, 層高, 半徑, 尖角數)]。最上面一層的頂點就是樹高"""
    rnd = random.Random(seed)
    P = []
    trunk_h = tiers[1][0] + 0.1
    P.append(part(lathe([(0.0, -0.05), (0.11, -0.05), (0.08, 0.06), (0.065, trunk_h * 0.6), (0.045, trunk_h), (0.0, trunk_h)], 10),
                  BARK, smooth=True, fn=lambda co, n: mix(BARK, (0.25, 0.15, 0.09), 0.5 + 0.5 * noise.noise(co * Vector((9, 9, 2))))))
    for i, (z0, h, Rr, lobes) in enumerate(tiers):
        tw = rnd.uniform(0, 6.28)

        def tier(bm, z0=z0, h=h, Rr=Rr, lobes=lobes, tw=tw):
            n = lobes * 2
            bot, mid = [], []
            for j in range(n):
                a = tw + j * math.tau / n
                tip = j % 2 == 0
                rr = Rr * (1.0 if tip else 0.72) * rnd.uniform(0.92, 1.06)
                bot.append(bm.verts.new((rr * math.cos(a), rr * math.sin(a), z0 - (0.09 * Rr if tip else 0.0))))
            for j in range(n):
                a = tw + j * math.tau / n
                rr = Rr * 0.5 * (1.0 if j % 2 == 0 else 0.88)
                mid.append(bm.verts.new((rr * math.cos(a), rr * math.sin(a), z0 + h * 0.45)))
            top = bm.verts.new((rnd.uniform(-0.01, 0.01), rnd.uniform(-0.01, 0.01), z0 + h))
            under = bm.verts.new((0, 0, z0 + h * 0.2))
            for j in range(n):
                j2 = (j + 1) % n
                bm.faces.new([bot[j], bot[j2], mid[j2], mid[j]])
                bm.faces.new([mid[j], mid[j2], top])
                bm.faces.new([bot[j2], bot[j], under])

        def col(co, nrm, z0=z0, h=h, Rr=Rr, i=i):
            t = cl((co.z - (z0 - 0.09 * Rr)) / (h * 0.95))
            c = mix(PINE_DARK, PINE_LIGHT, t ** 0.75 * (0.75 + 0.25 * i / max(len(tiers) - 1, 1)))
            if nrm.z < -0.3:
                c = mix(c, PINE_DARK, 0.6)
            return c
        P.append(part(tier, PINE_DARK, smooth=False, fn=col))
    export(name, P)


ROUND_DARK = (0.17, 0.36, 0.15)
ROUND_LIGHT = (0.52, 0.70, 0.28)


def round_tree(name, seed, light=ROUND_LIGHT, dark=ROUND_DARK, scale=1.0):
    rnd = random.Random(seed)
    P = []
    path = [Vector((0, 0, -0.05)), Vector((0.02, 0, 0.35)), Vector((-0.02, 0.02, 0.75)), Vector((0.0, 0.0, 1.05))]
    P.append(part(lathe([(0.0, -0.05), (0.13, -0.05), (0.09, 0.08), (0.075, 0.6), (0.05, 1.1), (0.0, 1.12)], 10), BARK, smooth=True,
                  fn=lambda co, n: mix(BARK, (0.25, 0.15, 0.09), 0.5 + 0.5 * noise.noise(co * Vector((9, 9, 2))))))
    for sx in (-1, 1):
        a = Vector((0.0, 0.0, 0.7))
        b = Vector((sx * 0.38, rnd.uniform(-0.1, 0.1), 1.08))
        d = b - a
        M = Matrix.Translation(a) @ d.to_track_quat('Z', 'Y').to_matrix().to_4x4()
        P.append(part(cyl(0.045, 0.025, d.length, 6, M), BARK, smooth=True))
    sp = [((0, 0, 1.38), 0.6, (1, 1, 0.85)), ((0.38, 0.1, 1.22), 0.42, (1, 1, 0.85)), ((-0.34, -0.12, 1.25), 0.45, (1, 1, 0.85)),
          ((0.05, 0.28, 1.6), 0.4, (1, 1, 0.9)), ((-0.12, -0.1, 1.72), 0.36, (1, 1, 0.9)), ((0.12, -0.3, 1.38), 0.36, (1, 1, 0.85))]
    sp = [((c[0] * scale, c[1] * scale, 1.0 + (c[2] - 1.0) * scale), r * scale, s) for c, r, s in sp]
    o = blob(sp, 0.09, 4, 0.08, 2.2, seed, ratio=0.22)
    top = max(v.co.z for v in o.data.vertices)

    def col(co, nrm):
        t = cl((co.z - 0.9) / (top - 0.9))
        k = t * 0.65 + max(nrm.z, 0.0) * 0.35 + 0.12 * noise.noise(co * 3.0)
        return mix(dark, light, cl(k))
    paint(o, dark, fn=col)
    set_smooth(o, True)
    P.append(o)
    export(name, P)


def bush(name, seed, berries):
    """幾顆低多邊形的圓團擠在一起（平面著色），上面亮、下面暗；bush_a 有紅色莓果"""
    rnd = random.Random(seed)
    dark, light = (0.18, 0.38, 0.17), (0.50, 0.70, 0.30)
    lumps = [((0, 0, 0.26), 0.3), ((0.27, 0.06, 0.2), 0.22), ((-0.25, -0.04, 0.2), 0.24), ((0.05, -0.23, 0.22), 0.2),
             ((-0.06, 0.23, 0.23), 0.21), ((0.12, 0.06, 0.45), 0.2), ((-0.12, -0.07, 0.42), 0.19)]
    P = []
    surf = []
    for i, (c, r) in enumerate(lumps):
        r *= rnd.uniform(0.92, 1.08)
        o = part(ico(r, 2, T(*c) @ R('Z', rnd.uniform(0, 6.28)) @ S(1, 1, 0.86)), dark)
        displace(o, r * 0.16, 5.0, seed * 10 + i)
        paint(o, dark, jitter=0.06, seed=seed * 10 + i,
              fn=lambda co, n: mix(dark, light, cl(co.z / 0.62 * 0.55 + max(n.z, 0.0) * 0.45)))
        set_smooth(o, False)
        P.append(o)
        surf += [(Vector(v.co), Vector(v.normal)) for v in o.data.vertices if v.co.z > 0.12 and v.normal.z > -0.1]
    if berries:
        rnd.shuffle(surf)
        for co, nrm in surf[:18]:
            p = co + nrm * 0.012
            P.append(part(ico(0.03, 1, T(*p)), (0.86, 0.12, 0.18), smooth=True))
    export(name, P)


# ---------------------------------------------------------------- 地面的小東西

def fern():
    rnd = random.Random(5)
    P = []
    dark, light = (0.16, 0.36, 0.14), (0.44, 0.68, 0.26)
    n_fronds = 8
    for f in range(n_fronds):
        a = f * math.tau / n_fronds + rnd.uniform(-0.2, 0.2)
        L = rnd.uniform(0.5, 0.68)
        lift = rnd.uniform(0.28, 0.4)
        d = Vector((math.cos(a), math.sin(a), 0))
        side = Vector((-d.y, d.x, 0))
        N = 10
        spine = []
        for i in range(N + 1):
            t = i / N
            spine.append(d * (L * t) + Vector((0, 0, lift * math.sin(t * math.pi * 0.78) - 0.08 * t * t)))

        def frond(bm, spine=spine, side=side, d=d, L=L):
            # 中間的葉軸（細帶子）＋兩邊一片一片的小葉子（越往尖端越小）
            for i in range(N):
                t = i / N
                p0, p1 = spine[i], spine[i + 1]
                w = 0.012 * (1 - t)
                vs = [bm.verts.new(p0 - side * w), bm.verts.new(p0 + side * w), bm.verts.new(p1 + side * w * 0.8), bm.verts.new(p1 - side * w * 0.8)]
                bm.faces.new(vs)
                if i == 0:
                    continue
                ll = 0.17 * math.sin(math.pi * (0.15 + 0.85 * t)) * (1.0 - 0.35 * t)
                for s in (-1, 1):
                    tip = p0 + side * s * ll + d * (ll * 0.45) + Vector((0, 0, -ll * 0.25))
                    a0 = bm.verts.new(p0)
                    a1 = bm.verts.new(p0 + (p1 - p0) * 0.9)
                    a2 = bm.verts.new(tip)
                    mid = bm.verts.new((p0 + tip) * 0.5 + d * 0.035 + Vector((0, 0, 0.012)))
                    bm.faces.new([a0, mid, a2])
                    bm.faces.new([a0, a2, a1] if s > 0 else [a0, a1, a2])

        def col(co, nrm, L=L):
            t = cl(math.hypot(co.x, co.y) / L)
            return mix(dark, light, t ** 0.8)
        P.append(part(frond, dark, smooth=False, fn=col))
    export("fern", P)


def mushrooms(name, red):
    rnd = random.Random(21 if red else 23)
    P = []
    STEM = (0.94, 0.9, 0.8)
    CAP = (0.82, 0.16, 0.14) if red else (0.62, 0.42, 0.26)
    UNDER = (0.95, 0.88, 0.74) if red else (0.86, 0.76, 0.6)
    for k, (x, y, s, tilt) in enumerate([(0, 0, 1.0, 0.0), (0.1, 0.07, 0.62, 0.25), (-0.08, 0.06, 0.48, -0.3)]):
        M = T(x, y, 0) @ R('Y', tilt) @ R('X', tilt * 0.5) @ S(s)
        P.append(part(lathe([(0.0, 0.0), (0.04, 0.0), (0.033, 0.07), (0.03, 0.15), (0.0, 0.15)], 10, M), STEM, smooth=True))
        prof = [(0.0, 0.205), (0.07, 0.197), (0.11, 0.172), (0.125, 0.14), (0.105, 0.128), (0.03, 0.142), (0.0, 0.142)] if red else \
               [(0.0, 0.24), (0.05, 0.225), (0.1, 0.18), (0.12, 0.14), (0.1, 0.13), (0.03, 0.142), (0.0, 0.142)]
        P.append(part(lathe(prof, 16, M), CAP, smooth=True, fn=lambda co, n: UNDER if n.z < -0.2 else CAP))
        if red:
            for j in range(6):
                a = rnd.uniform(0, 6.28)
                rr = rnd.uniform(0.02, 0.09)
                zz = 0.207 - (rr / 0.125) ** 2 * 0.045
                P.append(part(ico(0.016, 1, M @ T(rr * math.cos(a), rr * math.sin(a), zz) @ S(1, 1, 0.45)), WHITE))
    export(name, P)


def rock_moss(name, seed, mossy=True, sc=(1.2, 1.0, 0.68)):
    rnd = random.Random(seed)
    o = part(ico(0.5, 3, S(*sc)), STONE)
    displace(o, 0.12, 1.7, seed)
    cut_below(o, -0.22 * sc[2] / 0.68)
    decimate(o, 0.42)
    zmin = min(v.co.z for v in o.data.vertices)
    for v in o.data.vertices:
        v.co.z -= zmin + 0.06
    g1, g2 = (0.6, 0.59, 0.56), (0.74, 0.72, 0.68)

    def col(co, n):
        t = 0.5 + 0.5 * noise.noise(co * 2.5 + Vector((seed, 0, 0)))
        c = mix(g1, g2, t)
        if mossy and n.z + 0.3 * noise.noise(co * 3.0) > 0.72:
            c = mix(MOSS, (0.36, 0.5, 0.24), t)
        return c
    paint(o, STONE, jitter=0.06, seed=seed, fn=col)
    set_smooth(o, False)
    export(name, [o])


def pebbles():
    rnd = random.Random(31)
    P = []
    for k in range(4):
        s = rnd.uniform(0.05, 0.09)
        x, y = rnd.uniform(-0.14, 0.14), rnd.uniform(-0.14, 0.14)
        o = part(ico(1.0, 1, T(x, y, s * 0.25) @ R('Z', rnd.uniform(0, 6)) @ S(s * 1.3, s, s * 0.55)), mix(STONE, (0.78, 0.76, 0.72), rnd.random()),
                 jitter=0.1, seed=k)
        P.append(o)
    export("pebbles", P)


def flowers(name, petal, center, seed):
    rnd = random.Random(seed)
    P = []
    GREEN = (0.3, 0.55, 0.22)
    for k in range(3):
        a = k * math.tau / 3 + rnd.uniform(-0.4, 0.4)
        x, y = math.cos(a) * 0.07, math.sin(a) * 0.07
        h = rnd.uniform(0.16, 0.26)
        lean = rnd.uniform(-0.2, 0.2)
        M = T(x, y, 0) @ R('X', lean) @ R('Y', rnd.uniform(-0.2, 0.2))
        P.append(part(cyl(0.007, 0.005, h, 4, M), GREEN))
        head = M @ T(0, 0, h) @ R('X', rnd.uniform(-0.4, 0.4))
        for j in range(5):
            pa = j * math.tau / 5
            P.append(part(ico(1.0, 1, head @ R('Z', pa) @ T(0.034, 0, 0.0) @ R('Y', -0.3) @ S(0.034, 0.02, 0.008)), petal, jitter=0.05, seed=j))
        P.append(part(ico(0.016, 1, head @ T(0, 0, 0.006)), center))
        for j in range(2):
            la = rnd.uniform(0, 6.28)
            P.append(part(ico(1.0, 1, T(x * 0.5, y * 0.5, 0.02) @ R('Z', la) @ T(0.05, 0, 0) @ S(0.06, 0.025, 0.01)), GREEN))
    export(name, P)


def stump():
    P = []
    LIGHT = (0.84, 0.66, 0.44)
    RING = (0.7, 0.5, 0.32)

    def col(co, n):
        if n.z > 0.8:
            rr = math.hypot(co.x, co.y)
            if rr > 0.25:
                return BARK
            return RING if int(rr / 0.055) % 2 else LIGHT
        return mix(BARK, (0.27, 0.17, 0.1), 0.5 + 0.5 * noise.noise(Vector((math.atan2(co.y, co.x) * 2.5, 0, co.z * 2))))
    prof = [(0.0, -0.05), (0.38, -0.05), (0.33, 0.04), (0.29, 0.14), (0.28, 0.36), (0.275, 0.42), (0.24, 0.43), (0.19, 0.43), (0.135, 0.43), (0.08, 0.43), (0.0, 0.43)]
    P.append(part(lathe(prof, 16), BARK, smooth=False, fn=col))
    rnd = random.Random(41)
    for k in range(4):
        a = k * math.tau / 4 + rnd.uniform(-0.3, 0.3)
        M = T(math.cos(a) * 0.22, math.sin(a) * 0.22, 0.02) @ R('Z', a) @ R('Y', math.pi * 0.5 + 0.35)
        P.append(part(cyl(0.08, 0.02, 0.3, 6, M), BARK, smooth=True))
    export("stump", P)


def log():
    P = []
    LIGHT = (0.84, 0.66, 0.44)
    RING = (0.7, 0.5, 0.32)

    def col(co, n):
        if abs(n.x) > 0.8:
            rr = math.hypot(co.y, co.z - 0.18)
            if rr > 0.15:
                return BARK
            return RING if int(rr / 0.05) % 2 else LIGHT
        c = mix(BARK, (0.27, 0.17, 0.1), 0.5 + 0.5 * noise.noise(Vector((co.x * 2, math.atan2(co.z - 0.18, co.y) * 2.5, 0))))
        if n.z + 0.3 * noise.noise(co * 4.0) > 0.6:
            c = MOSS
        return c
    prof = [(0.0, -0.8), (0.16, -0.8), (0.18, -0.77), (0.19, -0.4), (0.185, 0.3), (0.175, 0.77), (0.16, 0.8), (0.0, 0.8)]
    P.append(part(lathe(prof, 12, T(0, 0, 0.18) @ R('Y', math.pi * 0.5)), BARK, smooth=False, fn=col))
    P.append(part(cyl(0.05, 0.02, 0.22, 6, T(0.25, 0.08, 0.3) @ R('X', -0.7)), BARK, smooth=True))
    export("log", P)


def reeds():
    rnd = random.Random(51)
    P = []
    G0, G1 = (0.3, 0.48, 0.18), (0.62, 0.7, 0.32)
    for k in range(11):
        a = rnd.uniform(0, 6.28)
        rr = rnd.uniform(0.0, 0.14)
        base = Vector((math.cos(a) * rr, math.sin(a) * rr, -0.05))
        h = rnd.uniform(0.75, 1.3)
        bend = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), 0)).normalized() * rnd.uniform(0.08, 0.25)
        side = Vector((-bend.y, bend.x, 0)).normalized() if bend.length > 0 else Vector((1, 0, 0))
        pts = [base + Vector((0, 0, h * t)) + bend * (t * t) for t in [i / 5 for i in range(6)]]
        ws = [0.03 * (1 - i / 5) for i in range(6)]
        P.append(part(ribbon(pts, ws, side), G0, fn=lambda co, n, h=h: mix(G0, G1, cl((co.z + 0.05) / h))))
    for k in range(3):
        a = k * 2.1 + 0.4
        base = Vector((math.cos(a) * 0.07, math.sin(a) * 0.07, 0))
        h = 1.05 + 0.15 * k
        M = T(*base) @ R('X', rnd.uniform(-0.1, 0.1))
        P.append(part(cyl(0.009, 0.007, h, 5, M), G0))
        P.append(part(lathe([(0.0, 0.0), (0.032, 0.02), (0.036, 0.1), (0.03, 0.17), (0.0, 0.19)], 8, M @ T(0, 0, h - 0.3)), (0.42, 0.26, 0.13), smooth=True))
    export("reeds", P)


def lily(name, flower):
    rnd = random.Random(61 if flower else 62)
    P = []
    PAD, PAD2 = (0.24, 0.48, 0.22), (0.36, 0.6, 0.28)

    def pad(bm):
        c = bm.verts.new((0, 0, 0.012))
        ring = []
        n = 22
        for i in range(n + 1):
            a = 0.32 + (math.tau - 0.45) * i / n
            rr = 0.5 * rnd.uniform(0.96, 1.02)
            ring.append(bm.verts.new((rr * math.cos(a), rr * math.sin(a), 0.03)))
        for i in range(n):
            bm.faces.new([c, ring[i], ring[i + 1]])
    P.append(part(pad, PAD, fn=lambda co, n: mix(PAD2, PAD, cl(math.hypot(co.x, co.y) / 0.5))))
    if flower:
        for layer, (cnt, ln, lift) in enumerate([(8, 0.13, 0.25), (6, 0.1, 0.7)]):
            for j in range(cnt):
                a = j * math.tau / cnt + layer * 0.3
                M = T(0.05, 0.05, 0.05) @ R('Z', a) @ R('Y', -lift) @ T(ln * 0.5, 0, 0) @ S(ln * 0.55, 0.035, 0.012)
                P.append(part(ico(1.0, 1, M), (0.98, 0.78, 0.86) if layer == 0 else (0.98, 0.92, 0.95), smooth=True))
        P.append(part(ico(0.03, 1, T(0.05, 0.05, 0.08)), (0.98, 0.84, 0.3)))
    export(name, P)


# ---------------------------------------------------------------- 主程式

BUILD = {
    "cabin": cabin,
    "red_hood": red_hood,
    "pine_a": lambda: pine("pine_a", [(0.3, 0.64, 0.6, 8), (0.66, 0.56, 0.49, 7), (0.98, 0.5, 0.38, 6), (1.28, 0.57, 0.26, 5)], 1),
    "pine_b": lambda: pine("pine_b", [(0.22, 0.56, 0.54, 8), (0.54, 0.5, 0.41, 7), (0.84, 0.51, 0.28, 5)], 2),
    "pine_c": lambda: pine("pine_c", [(0.4, 0.56, 0.47, 8), (0.72, 0.52, 0.41, 7), (1.02, 0.5, 0.34, 6), (1.31, 0.46, 0.26, 5), (1.58, 0.62, 0.18, 4)], 3),
    "round_a": lambda: round_tree("round_a", 4),
    "round_b": lambda: round_tree("round_b", 5, light=(0.64, 0.74, 0.34), dark=(0.26, 0.42, 0.17), scale=0.9),
    "bush_a": lambda: bush("bush_a", 6, True),
    "bush_b": lambda: bush("bush_b", 7, False),
    "fern": fern,
    "mushroom_red": lambda: mushrooms("mushroom_red", True),
    "mushroom_brown": lambda: mushrooms("mushroom_brown", False),
    "rock_moss_a": lambda: rock_moss("rock_moss_a", 8),
    "rock_moss_b": lambda: rock_moss("rock_moss_b", 9, sc=(1.0, 0.9, 0.8)),
    "rock_big": lambda: rock_moss("rock_big", 10, mossy=False, sc=(1.25, 1.1, 0.9)),
    "pebbles": pebbles,
    "flowers_white": lambda: flowers("flowers_white", (0.97, 0.96, 0.92), (0.98, 0.82, 0.25), 71),
    "flowers_yellow": lambda: flowers("flowers_yellow", (0.98, 0.84, 0.28), (0.9, 0.55, 0.15), 72),
    "flowers_purple": lambda: flowers("flowers_purple", (0.72, 0.56, 0.95), (0.98, 0.9, 0.5), 73),
    "stump": stump,
    "log": log,
    "reeds": reeds,
    "lily_pad": lambda: lily("lily_pad", False),
    "lily_flower": lambda: lily("lily_flower", True),
}

for name, fn in BUILD.items():
    if only and name not in only:
        continue
    clear()
    fn()
