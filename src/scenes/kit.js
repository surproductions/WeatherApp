// A tiny modelling kit. Everything static in a diorama is merged into one mesh with vertex
// colours, and one shared shader adds snow, wet surfaces and night-time glow.
import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { RoundedBoxGeometry } from 'three/addons/geometries/RoundedBoxGeometry.js';

export const U = { uSnow: { value: 0 }, uNight: { value: 0 }, uWet: { value: 0 } };

export const toyMaterial = new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 0.82 });
toyMaterial.onBeforeCompile = (sh) => {
  Object.assign(sh.uniforms, U);
  sh.vertexShader = sh.vertexShader
    .replace('#include <common>', `#include <common>
      attribute vec3 aGlow; attribute float aSnow;
      varying vec3 vGlow; varying float vSnow; varying vec3 vUp; varying vec3 vPos;`)
    .replace('#include <begin_vertex>', `#include <begin_vertex>
      vGlow = aGlow; vSnow = aSnow; vPos = position; vUp = mat3(modelMatrix) * normal;`);
  sh.fragmentShader = sh.fragmentShader
    .replace('#include <common>', `#include <common>
      uniform float uSnow, uNight, uWet;
      varying vec3 vGlow; varying float vSnow; varying vec3 vUp; varying vec3 vPos;`)
    .replace('#include <color_fragment>', `#include <color_fragment>
      float patchy = .5 + .25 * sin(vPos.x * 2.3 + vPos.z * 1.1) + .25 * sin(vPos.z * 3.1 - vPos.x * 1.7);
      float lie = smoothstep(.25, .7, normalize(vUp).y) * vSnow * smoothstep(patchy * .6, patchy * .6 + .4, uSnow);
      diffuseColor.rgb *= 1. - .28 * uWet * smoothstep(.5, .9, normalize(vUp).y);
      diffuseColor.rgb = mix(diffuseColor.rgb, vec3(.9, .94, 1.), lie);`)
    .replace('#include <roughnessmap_fragment>', `#include <roughnessmap_fragment>
      roughnessFactor = mix(roughnessFactor, .28, uWet * smoothstep(.6, .95, normalize(vUp).y));`)
    .replace('#include <emissivemap_fragment>', `#include <emissivemap_fragment>
      totalEmissiveRadiance += vGlow * uNight;`);
};

const col = new THREE.Color(), dummy = new THREE.Object3D();

export class Kit {
  parts = [];
  stack = [new THREE.Matrix4()];

  /** Runs fn with everything it adds moved to (x, y, z) and turned by ry. */
  at(x, y, z, ry, fn) {
    dummy.position.set(x, y, z); dummy.rotation.set(0, ry, 0); dummy.scale.setScalar(1); dummy.updateMatrix();
    this.stack.push(this.stack.at(-1).clone().multiply(dummy.matrix));
    fn(this);
    this.stack.pop();
    return this;
  }

  /** o: r rotation, s scale, glow colour at night, gi glow strength, snow 0..1, flat, paint(x,y,z) */
  add(geo, color, x, y, z, o = {}) {
    let g = geo.index ? geo.toNonIndexed() : geo;
    if (o.flat) g.computeVertexNormals();
    dummy.position.set(x, y, z); dummy.rotation.set(...(o.r ?? [0, 0, 0])); dummy.scale.set(...(o.s ?? [1, 1, 1])); dummy.updateMatrix();
    g.applyMatrix4(dummy.matrix);
    const n = g.attributes.position.count, p = g.attributes.position;
    const c = new Float32Array(n * 3), e = new Float32Array(n * 3), w = new Float32Array(n).fill(o.snow ?? 1);
    for (let i = 0; i < n; i++) {
      if (o.paint) { const f = i - (i % 3); col.set(o.paint((p.getX(f) + p.getX(f + 1) + p.getX(f + 2)) / 3, (p.getY(f) + p.getY(f + 1) + p.getY(f + 2)) / 3, (p.getZ(f) + p.getZ(f + 1) + p.getZ(f + 2)) / 3)); }
      else col.set(color);
      col.toArray(c, i * 3);
    }
    if (o.glow) { col.set(o.glow).multiplyScalar(o.gi ?? 1); for (let i = 0; i < n; i++) col.toArray(e, i * 3); }
    g.applyMatrix4(this.stack.at(-1));
    const out = new THREE.BufferGeometry();
    out.setAttribute('position', g.attributes.position);
    out.setAttribute('normal', g.attributes.normal);
    out.setAttribute('color', new THREE.BufferAttribute(c, 3));
    out.setAttribute('aGlow', new THREE.BufferAttribute(e, 3));
    out.setAttribute('aSnow', new THREE.BufferAttribute(w, 1));
    this.parts.push(out);
    return this;
  }

  /** Box standing on y. */
  box(x, y, z, w, h, d, c, o = {}) {
    const b = o.bevel ? new RoundedBoxGeometry(w, h, d, 2, o.bevel) : new THREE.BoxGeometry(w, h, d);
    return this.add(b, c, x, y + h / 2, z, o);
  }
  cyl(x, y, z, top, bottom, h, c, o = {}) {
    return this.add(new THREE.CylinderGeometry(top, bottom, h, o.seg ?? 16), c, x, y + h / 2, z, o);
  }
  ball(x, y, z, r, c, o = {}) {
    return this.add(new THREE.IcosahedronGeometry(r, o.detail ?? 2), c, x, y, z, o);
  }
  rock(x, y, z, r, c, o = {}) {
    const g = new THREE.IcosahedronGeometry(r, 1), p = g.attributes.position;
    for (let i = 0; i < p.count; i++) {
      const k = 0.85 + 0.25 * Math.sin(p.getX(i) / r * 5 + x * 7) * Math.cos(p.getZ(i) / r * 4 + z * 5);
      p.setXYZ(i, p.getX(i) * k, p.getY(i) * k * 0.75, p.getZ(i) * k);
    }
    return this.add(g, c, x, y, z, { flat: true, ...o });
  }
  /** Gable roof as two slabs plus end walls, ridge along x. */
  roof(x, y, z, w, h, d, c, wall, o = {}) {
    const a = Math.atan2(h, d / 2), len = Math.hypot(h, d / 2) + 0.12, t = o.t ?? 0.12;
    for (const s of [1, -1])
      this.add(new THREE.BoxGeometry(w, t, len), c, x, y + h / 2 + t / 2, z + (s * d) / 4, { r: [s * a, 0, 0] });
    const tri = new THREE.Shape([new THREE.Vector2(-d / 2 + 0.15, 0), new THREE.Vector2(d / 2 - 0.15, 0), new THREE.Vector2(0, h - 0.04)]);
    const inset = w - (o.over ?? 0.5);
    this.add(new THREE.ExtrudeGeometry(tri, { depth: inset, bevelEnabled: false }), wall, x - inset / 2, y, z, { r: [0, Math.PI / 2, 0] });
    return this;
  }

  /** The floating slab: a surface layer over bands of earth, with a few pebbles showing. */
  slab(top, layers = ['#b98552', '#a06b3f', '#8f8a94'], S = 10) {
    const plate = (size, h, y, c, r = 0.7, o) => {
      const a = size / 2, s = new THREE.Shape();
      s.moveTo(-a + r, -a); s.lineTo(a - r, -a); s.quadraticCurveTo(a, -a, a, -a + r);
      s.lineTo(a, a - r); s.quadraticCurveTo(a, a, a - r, a); s.lineTo(-a + r, a);
      s.quadraticCurveTo(-a, a, -a, a - r); s.lineTo(-a, -a + r); s.quadraticCurveTo(-a, -a, -a + r, -a);
      const b = 0.05;
      const g = new THREE.ExtrudeGeometry(s, { depth: h - 2 * b, bevelSize: b, bevelThickness: b, bevelOffset: -b, bevelSegments: 2, curveSegments: 6 });
      this.add(g, c, 0, y - b, 0, { r: [Math.PI / 2, 0, 0], ...o });
    };
    plate(S, 0.34, 0, top);
    plate(S - 0.1, 0.55, -0.32, layers[0], 0.65, { snow: 0 });
    plate(S - 0.2, 0.4, -0.84, layers[1], 0.6, { snow: 0 });
    plate(S - 0.5, 0.3, -1.2, layers[2], 0.6, { snow: 0 });
    const rnd = random(7);
    for (let i = 0; i < 44; i++) {
      const u = (rnd() - 0.5) * (S - 1.8), e = S / 2 - 0.08, y = -0.45 - rnd() * 0.65, side = i % 4;
      this.ball(...[[u, y, e], [e, y, u], [u, y, -e], [-e, y, u]][side], 0.05 + rnd() * 0.1, rnd() > 0.5 ? '#e2c9a4' : '#c7a47c', { detail: 1, snow: 0 });
    }
    return this;
  }

  build() {
    const m = new THREE.Mesh(mergeGeometries(this.parts), toyMaterial);
    m.castShadow = m.receiveShadow = true;
    return m;
  }
}

/** Small repeatable random generator, so scenes look the same every visit. */
export function random(seed) {
  return () => {
    seed = (seed + 0x6d2b79f5) | 0;
    let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

// ---------- shared props ----------

export function pine(k, x, z, s = 1, c = '#2f7a4c') {
  k.cyl(x, 0, z, 0.08 * s, 0.1 * s, 0.4 * s, '#7a5233', { seg: 7 });
  [[0.62, 0.9, 0.3], [0.5, 0.8, 0.8], [0.34, 0.75, 1.28]].forEach(([r, h, y], i) =>
    k.cyl(x, y * s, z, 0, r * s, h * s, i % 2 ? '#38895a' : c, { seg: 9, flat: true }));
}

export function lamp(k, x, z, dir = 0) {
  k.cyl(x, 0, z, 0.03, 0.05, 1.7, '#3a4152', { seg: 8 });
  k.at(x, 1.7, z, dir, () => {
    k.box(0.2, -0.05, 0, 0.45, 0.05, 0.05, '#3a4152');
    k.box(0.4, -0.13, 0, 0.24, 0.09, 0.13, '#fff3d0', { glow: '#ffd890', gi: 3 });
  });
}

/** A person; returns a group whose umbrella shows when it rains. */
export function person(x, z, shirt, brolly) {
  const g = new THREE.Group(), k = new Kit(), u = new Kit();
  k.cyl(0, 0, 0, 0.07, 0.08, 0.2, '#2f3650', { seg: 8 });
  k.cyl(0, 0.19, 0, 0.07, 0.11, 0.24, shirt, { seg: 10 });
  k.ball(0, 0.52, 0, 0.1, '#f0c3a0', { snow: 0 });
  k.ball(0, 0.555, -0.015, 0.1, '#33261f');
  u.cyl(0.1, 0.35, 0, 0.012, 0.012, 0.5, '#444', { seg: 6 });
  u.cyl(0.1, 0.74, 0, 0.02, 0.32, 0.16, brolly, { seg: 8, flat: true });
  const umbrella = u.build();
  umbrella.name = 'umbrella';
  g.add(k.build(), umbrella);
  g.position.set(x, 0, z);
  g.userData.umbrella = umbrella;
  return g;
}

export function car(body, cabin = '#dcecf5', pickup = false) {
  const k = new Kit();
  k.box(0, 0.12, 0, 1.15, 0.24, 0.56, body, { bevel: 0.07 });
  k.box(pickup ? 0.12 : -0.04, 0.32, 0, pickup ? 0.4 : 0.62, 0.24, 0.48, cabin, { bevel: 0.07 });
  k.box(pickup ? 0.12 : -0.04, 0.52, 0, pickup ? 0.36 : 0.54, 0.06, 0.44, body, { bevel: 0.025 });
  for (const x of [-0.34, 0.34]) for (const z of [-0.27, 0.27]) k.add(new THREE.CylinderGeometry(0.13, 0.13, 0.1, 14), '#23262e', x, 0.13, z, { r: [Math.PI / 2, 0, 0], snow: 0 });
  for (const z of [-0.17, 0.17]) {
    k.box(0.57, 0.2, z, 0.03, 0.08, 0.11, '#fffbe6', { glow: '#fff0b8', gi: 4 });
    k.box(-0.57, 0.2, z, 0.03, 0.07, 0.11, '#d8303a', { glow: '#ff2030', gi: 2 });
  }
  return k.build();
}

/** Drives something from a to b in a loop, popping in and out at the slab's edges. */
export function drive(obj, t, period, from, to, axis = 'x') {
  const u = (((t / period) % 1) + 1) % 1;
  obj.position[axis] = from + (to - from) * u;
  const s = THREE.MathUtils.smoothstep(Math.min(u, 1 - u), 0, 0.05);
  obj.scale.setScalar(Math.max(0.001, s));
}

const puffGeo = new THREE.IcosahedronGeometry(1, 2);
export function smoke(x, y, z, n = 5) {
  const g = new THREE.Group();
  g.position.set(x, y, z);
  for (let i = 0; i < n; i++) g.add(new THREE.Mesh(puffGeo, new THREE.MeshLambertMaterial({ color: '#ffffff', transparent: true })));
  g.userData.tick = (t, wind) => g.children.forEach((m, i) => {
    const u = (t * 0.22 + i / n) % 1;
    m.position.set(u * wind * 2.4 + Math.sin(t + i * 2) * 0.06, u * 1.5, -u * wind);
    m.scale.setScalar(0.07 + u * 0.2);
    m.material.opacity = 0.75 * (1 - u) * Math.min(1, u * 8);
  });
  return g;
}
