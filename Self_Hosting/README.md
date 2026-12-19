# Self-Hosted Services

These are the services I run for myself on my Proxmox server. Each one runs in its own LXC container, so they stay separate and I can back up, restore or rebuild one without touching the others.

| Service | What I use it for | Runs as |
|---|---|---|
| [NetBird](netbird.md) | Private VPN to reach the lab from anywhere, without opening ports on my router | LXC + client on the Proxmox host |
| [Nextcloud](nextcloud.md) | My own cloud storage | LXC (Alpine Linux) |
| [Immich](immich.md) | Photo and video backup | LXC |
| [Docker](docker-lxc.md) | Running containerized apps | LXC |

[← Back to Home Lab](../README.md)
