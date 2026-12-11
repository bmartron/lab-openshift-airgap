# Ansible — stage playbooks

**Pipeline by Day:** [DAY0](../docs/deploy/DAY0.md) · [DAY1](../docs/deploy/DAY1.md) · [DAY2](../docs/deploy/DAY2.md)  
**Vars:** [vars/README.md](vars/README.md)

Run from the **Mac** (`cd ansible`).

## Playbooks

| Playbook | Stage |
|----------|--------|
| `playbooks/stage-01-lab-hosts.md` | **01** — Lab hosts deploy |
| `playbooks/stage-02-lab-infra.yml` | **02** — Configure DNS / registry / bastion OS |
| `playbooks/stage-03-generate-config.yml` | **03** — Generate YAML on bastion (no ISO) |
| `playbooks/stage-04-bastion.yml` | **04** — Config Bastion for target version |
| `playbooks/stage-05-mirror.yml` | **05** — Mirror synchronization |
| `playbooks/stage-06-agent-iso.yml` | **06** — Agent ISO generation |
| `playbooks/stage-07-ocp-infra.md` | **07** — Deploy OCP infra |
| `playbooks/stage-08-wait-install.yml` | **08** — Wait for OCP install |
| `playbooks/stage-09-day2-apply.yml` | **09** — Apply day-2 to cluster |
| `playbooks/lab-ssh.yml` | SSH trust helper (imported by stages) |
| `playbooks/lab-infra.yml` | Imported by stage 02 |
| `playbooks/registry.yml` | Registry-only |

Legacy `bastion-ocp-install.yml` / `bastion-ocp-day2.yml` were **removed** — see [../docs/archive.md](../docs/archive.md).

## Typical install

Full command blocks by Day: [DAY0](../docs/deploy/DAY0.md) · [DAY1](../docs/deploy/DAY1.md) · [DAY2](../docs/deploy/DAY2.md).

## Secrets

- `inventory/hosts.yml`, `inventory/group_vars/all.yml` — gitignored  
- `vars/platform.yml`, `vars/change.yml` — gitignored  
- `files/pull-secret.txt` — gitignored  
