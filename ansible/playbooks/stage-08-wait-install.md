# Stage 08 — Wait for OCP install

Two ways. Same end state: cluster Ready + kubeconfig under `ocp_install_dir`.

## A — Ansible (Mac)

Hands-off; module stdout is buffered until the task finishes. Progress is written on the bastion to `wait-for-install.log`.

```bash
# Terminal 1 — Mac
cd ansible
ansible-playbook playbooks/stage-08-wait-install.yml \
  -e @vars/platform.yml -e @vars/change.yml
```

```bash
# Terminal 2 — live log (bastion bernard@192.168.1.144)
tail -f ~/lab/ocp/wait-for-install.log
```

(`~/lab/ocp` = `ocp_install_dir` when `ocp_cluster_name: ocp`.)

## B — Manual (bastion) — most verbose

Same as a direct `openshift-install` session (full live INFO on the TTY).

```bash
# bernard@192.168.1.144 (or bernard@172.16.10.10)
cd ~/lab/ocp
cp config-backup/install-config.yaml config-backup/agent-config.yaml .
rm -f .openshift_install_state.json
openshift-install agent create cluster-manifests --dir .
openshift-install agent wait-for install-complete --dir . --log-level info
export KUBECONFIG=$PWD/auth/kubeconfig
oc get clusterversion
oc get nodes
oc get co
```

Then continue with **stage 09** (day-2) from the Mac.
