#!/usr/bin/env node
/**
 * Light from the shared modules `shared/emitter` and `shared/gi`, on WebGL2 and
 * WebGPU, against integration on the CPU.
 *
 * Emitters: the share that a box, a panel, a sphere or a ring gives a surface point must
 * match the integral over the emitter's surface, also where the emitter reaches
 * below the point's horizon. Corners on the horizon, a point right at a long edge
 * and extreme sizes must match the exact sum over the outline in 64-bit numbers.
 * The cheaper share for any kind must stay close to the same integrals, near the
 * emitter, far from it and in between.
 *
 * Gather: a guide is ray cast here from boxes, so that every lit surface is in
 * view. After the filter, the light on the floor must match the integral over the
 * lit wall, less what a slab blocks, in narrow, very wide and orthographic views.
 * An orthographic camera that moves back must change nothing. No light may come
 * from beyond the radius, also where the lit surface is next to it on screen, nor
 * from the front of a slab to the floor behind it. A flat lit floor must not light
 * itself. Light must arrive from its own side. A small bright source must not
 * leave a pattern on the floor.
 *
 * Upsampling: between and beyond the pixel centres of a small guide with a step in
 * depth and in direction, the light must match the weights computed here.
 *
 *   node shaders/tests/test_shared_light_render.mjs
 */
import assert from 'node:assert/strict'
import fs from 'node:fs'
import http from 'node:http'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { launchShaderTestBrowser } from '../../scripts/lib/shader-test-browser.mjs'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..')
const shared = name => fs.readFileSync(path.join(ROOT, 'shaders/shared', name), 'utf8')

const add = (a, b, k = 1) => [a[0] + b[0] * k, a[1] + b[1] * k, a[2] + b[2] * k]
const sub = (a, b) => add(a, b, -1)
const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]
const scale = (a, k) => a.map(v => v * k)
const unit = a => scale(a, 1 / Math.hypot(...a))

// The part of the segment from p to q inside a box, or nothing.
function blocked(p, q, box) {
    let near = 1e-4
    let far = 1 - 1e-4
    for (let k = 0; k < 3; k++) {
        const d = q[k] - p[k]
        const a = (box.center[k] - box.half[k] - p[k]) / d
        const b = (box.center[k] + box.half[k] - p[k]) / d
        near = Math.max(near, Math.min(a, b))
        far = Math.min(far, Math.max(a, b))
    }
    return near < far
}

// (1/pi) times the integral of both cosines over the squared distance.
function panelShare(point, normal, { center, u, v, face }, blockers = [], steps = 160) {
    const area = 4 * Math.hypot(...cross(u, v)) / (steps * steps)
    let sum = 0
    for (let i = 0; i < steps; i++) {
        for (let j = 0; j < steps; j++) {
            const q = add(add(center, u, (i + 0.5) / steps * 2 - 1), v, (j + 0.5) / steps * 2 - 1)
            const to = sub(q, point)
            const square = dot(to, to)
            const cosines = -dot(to, normal) * dot(to, face)
            if (dot(to, normal) <= 0 || dot(to, face) >= 0) continue
            if (blockers.some(box => blocked(point, q, box))) continue
            sum += cosines / (square * square) * area
        }
    }
    return sum / Math.PI
}

// The same share from the outline: cut the corners at the horizon, then add up the
// angle of each edge along the normal.
function outlineShare(point, normal, corners) {
    const relative = corners.map(corner => sub(corner, point))
    const cut = []
    relative.forEach((a, i) => {
        const b = relative[(i + 1) % relative.length]
        const [ha, hb] = [dot(a, normal), dot(b, normal)]
        if (ha >= 0) cut.push(a)
        if (ha * hb < 0) cut.push(add(a, sub(b, a), ha / (ha - hb)))
    })
    return Math.abs(cut.reduce((sum, a, i) => {
        const b = cut[(i + 1) % cut.length]
        const turn = cross(a, b)
        const size = Math.hypot(...turn)
        return size > 0 ? sum + Math.atan2(size, dot(a, b)) * dot(turn, normal) / size : sum
    }, 0)) / (2 * Math.PI)
}

const corners = (center, u, v) => [[-1, -1], [1, -1], [1, 1], [-1, 1]].map(([i, j]) => add(add(center, u, i), v, j))

// The faces of a box, or the panel itself, that point toward the surface point.
function facing(point, { center, u, v, face, axes }) {
    const faces = axes ? [[0, 1, 2], [1, 2, 0], [2, 0, 1]].flatMap(([o, i, j]) => [1, -1].map(side => {
        const turn = cross(axes[i], axes[j])
        return { center: add(center, axes[o], side), u: axes[i], v: axes[j], face: scale(turn, side * Math.sign(dot(turn, axes[o]))) }
    })) : [{ center, u, v, face }]
    return faces.filter(entry => dot(sub(entry.center, point), entry.face) < 0)
}

const outline = (point, normal, emitter) => facing(point, emitter)
    .reduce((sum, { center, u, v }) => sum + outlineShare(point, normal, corners(center, u, v)), 0)

function emitterShare(point, normal, emitter) {
    if (emitter.kind === 'panel') return panelShare(point, normal, emitter)
    if (emitter.kind === 'sphere') {
        const steps = 500
        let sum = 0
        for (let i = 0; i < steps; i++) {
            for (let j = 0; j < steps; j++) {
                const y = (i + 0.5) / steps * 2 - 1
                const turn = (j + 0.5) / steps * 2 * Math.PI
                const face = [Math.sqrt(1 - y * y) * Math.cos(turn), y, Math.sqrt(1 - y * y) * Math.sin(turn)]
                const to = sub(add(emitter.center, face, emitter.radius), point)
                if (dot(to, normal) <= 0 || dot(to, face) >= 0) continue
                sum -= dot(to, normal) * dot(to, face) / dot(to, to) ** 2
            }
        }
        return sum * 4 * emitter.radius ** 2 / (steps * steps)
    }
    const [a, b, c] = emitter.axes
    let sum = 0
    for (const [out, u, v] of [[a, b, c], [b, c, a], [c, a, b]]) {
        const turn = unit(cross(u, v))
        const face = scale(turn, Math.sign(dot(turn, out)))
        for (const side of [1, -1]) {
            sum += panelShare(point, normal, { center: add(emitter.center, out, side), u, v, face: scale(face, side) })
        }
    }
    return sum
}

function emitterCases() {
    let seed = 20261222
    const random = () => {
        seed = Math.imul(seed ^ (seed >>> 15), 0x2c1b3c6d) + 0x9e3779b9 | 0
        return ((seed ^ (seed >>> 13)) >>> 0) / 4294967296
    }
    const vector = size => [0, 1, 2].map(() => (random() * 2 - 1) * size)
    const cases = []
    while (cases.length < 90) {
        const kind = ['box', 'panel', 'sphere'][cases.length % 3]
        const x = unit(vector(1))
        const y = unit(cross(x, unit(vector(1))))
        const z = scale(cross(x, y), random() < 0.3 ? -1 : 1)
        const size = [0, 1, 2].map(() => 0.2 + random())
        const emitter = { kind, center: vector(1) }
        if (kind === 'sphere') emitter.radius = 0.3 + random() * 0.5
        if (kind === 'panel') Object.assign(emitter, { u: scale(x, size[0]), v: scale(y, size[1]), face: z })
        // Some boxes lean, as a box does below a group with uneven scale.
        if (kind === 'box') emitter.axes = [scale(x, size[0]), add(scale(y, size[1]), x, random() < 0.3 ? 0.3 : 0), scale(z, size[2])]
        const point = vector(3.2)
        const normal = unit(vector(1))
        const reach = kind === 'sphere' ? emitter.radius * 1.2 : Math.hypot(...size) * 1.2
        if (Math.hypot(...sub(point, emitter.center)) < reach) continue
        const share = emitterShare(point, normal, emitter)
        // Some points see nothing. Most must see light.
        if (share < 1e-3 && cases.filter(entry => entry.share < 1e-3).length > 20) continue
        cases.push({ emitter, point, normal, share })
    }
    return cases
}

// The surface of a thin ring, as small flat pieces. No piece hides another here.
function ringShare(point, normal, { center, u, v, radius }, clearance = 0.1) {
    const [around, across] = [Math.ceil(Math.max(720, 25 / clearance)), 48]
    const axis = unit(cross(u, v))
    let sum = 0
    for (let i = 0; i < around; i++) {
        const t = (i + 0.5) / around * 2 * Math.PI
        const middle = add(scale(u, Math.cos(t)), v, Math.sin(t))
        const step = Math.hypot(...add(scale(u, -Math.sin(t)), v, Math.cos(t))) * 2 * Math.PI / around
        const out = unit(middle)
        for (let j = 0; j < across; j++) {
            const a = (j + 0.5) / across * 2 * Math.PI
            const face = add(scale(out, Math.cos(a)), axis, Math.sin(a))
            const to = sub(add(add(center, middle), face, radius), point)
            if (dot(to, normal) <= 0 || dot(to, face) >= 0) continue
            // The outer side of the tube is longer than the inner side.
            const long = step * (1 + radius * Math.cos(a) / Math.hypot(...middle))
            sum -= dot(to, normal) * dot(to, face) / dot(to, to) ** 2 * long * radius * 2 * Math.PI / across
        }
    }
    return sum / Math.PI
}

function ringCases() {
    let seed = 7
    const random = () => (seed = seed * 48271 % 2147483647) / 2147483647
    const vector = size => [0, 1, 2].map(() => (random() * 2 - 1) * size)
    const cases = []
    while (cases.length < 40) {
        const x = unit(vector(1))
        const y = unit(cross(x, unit(vector(1))))
        const emitter = { kind: 'ring', center: vector(1), u: scale(x, 0.5 + random()), radius: 0.02 + random() * 0.04 }
        emitter.v = scale(y, Math.hypot(...emitter.u))
        const point = vector(3)
        const normal = unit(vector(1))
        // Keep away from the tube itself, also inside the ring.
        const distances = Array.from({ length: 360 }, (_, i) => Math.hypot(...sub(point, add(add(emitter.center, emitter.u, Math.cos(i * Math.PI / 180)), emitter.v, Math.sin(i * Math.PI / 180)))))
        if (Math.min(...distances) < 8 * emitter.radius) continue
        const share = ringShare(point, normal, emitter)
        if (share < 0.002) continue
        cases.push({ emitter, point, normal, share, name: `ring ${cases.length}`, allowed: 0.0005 + 0.03 * share })
    }
    // A thin ring close to a wall, seen from the wall below it, at many places
    // around the ring.
    for (let i = 0; i < 24; i++) {
        const turn = (i + 0.5) / 24 * 2 * Math.PI
        const emitter = { kind: 'ring', center: [0, 0, 0.05 + 0.05 * (i % 3)], u: [1, 0, 0], v: [0, 1, 0], radius: 0.005 + 0.0025 * (i % 2) }
        const point = scale([Math.cos(turn), Math.sin(turn), 0], 0.8 + 0.1 * (i % 5))
        const share = ringShare(point, [0, 0, 1], emitter)
        cases.push({ emitter, point, normal: [0, 0, 1], share, name: `ring by a wall ${i}`, allowed: 0.0002 + 0.03 * share })
    }
    for (const [name, point, center, radius, clearance, size = 1] of [
        ['ring on its axis', [0, 0, 0], [0, 0, 0.3], 0.08, 0.3],
        ['ring that is very thin and close', [1.005, 0, 0], [0, 0, 0.005], 0.0005, 0.007],
        ['ring of a millimetre, far away', [0, 0, 0], [0, 0, 2500], 0.00005, 1, 0.001]
    ]) {
        const emitter = { kind: 'ring', center, u: [size, 0, 0], v: [0, size, 0], radius }
        const share = ringShare(point, [0, 0, 1], emitter, clearance)
        // A share this small is compared by its ratio.
        cases.push({ emitter, point, normal: [0, 0, 1], share, name, allowed: share < 1e-6 ? 0.04 * share : 0.0002 + 0.03 * share })
    }
    return cases
}

// Rings from the distance where the cheap share changes its form to well beyond,
// flat on, inclined and edge on, small and large.
function farRings() {
    const cases = []
    for (const size of [1e-6, 1, 1e6]) {
        for (const distance of [4, 5, 6.5, 12]) {
            for (const tilt of [0, 45, 90]) {
                const turn = tilt * Math.PI / 180
                const emitter = { kind: 'ring', center: [0, 0, distance * Math.SQRT2 * size], u: [size, 0, 0], v: [0, Math.cos(turn) * size, Math.sin(turn) * size], radius: 0.05 * size }
                const share = ringShare([0, 0, 0], [0, 0, 1], emitter)
                cases.push({ emitter, point: [0, 0, 0], normal: [0, 0, 1], share, name: `far ring, size ${size}, distance ${distance}, tilt ${tilt}`, allowed: 0.04 * share, relative: 0.04 })
            }
        }
    }
    return cases
}

// Emitters at 3 to 12 times their size, where the cheap share changes its form.
function farCases() {
    let seed = 41
    const random = () => (seed = seed * 48271 % 2147483647) / 2147483647
    const vector = size => [0, 1, 2].map(() => (random() * 2 - 1) * size)
    const cases = []
    while (cases.length < 60) {
        const kind = ['box', 'panel', 'ring'][cases.length % 3]
        const x = unit(vector(1))
        const y = unit(cross(x, unit(vector(1))))
        const z = cross(x, y)
        const size = [0, 1, 2].map(() => 0.05 + random())
        const center = vector(1)
        const emitter = kind === 'box' ? { kind, center, axes: [scale(x, size[0]), scale(y, size[1]), scale(z, size[2])] }
            : kind === 'panel' ? { kind, center, u: scale(x, size[0]), v: scale(y, size[1]), face: z }
                : { kind, center, u: scale(x, size[0]), v: scale(y, size[0]), radius: size[0] * 0.05 }
        const reach = kind === 'box' ? Math.hypot(...size) : kind === 'panel' ? Math.hypot(size[0], size[1]) : size[0] * Math.SQRT2
        const point = add(center, unit(vector(1)), reach * (3 + 9 * random()))
        const normal = unit(vector(1))
        const share = kind === 'ring' ? ringShare(point, normal, emitter) : outline(point, normal, emitter)
        if (share < 1e-5) continue
        cases.push({ emitter, point, normal, share, name: `far ${cases.length}`, ...(kind === 'ring' && { allowed: 0.0005 + 0.03 * share }) })
    }
    return cases
}

function specialCases() {
    const [origin, up] = [[0, 0, 0], [0, 0, 1]]
    const panel = (center, u, v, face) => ({ kind: 'panel', center, u, v, face })
    const box = (center, x, y, z) => ({ kind: 'box', center, axes: [[x, 0, 0], [0, y, 0], [0, 0, z]] })
    const sphere = (center, radius) => ({ kind: 'sphere', center, radius })
    const flat = [
        ['two corners on the horizon', panel([0, 1, 0], [1, 0, 1], [-1, 0, 1], [0, -1, 0])],
        ['one corner on the horizon', panel([0, 1, 0.5], [1, 0, 0.5], [-1, 0, 1], [0, -1, 0])],
        ...[1, 5].map(s => [`a corner on the horizon at scale ${s}`, panel([0, 3 * s, s], [3 * s, 0, 9 * s], [-3 * s, 0, 10 * s], [0, -1, 0])]),
        ['a panel that stands on the surface', panel([0.4, 2, 1], [2, 0, 0], [0, 0, 1], [0, -1, 0])],
        ['a box that stands on the surface', box([0.4, 2, 1], 0.5, 0.25, 1)],
        ['a far panel from behind', panel([0, 0, 10], [1, 0, 0], [0, 1, 0], [0, 0, 1])],
        ['a far box without thickness', { kind: 'box', center: [0, 0, 16], axes: [[1, 0, 0], [0, 1, 0], [1, 1, 0]] }],
        ['a box that stands on the surface, at its corner', box([0.5, 0.25, 1], 0.49, 0.24, 1)],
        ['right at a panel', panel([0, 0.0001, 1], [1, 0, 0], [0, 0, 1], [0, -1, 0])],
        ['right at a long thin box', box([0.3, 0.0101, 0.01], 3, 0.01, 0.01)],
        ...[1e-7, 1e-3, 1, 1e4, 1e10].map(s => [`a panel of size ${s}`, panel([0, 0, s], [s, 0, 0], [0, s, 0], [0, 0, -1])]),
        ...[1e-7, 1, 1e10].map(s => [`a box of size ${s}`, box([s, 2 * s, 0.4 * s], s, 0.5 * s, s)])
    ].map(([name, emitter]) => ({ name, emitter, share: name === 'a far box without thickness' ? 0 : outline(origin, up, emitter) }))
    const round = [
        ['no radius, on the horizon', sphere([1, 0, 0], 0), 0],
        ['a very small sphere', sphere([0, 0, 1], 1e-12), 0],
        ['half below the horizon', sphere([2, 0, 0], 1), (Math.asin(0.5) - 0.5 * Math.sqrt(0.75)) / Math.PI],
        ['a very large sphere', sphere([0, 0, 2e20], 1e20), 0.25],
        ['the largest numbers', sphere([0, 0, 2 ** 127], 2 ** 126), 0.25],
        ['at its own surface', { kind: 'sphere', center: [1.893, 0.00048828125, 0], radius: 1.893 }, 0.5],
        ['the next number above the radius', sphere([0, 0, 31.000001907348633], 31), 1],
        ['inside a sphere', sphere([0, 0, 0.5], 1), 0]
    ].map(([name, emitter, share]) => ({ name, emitter, share }))
    return [...flat, ...round].map(entry => ({ ...entry, point: origin, normal: up }))
}

// One column per case. The shader reads its input from a texture, as a renderer
// does. A shader that instead holds one call per case is so large that Metal
// returns a wrong value now and then, on both backends.
const KINDS = ['sphere', 'box', 'panel', 'ring']
function emitterTable(cases) {
    const texels = new Float32Array(cases.length * 6 * 4)
    cases.forEach(({ emitter, point, normal }, x) => {
        const { kind, center, radius = 0, axes = [emitter.u, emitter.v, emitter.face] } = emitter
        const rows = [[...point, KINDS.indexOf(kind)], [...normal, radius], center, ...axes.map(axis => axis ?? [0, 0, 0])]
        if (kind === 'sphere') rows[3] = [radius, 0, 0]
        if (kind === 'ring') rows[5] = [radius, 0, 0]
        rows.forEach((row, y) => texels.set(row, (y * cases.length + x) * 4))
    })
    return { size: [cases.length, 6], texels, normals: new Float32Array(texels.length), basis: new Array(12).fill(0) }
}

// One ray cast guide: light and depth per pixel, and the surface normal.
const SIZE = [640, 360]
function guide(boxes, view) {
    const forward = unit(sub(view.target, view.eye))
    const right = scale(unit(cross(forward, [0, 1, 0])), view.mirror ? -1 : 1)
    const up = scale(cross(right, forward), view.mirror ? -1 : 1)
    const half = view.height ? view.height / 2 : Math.tan(view.fov * Math.PI / 360)
    const R = scale(right, half * SIZE[0] / SIZE[1])
    const U = scale(up, half)
    const texels = new Float32Array(SIZE[0] * SIZE[1] * 4)
    const normals = new Float32Array(SIZE[0] * SIZE[1] * 4)
    const points = []
    for (let y = 0; y < SIZE[1]; y++) {
        for (let x = 0; x < SIZE[0]; x++) {
            const u = (x + 0.5) / SIZE[0] * 2 - 1
            const v = (y + 0.5) / SIZE[1] * 2 - 1
            const spread = add(scale(R, u), U, v)
            const origin = view.height ? add(view.eye, spread) : view.eye
            // One unit along the ray is one unit of depth.
            const ray = view.height ? forward : add(forward, spread)
            let hit = null
            for (const box of boxes) {
                let near = -Infinity
                let far = Infinity
                let face = null
                for (let k = 0; k < 3; k++) {
                    const a = (box.center[k] - box.half[k] - origin[k]) / ray[k]
                    const b = (box.center[k] + box.half[k] - origin[k]) / ray[k]
                    if (Math.min(a, b) > near) {
                        near = Math.min(a, b)
                        face = [0, 0, 0]
                        face[k] = -Math.sign(ray[k])
                    }
                    far = Math.min(far, Math.max(a, b))
                }
                if (near > 0 && near < far && (!hit || near < hit.near)) hit = { near, face, light: box.light ?? 0 }
            }
            if (!hit) continue
            const i = (y * SIZE[0] + x) * 4
            texels.set([hit.light, hit.light * 0.5, hit.light * 0.25, hit.near], i)
            normals.set(hit.face, i)
            const point = add(origin, ray, hit.near)
            if (hit.face[1] === 1 && Math.abs(point[1]) < 1e-6) points.push({ i, x, y, point })
        }
    }
    return { texels, normals, points, basis: { F: forward, R, U, ortho: view.height ? 1 : 0 } }
}

const WALL = { center: [0, 1.25, -2.1], half: [2.5, 1.25, 0.1], light: 1 }
const FLOOR = { center: [0, -0.5, 0], half: [7, 0.5, 5] }
const SLAB = { center: [0.6, 0.35, -0.8], half: [0.8, 0.35, 0.1] }
const LIT = { kind: 'panel', center: [0, 1.25, -2], u: [2.5, 0, 0], v: [0, 1.25, 0], face: [0, 0, 1] }
const LEFT = { center: [-3.1, 1, 0], half: [0.1, 1, 2], light: 1 }
const NEAR = { eye: [0, 2.2, 7], target: [0, 1, 0], fov: 50 }
// The lit wall fills one side of a very wide view, up to its edge.
const WIDE = { eye: [0, 1.6, 3], target: [-2.87, 1.1, -1.1], fov: 100 }
const FLAT = { eye: [0, 3.2, 7], target: [0, 1, 0], height: 5.2 }
const back = steps => ({ ...FLAT, eye: add(FLAT.eye, sub(FLAT.eye, FLAT.target), steps) })
// A low step, and a lit plate that the camera sees at a shallow angle.
const ROOM = [FLOOR, WALL, SLAB, { center: [-0.9, 0.02, -0.6], half: [0.7, 0.02, 0.5] }, { center: [1.8, 0.01, 0.8], half: [0.9, 0.01, 0.9], light: 1 }]
const GATHERS = [
    { name: 'perspective', boxes: [FLOOR, WALL], view: NEAR, exact: true },
    { name: 'perspective behind a slab', boxes: [FLOOR, WALL, SLAB], view: NEAR, exact: true, blockers: [SLAB] },
    { name: 'small bright source', boxes: [FLOOR, { center: [0, 0.6, -1], half: [0.15, 0.15, 0.15], light: 5 }], view: NEAR, exact: true, lit: { ...LIT, center: [0, 0.6, -0.85], u: [0.15, 0, 0], v: [0, 0.15, 0] }, most: 0.5 },
    { name: 'mirrored view', boxes: [FLOOR, WALL, SLAB], view: { ...NEAR, mirror: true }, exact: true, blockers: [SLAB] },
    { name: 'edge of a wide view', boxes: [FLOOR, WALL], view: WIDE, exact: true },
    { name: 'orthographic', boxes: [FLOOR, WALL], view: FLAT, exact: true },
    { name: 'orthographic behind a slab', boxes: [FLOOR, WALL, SLAB], view: FLAT, exact: true, blockers: [SLAB] },
    { name: 'orthographic room', boxes: ROOM, view: FLAT, like: 'orthographic room' },
    { name: 'orthographic room from further back', boxes: ROOM, view: back(4), like: 'orthographic room' },
    { name: 'orthographic room from far away', boxes: ROOM, view: back(400), like: 'orthographic room' },
    { name: 'orthographic room from beyond 32-bit detail', boxes: ROOM, view: back(1e7) },
    { name: 'short radius', boxes: [FLOOR, WALL], view: NEAR, radius: 1.5, cut: true },
    { name: 'far wall next to a near floor', boxes: [{ center: [0, -0.5, 4], half: [1.5, 0.5, 1] }, WALL], view: NEAR, radius: 1.5, cut: true },
    { name: 'lit floor alone', boxes: [{ ...FLOOR, light: 1 }], view: NEAR, dark: () => true },
    { name: 'behind a lit slab', boxes: [FLOOR, { center: [0, 0.1, -0.8], half: [2, 0.1, 0.1], light: 1 }], view: NEAR, dark: point => Math.abs(point[0]) < 1.9 && point[2] < -0.9 },
    { name: 'light on the left', boxes: [FLOOR, LEFT], view: NEAR, side: -1 }
]

const GLSL_HOST = `uniform highp sampler2D u_texel;
uniform highp sampler2D u_normal;
uniform vec4 u_basis[3];
ivec2 nm_gi_size() { return textureSize(u_texel, 0); }
vec4 nm_gi_texel(ivec2 p) { return texelFetch(u_texel, p, 0); }
vec3 nm_gi_normal(ivec2 p) { return texelFetch(u_normal, p, 0).xyz; }
vec3 nm_gi_forward() { return u_basis[0].xyz; }
vec3 nm_gi_right() { return u_basis[1].xyz; }
vec3 nm_gi_up() { return u_basis[2].xyz; }
bool nm_gi_parallel() { return u_basis[0].w > 0.5; }
`
const WGSL_HOST = `@group(0) @binding(0) var u_texel: texture_2d<f32>;
@group(0) @binding(1) var u_normal: texture_2d<f32>;
@group(0) @binding(2) var<uniform> u_basis: array<vec4<f32>, 3>;
fn nm_gi_size() -> vec2<i32> { return vec2<i32>(textureDimensions(u_texel)); }
fn nm_gi_texel(p: vec2<i32>) -> vec4<f32> { return textureLoad(u_texel, p, 0); }
fn nm_gi_normal(p: vec2<i32>) -> vec3<f32> { return textureLoad(u_normal, p, 0).xyz; }
fn nm_gi_forward() -> vec3<f32> { return u_basis[0].xyz; }
fn nm_gi_right() -> vec3<f32> { return u_basis[1].xyz; }
fn nm_gi_up() -> vec3<f32> { return u_basis[2].xyz; }
fn nm_gi_parallel() -> bool { return u_basis[0].w > 0.5; }
`

// Runs in the page. Each pass draws into an rgba32f target of the given size, and
// the next pass reads that target as its first texture. Pixels travel as bytes.
async function draw({ backend, size, basis, passes }) {
    const [width, height] = size
    const count = width * height * 4
    const load = async name => new Float32Array(await (await fetch(name)).arrayBuffer())
    const [source, facing] = [await load('/texels'), await load('/normals')]
    const send = pixels => fetch('/pixels', { method: 'POST', body: pixels })
    if (backend === 'webgl2') {
        const gl = document.createElement('canvas').getContext('webgl2')
        if (!gl?.getExtension('EXT_color_buffer_float')) throw new Error('WebGL2 float targets are unavailable')
        const texture = data => {
            const handle = gl.createTexture()
            gl.bindTexture(gl.TEXTURE_2D, handle)
            gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA32F, width, height, 0, gl.RGBA, gl.FLOAT, data)
            gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST)
            gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST)
            return handle
        }
        const vertex = '#version 300 es\nvoid main() { gl_Position = vec4(vec2((gl_VertexID << 1) & 2, gl_VertexID & 2) * 2.0 - 1.0, 0.0, 1.0); }'
        gl.bindVertexArray(gl.createVertexArray())
        const normalTexture = texture(facing)
        let input = texture(source)
        const pixels = new Float32Array(count)
        for (const fragment of passes) {
            const program = gl.createProgram()
            for (const [type, text] of [[gl.VERTEX_SHADER, vertex], [gl.FRAGMENT_SHADER, fragment]]) {
                const shader = gl.createShader(type)
                gl.shaderSource(shader, text)
                gl.compileShader(shader)
                if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(shader))
                gl.attachShader(program, shader)
            }
            gl.linkProgram(program)
            if (!gl.getProgramParameter(program, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(program))
            const output = texture(null)
            gl.bindFramebuffer(gl.FRAMEBUFFER, gl.createFramebuffer())
            gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, output, 0)
            gl.viewport(0, 0, width, height)
            gl.useProgram(program)
            for (const [unitIndex, name, handle] of [[0, 'u_texel', input], [1, 'u_normal', normalTexture]]) {
                gl.activeTexture(gl.TEXTURE0 + unitIndex)
                gl.bindTexture(gl.TEXTURE_2D, handle)
                gl.uniform1i(gl.getUniformLocation(program, name), unitIndex)
            }
            gl.uniform4fv(gl.getUniformLocation(program, 'u_basis'), basis)
            gl.drawArrays(gl.TRIANGLES, 0, 3)
            gl.readPixels(0, 0, width, height, gl.RGBA, gl.FLOAT, pixels)
            input = output
        }
        if (gl.getError() !== gl.NO_ERROR) throw new Error('WebGL2 reported an error')
        await send(pixels)
        return
    }
    const adapter = await navigator.gpu?.requestAdapter()
    if (!adapter) throw new Error('WebGPU is unavailable')
    const device = await adapter.requestDevice()
    const texture = data => {
        const handle = device.createTexture({ size, format: 'rgba32float', usage: 0x17 })
        if (data) device.queue.writeTexture({ texture: handle }, data, { bytesPerRow: width * 16 }, size)
        return handle
    }
    const layout = device.createBindGroupLayout({ entries: [
        { binding: 0, visibility: 2, texture: { sampleType: 'unfilterable-float' } },
        { binding: 1, visibility: 2, texture: { sampleType: 'unfilterable-float' } },
        { binding: 2, visibility: 2, buffer: {} }
    ] })
    const uniforms = device.createBuffer({ size: 48, usage: 0x48 })
    device.queue.writeBuffer(uniforms, 0, new Float32Array(basis))
    const normalTexture = texture(facing)
    let input = texture(source)
    const encoder = device.createCommandEncoder()
    for (const fragment of passes) {
        const module = device.createShaderModule({ code: `${fragment}
@vertex fn vs(@builtin(vertex_index) i: u32) -> @builtin(position) vec4<f32> {
    return vec4<f32>(vec2<f32>(f32((i << 1u) & 2u), f32(i & 2u)) * 2.0 - 1.0, 0.0, 1.0);
}` })
        const errors = (await module.getCompilationInfo()).messages.filter(message => message.type === 'error')
        if (errors.length) throw new Error(errors.map(error => `${error.lineNum}: ${error.message}`).join('\n'))
        const pipeline = device.createRenderPipeline({
            layout: device.createPipelineLayout({ bindGroupLayouts: [layout] }),
            vertex: { module, entryPoint: 'vs' },
            fragment: { module, entryPoint: 'main', targets: [{ format: 'rgba32float' }] }
        })
        const output = texture(null)
        const pass = encoder.beginRenderPass({ colorAttachments: [{ view: output.createView(), loadOp: 'clear', storeOp: 'store' }] })
        pass.setPipeline(pipeline)
        pass.setBindGroup(0, device.createBindGroup({ layout, entries: [
            { binding: 0, resource: input.createView() },
            { binding: 1, resource: normalTexture.createView() },
            { binding: 2, resource: { buffer: uniforms } }
        ] }))
        pass.draw(3)
        pass.end()
        input = output
    }
    const stride = Math.ceil(width * 16 / 256) * 256
    const buffer = device.createBuffer({ size: stride * height, usage: 0x9 })
    encoder.copyTextureToBuffer({ texture: input }, { buffer, bytesPerRow: stride }, size)
    device.queue.submit([encoder.finish()])
    await buffer.mapAsync(1)
    const rows = new Float32Array(buffer.getMappedRange())
    const pixels = new Float32Array(count)
    for (let y = 0; y < height; y++) pixels.set(rows.subarray(y * stride / 4, y * stride / 4 + width * 4), y * width * 4)
    await send(pixels)
}

const glslPass = (modules, body) => `#version 300 es\nprecision highp float;\nprecision highp int;\n${modules}\nout vec4 o_color;\nvoid main() {\n    ivec2 p = ivec2(gl_FragCoord.xy);\n${body}\n}\n`
const wgslPass = (modules, body) => `${modules}\n@fragment fn main(@builtin(position) at: vec4<f32>) -> @location(0) vec4<f32> {\n    let p = vec2<i32>(at.xy);\n${body}\n}\n`

const cases = [...emitterCases(), ...specialCases(), ...ringCases(), ...farCases(), ...farRings()]
const emitterPass = {
    webgl2: glslPass(`${GLSL_HOST}\n${shared('emitter.glsl')}`, `    vec4 row[6];
    for (int i = 0; i < 6; i++) row[i] = nm_gi_texel(ivec2(p.x, i));
    float share;
    if (row[0].w < 0.5) share = nm_emitter_sphere(row[0].xyz, row[1].xyz, row[2].xyz, row[1].w);
    else if (row[0].w < 1.5) share = nm_emitter_box(row[0].xyz, row[1].xyz, row[2].xyz, row[3].xyz, row[4].xyz, row[5].xyz);
    else if (row[0].w < 2.5) share = nm_emitter_panel(row[0].xyz, row[1].xyz, row[2].xyz, row[3].xyz, row[4].xyz, row[5].xyz);
    else share = nm_emitter_ring(row[0].xyz, row[1].xyz, row[2].xyz, row[3].xyz, row[4].xyz, row[1].w);
    float any = nm_emitter_share(row[0].xyz, row[1].xyz, row[0].w, row[2].xyz, row[3].xyz, row[4].xyz, row[5].xyz);
    o_color = vec4(share, any, 0.0, 1.0);`),
    webgpu: wgslPass(`${WGSL_HOST}\n${shared('emitter.wgsl')}`, `    var row: array<vec3<f32>, 6>;
    for (var i = 0; i < 6; i++) { row[i] = nm_gi_texel(vec2<i32>(p.x, i)).xyz; }
    let kind = nm_gi_texel(vec2<i32>(p.x, 0)).w;
    var share = 0.0;
    if (kind < 0.5) { share = nm_emitter_sphere(row[0], row[1], row[2], nm_gi_texel(vec2<i32>(p.x, 1)).w); }
    else if (kind < 1.5) { share = nm_emitter_box(row[0], row[1], row[2], row[3], row[4], row[5]); }
    else if (kind < 2.5) { share = nm_emitter_panel(row[0], row[1], row[2], row[3], row[4], row[5]); }
    else { share = nm_emitter_ring(row[0], row[1], row[2], row[3], row[4], nm_gi_texel(vec2<i32>(p.x, 1)).w); }
    let any_kind = nm_emitter_share(row[0], row[1], kind, row[2], row[3], row[4], row[5]);
    return vec4<f32>(share, any_kind, 0.0, 1.0);`)
}
const GATHER = radius => `nm_gi_gather(p, ${radius.toFixed(3)})`
const FILTERS = ['nm_gi_filter(p, 1)', 'nm_gi_filter(p, 4)']
const gatherPasses = {
    webgl2: calls => calls.map(call => glslPass(`${GLSL_HOST}\n${shared('gi.glsl')}`, `    o_color = ${call};`)),
    webgpu: calls => calls.map(call => wgslPass(`${WGSL_HOST}\n${shared('gi.wgsl')}`, `    return ${call};`))
}

// A guide of random light with a step in depth at one x and a turn at one y.
// Some pixels show no surface.
const STEP = { x: 0.3123, y: 0.4021, depth: [5, 9], normal: [[0, 0, 1], [0, 0.6, 0.8]] }
function smallGuide(view) {
    const size = [32, 18]
    const half = view.height ? view.height / 2 : Math.tan(view.fov * Math.PI / 360)
    // This view looks along -z, so directions are easy to state.
    const [R, U, F] = [[half * size[0] / size[1], 0, 0], [0, half, 0], [0, 0, -1]]
    const at = (u, v) => ({ depth: STEP.depth[u < STEP.x ? 0 : 1], normal: STEP.normal[v < STEP.y ? 0 : 1] })
    const place = (u, v, depth) => {
        const spread = add(scale(R, u * 2 - 1), U, v * 2 - 1)
        return view.height ? add(spread, F, depth) : scale(add(F, spread), depth)
    }
    const texels = new Float32Array(size[0] * size[1] * 4)
    const normals = new Float32Array(texels.length)
    let seed = 99
    for (let y = 0; y < size[1]; y++) {
        for (let x = 0; x < size[0]; x++) {
            const i = (y * size[0] + x) * 4
            const { depth, normal } = at((x + 0.5) / size[0], (y + 0.5) / size[1])
            for (let k = 0; k < 3; k++) texels[i + k] = (seed = seed * 48271 % 2147483647) / 2147483647
            texels[i + 3] = (x * 7 + y * 5) % 11 === 0 ? 0 : depth
            normals.set(normal, i)
        }
    }
    const expect = (zoom, left, bottom) => {
        const result = new Float32Array(texels.length)
        for (let y = 0; y < size[1]; y++) {
            for (let x = 0; x < size[0]; x++) {
                const [u, v] = [(x + 0.5) / size[0] * zoom + left, (y + 0.5) / size[1] * zoom + bottom]
                const { depth, normal } = at(u, v)
                const here = place(u, v, depth)
                const pixel = Math.hypot(...sub(place(u, v + 0.5 / size[1], depth), place(u, v - 0.5 / size[1], depth)))
                const [cx, cy] = [u * size[0] - 0.5, v * size[1] - 0.5]
                const sum = [0, 0, 0, 0]
                for (const qx of [Math.floor(cx), Math.floor(cx) + 1]) {
                    for (const qy of [Math.floor(cy), Math.floor(cy) + 1]) {
                        const [tx, ty] = [Math.min(Math.max(qx, 0), size[0] - 1), Math.min(Math.max(qy, 0), size[1] - 1)]
                        const i = (ty * size[0] + tx) * 4
                        if (texels[i + 3] === 0) continue
                        const there = place((tx + 0.5) / size[0], (ty + 0.5) / size[1], texels[i + 3])
                        const plane = Math.exp(-Math.abs(dot(normal, sub(there, here))) / (6 * pixel))
                        const turn = Math.max(dot(normal, Array.from(normals.subarray(i, i + 3))), 0) ** 8
                        const weight = ((1 - Math.abs(cx - qx)) * (1 - Math.abs(cy - qy)) + 0.001) * (plane * turn + 0.00001)
                        for (let k = 0; k < 3; k++) sum[k] += texels[i + k] * weight
                        sum[3] += weight
                    }
                }
                for (let k = 0; k < 3; k++) result[(y * size[0] + x) * 4 + k] = sum[3] ? sum[k] / sum[3] : 0
            }
        }
        return result
    }
    return { size, texels, normals, expect, basis: [...F, view.height ? 1 : 0, ...R, 0, ...U, 0] }
}
const upsamplePass = {
    webgl2: (zoom, x, y) => glslPass(`${GLSL_HOST}\n${shared('gi.glsl')}`, `    vec2 uv = (vec2(p) + 0.5) / vec2(nm_gi_size()) * ${zoom.toFixed(3)} + vec2(${x.toFixed(3)}, ${y.toFixed(3)});
    float depth = uv.x < ${STEP.x} ? 5.0 : 9.0;
    vec3 normal = uv.y < ${STEP.y} ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 0.6, 0.8);
    o_color = vec4(nm_gi_upsample(uv, depth, normal), depth);`),
    webgpu: (zoom, x, y) => wgslPass(`${WGSL_HOST}\n${shared('gi.wgsl')}`, `    let uv = (vec2<f32>(p) + 0.5) / vec2<f32>(nm_gi_size()) * ${zoom.toFixed(3)} + vec2<f32>(${x.toFixed(3)}, ${y.toFixed(3)});
    let depth = select(9.0, 5.0, uv.x < ${STEP.x});
    let normal = select(vec3<f32>(0.0, 0.6, 0.8), vec3<f32>(0.0, 0.0, 1.0), uv.y < ${STEP.y});
    return vec4<f32>(nm_gi_upsample(uv, depth, normal), depth);`)
}

// How far two amounts of light are apart on screen, on a grey surface.
const shown = light => (0.1 + 0.5 * light) / (1.1 + 0.5 * light)
const levels = (a, b) => Math.abs(shown(a) ** (1 / 2.2) - shown(b) ** (1 / 2.2)) * 255

let input
let pixels
const server = http.createServer((request, response) => {
    if (request.method === 'POST') {
        const chunks = []
        request.on('data', chunk => chunks.push(chunk))
        request.on('end', () => {
            pixels = new Float32Array(new Uint8Array(Buffer.concat(chunks)).buffer)
            response.end()
        })
        return
    }
    const data = { '/texels': input?.texels, '/normals': input?.normals }[request.url]
    response.setHeader('content-type', data ? 'application/octet-stream' : 'text/html')
    response.end(data ? Buffer.from(data.buffer) : '<!doctype html><title>Shared light</title>')
})
await new Promise(resolve => server.listen(0, '127.0.0.1', resolve))
let browser
try {
    browser = await launchShaderTestBrowser()
    const page = await browser.newPage()
    await page.goto(`http://127.0.0.1:${server.address().port}/`)
    const run = async (backend, passes) => {
        await page.evaluate(draw, { backend, passes, size: input.size, basis: input.basis })
        return pixels
    }

    for (const { emitter, point, normal, share, name } of cases) {
        if (emitter.kind === 'sphere' || name) continue
        assert.ok(Math.abs(outline(point, normal, emitter) - share) < 0.002, 'the two integrals on the CPU must agree')
    }
    input = emitterTable(cases)
    for (const backend of ['webgl2', 'webgpu']) {
        const shares = await run(backend, [emitterPass[backend]])
        let worst = 0
        let ringError = 0
        let cheap = 0
        cases.forEach((entry, x) => {
            const off = Math.abs(shares[x * 4] - entry.share)
            if (entry.allowed) ringError = Math.max(ringError, off / entry.share)
            else worst = Math.max(worst, off)
            // The range that the shader states.
            const { center, u, v, radius, axes = [] } = entry.emitter
            const lengths = [center, u, v, ...axes].filter(Boolean).map(vector => Math.hypot(...vector)).concat(radius ?? [])
            const inRange = lengths.every(length => length === 0 || (length >= 1e-8 && length <= 1e8))
            assert.ok(inRange || !entry.relative, `${entry.name} must be in range`)
            const other = inRange ? Math.abs(shares[x * 4 + 1] - entry.share) : 0
            cheap = Math.max(cheap, other)
            assert.ok(other < (entry.relative ? entry.relative * entry.share : 0.004 + (entry.allowed ?? 0)), `${backend} share of ${entry.emitter.kind} ${entry.name ?? x}: ${shares[x * 4 + 1]} is not ${entry.share}`)
            assert.ok(off < (entry.allowed ?? 0.0005), `${backend} ${entry.emitter.kind} ${entry.name ?? x}: ${shares[x * 4]} is not ${entry.share}`)
        })
        console.log(`${backend} emitters: ${cases.length} cases, worst error ${worst.toFixed(6)}, rings within ${(100 * ringError).toFixed(1)}%, the share for any kind within ${cheap.toFixed(5)}`)
    }

    const most = values => values.reduce((high, value) => Math.max(high, value), 0)
    const apart = (a, b) => {
        let high = 0
        for (let i = 0; i < a.length; i++) if (i % 4 !== 3) high = Math.max(high, levels(a[i], b[i]))
        return high
    }
    const earlier = {}
    for (const test of GATHERS) {
        const { texels, normals, points, basis } = guide(test.boxes, test.view)
        assert.ok(points.length > 1000, `${test.name} must show the floor`)
        input = { size: SIZE, texels, normals, basis: [...basis.F, basis.ortho, ...basis.R, 0, ...basis.U, 0] }
        const gather = (backend, calls) => run(backend, gatherPasses[backend](calls))
        const calls = [GATHER(test.radius ?? 20), ...FILTERS]
        const light = await gather('webgl2', calls)
        const other = await gather('webgpu', calls)
        earlier[test.name] = light
        for (const result of [light, other]) {
            assert.ok(result.every(value => Number.isFinite(value) && value >= 0), `${test.name} has an invalid value`)
            assert.ok(result.every((value, i) => i % 4 !== 3 || value === texels[i]), `${test.name} changes the depth`)
        }
        const between = apart(light, other)
        assert.ok(between <= 1, `${test.name}: the backends are ${between} levels apart`)
        const report = text => console.log(`${test.name}: ${text}, backends ${between.toFixed(3)} levels apart`)
        const samples = points.filter(point => point.x % 9 === 4 && point.y % 9 === 4)
        if (test.exact) {
            let [exact, found, square, missed] = [0, 0, 0, 0]
            for (const { i, point } of samples) {
                const share = panelShare(point, [0, 1, 0], test.lit ?? LIT, test.blockers, 48)
                if (share < 0.002) continue
                const drawn = test.lit ? light[i] / 5 : light[i]
                exact += share
                found += drawn
                square += share * share
                missed += (share - drawn) ** 2
            }
            const ratio = found / exact
            const error = Math.sqrt(missed / square)
            report(`${(ratio * 100).toFixed(1)}% of the exact light, error ${error.toFixed(3)}`)
            assert.ok(ratio > 0.88 && ratio < 1.1, `${test.name}: ${ratio} of the exact light`)
            assert.ok(error < (test.most ?? 0.15), `${test.name}: error ${error}`)
        } else if (test.like) {
            const moved = apart(light, earlier[test.like])
            report(`${moved.toFixed(3)} levels from ${test.like}`)
            assert.ok(moved <= 1, `${test.name} changes the light by ${moved} levels`)
        } else if (test.dark) {
            const dark = points.filter(({ point }) => test.dark(point)).map(({ i }) => light[i])
            report(`${dark.length} points get at most ${most(dark).toFixed(5)}`)
            assert.ok(dark.length > 1000 && most(dark) < 0.005, `${test.name}: light where none arrives`)
        } else if (test.side) {
            const half = sign => samples.filter(({ point }) => Math.sign(point[0]) === sign).reduce((sum, { i }) => sum + light[i], 0)
            report(`${(half(test.side) / half(-test.side)).toFixed(2)} times the light on that side`)
            assert.ok(half(test.side) > 2 * half(-test.side), `${test.name} arrives from the wrong side`)
        } else if (test.cut) {
            // The nearest lit point is the foot of the wall, straight ahead. The
            // filter spreads light over a few pixels, so read the gather itself.
            const away = point => Math.hypot(Math.max(Math.abs(point[0]) - 2.5, 0), point[2] + 2)
            const outside = points.filter(({ point }) => away(point) > test.radius * 1.01)
            const near = most(outside.map(({ i }) => light[i]))
            const [raw, wide] = [await gather('webgl2', [GATHER(test.radius)]), await gather('webgl2', [GATHER(20)])]
            report(`${outside.length} points beyond the radius get at most ${most(outside.map(({ i }) => raw[i]))}, ${near.toFixed(5)} after the filter`)
            assert.ok(outside.length > 1000 && outside.every(({ i }) => raw[i] === 0), `${test.name}: light from beyond the radius`)
            assert.ok(most(outside.map(({ i }) => wide[i])) > 0.02, `${test.name}: a wide radius must reach the wall`)
            const inside = points.filter(({ point }) => away(point) < test.radius * 0.5 && Math.abs(point[0]) < 2)
            assert.ok(inside.length > 1000 || test.name !== 'short radius', `${test.name} must show the foot of the wall`)
            assert.ok(inside.every(({ i }) => light[i] > 0.05), `${test.name}: light from within the radius is lost`)
        } else {
            report('valid')
        }
    }

    for (const view of [NEAR, FLAT]) {
        const small = smallGuide(view)
        input = { size: small.size, texels: small.texels, normals: small.normals, basis: small.basis }
        for (const [zoom, x, y] of [[1, 0, 0], [0.37, 0, 0], [0.37, 0.63, 0.63], [0.05, 0.29, 0.38]]) {
            const expected = small.expect(zoom, x, y)
            for (const backend of ['webgl2', 'webgpu']) {
                const light = await run(backend, [upsamplePass[backend](zoom, x, y)])
                const off = apart(light, expected)
                assert.ok(off < 0.05, `${backend} upsampling at zoom ${zoom}: ${off} levels from its weights`)
            }
        }
    }
    console.log('upsampling matches its weights inside the guide, at its borders and at a step')

    // One lit pixel beside one receiver, in an orthographic view of 32 by 32 pixels.
    const pair = async (backend, { receiver, sample, radius, further = 0 }) => {
        const size = [32, 32]
        const texels = new Float32Array(32 * 32 * 4)
        const normals = new Float32Array(texels.length)
        const at = ([x, y]) => (y * 32 + x) * 4
        texels.set([0, 0, 0, receiver.depth + further], at(receiver.pixel))
        normals.set([0, 0, 1], at(receiver.pixel))
        texels.set([1, 1, 1, sample.depth + further], at(sample.pixel))
        normals.set(unit(sample.normal), at(sample.pixel))
        input = { size, texels, normals, basis: [0, 0, -1, 1, 16, 0, 0, 0, 0, 16, 0, 0] }
        return (await run(backend, gatherPasses[backend]([GATHER(radius)])))[at(receiver.pixel)]
    }
    for (const backend of ['webgl2', 'webgpu']) {
        const beyond = await pair(backend, { receiver: { pixel: [14, 12], depth: 2.25 }, sample: { pixel: [15, 12], depth: 2, normal: [-4, 0, 1] }, radius: 0.97 })
        assert.equal(beyond, 0, `${backend}: light from beyond the radius, beside the slice`)
        const behind = await pair(backend, { receiver: { pixel: [14, 12], depth: 12 }, sample: { pixel: [15, 12], depth: 10, normal: [0, -7, 1] }, radius: 10 })
        assert.equal(behind, 0, `${backend}: light from the back of a surface, beside the slice`)
        const steep = { receiver: { pixel: [12, 12], depth: 1.5 }, sample: { pixel: [13, 12], depth: 0.5, normal: [-4, 0, 1] }, radius: 18 }
        const [near, far] = [await pair(backend, steep), await pair(backend, { ...steep, further: 10 })]
        assert.ok(near > 0.1 && Math.abs(near - far) < 0.001, `${backend}: an orthographic camera that moves back changes ${near} to ${far}`)
    }
    console.log('one lit pixel keeps to the radius, to its front and to its place in depth')

    // A view without width or height has no slice to gather along.
    for (const flat of [4, 8]) {
        const { size, texels, normals, basis } = smallGuide(FLAT)
        input = { size, texels, normals, basis: basis.map((value, i) => i >= flat && i < flat + 3 ? 0 : value) }
        for (const backend of ['webgl2', 'webgpu']) {
            const light = await run(backend, gatherPasses[backend]([GATHER(20), ...FILTERS]))
            assert.ok(light.every((value, i) => value === (i % 4 === 3 ? texels[i] : 0)), `${backend}: light in a view without area`)
        }
    }

    // A view that is stretched beyond the square of a 32-bit number stays valid.
    {
        const { size, texels, normals, basis } = smallGuide(FLAT)
        input = { size, texels, normals, basis: basis.map((value, i) => i >= 4 && i < 7 ? value * 2 ** -62 : i >= 8 && i < 11 ? value * 2 ** 6 : value) }
        for (const backend of ['webgl2', 'webgpu']) {
            const light = await run(backend, gatherPasses[backend]([GATHER(20), ...FILTERS]))
            assert.ok(light.every((value, i) => Number.isFinite(value) && value >= 0 && (i % 4 !== 3 || value === texels[i])), `${backend}: a stretched view gives an invalid value`)
        }
    }
} finally {
    await browser?.close()
    server.close()
}
console.log('Shared light matches integration on WebGL2 and WebGPU')
