# Bastion lab scripts

Deployed to `~/lab/scripts/` by `stage-03-generate-config.yml` / `stage-04-bastion.yml`.

| Script | Purpose |
|--------|---------|
| `pull-secret-for-oc-mirror.sh` | Build `~/lab/pull-secret-oc-mirror.txt` (called by Ansible before `oc-mirror`) |
| `lab-startup-check.sh` | DNS / registry / NTP checks before SNO boot |
| `lab-post-power-on.sh` | After lab power-on (sno/compact3): wait Ready, approve kubelet CSRs, check API/ingress |
| `verify-mirror-before-sno.sh` | Preflight after mirror, before agent install |

Install YAML (CA, pullSecret, sshKey): re-run `ansible-playbook playbooks/stage-03-generate-config.yml -e @vars/platform.yml -e @vars/change.yml` — no shell helpers.
