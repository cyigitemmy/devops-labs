# 2. We run one database, and practise the way back

## Context
Payments must not be lost. A second database that takes over by itself costs
about as much as all of the rest, and none of us has ever run one.

## Decision
One PostgreSQL in the cluster, a backup every five minutes into a store that
cannot be deleted from the cluster, and a drill each quarter. We looked at an
operator for PostgreSQL, and at a managed database.

## Consequences
We may lose five minutes of payments, and the schools have agreed to this in
writing. The service stops if the node with the database stops. When we have
more than twenty schools, we move to a managed database.
