# Genera la base de la máquina expendedora (vending_machine) en el .blend abierto.
#
# Se ejecuta dentro de Blender (por el MCP o desde el editor de texto):
#   ns = {"__name__": "vm_build"}; exec(compile(open(RUTA).read(), RUTA, "exec"), ns)
# Borra lo que generó antes (colección VendingMachine) y lo vuelve a crear, así se puede iterar.
# Después de retocar a mano en Blender, NO volver a correrlo: pisaría los cambios.
#
# Reglas que sigue (docs/arte.md): 1 unidad = 1 m, frente hacia −Y, origen en el centro de la base,
# una pieza por cosa que se toca/mueve/ilumina, nombres en PascalCase, atlas pixel art con filtro nearest.

import bpy
import bmesh
import math
import os
from mathutils import Vector, Matrix

COLL_NAME = "VendingMachine"
BLEND_DIR = os.path.dirname(bpy.data.filepath)
TEX_PATH = os.path.join(BLEND_DIR, "textures", "vending_machine_atlas.png")
PAD = 1  # píxeles de margen alrededor de cada isla UV

# ---------------------------------------------------------------------------
# Medidas (metros). Cambiarlas aquí y volver a correr el script.
# ---------------------------------------------------------------------------
DOOR_Y0, DOOR_Y1 = -0.40, -0.34      # grosor de la puerta (frente en −Y)
PANEL_Y0 = -0.42                     # el panel de controles sobresale 2 cm más que la puerta
WIN_X0, WIN_X1 = -0.53, 0.22         # hueco del vidrio
WIN_Z0, WIN_Z1 = 0.57, 1.86
IN_X0, IN_X1 = -0.555, 0.25          # interior donde van las espirales
SHELF_Y0, SHELF_Y1 = -0.235, 0.27    # estantes: del hueco de caída hasta el vórtice
ROW_TOPS = [1.605, 1.355, 1.105, 0.855, 0.605]  # superficie de cada estante, filas A..E
COLS = 4
COIL_R, COIL_W, COIL_PITCH, COIL_TURNS, COIL_SEG = 0.062, 0.0055, 0.07, 6.5, 6
COIL_Y = -0.228                      # frente de cada espiral (origen de Slot_XX)
TRAY_X0, TRAY_X1, TRAY_Z0, TRAY_Z1 = -0.44, 0.12, 0.16, 0.40

# ---------------------------------------------------------------------------
# Tipos de superficie: cada cara lleva uno; decide su color en el atlas,
# su densidad de píxeles (px por metro) y su material.
# ---------------------------------------------------------------------------
PT = {}


def _pt(name, density, mat="VM_Atlas"):
    PT[name] = (len(PT), density, mat)


for _args in [
    ("paint", 64), ("panel", 96), ("trim", 96), ("interior", 48), ("shelf", 64), ("label", 96),
    ("coil", 96), ("key_letter", 320), ("key_num", 320), ("key_func", 320), ("key_pay", 320),
    ("metal", 192), ("black", 64), ("pos", 192), ("light", 64, "VM_Glow"), ("sign", 160, "VM_Glow"),
    ("vortex", 96, "VM_Vortex"), ("magic", 128, "VM_Glow"), ("cardboard", 128), ("flap", 96),
    ("vent", 96), ("back", 24), ("button", 192), ("led", 192), ("magic_plate", 128),
]:
    _pt(*_args)
PT_BY_ID = {v[0]: k for k, v in PT.items()}


# ---------------------------------------------------------------------------
# Paletas (pixel art: pocos colores por material, de oscuro a claro)
# ---------------------------------------------------------------------------
def hexc(h):
    h = h.lstrip("#")
    return (int(h[0:2], 16) / 255, int(h[2:4], 16) / 255, int(h[4:6], 16) / 255)


def ramp(*hs):
    return [hexc(h) for h in hs]


R_PAINT = ramp("#101d24", "#1a313b", "#264853", "#386570", "#5d8a8c")
R_BARE = ramp("#5f6669", "#8f979a", "#c2c8c8")
R_RUST = ramp("#3a1a0e", "#6b3318", "#9a5426")
R_PANEL = ramp("#0e1014", "#171a20", "#22272f", "#323944")
R_MUSTARD = ramp("#4a3510", "#9a6f1c", "#d9a441", "#f2d27a")
R_TRIM = ramp("#08090b", "#121519", "#1d2126", "#2d333a")
R_INTERIOR = ramp("#050308", "#0c0714", "#160e24", "#231638", "#33214f")
R_METAL = ramp("#25282c", "#4a5056", "#7b848a", "#b3bcc0", "#e4eaea")
R_CHROME = ramp("#2b3034", "#5a6369", "#98a3a8", "#d5dddf", "#ffffff")
R_LABEL = ramp("#060709", "#0e1115", "#181c22", "#262b33")
R_BLACK = ramp("#050607", "#0d0f11", "#171a1d", "#24282c")
R_KEY_NUM = ramp("#3a342b", "#8f8572", "#c9bd9f", "#ece2c6")
R_KEY_LETTER = ramp("#4a3510", "#9a6f1c", "#d9a441", "#f2d27a")
R_KEY_FUNC = ramp("#25282c", "#4f565c", "#7d868c", "#adb6ba")
R_KEY_PAY = ramp("#0f2a17", "#2f6b3a", "#4fa35a", "#8fd67f")
R_POS = ramp("#0b0c0e", "#16181c", "#22252b", "#33373f")
R_POS_SCREEN = ramp("#07201f", "#12403c", "#1f6e64", "#3aa892")
R_LIGHT = ramp("#a7a184", "#d9d2ae", "#f4eed2", "#fffbea")
R_SIGN_BG = ramp("#09050f", "#130b20", "#1f1233", "#2d1b4a")
R_VORTEX = ramp("#000000", "#0b0214", "#25073d", "#4d136b", "#8a2fa3", "#d06ae0", "#ffc4ff")
R_MAGIC = ramp("#5a0f55", "#b02a96", "#ff5fd2", "#ffd0f4")
R_MAG_PLATE = ramp("#0d0812", "#1b1126", "#2b1d3d", "#3f2c57")
R_CARD = ramp("#4a3520", "#7a5a37", "#a5814f", "#c9a675")
R_FLAP = ramp("#0a0c0f", "#13171c", "#1d232a", "#2b333c")
R_RED = ramp("#2e0b0b", "#6e1a1a", "#b03030", "#e46a5a")
R_LED = ramp("#1f5a1c", "#4fd14a", "#b8ff9e")
GLYPH_DARK = hexc("#17130e")
GLYPH_LIGHT = hexc("#f3ecd2")

BAYER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]
LDIR = Vector((-0.35, -0.6, 0.72)).normalized()  # luz falsa para metales y espirales

# Letras 5×7 de las teclas (fila 0 = arriba). Símbolos en vez de palabras: el modelo no se traduce.
GLYPHS = {
    "A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
    "B": ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
    "C": ["01110", "10001", "10000", "10000", "10000", "10001", "01110"],
    "D": ["11110", "10001", "10001", "10001", "10001", "10001", "11110"],
    "E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
    "0": ["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
    "1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
    "2": ["01110", "10001", "00001", "00010", "00100", "01000", "11111"],
    "3": ["11110", "00001", "00001", "01110", "00001", "00001", "11110"],
    "4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
    "5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
    "6": ["00110", "01000", "10000", "11110", "10001", "10001", "01110"],
    "7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
    "8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
    "9": ["01110", "10001", "10001", "01111", "00001", "00010", "01100"],
    "<": ["00010", "00100", "01000", "10000", "01000", "00100", "00010"],
    "+": ["00000", "00100", "00100", "11111", "00100", "00100", "00000"],
    "$": ["00100", "01111", "10100", "01110", "00101", "11110", "00100"],
}
# Íconos 7×7 del letrero (sin texto: el nombre del juego todavía puede cambiar)
ICONS = [
    ["0001000", "0001000", "1111111", "0111110", "0011100", "0110110", "1100011"],  # estrella
    ["0111110", "1010101", "1000001", "1011101", "1000001", "1000001", "0111110"],  # bolsa
    ["0111110", "1000001", "1011101", "1010101", "1011001", "1000010", "0111100"],  # espiral
]
ICON_COLORS = [ramp("#ff5fd2", "#ffd0f4"), ramp("#d9a441", "#f2d27a"), ramp("#3fd0d0", "#bff7f2")]
ARROW = ["01110", "01110", "11111", "01110", "00100"]

# Calcomanías: '.' transparente, el resto es un índice de su paleta
STICKERS = [
    dict(pt="paint", axis=1, cu=-0.05, cv=1.40, D=64,  # estrella en el costado izquierdo
         bmp=[".0000000.", "000010000", "000111000", "011111110", "001111100",
              "001101100", "011000110", "000000000", ".0000000."],
         pal={"0": hexc("#e9e0c8"), "1": hexc("#e8b93a")}),
    dict(pt="panel", axis=3, cu=0.50, cv=0.40, D=96,  # carita en la parte baja del panel
         bmp=["..11111..", ".1111111.", "112111211", "111111111", "121111121",
              "112222211", "111111111", ".1111111.", "..11111.."],
         pal={"1": hexc("#e8c23a"), "2": hexc("#2a1f10")}),
    dict(pt="paint", axis=3, cu=-0.33, cv=0.49, D=64,  # nota de papel pegada en la puerta
         bmp=["0000000000", "0220222020", "0000000000", "0222022200", "0000000000", "020220222.", "00000000.."],
         pal={"0": hexc("#e6dcc0"), "2": hexc("#5a5a6a")}),
]


# ---------------------------------------------------------------------------
# Piezas (cada una termina siendo un objeto) y elementos (cajas/cilindros con su marco local)
# ---------------------------------------------------------------------------
class Part:
    def __init__(self, name, origin=(0, 0, 0), own_uv=False, mat_override=None):
        self.name = name
        self.origin = Vector(origin)
        self.own_uv = own_uv            # pantallas y vidrio: UV 0..1 propia, sin atlas
        self.mat_override = mat_override
        self.bm = bmesh.new()
        self.lp = self.bm.faces.layers.int.new("ptype")
        self.le = self.bm.faces.layers.int.new("elem")
        self.uv = self.bm.loops.layers.uv.new("UVMap")


PARTS = {}
ELEMS = []


def part(name, origin=(0, 0, 0), **kw):
    if name not in PARTS:
        PARTS[name] = Part(name, origin, **kw)
    return PARTS[name]


def new_elem(c, s, R, info=None):
    ELEMS.append(dict(c=Vector(c), s=Vector(s), R=R.copy(), Rt=R.transposed(), info=info or {}))
    return len(ELEMS) - 1


def tag(p, faces, ptype, elem):
    pid = PT[ptype][0]
    for f in faces:
        f[p.lp] = pid
        f[p.le] = elem


def add_box(p, ptype, mn, mx, bevel=0.0, rot=None, info=None):
    """Caja de mn a mx (coordenadas del mundo). bevel = chaflán de 1 segmento (los «bordes cortados»)."""
    mn, mx = Vector(mn), Vector(mx)
    c, s = (mn + mx) / 2, mx - mn
    R = rot if rot is not None else Matrix.Identity(3)
    bm = p.bm
    # El chaflán reemplaza las caras originales por caras nuevas: por eso se buscan
    # las caras de la caja como «todas las que no existían antes», no guardando las originales.
    before = set(bm.faces)
    verts = bmesh.ops.create_cube(bm, size=1.0)["verts"]
    for v in verts:
        v.co = Vector((v.co.x * s.x, v.co.y * s.y, v.co.z * s.z))
    if bevel > 0:
        edges = list({e for v in verts for e in v.link_edges})
        bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=1, affect="EDGES",
                        profile=0.5, clamp_overlap=True)
    faces = {f for f in bm.faces if f not in before}
    for v in {v for f in faces for v in f.verts}:
        v.co = R @ v.co + c
    tag(p, faces, ptype, new_elem(c, s, R, info))
    return faces


def add_cyl_y(p, ptype, center, radius, depth, segs=8, info=None):
    """Cilindro con el eje en Y (botones redondos)."""
    bm = p.bm
    verts = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs,
                                  radius1=radius, radius2=radius, depth=depth)["verts"]
    R = Matrix.Rotation(math.pi / 2, 3, "X") @ Matrix.Rotation(math.pi / segs, 3, "Z")
    c = Vector(center)
    for v in verts:
        v.co = R @ v.co + c
    faces = {f for v in verts for f in v.link_faces}
    tag(p, faces, ptype, new_elem(c, Vector((radius * 2, depth, radius * 2)), Matrix.Identity(3), info))
    return faces


def add_plane_front(p, ptype, x0, x1, z0, z1, y):
    """Plano que mira a −Y (vidrio y pantallas), con UV 0..1."""
    bm = p.bm
    vs = [bm.verts.new((x0, y, z0)), bm.verts.new((x1, y, z0)), bm.verts.new((x1, y, z1)), bm.verts.new((x0, y, z1))]
    f = bm.faces.new(vs)
    for loop, uv in zip(f.loops, [(0, 0), (1, 0), (1, 1), (0, 1)]):
        loop[p.uv].uv = uv
    tag(p, [f], ptype, new_elem(((x0 + x1) / 2, y, (z0 + z1) / 2), (x1 - x0, 0, z1 - z0), Matrix.Identity(3)))
    return f


def add_open_box(p, ptype, mn, mx):
    """Caja sin tapa arriba ni adelante, con las caras hacia adentro (la bandeja)."""
    faces = add_box(p, ptype, mn, mx)
    for f in faces:
        f.normal_update()
    kill = [f for f in faces if f.normal.z > 0.9 or f.normal.y < -0.9]
    keep = [f for f in faces if f not in kill]
    bmesh.ops.delete(p.bm, geom=kill, context="FACES_ONLY")
    bmesh.ops.reverse_faces(p.bm, faces=keep)


def build_coil(p, ptype):
    """Espiral de alambre (sección triangular) a lo largo de +Y desde el origen; la punta queda abajo."""
    bm = p.bm
    n = int(round(COIL_TURNS * COIL_SEG))
    rings = []
    for i in range(n + 1):
        a = -math.pi / 2 + 2 * math.pi * i / COIL_SEG
        radial = Vector((math.cos(a), 0, math.sin(a)))
        center = radial * COIL_R + Vector((0, COIL_PITCH * i / COIL_SEG, 0))
        ring = []
        for k in range(3):
            t = 2 * math.pi * k / 3
            ring.append(bm.verts.new(center + radial * (math.cos(t) * COIL_W) + Vector((0, math.sin(t) * COIL_W, 0))))
        rings.append(ring)
    faces = []
    for i in range(n):
        for k in range(3):
            faces.append(bm.faces.new((rings[i][k], rings[i][(k + 1) % 3], rings[i + 1][(k + 1) % 3], rings[i + 1][k])))
    faces.append(bm.faces.new(rings[0]))
    faces.append(bm.faces.new(rings[-1]))
    bmesh.ops.recalc_face_normals(bm, faces=faces)
    tag(p, faces, ptype, new_elem((0, 0, 0), (COIL_R * 2, COIL_PITCH * COIL_TURNS, COIL_R * 2), Matrix.Identity(3)))


def build_vortex(p, cx, cz, rx, rz, y_rim, y_center, rings=6, segs=16):
    """Embudo elíptico retorcido que se hunde hacia el fondo: el agujero negro de donde salen los snacks."""
    bm = p.bm
    loops = []
    for k in range(rings):
        t = k / rings
        sc = (1 - t) ** 0.85
        y = y_rim + (y_center - y_rim) * t ** 0.7
        tw = t * 1.3  # cada anillo gira un poco: se lee como remolino
        loops.append([bm.verts.new((cx + rx * sc * math.cos(2 * math.pi * i / segs + tw), y,
                                    cz + rz * sc * math.sin(2 * math.pi * i / segs + tw))) for i in range(segs)])
    center = bm.verts.new((cx, y_center, cz))
    faces = []
    for k in range(rings - 1):
        for i in range(segs):
            j = (i + 1) % segs
            faces.append(bm.faces.new((loops[k][i], loops[k][j], loops[k + 1][j], loops[k + 1][i])))
    for i in range(segs):
        faces.append(bm.faces.new((loops[-1][i], loops[-1][(i + 1) % segs], center)))
    for f in faces:
        f.normal_update()
        if f.normal.y > 0:
            f.normal_flip()
    tag(p, faces, "vortex", new_elem((cx, (y_rim + y_center) / 2, cz), (rx * 2, y_center - y_rim, rz * 2),
                                     Matrix.Identity(3), dict(cx=cx, cz=cz, rx=rx, rz=rz)))


# ---------------------------------------------------------------------------
# Geometría
# ---------------------------------------------------------------------------
def col_center(i):
    w = (IN_X1 - IN_X0) / COLS
    return IN_X0 + w * (i + 0.5)


def build():
    cab = part("Cabinet")

    # --- Patas (una delantera calzada con un cartón doblado: la máquina está un poco coja) ---
    add_box(cab, "cardboard", (-0.565, -0.385, 0.0), (-0.465, -0.295, 0.006),
            rot=Matrix.Rotation(math.radians(14), 3, "Z"))
    add_box(cab, "black", (-0.55, -0.37, 0.006), (-0.48, -0.30, 0.05), bevel=0.006)
    add_box(cab, "black", (0.48, -0.37, 0.0), (0.55, -0.30, 0.05), bevel=0.006)
    add_box(cab, "black", (-0.55, 0.30, 0.0), (-0.48, 0.37, 0.05), bevel=0.006)
    add_box(cab, "black", (0.48, 0.30, 0.0), (0.55, 0.37, 0.05), bevel=0.006)

    # --- Carcasa ---
    add_box(cab, "paint", (-0.60, -0.34, 0.05), (-0.56, 0.40, 1.975), bevel=0.012)   # costado izquierdo
    add_box(cab, "paint", (0.56, -0.34, 0.05), (0.60, 0.40, 1.975), bevel=0.012)     # costado derecho
    add_box(cab, "paint", (-0.61, -0.425, 1.975), (0.61, 0.405, 2.01), bevel=0.01)   # tapa de arriba con ceja
    add_box(cab, "back", (-0.56, 0.39, 0.05), (0.56, 0.40, 1.975))                   # espalda
    add_box(cab, "black", (-0.56, -0.34, 0.05), (0.56, 0.39, 0.06))                  # piso de abajo

    # --- Interior oscuro (forros para que no se vea la pintura de afuera) ---
    add_box(cab, "interior", (-0.56, -0.34, 1.89), (0.25, 0.39, 1.975))              # techo
    add_box(cab, "interior", (-0.56, -0.235, 0.555), (0.25, 0.39, 0.575))            # piso de los estantes
    add_box(cab, "interior", (-0.56, -0.34, 0.555), (TRAY_X0, -0.235, 0.575))        # piso del hueco de caída
    add_box(cab, "interior", (TRAY_X1, -0.34, 0.555), (0.25, -0.235, 0.575))
    add_box(cab, "interior", (0.25, -0.34, 0.555), (0.27, 0.39, 1.89))               # pared que separa el panel
    add_box(cab, "interior", (-0.56, -0.34, 0.575), (-0.555, 0.385, 1.89))           # forro izquierdo
    add_box(cab, "interior", (-0.555, 0.385, 0.575), (0.25, 0.39, 1.89))             # forro del fondo

    # --- Puerta: marco alrededor del vidrio y de la bandeja ---
    y0, y1 = DOOR_Y0, DOOR_Y1
    add_box(cab, "paint", (-0.60, y0, 0.05), (WIN_X0, y1, 1.975), bevel=0.01)        # larguero izquierdo
    add_box(cab, "paint", (WIN_X0, y0, WIN_Z1), (WIN_X1, y1, 1.975), bevel=0.01)     # travesaño de arriba
    add_box(cab, "paint", (WIN_X0, y0, TRAY_Z1), (WIN_X1, y1, WIN_Z0), bevel=0.01)   # entre vidrio y bandeja
    add_box(cab, "vent", (WIN_X0, y0, 0.05), (WIN_X1, y1, TRAY_Z0), bevel=0.01)      # rejilla de abajo
    add_box(cab, "paint", (WIN_X0, y0, TRAY_Z0), (TRAY_X0, y1, TRAY_Z1), bevel=0.006)
    add_box(cab, "paint", (TRAY_X1, y0, TRAY_Z0), (WIN_X1, y1, TRAY_Z1), bevel=0.006)
    # Burlete de goma alrededor del vidrio
    gy0, gy1 = -0.378, -0.362
    add_box(cab, "black", (WIN_X0, gy0, WIN_Z0), (WIN_X0 + 0.01, gy1, WIN_Z1))
    add_box(cab, "black", (WIN_X1 - 0.01, gy0, WIN_Z0), (WIN_X1, gy1, WIN_Z1))
    add_box(cab, "black", (WIN_X0, gy0, WIN_Z0), (WIN_X1, gy1, WIN_Z0 + 0.01))
    add_box(cab, "black", (WIN_X0, gy0, WIN_Z1 - 0.01), (WIN_X1, gy1, WIN_Z1))

    # --- Panel de controles (derecha) ---
    add_box(cab, "panel", (WIN_X1, PANEL_Y0, 0.05), (0.60, y1, 1.975), bevel=0.012)
    py = PANEL_Y0
    # Marco de la pantalla grande del carrito
    sx0, sx1, sz0, sz1, b = 0.275, 0.545, 1.50, 1.80, 0.015
    for mn, mx in [((sx0 - b, py - 0.015, sz1), (sx1 + b, py, sz1 + b)),
                   ((sx0 - b, py - 0.015, sz0 - b), (sx1 + b, py, sz0)),
                   ((sx0 - b, py - 0.015, sz0), (sx0, py, sz1)),
                   ((sx1, py - 0.015, sz0), (sx1 + b, py, sz1))]:
        add_box(cab, "trim", mn, mx, bevel=0.004)
    # Marco de la pantalla chica (lo tecleado)
    cx0, cx1, cz0, cz1, b = 0.33, 0.51, 1.40, 1.445, 0.01
    for mn, mx in [((cx0 - b, py - 0.012, cz1), (cx1 + b, py, cz1 + b)),
                   ((cx0 - b, py - 0.012, cz0 - b), (cx1 + b, py, cz0)),
                   ((cx0 - b, py - 0.012, cz0), (cx0, py, cz1)),
                   ((cx1, py - 0.012, cz0), (cx1 + b, py, cz1))]:
        add_box(cab, "trim", mn, mx, bevel=0.003)
    # Base del teclado
    add_box(cab, "trim", (0.312, py - 0.006, 1.166), (0.528, py, 1.392), bevel=0.003)

    # Pago (decorativo): monedas, billetes, POS y devolución
    add_box(cab, "metal", (0.31, py - 0.01, 1.02), (0.38, py, 1.12), bevel=0.003)             # placa de monedas
    add_box(cab, "black", (0.341, py - 0.012, 1.045), (0.349, py - 0.01, 1.095))              # ranura de monedas
    add_box(cab, "black", (0.40, py - 0.025, 1.00), (0.54, py, 1.125), bevel=0.004)           # lector de billetes
    add_box(cab, "metal", (0.412, py - 0.032, 1.068), (0.528, py - 0.025, 1.096), bevel=0.002)
    add_box(cab, "black", (0.42, py - 0.0335, 1.077), (0.52, py - 0.032, 1.087))              # boca del billete
    add_box(cab, "led", (0.505, py - 0.028, 1.035), (0.515, py - 0.025, 1.045))               # luz verde
    add_box(cab, "pos", (0.36, py - 0.05, 0.775), (0.49, py, 0.945), bevel=0.006,             # terminal de tarjeta
            rot=Matrix.Rotation(math.radians(-12), 3, "X"))
    add_cyl_y(cab, "button", (0.515, py - 0.006, 0.735), 0.018, 0.012, segs=8)                # botón de devolución
    add_box(cab, "metal", (0.295, py - 0.012, 0.625), (0.405, py, 0.705), bevel=0.003)        # cajita de monedas
    add_box(cab, "black", (0.305, py - 0.0125, 0.635), (0.395, py - 0.012, 0.695))

    # --- Estantes, etiquetas y separadores ---
    w = (IN_X1 - IN_X0) / COLS
    for zt in ROW_TOPS:
        add_box(cab, "shelf", (IN_X0, SHELF_Y0, zt - 0.012), (IN_X1, SHELF_Y1, zt), bevel=0.002)
        add_box(cab, "label", (IN_X0, SHELF_Y0 - 0.01, zt - 0.04), (IN_X1, SHELF_Y0 + 0.003, zt + 0.012), bevel=0.003)
        for i in range(1, COLS):
            x = IN_X0 + w * i
            add_box(cab, "shelf", (x - 0.002, SHELF_Y0 + 0.005, zt), (x + 0.002, SHELF_Y1 - 0.01, zt + 0.035))

    # --- Piezas separadas ---
    # Vidrio
    win = part("Window", ((WIN_X0 + WIN_X1) / 2, -0.37, (WIN_Z0 + WIN_Z1) / 2), own_uv=True, mat_override="VM_Glass")
    add_plane_front(win, "trim", WIN_X0, WIN_X1, WIN_Z0, WIN_Z1, -0.37)

    # Pantallas: plano propio, Godot dibuja el texto encima
    cs = part("CartScreen", ((sx0 + sx1) / 2, py - 0.0015, (sz0 + sz1) / 2), own_uv=True, mat_override="VM_Screen")
    add_plane_front(cs, "trim", sx0, sx1, sz0, sz1, py - 0.0015)
    ks = part("CodeScreen", ((cx0 + cx1) / 2, py - 0.0012, (cz0 + cz1) / 2), own_uv=True, mat_override="VM_Screen")
    add_plane_front(ks, "trim", cx0, cx1, cz0, cz1, py - 0.0012)

    # Teclado: una pieza por tecla, origen en el centro de su cara de atrás
    layout = [["A", "1", "2", "3"], ["B", "4", "5", "6"], ["C", "7", "8", "9"], ["D", "<", "0", "+"], ["E", "$"]]
    names = {"<": "Key_Back", "+": "Key_Add", "$": "Key_Pay"}
    kw, kh, gap = 0.042, 0.034, 0.008
    kx0, ktop, kback = 0.324, 1.38, py - 0.006
    for r, row in enumerate(layout):
        for c, ch in enumerate(row):
            x0 = kx0 + c * (kw + gap)
            x1 = x0 + (kw * 3 + gap * 2 if ch == "$" else kw)
            z1 = ktop - r * (kh + gap)
            z0 = z1 - kh
            if ch in "ABCDE":
                pt = "key_letter"
            elif ch in "<+":
                pt = "key_func"
            elif ch == "$":
                pt = "key_pay"
            else:
                pt = "key_num"
            name = names.get(ch, "Key_" + ch)
            k = part(name, ((x0 + x1) / 2, kback, (z0 + z1) / 2))
            add_box(k, pt, (x0, kback - 0.014, z0), (x1, kback, z1), bevel=0.003, info=dict(glyph=ch))

    # Espirales: una malla compartida ("Coil") para las 20 casillas
    coil = part("Coil")
    build_coil(coil, "coil")

    # Bandeja y su tapa (bisagra abajo)
    tray = part("Tray", ((TRAY_X0 + TRAY_X1) / 2, -0.39, 0.15))
    add_open_box(tray, "black", (TRAY_X0, -0.39, 0.15), (TRAY_X1, -0.22, WIN_Z0))
    flap = part("TrayFlap", ((TRAY_X0 + TRAY_X1) / 2, -0.38, TRAY_Z0 + 0.005))
    add_box(flap, "flap", (TRAY_X0 + 0.005, -0.385, TRAY_Z0 + 0.005), (TRAY_X1 - 0.005, -0.375, TRAY_Z1 - 0.005),
            bevel=0.003)

    # Letrero de arriba (se ilumina)
    sign = part("Sign", ((-0.50 + 0.19) / 2, -0.405, 1.9225))
    add_box(sign, "sign", (-0.50, -0.41, 1.885), (0.19, -0.40, 1.96), bevel=0.004)

    # Luz interior (tubo debajo del travesaño de arriba)
    light = part("InteriorLight", ((-0.52 + 0.21) / 2, -0.32, 1.855))
    add_box(light, "light", (-0.52, -0.33, 1.845), (0.21, -0.31, 1.865), bevel=0.004)

    # Vórtice del fondo (gira sobre su centro)
    vcx, vcz = (IN_X0 + IN_X1) / 2, (0.575 + 1.89) / 2
    vortex = part("Vortex", (vcx, 0.29, vcz))
    build_vortex(vortex, vcx, vcz, 0.39, 0.64, 0.29, 0.38)

    # Ranura mágica en el costado derecho (reciclar tazos a Brillos)
    ms = part("MagicSlot", (0.60, -0.02, 1.11))
    add_box(ms, "magic_plate", (0.60, -0.12, 1.04), (0.614, 0.08, 1.18), bevel=0.004)
    add_box(ms, "magic", (0.614, -0.09, 1.10), (0.618, 0.05, 1.118))


# ---------------------------------------------------------------------------
# UV: cada grupo de caras vecinas que miran al mismo lado es una isla,
# proyectada en plano con su densidad y acomodada en el atlas alineada a píxeles.
# ---------------------------------------------------------------------------
def dominant_axis(n):
    ax = max(range(3), key=lambda i: abs(n[i]))
    return ax * 2 + (0 if n[ax] >= 0 else 1)  # 0:+X 1:−X 2:+Y 3:−Y 4:+Z 5:−Z


def proj(axis, co):
    # u va hacia la derecha mirando la cara desde afuera, v hacia arriba (las letras no salen al revés)
    x, y, z = co
    if axis == 0:
        return (y, z)
    if axis == 1:
        return (-y, z)
    if axis == 2:
        return (-x, z)
    if axis == 3:
        return (x, z)
    if axis == 4:
        return (x, y)
    return (x, -y)


def make_islands():
    islands = []
    for p in PARTS.values():
        if p.own_uv:
            continue
        bm = p.bm
        bm.normal_update()
        key = {f: (dominant_axis(f.normal), f[p.lp]) for f in bm.faces}
        seen = set()
        for f in bm.faces:
            if f in seen:
                continue
            k = key[f]
            stack, group = [f], []
            seen.add(f)
            while stack:
                g = stack.pop()
                group.append(g)
                for e in g.edges:
                    for h in e.link_faces:
                        if h not in seen and key[h] == k:
                            seen.add(h)
                            stack.append(h)
            axis, pid = k
            D = PT[PT_BY_ID[pid]][1]
            us, vs = [], []
            for g in group:
                for v in g.verts:
                    u, w = proj(axis, v.co)
                    us.append(u)
                    vs.append(w)
            umin, vmin = min(us), min(vs)
            wpx = max(1, math.ceil((max(us) - umin) * D - 1e-6))
            hpx = max(1, math.ceil((max(vs) - vmin) * D - 1e-6))
            islands.append(dict(p=p, faces=group, axis=axis, D=D, umin=umin, vmin=vmin,
                                w=wpx + 2 * PAD, h=hpx + 2 * PAD))
    return islands


def pack(islands, size):
    x = y = rowh = 0
    for isl in sorted(islands, key=lambda i: (-i["h"], -i["w"])):
        if x + isl["w"] > size:
            x, y, rowh = 0, y + rowh, 0
        if y + isl["h"] > size:
            return False
        isl["ox"], isl["oy"] = x, y
        x += isl["w"]
        rowh = max(rowh, isl["h"])
    return True


def assign_uvs(islands, size):
    for isl in islands:
        p = isl["p"]
        for f in isl["faces"]:
            for loop in f.loops:
                u, v = proj(isl["axis"], loop.vert.co)
                loop[p.uv].uv = ((isl["ox"] + PAD + (u - isl["umin"]) * isl["D"]) / size,
                                 (isl["oy"] + PAD + (v - isl["vmin"]) * isl["D"]) / size)


# ---------------------------------------------------------------------------
# Pintura procedural del atlas (pixel art con dithering ordenado)
# ---------------------------------------------------------------------------
def h3(x, y, z, s=0):
    n = (x * 73856093 ^ y * 19349663 ^ z * 83492791 ^ s * 2654435761) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0


def vnoise(px, py, pz, scale, s=0):
    x, y, z = px * scale, py * scale, pz * scale
    ix, iy, iz = math.floor(x), math.floor(y), math.floor(z)
    fx, fy, fz = x - ix, y - iy, z - iz
    fx, fy, fz = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy), fz * fz * (3 - 2 * fz)

    def lerp(a, b, t):
        return a + (b - a) * t

    c = [[[h3(ix + i, iy + j, iz + k, s) for k in (0, 1)] for j in (0, 1)] for i in (0, 1)]
    return lerp(lerp(lerp(c[0][0][0], c[0][0][1], fz), lerp(c[0][1][0], c[0][1][1], fz), fy),
                lerp(lerp(c[1][0][0], c[1][0][1], fz), lerp(c[1][1][0], c[1][1][1], fz), fy), fx)


def pick(r, s, x, y):
    s = 0.0 if s < 0 else (1.0 if s > 1 else s)
    v = s * (len(r) - 1)
    i = int(v)
    if v - i > (BAYER[y & 3][x & 3] + 0.5) / 16 and i < len(r) - 1:
        i += 1
    return r[i]


def local(el, p):
    return el["Rt"] @ (p - el["c"])


def sticker(pt, axis, p):
    for st in STICKERS:
        if st["pt"] != pt or st["axis"] != axis:
            continue
        u, v = proj(axis, p)
        bmp = st["bmp"]
        gx = math.floor((u - st["cu"]) * st["D"] + len(bmp[0]) / 2)
        gy = math.floor((st["cv"] - v) * st["D"] + len(bmp) / 2)
        if 0 <= gy < len(bmp) and 0 <= gx < len(bmp[0]) and bmp[gy][gx] != ".":
            return st["pal"][bmp[gy][gx]]
    return None


def shade(pt, p, n, el, x, y):
    D = PT[pt][1]
    ix, iy, iz = math.floor(p.x * D), math.floor(p.y * D), math.floor(p.z * D)
    rnd = h3(ix, iy, iz, 7)
    lf = vnoise(p.x, p.y, p.z, 5.0)
    ax = max(abs(n.x), abs(n.y), abs(n.z))
    edge = ax < 0.9                        # cara de chaflán: se aclara, así se leen los bordes cortados
    axis = dominant_axis(n)
    light = 0.08 if n.z > 0.9 else (-0.15 if n.z < -0.9 else 0.0)
    # Variación suave (manchas grandes) + muy poco ruido por píxel: que se lea pintado, no granulado
    common = (lf - 0.5) * 0.22 + (rnd - 0.5) * 0.06 + light + (0.28 if edge else 0.0)
    front = n.y < -0.95

    if pt in ("paint", "back", "vent"):
        if pt == "vent" and front:
            l = local(el, p)
            gx = math.floor((l.x + el["s"].x / 2) * D)
            gz = math.floor((l.z + el["s"].z / 2) * D)
            W, H = round(el["s"].x * D), round(el["s"].z * D)
            if 3 <= gx < W - 3 and 2 <= gz < H - 2 and gz % 3 != 0:
                return pick(R_BLACK, 0.15 + rnd * 0.2, x, y)
        if not edge:
            st = sticker("paint", axis, p)
            if st:
                return st
        if pt == "back":
            return pick(R_PAINT, 0.35 + (rnd - 0.5) * 0.1, x, y)
        if edge and rnd > 0.93:
            return pick(R_BARE, 0.3 + rnd * 0.5, x, y)  # pintura saltada en algunas aristas
        if rnd > 0.997:
            return pick(R_BARE, rnd, x, y)
        if p.z < 0.2 and lf > 0.62 and rnd > 0.5:
            return pick(R_RUST, rnd, x, y)          # óxido solo abajo, en manchas
        grime = max(0.0, 0.4 - p.z) / 0.4 * 0.35
        return pick(R_PAINT, 0.55 + common - grime, x, y)

    if pt == "panel":
        if front and 0.228 <= p.x <= 0.242:
            return pick(R_MUSTARD, 0.6 + (rnd - 0.5) * 0.3, x, y)   # franja de color a la izquierda del panel
        if not edge:
            st = sticker("panel", axis, p)
            if st:
                return st
        if edge and rnd > 0.94:
            return pick(R_BARE, 0.3 + rnd * 0.4, x, y)
        grime = max(0.0, 0.4 - p.z) / 0.4 * 0.3
        # Base cerca de un color de la paleta (no a la mitad entre dos): si no, el tramado sale en damero
        return pick(R_PANEL, 0.36 + common - grime, x, y)

    if pt == "trim":
        return pick(R_TRIM, 0.38 + common, x, y)

    if pt == "interior":
        depth = (p.y + 0.34) / 0.73
        return pick(R_INTERIOR, 0.75 - depth * 0.6 + (lf - 0.5) * 0.2 + (rnd - 0.5) * 0.1, x, y)

    if pt == "shelf":
        # Metal oscuro y casi liso: los snacks tienen que resaltar encima
        stripe = (iy if abs(n.z) > 0.9 else iz) % 3 * 0.03
        return pick(R_METAL, 0.3 + (lf - 0.5) * 0.12 + stripe + light + (0.3 if edge else 0), x, y)

    if pt == "label":
        return pick(R_LABEL, 0.35 + rnd * 0.15 + (0.35 if edge else 0), x, y)

    if pt in ("coil", "metal", "button"):
        lit = max(0.0, n.dot(LDIR))
        s = 0.3 + 0.6 * lit + (rnd - 0.5) * 0.15 + (0.2 if edge else 0)
        return pick({"coil": R_CHROME, "metal": R_METAL, "button": R_RED}[pt], s, x, y)

    if pt.startswith("key_"):
        r = {"key_letter": R_KEY_LETTER, "key_num": R_KEY_NUM, "key_func": R_KEY_FUNC, "key_pay": R_KEY_PAY}[pt]
        if front:
            l = local(el, p)
            bmp = GLYPHS[el["info"]["glyph"]]
            gx = math.floor(l.x * D + 2.5)
            gy = math.floor(-l.z * D + 3.5)
            if 0 <= gx < 5 and 0 <= gy < 7 and bmp[gy][gx] == "1":
                return GLYPH_LIGHT if pt == "key_pay" else GLYPH_DARK
            return pick(r, 0.62 + (rnd - 0.5) * 0.12, x, y)
        return pick(r, 0.85 if edge else 0.3 + (rnd - 0.5) * 0.1, x, y)

    if pt == "black":
        return pick(R_BLACK, 0.35 + (rnd - 0.5) * 0.15 + (0.35 if edge else 0), x, y)

    if pt == "pos":
        l = local(el, p)
        s3 = el["s"]
        if l.y < -s3.y / 2 + 0.002:  # cara de enfrente (inclinada)
            u, w = l.x / s3.x + 0.5, l.z / s3.z + 0.5
            if 0.14 < u < 0.86 and 0.6 < w < 0.88:
                return pick(R_POS_SCREEN, 0.4 + (math.floor(l.z * D) % 2) * 0.2 + rnd * 0.1, x, y)
            if 0.14 < u < 0.86 and 0.1 < w < 0.52:
                gx = math.floor((l.x + s3.x / 2) * D)
                gz = math.floor((l.z + s3.z / 2) * D)
                if gx % 4 != 0 and gz % 4 != 0:
                    return pick(R_KEY_FUNC, 0.55 + rnd * 0.2, x, y)
                return pick(R_POS, 0.15, x, y)
            if w > 0.93:
                return pick(R_BLACK, 0.1, x, y)
        return pick(R_POS, 0.4 + common, x, y)

    if pt == "light":
        return pick(R_LIGHT, 0.75 + (rnd - 0.5) * 0.2 - (0.2 if not front else 0), x, y)

    if pt == "sign":
        if front:
            l = local(el, p)
            W, H = round(el["s"].x * D), round(el["s"].z * D)
            gx = math.floor((l.x + el["s"].x / 2) * D)
            gz = math.floor((el["s"].z / 2 - l.z) * D)
            if gx <= 1 or gx >= W - 2 or gz <= 0 or gz >= H - 1:
                return pick(R_MUSTARD, 0.7, x, y)
            cell = (gx - 5) // 16
            cx = (gx - 5) % 16
            if gx >= 5 and cx < 7 and 2 <= gz < 9:
                bmp = ICONS[cell % 3]
                if bmp[gz - 2][cx] == "1":
                    return pick(ICON_COLORS[cell % 3], 0.3 + rnd * 0.7, x, y)
            if cx == 11 and gz == 5:
                return pick(R_SIGN_BG, 1.0, x, y)
            return pick(R_SIGN_BG, 0.25 + (1 - gz / max(H, 1)) * 0.3 + (rnd - 0.5) * 0.1, x, y)
        return pick(R_TRIM, 0.4 + common, x, y)

    if pt == "vortex":
        info = el["info"]
        dx = (p.x - info["cx"]) / info["rx"]
        dz = (p.z - info["cz"]) / info["rz"]
        r = math.sqrt(dx * dx + dz * dz)
        a = math.atan2(dz, dx)
        if rnd > 0.993 and r > 0.2:
            return hexc("#ffffff")  # chispas
        if r < 0.12:
            return R_VORTEX[0]
        spiral = math.sin(3 * a + 11 * r)
        s = 0.12 + 0.5 * r + 0.22 * spiral * r + (rnd - 0.5) * 0.12
        if r > 0.86:
            s += 0.3
        return pick(R_VORTEX, s, x, y)

    if pt == "magic":
        return pick(R_MAGIC, 0.55 + (rnd - 0.5) * 0.5, x, y)

    if pt == "magic_plate":
        if n.x > 0.95:
            l = local(el, p)
            W, H = round(el["s"].y * D), round(el["s"].z * D)
            gx = math.floor((l.y + el["s"].y / 2) * D)
            gz = math.floor((l.z + el["s"].z / 2) * D)
            if gx in (2, W - 3) or gz in (2, H - 3):
                return pick(R_MAGIC, 0.2 + rnd * 0.3, x, y)   # borde de runas
        return pick(R_MAG_PLATE, 0.4 + common, x, y)

    if pt == "cardboard":
        return pick(R_CARD, 0.5 + common, x, y)

    if pt == "flap":
        if front:
            l = local(el, p)
            gx = math.floor(l.x * D + 2.5)
            gy = math.floor(-(l.z - 0.04) * D + 2.5)
            if 0 <= gx < 5 and 0 <= gy < 5 and ARROW[gy][gx] == "1":
                return pick(R_MUSTARD, 0.55 + rnd * 0.3, x, y)
            return pick(R_FLAP, 0.35 + (l.z / el["s"].z + 0.5) * 0.35 + (rnd - 0.5) * 0.1, x, y)
        return pick(R_FLAP, 0.4 + common, x, y)

    if pt == "led":
        return pick(R_LED, 0.7 + rnd * 0.3, x, y)

    return (1.0, 0.0, 1.0)  # magenta = tipo sin pintar (no debería verse)


def paint(islands, size):
    buf = [0.0] * (size * size * 4)
    filled = bytearray(size * size)

    for isl in islands:
        p = isl["p"]
        for f in isl["faces"]:
            pt = PT_BY_ID[f[p.lp]]
            el = ELEMS[f[p.le]]
            n = f.normal.copy()
            pts = [(l[p.uv].uv.x * size, l[p.uv].uv.y * size, l.vert.co.copy()) for l in f.loops]
            for t in range(1, len(pts) - 1):
                a, b, c = pts[0], pts[t], pts[t + 1]
                den = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
                if abs(den) < 1e-12:
                    continue
                x0 = max(0, int(math.floor(min(a[0], b[0], c[0]))))
                x1 = min(size, int(math.ceil(max(a[0], b[0], c[0]))))
                y0 = max(0, int(math.floor(min(a[1], b[1], c[1]))))
                y1 = min(size, int(math.ceil(max(a[1], b[1], c[1]))))
                for yy in range(y0, y1):
                    cy = yy + 0.5
                    for xx in range(x0, x1):
                        cx = xx + 0.5
                        w0 = ((b[1] - c[1]) * (cx - c[0]) + (c[0] - b[0]) * (cy - c[1])) / den
                        w1 = ((c[1] - a[1]) * (cx - c[0]) + (a[0] - c[0]) * (cy - c[1])) / den
                        w2 = 1 - w0 - w1
                        if w0 < -1e-6 or w1 < -1e-6 or w2 < -1e-6:
                            continue
                        pos = a[2] * w0 + b[2] * w1 + c[2] * w2
                        col = shade(pt, pos, n, el, xx, yy)
                        i = (yy * size + xx)
                        buf[i * 4:i * 4 + 4] = (col[0], col[1], col[2], 1.0)
                        filled[i] = 1

    # Rellenar 2 píxeles alrededor de cada isla para que no se vean costuras
    for _ in range(2):
        new = []
        for yy in range(size):
            row = yy * size
            for xx in range(size):
                i = row + xx
                if filled[i]:
                    continue
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = xx + dx, yy + dy
                    if 0 <= nx < size and 0 <= ny < size and filled[ny * size + nx]:
                        new.append((i, ny * size + nx))
                        break
        for i, j in new:
            buf[i * 4:i * 4 + 4] = buf[j * 4:j * 4 + 4]
            filled[i] = 1
    for i in range(size * size):
        if not filled[i]:
            buf[i * 4:i * 4 + 4] = (0.05, 0.05, 0.06, 1.0)
    return buf


# ---------------------------------------------------------------------------
# Materiales y objetos
# ---------------------------------------------------------------------------
def make_materials(img):
    mats = {}
    for name, emis in (("VM_Atlas", 0.0), ("VM_Glow", 2.0), ("VM_Vortex", 2.5)):
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        nt = m.node_tree
        b = nt.nodes.get("Principled BSDF")
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        tex.interpolation = "Closest"   # pixel art: sin suavizado
        tex.location = (-400, 200)
        nt.links.new(tex.outputs["Color"], b.inputs["Base Color"])
        b.inputs["Roughness"].default_value = 0.85
        if emis:
            nt.links.new(tex.outputs["Color"], b.inputs["Emission Color"])
            b.inputs["Emission Strength"].default_value = emis
        mats[name] = m

    m = bpy.data.materials.new("VM_Glass")
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*hexc("#9fd3dc"), 1.0)
    b.inputs["Alpha"].default_value = 0.08
    b.inputs["Roughness"].default_value = 0.05
    for attr, val in (("surface_render_method", "BLENDED"), ("blend_method", "BLEND")):
        try:
            setattr(m, attr, val)
        except (AttributeError, TypeError):
            pass
    m.use_backface_culling = False
    mats["VM_Glass"] = m

    m = bpy.data.materials.new("VM_Screen")
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*hexc("#06130c"), 1.0)
    b.inputs["Emission Color"].default_value = (*hexc("#0b2a18"), 1.0)
    b.inputs["Emission Strength"].default_value = 0.6
    b.inputs["Roughness"].default_value = 0.3
    mats["VM_Screen"] = m
    return mats


def finalize(p, mats):
    bm = p.bm
    names = []
    for f in bm.faces:
        mname = p.mat_override or PT[PT_BY_ID[f[p.lp]]][2]
        if mname not in names:
            names.append(mname)
        f.material_index = names.index(mname)
    bm.faces.layers.int.remove(p.lp)
    bm.faces.layers.int.remove(p.le)
    bmesh.ops.translate(bm, vec=-p.origin, verts=bm.verts)
    me = bpy.data.meshes.new(p.name)
    bm.to_mesh(me)
    bm.free()
    for nm in names:
        me.materials.append(mats[nm])
    return me


def clear_previous():
    coll = bpy.data.collections.get(COLL_NAME)
    if coll:
        for o in list(coll.objects):
            bpy.data.objects.remove(o)
    else:
        coll = bpy.data.collections.new(COLL_NAME)
        bpy.context.scene.collection.children.link(coll)
    for me in list(bpy.data.meshes):
        if me.users == 0:
            bpy.data.meshes.remove(me)
    for m in list(bpy.data.materials):
        if m.name.startswith("VM_"):
            bpy.data.materials.remove(m)
    img = bpy.data.images.get("VM_Atlas")
    if img:
        bpy.data.images.remove(img)
    return coll


def main():
    PARTS.clear()
    ELEMS.clear()
    coll = clear_previous()
    build()

    islands = make_islands()
    size = 256
    while not pack(islands, size):
        size *= 2
    assign_uvs(islands, size)
    buf = paint(islands, size)

    os.makedirs(os.path.dirname(TEX_PATH), exist_ok=True)
    img = bpy.data.images.new("VM_Atlas", size, size, alpha=False)
    img.pixels.foreach_set(buf)
    img.filepath_raw = TEX_PATH
    img.file_format = "PNG"
    img.save()
    img.filepath = "//textures/vending_machine_atlas.png"
    mats = make_materials(img)

    tris = {}
    coil_mesh = None
    for name, p in PARTS.items():
        me = finalize(p, mats)
        tris[name] = sum(len(poly.vertices) - 2 for poly in me.polygons)
        if name == "Coil":
            coil_mesh = me
            continue
        o = bpy.data.objects.new(name, me)
        coll.objects.link(o)
        o.location = p.origin

    # 20 casillas: A–E (arriba a abajo) × 1–4 (izquierda a derecha); origen al frente de cada espiral
    for r, zt in enumerate(ROW_TOPS):
        for c in range(COLS):
            o = bpy.data.objects.new("Slot_%s%d" % ("ABCDE"[r], c + 1), coil_mesh)
            coll.objects.link(o)
            o.location = (col_center(c), COIL_Y, zt + COIL_R + COIL_W)

    # Punto donde aparecen las bolsas al caer en la bandeja
    e = bpy.data.objects.new("TrayDrop", None)
    e.empty_display_type = "PLAIN_AXES"
    e.empty_display_size = 0.05
    e.location = ((TRAY_X0 + TRAY_X1) / 2, -0.30, 0.22)
    coll.objects.link(e)

    total = sum(v for k, v in tris.items() if k != "Coil") + tris["Coil"] * 20
    return dict(atlas=size, islands=len(islands), tris_total=total, tris=tris)


RESULT = main()
