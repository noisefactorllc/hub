import { HASHES } from './sift-hashes.mjs'
import { GRIDS, gridInputs } from './sift-bench.mjs'
import { SHADERS } from './sift-shaders.mjs'

const SIZE = 128
const CELLS = SIZE * SIZE
const names = [...SHADERS.keys()].filter(name => HASHES.has(name))
const controls = document.querySelector('#controls')
const choices = document.querySelector('#choices')
const results = document.querySelector('#results')
const status = document.querySelector('#status')
const state = { hashes: ['pcg', 'pcg3d'], backend: 'webgl2', kind: 'small', seed: 1, bit: 0, zoom: 1, blind: false }
const panels = new Map()
const gl = document.createElement('canvas').getContext('webgl2')
const programs = new Map()
let devicePromise
let generation = 0
let blindOrder = names

function compile(type, code) {
    const shader = gl.createShader(type)
    gl.shaderSource(shader, code)
    gl.compileShader(shader)
    if (gl.getShaderParameter(shader, gl.COMPILE_STATUS)) return shader
    const error = gl.getShaderInfoLog(shader)
    gl.deleteShader(shader)
    throw new Error(error)
}

function webglProgram(shader) {
    if (programs.has(shader)) return programs.get(shader)
    const vertex = compile(gl.VERTEX_SHADER, `#version 300 es
void main() {
    vec2 point = vec2((gl_VertexID << 1) & 2, gl_VertexID & 2);
    gl_Position = vec4(point * 2.0 - 1.0, 0.0, 1.0);
}`)
    const fragment = compile(gl.FRAGMENT_SHADER, `#version 300 es
precision highp float;
precision highp int;
uniform highp usampler2D inputWords;
layout(location=0) out uvec4 result;
${shader.glsl}
void main() {
    uvec3 xyz = texelFetch(inputWords, ivec2(gl_FragCoord.xy), 0).xyz;
    result = uvec4(${shader.call[3]}(xyz.x, xyz.y, xyz.z), 0u);
}`)
    const program = gl.createProgram()
    gl.attachShader(program, vertex)
    gl.attachShader(program, fragment)
    gl.linkProgram(program)
    gl.deleteShader(vertex)
    gl.deleteShader(fragment)
    if (!gl.getProgramParameter(program, gl.LINK_STATUS)) {
        const error = gl.getProgramInfoLog(program)
        gl.deleteProgram(program)
        throw new Error(error)
    }
    programs.set(shader, program)
    return program
}

function renderGl(shader, inputs) {
    if (!gl) throw new Error('WebGL2 is not available in this browser')
    const program = webglProgram(shader)
    const height = inputs.length / (SIZE * 4)
    const output = new Uint32Array(inputs.length)
    const framebuffer = gl.createFramebuffer()
    const source = gl.createTexture()
    const target = gl.createTexture()
    const upload = (texture, data) => {
        gl.bindTexture(gl.TEXTURE_2D, texture)
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST)
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST)
        gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA32UI, SIZE, height, 0,
            gl.RGBA_INTEGER, gl.UNSIGNED_INT, data)
    }
    try {
        gl.bindFramebuffer(gl.FRAMEBUFFER, framebuffer)
        upload(target, null)
        gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, target, 0)
        if (gl.checkFramebufferStatus(gl.FRAMEBUFFER) !== gl.FRAMEBUFFER_COMPLETE) {
            throw new Error('WebGL2 integer framebuffer is unavailable')
        }
        upload(source, inputs)
        gl.viewport(0, 0, SIZE, height)
        gl.useProgram(program)
        gl.drawArrays(gl.TRIANGLES, 0, 3)
        gl.readPixels(0, 0, SIZE, height, gl.RGBA_INTEGER, gl.UNSIGNED_INT, output)
        if (gl.getError() !== gl.NO_ERROR) throw new Error('WebGL2 integer readback failed')
        return output
    } finally {
        gl.bindFramebuffer(gl.FRAMEBUFFER, null)
        gl.deleteFramebuffer(framebuffer)
        gl.deleteTexture(source)
        gl.deleteTexture(target)
    }
}

async function webgpuDevice() {
    const adapter = await navigator.gpu?.requestAdapter()
    if (!adapter) throw new Error('WebGPU is not available in this browser')
    return adapter.requestDevice()
}

async function renderGpu(shader, inputs) {
    devicePromise ??= webgpuDevice()
    const device = await devicePromise
    const code = `${shader.wgsl}
@group(0) @binding(0) var<storage, read> inputWords: array<vec4<u32>>;
@group(0) @binding(1) var<storage, read_write> outputWords: array<vec4<u32>>;
@compute @workgroup_size(64)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    let p = inputWords[id.x];
    outputWords[id.x] = vec4<u32>(${shader.call[3]}(p.x, p.y, p.z), 0u);
}`
    const pipeline = await device.createComputePipelineAsync({
        layout: 'auto',
        compute: { module: device.createShaderModule({ code }), entryPoint: 'main' },
    })
    const allocate = usage => device.createBuffer({ size: inputs.byteLength, usage })
    const source = allocate(GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST)
    const target = allocate(GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_SRC)
    const readback = allocate(GPUBufferUsage.COPY_DST | GPUBufferUsage.MAP_READ)
    try {
        device.queue.writeBuffer(source, 0, inputs)
        const encoder = device.createCommandEncoder()
        const pass = encoder.beginComputePass()
        pass.setPipeline(pipeline)
        pass.setBindGroup(0, device.createBindGroup({
            layout: pipeline.getBindGroupLayout(0),
            entries: [
                { binding: 0, resource: { buffer: source } },
                { binding: 1, resource: { buffer: target } },
            ],
        }))
        pass.dispatchWorkgroups(inputs.length / (4 * 64))
        pass.end()
        encoder.copyBufferToBuffer(target, 0, readback, 0, inputs.byteLength)
        device.queue.submit([encoder.finish()])
        await readback.mapAsync(GPUMapMode.READ)
        return new Uint32Array(readback.getMappedRange().slice(0))
    } finally {
        readback.destroy()
        source.destroy()
        target.destroy()
    }
}

function inputGrid({ kind, seed }) {
    const inputs = new Uint32Array(CELLS * 4 * 3)
    for (let y = 0; y < SIZE; y++) {
        for (let x = 0; x < SIZE; x++) {
            const i = y * SIZE + x
            inputs.set(gridInputs(kind, 3, x, y, seed), i * 4)
            inputs.set(gridInputs(kind, 3, x, y, seed + 1), (CELLS + i) * 4)
            inputs.set(gridInputs(kind, 3, x + 1, y, seed), (2 * CELLS + i) * 4)
        }
    }
    return inputs
}

function image(width, height, pixel) {
    const data = new Uint8ClampedArray(width * height * 4)
    for (let y = 0; y < height; y++) {
        for (let x = 0; x < width; x++) {
            const color = pixel(x, y, y * width + x)
            const start = (y * width + x) * 4
            if (Array.isArray(color)) data.set(color, start)
            else data.fill(color, start, start + 3)
            data[start + 3] = 255
        }
    }
    return new ImageData(data, width, height)
}

function bitFlipMap(name, { seed, kind }) {
    const fn = HASHES.get(name).arity[3]
    const counts = Array.from({ length: 96 }, () => new Uint16Array(32))
    const samples = 256
    for (let index = 0; index < samples; index++) {
        const args = gridInputs(kind, 3, index % SIZE, Math.floor(index / SIZE), seed)
        const baseline = fn(...args)[0]
        for (let input = 0; input < 96; input++) {
            const lane = Math.floor(input / 32)
            const original = args[lane]
            args[lane] = (original ^ (1 << (input % 32))) >>> 0
            const difference = baseline ^ fn(...args)[0]
            args[lane] = original
            for (let bit = 0; bit < 32; bit++) counts[input][bit] += (difference >>> bit) & 1
        }
    }
    return image(96, 32, (x, y) => counts[x][y] * 255 / samples)
}

function valueNoise(words, x, y) {
    const step = 8
    const gx = x / step
    const gy = y / step
    const ix = Math.floor(gx)
    const iy = Math.floor(gy)
    const fade = t => t * t * (3 - 2 * t)
    const mix = (a, b, t) => a + (b - a) * t
    const tx = fade(gx - ix)
    const ty = fade(gy - iy)
    const at = (x, y) => words[(y * SIZE + x) * 4] >>> 24
    return mix(mix(at(ix, iy), at(ix + 1, iy), tx), mix(at(ix, iy + 1), at(ix + 1, iy + 1), tx), ty)
}

function drawPanel(article, name, label, pixels, zoom, first) {
    const figure = document.createElement('figure')
    const caption = document.createElement('figcaption')
    caption.textContent = label
    const canvas = document.createElement('canvas')
    canvas.width = pixels.width
    canvas.height = pixels.height
    canvas.style.width = `${pixels.width * zoom}px`
    canvas.style.height = `${pixels.height * zoom}px`
    canvas.getContext('2d').putImageData(pixels, 0, 0)
    const container = document.createElement('div')
    container.className = 'pixels'
    container.append(canvas)
    figure.append(container, caption)
    article.append(figure)
    panels.set(name, pixels.data)
    if (first) panels.set(name.split(':')[1], pixels.data)
}

async function draw() {
    const id = ++generation
    const selection = { ...state }
    const order = (selection.blind ? blindOrder : names).filter(name => selection.hashes.includes(name))
    status.textContent = 'Rendering…'
    const inputs = inputGrid(selection)
    try {
        const backend = selection.backend === 'webgpu' ? renderGpu : renderGl
        const outputs = await Promise.all(order.map(name => backend(SHADERS.get(name), inputs)))
        if (id !== generation) return
        panels.clear()
        results.replaceChildren()
        for (const [index, name] of order.entries()) {
            const words = outputs[index]
            const article = document.createElement('article')
            const heading = document.createElement('h2')
            heading.textContent = selection.blind ? String.fromCharCode(65 + blindOrder.indexOf(name)) : HASHES.get(name).label
            const grid = document.createElement('div')
            grid.className = 'panels'
            article.append(heading, grid)
            const create = (key, label, pixels) => drawPanel(grid, `${name}:${key}`, label, pixels,
                selection.zoom, index === 0)
            const plane = (key, label, pixel) => create(key, label, image(SIZE, SIZE, pixel))
            plane('noise', 'Noise', (_, __, i) => words[i * 4] >>> 24)
            plane('bit', `Bit ${selection.bit}`, (_, __, i) => ((words[i * 4] >>> selection.bit) & 1) * 255)
            plane('outputs', 'Three outputs', (_, __, i) => [
                words[i * 4] >>> 24, words[i * 4 + 1] >>> 24, words[i * 4 + 2] >>> 24,
            ])
            plane('seed', 'Neighbouring seed', (_, __, i) => (
                ((words[i * 4] ^ words[(CELLS + i) * 4]) >>> selection.bit) & 1
            ) * 255)
            plane('cell', 'Next cell', (_, __, i) => (
                ((words[i * 4] ^ words[(2 * CELLS + i) * 4]) >>> selection.bit) & 1
            ) * 255)
            create('avalanche', 'Bit flips · input × output', bitFlipMap(name, selection))
            create('value', 'Value noise', image(SIZE * 3, SIZE, (x, y) => valueNoise(words, x, y)))
            results.append(article)
        }
        status.textContent = order.length ? '' : 'Select a hash to compare.'
    } catch (error) {
        if (id !== generation) return
        panels.clear()
        results.replaceChildren()
        status.textContent = error.message
    }
}

function labeled(label, input, root = controls) {
    const wrapper = document.createElement('label')
    wrapper.append(label, input)
    root.append(wrapper)
    return input
}

function select(label, key, entries, handfish) {
    const input = labeled(label, document.createElement(handfish ? 'select-dropdown' : 'select'))
    if (handfish) input.setOptions(entries.map(([value, text]) => ({ value, text })))
    else for (const [value, text] of entries) input.add(new Option(text, value))
    input.value = String(state[key])
    input.addEventListener('change', () => setState({ [key]: key === 'zoom' ? Number(input.value) : input.value }))
}

function number(label, key, min, max, handfish) {
    const input = labeled(label, document.createElement(handfish ? 'slider-value' : 'input'))
    input.setAttribute('type', handfish ? 'int' : 'number')
    input.setAttribute('min', min)
    input.setAttribute('max', max)
    input.setAttribute('step', 1)
    input.setAttribute('value', state[key])
    input.addEventListener('change', () => setState({ [key]: Number(input.value) }))
}

function makeControls(handfish) {
    controls.replaceChildren()
    choices.replaceChildren()
    select('Backend', 'backend', [['webgl2', 'WebGL2'], ['webgpu', 'WebGPU']], handfish)
    select('Input grid', 'kind', GRIDS.map((key, i) => [key, ['Small', 'Negative', 'High bits', 'Float bits'][i]]), handfish)
    number('Seed', 'seed', 0, 0xffffffff, false)
    number('Bit', 'bit', 0, 31, handfish)
    select('Zoom', 'zoom', [['1', '1×'], ['2', '2×'], ['4', '4×']], handfish)
    const blind = labeled('Blind mode', document.createElement(handfish ? 'toggle-switch' : 'input'))
    if (!handfish) blind.type = 'checkbox'
    blind.checked = state.blind
    blind.addEventListener('change', () => setState({ blind: blind.checked }))
    for (const [index, name] of (state.blind ? blindOrder : names).entries()) {
        const input = document.createElement('input')
        input.type = 'checkbox'
        input.checked = state.hashes.includes(name)
        labeled(state.blind ? String.fromCharCode(65 + index) : HASHES.get(name).label, input, choices)
        input.addEventListener('change', () => setState({
            hashes: input.checked ? [...state.hashes, name] : state.hashes.filter(key => key !== name),
        }))
    }
}

let useHandfish = false
function setState(partial) {
    if (partial.blind && !state.blind) {
        blindOrder = [...names]
        for (let i = blindOrder.length - 1; i > 0; i--) {
            const j = Math.floor(Math.random() * (i + 1))
            const name = blindOrder[i]
            blindOrder[i] = blindOrder[j]
            blindOrder[j] = name
        }
    }
    Object.assign(state, partial)
    if ('blind' in partial) makeControls(useHandfish)
    return draw()
}

makeControls(false)
window.siftView = {
    ready: draw(),
    readPixels: panel => new Uint8Array(panels.get(panel) ?? []),
    setState,
}
import('https://handfish.noisefactor.io/0/handfish.esm.js').then(() => {
    useHandfish = ['select-dropdown', 'slider-value', 'toggle-switch'].every(tag => customElements.get(tag))
    if (useHandfish) makeControls(true)
}).catch(() => {})
