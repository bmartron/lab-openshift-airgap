# OpenShift Lab on Proxmox (air-gap)

## What this project is

A **personal air-gap OpenShift lab** on Proxmox: isolated L2 (`vmbr1`), local registry, DNS/NTP, bastion, then SNO or compact-3 OpenShift with optional LVMS / Virtualization.

**What we automate**

- Lab infra (dns / registry / bastion) and OCP nodes via Terraform + Ansible stages
- Disconnected **mirror** (`oc-mirror` → `registry.lab.local:5000/…`)
- **Agent-based** install (configs → agent ISO → boot → `wait-for install-complete`)
- Day-2 air-gap (catalog, OSUS, LVMS/Virt, guest boots) and later platform upgrades

Operate by **Days** (00 → 10): edit `platform.yml` + `change.yml`, then one stage at a time — [DAY0](docs/deploy/DAY0.md) · [DAY1](docs/deploy/DAY1.md) · [DAY2](docs/deploy/DAY2.md).

## OpenShift install methods (overview)

Aligned with Red Hat’s [installation process](https://docs.redhat.com/en/documentation/red_hat_openshift/4.22/plan-installation_process) (four methods). Assisted can run **connected** or **disconnected** (same method, different network).

| Method | How it works | Pros | Cons |
|--------|--------------|------|------|
| **Assisted Installer** | Configure via UI or API (SaaS [console.redhat.com](https://console.redhat.com) or on-prem Assisted Service). Download a **discovery ISO**, boot hosts; an agent provisions the cluster. No `openshift-install` binary for this flow. **Connected:** pulls from Red Hat / quay. **Disconnected:** on-prem Assisted Service + mirrored content. | Guided UX; RH often prefers it when reachable; works offline once Assisted Service + mirrors exist | Connected needs Internet; disconnected needs running/maintaining Assisted Service — heavier than Agent for a small lab |
| **Agent-based Installer** (**this lab**) | Download the Agent-based Installer, set `install-config` + `agent-config` (+ pull-secret / CA), generate a discovery/agent image, boot hosts. The agent talks to the installer and provisions nodes. **Ideal for disconnected / air-gap** after `oc-mirror`. | No Assisted Service VM; no separate bootstrap provisioner machine; reproducible YAML; fits this Proxmox air-gap lab | Less wizard UI; you own DNS, NTP, MACs, disks, and mirror correctness |
| **Installer-provisioned infrastructure (IPI)** | `openshift-install` acts as a wizard and **provisions** networking / machines / OS where the platform allows (cloud, some virtual). Bare metal still needs you to supply much of the infra. | Less manual infra when the platform supports it | Not the model for this isolated Proxmox bare-metal-style lab |
| **User-provisioned infrastructure (UPI)** | You provision all infra (machines, LB, DNS, storage); the install program only generates assets you apply. | Full control of every resource | You operate bootstrap + infra yourself; more ops than Agent for this lab |

Red Hat guidance in short: prefer **Assisted** when you can; prefer **Agent-based** for **disconnected** environments (avoids a provisioner/bootstrap VM). This repository standardizes on **Agent-based** after an **oc-mirror** registry.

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
