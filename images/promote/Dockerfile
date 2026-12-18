# syntax=docker/dockerfile:1
# Tool image used by the promote jobs. Everything is installed once here, so a promote job does not download tools.
FROM alpine:3.22

ARG YQ_VERSION=v4.44.3
# sha256 of yq_linux_amd64 v4.44.3 (from the official release "checksums" file).
ARG YQ_SHA256=a2c097180dd884a8d50c956ee16a9cec070f30a7947cf4ebf87d5f36213e9ed7

# hadolint ignore=DL3018
RUN apk add --no-cache git openssh-client ca-certificates \
 && wget -qO /usr/local/bin/yq "https://github.com/mikefarah/yq/releases/download/${YQ_VERSION}/yq_linux_amd64" \
 && echo "${YQ_SHA256}  /usr/local/bin/yq" | sha256sum -c - \
 && chmod +x /usr/local/bin/yq

COPY promote.sh /usr/local/bin/promote.sh
RUN chmod +x /usr/local/bin/promote.sh
