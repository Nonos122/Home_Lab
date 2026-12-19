# Offline Patch Pipeline: Lab Guide

*Noah Tugwell*

## Abstract

This lab is a guide for building an automated upgrade pipeline on an isolated network, like the ones used on defense programs where servers can't reach the internet. Software on these networks still has to be upgraded every few months to fix cyber findings, so updates can't come from apt. Instead, approved versions are brought into the network and pushed out from a trusted repository.

Using Proxmox, I build an isolated network with two Ubuntu target VMs that have no internet access. Gitea stores the Ansible playbooks and pipeline code, Artifactory stores the approved software packages and their checksums, and Jenkins runs the pipeline. When a new version is approved, I start the Jenkins pipeline with the version and the finding it fixes. Jenkins checks that the version is approved, verifies its checksum in Artifactory, uses Ansible to upgrade the staging server, checks that it still works, waits for my approval, upgrades production, and rolls back automatically if something fails.

## Plan

### Network

vmbr1 is a bridge in Proxmox that the VMs for this project will use. When I set it up, it will have no physical port, no IP address on the Proxmox host, and no NAT rules. Without these, the host can't route traffic between vmbr1 and my home network, so the VMs on it can't reach the internet or my LAN. The VMs will also be set up without a gateway. The VMs will use the subnet `10.50.0.0/24`, which doesn't overlap with my home network (`192.168.0.0/24`) or NetBird (`100.64.0.0/10`).

The bastion is the one planned exception. It's the only machine connected to both networks, and it's there on purpose as the single controlled way in.

![Figure 1: Lab layout. Every connection from my PC goes through the bastion.](images/architecture.png)
*Figure 1: Lab layout. Every connection from my PC goes through the bastion.*

### VMs and LXCs

| Name | Role | Type | IP | CPU / RAM / Disk | Networks |
|---|---|---|---|---|---|
| bastion | The only way in: SSH jump host and file transfer | LXC | 10.50.0.10 | 1 / 1 GB / 16 GB | vmbr0 and vmbr1 |
| gitea | Stores playbooks, Jenkinsfile, configs | LXC | 10.50.0.20 | 2 / 2 GB / 20 GB | vmbr1 |
| jenkins | Runs the pipeline; also the Ansible control node | VM | 10.50.0.30 | 4 / 4 GB / 40 GB | vmbr1 |
| artifactory | Stores approved packages and checksums | VM | 10.50.0.40 | 4 / 8 GB / 100 GB | vmbr1 |
| target-01 | Staging server (upgraded first) | VM | 10.50.0.101 | 2 / 2 GB / 32 GB | vmbr1 |
| target-02 | Production server (upgraded after approval) | VM | 10.50.0.102 | 2 / 2 GB / 32 GB | vmbr1 |

**Bastion** – This is the container that touches both networks. It's the single door that lets updates and information into the isolated network, while keeping the outside world from getting access to it. When a new version of a product comes out, I download it on my PC, copy it to the bastion, and upload it to Artifactory from there. I also use the bastion as an SSH jump host to reach the web pages for Jenkins, Gitea, and Artifactory through SSH tunnels. Since it's the only machine connected to both networks, it's the one I have to lock down the most. It only allows SSH with keys, and nothing on the isolated network can use it to reach the internet.

**Gitea** – Gitea is a self-hosted Git server, like a private GitHub that runs inside the isolated network. It stores the Ansible playbooks, the Jenkinsfile, the configuration files, and the upgrade information for each product. Every change is saved as a commit, so I can see who changed what and when, and roll back a bad change. Jenkins pulls the latest code from Gitea every time the pipeline runs, so everything comes from one place and the network is easier to manage.

**Jenkins** – This is where the automation happens. Jenkins runs the pipeline, which is a list of steps written in a Jenkinsfile stored in Gitea. The pipeline checks that the requested version is approved, verifies its checksum in Artifactory, tests the playbook, upgrades the staging server first, checks that it still works, waits for me to approve, and then upgrades production. If any step fails, the pipeline stops. Jenkins also saves logs of every run, which shows proof that an upgrade happened.

**Ansible** – Ansible is installed on the Jenkins VM and is the tool that actually makes changes on the targets. It connects to them over SSH and follows the steps in the playbooks: copy the verified package to the target, install it, install the service file, restart the service, check its health, and roll back if the health check fails. Ansible playbooks describe what the end state should be, so running them twice doesn't break anything.

**Artifactory** – Artifactory is the trusted storage for the software packages, and it takes the place of the internet for the isolated network. Approved versions get uploaded here from the bastion. Jenkins downloads them with a read-only account, and Ansible copies the verified file to the targets, so the targets never talk to Artifactory or hold a token. Artifactory records a checksum for every file, so the pipeline can prove that the package being installed is exactly the one that was approved and wasn't changed or corrupted along the way. It also keeps older versions so I can roll back if an upgrade goes wrong.

**Targets** – These are two Ubuntu VMs that act like real servers on a program. target-01 is the staging server, which gets upgraded first so problems show up before they reach production. target-02 is the production server, and it only gets upgraded after staging passes and I approve. They're full VMs instead of containers so I can test kernel upgrades and reboots like on real servers.

### Getting software in and reaching the web pages

Nothing on the isolated network can reach the internet, so new software comes in by hand. I download it on an internet-connected computer, verify it, copy it to the bastion, verify it again, and upload it to Artifactory from the bastion. To reach the web pages for Jenkins, Gitea, and Artifactory, I use SSH tunnels through the bastion, so my PC never joins the isolated network.

### Accounts and credentials

Every account and token only gets the access it needs. No passwords or tokens are written in any file in the repo.

| Account or token | Where | What it can do | Where it's kept |
|---|---|---|---|
| tugwell | All machines | My admin account, sudo when needed | SSH keys on my PC and laptop |
| ansible | Both targets | Passwordless sudo, key-only login (password locked) | Jenkins credential `ansible-ssh-key` |
| git | Gitea LXC | Runs Gitea, no login password | – |
| artifactory | PostgreSQL on Artifactory VM | Artifactory's database only | Encrypted in `system.yaml` |
| jenkins-vm-push | Gitea token | Read and write repos | Typed when pushing from the Jenkins VM |
| jenkins-read | Gitea token | Read repos | Jenkins credential `gitea-read` |
| deployer | Artifactory | Read and upload to `upgrades-generic-local` only | Token entered on the bastion with `read -s` |
| jenkins-reader | Artifactory | Read `upgrades-generic-local` only | Jenkins credential `artifactory-read` |
| Admin accounts | Gitea, Jenkins, Artifactory | Full admin | Password manager |

## Clean Up

My first step was to clean up my Proxmox environment and remove networks from old labs. I deleted vmbr1, vmbr2, and vmbr4, which were left over from school labs, and vmbr3, which was from my first attempt at this project. Before deleting each bridge, I checked that no VMs or containers were still using it.

![Screenshot 1-1: Old bridges still on the Proxmox host](images/01-old-bridges.png)
*Screenshot 1-1: Old bridges still on the Proxmox host*
![Screenshot 1-2: Bridges cleaned up](images/02-bridges-cleaned.png)
*Screenshot 1-2: Bridges cleaned up*

Next, I cleaned up the iptables NAT rules. I found that the rule for my old NAT network had been added six times, because every time I applied a network change, the post-up line added the rule again without removing the old one. I deleted all the leftover rules so only NetBird's rule remains.

![Screenshot 1-3: Clean iptables rules](images/03-iptables-clean.png)
*Screenshot 1-3: Clean iptables rules*

## Network Setup

Setting up the isolated bridge was easy, because the Proxmox GUI only takes a few steps.

1. Go to Node → System → Network → Create → Linux Bridge.
2. Name it vmbr1. Leave IPv4/CIDR, Gateway, and Bridge ports all blank, and keep Autostart checked.
3. Before applying, check the pending changes. The new vmbr1 block should only have `bridge-ports none`, with no address and no post-up lines.
4. Click Apply Configuration, then run `ip a`. vmbr1 should show up with no IPv4 address.

![Screenshot 2-1: vmbr1 with no IPv4 address](images/04-vmbr1-no-ipv4.png)
*Screenshot 2-1: vmbr1 with no IPv4 address*

The only address on vmbr1 is an IPv6 link-local address that starts with `fe80::`. Linux adds this to every interface automatically. It only works on that bridge and can't be routed anywhere else, so the network is still isolated.

## Setting up the Environment

I built each machine on vmbr0 first, so it had internet while I installed everything, and then moved it to vmbr1. This is a deliberate shortcut for a lab. On a real closed network, everything would have to come in as files through the transfer point.

### Bastion LXC

I chose Rocky Linux for the infrastructure machines (bastion, Gitea, Jenkins, and Artifactory) because it's a free rebuild of RHEL, which is widely used in industry and on defense programs, so it keeps the lab as close to real as possible. I kept the two targets on Ubuntu for now so the upgrade side uses apt, which I already know. Before picking a template, I ran `grep -o -m1 avx2 /proc/cpuinfo` on the Proxmox host to check that my CPU supports AVX2, which Rocky 10 needs to run.

**Specs**

- ID: 300, Hostname: bastion, Pool: dedicated lab pool
- Template: Rocky Linux 10 (amd64)
- Unprivileged: yes (the default)
- Disk: 16 GB, CPU: 1 core, Memory: 1024 MB, Swap: 512 MB
- SSH key: my Fedora PC's public key (`~/.ssh/id_ed25519.pub`)
- net0 → eth0 → vmbr0: static `192.168.0.32/24`, gateway `192.168.0.1`
- net1 → eth1 → vmbr1: static `10.50.0.10/24`, no gateway

Only eth0 has a gateway, so the bastion only has one way out to the internet. I checked that `192.168.0.32` was free by pinging it first and making sure it was outside my router's DHCP range.

After setup, start the container and log in as root. Logging in as root is a security risk, so after updating and making sure OpenSSH is installed, I create a normal user.

**Steps taken**

#### 1. Update the container

```bash
dnf update -y
```

#### 2. Check if OpenSSH is installed

```bash
rpm -q openssh-server
```

If it prints a version, it's installed. If it prints "not installed," install it with:

```bash
dnf install openssh-server -y
```

#### 3. Check if SSH is running

```bash
systemctl status sshd
```

If the status is inactive or dead, run:

```bash
systemctl enable --now sshd
```

This starts SSH now and makes it start automatically on every boot.

#### 4. Add a new user

Logging in as root is a security risk, so I created a normal user for myself. Root can do anything with no confirmation, and on a real team everyone logging in as root means you can't tell who changed what. With a normal user, I only get admin rights when I use sudo, and every sudo command is logged with who ran it.

```bash
useradd -m tugwell
passwd tugwell
usermod -aG wheel tugwell
id tugwell
```

`useradd -m` creates the user and its home directory, and `passwd` sets the password used for sudo. Adding the user to the `wheel` group gives sudo rights on Rocky Linux. The `-a` means append. Without it, `-G` replaces the user's other groups instead of adding to them. `id` checks that the user is in the wheel group.

Then I tested that sudo works by switching to the new user:

```bash
su - tugwell
sudo whoami
```

If it prints `root`, sudo is working. Type `exit` to go back to root.

#### 5. Add my SSH key to the new user

Proxmox only added my public key to root, so I copied it to tugwell. The `.ssh` folder doesn't exist yet, so it has to be created first.

```bash
mkdir /home/tugwell/.ssh
cp /root/.ssh/authorized_keys /home/tugwell/.ssh/authorized_keys
```

Since root created these, root owns them, and SSH won't use a key file owned by the wrong user or with permissions that are too open. So I changed the owner to tugwell and locked down the permissions so only tugwell can access them:

```bash
chown -R tugwell:tugwell /home/tugwell/.ssh
chmod 700 /home/tugwell/.ssh
chmod 600 /home/tugwell/.ssh/authorized_keys
```

Then I tested it from my Fedora PC with `ssh tugwell@192.168.0.32`. It logged me in with my key and didn't ask for tugwell's password.

#### 6. Check that the bastion can't route between networks

The bastion is the only machine connected to both networks, so it must not forward traffic between them. When I checked, `net.ipv4.ip_forward` was set to 1, which means it was allowed to route. I turned forwarding off for IPv4 and IPv6 and made it permanent with a config file:

```bash
echo "net.ipv4.ip_forward = 0" | sudo tee /etc/sysctl.d/99-bastion.conf
echo "net.ipv6.conf.all.forwarding = 0" | sudo tee -a /etc/sysctl.d/99-bastion.conf
sudo sysctl --system
```

I also added the second network device (eth1 on vmbr1, `10.50.0.10/24`) with no gateway. Then I checked that forwarding is 0, that both interfaces have the right IPs, and that there's only one default route, which goes through eth0. After rebooting, the settings stayed the same.

![Screenshot 3-1: sysctl, ip a, and ip route output](images/05-bastion-forwarding-routes.png)
*Screenshot 3-1: sysctl, ip a, and ip route output*

#### 7. Firewall

The Rocky LXC template doesn't come with a firewall, so I installed firewalld:

```bash
sudo dnf install -y firewalld
sudo systemctl enable --now firewalld
```

By default it allowed ssh, cockpit, and dhcpv6-client. The bastion only needs SSH, so I removed the other two. I also turned off zone forwarding, because both of the bastion's interfaces are in the same zone and firewalld was allowing traffic to pass between them.

```bash
sudo firewall-cmd --permanent --remove-service=cockpit
sudo firewall-cmd --permanent --remove-service=dhcpv6-client
sudo firewall-cmd --permanent --zone=public --remove-forward
sudo firewall-cmd --reload
```

Now two separate settings both have to be wrong before traffic could cross between networks: the kernel's `ip_forward` and the firewall's forward setting. That's defense in depth. I made these changes over SSH, which was risky, since a mistake could have locked me out. Next time I'll make firewall changes from the Proxmox console.

![Screenshot 3-2: firewall-cmd --list-all showing only ssh and forward: no](images/06-bastion-firewall.png)
*Screenshot 3-2: firewall-cmd --list-all showing only ssh and forward: no*

### Target VMs (target-01 and target-02)

The two targets act like real servers that get upgraded by the pipeline. I used Ubuntu Server 24.04 for them so the upgrade side uses apt, which I already know. They're full VMs instead of LXC containers, because containers share the Proxmox host's kernel, and I want to be able to test kernel upgrades and reboots like on real servers. target-01 is the staging server, which gets upgraded first, and target-02 is the production server, which only gets upgraded after staging passes.

**Specs**

- IDs: 301 (target-01) and 302 (target-02), Pool: dedicated lab pool
- ISO: Ubuntu Server 24.04
- CPU: 2 cores, Memory: 2048 MiB, Disk: 32 GB
- QEMU Guest Agent: enabled
- Network: built on vmbr0 for internet during setup, then moved to vmbr1
- IPs: `10.50.0.101/24` (target-01) and `10.50.0.102/24` (target-02), no gateway

**Steps taken**

#### 1. Install Ubuntu

During the Ubuntu installer, I checked "Install OpenSSH server" and skipped the featured snaps so the targets stay minimal. After the install, I added my SSH key from my Fedora PC with `ssh-copy-id tugwell@<vm-ip>`.

#### 2. Update and install the guest agent

While the VM still had internet, I updated it and installed the QEMU guest agent. The guest agent lets Proxmox see the VM's IP, shut it down cleanly, and take better snapshots.

```bash
sudo apt update && sudo apt upgrade -y
sudo apt install -y qemu-guest-agent
sudo systemctl enable --now qemu-guest-agent
```

I checked that Proxmox could see the VM from the Proxmox host with `qm guest cmd 301 network-get-interfaces`.

#### 3. Turn off automatic updates

Only my pipeline should upgrade the targets, so I turned off Ubuntu's automatic updates in two places. First, I disabled the service and the two timers that run updates:

```bash
sudo systemctl disable --now unattended-upgrades
sudo systemctl disable --now apt-daily.timer apt-daily-upgrade.timer
```

Then I set both values to "0" in `/etc/apt/apt.conf.d/20auto-upgrades`, so apt won't update on its own even if the timers get turned back on. I checked that no apt timers were left with `systemctl list-timers | grep apt`. Then I rebooted to load the new kernel and took a snapshot.

#### 4. Clone target-01 to make target-02

I made target-02 with a full clone of target-01. A clone copies some things that are supposed to be unique to each machine, so I changed them on target-02 before using it. I did this with target-01 shut down so the two wouldn't conflict.

Change the hostname (and the `127.0.1.1` line in `/etc/hosts`):

```bash
sudo hostnamectl set-hostname target-02
```

Make a new machine-id. Ubuntu uses this for DHCP, so two VMs with the same ID can get the same IP:

```bash
sudo truncate -s 0 /etc/machine-id
sudo rm -f /var/lib/dbus/machine-id
sudo systemd-machine-id-setup
```

Make new SSH host keys so the two servers don't have the same fingerprint:

```bash
sudo rm /etc/ssh/ssh_host_*
sudo dpkg-reconfigure openssh-server
```

After a reboot, I checked that the hostname, machine-id, and IP were all different from target-01.

#### 5. Move the targets to the isolated network

In Proxmox, I changed each VM's network device from vmbr0 to vmbr1. Then, using the Proxmox console (since SSH drops when the IP changes), I edited the netplan file in `/etc/netplan/` to use a static IP with no gateway or DNS:

```yaml
network:
  version: 2
  ethernets:
    ens18:
      dhcp4: false
      addresses: [10.50.0.101/24]
```

I applied it with `sudo netplan try`, which rolls back automatically if the network breaks. Because the installer's network file came from cloud-init, I also stopped cloud-init from overwriting it on boot by creating `/etc/cloud/cloud.cfg.d/99-disable-network-config.cfg` with:

```yaml
network: {config: disabled}
```

#### 6. Test isolation

From each target, I pinged the bastion, the other target, my router, and the internet. The bastion and the other target answered, but my router and the internet failed with "Network is unreachable." That means the VMs have no route out of the isolated network at all, because they have no gateway.

![Screenshot 4-1: target-01 isolation test](images/07-target-01-isolation.png)
*Screenshot 4-1: target-01 isolation test*
![Screenshot 4-2: target-02 isolation test](images/08-target-02-isolation.png)
*Screenshot 4-2: target-02 isolation test*

#### 7. SSH through the bastion

Since my PC isn't on the isolated network, I reach the targets by jumping through the bastion:

```bash
ssh -J tugwell@192.168.0.32 tugwell@10.50.0.101
```

My PC connects to the bastion, and the bastion passes the connection to the target. My SSH key is still checked by the target itself. Both targets worked. I took snapshots of both VMs after this.

### Gitea LXC

Gitea is a self-hosted Git server that stores the Ansible playbooks, Jenkinsfile, and config files for the pipeline.

**Specs**

- Template: Rocky Linux 10, Pool: dedicated lab pool, Unprivileged
- Built on vmbr0, then moved to vmbr1: `10.50.0.20/24`, no gateway
- Database: SQLite3

**Steps taken**

#### 1. Base setup

Same as the bastion: update, check SSH, create tugwell in the wheel group, and copy my SSH key.

#### 2. Install Git and create a git user

Gitea needs Git installed, and it runs as its own system account instead of root.

```bash
sudo dnf install -y git
sudo groupadd --system git
sudo adduser --system --shell /bin/bash --comment 'Git Version Control' \
  --gid git --home-dir /home/git --create-home git
```

#### 3. Download Gitea and verify the checksum

Gitea isn't in Rocky's repos, so I downloaded the binary and its checksum file, then checked that the file wasn't changed. This is the same check my pipeline does automatically later.

```bash
VER=28.4.0
curl -LO https://dl.gitea.com/gitea/$VER/gitea-$VER-linux-amd64
curl -LO https://dl.gitea.com/gitea/$VER/gitea-$VER-linux-amd64.sha256
sha256sum -c gitea-$VER-linux-amd64.sha256
sudo mv gitea-$VER-linux-amd64 /usr/local/bin/gitea
sudo chmod +x /usr/local/bin/gitea
```

<!-- TODO: add Screenshot 5-1: sha256sum -c printing OK for the Gitea binary -->

#### 4. Create Gitea's folders

```bash
sudo mkdir -p /var/lib/gitea/{custom,data,log}
sudo chown -R git:git /var/lib/gitea/
sudo chmod -R 750 /var/lib/gitea/
sudo mkdir /etc/gitea
sudo chown root:git /etc/gitea
sudo chmod 770 /etc/gitea
```

`/etc/gitea` is writable for now so the web installer can save the config file. I locked it down after the install.

#### 5. Run Gitea as a service

I created `/etc/systemd/system/gitea.service` from Gitea's example file, with only the settings needed for SQLite, then started it:

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now gitea
```

I also ran `sudo restorecon -v /usr/local/bin/gitea` to fix the binary's SELinux label, since `mv` keeps the old label. It didn't change anything, and `getenforce` showed SELinux is Disabled. LXC containers share the Proxmox host's kernel, and Proxmox uses AppArmor, so SELinux doesn't apply inside them. It does apply on my Jenkins and Artifactory VMs.

#### 6. Firewall

Same as the bastion, but I also opened port 3000 for Gitea's web page:

```bash
sudo firewall-cmd --permanent --add-port=3000/tcp
```

#### 7. Web installer

I opened Gitea in my browser and chose SQLite3 as the database. I set the website URL to Gitea's future isolated address, `http://10.50.0.20:3000/`, so clone links would be right after the move. I required sign-in to view pages, kept self-registration off, turned off the update checker since the network has no internet, and created my admin account.

The installer didn't have offline options, so I added them to `/etc/gitea/app.ini` myself and restarted Gitea:

```ini
[server]
OFFLINE_MODE = true

[picture]
DISABLE_GRAVATAR = true
ENABLE_FEDERATED_AVATAR = false
```

Then I locked the config so Gitea can read it but not change it:

```bash
sudo chmod 750 /etc/gitea
sudo chmod 640 /etc/gitea/app.ini
```

#### 8. Move to the isolated network

Since it's an LXC, I changed the network in Proxmox: bridge vmbr1, IP `10.50.0.20/24`, no gateway. When I tested with ping, I got "Operation not permitted," because ping needs a permission that doesn't work in unprivileged containers. `sudo ping` works. The bastion answered, and 8.8.8.8 was unreachable.

#### 9. Reach Gitea from my PC

I opened an SSH tunnel through the bastion:

```bash
ssh -L 3000:10.50.0.20:3000 tugwell@192.168.0.32
```

Then I opened `http://localhost:3000` on my PC, and Gitea loaded. My PC reaches Gitea through the bastion without ever joining the isolated network.

![Screenshot 5-2: Gitea through the SSH tunnel](images/09-gitea-through-tunnel.png)
*Screenshot 5-2: Gitea through the SSH tunnel*

### Artifactory VM

Artifactory is the trusted storage for the software packages. It takes the place of the internet for the isolated network, and it records a checksum for every file.

**Specs**

- ID: 304, Name: artifactory, Pool: dedicated lab pool
- OS: Rocky Linux 9.9 (minimal), Artifactory OSS 7.161.26
- CPU: 4 cores, Memory: 8192 MiB, Disk: 100 GB, QEMU Guest Agent on
- Built on vmbr0, then moved to vmbr1: `10.50.0.40/24`, no gateway
- Database: PostgreSQL 16

**Why Rocky 9 instead of 10**

JFrog's supported OS list only includes RHEL 8 and 9, so I used Rocky 9 for this VM even though the rest of my Rocky machines use 10. On real programs, running software on an OS the vendor doesn't support can block approvals. I verified the Rocky 9.9 ISO's SHA-256 checksum when uploading it to Proxmox. My first upload failed because I pasted the checksum line for the wrong ISO, and Proxmox rejected it, which showed the check working.

**Limitation of the free edition**

The free OSS edition only supports Maven, Gradle, Ivy, SBT, and Generic repositories, so there's no Debian (apt) repository. Instead, I store the packages in a Generic repository, and the pipeline downloads a specific file, checks its checksum, and installs it. That makes the checksum check a clear step in the playbook. The free edition also doesn't include Xray, JFrog's security scanner. A checksum proves a file wasn't changed, but Xray would also check whether it's safe.

**Steps taken**

#### 1. Install Rocky 9 and prep the VM

I chose Minimal Install, created tugwell as an administrator, and left SELinux enforcing. After install, I updated, added my SSH key with `ssh-copy-id`, installed the QEMU guest agent, set the hostname, and checked that `getenforce` says Enforcing. This is the first machine where SELinux is actually on, since LXC containers can't use it. Rocky doesn't install updates on its own by default (`dnf-automatic` isn't installed), but I turned off the timer that refreshes package lists, since it would fail on the isolated network:

```bash
sudo systemctl disable --now dnf-makecache.timer
```

#### 2. Download and verify Artifactory

```bash
curl -g -L -O -J 'https://releases.jfrog.io/artifactory/artifactory-rpms/jfrog-artifactory-oss/jfrog-artifactory-oss-[RELEASE].rpm'
```

The download site is itself an Artifactory server, which sends each file's checksum in a header. I compared it to the file I downloaded:

```bash
curl -sI https://releases.jfrog.io/artifactory/artifactory-rpms/jfrog-artifactory-oss/jfrog-artifactory-oss-7.161.26.rpm \
  | grep -i x-checksum-sha256
sha256sum jfrog-artifactory-oss-7.161.26.rpm
```

#### 3. Install and start Artifactory

```bash
sudo dnf install -y ./jfrog-artifactory-oss-7.161.26.rpm
sudo systemctl enable --now artifactory
```

Unlike Gitea, the RPM created the user, folders, and service for me.

#### 4. Troubleshooting: Artifactory requires PostgreSQL

Artifactory never finished starting. The main log only showed services waiting on each other, so I searched the individual service logs for errors:

```bash
sudo grep -iE 'error|exception|fatal' /opt/jfrog/artifactory/var/log/artifactory-service.log | tail -20
```

The real error was "Cannot start the application with a database other than PostgreSQL." Current versions of Artifactory require PostgreSQL. I installed it:

```bash
sudo dnf module enable -y postgresql:16
sudo dnf install -y postgresql-server
sudo postgresql-setup --initdb
sudo systemctl enable --now postgresql
```

In `psql`, I created an `artifactory` user and an `artifactory` database. I used a separate service account instead of my own user, so the password can only access Artifactory's database.

It still failed with "Ident authentication failed." On Rocky, PostgreSQL uses ident for local network connections by default, which checks the Linux username instead of a password. I changed the two `host all all` lines in `/var/lib/pgsql/data/pg_hba.conf` from `ident` to `scram-sha-256`. At first I changed the replication lines by mistake, and I caught it by checking the file with grep.

Then I pointed Artifactory at the database in `/opt/jfrog/artifactory/var/etc/system.yaml`:

```yaml
shared:
  database:
    type: postgresql
    driver: org.postgresql.Driver
    url: "jdbc:postgresql://localhost:5432/artifactory"
    username: artifactory
    password: "********"
```

I tested each layer on its own. First the database login (`psql -h 127.0.0.1 -U artifactory -d artifactory`), then Artifactory (`curl http://localhost:8082/artifactory/api/system/ping` returned OK), then all of its services:

```bash
curl -s http://localhost:8082/router/api/v1/system/health
```

All nine internal services showed HEALTHY.

<!-- TODO: add Screenshot 6-1: Artifactory health check with all services HEALTHY -->

#### 5. Firewall

```bash
sudo firewall-cmd --permanent --add-port=8082/tcp
sudo firewall-cmd --permanent --remove-service=cockpit
sudo firewall-cmd --permanent --remove-service=dhcpv6-client
sudo firewall-cmd --permanent --zone=public --remove-forward
sudo firewall-cmd --reload
```

#### 6. Setup wizard and repository

I logged in as admin and changed the password. I skipped the proxy, since Artifactory only holds files I upload myself. I set the Custom Base URL to `http://10.50.0.40:8082` under Administration → General → Settings. Then I created a local Generic repository called `upgrades-generic-local`. Files are stored as `<product>/<version>/<file>`, so the pipeline always knows where to find them.

#### 7. Move to the isolated network

I took a snapshot, changed the bridge to vmbr1, and set the static IP from the Proxmox console with NetworkManager:

```bash
sudo nmcli con mod ens18 ipv4.method manual ipv4.addresses 10.50.0.40/24
sudo nmcli con mod ens18 ipv4.gateway ""
sudo nmcli con mod ens18 ipv4.dns ""
sudo nmcli con up ens18
```

The bastion answered pings, and 8.8.8.8 was unreachable. From my PC, I opened a tunnel through the bastion and logged in at `http://localhost:8082`:

```bash
ssh -L 8082:10.50.0.40:8082 tugwell@192.168.0.32
```

### Jenkins VM

Jenkins runs the pipeline, and it's also the Ansible control node.

**Specs**

- ID: 305, Name: jenkins, Pool: dedicated lab pool
- OS: Rocky Linux 10.3 (minimal), Java 21
- CPU: 4 cores (type: host), Memory: 4096 MiB, Disk: 40 GB, QEMU Guest Agent on
- Built on vmbr0, then moved to vmbr1: `10.50.0.30/24`, no gateway

**Steps taken**

#### 1. Fix a kernel panic on boot

The installer crashed with "Kernel panic – Attempted to kill init." Rocky 10 needs a CPU with x86-64-v3 features (AVX2). My CPU has them, which is why the Rocky 10 containers worked, since containers use the host CPU directly. VMs only see the virtual CPU Proxmox gives them, and the default type (x86-64-v2-AES) hides those features. Setting Hardware → Processors → Type to `host` fixed it.

#### 2. Install Java and Jenkins

```bash
sudo curl -o /etc/yum.repos.d/jenkins.repo https://pkg.jenkins.io/rpm-stable/jenkins.repo
sudo dnf install -y fontconfig java-21-openjdk
sudo dnf install -y jenkins
sudo systemctl enable --now jenkins
```

When dnf asked to import the Jenkins GPG key, I accepted it. That's how dnf checks that the package really came from the Jenkins project.

#### 3. Firewall

Opened port 8080, removed cockpit and dhcpv6-client, and turned off zone forwarding, the same way as the other machines.

#### 4. Setup wizard and plugins

Plugins can't easily be installed once Jenkins is offline, so I installed everything while it had internet. I picked the suggested plugins plus SSH Agent in the wizard. Gitea, Ansible, Pipeline Utility Steps, and HTTP Request weren't in the wizard's list, so I added them under Manage Jenkins → Plugins. I set the Jenkins URL to `http://10.50.0.30:8080/` and turned off anonymous usage statistics.

#### 5. Install Ansible

```bash
sudo dnf install -y ansible-core
sudo ansible-galaxy collection install -p /usr/share/ansible/collections ansible.posix community.general
```

I installed the collections to the system-wide path, because Jenkins runs as its own `jenkins` user and wouldn't see collections in my home folder.

#### 6. Turn off background updates and move to the isolated network

I turned off `dnf-makecache.timer`, took a snapshot, and moved the VM to vmbr1 at `10.50.0.30/24` with no gateway. The bastion and targets answered pings, 8.8.8.8 was unreachable, and Jenkins loaded through an SSH tunnel from my PC.

## Remote Access and SSH Hardening

I wanted to reach the lab while traveling without exposing it to the internet, so I didn't port-forward anything on my router. Instead, I use NetBird, a private mesh VPN I already run, to reach the bastion. The isolated network (`10.50.0.0/24`) is never added as a NetBird route, so the only way into it is still through the bastion.

I created an SSH key with a passphrase on my laptop and added it to the bastion. Then I turned off password logins and root logins with a config file at `/etc/ssh/sshd_config.d/00-bastion.conf`:

```text
PermitRootLogin no
PasswordAuthentication no
```

I checked the config with `sshd -t` and `sshd -T` before restarting SSH, and tested from a second terminal on both computers before closing my original session. Finally, I tested from my laptop on a phone hotspot to make sure it worked from outside my home network.

To make the tunnels easy to open, I saved them in `~/.ssh/config` on my PC and laptop, so `ssh lab` opens all three web pages at once:

```text
Host lab
    HostName 192.168.0.32
    User tugwell
    LocalForward 8080 10.50.0.30:8080
    LocalForward 3000 10.50.0.20:3000
    LocalForward 8082 10.50.0.40:8082
```

## Connecting the Tools

With all six machines built, the next step was getting them to work together: Ansible on the Jenkins VM needed to log in to the targets, my code needed to live in Gitea, and Jenkins needed to pull that code and run it.

**Steps taken**

#### 1. Create an ansible user on the targets

On both targets, I made a dedicated user for automation instead of using my own account:

```bash
sudo useradd -m -s /bin/bash ansible
sudo passwd ansible
```

Ansible needs admin rights to install packages, and an automated run can't type a password, so I let this user use sudo without one:

```bash
echo 'ansible ALL=(ALL) NOPASSWD: ALL' | sudo tee /etc/sudoers.d/ansible
sudo chmod 440 /etc/sudoers.d/ansible
sudo visudo -c
```

`visudo -c` checks the sudo config for mistakes. A broken sudoers file can lock you out of sudo completely, so I always check after changing it.

#### 2. Make an automation SSH key

On the Jenkins VM, I made a separate key just for automation:

```bash
ssh-keygen -t ed25519 -f ~/.ssh/ansible_ed25519 -C "ansible@jenkins"
```

Unlike my personal keys, this one has no passphrase, because nobody is there to type it during a pipeline run. It's protected in other ways instead: it only works for the limited ansible user, and it's stored in Jenkins' credentials.

I copied the public key to both targets and tested that it logs in and gets sudo with no password prompts:

```bash
ssh-copy-id -i ~/.ssh/ansible_ed25519.pub ansible@10.50.0.101
ssh-copy-id -i ~/.ssh/ansible_ed25519.pub ansible@10.50.0.102
ssh -i ~/.ssh/ansible_ed25519 ansible@10.50.0.101 'sudo whoami'
```

Once the key worked, I locked the ansible user's password on both targets with `sudo passwd -l ansible`, so the account can only be used with the key.

#### 3. Inventory and first Ansible test

I made a project folder, `~/upgrade-pipeline`, with an inventory file that splits the targets into staging and production:

```ini
[staging]
target-01 ansible_host=10.50.0.101

[production]
target-02 ansible_host=10.50.0.102

[targets:children]
staging
production

[targets:vars]
ansible_user=ansible
```

I also added an `ansible.cfg` with `inventory = inventory.ini`, so I don't have to type `-i` every time. Then I tested:

```bash
ansible targets -m ping
ansible targets -m command -a "whoami" --become
```

Both targets answered "pong" and "root." Ansible's ping isn't a network ping. It logs in over SSH and runs a small Python check, so it proves SSH, the key, and Python all work.

<!-- TODO: add Screenshot 7-1: ansible ping and become on both targets -->

For my own manual runs, I added a `~/.ssh/config` entry on the Jenkins VM that uses the ansible key for the two target IPs. That way I didn't need to put the key path in the inventory, which matters because Jenkins runs as its own user and gets the key a different way.

#### 4. Put the project in Gitea

In Gitea, I created a private repo called `upgrade-pipeline` without initializing it, since I was pushing existing files. I made two access tokens instead of using my password:

- `jenkins-vm-push`: read and write, for pushing from the Jenkins VM
- `jenkins-read`: read only, for Jenkins to pull the code

Jenkins only needs to read the repo, so it gets a read-only token. That's least privilege. Then I pushed the project:

```bash
git init -b main
git add ansible.cfg inventory.ini Jenkinsfile
git commit -m "Add inventory and Ansible config"
git remote add origin http://10.50.0.20:3000/tugwell/upgrade-pipeline.git
git push -u origin main
```

#### 5. First Jenkinsfile

The first pipeline just pings the targets, to prove every connection works:

```groovy
pipeline {
  agent any
  stages {
    stage('Ping targets') {
      steps {
        sshagent(credentials: ['ansible-ssh-key']) {
          sh 'ansible targets -m ping'
        }
      }
    }
  }
}
```

`sshagent` loads the stored SSH key only for the commands inside it, so the key never sits on disk in the workspace.

#### 6. Store credentials in Jenkins

Under Manage Jenkins → Credentials, I added two Global credentials. Global scope lets pipelines use them, while System scope is only for Jenkins itself.

- `ansible-ssh-key`: SSH username with private key, username `ansible`, with the private key from `~/.ssh/ansible_ed25519`
- `gitea-read`: username `tugwell` with the read-only Gitea token as the password

#### 7. Trust the targets' host keys

SSH checks the server's identity too, by comparing its host key to `~/.ssh/known_hosts`. That file is per user, and Jenkins runs as the jenkins user, who had never connected to the targets. A pipeline can't answer "Are you sure you want to continue connecting?", so I loaded the targets' host keys into Jenkins' known_hosts:

```bash
sudo -u jenkins mkdir -p /var/lib/jenkins/.ssh
ssh-keyscan 10.50.0.101 10.50.0.102 | sudo -u jenkins tee -a /var/lib/jenkins/.ssh/known_hosts
```

Many tutorials turn off host key checking instead, but that would let anything pretending to be a target receive my commands and sudo access, so I kept it on.

#### 8. Create the pipeline job

In Jenkins: New Item → Pipeline, then Pipeline script from SCM → Git, with the repo URL, the `gitea-read` credential, branch `*/main`, and script path `Jenkinsfile`.

#### 9. Troubleshooting

- **Failed to connect to repository:** the credential was left on "none." The repo is private, so Jenkins needs the Gitea token.
- **No Jenkinsfile:** my push had failed earlier, and Gitea only had the first commit. I was also running git commands from my home folder instead of the repo folder.
- **"invalid format" loading the key:** the private key pasted into Jenkins was incomplete. Re-pasting the whole key, including the BEGIN and END lines and a line break after END, fixed it.

**Result**

Jenkins pulled the code from Gitea, loaded the SSH key from its credentials, and ran Ansible against both targets on the isolated network. Both answered "pong." Every connection the pipeline needs was working except Artifactory, which was the next step.

![Screenshot 7-2: Build history, with build #4 green after the fixes](images/10-jenkins-build-history.png)
*Screenshot 7-2: Build history, with build #4 green after the fixes*

## Phase 1: Getting Packages into Artifactory

The pipeline needs approved software to install. In a real closed network, new versions are downloaded on an internet-connected computer, checked, brought in through a controlled transfer point, and stored in a trusted repository. This phase does the same thing with Prometheus node_exporter.

**Why node_exporter**

node_exporter is a single program with official SHA-256 checksums, it runs as a systemd service, and it has an easy health check (its metrics page on port 9100). I used two real releases: 1.12.1 as the "old" version and 1.13.1 as the upgrade. That's like a real cyber finding: "1.12.1 is flagged, upgrade to 1.13.1."

**Steps taken**

#### 1. Download and verify on an internet-connected computer

On my laptop, I downloaded both versions and their published checksum files:

```bash
mkdir -p ~/lab-imports && cd ~/lab-imports
for v in 1.12.1 1.13.1; do
  curl -LO https://github.com/prometheus/node_exporter/releases/download/v$v/node_exporter-$v.linux-amd64.tar.gz
  curl -L -o sha256sums-$v.txt https://github.com/prometheus/node_exporter/releases/download/v$v/sha256sums.txt
done
```

Then I checked each file against its checksum list:

```bash
sha256sum -c --ignore-missing sha256sums-1.12.1.txt
sha256sum -c --ignore-missing sha256sums-1.13.1.txt
```

Both printed OK. `--ignore-missing` is needed because each checksum file lists every platform, and I only downloaded Linux amd64.

<!-- TODO: add Screenshot 8-1: checksums OK on the laptop -->

#### 2. Bring the files in through the bastion

I copied the files to the bastion over SSH (through NetBird, since I was traveling):

```bash
ssh tugwell@192.168.0.32 'mkdir -p ~/imports'
scp node_exporter-*.tar.gz sha256sums-*.txt tugwell@192.168.0.32:~/imports/
```

My first try failed with "No such file or directory," because I ran `scp` from the wrong folder and the `*` wildcard only looks in the current directory. Then I verified the checksums again on the bastion. The first check proves the download was genuine, and the second proves nothing changed on the way into the controlled network.

#### 3. Create limited Artifactory accounts

Using the admin account for uploads would be like doing everything as root, so I made two limited users under Administration → User Management → Users, with admin turned off and no roles:

- `deployer`: for me to upload approved files from the bastion
- `jenkins-reader`: for the pipeline to download files

Artifactory has a built-in `readers` group that can read every repository, and it can add new users automatically. I turned off auto-join on that group and made sure neither user was in it.

Then I created a permission called `upgrades-generic` (Administration → User Management → Permissions) that covers only the `upgrades-generic-local` repository:

- `deployer`: Read, Annotate, Deploy/Cache
- `jenkins-reader`: Read only

I generated an access token for each user from the admin account (Administration → User Management → Access Tokens) instead of using their passwords, because a token can be revoked without changing the password.

#### 4. Upload from the bastion

I loaded the deployer token into a variable without it showing on screen or being saved in shell history:

```bash
read -s ART_TOKEN
```

Then I uploaded both versions with Artifactory's REST API, using the folder layout `<product>/<version>/<file>`:

```bash
for v in 1.12.1 1.13.1; do
  curl -u deployer:$ART_TOKEN -T node_exporter-$v.linux-amd64.tar.gz \
    "http://10.50.0.40:8082/artifactory/upgrades-generic-local/node_exporter/$v/node_exporter-$v.linux-amd64.tar.gz"
  echo
done
```

The first upload failed with 403: "User deployer is not permitted to deploy." A 403 means Artifactory knew who I was but I wasn't allowed to do it. A 401 would have meant the login itself failed. When I checked the Permissions page, I found that I had never actually created the `upgrades-generic` permission. After creating it, the upload worked.

#### 5. Check the chain of custody

Artifactory's upload response includes the SHA-256 it stored, and both matched my bastion checksums exactly:

| Version | Bastion sha256sum | Artifactory stored |
|---|---|---|
| 1.12.1 | b51d8a76...084e63 | b51d8a76...084e63 |
| 1.13.1 | 5c00c523...6477 | 5c00c523...6477 |

Each file was verified at three handoffs: on my laptop against the published checksums, on the bastion after transfer, and in Artifactory on upload. Artifactory also recorded `"createdBy": "deployer"`, so there's a record of who uploaded each file.

<!-- TODO: add Screenshot 8-2: upload response showing the stored SHA-256 -->

#### 6. Test the read-only account

From the Jenkins VM, I tested that `jenkins-reader` can download but can't upload:

```bash
read -s ART_READ
curl -s -u jenkins-reader:$ART_READ -o /tmp/ne.tar.gz \
  http://10.50.0.40:8082/artifactory/upgrades-generic-local/node_exporter/1.13.1/node_exporter-1.13.1.linux-amd64.tar.gz
sha256sum /tmp/ne.tar.gz
curl -u jenkins-reader:$ART_READ -T /tmp/ne.tar.gz \
  http://10.50.0.40:8082/artifactory/upgrades-generic-local/test/should-fail.tar.gz
```

The download's checksum matched, and the upload was rejected with 403. That proves Jenkins can reach Artifactory over the isolated network and can only read from it. Afterward, I deleted the test file and cleared the token from my shell with `unset ART_READ`.

<!-- TODO: add Screenshot 8-3: download checksum OK, upload rejected with 403 -->

#### 7. Store the credential in Jenkins

I added the `jenkins-reader` token to Jenkins as a Global "Username with password" credential with the ID `artifactory-read`, so the pipeline can download files without the token being stored anywhere else.

To test it, I ran a temporary Jenkins job that used the credential with `withCredentials` to request the 1.13.1 file from Artifactory. It returned HTTP 200, and Jenkins masked the token as `****` in the console output. Then I deleted the test job.

**Troubleshooting: slow Artifactory web UI**

The Artifactory web UI took 3–5 minutes to load some screens, while the REST API answered in under half a second. In the browser's Network tab (Ctrl+Shift+I), one request, `globalState`, was taking 30–56 seconds while others took about 100 ms. I first tried JFrog's documented air-gap setting in `system.yaml`:

```yaml
jfconnect:
  enabled: true
  airgap:
    enabled: true
```

It didn't fix the slowness, and after restarting I briefly got an error page from stale browser cache, which a private window fixed. Then I watched Artifactory's request log while loading a slow screen:

```bash
sudo tail -f /opt/jfrog/artifactory/var/log/router-request.log
```

Most requests took a few milliseconds (durations in the log are in nanoseconds). The pattern was the UI's frontend service asking for license entitlements (`GetEntitlements`) once a second, and each request was rejected instantly with a 404, because the free OSS edition doesn't include the JFrog Connect service that answers it. The UI keeps retrying before it shows the page. It isn't caused by my network or server resources. Since the pipeline only uses the REST API, I accepted the slow UI as a known limitation of the free edition.

**Result**

Both versions of node_exporter are stored in Artifactory, verified at every handoff, with an upload account limited to one repo and a read-only account for Jenkins. The only path into the isolated network is through the bastion, and the only thing Jenkins can do with Artifactory is download.

## Phase 2: The Upgrade Playbook

**Design**

Each version of node_exporter is installed in its own folder, like `/opt/node_exporter/1.12.1/` and `/opt/node_exporter/1.13.1/`, and a symlink, `/usr/local/bin/node_exporter`, points to the active version. The service always runs the symlink. Upgrading means pointing the symlink at the new folder and restarting, and rolling back means pointing it back. Old versions stay on disk, so rollback takes seconds.

**Repo layout**

```text
upgrade-pipeline/
├── ansible.cfg
├── inventory.ini
├── Jenkinsfile
├── node_exporter.yml                  (playbook)
├── vars/node_exporter.yml             (upgrade sheet)
└── templates/node_exporter.service.j2
```

The full files are in [`pipeline/`](../pipeline/).

**Steps taken**

#### 1. The upgrade sheet

`vars/node_exporter.yml` holds the information an upgrade needs: the product, the Artifactory location, the approved versions with their SHA-256 checksums, the version to deploy, and the finding the upgrade fixes. Only versions listed in this file can be installed, because the playbook has no checksum to check any other version against. That makes the file the record of what's approved.

#### 2. The playbook

The download task runs on the Jenkins VM, not the targets (`delegate_to: localhost`, `run_once`). It downloads the file from Artifactory with the read-only account and refuses it if the SHA-256 doesn't match the upgrade sheet. The Artifactory token comes from environment variables, so it's never written in a file. Then `unarchive` copies the verified file to each target and unpacks it. The targets never talk to Artifactory and never get a token.

After switching the symlink and restarting, the playbook runs three health checks: port 9100 is listening, the metrics page returns 200, and `node_exporter --version` matches the requested version.

#### 3. Baseline install

I installed 1.12.1 on staging first, then production:

```bash
export ART_USER=jenkins-reader
read -s ART_TOKEN && export ART_TOKEN
ansible-playbook node_exporter.yml --limit staging
ansible-playbook node_exporter.yml --limit production
```

Running it a second time showed `changed=0` on both targets. The playbook is idempotent: when everything is already correct, it changes nothing and restarts nothing, but it still runs every health check.

<!-- TODO: add Screenshot 9-1: first run on staging (changed=8) -->
![Screenshot 9-2: second run on both targets (changed=0)](images/11-playbook-idempotent.png)
*Screenshot 9-2: second run on both targets (changed=0)*

#### 4. Upgrade

The same playbook does the upgrade by overriding the version:

```bash
ansible-playbook node_exporter.yml -e target_version=1.13.1 --limit staging
```

Afterward, both version folders were on the target, with the symlink pointing to 1.13.1.

#### 5. Automatic rollback

I added a `block` / `rescue` to the playbook, which works like try/catch. Before switching, the playbook records where the symlink currently points. The `block` switches versions, restarts, and runs the health checks. If any of them fail, the `rescue` points the symlink back to the previous version, restarts, confirms port 9100 is serving, and then deliberately fails with a message saying which task failed and what it rolled back to. A rollback still counts as a failed upgrade, so it has to show up as failed.

To test it without breaking anything, I added a `simulate_failure` switch:

```bash
ansible-playbook node_exporter.yml -e target_version=1.13.1 -e simulate_failure=true --limit staging
```

The upgrade switched to 1.13.1, hit the simulated failure, rolled back, and ended with "Upgrade to 1.13.1 FAILED on target-01... Rolled back to /opt/node_exporter/1.12.1/node_exporter." The recap showed `rescued=1` and `failed=1`, and `node_exporter --version` confirmed 1.12.1 was running.

![Screenshot 9-3: rollback output and version check](images/12-rollback.png)
*Screenshot 9-3: rollback output and version check*

## Phase 3: The Jenkins Pipeline

The Jenkinsfile turns the manual process into one pipeline. Someone starts a build with Build with Parameters, entering the version (`TARGET_VERSION`), the finding it fixes (`FINDING`), and whether to test rollback (`SIMULATE_FAILURE`).

**Stages**

1. **Validate request:** reads the upgrade sheet with `readYaml` and stops if the version isn't approved.
2. **Verify artifact in Artifactory:** gets the file's stored SHA-256 from Artifactory's storage API and compares it to the approved value. This is the fourth checksum check in the chain.
3. **Check playbook:** `ansible-playbook --syntax-check`.
4. **Record versions before:** saves what each target is running.
5. **Upgrade staging:** runs the playbook on staging, with automatic rollback.
6. **Approve production:** the pipeline pauses until a person approves. The build log records who approved it. It times out after one hour.
7. **Upgrade production:** runs the playbook on production. The simulate switch is never used here.
8. **Post (always):** records versions after, and archives every log and report as build artifacts, whether the build passed or failed.

Credentials come from Jenkins: `ansible-ssh-key` through `sshagent`, and `artifactory-read` through `withCredentials`. Jenkins masks the token as `****` in the logs.

I used `set -o pipefail` on commands piped into `tee`. Without it, the shell reports tee's success, so a failed playbook would have shown as green.

**Troubleshooting**

- **Empty version in the URL:** the first build after adding parameters failed because the Artifactory URL was missing the version. On the first run, Jenkins doesn't pass parameters to shell steps as environment variables yet. I fixed it by setting `env.TARGET_VERSION` and `env.SIMULATE_FAILURE` myself in the first stage. The pipeline still failed safely: it stopped before touching any server and saved the evidence.
- **Nothing pushed:** I ran `git commit` without `git add`, so Gitea still had the old Jenkinsfile. Git needs all three steps: add, commit, push.

**Results**

| Test | Expected | Result |
|---|---|---|
| Upgrade 1.12.1 → 1.13.1 | Staging, approval, production | Passed, both targets on 1.13.1 |
| Rollback (simulated failure on staging) | Staging rolls back, production untouched | Failed at staging as expected, rolled back to 1.13.1 |
| Unapproved version (9.9.9) | Stopped before touching any server | Failed at Validate request as expected |

Each build archives `artifact-info.json`, `versions-before.txt`, `staging.log`, `production.log`, and `versions-after.txt`. Together with the approval in the build log, that's the proof a finding was fixed: what was running before, what's running after, who approved it, and when.

<!-- TODO: add Screenshot 10-1: all-green stage view of the successful build -->
<!-- TODO: add Screenshot 10-2: "Approved by" line in the console output -->
<!-- TODO: add Screenshot 10-3: Build Artifacts page for the successful build -->
![Screenshot 10-4: end of the successful build](images/13-pipeline-success.png)
*Screenshot 10-4: end of the successful build*

## Lessons Learned

- **Containers and VMs are different in ways that matter.** LXC containers use the host's kernel and CPU directly, so SELinux doesn't apply inside them and Rocky 10 ran without any CPU setting. VMs only see what Proxmox gives them, which is why the Jenkins VM crashed until I set the CPU type to host.
- **Check files at every handoff, not just once.** Each package was checked on my laptop, on the bastion, in Artifactory, and again by the pipeline. Each check proves something different about where the file has been.
- **A pipeline should fail safely.** The most useful failures were the ones that stopped before touching a server and still saved the evidence. A rollback is still reported as a failure, because the upgrade didn't happen.
- **Read the right log.** Artifactory's combined log only showed services waiting on each other. The real errors were in the per-service logs and the request log, and that's how I found both the PostgreSQL requirement and the cause of the slow UI.
- **Least privilege is easy to set up from the start.** Every account and token only has the access it needs, so Jenkins can read the repo and download packages but can't change either one.
- **Small details break automation.** A missing hyphen, a tab in YAML, a missing newline at the end of a key, or a forgotten `git add` each stopped me at some point. Testing one layer at a time made each problem easy to find.

## Future Improvements

- **HTTPS:** Gitea, Jenkins, and Artifactory all use plain HTTP. A real program would require TLS certificates on all three.
- **SSH hardening on every machine:** passwords and root login are turned off on the bastion, but not yet on the other machines.
- **Signatures, not just checksums:** a checksum proves a file wasn't changed, but a signature (like Gitea's `.asc` and sigstore files) also proves who made it. The pipeline could check both.
- **Vulnerability scanning:** something like JFrog Xray would check whether an approved package has known problems before it's deployed.
- **More checks in the pipeline:** add `ansible-lint` and a dry run before the staging upgrade.
- **More products and operating systems:** add a second product with its own upgrade sheet, and a Rocky target so the playbooks have to handle both apt and dnf systems.
- **Trigger from Artifactory:** start the pipeline automatically when a new approved version is uploaded, while still keeping the manual approval before production.

## Conclusion

This project started as a suggestion from an engineer I work with: write code that pulls a new version from a folder on the network, instead of running apt, and performs the upgrade. It turned into a full offline patch pipeline. Approved software comes in through one controlled door, is verified at every step, is stored in a trusted repository, and is deployed by a pipeline that tests on staging first, waits for a person to approve, and rolls back on its own if something breaks. Every run leaves a record of what changed, who approved it, and when. Building it from scratch taught me how the tools fit together, and why each security step is there.

## Pipeline Files

The final versions of every file the pipeline uses are in [`pipeline/`](../pipeline/), and the supporting configs from this guide are in [`config/`](../config/).
