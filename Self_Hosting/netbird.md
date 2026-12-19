# NetBird

NetBird is a private mesh VPN built on WireGuard. Every device I add gets a private address, and they can reach each other directly from anywhere, without opening any ports on my home router.

## How I run it

- NetBird runs in its own **LXC container**, and the **NetBird client is also installed on the Proxmox host**, so I can reach the Proxmox web UI and console remotely.
- My laptop and PC run the NetBird client too.

<!-- TODO: add whether you use NetBird's cloud service or self-host the management server, and which networks you route -->

## How I use it

- **Remote access while traveling.** I connect to NetBird, then SSH into my lab or open the Proxmox web UI, the same as if I were home.
- **No port forwarding.** Nothing in the lab is exposed to the internet directly.
- **Isolated networks stay isolated.** For my [Offline Patch Pipeline](../Projects/Offline_Patch_Pipeline/) project, the isolated lab network is never added as a NetBird route. The only way into it is still through that project's bastion host.

## Notes

- If SSH ever breaks while I'm away, I can still reach the Proxmox web UI over NetBird and use a container's console as a backup.

[← Back to Self-Hosted Services](README.md)
