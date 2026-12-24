import * as THREE from 'three';
import { Kit, random, lamp, person, car, drive } from './kit.js';

const WARM = '#ffc56b';

export function city() {
  const g = new THREE.Group(), k = new Kit(), rnd = random(3);
  k.slab('#5d667b', ['#c98d55', '#a9713f', '#8d8c99']);

  // pavement blocks; roads run along z = 2.4 and x = 2.6
  k.box(-1.75, 0, -1.8, 6.2, 0.1, 6.2, '#b9bfca', { bevel: 0.04 });
  k.box(4.35, 0, -1.8, 1.1, 0.1, 6.2, '#b9bfca', { bevel: 0.04 });
  k.box(-1.75, 0, 4.15, 6.2, 0.1, 1.3, '#b9bfca', { bevel: 0.04 });
  k.box(4.3, 0, 4.15, 1.0, 0.1, 1.2, '#b9bfca', { bevel: 0.04 });
  for (let i = 0; i < 7; i++) {
    k.box(1.0, 0.005, 1.62 + i * 0.29, 0.75, 0.015, 0.15, '#f3f5f8');
    k.box(1.7 + i * 0.29, 0.005, 0.95, 0.15, 0.015, 0.75, '#f3f5f8');
  }
  for (let i = 0; i < 5; i++) {
    k.box(-4.3 + i * 0.95, 0.005, 2.45, 0.5, 0.012, 0.07, '#e8ebf0');
    k.box(2.62, 0.005, -4.4 + i * 0.95, 0.07, 0.012, 0.5, '#e8ebf0');
  }

  const windows = (x0, x1, y0, y1, face, side, sx = 0.62, sy = 0.78) => {
    for (let y = y0; y < y1; y += sy) for (let u = x0; u <= x1 + 0.01; u += sx) {
      const lit = rnd() > 0.32, o = { snow: 0, ...(lit && { glow: rnd() > 0.25 ? WARM : '#9fd4ff', gi: 0.9 + rnd() * 0.8 }) };
      const c = rnd() > 0.5 ? '#6f8fb3' : '#f4d9a0';
      if (side === 'z') { k.box(u, y, face, 0.4, 0.5, 0.05, c, o); k.box(u, y - 0.07, face + 0.02, 0.48, 0.05, 0.12, '#cfc5b2'); }
      else { k.box(face, y, u, 0.05, 0.5, 0.4, c, o); k.box(face + 0.02, y - 0.07, u, 0.12, 0.05, 0.48, '#cfc5b2'); }
    }
  };

  // tower
  k.box(-3.1, 0.1, -2.3, 2.7, 6.3, 3.0, '#eadfca', { bevel: 0.06 });
  k.box(-3.1, 6.4, -2.3, 2.85, 0.16, 3.15, '#cdbfa6', { bevel: 0.04 });
  windows(-4.05, -2.2, 1.6, 6.1, -0.79, 'z');
  windows(-3.45, -1.1, 1.6, 6.1, -1.74, 'x');
  k.box(-3.1, 0.15, -0.78, 2.3, 1.0, 0.06, '#33506e', { glow: '#ffdf9e', gi: 1.4, snow: 0 });
  k.box(-3.1, 1.2, -0.6, 2.6, 0.12, 0.5, '#2f8a68');
  k.cyl(-3.7, 6.75, -3.0, 0.5, 0.5, 0.8, '#7fb9bd');
  k.cyl(-3.7, 7.55, -3.0, 0.04, 0.55, 0.22, '#5f9da2');
  for (const [a, b] of [[-0.3, -0.3], [0.3, 0.3], [-0.3, 0.3], [0.3, -0.3]]) k.box(-3.7 + a, 6.5, -3 + b, 0.06, 0.3, 0.06, '#59627a');
  k.box(-2.7, 6.55, -1.7, 0.6, 0.35, 0.5, '#c5ccd6');
  // rooftop billboard: a rising sun over hills
  for (const x of [-3.9, -2.5]) k.box(x, 6.5, -0.95, 0.07, 0.6, 0.07, '#59627a');
  k.box(-3.2, 6.85, -0.95, 2.0, 1.0, 0.1, '#e8457c', { glow: '#ff3f82', gi: 0.9, bevel: 0.03 });
  k.add(new THREE.CylinderGeometry(0.3, 0.3, 0.04, 24), '#ffe9b8', -3.2, 7.38, -0.89, { r: [Math.PI / 2, 0, 0], glow: '#ffe2a0', gi: 1.3, snow: 0 });
  k.box(-3.2, 6.93, -0.885, 1.7, 0.18, 0.04, '#5b2a86', { glow: '#8a3dff', gi: 0.7, snow: 0 });
  // stacked neon signs on the corner
  [['#7c4dff', 0.85], ['#ff4f9a', 0.7], ['#22b8d6', 0.8], ['#ff9b2f', 0.6]].reduce((y, [c, h]) => {
    k.box(-1.48, y, -0.95, 0.42, h, 0.12, c, { glow: c, gi: 2, bevel: 0.03, snow: 0 });
    k.box(-1.48, y + h * 0.3, -0.88, 0.2, h * 0.12, 0.03, '#fff', { glow: '#fff', gi: 1.3, snow: 0 });
    k.box(-1.48, y + h * 0.6, -0.88, 0.24, h * 0.12, 0.03, '#fff', { glow: '#fff', gi: 1.3, snow: 0 });
    return y + h + 0.08;
  }, 2.35);

  // grey office with a roof garden
  k.box(0.0, 0.1, -3.3, 2.5, 3.7, 2.5, '#8d9bb0', { bevel: 0.05 });
  k.box(0.0, 3.8, -3.3, 2.62, 0.14, 2.62, '#6f7d94');
  windows(-2.0 + -2.1, -2.3, 0.7, 3.5, 1.27, 'x', 0.6, 0.8);
  k.box(0.3, 3.92, -3.2, 1.3, 0.12, 1.3, '#5fa05a');
  k.ball(0.1, 4.35, -3.4, 0.38, '#4f9a55', { flat: true, detail: 1 });
  k.ball(0.6, 4.2, -2.9, 0.26, '#6bb263', { flat: true, detail: 1 });

  // corner noodle shop
  k.box(-0.15, 0.1, -0.35, 2.3, 1.35, 2.1, '#a85a34', { bevel: 0.03 });
  k.box(-0.15, 1.45, -0.4, 2.0, 1.0, 1.8, '#e9dcc3');
  for (const x of [-0.75, -0.15, 0.45]) { k.box(x, 1.6, 0.51, 0.42, 0.55, 0.04, '#f6d596', { glow: WARM, gi: 1.5, snow: 0 }); k.box(x, 1.85, 0.54, 0.42, 0.03, 0.02, '#6e3f24'); }
  for (const z of [-0.9, -0.2]) k.box(0.86, 1.6, z, 0.04, 0.55, 0.45, '#f6d596', { glow: WARM, gi: 1.5, snow: 0 });
  k.roof(-0.15, 2.42, -0.4, 2.7, 0.85, 2.5, '#2f3f63', '#e9dcc3', { over: 0.7 });
  for (let i = 0; i < 9; i++) for (const s of [1, -1]) k.box(-1.35 + i * 0.3, 2.82, -0.4 + s * 0.62, 0.05, 0.05, 1.5, '#40537d', { r: [s * 0.597, 0, 0] });
  k.box(-0.15, 3.28, -0.4, 2.8, 0.14, 0.2, '#25324f', { bevel: 0.04 });
  k.box(-0.15, 0.2, 0.71, 1.9, 0.75, 0.04, '#ffd98f', { glow: WARM, gi: 1.9, snow: 0 });
  k.box(1.01, 0.2, -0.35, 0.04, 0.75, 1.6, '#ffd98f', { glow: WARM, gi: 1.9, snow: 0 });
  for (let i = 0; i < 8; i++) {
    k.box(-1.03 + i * 0.25, 1.05, 0.93, 0.25, 0.06, 0.62, i % 2 ? '#fff6ea' : '#dc3a35', { r: [0.42, 0, 0] });
    k.box(1.23, 1.05, -1.22 + i * 0.25, 0.62, 0.06, 0.25, i % 2 ? '#fff6ea' : '#dc3a35', { r: [0, 0, -0.42] });
  }
  for (const [x, z] of [[-1.1, 1.05], [1.32, 0.85], [1.32, -1.3]]) k.ball(x, 0.78, z, 0.14, '#e8392e', { s: [1, 1.25, 1], glow: '#ff5a35', gi: 2.2, snow: 0 });
  // vending machines
  [['#2f77d8', -1.55], ['#e6474d', -1.95]].forEach(([c, x]) => {
    k.box(x, 0.1, 0.15, 0.36, 0.72, 0.32, c, { bevel: 0.03 });
    k.box(x, 0.42, 0.32, 0.27, 0.32, 0.02, '#eaf7ff', { glow: '#c8ecff', gi: 2, snow: 0 });
  });

  // elevated railway along the back right edge
  for (const z of [-4.0, -1.0]) { k.box(4.35, 0.1, z, 0.5, 2.5, 0.4, '#c9c3b8', { bevel: 0.04 }); k.box(4.35, 2.4, z, 1.0, 0.25, 0.55, '#c9c3b8', { bevel: 0.04 }); }
  k.box(4.35, 2.62, -2.05, 1.1, 0.24, 5.7, '#d8d2c6', { bevel: 0.04 });
  for (const s of [-0.5, 0.5]) k.box(4.35 + s, 2.85, -2.05, 0.06, 0.18, 5.7, '#b7b1a6');

  // cherry trees
  for (const [x, z, s] of [[-4.2, 4.1, 1.15], [-1.0, 4.25, 0.75], [4.35, 4.2, 0.9], [4.4, 0.9, 0.7]]) {
    k.cyl(x, 0.1, z, 0.06 * s, 0.1 * s, 0.75 * s, '#6d4a3c', { seg: 7 });
    for (let i = 0; i < 7; i++) {
      const a = i * 2.4, r = i ? 0.36 : 0;
      k.ball(x + Math.cos(a) * r * s, 0.1 + (1.05 + (i % 3) * 0.16) * s, z + Math.sin(a) * r * s, (0.33 + (i % 2) * 0.07) * s, ['#f7a8c4', '#f28fb3', '#fbc4d6'][i % 3], { detail: 1, flat: true, snow: 0.8 });
    }
  }
  lamp(k, -4.6, 1.15, -Math.PI / 2); lamp(k, 1.2, 3.65, Math.PI / 2); lamp(k, 3.95, 0.4, Math.PI); lamp(k, -2.4, 3.65, Math.PI / 2);
  for (let i = 0; i < 6; i++) k.box(-4.4 + i * 0.42, 0.1, 3.6, 0.04, 0.28, 0.04, '#f4f6fa');
  k.box(-3.35, 0.32, 3.6, 2.2, 0.04, 0.04, '#f4f6fa');

  g.add(k.build());
  const taxi = car('#f5b921'), blue = car('#3f7fd6'), van = car('#f2f4f7', '#7fa3c7');
  taxi.position.set(0, 0.01, 2.95); blue.position.set(0, 0.01, 1.92); blue.rotation.y = Math.PI;
  van.rotation.y = Math.PI / 2; van.position.set(3.1, 0.01, 0);
  const train = new Kit();
  for (const z of [-0.82, 0.82]) {
    train.box(0, 0, z, 0.62, 0.62, 1.56, '#eef2f5', { bevel: 0.1 });
    train.box(0, 0.12, z, 0.64, 0.1, 1.4, '#3aa66b', { snow: 0 });
    for (let i = 0; i < 4; i++) train.box(0, 0.3, z - 0.52 + i * 0.35, 0.65, 0.18, 0.24, '#4b6480', { glow: '#ffe3a6', gi: 1.6, snow: 0 });
  }
  const tr = train.build(); tr.position.set(4.35, 2.9, 0);
  const people = [person(-2.9, 4.2, '#e2574c', '#f2c230'), person(-0.2, 3.95, '#3e8bd0', '#e8eef7'), person(1.0, 1.15, '#f0a13a', '#e2574c'), person(-2.6, 0.95, '#6a5acd', '#48b5a0')];
  people.forEach((p) => (p.position.y = 0.1));
  taxi.name = 'taxi'; blue.name = 'blue'; van.name = 'van'; tr.name = 'train';
  people.forEach((p, i) => (p.name = `person${i}`));
  g.add(taxi, blue, van, tr, ...people);

  return {
    group: g, height: 7.8,
    lights: [[1.6, 1.2, 1.4, '#ffb15c', 14], [-1.0, 3.4, 0.2, '#ff5fae', 10], [-3.2, 0.9, 0.6, '#ffd08a', 7]],
    tick(t, s) {
      drive(taxi, t, 9, -4.4, 4.4); drive(blue, t + 3, 11, 4.4, -4.4); drive(van, t + 5, 13, 4.4, -4.4, 'z');
      tr.position.z = -2.05 + Math.sin(t * 0.35) * 1.1;
      people.forEach((p, i) => {
        p.userData.umbrella.scale.setScalar(Math.max(0.001, Math.min(1, s.rain * 6)));
        p.rotation.y = i * 1.3; p.children[0].position.y = Math.abs(Math.sin(t * 3 + i)) * 0.03;
      });
      people[2].position.z = 2.45 + Math.sin(t * 0.4) * 1.3;
      people[2].rotation.y = Math.cos(t * 0.4) > 0 ? 0 : Math.PI;
    },
  };
}
