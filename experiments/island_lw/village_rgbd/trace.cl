// Match camera.jl's Float32 operations, including the rounding before each sum.
#pragma OPENCL FP_CONTRACT OFF

#define NEAR_PLANE 0.025f  // RGBDCamera.OPTICS.near
#define FAR_PLANE 48.0f    // VillageEyes.PANEL.far, in LW units
#define STACK_SIZE 64      // RGBDCamera.SPLIT_LIMIT + 32 for balanced splits

// Julia stores each xyz tuple in 12 bytes. OpenCL float3 would pad it to 16.
typedef struct {
    float ax, ay, az;
    float bx, by, bz;  // edges relative to a, already converted by load_mesh
    float cx, cy, cz;
    uint color;
} Face;

typedef struct {
    float lx, ly, lz;
    float hx, hy, hz;
    int left, right, axis;
} Node;

typedef char check_face_size[sizeof(Face) == 40 ? 1 : -1];
typedef char check_node_size[sizeof(Node) == 36 ? 1 : -1];

static inline float smaller(float a, float b) { return a < b ? a : b; }
static inline float larger(float a, float b) { return a > b ? a : b; }

static inline float2 plane_interval(float lo, float hi, float origin, float dinv) {
    if (dinv == 0.0f) {
        // A parallel ray starting on the slab boundary stays inside.
        return lo <= origin && origin <= hi ? (float2)(-INFINITY, INFINITY)
                                            : (float2)(INFINITY, -INFINITY);
    }
    float t1 = (lo - origin) * dinv;
    float t2 = (hi - origin) * dinv;
    return (float2)(smaller(t1, t2), larger(t1, t2));
}

__kernel void render_static(__global const Face *faces, __global const Node *nodes,
                            __global const float *rays, __global const float *views,
                            __global uint *result, int has_nodes) {
    int pixel = (int)get_global_id(0);
    __global const float *panel = views + 8 * get_global_id(1);
    if (pixel >= (int)panel[5]) return;

    // Both offsets are zero-based pixel indices. Ground depth is precomputed.
    __global const float *ray = rays + 4 * ((int)panel[6] + pixel);
    float nearest = ray[3];
    uint color = nearest < FAR_PLANE ? 0x0088ae52u : 0x0043bfd1u;
    float ox = panel[0], oy = panel[1], oz = panel[2];
    float yaw_sin = panel[3], yaw_cos = panel[4];
    float dx = yaw_cos * ray[0] + yaw_sin * ray[2];
    float dy = ray[1];
    float dz = yaw_cos * ray[2] - yaw_sin * ray[0];
    float ix = dx == 0.0f ? 0.0f : 1.0f / dx;
    float iy = dy == 0.0f ? 0.0f : 1.0f / dy;
    float iz = dz == 0.0f ? 0.0f : 1.0f / dz;

    // Preserve Julia's one-based indices in the stack and in leaf ranges.
    int stack[STACK_SIZE];
    int top = has_nodes ? 1 : 0;
    stack[0] = 1;
    while (top > 0) {
        Node n = nodes[stack[--top] - 1];
        float2 x = plane_interval(n.lx, n.hx, ox, ix);
        float2 y = plane_interval(n.ly, n.hy, oy, iy);
        float2 z = plane_interval(n.lz, n.hz, oz, iz);
        float enter = larger(larger(NEAR_PLANE, x.x), larger(y.x, z.x));
        float leave = smaller(smaller(nearest, x.y), smaller(y.y, z.y));
        if (enter > leave) continue;
        if (n.axis != 0) {
            // Push the far child first. The first hit wins ties in depth.
            float direction = n.axis == 1 ? dx : (n.axis == 2 ? dy : dz);
            stack[top++] = direction >= 0.0f ? n.right : n.left;
            stack[top++] = direction >= 0.0f ? n.left : n.right;
            continue;
        }
        for (int j = n.left; j <= n.right; ++j) {
            Face f = faces[j - 1];
            float px = dy * f.cz - dz * f.cy;
            float py = dz * f.cx - dx * f.cz;
            float pz = dx * f.cy - dy * f.cx;
            float determinant = f.bx * px + f.by * py + f.bz * pz;
            if (determinant == 0.0f) continue;
            float scale = 1.0f / determinant;
            float sx = ox - f.ax, sy = oy - f.ay, sz = oz - f.az;
            float u = (sx * px + sy * py + sz * pz) * scale;
            if (!(0.0f <= u && u <= 1.0f)) continue;
            float qx = sy * f.bz - sz * f.by;
            float qy = sz * f.bx - sx * f.bz;
            float qz = sx * f.by - sy * f.bx;
            float v = (dx * qx + dy * qy + dz * qz) * scale;
            if (!(v >= 0.0f && v + u <= 1.0f)) continue;
            float t = (f.cx * qx + f.cy * qy + f.cz * qz) * scale;
            if (NEAR_PLANE <= t && t < nearest) {
                color = f.color;
                nearest = t;
            }
        }
    }
    int output_index = 2 * ((int)panel[7] + pixel);
    result[output_index] = color;
    result[output_index + 1] = as_uint(nearest);
}
