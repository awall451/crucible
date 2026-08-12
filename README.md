# Crucible 🜛

**Reusable Terraform modules and GitOps scaffolding for Azure infrastructure that is meant to be destroyed.**

A crucible is a vessel you heat things in and then empty. That is the operating model: infrastructure gets built, exercised, and torn down, while what persists is the code that built it and the record of what it cost.

Companion to [wards](https://github.com/awall451/wards), which scopes the identity this runs as.

## What is here

| | |
|---|---|
| `modules/` | Reusable building blocks — network, AKS, VM, monitoring, Key Vault. No `provider`, no `backend`, no organization-specific defaults. Consumed by pinned tag. |
| `examples/minimal/` | Smallest working configuration. Start here for a new engagement. |
| `stacks/` | Worked stacks, public as examples, explicitly *not* reference architectures. |
| `cloud-init/` | First-boot provisioning for VM stacks. |
| `gitops/` | ArgoCD app-of-apps: install once, reconcile from Git thereafter. |
| `scripts/` | Human-run wrappers with cost estimates and typed confirmations. |

```
crucible/
├── modules/
│   ├── network/          VNet + subnet
│   ├── aks/              AKS cluster, overlay networking, workload identity
│   ├── vm/               Linux VM, NSG, optional public IP, cloud-init
│   ├── monitoring/       Log Analytics (capped), action group, metric alerts
│   └── keyvault/         RBAC vault + federated workload identity
├── examples/
│   └── minimal/          copy into the client's own repo
├── stacks/
│   ├── lab-aks/          disposable lab, teardown date tagged on every resource
│   └── lab-vm/           single VM, free-tier sized
├── cloud-init/           first-boot provisioning, referenced by VM stacks
├── pipelines/
│   └── lab-vm.yml        ADO: validate → plan → approval → apply
├── gitops/
│   ├── bootstrap/        ArgoCD Helm values
│   └── apps/             root Application + everything it manages
└── scripts/
    ├── lib/common.sh          shared preconditions: tools, login, cluster reachability
    ├── new-stack.sh           scaffold a new stack, interactively
    ├── bootstrap.sh           one-time: providers + state backend (run as yourself)
    ├── apply.sh               plan + policy pre-flight + apply, fetch kubeconfig
    ├── preflight-policy.sh    predict policy denials from a plan
    ├── grant-exemption.sh     time-boxed elevation past a denial (run as yourself)
    ├── revoke-exemption.sh    close a gate early, or list what is open
    ├── install-argocd.sh      install ArgoCD, hand it the root app
    ├── cost.sh                what is running and what it has cost so far
    └── destroy.sh             destroy a stack (run as yourself)
```

## Using the modules

Modules are consumed by source URL pinned to a tag. Terraform fetches them at `init` into a gitignored cache; nothing is copied by hand and nothing vendored into your repo.

```hcl
module "aks" {
  source = "git::https://github.com/awall451/crucible.git//modules/aks?ref=v0.4.0"

  client              = "acme"
  workload            = "platform"
  resource_group_name = "rg-acme-platform"
  location            = "eastus2"
  node_subnet_id      = module.network.node_subnet_id
}
```

**Pin the ref.** Tracking a branch means an upstream change can alter your infrastructure on the next `init`. Bump deliberately, review the plan, then apply.

`client` is required and has no default on every module. A default would let a misconfigured stack silently tag one organization's resources with another's name — a failed plan is the better outcome.

Client infrastructure belongs in the client's own tenant and the client's own repository, consuming these modules by tag. It should not live in this repo.

## Adding another kind of infrastructure

Nothing in the tooling is Kubernetes-specific. A stack is a directory with its own state; `apply.sh`, `destroy.sh`, the policy pre-flight, the exemption gate and the live pricing all work on any stack. Adding a new kind means adding a module and a stack directory — not a new entrypoint.

```bash
./scripts/new-stack.sh vm timelog      # prompts once, writes stacks/<client>-timelog/
./scripts/apply.sh stacks/<client>-timelog
```

### Prompts belong at scaffold time, not apply time

`new-stack.sh` asks questions. `apply.sh` never does — it reads files.

That split is deliberate. Infrastructure defined by answers typed at apply time has its definition nowhere: you cannot diff it, review it, hand it to a colleague, or explain in three months why the machine is that size with that cloud-init. Terraform's whole value is that the file *is* the record. An interactive wrapper around `apply` trades that away for a few seconds of typing.

So the questions happen once, and their output is a set of committed `.tf` files. `terraform.tfvars` stays gitignored — it names a subscription and your own source address — but the stack definition is yours to commit and review.

## Pipelines

`pipelines/lab-vm.yml` provisions the VM stack from Azure DevOps instead of a workstation: **VALIDATE → PLAN → APPLY**, with the apply behind a manual approval on an ADO Environment. Setup steps are in the file's header.

Four properties worth naming, because they are the reason to use CI here at all rather than a convenient way to run the same commands:

**Apply consumes the reviewed plan.** `PLAN` publishes the binary `tfplan` as an artifact and `APPLY` applies *that file*, not a fresh plan. If state moved between the two, Terraform refuses rather than applying something nobody looked at.

**No secrets at rest.** The service connection uses workload identity federation, so each run mints a short-lived OIDC token. There is no client secret in a variable group, in the repo, or on the agent. The Terraform backend authenticates the same way (`use_azuread_auth=true`) rather than with storage account keys.

**The pipeline cannot elevate itself.** If the policy pre-flight predicts a denial, the run fails and prints the command for a human to run. Automation permitted to widen the policy that blocks it is not a guardrail — the whole point of the gate is that a person decides.

**Configuration comes from a variable group, not the repo.** `terraform.tfvars` and `backend.hcl` are gitignored, so CI supplies `TF_VAR_*` and `TF_STATE_*` from `crucible-lab-vm` in Library. The stack accepts `ssh_public_key` as material precisely because a build agent has no `~/.ssh`; public key material is not a secret.

Pull requests run VALIDATE and PLAN only. `APPLY` is fenced to `main` and skipped for PR builds.

## Why directories, not branches

Stacks live side by side in `stacks/`, all on `main`. Branch-per-environment and branch-per-stack force every module fix to be cherry-picked across long-lived branches, let environments drift apart silently, and leave `main` meaning nothing in particular. Terraform workspaces are avoided for a related reason — they share one configuration, which stops working as soon as two stacks need genuinely different resources.

Each stack has its own state file. Adding a stack means adding a directory.

## Cost

Only the AKS stacks cost money. With the defaults, roughly **$5.49/day (~$165/month)** in `eastus2` at pay-as-you-go rates — estimates, not quotes. Breakdown and cheaper node sizes in the [`aks` module README](modules/aks/README.md#cost).

`apply.sh` does not print a fixed table. It reads `vm_size` and `node_count` from your tfvars and fetches the current retail rate for that size and region, so the number you confirm is the number you are actually about to spend. Compute dominates; the fixed overhead — load balancer, public IP, disks — is ~$0.88/day whatever you run.

Three defaults hold that number down, and all three are wrong for production: Free-tier control plane (no SLA), autoscaling off (fixed hourly rate), and no ingress controller (a second load balancer is ~$18/month). ArgoCD and the demo app are ClusterIP-only for the same reason.

**A cluster bills for every hour it exists, whether or not anyone is using it.**

> **On free-credit subscriptions:** the Azure spending limit is what makes a forgotten cluster harmless — it stops charges outright. That protection **disappears** when you upgrade to pay-as-you-go, and budgets only *alert*; they do not block. Create budgets at the moment you upgrade, not before, and know which side of that line you are on before walking away from a running cluster.

## Prerequisites

| Tool | Why | Install |
|---|---|---|
| Terraform ≥ 1.9 | everything (developed against 1.15) | [terraform install](https://developer.hashicorp.com/terraform/install) |
| Azure CLI | auth, credentials, policy | [az install](https://learn.microsoft.com/cli/azure/install-azure-cli) |
| `kubectl` | talking to the cluster | `az aks install-cli` |
| `helm` | installing ArgoCD | [helm install](https://helm.sh/docs/intro/install/) |
| `jq` | policy pre-flight — **without it the gate cannot run** | your package manager |
| `curl` | live price lookup | your package manager |

Every script checks these up front and names what is missing rather than failing partway through. You also need a subscription and an identity with rights on the target resource group.

### Signing in

```bash
az login
az account show --query '{sub:name, id:id, user:user.name, type:user.type}' -o table
```

`bootstrap.sh`, `destroy.sh`, and `grant-exemption.sh` refuse to run as a service principal — they create resource groups, destroy infrastructure, and make authorisation decisions, all of which belong to a human.

### Authenticating to the cluster

`apply.sh` fetches cluster credentials for you at the end of a successful run. If you are working against a cluster you did not just create — a rebuild, a different machine, an expired context — fetch them yourself:

```bash
az aks list --query '[].{name:name, rg:resourceGroup}' -o table
az aks get-credentials --resource-group <resource-group> --name <cluster-name> --overwrite-existing
kubectl get nodes
```

`install-argocd.sh` verifies the API server actually answers before it installs anything. A configured context proves only that a kubeconfig entry exists — not that the credentials still work or the cluster is still there, which is the failure people actually hit.

The AzureRM provider is pinned `~> 4.81`. Version 5.0 is a major release; the pin is intentional and should be bumped deliberately with a reviewed plan, not left to drift.

## Running the lab

```bash
# 1. One-time, as yourself: register providers, create the state backend.
#    Also prints the privileged wards steps to run next.
./scripts/bootstrap.sh <client> [location]

# 2. Run those wards steps: resource group + scoped identity, policy, budget.

# 3. Configure
cp stacks/lab-aks/terraform.tfvars.example stacks/lab-aks/terraform.tfvars
${EDITOR:-vi} stacks/lab-aks/terraform.tfvars

# 4. Build
./scripts/apply.sh stacks/lab-aks

# 5. GitOps
./scripts/install-argocd.sh

# 6. Check the bill any time
./scripts/cost.sh <resource-group>

# 7. Tear down
./scripts/destroy.sh stacks/lab-aks
```

### State lives outside the workload group

`bootstrap.sh` puts the state storage account in `rg-<client>-tfstate`, a different resource group from the workload. This is not incidental: state stored inside the group it describes is destroyed along with it, and what remains is orphaned resources that keep billing with no state file left to `destroy` them. Blob versioning and 30-day soft delete are enabled for the same reason.

The generated `backend.hcl` is gitignored, so the storage account name stays out of version control and `terraform init` takes it via `-backend-config`.

## GitOps

`install-argocd.sh` is the last thing applied by hand. It installs ArgoCD and applies one manifest — `gitops/apps/root-app.yaml` — pointing ArgoCD at `gitops/apps/`. Everything after that is reconciled from Git: adding a workload means committing an `Application`, not running `kubectl apply`.

The root Application tracks a **public** repository, so ArgoCD pulls anonymously and no git credential is stored in the cluster. Point it at a private repo and you need an SSH key or token as a repository secret, readable by anyone with read access to the `argocd` namespace — and on Azure DevOps specifically, an SSH key cannot be scoped to a single repository at all; it carries the registering account's org-wide code access.

`podinfo.yaml` is a demo workload proving the loop end to end. Replace it once there is something real to deploy.

## Policy pre-flight and temporary elevation

Azure Policy denials normally surface as a `403 RequestDisallowedByPolicy` partway through an apply, after some resources exist and some do not, with a policy GUID as the only explanation. `apply.sh` avoids that: after `terraform plan`, it compares the plan against the policy assignments in force and predicts denials **before creating anything**.

When something will be blocked, it says so in English — which resource, which assignment, and why — and offers a time-boxed exemption:

```
  BLOCKED BY POLICY — this apply will fail as written.

    module.aks.azurerm_kubernetes_cluster.this
      type        Microsoft.ContainerService/managedClusters
      blocked by  wards-denied-types
      because     resource type is on the denied-types list
```

Granting is deliberately awkward, because a gate people clear reflexively is not a gate:

- `grant-exemption.sh` requires typing the **assignment name**, not `y`.
- Default is always abort.
- **No non-interactive path exists.** Not a TTY, or signed in as a service principal, and it refuses and prints the command for a human. There is no `--auto-approve`.
- More than one assignment blocking → it refuses to batch them, so each decision is made on its own merits.
- The exemption is revoked in an `EXIT` trap when the apply finishes, success or failure. The expiry is the backstop for a crashed shell, not the mechanism.
- Every grant and revoke is appended to `~/.wards/audit.log`.

Two properties worth stating plainly, because both are easy to assume wrongly:

**An exemption suspends the entire assignment for that scope,** not only the resource that triggered it. Exempting a denied-types assignment to create a cluster also permits everything else that assignment denies, for the window. Keep windows short.

**Expiry stops future creations. It does not delete anything,** and it does not stop what was created from billing. This grants permission to create; it makes no promise to clean up.

The check understands three built-in policy definitions — allowed locations, allowed VM SKUs, and denied resource types. Anything else is reported as unevaluated rather than assumed safe: **a clean pre-flight is not a guarantee the apply will succeed.**

None of this requires [wards](https://github.com/awall451/wards). It reads whatever Azure Policy is in force, however it got there. If a wards audit log exists it writes there too, and otherwise it is plain Azure.

```bash
./scripts/preflight-policy.sh  <rg> <plan.json>              # predict denials
./scripts/grant-exemption.sh   <rg> <assignment> <min> "why" # open a gate
./scripts/revoke-exemption.sh  <rg> --list                   # what is open
./scripts/revoke-exemption.sh  <rg> <exemption-name>         # close it early
```

## Working on this repo

```bash
pre-commit install
```

`.pre-commit-config.yaml` runs gitleaks, a private-key detector, `terraform fmt`, ShellCheck, and hygiene checks on every commit. `.gitignore` blocks the files you predicted — state, `*.tfvars`, `backend.hcl`, kubeconfigs — and the scanner blocks the ones you did not. Published git history has to be assumed cloned before it can be scrubbed, so this is the only point at which that failure is cheap to stop.

Scan everything, including before any first public push:

```bash
pre-commit run --all-files
```

## Wards

This repo is built to be operated by an agent running inside [wards](https://github.com/awall451/wards): an identity scoped to a single resource group, unable to create resource groups, alter RBAC or policy, touch budgets, or run destructive operations. That division is reflected in the scripts — `bootstrap.sh` refuses to run as a service principal, and `destroy.sh` requires typed confirmation.

If Terraform fails with `RequestDisallowedByPolicy`, that is an allowed-locations or allowed-SKUs policy working as intended. Widen it deliberately; do not work around it.

## License

MIT. See [LICENSE](LICENSE).
