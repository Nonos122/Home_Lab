# Offline Patch Pipeline

An automated software upgrade pipeline for an **isolated network with no internet access**, built in my Proxmox home lab. It mirrors how defense and other closed programs have to patch servers to fix cyber findings: approved versions are brought in through one controlled door, verified at every step, stored in a trusted repository, and deployed with staging first, a human approval gate, and automatic rollback.

**Stack:** Proxmox · Rocky Linux · Ubuntu · Gitea · Jenkins · JFrog Artifactory OSS · Ansible · PostgreSQL · firewalld · NetBird

![Lab layout](docs/images/architecture.png)

## What it does

When a version is approved, I start the Jenkins pipeline with **Build with Parameters** (the version and the finding it fixes). Jenkins then:

1. **Validates the request.** The version must be listed in the upgrade sheet ([`vars/node_exporter.yml`](pipeline/vars/node_exporter.yml)) with its SHA-256.
2. **Verifies the artifact.** It compares the SHA-256 Artifactory stored against the approved value.
3. **Checks the playbook syntax.**
4. **Records the versions running before** the upgrade.
5. **Upgrades staging** with Ansible. If any health check fails, the playbook **rolls back automatically** and the build goes red.
6. **Waits for a person to approve production.** The build log records who approved and when.
7. **Upgrades production.**
8. **Archives the evidence:** versions before and after, Artifactory's record of the file, and the full staging and production logs.

## Security design

- **One door in.** Only the bastion touches both networks. Kernel forwarding *and* firewalld forwarding are both off (defense in depth), and SSH is key-only with no root login.
- **No route out.** Machines on `10.50.0.0/24` have no gateway. Pinging the internet fails with "Network is unreachable."
- **Chain of custody.** Every package is checked four times: against the vendor's published checksums, again on the bastion, by Artifactory on upload, and by the pipeline before deploying.
- **Least privilege.** Separate accounts and tokens for every job. Jenkins can only *read* the repo and *download* packages. The targets never talk to Artifactory and never hold a token.
- **Host keys stay checked.** Jenkins trusts the targets' SSH host keys explicitly instead of turning host key checking off.

## Tests

| Test | Expected | Result |
|---|---|---|
| Upgrade 1.12.1 → 1.13.1 | Staging, approval, production | Passed, both targets on 1.13.1 |
| Rollback (simulated failure on staging) | Staging rolls back, production untouched | Failed at staging as expected, rolled back |
| Unapproved version (9.9.9) | Stops before touching any server | Failed at Validate request as expected |
| Re-run with nothing to change | `changed=0` | Passed (playbook is idempotent) |

## Repo layout

```text
Offline_Patch_Pipeline/
├── README.md                     this page
├── docs/
│   ├── lab-guide.md              full step-by-step guide, including troubleshooting
│   └── images/                   screenshots and the architecture diagram
├── pipeline/                     the files in the Gitea repo that Jenkins runs
│   ├── Jenkinsfile
│   ├── ansible.cfg
│   ├── inventory.ini
│   ├── node_exporter.yml         install / upgrade / rollback playbook
│   ├── vars/node_exporter.yml    upgrade sheet: approved versions and checksums
│   └── templates/node_exporter.service.j2
├── config/                       supporting configs from the guide
│   ├── bastion/                  sysctl (no forwarding) and sshd hardening
│   ├── gitea/                    systemd unit and offline settings
│   ├── targets/                  netplan, cloud-init, ansible sudoers
│   ├── artifactory/              PostgreSQL and system.yaml snippets
│   └── ssh/                      ~/.ssh/config for tunnels and jump hosts
└── scripts/
    ├── download-and-verify.sh    run on an internet-connected computer
    └── upload-to-artifactory.sh  run on the bastion
```

## The lab

| Machine | Role | Type | OS | IP |
|---|---|---|---|---|
| bastion | The only way in: SSH jump host and file transfer | LXC | Rocky Linux 10 | 10.50.0.10 (+ home LAN) |
| gitea | Git server for playbooks and the Jenkinsfile | LXC | Rocky Linux 10 | 10.50.0.20 |
| jenkins | Runs the pipeline; Ansible control node | VM | Rocky Linux 10 | 10.50.0.30 |
| artifactory | Approved packages and checksums | VM | Rocky Linux 9 | 10.50.0.40 |
| target-01 | Staging server | VM | Ubuntu 24.04 | 10.50.0.101 |
| target-02 | Production server | VM | Ubuntu 24.04 | 10.50.0.102 |

## Read the full guide

**[docs/lab-guide.md](docs/lab-guide.md)** covers the whole build: the plan, network isolation, each machine, connecting the tools, the three phases, every problem I hit along the way, lessons learned, and future improvements.

## Notes

- No real passwords or tokens are in this repo. Credentials live in Jenkins' credential store, and tokens are entered with `read -s` so they never end up in shell history.
- The Artifactory free (OSS) edition has no Debian repository, so packages live in a Generic repository and the playbook checks the SHA-256 itself.

[← Back to Home Lab](../../README.md)
