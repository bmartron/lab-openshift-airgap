# Day 0 — Design (official Red Hat)

**Official meaning:** *figure out what resources and requirements are needed before anything runs*  
([Red Hat — Day 0 / Day 1 / Day 2](https://www.redhat.com/en/blog/how-does-red-hat-support-day-2-operations))

In this lab: decide topology and versions, prepare Proxmox/storage/templates and local secrets. **No OpenShift cluster yet.**

Next: [DAY1.md](DAY1.md) (Deployment) · Tips: [../faq/README.md](../faq/README.md) · Architecture: [../architecture/architecture.md](../architecture/architecture.md)

---

## Design decisions

| Decision | Lab default | Reference |
|----------|-------------|-----------|
| Topology | **sno** (`platform: none`) or **compact3** (baremetal + VIP `.50`/`.49`) | [../architecture/architecture.md](../architecture/architecture.md) |
| OpenShift version | **4.22.22** (V5 gateway **5.0.2**) | [../architecture/versions.md](../architecture/versions.md) |
| Network | `vmbr1` / `172.16.10.0/24` | [../architecture/network.md](../architecture/network.md) |
| Bastion dual-NIC | LAN `.144` + lab `.10` | [../architecture/bastion.md](../architecture/bastion.md) |
| Mirror profile | `virt-lvms` (if Virt + guests) | [../../mirror/README.md](../../mirror/README.md) |
| OCP disks | OS 120G + LVMS 100G | Terraform `lvms_disk_gb = 100` |

---

## Checklist — prepare the platform

### 1. Proxmox network and storage

- [ ] Bridge **`vmbr1`** — [../../proxmox/network.md](../../proxmox/network.md)
- [ ] Storage: `nfs_vm` + `nfs_iso` (NAS) for dns, bastion, registry, and ISOs; **`local-lvm`** for OCP (NFS is too slow for etcd — [why](../architecture/architecture.md#why-not-nas-nfs)) · [../../terraform/README.md](../../terraform/README.md)
- [ ] Snippets enabled on `local`

```bash
# Proxmox root@192.168.1.147
pvesm status
```

### 2. RHEL cloud-init templates

- [ ] `rhel10-nfs` (dns, bastion, registry) · `rhel10-tpl` stays on `local-lvm` as the SSD template source  
  [../../proxmox/rhel-cloudinit-template.md](../../proxmox/rhel-cloudinit-template.md)

### 3. Local config and secrets (Mac)

```bash
cd /Users/bmartron/Documents/Cursor/Projet-Airgap-deploy
cp versions.env.example versions.env
cp ansible/inventory/hosts.yml.example ansible/inventory/hosts.yml
cp ansible/inventory/group_vars/all.yml.example ansible/inventory/group_vars/all.yml
cp terraform/lab-infra/terraform.tfvars.example terraform/lab-infra/terraform.tfvars
cp terraform/lab-ocp/terraform.tfvars.compact3.example terraform/lab-ocp/terraform.tfvars
# pull-secret → ansible/files/pull-secret.txt
```

Set Proxmox token, `ssh_public_key_file`, `ocp_topology`, **`lvms_disk_gb = 100`**.

### 4. SSH to Proxmox (Mac)

```bash
ssh-add --apple-use-keychain ~/.ssh/id_ed25519
ssh-copy-id root@192.168.1.147
```

### 5. Registry image tar (once, Mac with Internet)

```bash
podman pull --platform linux/amd64 docker.io/library/registry:2
podman save -o ~/Downloads/registry2-amd64.tar docker.io/library/registry:2
# Point registry_image_tar in ansible inventory/group_vars/all.yml
```

---

## Watch helpers (Day 1 / Day 2 — bastion)

No cluster yet on Day 0. After install produces `~/lab/4.22-ga/auth/kubeconfig` on the bastion (`bernard@192.168.1.144`), use these to follow progress:

```bash
export KUBECONFIG=~/lab/4.22-ga/auth/kubeconfig

# Platform install or upgrade (ClusterVersion + all ClusterOperators)
watch -n 5 'oc get clusterversion; echo; oc get co'

# OLM operators only (CSV — not the full platform set)
watch -n 5 'oc get csv -A'
```

Also referenced in [DAY1.md](DAY1.md) § wait/Ready and [DAY2.md](DAY2.md) § upgrade · major air-gap path: [upgrade-airgap.md](upgrade-airgap.md).

---

## Done when

- Design choices recorded (topology, versions, mirror profile)
- Proxmox + templates ready
- Local secrets/config present (gitignored)
- Passwordless SSH to `root@192.168.1.147`

→ [DAY1.md](DAY1.md) — Deployment
