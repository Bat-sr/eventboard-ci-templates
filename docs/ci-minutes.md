# CI minutes

These are planning estimates for a small Linux runner on GitLab.com, not measured values. Check your own pipelines.

| Job | Minutes (estimate) |
|---|---|
| lint | 0.3 |
| test (postgres, restore, build, test, publish) | 3 |
| sonar | 2.5 (0.2 when skipped) |
| sca (image pull, then scan) | 1.5 |
| build | 3 |
| trivy | 1 |
| promote x3 | 1.2 |
| main pipeline total | about 12.5 |
| merge request pipeline total (no trivy, no promote) | about 10.5 |
| gitops validate | about 1.5 |
| odc-data weekly rebuild | about 4 |

A free group has 400 minutes a month. That is about 28 main pipelines, or 7 full rounds of all 4 services.

If the quota hurts, register a group runner on your own laptop. Jobs on your own runner do not use the shared minutes.
Ways to save minutes: use `[skip ci]` for docs commits, keep `interruptible: true` jobs, and run `sca` only on main.
