// Turns the payments into a page. No network here, so it is easy to test.
const esc = (s) => String(s).replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);

const row = (p) => `<tr><td>${p.id}</td><td>${esc(p.student)}</td>` +
  `<td>${p.amount}</td><td>${esc(p.receipt ?? 'pending')}</td></tr>`;

const page = (school, payments) => `<!doctype html><html lang="en"><meta charset="utf-8">
<title>Fees Desk ${esc(school)}</title>
<style>body{font-family:sans-serif;max-width:44rem;margin:2rem auto}td,th{padding:.4rem 1rem;text-align:left}</style>
<h1>Fees Desk</h1><p>School code: <strong>${esc(school)}</strong></p>
<form method="post" action="/payments">
<label>Student <input name="student" required></label>
<label>Amount (NGN) <input name="amount" type="number" min="1" required></label>
<button>Record payment</button></form>
<table><tr><th>No.</th><th>Student</th><th>Amount</th><th>Receipt</th></tr>
${payments.map(row).join('\n')}
</table></html>
`;

module.exports = { esc, row, page };
