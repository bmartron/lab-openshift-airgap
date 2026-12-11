# Vars — sole human inputs

| File | Lifetime | Purpose |
|------|----------|---------|
| `platform.yml` | Years | Cluster identity (topology, IPs, mirror NS) |
| `change.yml` | Per operation | Version pin + `lab_intent` + stage flags |

```bash
cp vars/platform.example.yml vars/platform.yml
cp vars/change-install.example.yml vars/change.yml
# edit versions / MACs

cd ansible
ansible-playbook playbooks/stage-03-generate-config.yml \
  -e @vars/platform.yml -e @vars/change.yml
```

`lab_intent`: `install` | `upgrade_platform` | `upgrade_operators`

In `platform.yml`, set `ocp_topology` (`sno` | `compact3`), then fill **only** the matching section: SNO (`ocp_sno_*`) or compact3 (`ocp_api_vip` / `ocp_ingress_vip` + `ocp_compact3_nodes`). VIPs are unused for SNO.

Inventory `group_vars/all.yml` may still hold lab-infra knobs (DVD, registry tar). Prefer putting OCP identity in `vars/platform.yml` going forward.
