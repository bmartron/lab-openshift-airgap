# Stage 07 — Deploy OCP infra (VM or bare metal)

Not an Ansible playbook in phase 1.

## Proxmox (lab default)

```bash
# Mac — OCP nodes (after agent ISO is on nfs_iso)
cd terraform/lab-ocp
terraform apply -auto-approve
```

Lab infra VMs (dns/registry/bastion): [stage-01-lab-hosts.md](stage-01-lab-hosts.md) then `stage-02-lab-infra.yml`.

## Bare metal

Same agent ISO; boot BM OCP nodes with MACs matching `platform.yml` / agent-config. No Proxmox apply.
