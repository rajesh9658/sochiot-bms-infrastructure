const http = require('node:http');
const { randomBytes, createHash, timingSafeEqual } = require('node:crypto');
const { readFileSync } = require('node:fs');

const { SWAGGER_USERNAME, SWAGGER_PASSWORD } = process.env;
if (!SWAGGER_USERNAME || !SWAGGER_PASSWORD) {
  throw new Error('Set SWAGGER_USERNAME and SWAGGER_PASSWORD in swagger.env');
}

const page = readFileSync(__dirname + '/login.html', 'utf8');
const sessions = new Map();
const lifetime = 8 * 60 * 60;
setInterval(() => {
  for (const [token, expires] of sessions) {
    if (expires <= Date.now()) sessions.delete(token);
  }
}, 60000).unref();

function digest(username, password) {
  return createHash('sha256').update(JSON.stringify([username, password])).digest();
}
const expected = digest(SWAGGER_USERNAME, SWAGGER_PASSWORD);

http.createServer(async (req, res) => {
  res.setHeader('Cache-Control', 'no-store');
  if (req.url === '/check') {
    const token = req.headers.cookie?.match(/(?:^|;\s*)swagger_session=([a-f0-9]{64})(?:;|$)/)?.[1];
    res.writeHead(sessions.get(token) > Date.now() ? 204 : 401).end();
    return;
  }
  if (req.url !== '/login') return res.writeHead(404).end();
  res.setHeader('Content-Type', 'text/html; charset=utf-8');
  res.setHeader('Content-Security-Policy', "default-src 'none'; style-src 'unsafe-inline'; frame-ancestors 'none'; form-action 'self'");
  if (req.method === 'GET') return res.end(page);
  if (req.method !== 'POST') return res.writeHead(405).end();
  if (req.headers['sec-fetch-site'] === 'cross-site') return res.writeHead(403).end();

  let body = '';
  try {
    for await (const chunk of req) {
      body += chunk;
      if (body.length > 8192) return res.writeHead(413).end();
    }
  } catch {
    return res.writeHead(400).end();
  }
  const form = new URLSearchParams(body);
  if (!timingSafeEqual(expected, digest(form.get('username'), form.get('password')))) {
    res.writeHead(401).end(page.replace('<!--error-->', 'Invalid username or password.'));
    return;
  }
  const token = randomBytes(32).toString('hex');
  sessions.set(token, Date.now() + lifetime * 1000);
  const secure = req.headers['x-forwarded-proto'] === 'https' ? '; Secure' : '';
  res.setHeader('Set-Cookie', `swagger_session=${token}; HttpOnly; SameSite=Strict; Path=/; Max-Age=${lifetime}${secure}`);
  res.writeHead(303, { Location: '/swagger/' }).end();
}).listen(8081, '0.0.0.0');
