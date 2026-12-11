# Stage 01 — Lab hosts deploy (VM or bare metal)

Not an Ansible playbook. Create dns / registry / bastion **before** configuring them with `stage-02-lab-infra.yml`.

## Proxmox (lab default)

```bash
# Mac — infra VMs
cd terraform/lab-infra
terraform apply -auto-approve
```

Wait until the three hosts answer SSH (see [proxmox/access.md](../../proxmox/access.md)), then run stage **02**.

## Bare metal

Install RHEL on dns / registry / bastion with IPs matching the Ansible inventory (`dns_ip`, `registry_ip`, `bastion_lab_ip` in `vars/platform.yml`). No Proxmox apply. Then run stage **02**.

## Next

Configure OS roles: `stage-02-lab-infra.yml` (SSH trust, DNS, registry, bastion).
