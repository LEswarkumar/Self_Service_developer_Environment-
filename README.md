# Self-Service Developer Environments — End-to-End Use Case

## 1. Problem & Objective
Developers frequently wait days for operations teams to provision test environments, slowing down code reviews and QA. This solution provides an automated, ephemeral environment platform on Kubernetes (or cloud) triggered by a Pull Request (PR) or pipeline run, complete with app deployment, database provisioning, unique URLs, RBAC, cost tracking, and automatic TTL-based teardown.

## 2. Architecture & Pipeline Workflow

### Create Flow (PR Open / Manual Dispatch)
1. Developer opens a PR targeting `main` (or triggers `env-provision` workflow).
2. CI/CD (GitHub Actions / GitLab CI) validates PR metadata, derives `ENV_ID` (e.g., `pr-142`), and checks policy/quota.
3. Terraform provisions cloud/DB resources (or ephemeral DB branch/schema) tagged with TTL metadata.
4. Helm installs the application release into namespace `ephemeral-pr-142` with Ingress/DNS `pr-142.preview.example.com`.
5. Pipeline posts preview URL, TTL expiry timestamp, and estimated daily cost back as a PR comment.

### Update Flow (PR Synchronize / New Commit)
1. Re-runs Helm upgrade with the new image digest while preserving existing TTL (unless extended via label/command).

### Destroy Flow (PR Close/Merge, TTL Expiry, or Manual Destroy)
1. Scheduled cleanup CronJob / workflow scans resources where `expires-at <= now` (or PR closed event fires).
2. Runs `helm uninstall`, `terraform destroy`, and deletes namespace + DNS record.
3. Emits a teardown audit event and cost-saved summary.

## 3. Naming & Tagging Rules

| Resource / Field | Convention | Example |
| :--- | :--- | :--- |
| Kubernetes Namespace | `ephemeral-pr-<num>` or `env-<id>` | `ephemeral-pr-142` |
| Helm Release Name | `app-pr-<num>` | `app-pr-142` |
| Preview URL / Host | `pr-<num>.preview.<domain>` | `pr-142.preview.example.com` |
| Database / Schema | `db_pr_<num>` (or isolated instance) | `db_pr_142` |
| Required Tags / Labels | `env-type`, `pr-number`, `owner`, `ttl-hours`, `expires-at`, `cost-center` | `ttl-hours=24`, `owner=alice` |

- **Validation rule:** Reject provisioning in CI if any required tag/label is missing or `ttl-hours` exceeds the max cap (e.g., `72h`).

## 4. Repository Contents
- `infra/ephemeral/main.tf` — Terraform template for ephemeral namespace & TTL metadata
- `charts/app/values-ephemeral.yaml` — Helm values for ephemeral preview environments
- `.github/workflows/ephemeral-env.yml` — GitHub Actions workflow for create, update, destroy, and TTL cleanup
- `scripts/cleanup-demo.sh` — Verification and TTL cleanup demo script

## 5. Access Controls (RBAC & Security)
- **Developers:** Read/view logs in their own `ephemeral-*` namespaces; trigger PR/workflow actions; **no** cluster-admin or production namespace access.
- **CI/CD Runner (OIDC):** Short-lived federated credentials (no static cloud keys); scoped to `ephemeral-*` namespaces and Terraform state lock.
- **Network Isolation:** Default-deny ingress/egress `NetworkPolicy` inside `ephemeral-*` namespaces; allow only Ingress controller and approved DB/registry endpoints.
- **Secrets Management:** Ephemeral DB credentials injected via External Secrets / CSI driver; rotated per environment and revoked on destroy.

## 6. Cost & Usage Summary
- **Attribution:** Cloud billing exports (CUR / BigQuery / Cost Explorer) grouped by `CostCenter`, `EnvId`, and `Owner`.
- **Guardrails:**
  - Per-developer max concurrent environments (e.g., `3`).
  - Max TTL cap (e.g., `72h` without platform approval).
  - Budget alerts at 70%/90% of monthly preview budget.
- **Sample Reporting Metrics (Tracked per Sprint):**
  - Active ephemeral environments count & average lifetime (hours).
  - Idle vs. active compute hours.
  - Estimated monthly savings = `(Baseline 24x7 dev/test cost) - (Actual ephemeral spend + idle buffer)`.

## 7. Developer How-To Guide
1. **Create an environment:** Push a branch and open a PR. Wait for the bot comment with `https://pr-<num>.preview.example.com`.
2. **Update an environment:** Push new commits to the same PR; Helm upgrades automatically.
3. **Extend TTL (if needed):** Re-run the `ephemeral-env` workflow with `action=create`, `env_id=pr-<num>`, and a new `ttl_hours` (within policy limits).
4. **Manual teardown:** Close/merge the PR, or run `workflow_dispatch` with `action=destroy`.
5. **Troubleshoot:** Check GitHub Actions run logs, then inspect pod status/events in `ephemeral-pr-<num>` using read-only CLI access.
