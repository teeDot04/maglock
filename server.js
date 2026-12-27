import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

const PORT = Number(process.env.PORT) || 3000;
const HOST = '0.0.0.0';

const IGNORED_ENTRIES = new Set([
  '.git',
  '.godot',
  '.vite',
  'node_modules',
  'preview',
  'package.json',
  'package-lock.json',
  'server.js',
]);

function collectFiles(dir, baseDir = dir) {
  const results = [];
  const entries = fs.readdirSync(dir, { withFileTypes: true });
  for (const entry of entries) {
    if (IGNORED_ENTRIES.has(entry.name)) continue;
    const fullPath = path.join(dir, entry.name);
    const relPath = path.relative(baseDir, fullPath).replace(/\\/g, '/');
    if (entry.isDirectory()) {
      results.push(...collectFiles(fullPath, baseDir));
    } else {
      results.push(relPath);
    }
  }
  return results.sort((a, b) => a.localeCompare(b));
}

function readGodotProjectInfo() {
  const projectFile = path.join(__dirname, 'project.godot');
  const info = {
    name: 'Maglock',
    mainScene: '',
    features: '',
    physicsEngine: '',
    renderer: '',
    files: [],
  };

  if (fs.existsSync(projectFile)) {
    const content = fs.readFileSync(projectFile, 'utf8');
    const nameMatch = content.match(/^config\/name="([^"]+)"/m);
    const sceneMatch = content.match(/^run\/main_scene="([^"]+)"/m);
    const featuresMatch = content.match(/^config\/features=PackedStringArray\(([^)]+)\)/m);
    const physicsMatch = content.match(/^3d\/physics_engine="([^"]+)"/m);
    const rendererMatch = content.match(/^renderer\/rendering_method="([^"]+)"/m);

    if (nameMatch) info.name = nameMatch[1];
    if (sceneMatch) info.mainScene = sceneMatch[1];
    if (featuresMatch) {
      info.features = featuresMatch[1].replace(/"/g, '').trim();
    }
    if (physicsMatch) info.physicsEngine = physicsMatch[1];
    if (rendererMatch) info.renderer = rendererMatch[1];
  }

  info.files = collectFiles(__dirname);
  return info;
}

const server = http.createServer((req, res) => {
  const reqUrl = new URL(req.url || '/', `http://${req.headers.host || 'localhost'}`);

  if (reqUrl.pathname === '/api/project') {
    try {
      const payload = JSON.stringify(readGodotProjectInfo());
      res.writeHead(200, {
        'Content-Type': 'application/json; charset=utf-8',
        'Cache-Control': 'no-store',
      });
      res.end(payload);
    } catch {
      res.writeHead(500, { 'Content-Type': 'application/json; charset=utf-8' });
      res.end(JSON.stringify({ error: 'Failed to read project.godot' }));
    }
    return;
  }

  if (reqUrl.pathname === '/icon.svg') {
    const iconPath = path.join(__dirname, 'icon.svg');
    if (fs.existsSync(iconPath)) {
      res.writeHead(200, { 'Content-Type': 'image/svg+xml' });
      res.end(fs.readFileSync(iconPath));
      return;
    }
  }

  if (reqUrl.pathname === '/' || reqUrl.pathname === '/index.html') {
    const htmlPath = path.join(__dirname, 'preview', 'index.html');
    res.writeHead(200, {
      'Content-Type': 'text/html; charset=utf-8',
      'Cache-Control': 'no-store',
    });
    res.end(fs.readFileSync(htmlPath));
    return;
  }

  res.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8' });
  res.end('Not found');
});

server.listen(PORT, HOST, () => {
  console.log(`Godot workspace placeholder listening on http://${HOST}:${PORT}`);
});
