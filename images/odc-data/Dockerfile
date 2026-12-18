# syntax=docker/dockerfile:1
# OWASP Dependency-Check with the vulnerability database already inside the image.
# A scan job can then run with --noupdate and does not download hundreds of MB each time.
ARG ODC_VERSION=12.1.0
ARG DATA_BASE=owasp/dependency-check:${ODC_VERSION}
FROM ${DATA_BASE} AS update
RUN --mount=type=secret,id=nvd_api_key,uid=0,mode=0444 \
    K="$(cat /run/secrets/nvd_api_key 2>/dev/null || true)"; \
    if [ -n "$K" ]; then set -- --nvdApiKey "$K"; fi; \
    /usr/share/dependency-check/bin/dependency-check.sh --updateonly "$@"

FROM owasp/dependency-check:${ODC_VERSION}
# If --chown fails, run "id" in the base image to read the real user and group.
COPY --from=update --chown=dependencycheck:dependencycheck /usr/share/dependency-check/data /usr/share/dependency-check/data
