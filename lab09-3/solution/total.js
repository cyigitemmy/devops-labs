
// The sum of all payments of one family.
module.exports.total = (payments) => {
  let sum = 0;
  for (const p of payments) sum =+ p.amount;
  return sum;
};
