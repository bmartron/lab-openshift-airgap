# Mirror OpenShift images (air-gap)

**Prerequisite:** Terraform + `lab-infra.yml` + **`bastion-ocp-install.yml`** already done.  
That playbook deploys `~/lab/4.22-ga/imageset-config.yaml`, CA trust, `oc-mirror`, and `~/lab/pull-secret-oc-mirror.txt`.

## Choose the imageset (before oc-mirror)

Selection is done with Ansible — **not** by editing the file by hand on the bastion.

1. **Mac** — set `ocp_imageset_profile` in `ansible/inventory/group_vars/all.yml` (see table below).
2. Re-run the playbook so `~/lab/4.22-ga/imageset-config.yaml` is regenerated:

```bash
cd /Users/bmartron/Documents/Cursor/Projet-Airgap-deploy/ansible
ansible-playbook playbooks/bastion-ocp-install.yml
```

3. Then run `oc-mirror` on the bastion (next section).

Default in role defaults: **`virt-lvms`**.

### Imageset profiles (GA 4.22 → namespace `ocp4-422`)

| Example / profile | Contents |
|-------------------|----------|
| [imageset-config-4.22-virt-lvms.yaml.example](imageset-config-4.22-virt-lvms.yaml.example) (`ocp_imageset_profile: virt-lvms`) | **4.22.22** + Virt/LVMS/OSUS **by channel** (no CSV pin) + guest disks (**lab default**) |
| [imageset-config-5.0-virt-lvms.yaml.example](imageset-config-5.0-virt-lvms.yaml.example) (manual) | **5.0.2** + Virt/LVMS/OSUS **by channel** + guest disks |
| [imageset-config-5.0.1-virt-lvms.yaml.example](imageset-config-5.0.1-virt-lvms.yaml.example) (manual) | **5.0.1** pin — same shape; use for a specific `$TO` test |

After mirroring a newer major, follow the generic upgrade checklist: [docs/deploy/upgrade-airgap.md](../docs/deploy/upgrade-airgap.md).  
Fresh install of that major: regenerate the agent ISO so `imageContentSources` includes the matching `ocp-vN.0-art-dev` (Ansible `ocp_ics_release_sources`) — [docs/deploy/ansible-ocp-install.md](../docs/deploy/ansible-ocp-install.md).

### Guest OS images (Virt VM tests)

Do **not** mirror full DVD ISOs with oc-mirror. Use **guest container disks** (`additionalImages`) — typically a few GiB each:

| Image | Role |
|-------|------|
| `registry.redhat.io/rhel9/rhel-guest-image:latest` | RHEL 9 cloud/guest |
| `registry.redhat.io/rhel10/rhel-guest-image:latest` | RHEL 10 cloud/guest |
| `quay.io/containerdisks/centos-stream:9` | CentOS Stream 9 |

Ansible (`ocp_mirror_guest_images: true` in `all.yml`) appends `ocp_guest_images` to the generated imageset. Quay public images may not need RH auth; RHEL guest images need the pull-secret.

Plan registry free space: existing Virt/LVMS/OSUS plus roughly **~5–15 GiB** for these three (varies by tag).

**Not automatic in Virt:** images land in the registry only. Default boot sources still pull from Red Hat/Quay — patch HyperConverged (API `v1beta1` on 4.22) so the catalog gets PVC boot sources — [docs/deploy/openshift-virt-lab.md](../docs/deploy/openshift-virt-lab.md) § Guest OS boot sources · Day-2 §6 in [openshift/4.22-ga/README.md](../openshift/4.22-ga/README.md).

### Single-pin vs upgrade span

**Lab default:** one platform version (`4.22.22`) + operators **channel-only** (no `minVersion`/`maxVersion` — avoids broken pruned catalogs). Optional operator pins via `ocp_virt_operator_version` / `ocp_lvms_operator_version` in `all.yml`.

Optional upgrade-lab span (min≠max) needs `shortestPath: true` so oc-mirror pulls endpoints, not every z-stream:

```yaml
# ansible/inventory/group_vars/all.yml — optional span example
ocp_platform_version: "4.22.0"
ocp_platform_min_version: "4.22.0"
ocp_platform_max_version: "4.22.22"
ocp_mirror_shortest_path: true          # REQUIRED when min≠max
```

Without `shortestPath`, a wide span can pull thousands of images.

Operators have **no** `shortestPath`. Prefer `minVersion == maxVersion`. Use **one** package entry (oc-mirror rejects duplicate package names).

**Major jump (e.g. 4 → 5):** never put both platform channels in the same ImageSet. Mirror the current major ImageSet, then a **separate** ImageSet for the target (examples under this directory). Cluster upgrade steps: [docs/deploy/upgrade-airgap.md](../docs/deploy/upgrade-airgap.md).

Verify on bastion before mirroring: `head -40 ~/lab/4.22-ga/imageset-config.yaml`

## Run oc-mirror

**Host:** bastion — `bernard@192.168.1.144` (LAN + Internet; lab NIC reaches the registry).

```bash
cd ~/lab/4.22-ga

oc-mirror -c imageset-config.yaml \
  --workspace file://$HOME/lab/4.22-ga/workspace \
  docker://registry.lab.local:5000/ocp4-422 \
  --authfile ~/lab/pull-secret-oc-mirror.txt \
  --v2
```

Typical duration: longer with Virt/LVMS/operators + guest disks.  
Disk on registry (`/opt/registry`): plan **≥ 120 GiB**; ~22 GiB observed for a single 4.22.z platform pin.

## After mirror

```bash
~/lab/scripts/verify-mirror-before-sno.sh ~/lab/4.22-ga
```

**Next:** boot the cluster (agent ISO should already be on Proxmox from `bastion-ocp-install.yml`) — [openshift/4.22-ga/README.md](../openshift/4.22-ga/README.md).

If the ISO was not generated yet, use that guide § Agent ISO (Ansible flags or hand commands), then boot.

Day-2 (disable default catalogs → IDMS/ITMS → CatalogSource → Virt/LVMS): [openshift/4.22-ga/README.md](../openshift/4.22-ga/README.md) § Day-2.  
Virt/LVMS details: [docs/deploy/openshift-virt-lab.md](../docs/deploy/openshift-virt-lab.md).

## See also

- Rebuild path: [docs/deploy/iac.md](../docs/deploy/iac.md)
- Versions / namespaces: [docs/architecture/versions.md](../docs/architecture/versions.md)
