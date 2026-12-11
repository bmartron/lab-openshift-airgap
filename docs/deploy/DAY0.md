# Day 0 — Design & Architecture

Decide topology, versions, and storage **before** any deploy. No cluster yet.

**Stages in this day:** **00** Vars creation (`platform.yml` + `change.yml`).

```mermaid
flowchart TB
  subgraph day0 [Day 0 — Design and Architecture]
    s00["00 Vars creation"]
  end
```

## Architecture

Read before editing vars:

| Topic | Doc |
|-------|-----|
| Lab layout / Proxmox / sizing | [../architecture/architecture.md](../architecture/architecture.md) |
| Network (`vmbr0` / `vmbr1`) | [../architecture/network.md](../architecture/network.md) |
| Bastion role | [../architecture/bastion.md](../architecture/bastion.md) |
| Version pins | [../architecture/versions.md](../architecture/versions.md) |
| Access / console tunnel | [../../proxmox/access.md](../../proxmox/access.md) |

## Stage 00 — Vars creation

Humans edit **two YAML files**, then run one playbook per later stage.

| File | Lifetime | Purpose |
|------|----------|---------|
| [platform.example.yml](../../ansible/vars/platform.example.yml) → `platform.yml` | Years | Topology, IPs, mirror namespace, install dir |
| [change-*.example.yml](../../ansible/vars/) → `change.yml` | Per operation | `lab_intent` + version pin + stage flags |

```bash
# Mac
cd /Users/bmartron/Documents/Cursor/Projet-Airgap-deploy/ansible
cp vars/platform.example.yml vars/platform.yml
cp vars/change-install.example.yml vars/change.yml
# edit topology / MACs / ocp_platform_version …
```

| Decision | Where |
|----------|--------|
| Topology `sno` / `compact3` | `platform.yml` → `ocp_topology` (+ SNO or compact3 section) |
| Target OCP version | `change.yml` → `ocp_platform_version` / channel |
| Mirror namespace | `platform.yml` → `ocp_mirror_namespace` |
| Install dir on bastion | `platform.yml` → `ocp_install_dir` (`~/lab/<cluster>`) |
| Proxmox / storage | [../architecture/](../architecture/) · Terraform |

`lab_intent`: `install` | `upgrade_platform` | `upgrade_operators` — see [ansible/vars/README.md](../../ansible/vars/README.md).

## Load vars on every later playbook

```bash
ansible-playbook playbooks/stage-03-generate-config.yml \
  -e @vars/platform.yml -e @vars/change.yml --ask-become-pass
```

Next: [DAY1.md](DAY1.md) — Deployment & Launch (stages **01 → 08**).
