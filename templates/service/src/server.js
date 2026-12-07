// ${{ values.name }} - created by: mise run service:new ${{ values.name }}
// No dependencies: Node.js http only. Traces come from the platform (OpenTelemetry), not from code
const http = require('node:http');

const SERVICE = '${{ values.name }}';

function handler(req, res) {
  const send = (status, body) => {
    res.writeHead(status, { 'content-type': 'application/json' });
    res.end(JSON.stringify(body));
  };
  if (req.method !== 'GET') return send(405, { error: 'method not allowed' });
  if (req.url === '/healthz') return send(200, { status: 'ok' }); // Synthetic check & probes
  if (req.url === '/') return send(200, { service: SERVICE, time: new Date().toISOString() });
  return send(404, { error: 'not found' });
}

function start(port = Number(process.env.PORT) || 3000) {
  const server = http.createServer(handler);
  server.listen(port, () => console.log(JSON.stringify({ msg: 'listening', service: SERVICE, port })));
  // Kubernetes stops pod: finish requests, then exit
  process.on('SIGTERM', () => server.close(() => process.exit(0)));
  return server;
}

if (require.main === module) start();

module.exports = { handler, start };
