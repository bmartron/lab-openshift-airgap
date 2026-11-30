# Arrêt et démarrage du lab (coupure quotidienne)

Procédure pour éteindre et rallumer le lab sans casser le SNO (DNS, registry, NTP, certs kubelet).

> **Ansible** : équivalents playbook dans les sections ci-dessous — [ansible/README.md](../../ansible/README.md).

## VMs et IPs (`vmbr1`)

| Ordre démarrage | VM | IP | Rôle |
|-----------------|-----|-----|------|
| 1 | `dns` | `172.16.10.11` | dnsmasq + **NTP** (chrony) |
| 2 | `registry` | `172.16.10.20` | mirror `registry:2` (Podman) |
| 3 | `bastion` | `172.16.10.10` | `oc`, contrôles |
| 4 | `ocp-master-0` | `172.16.10.100` | OpenShift SNO GA |

Proxmox : `192.168.1.147` (LAN, `vmbr0`).

> **Ne pas** démarrer toutes les VMs en même temps : le SNO a besoin de DNS, registry et NTP stables **avant** son boot.

---

## Arrêt recommandé

Sur **Proxmox** (`192.168.1.147`) ou CLI :

1. **SNO** (`ocp-master-0`) — Shutdown (ACPI), not Stop unless emergency.
2. **Registry** — Shutdown ou laisser tourner si tu n’éteins que le SNO.
3. **DNS** — Shutdown.
4. **Bastion** — optionnel (souvent laissée pour préparer le mirror).

Pas d’étape obligatoire sur le cluster avant coupure pour un lab perso ; un arrêt propre du SNO suffit.

---

## Démarrage recommandé

### 1. Proxmox + NAS NFS

Vérifier que le stockage NFS est monté (VMs sur NFS).

### 2. Démarrer les VMs dans l’ordre

| Étape | VM | Attendre |
|-------|-----|----------|
| A | **DNS** `172.16.10.11` | ~1–2 min, dnsmasq actif |
| B | **Registry** `172.16.10.20` | conteneur `ocp-registry` Up |
| C | **Bastion** `172.16.10.10` | SSH OK |
| D | **SNO** `172.16.10.100` | **seulement après** script OK |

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
export KUBECONFIG=~/lab/4.22-ga/auth/kubeconfig   # or kubeconfig-admin (lb-ext)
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

## NTP (obligatoire pour OpenShift)

- **Serveur NTP lab** : VM **DNS** `172.16.10.11` (chrony) — voir [dns/README.md](../dns/README.md) §6.
- **SNO** : `additionalNTPSources: [172.16.10.11]` dans `agent-config.yaml` (backup dans `config-backup/`).
- **Bastion** : doit synchroniser vers `172.16.10.11` (chrony client) pour des checks cohérents.

Le script `lab-startup-check.sh` vérifie l’horloge de la bastion et la joignabilité NTP sur le DNS.

Si le SNO affiche des erreurs de certificats après une coupure longue, voir **Dépannage** ci-dessous.

---

## Registry au boot

Le conteneur `ocp-registry` peut rester **Exited** après reboot de la VM registry.

Sur **registry** `172.16.10.20` :

```bash
sudo podman start ocp-registry
sleep 3
curl -k https://127.0.0.1:5000/v2/_catalog
```

Persistance au boot : rôle Ansible `registry` active **`podman-restart.service`** + conteneur `--restart=always` (vérifié lab).

### Équivalent Ansible

| | |
|---|---|
| **Playbook** | `lab-infra.yml` / `registry.yml` |
| **Commande (Mac)** | `cd ansible && ansible-playbook playbooks/lab-infra.yml --limit registry --ask-become-pass` |
| **Effet** | `systemctl enable --now podman-restart.service` + start conteneur si Exited |

---

## DNS au boot

Si `dig @172.16.10.11` → *connection refused*, sur **DNS** `172.16.10.11` :

```bash
sudo systemctl start dnsmasq
```

Renforcer le boot : drop-in systemd `After=network-online.target` + `Restart=on-failure` — déployé par le rôle Ansible `dns` (`lab-infra.yml`) ; manuel : [dns/README.md](../dns/README.md).

### Équivalent Ansible

| | |
|---|---|
| **Playbook** | `ansible/playbooks/lab-infra.yml` |
| **Hôte** | `dns` |
| **Commande (Mac)** | `cd ansible && ansible-playbook playbooks/lab-infra.yml --limit dns --ask-become-pass` |
| **Couverture** | Drop-in `dnsmasq.service.d/after-network.conf`, enable dnsmasq |
| **Hors Ansible** | `systemctl start dnsmasq` ponctuel si la VM est up sans le service |

---

## Dépannage après mauvais démarrage

| Symptom | Likely cause | Action |
|---------|--------------|--------|
| SNO slow, no :443 | DNS/registry down at boot | Boot order + `lab-startup-check.sh` |
| `node NotReady`, empty CNI | OVN / OVS | Debug session; reboot SNO **after** infra OK |
| CSR `Pending` (kubelet) | `machine-approver` late after multi-day cold start | `~/lab/scripts/lab-post-power-on.sh` (filtered approve) |
| Ingress :443 refused, HostNetwork stuck | Terminating/Pending router pod holding ports | Delete default router pod; **do not** restart kubelet |
| CSR `Denied` node-bootstrapper | Wrong approvals | Do not approve non-kubelet signers; reset kubelet kubeconfig from bootstrap if needed |
| `oc` / console auth | Install kubeconfig | Use `kubeconfig` / `kubeconfig-admin` (lb-ext) on bastion |

Admin cluster depuis bastion : copier `lb-ext.kubeconfig` depuis le SNO (une fois) :

```bash
# Sur SNO — core@172.16.10.100
sudo cp /etc/kubernetes/static-pod-resources/kube-apiserver-certs/secrets/node-kubeconfigs/lb-ext.kubeconfig /tmp/lb-ext.kubeconfig
sudo chown core:core /tmp/lb-ext.kubeconfig
# Vers bastion
scp /tmp/lb-ext.kubeconfig bernard@172.16.10.10:~/lab/4.22-ga/auth/kubeconfig-admin
```

---

## Références

- [dns/README.md](../dns/README.md) — dnsmasq, NTP, firewall
- [ansible/README.md](../../ansible/README.md) — registry Podman + lab-infra
- [proxmox/access.md](../../proxmox/access.md) — SSH, console Mac
- [openshift/4.22-ga/README.md](../../openshift/4.22-ga/README.md) — post-install
