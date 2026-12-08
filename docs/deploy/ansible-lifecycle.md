# Ansible lifecycle — generate vs apply (production model)

Lab automation follows a **two-layer** model suitable for production air-gap ops:  
**generate** desired-state artifacts on the bastion, then **apply** them to the cluster.

```text
┌─────────────────────────────────────────────────────────────┐
│ GENERATE (bastion disk / registry)                          │
│  bastion-ocp-install.yml  → install-config, agent-config,   │
│                             imageset, CA, pull-secret, ISO  │
│  oc-mirror (manual / future playbook)                       │
│    → workspace/.../cluster-resources/*.yaml                 │
│      (IDMS, ITMS, cs-*, cc-*, signatures, updateService)    │
└───────────────────────────┬─────────────────────────────────┘
                            │ artifacts on disk
                            ▼
┌─────────────────────────────────────────────────────────────┐
│ APPLY (live cluster via oc + kubeconfig)                    │
│  bastion-ocp-day2.yml                                       │
│    discovers cs-*.yaml / cc-*.yaml (any index tag)          │
│    applies mirrors, catalog, CA, OSUS, optional LVMS        │
└─────────────────────────────────────────────────────────────┘
```

## Why split

| Layer | Change frequency | Blast radius |
|-------|------------------|--------------|
| Generate | Version pin, ImageSet, ICS, ISO | Bastion + registry only until apply |
| Apply | Idempotent `oc apply` | Cluster operators / CVO |

Review generated YAML before apply (GitOps-friendly: commit rendered configs from a CI bastion, promote apply).

## Catalog / major versions

oc-mirror names CatalogSources after the index tag (`cs-redhat-operator-index-v4-22`, `…-v5-0`, …).  
Day-2 **does not hardcode** those filenames: it discovers `cs-*.yaml` / `cc-*.yaml` under `cluster-resources/` and sets `ocp_day2_catalog_source_name` from the first `cs-*` basename.

LVMS Subscription channel defaults to `stable-<major.minor>` from `ocp_platform_version` (override with `ocp_lvms_channel`).

## Playbooks

| Playbook | Layer |
|----------|--------|
| [bastion-ocp-install.yml](../../ansible/playbooks/bastion-ocp-install.yml) | **Generate** install + ISO inputs |
| oc-mirror on bastion | **Generate** `cluster-resources/` (+ push images to registry) |
| [bastion-ocp-day2.yml](../../ansible/playbooks/bastion-ocp-day2.yml) | **Apply** air-gap day-2 |
| [lab-infra.yml](../../ansible/playbooks/lab-infra.yml) | Infra host config (orthogonal) |

Detail: [ansible-ocp-install.md](ansible-ocp-install.md) · [DAY2.md](DAY2.md) · [upgrade-airgap.md](upgrade-airgap.md) · [../../ansible/README.md](../../ansible/README.md)

## Future (optional)

- Playbook wrapper for `oc-mirror` (still generate-only)
- Export `cluster-resources/` + install-config into a Git repo as the promotion artifact
- Separate `bastion-ocp-day2-apply.yml` that only applies a pinned directory of manifests (no discover) for locked production change windows
