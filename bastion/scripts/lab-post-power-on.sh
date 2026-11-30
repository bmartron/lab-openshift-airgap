#!/usr/bin/env bash
# After a multi-day lab power-off/on (sno or compact3): wait nodes Ready,
# approve kubelet CSRs if machine-approver lags, then check API + ingress.
# Run on bastion (172.16.10.10). Doc: docs/deploy/lab-power-cycle.md
#
# Usage:
#   export KUBECONFIG=~/lab/4.22-ga/auth/kubeconfig
#   ~/lab/scripts/lab-post-power-on.sh
#   ~/lab/scripts/lab-post-power-on.sh --no-approve
#   ~/lab/scripts/lab-post-power-on.sh --timeout 900

set -u

KUBECONFIG="${KUBECONFIG:-$HOME/lab/4.22-ga/auth/kubeconfig}"
export KUBECONFIG

# FQDNs work for both sno (api/apps → .100) and compact3 (VIP .50 / .49)
API_FQDN="${API_FQDN:-api.ocp.lab.local}"
APPS_CHECK_URL="${APPS_CHECK_URL:-https://console-openshift-console.apps.ocp.lab.local/}"
TIMEOUT_SEC="${TIMEOUT_SEC:-600}"
APPROVE_CSR=1
WATCH=0

PASS=0
FAIL=0
WARN=0

ok() { echo "[OK]   $*"; PASS=$((PASS + 1)); }
bad() { echo "[FAIL] $*"; FAIL=$((FAIL + 1)); }
warn() { echo "[WARN] $*"; WARN=$((WARN + 1)); }
info() { echo "[INFO] $*"; }

usage() {
  sed -n '2,12p' "$0" | sed 's/^# //'
  exit 0
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --no-approve) APPROVE_CSR=0; shift ;;
    --approve) APPROVE_CSR=1; shift ;;
    --watch) WATCH=1; shift ;;
    --timeout) TIMEOUT_SEC="${2:-600}"; shift 2 ;;
    --timeout=*) TIMEOUT_SEC="${1#*=}"; shift ;;
    -h|--help) usage ;;
    *) echo "Unknown arg: $1" >&2; exit 2 ;;
  esac
done

if [[ ! -f "$KUBECONFIG" ]]; then
  bad "KUBECONFIG missing: $KUBECONFIG"
  exit 1
fi
if ! command -v oc >/dev/null 2>&1; then
  bad "oc not in PATH"
  exit 1
fi

info "KUBECONFIG=$KUBECONFIG"
info "API_FQDN=$API_FQDN timeout=${TIMEOUT_SEC}s approve_csr=${APPROVE_CSR}"
echo

deadline=$((SECONDS + TIMEOUT_SEC))

wait_nodes_ready() {
  local not_ready
  info "Waiting for all nodes Ready…"
  while (( SECONDS < deadline )); do
    if ! oc get nodes --no-headers >/dev/null 2>&1; then
      info "API not ready yet — retry…"
      sleep 5
      continue
    fi
    not_ready=$(oc get nodes --no-headers 2>/dev/null | awk '$2 != "Ready" {print $1}' | tr '\n' ' ')
    if [[ -z "${not_ready// /}" ]]; then
      ok "All nodes Ready"
      oc get nodes
      return 0
    fi
    info "Not Ready yet: $not_ready — retry…"
    sleep 5
  done
  bad "Nodes not all Ready within ${TIMEOUT_SEC}s"
  oc get nodes 2>/dev/null || true
  return 1
}

approve_kubelet_csrs() {
  local name signer approved=0 skipped=0
  mapfile -t pending < <(oc get csr --no-headers 2>/dev/null | awk '$NF == "Pending" {print $1}')
  if [[ ${#pending[@]} -eq 0 ]]; then
    ok "No Pending CSRs"
    return 0
  fi
  info "Pending CSRs: ${#pending[@]}"
  for name in "${pending[@]}"; do
    [[ -z "$name" ]] && continue
    signer=$(oc get csr "$name" -o jsonpath='{.spec.signerName}' 2>/dev/null || true)
    case "$signer" in
      kubernetes.io/kube-apiserver-client-kubelet|kubernetes.io/kubelet-serving)
        if oc adm certificate approve "$name" >/dev/null; then
          ok "Approved CSR $name ($signer)"
          approved=$((approved + 1))
        else
          bad "Failed to approve CSR $name"
        fi
        ;;
      *)
        warn "Skip CSR $name signer=$signer (not kubelet)"
        skipped=$((skipped + 1))
        ;;
    esac
  done
  info "CSR approve summary: approved=$approved skipped=$skipped"
}

check_machine_approver() {
  local avail
  avail=$(oc get co machine-approver -o jsonpath='{.status.conditions[?(@.type=="Available")].status}' 2>/dev/null || echo Unknown)
  if [[ "$avail" == "True" ]]; then
    ok "ClusterOperator machine-approver Available"
  else
    warn "machine-approver Available=$avail — auto CSR approve may lag; script can approve kubelet CSRs"
  fi
}

check_api() {
  local code
  code=$(curl -k -s -o /dev/null -w "%{http_code}" --connect-timeout 3 "https://${API_FQDN}:6443/healthz" || echo "000")
  if [[ "$code" == "200" ]]; then
    ok "API healthz https://${API_FQDN}:6443 → $code"
  else
    bad "API healthz https://${API_FQDN}:6443 → $code"
  fi
}

check_ingress() {
  local code
  code=$(curl -k -s -o /dev/null -w "%{http_code}" --connect-timeout 5 "$APPS_CHECK_URL" || echo "000")
  if [[ "$code" =~ ^(200|302|503)$ ]]; then
    ok "Ingress $APPS_CHECK_URL → $code"
  else
    warn "Ingress $APPS_CHECK_URL → $code (router may still be starting; avoid restarting kubelet)"
    oc get pods -n openshift-ingress -o wide 2>/dev/null || true
  fi
}

check_co_summary() {
  local degraded
  degraded=$(oc get co --no-headers 2>/dev/null | awk '$4 == "True" {print $1}' | tr '\n' ' ')
  if [[ -z "${degraded// /}" ]]; then
    ok "No ClusterOperators DEGRADED=True"
  else
    warn "DEGRADED operators: $degraded"
  fi
}

# --- main ---
wait_nodes_ready || true
check_api
check_machine_approver
echo

if [[ "$APPROVE_CSR" -eq 1 ]]; then
  approve_kubelet_csrs
  # Second pass (kubelet may submit serving CSR after client)
  sleep 8
  approve_kubelet_csrs
else
  info "--no-approve: listing Pending CSRs only"
  oc get csr 2>/dev/null | awk 'NR==1 || /Pending/' || true
fi
echo

info "Waiting briefly for workloads after CSR…"
sleep 10
check_ingress
check_co_summary
echo

pending_left=$(oc get csr --no-headers 2>/dev/null | awk '$NF == "Pending" {c++} END{print c+0}')
if [[ "$pending_left" -eq 0 ]]; then
  ok "CSR queue clear"
else
  warn "$pending_left Pending CSR(s) remain — re-run this script or inspect: oc get csr"
  oc get csr 2>/dev/null | awk 'NR==1 || /Pending/' || true
fi

echo
info "PASS=$PASS WARN=$WARN FAIL=$FAIL"
info "Watch tip: watch -n 5 'oc get node; echo; oc get co; echo; oc get csr | grep Pending || echo CSR:none; oc get pods -n openshift-ingress'"
info "Do not restart kubelet to fix ingress — prefer: oc delete pod -n openshift-ingress -l ingresscontroller.operator.openshift.io/deployment-ingresscontroller=default"

if [[ "$WATCH" -eq 1 ]]; then
  watch -n 5 'oc get node; echo; oc get co; echo; oc get csr | grep Pending || echo CSR:none; oc get pods -n openshift-ingress -o wide; curl -k -s -o /dev/null -w "console %{http_code}\n" '"${APPS_CHECK_URL}"' 2>/dev/null || echo console down'
fi

if [[ "$FAIL" -gt 0 ]]; then
  exit 1
fi
exit 0
