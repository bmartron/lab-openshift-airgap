# Lab versions

## Active track

| Track | OpenShift version | Use | Config |
|-------|-------------------|-----|--------|
| **GA (live)** | **5.0.1** (`stable-5.0`) | Fresh air-gap SNO / compact3; virt-lvms + OSUS | [ansible/vars/](../../ansible/vars/) — `platform.yml` + `change.yml` |
| Prior pin | **4.22.22** | Historical upgrade-from / reference docs | [openshift/4.22-ga/](../../openshift/4.22-ga/) · [mirror/](../../mirror/) |

Pin lives in **`ansible/vars/change.yml`** (`ocp_platform_version`). Check z-streams on [console.redhat.com](https://console.redhat.com/openshift/downloads) / [5-stable](https://openshift-release.apps.ci.l2s4.p1.openshiftapps.com/releasestream/5-stable).

## Stack alignment

Last review: **Proxmox VE 9.2** + **OCP 5.0.1** (stage pipeline retest, Dec 2026).

| Component | Version / choice | Where defined |
|-----------|------------------|---------------|
| Proxmox | **9.2.x** | NUC host |
| Terraform | ≥ 1.5 | Mac |
| Proxmox provider | **[bpg/proxmox](https://registry.terraform.io/providers/bpg/proxmox) ~> 0.85** | [terraform/lab-infra/versions.tf](../../terraform/lab-infra/versions.tf) · [lab-ocp](../../terraform/lab-ocp/versions.tf) |
| API token | `root@pam!terraform`, privilege separation off (lab) | Proxmox UI |
| Registry VM | virtio0 32G + virtio1 120G on `nfs_vm`, clone `rhel10-nfs` | Terraform + [proxmox/rhel-cloudinit-template.md](../../proxmox/rhel-cloudinit-template.md) |
| Registry data | `/opt/registry` on **virtio1** (`/dev/vdb`) | Ansible `registry_data_device` |
| Admin pipeline | Days **0→2** (stages **00** · **01→08** · **09·10**) | [../deploy/DAY0.md](../deploy/DAY0.md) · [DAY1](../deploy/DAY1.md) · [DAY2](../deploy/DAY2.md) |

### OpenShift GA (current lab)

| Item | Value |
|------|-------|
| Release | **5.0.1** (platform single-pin; Virt/LVMS/OSUS by channel) |
| Channel | `stable-5.0` |
| Operator index | `redhat-operator-index:v5.0` |
| LVMS channel | `stable-5.0` (`defaultChannel` in ImageSet) |
| ImageSet example | [imageset-config-5.0.1-virt-lvms.yaml.example](../../mirror/imageset-config-5.0.1-virt-lvms.yaml.example) |
| Mirror namespace | `ocp4-422` (historical name — [backlog](../deploy/backlog.md)) |
| Install dir (bastion) | `~/lab/ocp` (`ocp_install_dir` = `bastion_lab_dir` / `ocp_cluster_name`) |
| SNO IP | `172.16.10.100` |
| Bastion binaries | `oc`, `openshift-install` (stage **04**); **`oc-mirror`** optional — lab uses patched `~/lab/bin/oc-mirror-2.1.0-patches` |
| Mirror auth | `--authfile ~/lab/pull-secret-oc-mirror.txt` |

### Do not use (obsolete)

| Obsolete | Use instead |
|----------|-------------|
| `oc mirror -c ...` | `oc-mirror -c ...` (or patched binary under `~/lab/bin/`) |
| `--src-pull-secret` | `--authfile …` |
| Hard-coded install dir `~/lab/4.22-ga` | `~/lab/<cluster>` via `ocp_install_dir` |
| Provider **telmate/proxmox** | **bpg/proxmox** (`~> 0.85`) — Telmate state is not compatible |
| Telmate `disk { type = "scsi" }` | BPG `disk { interface = "virtio0" }` / `virtio1` |

### Files to version

| File | Commit? |
|------|---------|
| `terraform/lab-infra/.terraform.lock.hcl` | **Yes** |
| `terraform/lab-ocp/.terraform.lock.hcl` | **Yes** |
| `terraform/lab-infra/terraform.tfvars` | **No** |
| `terraform/lab-ocp/terraform.tfvars` | **No** |
| `ansible/vars/platform.yml` / `change.yml` | **No** (local pins) |
| `versions.env` | **No** |

## Infra VM OS

| VM | OS |
|----|-----|
| dns / registry / bastion | **RHEL 10.x** |
| OpenShift node | **RHCOS** (from the OCP release) |

## Binaries (bastion)

Prefer **stage 04** (`stage-04-bastion.yml`) with `ocp_platform_version` from `change.yml`. Manual pin example for **5.0.1**:

```bash
export OCP_RELEASE=5.0.1
# Mac or bastion with outbound access:
curl -O https://mirror.openshift.com/pub/openshift-v4/x86_64/clients/ocp/${OCP_RELEASE}/openshift-client-linux.tar.gz
curl -O https://mirror.openshift.com/pub/openshift-v4/x86_64/clients/ocp/${OCP_RELEASE}/openshift-install-linux.tar.gz
# oc-mirror.tar.gz may 404 on 5.x — use patched binary or skip (bastion_install_oc_mirror=false)
```

## Mirror

| Track | Registry path | Disk |
|-------|---------------|------|
| GA **5.0.1** (virt-lvms + OSUS) | `registry.lab.local:5000/ocp4-422` | ≥ 120 GiB |

## Cluster DNS

| Cluster | Base domain | API | Node |
|---------|-------------|-----|------|
| Lab | `ocp.lab.local` | `api.ocp.lab.local` | `172.16.10.100` |

## Updating versions

1. Edit `ansible/vars/change.yml` (and [change-*.example.yml](../../ansible/vars/) if the default pin moves)
2. Optionally align [versions.env.example](../../versions.env.example)
3. Update ImageSet examples under `mirror/`
4. Remirror — [DAY1](../deploy/DAY1.md) stages **02 → 04**, then [DAY2](../deploy/DAY2.md)
5. Note in [../CHANGELOG.md](../CHANGELOG.md)

Fresh install: [DAY0](../deploy/DAY0.md) → [DAY1](../deploy/DAY1.md) → [DAY2](../deploy/DAY2.md). Upgrade: [DAY2.md#upgrade](../deploy/DAY2.md#upgrade).
