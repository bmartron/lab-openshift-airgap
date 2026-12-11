# Day 1 — Deployment & Launch

Bring up lab hosts, generate configs, mirror, agent ISO, OCP infra, wait until Ready.

**Stages in this day:** **01 → 08**.

```mermaid
flowchart TB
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
```

Prerequisite: [DAY0.md](DAY0.md) vars in place. Access: [../../proxmox/access.md](../../proxmox/access.md).

## Stages (Day 1)

| Stage | Playbook / action | When |
|-------|-------------------|------|
| **01** Lab hosts deploy | [stage-01-lab-hosts.md](../../ansible/playbooks/stage-01-lab-hosts.md) — Terraform `lab-infra` or BM | First build / rebuild hosts |
| **02** Lab config | `stage-02-lab-infra.yml` | After hosts exist |
| **03** Generate YAML | `stage-03-generate-config.yml` | Always before mirror |
| **04** Config Bastion for target version | `stage-04-bastion.yml` | Clients / packages for pinned OCP version |
| **05** Mirror synchronization | `stage-05-mirror.yml` then `oc-mirror` on bastion | Always |
| **06** Agent ISO generation | `stage-06-agent-iso.yml` | Install / reinstall only |
| **07** Deploy OCP infra | [stage-07-ocp-infra.md](../../ansible/playbooks/stage-07-ocp-infra.md) — Terraform `lab-ocp` or BM | Install |
| **08** Wait for OCP install | [stage-08-wait-install.md](../../ansible/playbooks/stage-08-wait-install.md) — Ansible **or** manual `wait-for` | Install |

## Commands (Day 1)

### 01 — Lab hosts deploy

```bash
# Mac — Proxmox lab default (or BM — see stage-01-lab-hosts.md)
cd /Users/bmartron/Documents/Cursor/Projet-Airgap-deploy/terraform/lab-infra
terraform apply -auto-approve
```

### 02 — Lab config

```bash
# Mac
cd /Users/bmartron/Documents/Cursor/Projet-Airgap-deploy/ansible
ansible-playbook playbooks/stage-02-lab-infra.yml --ask-become-pass
```

### 03 — Generate YAML

```bash
cd /Users/bmartron/Documents/Cursor/Projet-Airgap-deploy/ansible
ansible-playbook playbooks/stage-03-generate-config.yml \
  -e @vars/platform.yml -e @vars/change.yml --ask-become-pass
```

### 04 — Config Bastion for target version

```bash
ansible-playbook playbooks/stage-04-bastion.yml \
  -e @vars/platform.yml -e @vars/change.yml \
  -e bastion_install_oc_mirror=false --ask-become-pass
```

(`bastion_install_oc_mirror=false` when using a patched `~/lab/bin/oc-mirror-*`.)

### 05 — Mirror synchronization

```bash
# Mac — print command
ansible-playbook playbooks/stage-05-mirror.yml \
  -e @vars/platform.yml -e @vars/change.yml

# Bastion — bernard@192.168.1.144 (prefer patched binary if present)
cd ~/lab/ocp
~/lab/bin/oc-mirror-2.1.0-patches -c imageset-config.yaml \
  --workspace file://$PWD/workspace \
  docker://registry.lab.local:5000/ocp4-422 \
  --authfile ~/lab/pull-secret-oc-mirror.txt --v2
```

### 06 — Agent ISO generation

```bash
ansible-playbook playbooks/stage-06-agent-iso.yml \
  -e @vars/platform.yml -e @vars/change.yml \
  -e ocp_agent_generate_iso=true -e ocp_push_iso_to_proxmox=true \
  --ask-become-pass
```

### 07 — Deploy OCP infra

```bash
# Mac (or BM — see stage-07-ocp-infra.md)
cd /Users/bmartron/Documents/Cursor/Projet-Airgap-deploy/terraform/lab-ocp
terraform apply -auto-approve
```

### 08 — Wait for OCP install

Ansible (A) or live on bastion (B) — [stage-08-wait-install.md](../../ansible/playbooks/stage-08-wait-install.md).

```bash
# A — Mac
cd /Users/bmartron/Documents/Cursor/Projet-Airgap-deploy/ansible
ansible-playbook playbooks/stage-08-wait-install.yml \
  -e @vars/platform.yml -e @vars/change.yml
# live log: ssh bernard@192.168.1.144 'tail -f ~/lab/ocp/wait-for-install.log'
```

After reinstall, on bastion: `ssh-keygen -R 172.16.10.100` before `ssh core@…`.

Next: [DAY2.md](DAY2.md) — Operations & Maintenance (stages **09** / **10**).
