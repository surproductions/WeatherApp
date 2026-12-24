// Writes the dioramas from src/scenes as compact mesh files for the native iOS app.
//
// File layout: uint32 JSON length, JSON (padded to 4 bytes), then vertex and index data.
// Vertex, 28 bytes: position f32x3, normal i8x3, snow u8, square root of linear colour u8x3, pad, glow f16x3, pad.
import { writeFileSync, mkdirSync } from 'node:fs';
import * as THREE from 'three';
import { Kit, toyMaterial } from '../src/scenes/kit.js';
import { city } from '../src/scenes/city.js';
import { alpine } from '../src/scenes/alpine.js';
import { coast } from '../src/scenes/coast.js';
import { desert } from '../src/scenes/desert.js';

const OUT = new URL('../ios/LittleWeather/Models/', import.meta.url);
mkdirSync(OUT, { recursive: true });
const half = THREE.DataUtils.toHalfFloat, r = (n) => +n.toFixed(5);

function write(name, { group, height, lights }) {
  const chunks = [];
  let size = 0;
  const put = (buf) => { const at = size; chunks.push(buf); size += buf.length; return at; };

  const mesh = ({ attributes: a }) => {
    const seen = new Map(), verts = [], index = [];
    for (let i = 0; i < a.position.count; i++) {
      const b = Buffer.alloc(28);
      [a.position.getX(i), a.position.getY(i), a.position.getZ(i)].forEach((v, k) => b.writeFloatLE(v, k * 4));
      const n = new THREE.Vector3().fromBufferAttribute(a.normal, i).normalize();
      n.toArray().forEach((v, k) => b.writeInt8(Math.round(v * 127), 12 + k));
      b.writeUInt8(Math.round(a.aSnow.getX(i) * 255), 15);
      for (let k = 0; k < 3; k++) {
        b.writeUInt8(Math.round(Math.sqrt(Math.min(1, a.color.getComponent(i, k))) * 255), 16 + k);
        b.writeUInt16LE(half(a.aGlow.getComponent(i, k)), 20 + k * 2);
      }
      const key = b.toString('latin1');
      if (!seen.has(key)) { seen.set(key, verts.length); verts.push(b); }
      index.push(seen.get(key));
    }
    return { vertices: verts.length, vertexOffset: put(Buffer.concat(verts)), indices: index.length, indexOffset: put(Buffer.from(new Uint32Array(index).buffer)) };
  };

  const node = (o) => {
    const isToy = o.material === toyMaterial;
    const children = o.children.map(node).filter(Boolean);
    if (!isToy && !children.length) return null; // animated bits the app makes itself
    return { name: o.name, position: o.position.toArray().map(r), rotation: o.quaternion.toArray().map(r), mesh: isToy ? mesh(o.geometry) : null, children };
  };

  const root = node(group);
  let json = JSON.stringify({ height, lights: lights.map(([x, y, z, color, power]) => ({ position: [x, y, z], color, power })), root });
  json += ' '.repeat((4 - (Buffer.byteLength(json) % 4)) % 4);
  const head = Buffer.alloc(4);
  head.writeUInt32LE(Buffer.byteLength(json));
  const out = Buffer.concat([head, Buffer.from(json), ...chunks]);
  writeFileSync(new URL(`${name}.diorama`, OUT), out);
  console.log(name.padEnd(8), `${(out.length / 1024).toFixed(0)} KB`);
}

for (const [name, build] of Object.entries({ city, alpine, coast, desert })) write(name, build());

const cloud = new Kit();
for (const [x, y, z, s] of [[0, 0, 0, 0.62], [0.62, -0.08, 0.1, 0.46], [-0.66, -0.1, 0.04, 0.44], [0.24, 0.3, -0.06, 0.46], [-0.3, 0.2, 0.12, 0.42], [1.05, -0.2, 0, 0.27], [-1.08, -0.2, 0.05, 0.26]])
  cloud.ball(x, y, z, s, '#ffffff', { detail: 3, s: [1, 0.86, 1], snow: 0 });
const group = new THREE.Group();
group.add(cloud.build());
write('cloud', { group, height: 0, lights: [] });
