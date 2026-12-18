#!/bin/sh
# Promote an image tag of one service into the GitOps repo.
#
# Usage: promote.sh <service> <env: dev|uat|prod> <tag> <mode: direct|mr>
#   direct = commit straight to main of the gitops repo (dev, uat)
#   mr     = push branch promote/prod-<service> and open a merge request (prod). Merging is the approval.
#
# Runs inside the promote image (alpine + git + openssh + yq) in GitLab CI. Needs these CI/CD variables:
#   GITOPS_DEPLOY_KEY_B64   base64 of a write-enabled SSH deploy key for the gitops repo
#   GITOPS_PROJECT_PATH     e.g. eventboard2/gitops
# Optional:
#   GITLAB_SSH_KNOWN_HOSTS  pinned known_hosts line(s) for gitlab.com
#
# Local test switches (never set in CI):
#   PROMOTE_SKIP_SETUP=1    skip the stale guard and the ssh setup
#   GITOPS_REPO_URL=<url>   clone this URL instead of git@gitlab.com:...
set -eu

USAGE="usage: promote.sh <service> <dev|uat|prod> <tag> <direct|mr>"
SERVICE="${1:?$USAGE}"
ENV_NAME="${2:?$USAGE}"
TAG="${3:?$USAGE}"
MODE="${4:?$USAGE}"

if ! printf '%s' "$SERVICE" | grep -Eq '^[a-z0-9-]+$'; then
  echo "bad service name: $SERVICE" >&2
  exit 2
fi
case "$ENV_NAME" in dev | uat | prod) ;; *) echo "bad env: $ENV_NAME" >&2; exit 2 ;; esac
case "$MODE" in direct | mr) ;; *) echo "bad mode: $MODE" >&2; exit 2 ;; esac
# Same rule as values.schema.json in the gitops repo.
if ! printf '%s' "$TAG" | grep -Eq '^[0-9a-f]{7,40}$'; then
  echo "bad tag '$TAG': must match ^[0-9a-f]{7,40}$" >&2
  exit 2
fi

: "${CI_COMMIT_SHA:=local-test}"
: "${CI_PIPELINE_URL:=local-test}"
: "${GITLAB_USER_LOGIN:=local-test}"
: "${CI_DEFAULT_BRANCH:=main}"

if [ "${PROMOTE_SKIP_SETUP:-0}" != "1" ]; then
  # --- 1. stale guard: skip if a newer commit already landed on main ---------
  git fetch --depth=1 origin "$CI_DEFAULT_BRANCH"
  if [ "$(git rev-parse FETCH_HEAD)" != "$CI_COMMIT_SHA" ]; then
    echo "newer commit on $CI_DEFAULT_BRANCH, skipping promotion of $SERVICE $TAG"
    exit 0
  fi

  # --- 2. ssh ------------------------------------------------------------------
  : "${GITOPS_DEPLOY_KEY_B64:?GITOPS_DEPLOY_KEY_B64 is not set}"
  : "${GITOPS_PROJECT_PATH:?GITOPS_PROJECT_PATH is not set}"
  mkdir -p ~/.ssh
  chmod 700 ~/.ssh
  # The key is never echoed. Do not add "set -x" to this script.
  printf '%s' "$GITOPS_DEPLOY_KEY_B64" | base64 -d > ~/.ssh/id_ed25519
  chmod 600 ~/.ssh/id_ed25519
  # Pinning is better than ssh-keyscan: put GitLab's published host key in GITLAB_SSH_KNOWN_HOSTS.
  if [ -n "${GITLAB_SSH_KNOWN_HOSTS:-}" ]; then
    printf '%s\n' "$GITLAB_SSH_KNOWN_HOSTS" > ~/.ssh/known_hosts
  else
    ssh-keyscan -t ed25519 gitlab.com > ~/.ssh/known_hosts 2>/dev/null
  fi
  chmod 644 ~/.ssh/known_hosts
fi

# --- 3. git identity -----------------------------------------------------------
git config --global user.name "eventboard-ci-bot"
git config --global user.email "eventboard-ci-bot@noreply.gitlab.com"

# --- 4. clone ------------------------------------------------------------------
REPO_URL="${GITOPS_REPO_URL:-git@gitlab.com:${GITOPS_PROJECT_PATH:-}.git}"
WORKDIR="$(mktemp -d)"
git clone --depth 20 "$REPO_URL" "$WORKDIR/gitops"
cd "$WORKDIR/gitops"
FILE="apps/$SERVICE/$ENV_NAME.yaml"
if [ ! -f "$FILE" ]; then
  echo "$FILE does not exist in the gitops repo" >&2
  exit 1
fi

# --- 5. update, commit, push (retry on race) ---------------------------------------
i=1
while [ "$i" -le 8 ]; do
  git fetch origin main
  git reset --hard origin/main

  CURRENT="$(yq '.image.tag' "$FILE")"
  if [ "$CURRENT" = "$TAG" ]; then
    echo "$SERVICE in $ENV_NAME is already at tag $TAG, nothing to do"
    exit 0
  fi

  # strenv + style=double keeps the tag a quoted string (a tag like 1234567 must not become a number).
  TAG="$TAG" yq -i '.image.tag = strenv(TAG) | .image.tag style="double"' "$FILE"

  SUBJECT="deploy($ENV_NAME): $SERVICE $TAG"
  if [ "$MODE" = "direct" ]; then
    SUBJECT="$SUBJECT [skip ci]"
  fi
  MSGFILE="$WORKDIR/msg.txt"
  {
    printf '%s\n\n' "$SUBJECT"
    printf 'App-Commit: %s\n' "$CI_COMMIT_SHA"
    printf 'App-Pipeline: %s\n' "$CI_PIPELINE_URL"
    printf 'Author: %s\n' "$GITLAB_USER_LOGIN"
  } > "$MSGFILE"
  git add "$FILE"
  git commit -q -F "$MSGFILE"

  # Random wait (1 to 4 seconds extra) so that four services promoting at the same time do not collide again.
  JITTER=$(( $(od -An -N1 -tu1 /dev/urandom) % 5 ))

  if [ "$MODE" = "direct" ]; then
    if git push origin HEAD:main; then
      echo "pushed $SERVICE $ENV_NAME -> $TAG"
      exit 0
    fi
  else
    # Push options only apply when the MR is created. Later force-pushes just update the diff of the open MR.
    # This commit is NOT [skip ci], so the gitops validation pipeline runs on the MR.
    if git push --force origin "HEAD:refs/heads/promote/prod-$SERVICE" \
      -o merge_request.create \
      -o merge_request.target=main \
      -o merge_request.remove_source_branch \
      -o merge_request.title="Promote $SERVICE to production" \
      -o merge_request.description="Sets prod image.tag of $SERVICE to $TAG. App commit: $CI_COMMIT_SHA. Pipeline: $CI_PIPELINE_URL. Merge = production approval; Argo CD deploys after merge."; then
      echo "merge request for $SERVICE prod -> $TAG is open (or updated)"
      exit 0
    fi
  fi
  echo "push failed (attempt $i of 8), retrying" >&2
  sleep $(( i * 2 + JITTER ))
  i=$((i + 1))
done

echo "failed after 8 attempts." >&2
echo "Hint: is the deploy key added to 'Allowed to push and merge' on the protected main branch of the gitops repo?" >&2
exit 1
