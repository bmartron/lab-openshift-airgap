# Deploy backlog (lab)

Open follow-ups — not blocking the current stage retest.

## Registry namespace `ocp4-422`

- Rename / rework the mirror project path currently hardcoded as `ocp_mirror_namespace: ocp4-422` (historical 4.22 name).
- Decide a stable naming scheme independent of the first OCP major (e.g. cluster- or lab-based), then update `platform.yml`, ICS paths, and day-2 docs.

## Fully disconnected prerequisites

- Offline path where all prerequisites are downloaded **before** air-gap (clients: `oc`, `openshift-install`, optional/patched `oc-mirror`, pull-secret, imageset content / tar, RHEL DVD or packages).
- Document Mac → bastion / media transfer and skip any online fetch in stages 03–04 when offline mode is set.
