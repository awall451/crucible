# Crucible 🜛

**Terraform and GitOps for Sigilworks infrastructure.** Reusable modules, one directory per deployable stack, and an ephemeral AKS lab that is designed to be destroyed.

A crucible is a vessel you heat things in and then empty. That is the operating model here: infrastructure gets built, exercised, and torn down, while the thing that persists is the code that built it.

## Why directories, not branches

Stacks live side by side in `stacks/`, all on `main`. Branch-per-environment and branch-per-stack are avoided deliberately: they force every module fix to be cherry-picked across N long-lived branches, let environments silently drift apart, and leave `main` meaning nothing in particular. Terraform workspaces are avoided for the same reason — they share one configuration, which stops working the moment two stacks need genuinely different resources.

Each stack has its own state file. Adding a stack means adding a directory.

## Layout

```
crucible/
├── modules/              reusable building blocks — no backend, no provider config
│   ├── network/          VNet + node subnet
│   └── aks/              AKS cluster, Free tier, overlay networking
├── stacks/               rooted deployments — each has its own state file
│   └── lab-aks/          ephemeral GitOps lab
├── gitops/
│   ├── bootstrap/        ArgoCD Helm values
│   └── apps/             app-of-apps: the root Application and everything it manages
└── scripts/
    ├── bootstrap.sh           one-time: Terraform state backend (run as yourself)
    ├── kindle.sh              plan + apply a lab, fetch kubeconfig
    ├── argocd-repo-secret.sh  SSH key so ArgoCD can read this repo
    ├── install-argocd.sh      install ArgoCD, hand it the root app
    ├── cost.sh                what is running and what it has cost so far
    └── quench.sh              destroy the lab (run as yourself)
```

Modules are ingredients; stacks are meals. Modules declare no `provider` and no `backend` blocks, so they compose without fighting over configuration.

## Cost

The lab is the only thing here that costs money. Estimates for `eastus2` pay-as-you-go with the defaults — estimates, not quotes:

| Component | Rate | Per day |
|---|---|---|
| 2 × Standard_B2s nodes | ~$0.083/hr | ~$2.00 |
| Standard load balancer | ~$0.025/hr | ~$0.60 |
| Standard public IP | ~$0.005/hr | ~$0.12 |
| 2 × 32 GiB managed disk | — | ~$0.16 |
| AKS control plane (Free tier) | $0.00 | $0.00 |
| **Total** | | **~$2.88/day, ~$86/month** |

The state backend created by `bootstrap.sh` costs under $0.10/month and is meant to be permanent.

Three choices in here exist purely to hold that number down: the control plane runs on the **Free** tier (no uptime SLA, which a lab does not need), autoscaling is **off** so a fixed node count means a fixed hourly rate, and neither ArgoCD nor the demo app provisions a `LoadBalancer` service — a second public load balancer would add roughly $18/month for a UI one person looks at through `kubectl port-forward`.

**The lab bills for every hour it exists, whether or not anyone is using it.** Destroy it when you are done for the week, not just when you are done with it.

## Prerequisites

- Terraform ≥ 1.9 (developed against 1.15)
- Azure CLI, `kubectl`, `helm`
- A wards-scoped agent identity, or your own credentials

The AzureRM provider is pinned to `~> 4.81`. Version 5.0 exists and is a major release; the pin is intentional and should be bumped deliberately, with a plan reviewed, rather than drifting.

## Running a lab

```bash
# 1. One-time: state backend. Run as yourself — this creates a resource group,
#    which the warded agent identity cannot do.
./scripts/bootstrap.sh

# 2. Follow the wards commands it prints: lab resource group + scoped identity,
#    policy assignments, budget.

# 3. Configure the stack
cp stacks/lab-aks/terraform.tfvars.example stacks/lab-aks/terraform.tfvars
nvim stacks/lab-aks/terraform.tfvars   # set subscription_id, at minimum

# 4. Build it
./scripts/kindle.sh

# 5. GitOps — credential first, then ArgoCD
./scripts/argocd-repo-secret.sh
./scripts/install-argocd.sh

# 6. Check on the bill any time
./scripts/cost.sh

# 7. Tear it down
./scripts/quench.sh
```

### State lives outside the lab

`bootstrap.sh` puts the Terraform state storage account in `rg-sigilworks-tfstate`, a different resource group from the lab. This is not incidental. State stored inside the resource group it describes gets destroyed along with it, and what remains is a set of orphaned resources that continue to bill with no state file left to `destroy` them. The state container has blob versioning and 30-day soft delete enabled for the same reason.

The generated `backend.hcl` is gitignored, so the storage account name stays out of version control and `terraform init` takes it via `-backend-config`.

## GitOps model

`install-argocd.sh` is the last thing applied by hand. It installs ArgoCD and applies one manifest — `gitops/apps/root-app.yaml` — which points ArgoCD at `gitops/apps/` in this repo. Everything after that is reconciled from Git: adding a workload means committing an `Application` to that directory, not running `kubectl apply`.

`podinfo.yaml` is a demo workload proving the loop end to end. Replace it once there is something real to deploy.

### Repository credentials

This repo is private and lives only on Azure DevOps, so ArgoCD needs an SSH key before it can sync anything. `scripts/argocd-repo-secret.sh` generates a dedicated RSA-4096 key, verifies it can actually read the repo, and stores it as an ArgoCD repository secret. `install-argocd.sh` refuses to apply the root app until that secret exists, because doing it in the other order produces a repository-access error that reads like a configuration mistake.

Two constraints shape this, and both are worth knowing:

**Azure DevOps has no repo-scoped deploy keys.** Unlike GitHub, an SSH public key in ADO is registered against a *user account* and carries that account's full code access across the organization. The key ArgoCD holds is therefore not confined to this repo, and anyone able to read secrets in the `argocd` namespace inherits that reach. With a single-user org and one project the practical blast radius is small, but this is a real difference from a GitHub deploy key, not a formality. If that stops being acceptable, the alternatives are a PAT scoped to Code (Read) — still user-bound, and it expires — or a separate ADO account that exists only to be ArgoCD's identity.

**The organization is RSA-only.** ed25519 keys are rejected. Modern OpenSSH clients also disable `ssh-rsa` SHA-1 signatures by default, so reaching ADO over SSH may need `PubkeyAcceptedAlgorithms +ssh-rsa` for that host in `~/.ssh/config`.

## Wards

This repo operates inside **wards**. The agent identity is scoped to a single resource group and cannot create resource groups, alter RBAC or policy, touch budgets, or run destructive operations. That division is reflected in the scripts: `bootstrap.sh` and `quench.sh` are written to be run by a human and refuse to proceed as a service principal or without explicit typed confirmation.

If Terraform fails with `RequestDisallowedByPolicy`, that is the wards allowed-locations or allowed-SKUs policy doing its job. Widen the policy deliberately — do not work around it.

## License

MIT. See [LICENSE](LICENSE).
