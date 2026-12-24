import * as THREE from 'three';
import { Kit, random, smoke, person } from './kit.js';

export function coast() {
  const g = new THREE.Group(), k = new Kit(), rnd = random(5);
  // seabed; the sea itself is a separate animated block
  k.slab('#2b8ea0', ['#2a7f95', '#c9a373', '#8f7a68']);
  k.box(0, 0, 0, 9.7, 0.12, 9.7, '#1f7f93', { bevel: 0.05, snow: 0 });

  // headland, built as stacked organic plates along the back-left
  const land = (pts, y, h, c, o) => {
    const s = new THREE.Shape(); s.moveTo(...pts[0]);
    s.splineThru([...pts.slice(1), pts[0]].map((p) => new THREE.Vector2(...p)));
    const geo = new THREE.ExtrudeGeometry(s, { depth: h, bevelSize: 0.08, bevelThickness: 0.08, bevelSegments: 2, curveSegments: 5 });
    k.add(geo, c, 0, y + h, 0, { r: [Math.PI / 2, 0, 0], ...o });
  };
  const P = [[-4.8, -4.8], [0, -4.85], [3.6, -4.7], [3.2, -3.0], [1.4, -2.0], [0.7, -0.2], [-0.6, 0.7], [-1.3, 2.4], [-2.6, 3.8], [-4.8, 4.2]];
  const shrink = (f) => P.map(([x, z]) => [-4.7 + (x + 4.7) * f, -4.7 + (z + 4.7) * f]);
  land(shrink(1), 0, 0.5, '#cfa47a'); land(shrink(0.96), 0.5, 0.55, '#dbb68d'); land(shrink(0.93), 1.1, 0.35, '#c4966b'); land(shrink(0.93), 1.5, 0.16, '#79bd5c');
  const Y = 1.74;

  // lighthouse
  k.at(-0.4, Y, -2.2, 0, () => {
    k.cyl(0, 0, 0, 0.95, 1.05, 0.2, '#d5d0c6', { seg: 28 });
    for (let i = 0; i < 6; i++) { const r = (y) => 0.72 - y * 0.075; k.cyl(0, 0.2 + i * 0.62, 0, r(i + 1), r(i), 0.62, i % 2 ? '#d93a35' : '#fbf7ef', { seg: 28 }); }
    k.cyl(0, 3.92, 0, 0.52, 0.42, 0.12, '#363d4d', { seg: 24 });
    for (let i = 0; i < 12; i++) k.cyl(Math.cos(i * 0.524) * 0.48, 4.04, Math.sin(i * 0.524) * 0.48, 0.015, 0.015, 0.22, '#363d4d', { seg: 5 });
    k.add(new THREE.TorusGeometry(0.48, 0.02, 6, 28), '#363d4d', 0, 4.27, 0, { r: [Math.PI / 2, 0, 0] });
    k.cyl(0, 4.04, 0, 0.27, 0.27, 0.5, '#fff0b5', { glow: '#ffe89a', gi: 5, snow: 0, seg: 18 });
    k.cyl(0, 4.54, 0, 0.04, 0.4, 0.34, '#d93a35', { seg: 20 }); k.ball(0, 4.93, 0, 0.07, '#363d4d');
    k.at(0, 0, 0, Math.PI / 4, () => {
      k.box(0, 0.2, 0.7, 0.36, 0.62, 0.1, '#8a4a2e', { bevel: 0.02 });
      for (const y of [1.6, 2.8]) k.box(0, y, 0.62 - y * 0.045, 0.2, 0.3, 0.1, '#4e6a86', { glow: '#ffc66e', gi: 2, snow: 0 });
    });
  });

  // keeper's house and shed
  k.at(-3.1, Y, -0.6, 0, () => {
    k.box(0, 0, 0, 1.7, 0.95, 1.3, '#fbf6ea', { bevel: 0.03 });
    k.roof(0, 0.93, 0, 2.0, 0.75, 1.75, '#d9503c', '#fbf6ea', { over: 0.35 });
    k.box(-0.4, 0, 0.66, 0.32, 0.62, 0.04, '#2f6f8f');
    for (const x of [0.12, 0.55]) k.box(x, 0.34, 0.66, 0.28, 0.32, 0.04, '#a9d0e2', { glow: '#ffc260', gi: 2, snow: 0 });
    k.box(0.86, 0.34, 0, 0.04, 0.32, 0.34, '#a9d0e2', { glow: '#ffc260', gi: 2, snow: 0 });
    k.box(0.5, 1.1, -0.35, 0.24, 0.8, 0.24, '#b06a4d');
  });
  for (let i = 0; i < 8; i++) k.box(-4.3 + i * 0.36, Y, 0.75, 0.08, 0.32, 0.05, '#fff');
  k.box(-3.05, Y + 0.18, 0.75, 2.7, 0.05, 0.04, '#fff');
  for (let i = 0; i < 26; i++) { const x = -4.3 + rnd() * 4.4, z = -4.3 + rnd() * 2.0; if (Math.hypot(x + 0.4, z + 2.2) > 1.2) k.ball(x, Y, z, 0.1 + rnd() * 0.16, rnd() > 0.4 ? '#4f9c4c' : '#e8a5c4', { detail: 1, flat: true }); }
  for (let i = 0; i < 6; i++) k.cyl(-1.3 - i * 0.28, Y - 0.02, -1.35 + i * 0.17, 0.15, 0.15, 0.03, '#e6d3ad', { seg: 8 });

  // boulders at the waterline
  for (const [x, z, r] of [[1.9, -1.3, 0.55], [1.2, 0.7, 0.5], [0.2, 1.6, 0.42], [-0.6, 2.7, 0.5], [-1.9, 4.1, 0.45], [2.8, -2.3, 0.4], [1.9, 1.5, 0.32], [0.7, 3.2, 0.36], [4.0, -3.9, 0.5], [-3.6, 4.5, 0.3]]) k.rock(x, 0.55, z, r, rnd() > 0.5 ? '#b9a08c' : '#a08c7f');

  // pier with steps down from the headland
  for (let i = 0; i < 13; i++) k.box(3.1, 1.02, -3.0 + i * 0.29, 0.85, 0.07, 0.25, i % 2 ? '#a8744a' : '#b98454');
  for (const z of [-2.7, -1.2, 0.4]) for (const x of [2.75, 3.45]) k.cyl(x, 0, z, 0.06, 0.07, 1.4, '#7d5434', { seg: 8 });
  for (let i = 0; i < 3; i++) k.box(3.1, 1.1 + i * 0.18, -3.15 - i * 0.2, 0.85, 0.14, 0.25, '#b98454');
  k.box(3.45, 1.42, 0.4, 0.14, 0.2, 0.14, '#ffe3a0', { glow: '#ffcf70', gi: 4 });

  // sea
  const N = 34, sea = new THREE.PlaneGeometry(9.6, 9.6, N, N).rotateX(-Math.PI / 2);
  const water = new THREE.Mesh(sea, new THREE.MeshStandardMaterial({ color: '#2fb4c4', transparent: true, opacity: 0.86, roughness: 0.22, flatShading: true, vertexColors: true }));
  sea.setAttribute('color', new THREE.BufferAttribute(new Float32Array(sea.attributes.position.count * 3).fill(1), 3));
  water.receiveShadow = true;
  const sides = new THREE.Mesh(new THREE.BoxGeometry(9.58, 0.55, 9.58), new THREE.MeshStandardMaterial({ color: '#1f9fb3', transparent: true, opacity: 0.6, roughness: 0.3 }));
  sides.position.y = 0.2;

  const boat = (hull, sail) => {
    const b = new Kit();
    const s = new THREE.Shape(); s.moveTo(-0.5, -0.22); s.lineTo(0.2, -0.24); s.quadraticCurveTo(0.6, -0.12, 0.72, 0); s.quadraticCurveTo(0.6, 0.12, 0.2, 0.24); s.lineTo(-0.5, 0.22); s.closePath();
    b.add(new THREE.ExtrudeGeometry(s, { depth: 0.24, bevelEnabled: false }), hull, 0, 0.2, 0, { r: [Math.PI / 2, 0, 0] });
    b.add(new THREE.ExtrudeGeometry(s, { depth: 0.05, bevelEnabled: false }), '#fff', 0, 0.23, 0, { r: [Math.PI / 2, 0, 0], s: [1.04, 1.06, 1] });
    if (sail) {
      b.cyl(0.08, 0.2, 0, 0.02, 0.025, 1.5, '#8a5a38', { seg: 6 });
      const v = new THREE.Shape([new THREE.Vector2(0, 0), new THREE.Vector2(-0.6, 0), new THREE.Vector2(0, 1.25)]);
      b.add(new THREE.ExtrudeGeometry(v, { depth: 0.02, bevelEnabled: false }), '#fff8ec', 0.04, 0.38, 0);
      const j = new THREE.Shape([new THREE.Vector2(0, 0), new THREE.Vector2(0.45, 0), new THREE.Vector2(0, 0.95)]);
      b.add(new THREE.ExtrudeGeometry(j, { depth: 0.02, bevelEnabled: false }), '#f2b134', 0.13, 0.38, 0);
    } else { b.box(-0.12, 0.2, 0, 0.36, 0.34, 0.3, '#fff', { bevel: 0.04 }); b.box(-0.12, 0.33, 0, 0.38, 0.12, 0.24, '#7fa9c4', { glow: '#ffd48a', gi: 2 }); }
    return b.build();
  };
  const boats = [boat('#d93a35', true), boat('#2f5fa8', false), boat('#f0a531', false)];
  const spots = [[3.0, 3.1, 0.6], [2.2, -0.4, 1.4], [0.9, 4.2, -0.4]];
  boats.forEach((b, i) => b.position.set(spots[i][0], 0.5, spots[i][1]));

  // the beam
  const cone = new THREE.ConeGeometry(0.95, 7, 24, 1, true).translate(0, -3.5, 0).rotateZ(Math.PI / 2);
  const beamMat = new THREE.ShaderMaterial({
    transparent: true, depthWrite: false, side: THREE.DoubleSide, blending: THREE.AdditiveBlending, uniforms: { uA: { value: 0 } },
    vertexShader: 'varying float d; void main(){ d = position.x / 7.; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.); }',
    fragmentShader: 'uniform float uA; varying float d; void main(){ float a = uA * pow(1. - abs(d), 1.6); gl_FragColor = vec4(vec3(1., .9, .6) * a, a * .5); }',
  });
  const beam = new THREE.Group(); beam.position.set(-0.4, Y + 4.28, -2.2);
  const b1 = new THREE.Mesh(cone, beamMat), b2 = new THREE.Mesh(cone, beamMat); b2.rotation.y = Math.PI; beam.add(b1, b2);

  // gulls
  const gulls = Array.from({ length: 4 }, () => {
    const m = new THREE.Group(), geo = new THREE.BoxGeometry(0.34, 0.025, 0.12).translate(0.17, 0, 0), mat = new THREE.MeshLambertMaterial({ color: '#ffffff' });
    const l = new THREE.Mesh(geo, mat), r = new THREE.Mesh(geo, mat); r.rotation.y = Math.PI; m.add(l, r); return m;
  });
  const keeper = person(3.1, 0.2, '#f2c230', '#2f5fa8'); keeper.position.y = 1.09;
  const puffs = smoke(-2.6, Y + 1.95, -0.95);
  boats.forEach((b, i) => (b.name = `boat${i}`)); keeper.name = 'keeper';
  g.add(k.build(), sides, water, beam, ...boats, ...gulls, keeper, puffs);

  const height = (x, z, t, a) => a * (Math.sin(x * 1.1 + t * 1.5) * 0.5 + Math.sin(z * 1.5 - t * 1.2 + x * 0.6) * 0.5 + Math.sin((x + z) * 2.6 + t * 2.3) * 0.22);
  return {
    group: g, height: 7,
    lights: [[-2.4, Y + 0.8, 0.6, '#ffb85e', 9], [3.1, 2.0, 0.9, '#ffcf80', 7], [-0.4, Y + 4.4, -1.4, '#ffe6a0', 6]],
    tick(t, s) {
      const a = 0.05 + s.wind * 0.2, p = sea.attributes.position, c = sea.attributes.color;
      for (let i = 0; i < p.count; i++) {
        const y = height(p.getX(i), p.getZ(i), t, a); p.setY(i, 0.5 + y);
        const foam = Math.max(0, y / a - 0.75) * s.wind * 3; c.setXYZ(i, 1 + foam * 2.2, 1 + foam * 0.5, 1 + foam * 0.4);
      }
      p.needsUpdate = c.needsUpdate = true;
      boats.forEach((b, i) => {
        const [x, z, r] = spots[i];
        b.position.y = 0.46 + height(x, z, t, a);
        b.rotation.set(Math.sin(t * 1.3 + i) * a * 0.8, r + Math.sin(t * 0.3 + i) * 0.12, Math.cos(t * 1.1 + i) * a * 0.8);
      });
      beam.rotation.y = t * 0.7; const lit = THREE.MathUtils.smoothstep(s.night, 0.4, 0.8); beamMat.uniforms.uA.value = lit * 0.6; beam.visible = lit > 0.02;
      gulls.forEach((m, i) => {
        const u = t * (0.35 + i * 0.04) + i * 1.7, r = 2 + i * 0.5;
        m.position.set(1.2 + Math.cos(u) * r, 4.4 + i * 0.4 + Math.sin(u * 2) * 0.2, 0.6 + Math.sin(u) * r); m.rotation.y = -u;
        const f = Math.sin(t * 7 + i) * 0.35; m.children[0].rotation.z = f; m.children[1].rotation.z = f;
        m.visible = s.night < 0.6 && s.rain < 0.3;
      });
      keeper.userData.umbrella.scale.setScalar(Math.max(0.001, Math.min(1, s.rain * 6)));
      puffs.userData.tick(t, 0.2 + s.wind);
    },
  };
}
