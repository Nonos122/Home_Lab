# Home Lab

This repo documents my home lab and everything I'm doing with it. It's currently living in my closet.

After a couple of months of setup, I'm now self-hosting my own services (cloud storage, photos, remote access) and using the lab for school labs and bigger projects. Everything is organized into the folders below.

<p align="center">
  <img width="450" alt="Home lab rack" src="https://github.com/user-attachments/assets/43039e33-c317-4962-9b38-db3330934c5a" />
</p>

## Contents

- [Projects](#projects)
- [Self-hosted services](#self-hosted-services)
- [Hardware](#hardware)
- [Repo layout](#repo-layout)

## Projects

| Project | What it is |
|---|---|
| [Offline Patch Pipeline](Projects/Offline_Patch_Pipeline/) | Automated software upgrades for an isolated network with no internet, using Jenkins, Gitea, Artifactory and Ansible, with staging first, an approval gate and automatic rollback |
| [Computer Security Labs](Projects/Computer_Security/) | Labs from my computer security class, run on this lab |

## Self-hosted services

Everything runs on Proxmox. See [Self_Hosting](Self_Hosting/) for how each one is set up.

| Service | What I use it for | Runs as |
|---|---|---|
| [NetBird](Self_Hosting/netbird.md) | Private VPN to reach the lab from anywhere, without opening ports on my router | LXC + client on the Proxmox host |
| [Nextcloud](Self_Hosting/nextcloud.md) | My own cloud storage | LXC |
| [Immich](Self_Hosting/immich.md) | Photo and video backup | LXC |
| [Docker](Self_Hosting/docker-lxc.md) | Running containerized apps | LXC |
| Pi-hole | Network-wide ad blocking and DNS | – |

## Hardware

> **Note:** Most of this was bought before RAM prices went up, so it was a lot cheaper at the time.

**Main server: Dell PowerEdge R730xd**
- 2x Intel Xeon E5-2690 v4 @ 2.6 GHz (28 cores / 56 threads total)
- 128 GB DDR4 RAM
- 4x 1.2 TB 10K SAS drives
- Runs Proxmox VE

**Other hardware**
- Raspberry Pi 5 (8 GB)
- TecMojo 12U rack
- TP-Link 24-port unmanaged gigabit switch
- PDU and UPS
- Basic monitor, keyboard and mouse (an old set)
- Cable management

| Item | Link |
|---|---|
| Server (Dell PowerEdge R730xd) | https://www.amazon.com/dp/B092SNZG3V |
| Switch (TP-Link 24-Port Gigabit) | https://www.amazon.com/dp/B0779R9LJ3 |
| Patch Cables (Rapink Cat6) | https://www.amazon.com/dp/B0BXSN6ZPR |
| PDU Power Strip (HHSOET) | https://www.amazon.com/dp/B0DXKB3PH5 |
| Rack (TecMojo 12U) | https://www.amazon.com/dp/B0CSJR2RZB |
| Monitor (Sansui 24") | https://www.amazon.com/dp/B0CD253J1Q |
| VGA to VGA Cable (Pasow) | https://www.amazon.com/dp/B08B64KM93 |
| Raspberry Pi 5 (8GB, Vilros kit) | https://www.amazon.com/dp/B0D232HN74 |

## Repo layout

```text
Home_Lab/
├── README.md                  this page
├── Projects/
│   ├── Offline_Patch_Pipeline/
│   └── Computer_Security/
└── Self_Hosting/
    ├── README.md              index of services
    ├── netbird.md
    ├── nextcloud.md
    ├── immich.md
    └── docker-lxc.md
```
