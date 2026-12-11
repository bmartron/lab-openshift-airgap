# Lab power cycle (daily shutdown / startup)

Procedure to power the lab down and back up without breaking the SNO (DNS, registry, NTP, kubelet certs).

> **Ansible:** playbook equivalents in the sections below — [ansible/README.md](../../ansible/README.md).

## VMs and IPs (`vmbr1`)

| Boot order | VM | IP | Role |
|------------|-----|-----|------|
| 1 | `dns` | `172.16.10.11` | dnsmasq + **NTP** (chrony) |
| 2 | `registry` | `172.16.10.20` | mirror `registry:2` (Podman) |
| 3 | `bastion` | `172.16.10.10` | `oc`, controls |
| 4 | `ocp-master-0` | `172.16.10.100` | OpenShift SNO |

Proxmox: `192.168.1.147` (LAN, `vmbr0`).

> **Do not** start all VMs at once: the SNO needs stable DNS, registry, and NTP **before** it boots.

---

## Recommended shutdown

On **Proxmox** (`192.168.1.147`) or CLI:

1. **SNO** (`ocp-master-0`) — Shutdown (ACPI); Stop only in an emergency.
2. **Registry** — Shutdown, or leave running if you only stop the SNO.
3. **DNS** — Shutdown.
4. **Bastion** — optional (often left up to prepare mirrors).

No mandatory cluster step before a personal-lab power cut; a clean SNO ACPI shutdown is enough.

---

## Recommended startup

### 1. Proxmox + NFS NAS

Confirm NFS storage is mounted (VMs on NFS).

### 2. Start VMs in order

| Step | VM | Wait for |
|------|-----|----------|
| A | **DNS** `172.16.10.11` | ~1–2 min, dnsmasq active |
| B | **Registry** `172.16.10.20` | `ocp-registry` container Up |
| C | **Bastion** `172.16.10.10` | SSH OK |
| D | **SNO** `172.16.10.100` | **only after** the check script OK |

### 3. Checks from the bastion

Prefer Ansible (Mac → bastion):

```bash
cd /Users/bmartron/Documents/Cursor/Projet-Airgap-deploy/ansible
ansible-playbook playbooks/bastion-scripts.yml
```

That deploys `~/lab/scripts/lab-startup-check.sh` and `~/lab/scripts/lab-post-power-on.sh`.

Run **before** starting OCP nodes (or right after infra is up):

```bash
# bastion — bernard@172.16.10.10 (from Mac: ssh -J root@192.168.1.147 bernard@172.16.10.10)
~/lab/scripts/lab-startup-check.sh
```

Exit code **0** = prerequisites OK to start / finish OCP boot.

### Ansible equivalent

| | |
|---|---|
| **Playbook** | `ansible/playbooks/bastion-scripts.yml` |
| **Host** | `bastion` |
| **Command (Mac)** | `cd ansible && ansible-playbook playbooks/bastion-scripts.yml` |
| **Coverage** | Syncs `lab-startup-check.sh`, `lab-post-power-on.sh`, mirror helpers |
| **Outside Ansible** | Run the scripts on bastion after infra boot |

### 4. After OCP power-on (sno or compact3)

Typical delay: **20–45 min** (RAM ramps up, ClusterOperators go green). After a **multi-day** lab shutdown, kubelet client/serving CSRs often stay **Pending** until `machine-approver` catches up — console/ingress then look broken (`:443` refused, anonymous kubelet). Same pattern on **sno** and **compact3**.

On the **bastion** (`bernard@172.16.10.10`):

```bash
export KUBECONFIG=~/lab/ocp/auth/kubeconfig   # ocp_install_dir — or kubeconfig-admin (lb-ext)
~/lab/scripts/lab-post-power-on.sh
```

What it does:

1. Wait until **all** nodes are **Ready** (default timeout 600s; `--timeout 900`).
2. Check API `https://api.ocp.lab.local:6443/healthz` and `machine-approver`.
3. Approve **only** Pending CSRs with signers `kubernetes.io/kube-apiserver-client-kubelet` and `kubernetes.io/kubelet-serving` (skips other signers).
4. Check console/ingress URL and remaining Pending CSRs.

Optional: `--no-approve` (list only), `--watch` (live `watch` loop).

Manual monitor (same idea):

```bash
watch -n 5 'oc get node; echo; oc get co; echo; oc get csr | grep Pending || echo CSR:none; oc get pods -n openshift-ingress'
```

**Do not** restart kubelet to “fix” ingress — that queues more CSRs and can leave nodes anonymous until approve. Prefer:

```bash
oc delete pod -n openshift-ingress -l ingresscontroller.operator.openshift.io/deployment-ingresscontroller=default
```

Console tunnel: [proxmox/access.md](../../proxmox/access.md).

---

## NTP (required for OpenShift)

- **Lab NTP server:** DNS VM `172.16.10.11` (chrony) — see [dns/README.md](../dns/README.md) §6.
- **SNO:** `additionalNTPSources: [172.16.10.11]` in `agent-config.yaml` (backup under `config-backup/`).
- **Bastion:** should sync to `172.16.10.11` (chrony client) for consistent checks.

`lab-startup-check.sh` verifies bastion clock and NTP reachability on DNS.

If the SNO shows certificate errors after a long outage, see **Troubleshooting** below.

---

## Registry at boot

The `ocp-registry` container may stay **Exited** after the registry VM reboots.

On **registry** `172.16.10.20`:

```bash
sudo podman start ocp-registry
sleep 3
curl -k https://127.0.0.1:5000/v2/_catalog
```

Boot persistence: Ansible `registry` role enables **`podman-restart.service`** + container `--restart=always` (verified in lab).

### Ansible equivalent

| | |
|---|---|
| **Playbook** | `lab-infra.yml` / `registry.yml` |
| **Command (Mac)** | `cd ansible && ansible-playbook playbooks/lab-infra.yml --limit registry --ask-become-pass` |
| **Effect** | `systemctl enable --now podman-restart.service` + start container if Exited |

---

## DNS at boot

If `dig @172.16.10.11` → *connection refused*, on **DNS** `172.16.10.11`:

```bash
sudo systemctl start dnsmasq
```

Harden boot: systemd drop-in `After=network-online.target` + `Restart=on-failure` — deployed by Ansible `dns` role (`lab-infra.yml`); manual: [dns/README.md](../dns/README.md).

### Ansible equivalent

| | |
|---|---|
| **Playbook** | `ansible/playbooks/lab-infra.yml` |
| **Host** | `dns` |
| **Command (Mac)** | `cd ansible && ansible-playbook playbooks/lab-infra.yml --limit dns --ask-become-pass` |
| **Coverage** | Drop-in `dnsmasq.service.d/after-network.conf`, enable dnsmasq |
| **Outside Ansible** | One-shot `systemctl start dnsmasq` if the VM is up without the service |

---

## Troubleshooting after a bad startup

| Symptom | Likely cause | Action |
|---------|--------------|--------|
| SNO slow, no :443 | DNS/registry down at boot | Boot order + `lab-startup-check.sh` |
| `node NotReady`, empty CNI | OVN / OVS | Debug session; reboot SNO **after** infra OK |
| CSR `Pending` (kubelet) | `machine-approver` late after multi-day cold start | `~/lab/scripts/lab-post-power-on.sh` (filtered approve) |
| Ingress :443 refused, HostNetwork stuck | Terminating/Pending router pod holding ports | Delete default router pod; **do not** restart kubelet |
| CSR `Denied` node-bootstrapper | Wrong approvals | Do not approve non-kubelet signers; reset kubelet kubeconfig from bootstrap if needed |
| `oc` / console auth | Install kubeconfig | Use `kubeconfig` / `kubeconfig-admin` (lb-ext) on bastion |

Admin cluster from bastion: copy `lb-ext.kubeconfig` from the SNO (once):

```bash
# On SNO — core@172.16.10.100
sudo cp /etc/kubernetes/static-pod-resources/kube-apiserver-certs/secrets/node-kubeconfigs/lb-ext.kubeconfig /tmp/lb-ext.kubeconfig
sudo chown core:core /tmp/lb-ext.kubeconfig
# To bastion
scp /tmp/lb-ext.kubeconfig bernard@172.16.10.10:~/lab/ocp/auth/kubeconfig-admin
```

---

## References

- [dns/README.md](../dns/README.md) — dnsmasq, NTP, firewall
- [ansible/README.md](../../ansible/README.md) — registry Podman + lab-infra
- [proxmox/access.md](../../proxmox/access.md) — SSH, Mac console
- [openshift/4.22-ga/README.md](../../openshift/4.22-ga/README.md) — post-install
