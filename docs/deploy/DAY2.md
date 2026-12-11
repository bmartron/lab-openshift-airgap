# Day 2 — Operations & Maintenance

Post-install: disconnected catalog, OSUS, LVMS / Virt, guest boots, later upgrades.

**Stages in this day:** **09** (apply) · **10** (update).

Prerequisite: cluster Ready from [DAY1.md](DAY1.md).  
`KUBECONFIG=~/lab/ocp/auth/kubeconfig` on bastion (`ocp_install_dir`). Access: [../../proxmox/access.md](../../proxmox/access.md).

### Day 2 — apply (after install)

```mermaid
flowchart TB
  subgraph day2Apply [Day 2 — apply]
    s09[09 Day-2 apply]
    storage["Storage (LVMS or ODF)"]
    virt[OpenShift Virtualization]
    boots["Guest boots (needs storage)"]
    other[Other operators]
    s09 --> storage --> virt --> boots
    s09 --> other
  end
```

### Day 2 — update (months later)

Skip ISO / OCP infra (**06–08**). Remirror then re-apply day-2, then `oc adm upgrade`.

```mermaid
flowchart TB
  subgraph day2Update [Day 2 — update]
    chg[New change.yml]
    s03[03 Generate YAML]
    s04["04 Config Bastion for target version"]
    s05["05 Mirror synchronization"]
    s09u[09 Day-2 apply]
    upg[oc adm upgrade]
    chg --> s03 --> s04 --> s05 --> s09u --> upg
  end
```

---

## Stages (Day 2)

| Stage | Playbook / action | When |
|-------|-------------------|------|
| **09** Day-2 apply | `stage-09-day2-apply.yml` | After Ready (+ after remirror on upgrade) |
| **10** Update | New `change.yml` → stages **03→04→05→09**, then [upgrade](#upgrade) below | Months later — skip 06–08 |

---

## Stage 09 — Day-2 apply

### Commands

```bash
# Mac — catalog, IDMS/ITMS, registry CA, OSUS (per change.yml flags)
cd /Users/bmartron/Documents/Cursor/Projet-Airgap-deploy/ansible
ansible-playbook playbooks/stage-09-day2-apply.yml \
  -e @vars/platform.yml -e @vars/change.yml

# Optional LVMS Subscription:
#   -e ocp_day2_install_lvms=true
```

Sanity on bastion:

```bash
export KUBECONFIG=~/lab/ocp/auth/kubeconfig
oc get clusterversion
oc get catalogsource -A
oc get co
```

---

<a id="lvms-virt"></a>

## Storage and Virtualization

Install **storage first**, then **OpenShift Virtualization**, then guest boots. UI path: **Operators → Operator Hub** (`lvms-operator`, `kubevirt-hyperconverged`).

### Prerequisites

| Component | Detail |
|-----------|--------|
| Day-2 catalog | Stage **09** done (IDMS/ITMS + CatalogSource) |
| Mirror | **virt-lvms** profile — [../../mirror/](../../mirror/) (e.g. `imageset-config-5.0.1-virt-lvms.yaml.example`) |
| Cluster resources | Under `~/lab/ocp/workspace/working-dir/cluster-resources/` |
| OCP disks (LVMS lab) | Terraform `lvms_disk_gb = 100` — virtio0 = OS, **virtio1 → `/dev/vdb`** ([terraform/lab-ocp](../../terraform/lab-ocp/)) |
| Agent root disk | `rootDeviceHints` `/dev/disk/by-path/pci-0000:06:0a.0` → `vda` (not `vdb`) |
| Nested virt | CPU **host** on OCP VMs — [../../proxmox/network.md](../../proxmox/network.md) |

### Storage

| Option | What it is | Pros | Cons | This lab |
|--------|------------|------|------|----------|
| **LVMS** (LVM Storage) | Local LVM thin pools on node disks → StorageClass (e.g. `lvms-vg1`) | Light; fits SNO / compact; uses a dedicated empty disk; good for Virt PVCs | Local to the node (no shared multi-AZ); capacity = disk size | **Default** — mirrored + documented below |
| **ODF** (OpenShift Data Foundation) | Ceph-based shared / resilient storage | Shared RBD/CephFS; replication; closer to production patterns | Heavy (CPU/RAM/disks); must remirror ODF operators + images; overkill for a NUC lab | Optional elsewhere — not in the default ImageSet |
| **HostPathProvisioner (HPP)** | Directory on the node filesystem as PV backend | Very simple for tiny demos | No HA; data tied to one node; not in lab ImageSet → air-gap installs often fail | **Not used** |

#### Disk layout (LVMS)

On the node (`core@` from bastion):

```bash
lsblk -d -o NAME,SIZE
ls -l /dev/disk/by-path/
# pci-0000:06:0a.0 → ../../vda  (install)
# pci-0000:06:0b.0 → ../../vdb  (LVMS, empty until LVMCluster)
```

#### Install LVMS (lab path)

1. Install **`lvms-operator`** (Operator Hub, or `-e ocp_day2_install_lvms=true`) — channel from `change.yml` (e.g. `stable-5.0`). Wait CSV **Succeeded**.
2. Create **LVMCluster** (e.g. name **`lvms`**) on **`/dev/vdb`**. The Subscription playbook does **not** create this CR.
3. Typical StorageClass: **`lvms-vg1`**.

```bash
oc get csv -n openshift-storage
oc get lvmcluster -A
oc get sc lvms-vg1
```

### OpenShift Virtualization

After storage has capacity (`lvms-vg1` Bound / free space):

4. Install **`kubevirt-hyperconverged`** from Operator Hub until the HyperConverged CR is Ready.

```bash
oc get hyperconverged -n openshift-cnv
```

### Guest OS boot sources (templates)

Mirroring `additionalImages` is **not** enough — default boot sources still pull Red Hat/Quay. Re-run stage **09** with guest boots **after** Virt + LVMS capacity:

```bash
# Mac
cd /Users/bmartron/Documents/Cursor/Projet-Airgap-deploy/ansible
ansible-playbook playbooks/stage-09-day2-apply.yml \
  -e @vars/platform.yml -e @vars/change.yml \
  -e ocp_day2_guest_boots=true --tags guest_boots
```

Prerequisite: `ocp_mirror_guest_images: true` + remirror — [../../mirror/README.md](../../mirror/README.md).

Confirm registry paths, then imports:

```bash
curl -s --cacert ~/lab/ca.crt https://registry.lab.local:5000/v2/_catalog \
  | tr ',' '\n' | grep -iE 'rhel-guest|centos-stream|containerdisks'

export KUBECONFIG=~/lab/ocp/auth/kubeconfig
oc get dataimportcron -n openshift-virtualization-os-images \
  -o custom-columns=NAME:.metadata.name,SOURCE:.spec.template.spec.source.registry.url
oc get pvc,dv -n openshift-virtualization-os-images
oc get datasource -n openshift-virtualization-os-images
```

Console: **Virtualization → Bootable volumes**, project **`openshift-virtualization-os-images`** or All Projects.

### Guest ISO upload (`virtctl`)

CDI needs IDMS for `registry.redhat.io/container-native-virtualization` → lab mirror. Install `virtctl` matching `oc get kubevirt kubevirt -n openshift-cnv -o jsonpath='{.status.observedKubeVirtVersion}'` (not the broken mirror.openshift.com virtctl URL).

```bash
virtctl image-upload pvc rhel-dvd \
  --size=15Gi --storage-class=lvms-vg1 \
  --image-path=$HOME/lab/isos/file.iso \
  --insecure --access-mode=ReadWriteOnce --force-bind --namespace=default
```

Large ISO OOM: patch HyperConverged `spec.storage.workloadResourceRequirements` (limits memory ≥ 4Gi).  
Mac console tunnel: [../../proxmox/access.md](../../proxmox/access.md).

---

<a id="upgrade"></a>

## Stage 10 — Air-gap upgrade

```mermaid
flowchart LR
  chg[change.yml] --> s03[03] --> s04[04] --> s05[05] --> s09[09] --> upg[oc adm upgrade]
```

Keep `platform.yml`. New `change.yml` from `change-upgrade-platform.example.yml` with target version.  
Skip ISO / OCP infra (06–08). Remirror path: **03 → 04 → 05 → 09**, then the steps below.

Pins: [../architecture/versions.md](../architecture/versions.md) · [../../mirror/README.md](../../mirror/README.md).

### Placeholders

| Variable | Meaning | Example |
|----------|---------|---------|
| `$FROM` / `$TO` | Before / after platform version | `4.22.z` → `5.0.y` |
| `$FROM_CHANNEL` / `$TO_CHANNEL` | ClusterVersion channels | `stable-4.22` → `stable-5.0` |
| `$MIRROR_NS` | Registry path prefix | `ocp4-422` |
| `$INSTALL_DIR` | Bastion install root | `~/lab/ocp` |
| `$REGISTRY` | Mirror | `registry.lab.local:5000` |
| `$FROM_CATALOG` / `$TO_CATALOG` | CatalogSource names | `cs-…-v4-22` → `cs-…-v5-0` |
| `$LVMS_TO_CH` / `$VIRT_CH` / `$OSUS_CH` | Subscription channels | `stable-5.0` / `stable` / `v1` |

```bash
export KUBECONFIG=$INSTALL_DIR/auth/kubeconfig
oc get clusterversion
oc adm upgrade
ls $INSTALL_DIR/workspace/working-dir/cluster-resources/
```

**Rules:** never put `$FROM_CHANNEL` and `$TO_CHANNEL` in the **same** ImageSet; keep `$MIRROR_NS` for in-place upgrade.

### 1. Mirror the target

```bash
# After stages 03–05 with upgrade change.yml
cd $INSTALL_DIR
oc-mirror -c imageset-config.yaml \
  --workspace file://$INSTALL_DIR/workspace \
  docker://$REGISTRY/$MIRROR_NS \
  --authfile ~/lab/pull-secret-oc-mirror.txt --v2
```

### 2. Refresh mirror resources

```bash
CR=$INSTALL_DIR/workspace/working-dir/cluster-resources
oc apply -f $CR/idms-oc-mirror.yaml
oc apply -f $CR/itms-oc-mirror.yaml
oc apply -n openshift-update-service -f $CR/updateService.yaml
oc apply -f $CR/signature-configmap.json   # prefer JSON for oc-mirror v2
```

Signature / CVO issues: re-check ConfigMap digest for `$TO`; last resort `oc adm upgrade --to-image=… --allow-explicit-upgrade --force`.

### 3. Channel + platform upgrade

```bash
oc adm upgrade channel $TO_CHANNEL
oc adm upgrade
oc adm upgrade --to=$TO
watch -n 30 'oc adm upgrade; echo; oc get clusterversion; echo; oc get nodes; echo; oc get co'
```

### 4. Target catalog + Subscriptions

```bash
ls $CR/cs-*.yaml $CR/cc-*.yaml
oc apply -f $CR/cs-<target-index>.yaml
# patch LVMS / Virt / OSUS Subs to $TO_CATALOG (+ channels)
```

### 5. Optional cleanup

```bash
oc delete catalogsource $FROM_CATALOG -n openshift-marketplace
```

Only after every Subscription uses `$TO_CATALOG`.

### Z-stream only (same major)

Mirror new z-stream → refresh IDMS/ITMS/signatures → `oc adm upgrade --to=$TO` without channel change (unless moving to fast/candidate).

### Done when

- `oc get clusterversion` → **`$TO`**, Available  
- OSUS path still works (`oc adm upgrade`)  
- CatalogSource **`$TO_CATALOG`** Ready; CSVs Succeeded; HCO Available if Virt installed  

---

## Related

| Doc | Role |
|-----|------|
| [lab-power-cycle.md](lab-power-cycle.md) | Daily stop / start |
| [../architecture/versions.md](../architecture/versions.md) | Pins |
| [backlog.md](backlog.md) | Deferred work |
| [DAY0.md](DAY0.md) · [DAY1.md](DAY1.md) | Earlier days |
