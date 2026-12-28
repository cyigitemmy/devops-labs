// Fees Desk web page: shows payments and passes new ones to the API.
const http = require('node:http');

const API = `http://${process.env.API_HOST || 'api'}:8081`;
const SCHOOL = process.env.SCHOOL_CODE || 'NOT-SET';
const esc = (s) => String(s).replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);

const page = (rows) => `<!doctype html><html lang="en"><meta charset="utf-8">
<title>Fees Desk ${esc(SCHOOL)}</title>
<style>body{font-family:sans-serif;max-width:44rem;margin:2rem auto}td,th{padding:.4rem 1rem;text-align:left}</style>
<h1>Fees Desk</h1><p>School code: <strong>${esc(SCHOOL)}</strong></p>
<form method="post" action="/payments">
<label>Student <input name="student" required></label>
<label>Amount (NGN) <input name="amount" type="number" min="1" required></label>
<button>Record payment</button></form>
<table><tr><th>No.</th><th>Student</th><th>Amount</th><th>Receipt</th></tr>
${rows.map((p) => `<tr><td>${p.id}</td><td>${esc(p.student)}</td><td>${p.amount}</td><td>${esc(p.receipt ?? 'pending')}</td></tr>`).join('\n')}
</table></html>`;

const server = http.createServer(async (req, res) => {
  try {
    if (req.url === '/health') return res.end('ok\n');
    if (req.method === 'POST' && req.url === '/payments') {
      let body = '';
      for await (const chunk of req) body += chunk;
      const r = await fetch(`${API}/payments`, { method: 'POST', body });
      if (r.status !== 201) { res.statusCode = r.status; return res.end(await r.text()); }
      res.writeHead(303, { Location: '/' });
      return res.end();
    }
    const r = await fetch(`${API}/payments`);
    res.setHeader('Content-Type', 'text/html; charset=utf-8');
    res.end(page(await r.json()));
  } catch (e) {
    console.error('ERROR', e.message);
    res.statusCode = 502;
    res.end('The payment service is not available.\n');
  }
});

server.listen(8080, () => console.log('fees-web listening on port 8080'));
process.on('SIGTERM', () => server.close(() => process.exit(0)));
