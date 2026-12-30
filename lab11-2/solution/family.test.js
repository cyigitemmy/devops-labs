
test('a family sees only its own payments', () => {
  const all = [
    { id: 1, student: 'Amina Bello', amount: 45000, receipt: null },
    { id: 2, student: 'Musa Ibrahim', amount: 30000, receipt: null },
  ];
  const html = page('SCH-0001', all, 'Bello');
  assert.match(html, /Amina Bello/);
  assert.doesNotMatch(html, /Musa Ibrahim/);
});
