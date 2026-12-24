// One WebGL renderer paints every diorama in the app and copies the picture to plain 2D canvases,
// so any number of views can share four scenes and a single GPU context.
import * as THREE from 'three';
import { U } from './scenes/kit.js';
import { city } from './scenes/city.js';
import { alpine } from './scenes/alpine.js';
import { coast } from './scenes/coast.js';
import { desert } from './scenes/desert.js';
import { clamp, lerp } from './weather.js';

const BUILD = { city, alpine, coast, desert };
export const SCENES = { city: 'City', alpine: 'Mountains', coast: 'Coast', desert: 'Desert' };
const { smoothstep } = THREE.MathUtils;
const calm = matchMedia('(prefers-reduced-motion: reduce)');

let renderer, camera, bufferW = 0, bufferH = 0;
const built = {}, views = new Set();

/** Returns false when the browser has no WebGL. */
export function startStage() {
  try {
    renderer = new THREE.WebGLRenderer({ alpha: true, antialias: true });
  } catch { return false; }
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFShadowMap;
  renderer.toneMapping = THREE.NeutralToneMapping;
  renderer.setScissorTest(true);
  camera = new THREE.PerspectiveCamera(20, 1, 5, 120);
  requestAnimationFrame(frame);
  return true;
}

// ---------- weather effects shared by all scenes ----------

const TOP = 7.4;
function precipitation(count, geometry, vertex, color, opacity) {
  const g = new THREE.InstancedBufferGeometry().copy(geometry);
  const off = new Float32Array(count * 4);
  for (let i = 0; i < off.length; i++) off[i] = Math.random();
  g.setAttribute('off', new THREE.InstancedBufferAttribute(off, 4));
  const m = new THREE.Mesh(g, new THREE.ShaderMaterial({
    transparent: true, depthWrite: false,
    uniforms: { t: { value: 0 }, wind: { value: 0 }, c: { value: new THREE.Color(color) }, o: { value: opacity } },
    vertexShader: `attribute vec4 off; uniform float t, wind; varying float f;
      void main(){ vec3 p = position; float H = ${TOP.toFixed(1)}; ${vertex}
        gl_Position = projectionMatrix * viewMatrix * vec4(p, 1.); }`,
    fragmentShader: 'uniform vec3 c; uniform float o; varying float f; void main(){ gl_FragColor = vec4(c, o * f); }',
  }));
  m.frustumCulled = false;
  m.userData.count = count;
  return m;
}

function cloudMesh(seed) {
  const g = new THREE.Group(), geo = new THREE.IcosahedronGeometry(1, 3);
  const mat = new THREE.MeshStandardMaterial({ roughness: 1, color: '#fff' });
  [[0, 0, 0, 0.62], [0.62, -0.08, 0.1, 0.46], [-0.66, -0.1, 0.04, 0.44], [0.24, 0.3, -0.06, 0.46], [-0.3, 0.2, 0.12, 0.42], [1.05, -0.2, 0, 0.27], [-1.08, -0.2, 0.05, 0.26]].forEach(([x, y, z, r], i) => {
    const m = new THREE.Mesh(geo, mat);
    m.position.set(x, y, z);
    m.scale.set(r, r * (0.84 + 0.1 * Math.sin(seed + i)), r);
    m.castShadow = true;
    g.add(m);
  });
  g.userData.mat = mat;
  return g;
}

// x, y, z, size, and the cloud cover at which each one appears
const CLOUDS = [[3.4, 6.2, -1.6, 1.0, 0.03], [-3.4, 6.9, 2.4, 0.8, 0.3], [0.4, 7.4, 1.4, 1.15, 0.55], [2.9, 7.1, 2.9, 0.95, 0.7], [-2.6, 7.9, -2.4, 1.2, 0.78], [0.6, 8.1, -3.0, 1.1, 0.86]];

function diorama(name) {
  if (built[name]) return built[name];
  const model = BUILD[name](), scene = new THREE.Scene(), root = new THREE.Group();
  root.add(model.group);
  scene.add(root);
  const key = new THREE.DirectionalLight('#fff', 3), hemi = new THREE.HemisphereLight('#fff', '#b98', 1.5);
  key.castShadow = true;
  key.shadow.mapSize.set(2048, 2048);
  key.shadow.radius = 3;
  key.shadow.normalBias = 0.035;
  key.shadow.bias = -0.0004;
  Object.assign(key.shadow.camera, { left: -8.5, right: 8.5, top: 9, bottom: -8, near: 1, far: 50 });
  scene.add(key, hemi);
  const lamps = model.lights.map(([x, y, z, c, power]) => {
    const l = new THREE.PointLight(c, 0, 7, 1.6);
    l.position.set(x, y, z);
    l.userData.power = power;
    model.group.add(l);
    return l;
  });
  const clouds = CLOUDS.map((c, i) => { const m = cloudMesh(i * 2.1); root.add(m); return m; });
  const rain = precipitation(620, new THREE.BoxGeometry(0.022, 0.42, 0.022), `
    float y = mod(off.y * H - t * (9. + off.w * 3.), H); float lean = wind * .5;
    p.x += p.y * lean; p += vec3((off.x - .5) * 9.6 + (y - H * .5) * lean, y, (off.z - .5) * 9.6);
    f = smoothstep(0., .5, y) * smoothstep(H, H - 1.2, y);`, '#a9cdf2', 0.62);
  const snow = precipitation(700, new THREE.IcosahedronGeometry(0.052, 0), `
    float y = mod(off.y * H - t * (.7 + off.w * .6), H); p *= .6 + off.w * .8;
    p += vec3((off.x - .5) * 9.6 + sin(t * .9 + off.w * 30.) * .3 + (y - H * .5) * wind * .9, y, (off.z - .5) * 9.6 + cos(t * .7 + off.x * 30.) * .3);
    f = smoothstep(0., .3, y) * smoothstep(H, H - 1., y);`, '#ffffff', 0.95);
  scene.add(rain, snow);
  scene.fog = new THREE.Fog('#dfe5ea', 10, 500);
  return (built[name] = { model, scene, root, key, hemi, lamps, clouds, rain, snow });
}

const A = new THREE.Color(), B = new THREE.Color();
const FRONT = new THREE.Vector3(1, 0, 1).normalize(), RIGHT = new THREE.Vector3(1, 0, -1).normalize();

function dress(d, s, t, still) {
  const day = smoothstep(s.alt, -4, 14), night = 1 - smoothstep(s.alt, -7, 5);
  const gloom = clamp(s.cloud * 0.55 + Math.max(s.rain, s.snow * 0.5, s.fog) * 0.35);
  s.night = clamp(night + gloom * 0.25 * (1 - night));
  U.uSnow.value = s.cover;
  U.uNight.value = s.night;
  U.uWet.value = clamp(s.rain * 1.6);

  // the sun crosses from left to right; once it has set the moon takes over from the back left
  const { key, hemi } = d;
  if (s.alt > -2) {
    const a = clamp(s.angle, -105, 105) * (Math.PI / 180);
    const e = Math.max(9, Math.min(62, s.alt * 1.1)) * (Math.PI / 180);
    key.position.copy(FRONT).multiplyScalar(Math.cos(a) * 0.75 + 0.15).addScaledVector(RIGHT, Math.sin(a)).normalize().multiplyScalar(Math.cos(e) * 24);
    key.position.y = Math.sin(e) * 24;
    key.color.lerpColors(A.set('#ff9a5a'), B.set('#fff3df'), smoothstep(s.alt, 0, 24));
    key.intensity = 3.5 * smoothstep(s.alt, -2, 9) * (1 - gloom * 0.78);
  } else {
    key.position.set(-6, 17, 9);
    key.color.set('#8ea6ff');
    key.intensity = 1.5 * smoothstep(-s.alt, 2, 9) * (1 - gloom * 0.5);
  }
  const strike = s.storm > 0.5 && !still ? Math.max(0, Math.sin(t * 1.3) - 0.985) * 66 * (Math.sin(t * 47) > -0.3 ? 1 : 0.2) : 0;
  hemi.color.lerpColors(A.set('#5663b8'), B.set('#dcebff'), day);
  hemi.groundColor.lerpColors(A.set('#4a3568'), B.set('#d8b99a'), day);
  hemi.intensity = lerp(2.0, 2.3, day) + gloom * 0.35 * day + strike * 4;
  d.lamps.forEach((l) => (l.intensity = l.userData.power * s.night * s.night));

  d.clouds.forEach((m, i) => {
    const [x, y, z, size, at] = CLOUDS[i];
    const k = smoothstep(s.cloud, at - 0.02, at + 0.18) * size;
    m.visible = k > 0.01;
    m.scale.setScalar(k);
    const drift = still ? 0 : Math.sin(t * (0.1 + s.wind * 0.12) + i * 1.9) * 0.9;
    m.position.set(x + drift, y + (d.model.height - 6) * 0.75 + Math.sin(t * 0.5 + i) * 0.1, z - drift);
    m.rotation.y = Math.PI / 4;
    m.userData.mat.color.lerpColors(A.set('#ffffff'), B.set('#8d99ad'), clamp(s.rain * 0.8 + s.storm * 0.5));
    m.userData.mat.emissive.set('#cfd8ff').multiplyScalar(strike * 0.5);
  });
  for (const [m, v] of [[d.rain, s.rain], [d.snow, s.snow]]) {
    m.geometry.instanceCount = Math.round(m.userData.count * v);
    m.visible = v > 0.02;
    m.material.uniforms.t.value = t + 100;
    m.material.uniforms.wind.value = s.wind;
  }
  d.rain.material.uniforms.c.value.lerpColors(A.set('#8fb4ff'), B.set('#7fb0e6'), day);
  d.scene.fog.color.lerpColors(A.set('#3a3a63'), B.set('#dfe5ea'), day);
  d.scene.fog.near = lerp(60, 34, s.fog);
  d.scene.fog.far = lerp(400, 58, s.fog);
  d.model.tick(t, s);
}

// ---------- views ----------

const FIELDS = ['alt', 'angle', 'cloud', 'rain', 'snow', 'cover', 'wind', 'fog', 'storm'];

/** Connects a 2D canvas to a diorama. `every` > 1 lowers the frame rate, for thumbnails. */
export function createView(canvas, { drag = false, every = 1, phase = 0, zoom = 1, headroom = 0 } = {}) {
  const v = { canvas, ctx: canvas.getContext('2d'), name: null, now: null, goal: null, yaw: [0, 0.35, -0.12, 0.2, 0.05, 0.3][phase % 6], spin: 0, every, tick: views.size, phase, zoom, headroom, dirty: true };
  v.show = (name, state, snap) => {
    if (snap || !v.now || name !== v.name) v.now = { ...state };
    v.name = name; v.goal = state; v.dirty = true;
  };
  v.remove = () => views.delete(v);
  if (drag) {
    let px = null, moved = 0;
    canvas.addEventListener('pointerdown', (e) => { px = e.clientX; canvas.setPointerCapture(e.pointerId); });
    canvas.addEventListener('pointermove', (e) => {
      if (px === null) return;
      v.spin = (e.clientX - px) * 0.009; v.yaw += v.spin; px = e.clientX; moved = performance.now(); v.held = true; v.dirty = true;
    });
    // a drag that had come to rest shouldn't start turning again when let go
    const end = () => { if (performance.now() - moved > 80) v.spin = 0; px = null; v.held = false; };
    canvas.addEventListener('pointerup', end);
    canvas.addEventListener('pointercancel', end);
    canvas.addEventListener('keydown', (e) => {
      const d = { ArrowLeft: -0.25, ArrowRight: 0.25 }[e.key];
      if (d) { v.yaw += d; v.dirty = true; e.preventDefault(); }
    });
  }
  views.add(v);
  return v;
}

let last = 0, count = 0;
function frame(ms) {
  requestAnimationFrame(frame);
  const dt = Math.min(0.1, (ms - last) / 1000);
  last = ms; count++;
  const still = calm.matches, t = still ? 4 : ms / 1000;
  for (const v of views) {
    if (!v.goal || (v.tick + count) % v.every) continue;
    if (still && !v.dirty) continue;
    const box = v.canvas.getBoundingClientRect();
    if (!box.width || box.bottom < 0 || box.top > innerHeight || box.right < 0 || box.left > innerWidth) continue;
    paint(v, box, dt * v.every, t, still);
    v.dirty = false;
  }
}

function paint(v, box, dt, t, still) {
  const dpr = Math.min(2, devicePixelRatio || 1), w = Math.round(v.canvas.clientWidth * dpr), h = Math.round(v.canvas.clientHeight * dpr);
  if (v.canvas.width !== w || v.canvas.height !== h) { v.canvas.width = w; v.canvas.height = h; }
  if (w > bufferW || h > bufferH) { bufferW = Math.max(w, bufferW); bufferH = Math.max(h, bufferH); renderer.setSize(bufferW, bufferH, false); }

  const k = still ? 1 : 1 - Math.exp(-dt * 7);
  for (const f of FIELDS) {
    // the hour angle jumps from +180 to -180 at midnight, and must not sweep back across the sky
    v.now[f] = f === 'angle' && Math.abs(v.goal.angle - v.now.angle) > 180 ? v.goal.angle : lerp(v.now[f], v.goal[f], k);
  }
  if (!v.held) { v.spin *= Math.exp(-dt * 3); v.yaw += v.spin; }

  const d = diorama(v.name);
  d.root.rotation.y = v.yaw + (still ? 0 : Math.sin(t * 0.32 + v.phase) * 0.16);
  d.root.position.y = still ? 0 : Math.sin(t * 0.8 + v.phase) * 0.1;
  dress(d, v.now, t, still);

  // headroom is extra canvas above the scene (behind the title) so that clouds aren't cut off
  const pad = v.headroom * dpr;
  const aspect = w / h, half = Math.tan((camera.fov / 2) * (Math.PI / 180));
  const dist = Math.max(14.6 / (2 * half * aspect), (13.4 * h) / (h - pad) / (2 * half)) / v.zoom;
  const e = 0.47;
  camera.aspect = aspect;
  camera.setViewOffset(w, h, 0, -pad / 2, w, h);
  camera.position.set(FRONT.x * Math.cos(e) * dist, 2.1 + Math.sin(e) * dist, FRONT.z * Math.cos(e) * dist);
  camera.near = dist - 14; camera.far = dist + 20;
  camera.lookAt(0, 2.1, 0);
  camera.updateProjectionMatrix();
  // fog distances are measured from the camera, so keep them relative to it
  d.scene.fog.near += dist - 40; d.scene.fog.far += dist - 40;

  renderer.setViewport(0, 0, w, h);
  renderer.setScissor(0, 0, w, h);
  renderer.render(d.scene, camera);
  v.ctx.clearRect(0, 0, w, h);
  v.ctx.drawImage(renderer.domElement, 0, bufferH - h, w, h, 0, 0, w, h);
}
