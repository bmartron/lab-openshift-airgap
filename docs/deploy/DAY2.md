# Day 2 — Operations (official Red Hat)

**Official meaning:** *maintenance / operations — keep the software healthy after install*  
([Red Hat blog](https://www.redhat.com/en/blog/how-does-red-hat-support-day-2-operations) · [OCP Day 2 operations](https://docs.redhat.com/en/documentation/openshift_container_platform/4.22/html/postinstallation_configuration/day-2-operations-for-openshift-container-platform-clusters))

In this lab: disconnected catalog, OSUS/updates, LVMS, Virtualization, guest boot sources, daily care.

Prereq: cluster **Ready** ([DAY1.md](DAY1.md)) · Tips: [../faq/README.md](../faq/README.md) · Virt detail: [openshift-virt-lab.md](openshift-virt-lab.md)

**Hosts:** Mac = Ansible playbooks · Bastion `bernard@192.168.1.144` = all `oc` / `export KUBECONFIG` — [../../proxmox/access.md](../../proxmox/access.md)

---

## Order

```text
Catalog + OSUS (day-2 playbook)
    → LVMS Subscription → LVMCluster (/dev/vdb) → lvms-vg1
    → OpenShift Virtualization (HCO Ready)
    → Guest boots playbook → Catalog / Bootable volumes
    → Optional: oc adm upgrade (z-stream or major — see below)
```

Major / cross-channel air-gap upgrades (mirror `$TO`, signatures, channel, catalog, operator Subs): **[upgrade-airgap.md](upgrade-airgap.md)**.

---

## Checklist — postinstallation

### 1. Catalog + OSUS (Mac)

Apply layer (discovers `cs-*.yaml` from the oc-mirror workspace — works for v4-22 / v5-0 / …).  
Lifecycle: [ansible-lifecycle.md](ansible-lifecycle.md).

```bash
cd /Users/bmartron/Documents/Cursor/Projet-Airgap-deploy/ansible
ansible-playbook playbooks/bastion-ocp-day2.yml -e ocp_platform_version=5.0.1
```

### 2. Verify catalog (bastion)

```bash
export KUBECONFIG=~/lab/4.22-ga/auth/kubeconfig
oc get packagemanifest -n openshift-marketplace | grep -iE 'lvms|kubevirt|cincinnati'
```

### 3. LVMS

**Mac** — Subscription (or install from OperatorHub in the console):

```bash
cd /Users/bmartron/Documents/Cursor/Projet-Airgap-deploy/ansible
ansible-playbook playbooks/bastion-ocp-day2.yml -e ocp_day2_install_lvms=true --tags lvms
```

Then create **LVMCluster** on `/dev/vdb` (console or YAML — Subscription alone does not create it).

**Bastion** — verify:

```bash
export KUBECONFIG=~/lab/4.22-ga/auth/kubeconfig
oc get csv -n openshift-storage
oc get lvmcluster -A && oc get sc lvms-vg1
```

### 4. Virtualization

**Console** — install `kubevirt-hyperconverged` from the local catalog → wait until HCO is Ready.

**Bastion** — verify:

```bash
export KUBECONFIG=~/lab/4.22-ga/auth/kubeconfig
oc get csv -n openshift-cnv
oc get hyperconverged -n openshift-cnv
```

### 5. Guest boot sources (Mac)

```bash
cd /Users/bmartron/Documents/Cursor/Projet-Airgap-deploy/ansible
ansible-playbook playbooks/bastion-ocp-day2.yml \
  -e ocp_day2_guest_boots=true --tags guest_boots
```

### 6. Confirm imports (bastion)

```bash
export KUBECONFIG=~/lab/4.22-ga/auth/kubeconfig
oc get dv,pvc,datasource -n openshift-virtualization-os-images
```

Console: **Bootable volumes** → project **`openshift-virtualization-os-images`** or **All Projects**.

### 7. Optional — upgrade (bastion)

**Same major (z-stream)** — OSUS already configured; remirror the target pin if needed, then:

```bash
export KUBECONFIG=~/lab/4.22-ga/auth/kubeconfig
oc adm upgrade
oc adm upgrade --to=<TARGET_VERSION>
```

**Major or channel change (e.g. 4.y → 5.y)** — full disconnected sequence (second ImageSet, signatures, `$TO_CHANNEL`, CatalogSource, Subscription retarget): **[upgrade-airgap.md](upgrade-airgap.md)**.

Watch progress (second shell) — platform operators vs OLM CSVs:

```bash
export KUBECONFIG=~/lab/4.22-ga/auth/kubeconfig

# ClusterVersion + all ClusterOperators (platform upgrade)
watch -n 5 'oc get clusterversion; echo; oc get co'

# OLM operators only (LVMS / Virt / OSUS CSV phases)
watch -n 5 'oc get csv -A'
```

Same helpers are listed in [DAY0.md](DAY0.md) and used during install wait in [DAY1.md](DAY1.md).

### 8. Daily ops

Power cycle order: [lab-power-cycle.md](lab-power-cycle.md)

---

## Done when

- `lvms-vg1` has capacity · HCO Ready  
- DataSources `rhel9` / `rhel10` / `centos-stream9` Ready  
- Golden images visible with the correct console project filter
