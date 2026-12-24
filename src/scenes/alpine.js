import * as THREE from 'three';
import { Kit, random, pine, lamp, smoke } from './kit.js';

export function alpine() {
  const g = new THREE.Group(), k = new Kit(), rnd = random(11);
  k.slab('#7cc05a', ['#b98552', '#a06b3f', '#8f8a94']);
  for (let i = 0; i < 70; i++) {
    const x = (rnd() - 0.5) * 9, z = (rnd() - 0.5) * 9;
    k.cyl(x, 0, z, 0, 0.05, 0.12, '#5fa646', { seg: 4 });
    if (i % 4 === 0) k.ball(x + 0.1, 0.07, z, 0.04, ['#fff', '#ffd94f', '#f58fb0'][i % 3], { detail: 0 });
  }

  // the mountain: ridged cones with painted snow line
  const peak = (x, z, r, h, line) => {
    const geo = new THREE.CylinderGeometry(0.02, r, h, 26, 12), p = geo.attributes.position;
    for (let i = 0; i < p.count; i++) {
      const px = p.getX(i), py = p.getY(i), pz = p.getZ(i), a = Math.atan2(pz, px), up = (py + h / 2) / h;
      const f = 1 + (Math.sin(a * 5 + up * 3) * 0.16 + Math.sin(a * 9 - up * 7) * 0.09) * (1 - up * 0.5) - 0.12 * Math.sin(up * Math.PI);
      p.setXYZ(i, px * f + up * up * 0.25, py, pz * f);
    }
    k.add(geo, '', x, h / 2, z, {
      flat: true,
      paint: (a, y, b) => (y > line + Math.sin(a * 6 + b * 5) * 0.4 ? '#f7faff' : y < 0.5 ? '#7f9474' : Math.sin(a * 9 + y * 5) > 0.2 ? '#8b919f' : '#7b818f'),
    });
  };
  peak(-2.3, -2.4, 2.5, 5.6, 4.0);
  peak(-3.9, -3.2, 1.25, 3.2, 2.7);
  peak(-0.6, -3.7, 1.25, 2.9, 2.5);

  // chalet
  k.at(1.7, 0, -0.9, 0, () => {
    k.box(0, 0, 0, 2.9, 0.75, 2.3, '#d9d2c5', { bevel: 0.04 });
    k.box(0, 0.75, 0, 2.8, 1.15, 2.2, '#96582f');
    for (let i = 1; i < 5; i++) k.box(0, 0.75 + i * 0.23, 0, 2.83, 0.025, 2.23, '#7a4524');
    k.at(0, 0, 0, Math.PI / 2, () => {
      k.roof(0, 1.85, 0, 3.3, 1.35, 3.9, '#6b3d24', '#a4632f', { over: 1.1, t: 0.16 });
      for (let i = 0; i < 6; i++) for (const s of [1, -1]) k.box(0, 2.0 + i * 0.215, s * (1.82 - i * 0.31), 3.36, 0.03, 0.06, '#54301c', { r: [s * 0.6, 0, 0] });
    });
    const win = (x, y, z, turn) => k.at(x, y, z, turn, () => {
      k.box(0, 0, 0, 0.42, 0.46, 0.05, '#cfe6f2', { glow: '#ffc060', gi: 2, snow: 0 });
      k.box(0, 0.21, 0.03, 0.42, 0.03, 0.02, '#fff', { snow: 0 }); k.box(0, 0, 0.03, 0.03, 0.46, 0.02, '#fff', { snow: 0 });
      for (const s of [-0.31, 0.31]) k.box(s, 0, 0.01, 0.16, 0.48, 0.05, '#2f7d5b', { snow: 0 });
      k.box(0, -0.12, 0.1, 0.62, 0.1, 0.16, '#6b3d24');
      for (let i = 0; i < 5; i++) k.ball(-0.24 + i * 0.12, 0.02, 0.12, 0.065, i % 2 ? '#e2373f' : '#ff6f7d', { detail: 1 });
    });
    win(-0.85, 1.15, 1.12, 0); win(0.85, 1.15, 1.12, 0); win(0, 2.2, 1.12, 0);
    win(1.42, 1.15, 0.5, Math.PI / 2); win(1.42, 1.15, -0.5, Math.PI / 2);
    k.box(0, 0, 1.16, 0.5, 0.72, 0.06, '#5c3219'); k.box(0, 0.78, 1.45, 2.9, 0.07, 0.65, '#7a4524');
    for (let i = 0; i < 12; i++) k.box(-1.4 + i * 0.255, 0.85, 1.74, 0.05, 0.3, 0.04, '#8d5430');
    k.box(0, 1.13, 1.74, 2.9, 0.05, 0.07, '#6b3d24');
    for (const x of [-1.3, 1.3]) k.box(x, 0, 1.68, 0.1, 0.8, 0.1, '#6b3d24');
    k.box(0.75, 2.3, -0.55, 0.42, 1.35, 0.42, '#b8b2a8', { bevel: 0.03 }); k.box(0.75, 3.62, -0.55, 0.54, 0.1, 0.54, '#8f8a82');
    // woodpile
    for (let r = 0; r < 3; r++) for (let i = 0; i < 5 - r; i++)
      k.add(new THREE.CylinderGeometry(0.09, 0.09, 0.5, 8), i % 2 ? '#c89058' : '#b47a45', 1.75, 0.1 + r * 0.16, -0.75 + r * 0.09 + i * 0.18, { r: [0, 0, Math.PI / 2] });
  });

  // pond, path, fence
  k.cyl(-2.4, -0.02, 2.0, 1.3, 1.3, 0.06, '#d9c9a0', { seg: 32, s: [1, 1, 0.75] });
  k.cyl(-2.4, 0.0, 2.0, 1.15, 1.15, 0.07, '#57b9de', { seg: 32, s: [1, 1, 0.72], snow: 0.55 });
  for (let i = 0; i < 9; i++) k.rock(-2.4 + Math.cos(i * 0.7) * 1.3, 0.05, 2 + Math.sin(i * 0.7) * 0.95, 0.12 + rnd() * 0.12, '#a9adb5');
  for (let i = 0; i < 9; i++) k.cyl(1.7 - Math.sin(i * 0.5) * 0.6, 0, 0.95 + i * 0.45, 0.2, 0.22, 0.05, '#dccba4', { seg: 9, s: [1.2, 1, 1] });
  for (let i = 0; i < 9; i++) { k.box(-4.6, 0, -0.2 + i * 0.58, 0.09, 0.45, 0.09, '#9b6b42'); if (i < 9 && i > 0) k.box(-4.6 + (i - 0) * 0.58, 0, 4.55, 0.09, 0.45, 0.09, '#9b6b42'); }
  for (const y of [0.18, 0.34]) { k.box(-4.6, y, 2.12, 0.05, 0.05, 4.8, '#b07d50'); k.box(-2.3, y, 4.55, 4.7, 0.05, 0.05, '#b07d50'); }

  [[-4.2, -0.9, 0.85], [-3.6, 0.1, 0.65], [4.1, -3.9, 1.35], [3.1, -4.2, 1.05], [4.4, -2.6, 1.0], [1.6, -4.2, 1.2], [4.2, 2.6, 1.15], [3.5, 3.7, 0.9], [4.4, 4.0, 0.75], [4.4, 1.3, 0.7], [-4.2, 4.0, 0.6]].forEach(([x, z, s]) => pine(k, x, z, s));
  lamp(k, 0.4, 2.2, 0);
  // sheep
  for (const [x, z, a] of [[-0.6, 3.3, 0.5], [0.3, 4.1, 2.4], [-0.9, 0.9, -0.6]]) k.at(x, 0, z, a, () => {
    k.ball(0, 0.27, 0, 0.2, '#fbf8f1', { s: [1.35, 1, 1], detail: 1 }); k.ball(0.29, 0.33, 0, 0.1, '#4a4038', { detail: 1 });
    for (const a of [-0.13, 0.13]) for (const b of [-0.08, 0.08]) k.box(a, 0, b, 0.045, 0.16, 0.045, '#4a4038');
  });

  // cable car: mast by the chalet, cable to the shoulder of the mountain
  const A = new THREE.Vector3(-0.35, 2.7, 1.0), B = new THREE.Vector3(-1.9, 4.6, -1.7);
  k.box(A.x, 0, A.z, 0.14, 2.75, 0.14, '#5a6274'); k.box(A.x, 2.65, A.z, 0.5, 0.08, 0.14, '#5a6274');
  const dir = B.clone().sub(A), mid = A.clone().add(B).multiplyScalar(0.5);
  const tilt = new THREE.Euler().setFromQuaternion(new THREE.Quaternion().setFromUnitVectors(new THREE.Vector3(0, 1, 0), dir.clone().normalize()));
  k.add(new THREE.CylinderGeometry(0.018, 0.018, dir.length(), 5), '#3c4353', mid.x, mid.y, mid.z, { r: [tilt.x, tilt.y, tilt.z], snow: 0 });
  const cab = new Kit();
  cab.box(0, -0.3, 0, 0.03, 0.3, 0.03, '#3c4353').box(0, -0.72, 0, 0.42, 0.44, 0.34, '#dc3038', { bevel: 0.07 }).box(0, -0.52, 0, 0.44, 0.17, 0.27, '#d6ecf7', { glow: '#ffd58a', gi: 1.8, snow: 0 });
  const cabin = cab.build();

  // a snowman turns up once enough snow has settled
  const sm = new Kit();
  sm.ball(0, 0.27, 0, 0.32, '#fff').ball(0, 0.72, 0, 0.23, '#fff').ball(0, 1.05, 0, 0.17, '#fff');
  sm.cyl(0, 1.17, 0, 0.12, 0.12, 0.2, '#2a2e3b', { snow: 0.3 }).cyl(0, 1.16, 0, 0.2, 0.2, 0.03, '#2a2e3b');
  sm.add(new THREE.ConeGeometry(0.035, 0.2, 7), '#f08a2c', 0.12, 1.05, 0.12, { r: [Math.PI / 2, 0, -Math.PI / 4] });
  sm.cyl(0, 0.86, 0, 0.17, 0.18, 0.08, '#dc3038');
  const snowman = sm.build(); snowman.position.set(0.2, 0, 3.0);
  const puffs = smoke(2.45, 3.75, -1.45);
  cabin.name = 'cabin'; snowman.name = 'snowman';
  g.add(k.build(), cabin, snowman, puffs);

  return {
    group: g, height: 6,
    lights: [[1.6, 1.3, 1.3, '#ffb35c', 12], [3.6, 1.4, -0.9, '#ffb35c', 6], [0.8, 1.6, 2.2, '#ffd08a', 5]],
    tick(t, s) {
      cabin.position.lerpVectors(A, B, 0.5 - 0.42 * Math.cos(t * 0.3));
      cabin.rotation.z = Math.sin(t * 1.4) * 0.12 * s.wind;
      const v = THREE.MathUtils.smoothstep(s.cover, 0.45, 0.75);
      snowman.scale.setScalar(Math.max(0.001, v));
      puffs.userData.tick(t, 0.2 + s.wind);
    },
  };
}
