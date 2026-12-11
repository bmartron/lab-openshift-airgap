# OpenShift Lab on Proxmox (air-gap)

## What this project is

A **personal air-gap OpenShift lab** on Proxmox: isolated L2 (`vmbr1`), local registry, DNS/NTP, bastion, then SNO or compact-3 OpenShift with optional LVMS / Virtualization.

**What we automate**

- Lab infra (dns / registry / bastion) and OCP nodes via Terraform + Ansible stages
- Disconnected **mirror** (`oc-mirror` → `registry.lab.local:5000/…`)
- **Agent-based** install (configs → agent ISO → boot → `wait-for install-complete`)
- Day-2 air-gap (catalog, OSUS, LVMS/Virt, guest boots) and later platform upgrades

Operate by **Days** (00 → 10): edit `platform.yml` + `change.yml`, then one stage at a time — [DAY0](docs/deploy/DAY0.md) · [DAY1](docs/deploy/DAY1.md) · [DAY2](docs/deploy/DAY2.md).

## OpenShift install modes (overview)

| Mode | Network | How it works | Pros | Cons |
|------|---------|--------------|------|------|
| **Assisted Installer (connected)** | Cluster hosts (or the service) reach Red Hat / quay | UI or API on [console.redhat.com](https://console.redhat.com) (SaaS) or on-prem Assisted Service; discovery ISO; pull images from the Internet | Fast to start; guided UI; good for learning / PoC with outbound access | Needs Internet for pull; not suitable for true air-gap; less control over exact mirror content |
| **Assisted Installer (disconnected)** | No direct Internet from the cluster | On-prem Assisted Service + mirrored release/operators; still an Assisted *service* workflow (discovery, inventory, UI/API) | Same Assisted UX as connected; works offline once the service and mirrors are fed | Heavier: run and maintain Assisted Service; more moving parts than Agent for a small lab |
| **Agent-based installer** (**this lab**) | Fully air-gap after mirror | `install-config` + `agent-config` (+ pull-secret / CA) → `openshift-install agent create image` → boot ISO/USB → rendezvous host; no Assisted Service | No Assisted Service VM; fits a small Proxmox lab; reproducible YAML; matches disconnected ICS / registry | Less “wizard” UI; you own DNS, NTP, MACs, root disks, and mirror correctness |

This repository standardizes on **Agent-based** install after an **oc-mirror** registry.

## Agent installer — YAML you generate

Stage **03** writes these under `ocp_install_dir` on the bastion (default `~/lab/ocp`). Backups live in `config-backup/`.

| File | Role | Typical contents |
|------|------|------------------|
| **`install-config.yaml`** | Cluster identity and install policy | `baseDomain`, `metadata.name`, control-plane / worker replicas, `networking` (OVN, machineNetwork), `platform` (`none` for SNO, `baremetal` + API/ingress VIPs for compact3), `pullSecret`, `sshKey`, **`additionalTrustBundle`** (registry CA), **`imageContentSources`** (release → local mirror) |
| **`agent-config.yaml`** | Host-level agent install | `rendezvousIP`, `additionalNTPSources`, per-host `hostname`, NIC **MAC**, **rootDeviceHints**, static IP / DNS / gateway (`networkConfig`) |
| **`imageset-config.yaml`** | Not for the agent ISO — input to **`oc-mirror`** | Platform channel pin, operator catalogs (Virt/LVMS/OSUS), optional guest `additionalImages`, `graph: true` for OSUS |

**Flow:** fill admin vars → generate the three YAML → mirror from `imageset-config.yaml` → embed `install-config` + `agent-config` into the agent ISO → boot nodes → kubeconfig under `auth/`.

Related: [DAY1](docs/deploy/DAY1.md) · [ansible/vars](ansible/vars/) · [mirror/](mirror/).

## Days and stages

| Day | Title | Stages |
|-----|-------|--------|
| **Day 0** | [Design & Architecture](docs/deploy/DAY0.md) | **00** Vars creation |
| **Day 1** | [Deployment & Launch](docs/deploy/DAY1.md) | **01 → 08** |
| **Day 2** | [Operations & Maintenance](docs/deploy/DAY2.md) | **09 · 10** |

```mermaid
flowchart TB
  subgraph day0 [Day 0 — Design and Architecture]
    s00["00 Vars creation"]
  end
  subgraph day1 [Day 1 — Deployment and Launch]
    s01["01 Lab hosts deploy"]
    s02[02 Lab config]
    s03[03 Generate YAML]
    s04["04 Config Bastion for target version"]
    s05["05 Mirror synchronization"]
    s06["06 Agent ISO generation"]
    s07["07 Deploy OCP infra"]
    s08["08 Wait for OCP install"]
    s01 --> s02 --> s03 --> s04 --> s05 --> s06 --> s07 --> s08
  end
  subgraph day2 [Day 2 — Operations and Maintenance]
    s09[09 Day-2 apply]
    s10[10 Update]
    s09 -.-> s10
  end
  s00 --> s01
  s08 --> s09
  s10 --> s03
```

### Day 0 — Vars creation (00)

| Stage | What |
|-------|------|
| **00** | Vars creation — [ansible/vars/](ansible/vars/) `platform.yml` + `change.yml` |

```bash
cd ansible
cp vars/platform.example.yml vars/platform.yml
cp vars/change-install.example.yml vars/change.yml
```

### Day 1 — Deploy (01–08)

| Stage | What |
|-------|------|
| **01** | Lab hosts deploy — Terraform `lab-infra` or BM |
| **02** | Configure dns / registry / bastion |
| **03** | Generate install / imageset YAML |
| **04** | Config Bastion for target version |
| **05** | Mirror synchronization (`oc-mirror`) |
| **06** | Agent ISO generation (install only) |
| **07** | Deploy OCP infra — Terraform `lab-ocp` or BM |
| **08** | Wait for OCP install — [stage-08 md](ansible/playbooks/stage-08-wait-install.md) |

Full commands: [docs/deploy/DAY1.md](docs/deploy/DAY1.md).

### Day 2 — Operate (09–10)

| Stage | What |
|-------|------|
| **09** | Day-2 apply (catalog, OSUS, LVMS/Virt, guest boots) |
| **10** | Upgrade — remirror 03→05→09 + `oc adm upgrade` |

Full commands: [docs/deploy/DAY2.md](docs/deploy/DAY2.md).

## Access

| Role | Access |
|------|--------|
| Mac | Terraform + Ansible |
| Proxmox | `root@192.168.1.147` |
| Bastion | `bernard@192.168.1.144` |
| OCP | `core@172.16.10.100`–`.102` from bastion only |

[proxmox/access.md](proxmox/access.md) · daily power cycle: [lab-power-cycle.md](docs/deploy/lab-power-cycle.md)

## Layout

| Path | Role |
|------|------|
| [ansible/](ansible/README.md) | Stage playbooks + roles |
| [terraform/](terraform/README.md) | VMs |
| [mirror/](mirror/README.md) | ImageSet examples |
| [docs/](docs/README.md) | Architecture + deploy |

## Archive

Removed playbooks/docs: [docs/archive.md](docs/archive.md) → `lab-openshift-airgap-garbage`.
