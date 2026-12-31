# 3. We give the common pipeline a version

## Context
All services use the same pipeline. One wrong letter in it stopped every team
at once, on a day on which two of them wanted to release.

## Decision
Each service names a version of the path. We try a change with one service
first, and only then move the version forward. We also thought about copying
the pipeline into each service.

## Consequences
A mistake now reaches one service and not all. An important correction
reaches everybody on the day on which we move the version. Sometimes there
will be two versions at the same time, and we must keep the older one alive
for three months.
