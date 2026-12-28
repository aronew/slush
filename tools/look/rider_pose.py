"""The rider's skeleton: the same bones and the same reach as src/ride/rider_rig.gd.

Here the rider faces +y, their left is -x and up is +z, in metres, with the top of
the board at z = 0. Every bone frame is (origin, 3x3 whose columns are its axes),
built the way rider_rig.gd builds them, so the game can drive the model directly.
"""
import math
import numpy as np

THIGH, SHIN, UPPER_ARM, FOREARM = 0.43, 0.43, 0.29, 0.27
SPINE = (0.16, 0.15, 0.19)          # pelvis to belly, belly to chest, chest to neck
SHOULDER, SHOULDER_DROP = 0.185, 0.05
HIP, STANCE, ANKLE = 0.09, 0.27, 0.12
BONES = ["pelvis", "belly", "chest", "hood", "head"] + [
    b + s for s in ("_l", "_r") for b in ("thigh", "shin", "foot", "delt", "twist", "arm", "fore", "hand", "fingers")]

V = lambda *a: np.array(a, float)
unit = lambda v: v / np.linalg.norm(v)


def rot(axis, a):
    x, y, z = unit(np.asarray(axis, float))
    c, s = math.cos(a), math.sin(a)
    K = np.array([[0, -z, y], [z, 0, -x], [-y, x, 0]])
    return np.eye(3) + s * K + (1 - c) * K @ K


def slide(v, n):
    return v - n * (v @ n)


def frame_of(up, front):
    """y along the spine, -z out of the chest."""
    f = unit(slide(front, up))
    return np.stack([np.cross(f, up), up, -f], 1)


def bone_basis(along, out):
    """-y runs down the bone, -z points the way the joint bends."""
    y = -unit(along)
    z = -unit(slide(out, y))
    return np.stack([np.cross(y, z), y, z], 1)


def limb(a, b, upper, lower, pole):
    span = b - a
    reach = np.clip(np.linalg.norm(span), 0.08, (upper + lower) * 0.998)
    along = unit(span)
    b = a + along * reach
    c = np.clip((upper ** 2 + reach ** 2 - lower ** 2) / (2 * upper * reach), -1, 1)
    out = unit(slide(pole, along))
    joint = a + along * upper * c + out * upper * math.sqrt(max(0, 1 - c * c))
    return joint, b, out


def least_turn(a, b):
    """The rotation that swings a onto b without twisting."""
    a, b = unit(a), unit(b)
    axis = np.cross(a, b)
    s = np.linalg.norm(axis)
    return np.eye(3) if s < 1e-6 else rot(axis, math.atan2(s, a @ b))


BASE = dict(height=0.665, back=0.11, low=10, bend=27, twist=0, hip_twist=0, look=0, curl=0.35,
            left=(-0.445, 0.110, -0.250), right=(0.445, 0.110, -0.250))


def pose(**change):
    """Bone frames for a pose. Angles in degrees; hands are offsets from the shoulders."""
    q = dict(BASE, **change)
    d = math.radians
    front = lambda t: rot((0, 0, 1), d(t)) @ V(0, 1, 0)
    lean = lambda b: V(0, math.sin(d(b)), math.cos(d(b)))
    F, at = {}, V(0, -q["back"], q["height"])
    pelvis = at
    ups = [lean(q["low"]), lean((q["low"] + q["bend"]) / 2), lean(q["bend"])]
    turns = [q["hip_twist"], (q["hip_twist"] + q["twist"]) / 2, q["twist"]]
    for name, up, t, l in zip(("pelvis", "belly", "chest"), ups, turns, SPINE):
        F[name] = (at, frame_of(up, front(t)))
        at = at + up * l
    neck, spine, chest = at, ups[2], F["chest"][1]
    F["hood"] = (neck, chest)
    head_up = unit(spine * 0.5 + V(0, 0, 0.5))
    face = front(q["twist"] + q["look"])
    F["head"] = (neck + unit(spine * 0.65 + V(0, 0, 0.35)) * 0.178 + face * 0.02, frame_of(head_up, face))
    right = chest[:, 0]
    facing = -chest[:, 2]
    for s, sign in (("_l", -1), ("_r", 1)):
        hip = pelvis + F["pelvis"][1][:, 0] * HIP * sign
        foot = V(STANCE * sign, 0, ANKLE)
        knee, foot, out = limb(hip, foot, THIGH, SHIN, V(sign * 0.48, 1.0, 0.2))
        F["thigh" + s] = (hip, bone_basis(knee - hip, out))
        F["shin" + s] = (knee, bone_basis(foot - knee, out))
        F["foot" + s] = (foot, np.stack([V(1, 0, 0), V(0, 0, 1), V(0, -1, 0)], 1))
        sh = neck + right * SHOULDER * sign - spine * SHOULDER_DROP
        hand = sh + np.stack([V(1, 0, 0), V(0, 1, 0), V(0, 0, 1)], 1) @ (rot((0, 0, 1), d(q["twist"])) @ V(*q["left" if sign < 0 else "right"]))
        elbow, hand, out = limb(sh, hand, UPPER_ARM, FOREARM, -facing * 0.5 - spine * 0.7 + right * sign * 0.5)
        F["arm" + s] = (sh, bone_basis(elbow - sh, out))
        F["fore" + s] = (elbow, bone_basis(hand - elbow, out))
        F["hand" + s] = (hand, bone_basis(hand - elbow, out))
        down = -F["hand" + s][1][:, 1]
        # Fingers close toward the palm, which faces the body when the arm hangs.
        F["fingers" + s] = (hand + down * 0.085, rot(F["hand" + s][1][:, 2], sign * q["curl"]) @ F["hand" + s][1])
        F["delt" + s] = (sh, None)
    for s in ("_l", "_r"):
        # Swings with the arm but never twists, so the shoulder keeps its shape.
        base = REST_ARM.get(s)
        d_now = chest.T @ -F["arm" + s][1][:, 1]
        turn = np.eye(3) if base is None else least_turn(base, d_now)
        F["delt" + s] = (F["arm" + s][0], chest @ turn)
        F["twist" + s] = (F["arm" + s][0], halfway(F["delt" + s][1], F["arm" + s][1], s))
        if base is None:
            REST_ARM[s] = d_now
            REST_TWIST[s] = F["delt" + s][1].T @ F["arm" + s][1]
            F["twist" + s] = (F["arm" + s][0], F["arm" + s][1])
    return F


REST_ARM = {}
REST_TWIST = {}


def halfway(shoulder, arm, s):
    """Carries half of the upper arm's twist, so a sleeve winds up instead of pinching."""
    if s not in REST_TWIST:
        return arm
    untwisted = shoulder @ REST_TWIST[s]
    y = arm[:, 1]
    a = math.atan2(np.cross(untwisted[:, 0], arm[:, 0]) @ y, untwisted[:, 0] @ arm[:, 0])
    return rot(y, a / 2) @ untwisted


BIND = pose()

# Poses the clothes are simulated in. Between them they cover how the rig moves.
SIMS = {
    "stand": dict(height=0.90, back=0.05, low=3, bend=9, left=(-0.150, 0.080, -0.500), right=(0.150, 0.080, -0.500)),
    "deep": dict(height=0.43, back=0.19, low=24, bend=54, left=(-0.330, 0.250, -0.110), right=(0.330, 0.250, -0.110)),
    "left": dict(height=0.60, back=0.12, low=12, bend=30, hip_twist=12, twist=46, left=(-0.500, 0.050, 0.160), right=(0.500, 0.050, 0.160)),
    "right": dict(height=0.72, back=0.10, low=10, bend=24, hip_twist=-12, twist=-46, left=(-0.170, 0.200, -0.060), right=(0.170, 0.200, -0.060)),
}


def matrices(F):
    """Per-bone 3x4 matrices that carry bind-pose points to pose F."""
    out = []
    for b in BONES:
        o0, R0 = BIND[b]
        o1, R1 = F[b]
        R = R1 @ R0.T
        out.append(np.concatenate([R, (o1 - R @ o0)[:, None]], 1))
    return np.array(out)


def bend(points, weights, F):
    M = np.einsum("vb,bij->vij", weights, matrices(F))
    return np.einsum("vij,vj->vi", M[:, :, :3], points) + M[:, :, 3]


def unbend(points, weights, F):
    M = np.einsum("vb,bij->vij", weights, matrices(F))
    return np.linalg.solve(M[:, :, :3], (points - M[:, :, 3])[..., None])[..., 0]


def between(a, b, t):
    """A pose partway from the bind pose settings to another."""
    q0, q1 = dict(BASE, **a), dict(BASE, **b)
    mix = lambda u, v: tuple(np.asarray(u) * (1 - t) + np.asarray(v) * t) if isinstance(u, tuple) else u * (1 - t) + v * t
    return {k: mix(q0[k], q1[k]) for k in q0}


if __name__ == "__main__":
    for name, q in [("bind", {})] + list(SIMS.items()):
        F = pose(**q)
        print(name, {b: F[b][0].round(2).tolist() for b in ("pelvis", "chest", "head", "shin_l", "foot_l", "arm_l", "fore_l", "hand_l")})
