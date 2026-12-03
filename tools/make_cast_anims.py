# Gera as animações R6 de PREPARAÇÃO + lançamento dos poderes (Fireball, Singularity, ElectricFist) como .rbxmx
# (KeyframeSequence). Uso: python make_cast_anims.py <pasta_de_saída>
# Base (igual ao make_launcher_anim.py): pose = C0r^-1 * R * C0r; braços compensam a rotação do tronco.
# Mesma matemática validada no Studio: pose = C0r^-1 * R * C0r, R no espaço do Part0; braços/pernas
# compensam a rotação do tronco (direções dadas no espaço do root). Marcador "Release" no quadro do disparo.
import math, sys, os

C0R = {  # rotação dos C0 do rig R6 (lidos do Studio), linhas R00..R22
    "Torso": [-1, 0, 0, 0, 0, 1, 0, 1, 0], "Head": [-1, 0, 0, 0, 0, 1, 0, 1, 0],
    "Right Arm": [0, 0, 1, 0, 1, 0, -1, 0, 0], "Left Arm": [0, 0, -1, 0, 1, 0, 1, 0, 0],
    "Right Leg": [0, 0, 1, 0, 1, 0, -1, 0, 0], "Left Leg": [0, 0, -1, 0, 1, 0, 1, 0, 0],
}

def M(l): return [l[0:3], l[3:6], l[6:9]]
def mul(a, b): return [[sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3)] for i in range(3)]
def tr(a): return [[a[j][i] for j in range(3)] for i in range(3)]
def axis_angle(ax, ang):
    x, y, z = ax; n = math.sqrt(x*x + y*y + z*z); x, y, z = x/n, y/n, z/n
    c, s, C = math.cos(ang), math.sin(ang), 1 - math.cos(ang)
    return [[c + x*x*C, x*y*C - z*s, x*z*C + y*s], [y*x*C + z*s, c + y*y*C, y*z*C - x*s], [z*x*C - y*s, z*y*C + x*s, c + z*z*C]]
def rx(a): return axis_angle((1, 0, 0), a)
def ry(a): return axis_angle((0, 1, 0), a)
def unit(v): n = math.sqrt(sum(c*c for c in v)); return [c/n for c in v]
def from_to(a, b):
    a, b = unit(a), unit(b)
    ax = [a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0]]
    d = max(-1, min(1, sum(x*y for x, y in zip(a, b))))
    if math.sqrt(sum(c*c for c in ax)) < 1e-5: return [[1,0,0],[0,1,0],[0,0,1]]
    return axis_angle(ax, math.acos(d))
def joint(name, R):
    c = M(C0R[name]); return mul(mul(tr(c), R), c)

# quaternions para slerp
def to_q(m):
    t = m[0][0] + m[1][1] + m[2][2]
    if t > 0:
        s = math.sqrt(t + 1) * 2; return [0.25*s, (m[2][1]-m[1][2])/s, (m[0][2]-m[2][0])/s, (m[1][0]-m[0][1])/s]
    if m[0][0] > m[1][1] and m[0][0] > m[2][2]:
        s = math.sqrt(1 + m[0][0] - m[1][1] - m[2][2]) * 2; return [(m[2][1]-m[1][2])/s, 0.25*s, (m[0][1]+m[1][0])/s, (m[0][2]+m[2][0])/s]
    if m[1][1] > m[2][2]:
        s = math.sqrt(1 + m[1][1] - m[0][0] - m[2][2]) * 2; return [(m[0][2]-m[2][0])/s, (m[0][1]+m[1][0])/s, 0.25*s, (m[1][2]+m[2][1])/s]
    s = math.sqrt(1 + m[2][2] - m[0][0] - m[1][1]) * 2; return [(m[1][0]-m[0][1])/s, (m[0][2]+m[2][0])/s, (m[1][2]+m[2][1])/s, 0.25*s]
def from_q(q):
    w, x, y, z = q
    return [[1-2*(y*y+z*z), 2*(x*y-z*w), 2*(x*z+y*w)], [2*(x*y+z*w), 1-2*(x*x+z*z), 2*(y*z-x*w)], [2*(x*z-y*w), 2*(y*z+x*w), 1-2*(x*x+y*y)]]
def slerp(a, b, t):
    qa, qb = to_q(a), to_q(b)
    d = sum(x*y for x, y in zip(qa, qb))
    if d < 0: qb = [-c for c in qb]; d = -d
    if d > 0.9995: q = [x + (y - x) * t for x, y in zip(qa, qb)]
    else:
        th = math.acos(d); s = math.sin(th)
        q = [(math.sin((1-t)*th)*x + math.sin(t*th)*y) / s for x, y in zip(qa, qb)]
    return from_q(unit(q))


DOWN = (0, -1, 0)
def roll_about_limb(m, deg):
    return mul(m, axis_angle(DOWN, math.radians(deg)))  # gira o braço em torno do próprio eixo (palma)

def pose(k):
    tR = mul(ry(math.radians(k["yaw"])), rx(math.radians(-k["lean"])))
    inv = tR
    inv = tr(tR)
    ra = roll_about_limb(from_to(DOWN, k["ra"]), k.get("rr", 0))
    la = roll_about_limb(from_to(DOWN, k["la"]), k.get("lr", 0))
    return {
        "Torso": joint("Torso", tR),
        "Right Arm": joint("Right Arm", mul(inv, ra)),
        "Left Arm": joint("Left Arm", mul(inv, la)),
        # pernas FICAM de fora: continuam com a animação de andar/correr (dá para se mexer enquanto prepara)
        "Head": joint("Head", mul(ry(math.radians(-k["yaw"] * 0.8)), rx(math.radians(k["lean"] * 0.6)))),
    }

def quad_out(x): return 1 - (1 - x) ** 2
def cubic_in(x): return x ** 3
def sine(x): return -(math.cos(math.pi * x) - 1) / 2

# Cada animação: Release = segundo do lançamento/ativação (igual ao CastTime de referência do poder).
# Direções no espaço do root (frente = -Z, direita = +X, cima = +Y). e = easing do trecho que TERMINA nessa pose.
IDLE = dict(ra=(0.05, -1, 0), la=(-0.05, -1, 0))
ANIMS = {
    # Fireball: braço direito sobe à frente, mão aponta para o alvo (bola se forma), recua um pouco e arremessa.
    "FireballCast": dict(release=0.50, total=0.88, markers={"Release": 0.50}, keys=[
        dict(t=0.00, yaw=0, lean=0, **IDLE),
        dict(t=0.14, yaw=10, lean=-2, ra=(0.16, 0.50, -0.85), la=(-0.25, -0.92, 0.1), e=quad_out),
        dict(t=0.32, yaw=13, lean=-3, ra=(0.08, 0.36, -0.93), la=(-0.30, -0.9, 0.15), e=sine),
        dict(t=0.42, yaw=-8, lean=-7, ra=(0.38, 0.72, -0.25), la=(-0.45, -0.8, 0.30), e=quad_out),
        dict(t=0.50, yaw=26, lean=14, ra=(0.03, 0.10, -0.99), la=(-0.42, -0.8, 0.42), e=cubic_in),
        dict(t=0.60, yaw=28, lean=15, ra=(0.0, -0.05, -1.0), la=(-0.40, -0.8, 0.45), e=quad_out),
        dict(t=0.88, yaw=0, lean=0, **IDLE, e=sine),
    ]),
    # Singularity: braço sobe com a palma para cima (anomalia acima da mão), estica, e arremessa para a frente.
    "SingularityCast": dict(release=0.70, total=1.08, markers={"Release": 0.70}, keys=[
        dict(t=0.00, yaw=0, lean=0, **IDLE),
        dict(t=0.22, yaw=-4, lean=-6, ra=(0.34, 0.82, -0.45), la=(-0.40, -0.86, 0.12), rr=-100, e=quad_out),
        dict(t=0.48, yaw=-6, lean=-12, ra=(0.22, 0.96, -0.16), la=(-0.45, -0.84, 0.18), rr=-110, e=sine),
        dict(t=0.62, yaw=-8, lean=-14, ra=(0.16, 0.99, 0.04), la=(-0.5, -0.8, 0.2), rr=-110, e=sine),
        dict(t=0.70, yaw=24, lean=16, ra=(0.04, 0.20, -0.98), la=(-0.42, -0.8, 0.42), rr=0, e=cubic_in),
        dict(t=0.80, yaw=26, lean=17, ra=(0.0, -0.06, -1.0), la=(-0.40, -0.8, 0.45), rr=0, e=quad_out),
        dict(t=1.08, yaw=0, lean=0, **IDLE, e=sine),
    ]),
    # ElectricFist: os dois braços recuam acumulando carga, vêm para a frente e os punhos se chocam (descarga),
    # terminando em guarda com os punhos à frente.
    "FistCast": dict(release=0.45, total=0.82, markers={"Clap": 0.36, "Release": 0.45}, keys=[
        dict(t=0.00, yaw=0, lean=0, **IDLE),
        dict(t=0.12, yaw=0, lean=-10, ra=(0.74, 0.25, 0.45), la=(-0.74, 0.25, 0.45), e=quad_out),
        dict(t=0.26, yaw=0, lean=3, ra=(0.46, 0.20, -0.86), la=(-0.46, 0.20, -0.86), e=sine),
        dict(t=0.36, yaw=0, lean=8, ra=(-0.70, 0.08, -0.70), la=(0.70, 0.08, -0.70), e=cubic_in),
        dict(t=0.45, yaw=0, lean=10, ra=(-0.22, 0.16, -0.96), la=(0.22, 0.16, -0.96), e=quad_out),
        dict(t=0.60, yaw=0, lean=4, ra=(-0.30, 0.20, -0.93), la=(0.30, 0.20, -0.93), e=sine),
        dict(t=0.82, yaw=0, lean=0, **IDLE, e=sine),
    ]),
}

ref = [0]
def nid(): ref[0] += 1; return "RBX%d" % ref[0]
def cf(m):
    return "<CoordinateFrame name=\"CFrame\"><X>0</X><Y>0</Y><Z>0</Z>" + "".join(
        "<R%d%d>%.6f</R%d%d>" % (i, j, m[i][j], i, j) for i in range(3) for j in range(3)) + "</CoordinateFrame>"
def pose_xml(name, m, children="", weight=1.0):
    return ("<Item class=\"Pose\" referent=\"%s\"><Properties>%s<token name=\"EasingDirection\">0</token>"
            "<token name=\"EasingStyle\">0</token><string name=\"Name\">%s</string><float name=\"Weight\">%s</float>"
            "</Properties>%s</Item>") % (nid(), cf(m), name, weight, children)
I3 = [[1, 0, 0], [0, 1, 0], [0, 0, 1]]

def build(name, spec):
    keys = spec["keys"]
    P = [pose(k) for k in keys]
    n = int(round(spec["total"] * 30))
    times = sorted(set([round(i / 30, 4) for i in range(0, n + 1)] + [round(v, 4) for v in spec["markers"].values()] + [k["t"] for k in keys]))
    frames = []
    for t in times:
        seg = 0
        while seg < len(keys) - 2 and t > keys[seg + 1]["t"] + 1e-6: seg += 1
        a, b = keys[seg], keys[seg + 1]
        x = max(0, min(1, (t - a["t"]) / (b["t"] - a["t"])))
        e = b.get("e", sine)(x)
        p = {nm: slerp(P[seg][nm], P[seg + 1][nm], e) for nm in P[seg]}
        limbs = "".join(pose_xml(nm, p[nm]) for nm in ("Head", "Right Arm", "Left Arm"))
        torso = pose_xml("Torso", p["Torso"], limbs)
        root = pose_xml("HumanoidRootPart", I3, torso, 0.0)
        marker = ""
        for mname, mt in spec["markers"].items():
            if abs(t - mt) < 1e-4:
                marker += "<Item class=\"KeyframeMarker\" referent=\"%s\"><Properties><string name=\"Name\">%s</string><string name=\"Value\"></string></Properties></Item>" % (nid(), mname)
        frames.append("<Item class=\"Keyframe\" referent=\"%s\"><Properties><string name=\"Name\">Keyframe</string><float name=\"Time\">%s</float></Properties>%s%s</Item>" % (nid(), t, root, marker))
    return ("<roblox xmlns:xmime=\"http://www.w3.org/2005/05/xmlmime\" version=\"4\"><Item class=\"KeyframeSequence\" referent=\"RBX0\">"
            "<Properties><string name=\"Name\">%s</string><bool name=\"Loop\">false</bool><token name=\"Priority\">3</token></Properties>" % name
            + "".join(frames) + "</Item></roblox>"), len(frames)

out = sys.argv[1]
os.makedirs(out, exist_ok=True)
for name, spec in ANIMS.items():
    ref[0] = 0
    xml, nframes = build(name, spec)
    open(os.path.join(out, name + ".rbxmx"), "w", encoding="utf-8").write(xml)
    print("ok", name, nframes, "frames, release", spec["release"])
