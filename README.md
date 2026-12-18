# ci-templates

One shared GitLab CI pipeline for the four EventBoard services, plus two small tool images.

The original EventBoard app was built by a team of 5 for a university course. This repo (the shared pipeline and the tool images) is the own work of Saharat Thanoi. No measured results are claimed.

## Why a shared template

Four services need the same pipeline. If each repo had its own copy, a fix would need four edits. Here each service repo has about ten lines and includes one file.

## How a service uses it

```yaml
include:
  - project: '$CI_PROJECT_NAMESPACE/ci-templates'
    ref: main
    file: /templates/dotnet-service.yml

variables:
  SERVICE_NAME: user-service
  DOTNET_PROJECT: src/EventBoard.UserService/EventBoard.UserService.csproj
  DOTNET_TEST_PROJECT: tests/EventBoard.UserService.Tests/EventBoard.UserService.Tests.csproj
  HAS_DATABASE: "true"
```

All six repos (ci-templates, gitops and the four services) must live in the same GitLab group, because the include and the tool images use `$CI_PROJECT_NAMESPACE`.

## Stages

| Stage | Job | What it does |
|---|---|---|
| lint | lint:dockerfile | hadolint on the Dockerfile |
| test | test:unit | restore, build, test with a Postgres service, publish |
| test | ef:scaffold | manual. Creates the EF Core migration files (see below) |
| sast | sast:sonarqube | SonarQube Cloud. Skips itself when the token is missing |
| sca | sca:dependency-check | OWASP Dependency-Check with an offline database |
| build | build:image | Docker buildx in dind. Merge request: build only. main: push |
| scan | scan:trivy | Trivy image scan, SBOM, fails on fixable CRITICAL |
| promote | promote:dev, promote:uat | commit the new tag to the gitops repo (direct) |
| promote | promote:prod-mr | open a merge request in gitops. Merging it is the prod approval |

## Variables

| Variable | Where | Meaning |
|---|---|---|
| SERVICE_NAME, DOTNET_PROJECT, DOTNET_TEST_PROJECT, HAS_DATABASE | service repo `.gitlab-ci.yml` | what to build. `HAS_DATABASE=false` hides ef:scaffold |
| GITOPS_DEPLOY_KEY_B64 | group CI/CD variable (masked) | base64 of the SSH deploy key with write access to the gitops repo |
| GITLAB_SSH_KNOWN_HOSTS | group variable (optional) | pinned host key of gitlab.com |
| SONAR_TOKEN, SONAR_ORGANIZATION | group variable | SonarQube Cloud. Without them the sonar job exits 0 |
| SONAR_QG_WAIT | optional | `true` makes the job wait for the quality gate |
| SCA_ENFORCE | optional | `true` makes a high CVSS finding fail the pipeline |
| ODC_FAIL_CVSS | default 9 | CVSS limit of the dependency check |
| NVD_API_KEY | ci-templates variable | speeds up the odc-data image build |
| ENABLE_GITLAB_SECURITY_SCANS | optional | `true` adds GitLab's SAST and secret detection |

Project access tokens are a Premium feature on GitLab.com, so promotion uses an SSH deploy key stored in a CI variable.

## The two tool images

- `promote:1` has git, ssh and yq. The promote jobs use it so they do not install tools every run.
- `odc-data:latest` is OWASP Dependency-Check with its database already inside. It is rebuilt by a weekly pipeline schedule (create it in Build > Pipeline schedules).

Run the ci-templates pipeline once with "Run pipeline" (source: web) after the first push, so both images exist before a service pipeline needs them.

## Migrations

Migrations are not hand written. In a service pipeline start the manual job `ef:scaffold`, download its artifact (`src/*/Migrations/`) and commit it.

## CI minutes

See `docs/ci-minutes.md`. See `docs/why-not-kaniko.md` for the image build choice.
