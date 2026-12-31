FROM restic/restic:0.20.0 AS restic
# The same main version as the database: an older pg_dump refuses a newer server
FROM postgres:17-alpine
COPY --from=restic /usr/bin/restic /usr/local/bin/
