
const { summary } = require('./page.js');
test('the summary adds the payments and counts missing receipts', () => {
  const paid = { amount: 45000, receipt: 'RCT-000001' };
  const open = { amount: 5000, receipt: null };
  assert.equal(summary([paid]), '45000 naira, all receipts given');
  assert.equal(summary([paid, open]),
    '50000 naira, receipts still missing: 1');
});
