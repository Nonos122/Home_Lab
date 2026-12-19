# Docker LXC

Docker runs applications in containers, so each app comes with everything it needs and doesn't interfere with the others. I run Docker inside its own LXC container on Proxmox, which keeps it separate from my other services.

## How I run it

- Docker is installed inside an **LXC container** on Proxmox.

<!-- TODO: add the OS of the container, whether nesting/keyctl are enabled, and if you use Portainer or plain docker compose -->

## What runs on it

<!-- TODO: list the apps running here -->

## Notes

- Running Docker inside an LXC needs the container's **nesting** feature turned on in Proxmox (Options → Features).

[← Back to Self-Hosted Services](README.md)
