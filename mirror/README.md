# Mirror OpenShift images (air-gap)

**Prerequisite:** [DAY1](../docs/deploy/DAY1.md) stages **01** + **02** + **03**.  
Stage **03** deploys `~/lab/ocp/imageset-config.yaml` (`ocp_install_dir`), CA trust, and `~/lab/pull-secret-oc-mirror.txt`.

## Choose the imageset (before oc-mirror)

Selection is done with Ansible — **not** by editing the file by hand on the bastion.

1. **Mac** — set `ocp_imageset_profile` in `ansible/inventory/group_vars/all.yml` (see table below).
2. Re-run the playbook so `~/lab/ocp/imageset-config.yaml` is regenerated:

```bash
cd /Users/bmartron/Documents/Cursor/Projet-Airgap-deploy/ansible
ansible-playbook playbooks/stage-03-generate-config.yml -e @vars/platform.yml -e @vars/change.yml
```

3. Then run `oc-mirror` on the bastion (next section).

Default in role defaults: **`virt-lvms`**.

### Imageset profiles (GA 4.22 → namespace `ocp4-422`)

| Example / profile | Contents |
|-------------------|----------|
| [imageset-config-4.22-virt-lvms.yaml.example](imageset-config-4.22-virt-lvms.yaml.example) (`ocp_imageset_profile: virt-lvms`) | **4.22.22** + Virt/LVMS/OSUS **by channel** (no CSV pin) + guest disks (**lab default**) |
| [imageset-config-5.0-virt-lvms.yaml.example](imageset-config-5.0-virt-lvms.yaml.example) (manual) | **5.0.2** + Virt/LVMS/OSUS **by channel** + guest disks |
| [imageset-config-5.0.1-virt-lvms.yaml.example](imageset-config-5.0.1-virt-lvms.yaml.example) (manual) | **5.0.1** pin — same shape; use for a specific `$TO` test |

After mirroring a newer major, follow Day 2 stage **10**: [DAY2.md#upgrade](../docs/deploy/DAY2.md#upgrade).  
Fresh install of that major: regenerate the agent ISO so `imageContentSources` includes the matching `ocp-vN.0-art-dev` — [DAY1.md](../docs/deploy/DAY1.md) stage **06**.

### Guest OS images (Virt VM tests)

Do **not** mirror full DVD ISOs with oc-mirror. Use **guest container disks** (`additionalImages`) — typically a few GiB each:

| Image | Role |
|-------|------|
| `registry.redhat.io/rhel9/rhel-guest-image:latest` | RHEL 9 cloud/guest |
| `registry.redhat.io/rhel10/rhel-guest-image:latest` | RHEL 10 cloud/guest |
| `quay.io/containerdisks/centos-stream:9` | CentOS Stream 9 |

Ansible (`ocp_mirror_guest_images: true` in `all.yml`) appends `ocp_guest_images` to the generated imageset. Quay public images may not need RH auth; RHEL guest images need the pull-secret.

Plan registry free space: existing Virt/LVMS/OSUS plus roughly **~5–15 GiB** for these three (varies by tag).

**Not automatic in Virt:** images land in the registry only. Default boot sources still pull from Red Hat/Quay — patch via Day 2 guest boots: [DAY2.md#lvms-virt](../docs/deploy/DAY2.md#lvms-virt).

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

**Major jump (e.g. 4 → 5):** never put both platform channels in the same ImageSet. Mirror the current major ImageSet, then a **separate** ImageSet for the target (examples under this directory). Upgrade: [DAY2.md#upgrade](../docs/deploy/DAY2.md#upgrade).

Verify on bastion before mirroring: `head -40 ~/lab/ocp/imageset-config.yaml`

## Run oc-mirror

**Host:** bastion — `bernard@192.168.1.144`. Full commands: [DAY1.md](../docs/deploy/DAY1.md) stage **05**.

```bash
cd ~/lab/ocp

oc-mirror -c imageset-config.yaml \
  --workspace file://$HOME/lab/ocp/workspace \
  docker://registry.lab.local:5000/ocp4-422 \
  --authfile ~/lab/pull-secret-oc-mirror.txt \
  --v2
```

Typical duration: longer with Virt/LVMS/operators + guest disks.  
Disk on registry (`/opt/registry`): plan **≥ 120 GiB**.

## After mirror

```bash
~/lab/scripts/verify-mirror-before-sno.sh ~/lab/ocp
```

**Next:** [DAY1.md](../docs/deploy/DAY1.md) stages 06–08, then [DAY2.md](../docs/deploy/DAY2.md).

## See also

- Rebuild path: [docs/deploy/iac.md](../docs/deploy/iac.md)
- Versions / namespaces: [docs/architecture/versions.md](../docs/architecture/versions.md)
