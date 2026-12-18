# Why the pipeline builds images with Docker buildx and not Kaniko

- The Kaniko project from Google was archived. It gets no new fixes, and a build tool without fixes is a poor base for a pipeline.
- Docker buildx in a docker-in-docker (dind) service is the common choice on GitLab.com shared runners. It supports a registry cache, which makes repeated builds fast.
- The cost is that dind needs a privileged runner. GitLab.com shared runners allow it. A self-hosted runner needs `privileged = true`.
- Rootless options exist (BuildKit rootless, Buildah). They need more runner setup, so they are a later step.

The settings that were tested in the EventBoard v1 pipeline and kept here:

- `docker context create ci-context`, then `docker buildx create --use --driver docker-container --name ci ci-context`.
- Cache: `--cache-to type=registry,...,mode=max,image-manifest=true,oci-mediatypes=true`.
- TLS for dind: `DOCKER_TLS_CERTDIR=/certs`, `DOCKER_HOST=tcp://docker:2376`, `DOCKER_TLS_VERIFY=1`, `DOCKER_CERT_PATH=/certs/client`.
