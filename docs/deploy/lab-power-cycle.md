# Lab power cycle (daily shutdown / startup)

Procedure to power the lab down and back up without breaking OpenShift (**sno** or **compact3**): DNS, registry, NTP, kubelet certs, and console access.

Topology comes from `ansible/vars/platform.yml` (`ocp_topology: sno | compact3`). VIPs apply **only** to compact3.

> **Ansible:** playbook equivalents in the sections below — [ansible/README.md](../../ansible/README.md).

## Lab hosts and IPs (`vmbr1`)

### Shared infra (both topologies)

| Boot order | Host | IP | Role |
|------------|------|-----|------|
| 1 | `dns` | `172.16.10.11` | dnsmasq + **NTP** (chrony) |
| 2 | `registry` | `172.16.10.20` | mirror `registry:2` (Podman) |
| 3 | `bastion` | `172.16.10.10` (LAN `192.168.1.144`) | `oc`, controls |

Proxmox: `192.168.1.147` (LAN, `vmbr0`).

### OpenShift — sno

| Boot order | Host | IP | Role |
|------------|------|-----|------|
| 4 | `ocp-master-0` | `172.16.10.100` | Single-node OpenShift (API + ingress on the node) |

No API/ingress VIP.

### OpenShift — compact3 (3 control-plane nodes)

| Boot order | Host | IP | Role |
|------------|------|-----|------|
| 4a | `ocp-master-0` | `172.16.10.100` | Control plane |
| 4b | `ocp-master-1` | `172.16.10.101` | Control plane |
| 4c | `ocp-master-2` | `172.16.10.102` | Control plane |
| — | API VIP | `172.16.10.50` | `api` / `api-int` — **not a VM** (`ocp_api_vip`) |
| — | Ingress VIP | `172.16.10.49` | `*.apps` / console — **not a VM** (`ocp_ingress_vip`) |

> **Do not** start all machines at once: OCP nodes need stable DNS, registry, and NTP **before** they boot (same rule for sno and compact3).

Network detail: [../architecture/network.md](../architecture/network.md).

---

## Recommended shutdown

On **Proxmox** (`192.168.1.147`), BM power, or CLI — stop **OCP first**, then infra:

| Step | sno | compact3 |
|------|-----|----------|
| 1 | `ocp-master-0` — ACPI Shutdown (Stop only in emergency) | Same for **`ocp-master-0`**, then **`-1`**, then **`-2`** |
| 2 | Registry — Shutdown (or leave up if you only stop OCP) | Same |
| 3 | DNS — Shutdown | Same |
| 4 | Bastion — optional (often left up for mirrors / `oc`) | Same |

No mandatory cluster drain before a personal-lab power cut; a clean ACPI shutdown of the OCP node(s) is enough. VIPs disappear with the nodes — do not try to “shut down” `.49` / `.50`.

---

## Recommended startup (ordered sequence)

Run phases **in order**. After a **Mac reboot**, always start at phase **0** (SSH agent) before tunnels or Ansible.

| Phase | Where | Goal |
|-------|--------|------|
| **0** | Mac | Load SSH key into agent (post Mac reboot) |
| **1** | Proxmox / BM | Storage / hypervisor ready |
| **2** | Proxmox or BM power | Boot **infra** only (DNS → registry → bastion) |
| **3** | Bastion (via Mac SSH) | `lab-startup-check.sh` OK |
| **4** | Proxmox or BM power | Boot **OCP** nodes (sno **or** compact3) |
| **5** | Bastion | `oc` + `lab-post-power-on.sh` |
| **6** | Mac | Console tunnel (target differs by topology) |

> **Do not** start OCP nodes until phase **3** exits **0**. Same order for Proxmox VMs and bare metal.

### Phase 0 — Mac after reboot (SSH keys)

macOS drops unlocked keys from the agent after reboot. Without this, `ssh` to bastion / Proxmox and `sudo ssh -L …` fail or prompt for a passphrase repeatedly.

```bash
# Mac
ssh-add --apple-use-keychain ~/.ssh/id_ed25519

# Optional: confirm agent has the key
ssh-add -l

# Smoke test bastion (LAN)
ssh bernard@192.168.1.144 'hostname; uptime'
```

Passwordless Proxmox (needed for Ansible / ProxyJump):

```bash
# Mac — once per key / after key rotate
ssh-copy-id root@192.168.1.147
ssh root@192.168.1.147 'hostname'
```

Details: [proxmox/access.md](../../proxmox/access.md), FAQ *After Mac reboot*.

### Phase 1 — Proxmox + NFS (or BM power)

- **Proxmox lab:** confirm NFS storage is mounted (VMs on NFS). Host: `root@192.168.1.147`.
- **Bare metal:** power on management / out-of-band as needed; bring lab L2 / switch up before nodes.

### Phase 2 — Boot infra (VM or BM) — not OCP yet

Identical for sno and compact3.

| Step | Host | Wait for |
|------|------|----------|
| A | **DNS** `172.16.10.11` | ~1–2 min, dnsmasq active |
| B | **Registry** `172.16.10.20` | `ocp-registry` container **Up** |
| C | **Bastion** `172.16.10.10` / LAN `192.168.1.144` | SSH OK from Mac |

**Proxmox example** (`root@192.168.1.147`):

```bash
qm list
qm start <VMID_dns>
qm start <VMID_registry>
qm start <VMID_bastion>
```

If registry stays Exited or DNS refuses queries, see **Registry at boot** / **DNS at boot** below.

### Phase 3 — Bastion checks (before OCP boot)

Identical for sno and compact3. From the **Mac**, sync scripts if needed, then run the check **on the bastion**:

```bash
# Mac
cd /Users/bmartron/Documents/Cursor/Projet-Airgap-deploy/ansible
ansible-playbook playbooks/bastion-scripts.yml
```

```bash
# Mac → bastion (LAN)
ssh bernard@192.168.1.144

# bastion
~/lab/scripts/lab-startup-check.sh
```

Exit code **0** = DNS / registry / NTP OK → safe to boot OCP.

| | |
|---|---|
| **Playbook** | `ansible/playbooks/bastion-scripts.yml` |
| **Host** | `bastion` |
| **Coverage** | Syncs `lab-startup-check.sh`, `lab-post-power-on.sh`, mirror helpers |

### Phase 4 — Boot OCP nodes (VM or BM)

| Topology | What to start | Node IPs | VIP notes |
|----------|---------------|----------|-----------|
| **sno** | `ocp-master-0` only | `172.16.10.100` | None |
| **compact3** | `ocp-master-0`, then `-1`, then `-2` | `.100`–`.102` | VIPs `.50` / `.49` come up with keepalived on the nodes — do not `qm start` them |
| **Bare metal** | Same hostnames / MACs as `platform.yml` / agent-config | same as above | Same VIP rules for compact3 |

**Proxmox — sno:**

```bash
# root@192.168.1.147
qm start <VMID_ocp-master-0>
```

**Proxmox — compact3:**

```bash
# root@192.168.1.147 — start all three control-plane VMs
qm start <VMID_ocp-master-0>
qm start <VMID_ocp-master-1>
qm start <VMID_ocp-master-2>
```

Typical cluster ready delay after power-on: **20–45 min** (compact3 often toward the high end while etcd/quorum settles).

### Phase 5 — Bastion: `oc` and post power-on

After a **multi-day** shutdown, kubelet CSRs often stay **Pending** until `machine-approver` catches up (console `:443` refused). Same pattern on **sno** and **compact3**.

```bash
# bastion — bernard@192.168.1.144 or bernard@172.16.10.10
export KUBECONFIG=~/lab/ocp/auth/kubeconfig   # or kubeconfig-admin (lb-ext)
~/lab/scripts/lab-post-power-on.sh
```

What it does:

1. Wait until **all** nodes are **Ready** (1 on sno, 3 on compact3; default timeout 600s; `--timeout 900`).
2. Check API `https://api.ocp.lab.local:6443/healthz` and `machine-approver`.
3. Approve **only** Pending CSRs with signers `kubernetes.io/kube-apiserver-client-kubelet` and `kubernetes.io/kubelet-serving`.
4. Check console/ingress URL and remaining Pending CSRs.

Optional: `--no-approve` (list only), `--watch` (live loop).

Manual monitor:

```bash
watch -n 5 'oc get node; echo; oc get co; echo; oc get csr | grep Pending || echo CSR:none; oc get pods -n openshift-ingress'
```

**Do not** restart kubelet to “fix” ingress — that queues more CSRs. Prefer:

```bash
oc delete pod -n openshift-ingress -l ingresscontroller.operator.openshift.io/deployment-ingresscontroller=default
```

### Phase 6 — Mac: OpenShift console tunnel

Only after API / ingress are healthy (phase **5**). Keep the SSH key loaded (phase **0**).

**Option A — port forward (needs `sudo` for local :443):**

| Topology | Forward target | Why |
|----------|----------------|-----|
| **sno** | node `172.16.10.100` | No VIP — API + ingress on the single node |
| **compact3** | ingress VIP `172.16.10.49` (+ API VIP `172.16.10.50` optional) | VIPs from `platform.yml` — **not** node IPs `.100`–`.102` |

```bash
# Mac — sno — leave this terminal open
sudo ssh -L 443:172.16.10.100:443 -N bernard@192.168.1.144
```

```bash
# Mac — compact3 (3-node) — console on ingress VIP; optional API :6443
sudo ssh -L 443:172.16.10.49:443 -L 6443:172.16.10.50:6443 -N bernard@192.168.1.144
```

Mac `/etc/hosts`: console / `*.apps` (and API FQDNs if you use `:6443`) → **`127.0.0.1`**. Then open the console in the browser.

**Option B — SOCKS (no local :443 bind; same command for sno and compact3):**

```bash
# Mac
ssh -D 1080 -N bernard@192.168.1.144
```

Browser / extension proxy: `socks5://127.0.0.1:1080` (use real lab FQDNs; lab DNS must resolve node vs VIP correctly per topology).

Full access matrix: [proxmox/access.md](../../proxmox/access.md).

---

## NTP (required for OpenShift)

- **Lab NTP server:** DNS VM `172.16.10.11` (chrony) — see [dns/README.md](../dns/README.md) §6.
- **OCP nodes (sno and compact3):** `additionalNTPSources: [172.16.10.11]` in `agent-config.yaml` (backup under `config-backup/`).
- **Bastion:** should sync to `172.16.10.11` (chrony client) for consistent checks.

`lab-startup-check.sh` verifies bastion clock and NTP reachability on DNS.

If nodes show certificate errors after a long outage, see **Troubleshooting** below.

---

## Registry at boot

The `ocp-registry` container may stay **Exited** after the registry VM reboots (blocks image pulls for sno and compact3 alike).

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

On compact3, confirm VIP records resolve before trusting console/API:

```bash
dig @172.16.10.11 api.ocp.lab.local +short    # expect 172.16.10.50
dig @172.16.10.11 console-openshift-console.apps.ocp.lab.local +short   # expect 172.16.10.49
```

On sno, the same names typically resolve to **`172.16.10.100`**.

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

| Symptom | Topology | Likely cause | Action |
|---------|----------|--------------|--------|
| Cluster slow, no :443 | both | DNS/registry down at boot | Boot order + `lab-startup-check.sh` |
| Console tunnel OK but blank / TLS odd | compact3 | Forwarded to `.100` instead of ingress VIP `.49` | Phase **6** option A compact3 command |
| `api` unreachable via tunnel | compact3 | Need API VIP `.50` | Add `-L 6443:172.16.10.50:6443` |
| Only 1–2 of 3 nodes Ready | compact3 | One master not started / etcd quorum | Start all three VMs; wait; `lab-post-power-on.sh` |
| `node NotReady`, empty CNI | both | OVN / OVS | Debug; reboot affected node(s) **after** infra OK |
| CSR `Pending` (kubelet) | both | `machine-approver` late after multi-day cold start | `~/lab/scripts/lab-post-power-on.sh` (filtered approve) |
| Ingress :443 refused, HostNetwork stuck | both | Terminating/Pending router pod holding ports | Delete default router pod; **do not** restart kubelet |
| CSR `Denied` node-bootstrapper | both | Wrong approvals | Do not approve non-kubelet signers |
| `oc` / console auth | both | Install kubeconfig | Use `kubeconfig` / `kubeconfig-admin` (lb-ext) on bastion |

Admin kubeconfig from a node (once) — pick any Ready master (sno = `.100`):

```bash
# On OCP node — from bastion: ssh core@172.16.10.100  (or .101 / .102 on compact3)
sudo cp /etc/kubernetes/static-pod-resources/kube-apiserver-certs/secrets/node-kubeconfigs/lb-ext.kubeconfig /tmp/lb-ext.kubeconfig
sudo chown core:core /tmp/lb-ext.kubeconfig
# To bastion
scp /tmp/lb-ext.kubeconfig bernard@172.16.10.10:~/lab/ocp/auth/kubeconfig-admin
```

After OCP **reinstall**, clear stale host keys on the **bastion** before `ssh core@…`:

```bash
# bastion only
ssh-keygen -R 172.16.10.100
# compact3:
ssh-keygen -R 172.16.10.101
ssh-keygen -R 172.16.10.102
```

---

## References

- [dns/README.md](../dns/README.md) — dnsmasq, NTP, firewall
- [../architecture/network.md](../architecture/network.md) — VIPs vs node IPs
- [ansible/README.md](../../ansible/README.md) — registry Podman + lab-infra
- [proxmox/access.md](../../proxmox/access.md) — SSH, Mac console
- [openshift/4.22-ga/README.md](../../openshift/4.22-ga/README.md) — post-install / compact3 tunnel
