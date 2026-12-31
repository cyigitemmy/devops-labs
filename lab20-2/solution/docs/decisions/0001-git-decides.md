# 1. We let the cluster fetch its state from Git

## Context
Jenkins used to push new versions into the cluster. It held a key to
production, and nobody noticed when somebody changed something by hand. We
had already lost an afternoon because of this.

## Decision
Argo CD reads the repository fees-prod and corrects every difference. We
looked at Flux, which does the same. We took Argo CD because its page helps
teams that are new to this.

## Consequences
A release and its way back are commits, and we can read who changed what.
Urgent changes by hand are undone, which surprised us twice. We look at this
again when we have more than one cluster.
