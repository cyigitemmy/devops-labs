// Fees Desk web page: shows payments and passes new ones to the API.
const http = require('node:http');
const { page } = require('./page.js');

const API = `http://${process.env.API_HOST || 'api'}:8081`;
const SCHOOL = process.env.SCHOOL_CODE || 'NOT-SET';
const VERSION = process.env.VERSION || 'dev';
// A new connection for each request: a kept one may lead to a copy of the API that
// has just been replaced, and the request would fail.
const ask = (options = {}) =>
  fetch(`${API}/payments`, { ...options, headers: { connection: 'close' } });
const server = http.createServer(async (req, res) => {
  res.setHeader('X-Version', VERSION);
  try {
    const url = new URL(req.url, 'http://fees');
    if (req.url === '/health') return res.end('ok\n');
    if (req.method === 'POST' && req.url === '/payments') {
      let body = '';
      for await (const chunk of req) body += chunk;
      const r = await ask({ method: 'POST', body });
      if (r.status !== 201) { res.statusCode = r.status; return res.end(await r.text()); }
      res.writeHead(303, { Location: '/' });
      return res.end();
    }
    const r = await ask();
    res.setHeader('Content-Type', 'text/html; charset=utf-8');
    res.end(page(SCHOOL, await r.json(), url.searchParams.get('family')));
  } catch (e) {
    console.error('ERROR', e.message);
    res.statusCode = 502;
    res.end('The payment service is not available.\n');
  }
});

server.listen(8080, () => console.log('fees-web listening on port 8080'));
process.on('SIGTERM', () => server.close(() => process.exit(0)));
