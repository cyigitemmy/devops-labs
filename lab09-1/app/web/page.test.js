const test = require('node:test');
const assert = require('node:assert/strict');
const { esc, row, page } = require('./page.js');

test('a name with markup cannot become part of the page', () => {
  assert.equal(esc('<b>Ada</b>'), '&#60;b&#62;Ada&#60;/b&#62;');
});

test('a payment without a receipt is shown as pending', () => {
  const html = row({ id: 7, student: 'Amina Bello', amount: 45000, receipt: null });
  assert.match(html, /<td>pending<\/td>/);
});

test('the page shows the school code and every payment', () => {
  const html = page('SCH-0001', [
    { id: 1, student: 'Amina Bello', amount: 45000, receipt: 'RCT-000001' },
    { id: 2, student: 'Musa Ibrahim', amount: 30000, receipt: null },
  ]);
  assert.match(html, /<strong>SCH-0001<\/strong>/);
  assert.match(html, /RCT-000001/);
  assert.match(html, /Musa Ibrahim/);
});
