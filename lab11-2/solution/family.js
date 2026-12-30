
// Only the payments of one family, found by the surname.
const find = (payments, family) => (family
  ? payments.filter((p) => p.student.split(' ')[1].startsWith(family))
  : payments);
