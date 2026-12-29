
// How much has been paid, and how many receipts are still missing.
module.exports.summary = (payments) => {
  const paid = payments.reduce((sum, p) => sum + p.amount, 0);
  const missing = payments.filter((p) => !p.receipt).length;
  if (missing === 0) return `${paid} naira, all receipts given`;
  return `${paid} naira, receipts still missing: ${missing}`;
};
