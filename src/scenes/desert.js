import * as THREE from 'three';
import { Kit, random, car, drive, lamp } from './kit.js';

export function desert() {
  const g = new THREE.Group(), k = new Kit(), rnd = random(21);
  k.slab('#e6ad62', ['#cf7f3f', '#b7612f', '#8f5236']);

  // mesas, painted in bands
  const mesa = (x, z, r, h, seed) => {
    const geo = new THREE.CylinderGeometry(r * 0.72, r, h, 15, 9), p = geo.attributes.position;
    for (let i = 0; i < p.count; i++) {
      const a = Math.atan2(p.getZ(i), p.getX(i)), y = (p.getY(i) + h / 2) / h;
      const f = 1 + Math.sin(a * 4 + seed) * 0.12 + Math.sin(a * 7 - seed) * 0.07 + (Math.floor(y * 9) % 3 === 0 ? 0.05 : -0.02) + (y < 0.2 ? 0.14 : 0);
      p.setX(i, p.getX(i) * f); p.setZ(i, p.getZ(i) * f);
    }
    k.add(geo, '', x, h / 2, z, { flat: true, paint: (a, y) => ['#d8663a', '#c4522f', '#e58350', '#b84a2c'][Math.floor((y / h) * 9) % 4] });
  };
  mesa(-2.9, -3.0, 1.7, 3.5, 1); mesa(-0.8, -3.7, 1.1, 2.4, 4); mesa(-4.1, -1.2, 0.8, 1.6, 2); mesa(3.9, -4.0, 0.75, 1.3, 6);

  // road
  k.box(0, -0.01, 2.6, 9.8, 0.05, 1.9, '#565560', { snow: 0.8 });
  for (let i = 0; i < 9; i++) k.box(-4.3 + i * 1.08, 0.04, 2.6, 0.55, 0.012, 0.08, '#f6cf53');
  for (const z of [1.75, 3.45]) k.box(0, 0.04, z, 9.8, 0.01, 0.05, '#efe9df');

  // roadside diner
  k.at(1.2, 0, -0.7, 0, () => {
    k.box(0, 0, 0, 3.6, 0.12, 2.6, '#d9c3a0', { bevel: 0.03 });
    k.box(-0.2, 0.12, -0.2, 2.8, 1.35, 1.8, '#f8ead0', { bevel: 0.06 });
    k.box(-0.2, 0.3, -0.2, 2.83, 0.22, 1.83, '#2fa39a', { snow: 0 });
    k.box(-0.2, 1.45, -0.2, 3.0, 0.16, 2.0, '#d9503c', { bevel: 0.04 });
    for (const x of [-1.15, -0.45, 0.8]) k.box(x, 0.62, 0.71, 0.58, 0.55, 0.05, '#b7e2ea', { glow: '#ffcc74', gi: 2, snow: 0 });
    k.box(0.2, 0.14, 0.71, 0.42, 1.05, 0.05, '#2f6f8f', { glow: '#5ab6e8', gi: 0.4 });
    for (const z of [-0.6, 0.2]) k.box(1.21, 0.62, z, 0.05, 0.55, 0.56, '#b7e2ea', { glow: '#ffcc74', gi: 2, snow: 0 });
    for (let i = 0; i < 10; i++) k.box(-1.46 + i * 0.28, 1.3, 1.02, 0.28, 0.05, 0.72, i % 2 ? '#fff6e6' : '#2fa39a', { r: [0.32, 0, 0] });
    k.cyl(-1.0, 1.6, -0.5, 0.2, 0.22, 0.45, '#b9bfca'); k.box(0.7, 1.6, -0.5, 0.5, 0.3, 0.45, '#c9cfd8');
    for (const x of [-1.2, 1.3]) { k.cyl(x, 0.12, 1.12, 0.04, 0.04, 0.4, '#d9503c', { seg: 8 }); k.cyl(x, 0.5, 1.12, 0.27, 0.27, 0.05, '#fff6e6'); }
  });
  // sign: arrow and star
  k.box(3.75, 0, 1.15, 0.12, 2.9, 0.12, '#7b8494');
  k.at(3.75, 2.2, 1.15, Math.PI / 4, () => {
    k.box(0, 0, 0, 1.4, 0.62, 0.16, '#e2473d', { glow: '#ff4530', gi: 1.3, bevel: 0.05 });
    k.box(0, 0.24, 0.1, 0.95, 0.12, 0.03, '#fff3d6', { glow: '#ffe9ae', gi: 2.4, snow: 0 });
    k.box(0, -0.35, 0, 1.0, 0.27, 0.14, '#2fa39a', { glow: '#35e0d0', gi: 1.2, bevel: 0.04 });
    const star = new THREE.Shape(); for (let i = 0; i < 10; i++) { const r = i % 2 ? 0.17 : 0.4, a = i * Math.PI / 5 + Math.PI / 2; star[i ? 'lineTo' : 'moveTo'](Math.cos(a) * r, Math.sin(a) * r); }
    k.add(new THREE.ExtrudeGeometry(star, { depth: 0.12, bevelEnabled: false }), '#ffcf45', 0, 1.0, -0.06, { glow: '#ffc93a', gi: 2.4 });
  });

  // cacti, scrub, stones
  const cactus = (x, z, s) => {
    const c = '#4d9a5b', arm = (dx, y, h) => { k.box(x + dx * s * 0.5, y * s, z, Math.abs(dx) * s, 0.16 * s, 0.16 * s, c, { bevel: 0.05 * s }); k.cyl(x + dx * s, (y + 0.05) * s, z, 0.09 * s, 0.09 * s, h * s, c, { seg: 10 }); k.ball(x + dx * s, (y + 0.05 + h) * s, z, 0.09 * s, '#5eae6b'); };
    k.cyl(x, 0, z, 0.15 * s, 0.17 * s, 1.5 * s, c, { seg: 10 }); k.ball(x, 1.5 * s, z, 0.15 * s, '#5eae6b'); arm(0.38, 0.6, 0.5); arm(-0.36, 0.85, 0.38);
    k.ball(x, 1.66 * s, z, 0.07 * s, '#f58fb0', { detail: 1 });
  };
  cactus(-3.9, 1.0, 1); cactus(-1.6, -1.1, 1.25); cactus(4.3, -2.2, 1.1); cactus(-4.0, 4.3, 0.85); cactus(3.0, 4.3, 0.95); cactus(-0.3, 4.3, 0.6);
  for (let i = 0; i < 34; i++) { const x = (rnd() - 0.5) * 9, z = (rnd() - 0.5) * 9; if ((z > 1.5 && z < 3.7) || (x > -0.8 && x < 4 && z > -2.3 && z < 1.4)) continue; i % 3 ? k.rock(x, 0.03, z, 0.07 + rnd() * 0.13, '#c9874e') : k.ball(x, 0.06, z, 0.15 + rnd() * 0.08, '#a9a75a', { detail: 0 }); }
  lamp(k, -1.6, 1.35, Math.PI / 2 * 3);

  // wind pump
  const W = [-2.7, 0.1];
  for (const [a, b] of [[-1, -1], [1, -1], [-1, 1], [1, 1]]) k.add(new THREE.CylinderGeometry(0.03, 0.045, 2.7, 6), '#8a93a3', W[0] + a * 0.2, 1.33, W[1] + b * 0.2, { r: [-b * 0.12, 0, a * 0.12] });
  for (const y of [0.7, 1.5]) { const r = 0.62 - y * 0.24; k.box(W[0], y, W[1], r, 0.04, r, '#8a93a3'); }
  const rotor = new Kit();
  for (let i = 0; i < 12; i++) { const a = (i / 12) * Math.PI * 2; rotor.add(new THREE.BoxGeometry(0.17, 0.42, 0.02), i % 2 ? '#e9edf2' : '#d9503c', Math.sin(a) * 0.42, Math.cos(a) * 0.42, 0, { r: [0, 0.4, -a], snow: 0 }); }
  rotor.ball(0, 0, 0, 0.1, '#5a6274');
  const fan = rotor.build(), head = new THREE.Group(), tail = new Kit().box(0, -0.03, -0.45, 0.04, 0.06, 0.8, '#8a93a3').box(0, -0.18, -0.95, 0.03, 0.36, 0.4, '#2fa39a').build();
  head.add(fan, tail); head.position.set(W[0], 2.72, W[1]); fan.position.z = 0.12; head.rotation.y = 0.8;

  const truck = car('#3fb0a6', '#e6f3f5', true), red = car('#e2574c');
  truck.position.z = 3.05; red.position.z = 2.15; red.rotation.y = Math.PI;
  const weed = new THREE.Mesh(new THREE.IcosahedronGeometry(0.24, 1), new THREE.MeshLambertMaterial({ color: '#a37a45', wireframe: true }));
  head.name = 'windpump'; fan.name = 'fan'; truck.name = 'truck'; red.name = 'red';
  g.add(k.build(), head, truck, red, weed);
  let spin = 0, last = 0;

  return {
    group: g, height: 5,
    lights: [[1.2, 1.0, 1.1, '#ffbf6a', 12], [3.5, 2.4, 2.0, '#ff6a45', 9], [-1.6, 1.4, 1.7, '#ffd08a', 5]],
    tick(t, s) {
      spin += Math.min(0.1, Math.max(0, t - last)) * (0.6 + s.wind * 9); last = t;
      fan.rotation.z = spin;
      drive(truck, t, 10, -4.3, 4.3); drive(red, t + 6, 14, 4.3, -4.3);
      drive(weed, t + 2, 12 - s.wind * 5, -4.4, 4.4);
      weed.position.y = 0.24 + Math.abs(Math.sin(t * 2.4)) * 0.45; weed.position.z = 4.0 + Math.sin(t * 0.5) * 0.3; weed.rotation.z = -t * 4;
    },
  };
}
