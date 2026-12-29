
const { total } = require('./page.js');
test('the total of the payments is right', () => {
  assert.equal(total([{ amount: 45000 }]), 45000);
});
