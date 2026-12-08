# Air-gap upgrade (platform + operators)

Generic procedure for upgrading a **disconnected** lab cluster after a new ImageSet mirror.  
Pins and example files: [../architecture/versions.md](../architecture/versions.md) · [../../mirror/README.md](../../mirror/README.md).

**Hosts:** bastion `bernard@192.168.1.144` for all `oc` / `oc-mirror` · Mac for Ansible only when noted — [../../proxmox/access.md](../../proxmox/access.md).

Prerequisite: Day-2 already done once (OperatorHub defaults off, IDMS/ITMS, OSUS upstream, registry CA) — [DAY2.md](DAY2.md) · [../../openshift/4.22-ga/README.md](../../openshift/4.22-ga/README.md) §5.

**Fresh install** of a new major (not an in-place upgrade): the agent ISO `imageContentSources` must include that major’s art-dev source (`ocp-v5.0-art-dev`, …). Lab Ansible default `ocp_ics_release_sources` lists v4 + v5 — see [ansible-ocp-install.md](ansible-ocp-install.md).

---

## Placeholders

Set these for your run (examples are illustrative only):

| Variable | Meaning | Example shape |
|----------|---------|---------------|
| `$FROM` | Cluster version before upgrade | `4.22.z` |
| `$TO` | Target platform version | `5.0.y` |
| `$FROM_CHANNEL` | Current ClusterVersion channel | `stable-4.22` |
| `$TO_CHANNEL` | Channel that lists `$TO` in `oc adm upgrade` | `candidate-5.0`, `fast-5.0`, or `stable-5.0` |
| `$MIRROR_NS` | Registry path prefix (lab default) | `ocp4-422` |
| `$INSTALL_DIR` | Bastion install / workspace root | `~/lab/4.22-ga` |
| `$REGISTRY` | Mirror registry | `registry.lab.local:5000` |
| `$FROM_CATALOG` | CatalogSource name before | `cs-redhat-operator-index-v4-22` |
| `$TO_CATALOG` | CatalogSource name after mirror | `cs-redhat-operator-index-v5-0` |
| `$LVMS_FROM_CH` / `$LVMS_TO_CH` | LVMS Subscription channels | `stable-4.22` → `stable-5.0` |
| `$VIRT_CH` | Virt Subscription channel | often `stable` across majors |
| `$OSUS_CH` | OSUS / cincinnati channel | often `v1` |

Discover live values:

```bash
export KUBECONFIG=$INSTALL_DIR/auth/kubeconfig
oc get clusterversion
oc adm upgrade                    # available channels + recommended updates
ls $INSTALL_DIR/workspace/working-dir/cluster-resources/
oc get catalogsource -n openshift-marketplace
oc get sub -A
```

**Rules**

- Never put `$FROM_CHANNEL` and `$TO_CHANNEL` platform streams in the **same** ImageSet (e.g. `stable-4.22` + `stable-5.0`). Mirror the base, then a second ImageSet for the target — [../../mirror/README.md](../../mirror/README.md).
- Keep `$MIRROR_NS` when upgrading in place (same ICS / IDMS path). Use a new namespace only for an isolated greenfield install.
- Major jumps need a **channel change** before `$TO` appears as a recommended update.

---

## 1. Mirror the target release

On bastion, ImageSet for **`$TO` only** (platform pin + operators for the target major + `graph: true`). Then:

```bash
cd $INSTALL_DIR
oc-mirror -c imageset-config.yaml \
  --workspace file://$INSTALL_DIR/workspace \
  docker://$REGISTRY/$MIRROR_NS \
  --authfile ~/lab/pull-secret-oc-mirror.txt \
  --v2
```

Confirm the release tag exists:

```bash
curl -s --cacert ~/lab/ca.crt \
  https://$REGISTRY/v2/$MIRROR_NS/openshift/release-images/tags/list \
  | tr ',' '\n' | grep -F "$TO"
```

Expect a tag like `$TO-x86_64`.

---

## 2. Refresh cluster mirror resources

```bash
export KUBECONFIG=$INSTALL_DIR/auth/kubeconfig
CR=$INSTALL_DIR/workspace/working-dir/cluster-resources

oc apply -f $CR/idms-oc-mirror.yaml
oc apply -f $CR/itms-oc-mirror.yaml
oc apply -n openshift-update-service -f $CR/updateService.yaml

# Prefer JSON for oc-mirror v2 release signatures (YAML may also exist)
oc apply -f $CR/signature-configmap.json
# fallback if only YAML was generated:
# oc apply -f $CR/signature-configmap.yaml
```

If CVO later reports `unable to verify sha256:… against keyrings: verifier-public-key-redhat`, re-check that the ConfigMap contains the digest of `$TO`, then retry; lab last resort:

```bash
# DIGEST = sha256 from: oc adm upgrade (IMAGE column)
oc adm upgrade --to-image=$REGISTRY/$MIRROR_NS/openshift/release-images@sha256:DIGEST \
  --allow-explicit-upgrade --force
```

---

## 3. Switch channel and upgrade the platform

```bash
export KUBECONFIG=$INSTALL_DIR/auth/kubeconfig

oc adm upgrade channel $TO_CHANNEL   # pick from "available channels"
oc adm upgrade                       # must list VERSION $TO
oc adm upgrade --to=$TO
```

Watch:

```bash
watch -n 30 'oc adm upgrade; echo; oc get clusterversion; echo; oc get nodes; echo; oc get co'
```

Done when `Cluster version is $TO`, operators Available, nodes Ready. Node reboots during the platform upgrade are expected.

---

## 4. Apply the target Operator catalog

After mirror, `cluster-resources/` contains CatalogSource / ClusterCatalog files for the **new** index (name = `$TO_CATALOG`). Apply them (do not rely on the old `$FROM_CATALOG` alone):

```bash
export KUBECONFIG=$INSTALL_DIR/auth/kubeconfig
CR=$INSTALL_DIR/workspace/working-dir/cluster-resources

# Filenames vary by index tag — use whatever oc-mirror wrote for the target major:
ls $CR/cs-*.yaml $CR/cc-*.yaml
oc apply -f $CR/cs-<target-index>.yaml
oc apply -f $CR/cc-<target-index>.yaml

oc get catalogsource -n openshift-marketplace
oc get packagemanifest -n openshift-marketplace | grep -iE 'lvms|kubevirt|cincinnati'
```

---

## 5. Retarget OLM Subscriptions

Subscriptions still pointing at `$FROM_CATALOG` will not pick target-major operator heads.

```bash
export KUBECONFIG=$INSTALL_DIR/auth/kubeconfig

# LVMS — channel usually changes with the platform major
oc patch sub lvms-operator -n openshift-storage --type merge -p "{
  \"spec\": {\"source\": \"$TO_CATALOG\", \"channel\": \"$LVMS_TO_CH\"}
}"

# Virt — often same channel name; always move source
oc patch sub kubevirt-hyperconverged -n openshift-cnv --type merge -p "{
  \"spec\": {\"source\": \"$TO_CATALOG\", \"channel\": \"$VIRT_CH\"}
}"

# OSUS
oc patch sub update-service-operator -n openshift-update-service --type merge -p "{
  \"spec\": {\"source\": \"$TO_CATALOG\", \"channel\": \"$OSUS_CH\"}
}"

oc get csv -n openshift-storage
oc get csv -n openshift-cnv
oc get csv -n openshift-update-service
```

Wait until CSVs show target-major versions and **Succeeded**. For Virt, also wait HyperConverged:

```bash
oc get hyperconverged kubevirt-hyperconverged -n openshift-cnv \
  -o jsonpath='{range .status.conditions[*]}{.type}={.status}{"\n"}{end}'
# Available=True, Progressing=False
```

`HCOUpgrading` / `KubeVirtDegraded` while transitioning digests is normal for a few minutes. Use `oc get installplan -A` (not short name `ip`) if InstallPlans matter.

---

## 6. Optional cleanup

```bash
oc delete catalogsource $FROM_CATALOG -n openshift-marketplace
```

Only after every Subscription uses `$TO_CATALOG` and CSVs are healthy.

---

## Z-stream only (same major)

If `$FROM` and `$TO` share the same major/channel family (e.g. still on `$FROM_CHANNEL`):

1. Mirror the new z-stream (or a min≠max span with `shortestPath: true`).
2. Refresh IDMS / ITMS / UpdateService / signatures (§2).
3. `oc adm upgrade --to=$TO` **without** changing channel (unless you intentionally move to fast/candidate).
4. Operator Subs often stay on the same catalog/channel; re-apply catalog only if oc-mirror regenerated it.

See also the short watch helpers in [DAY2.md](DAY2.md) §7.

---

## Done when

- `oc get clusterversion` → version **`$TO`**, Available  
- Recommended path via OSUS still works (`oc adm upgrade`)  
- CatalogSource **`$TO_CATALOG`** Ready; packagemanifests for LVMS / Virt / OSUS present  
- Related CSVs Succeeded; HyperConverged Available (if Virt is installed)
