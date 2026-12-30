
test('a payer with only one name does not break the search', () => {
  const all = [{ id: 1, student: 'Zainab', amount: 30000, receipt: null }];
  assert.match(page('SCH-0001', all, 'Zainab'), /<td>Zainab<\/td>/);
  assert.doesNotMatch(page('SCH-0001', all, 'Bello'), /<td>Zainab<\/td>/);
});
