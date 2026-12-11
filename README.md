*This project has been created as part of the 42 curriculum by jvan-ges.*

# Born2beRoot

## Description

Born2beRoot is a system-administration project whose goal is to build and secure a small virtual server. The server runs without a graphical interface and uses encrypted LVM storage, SSH on port 4242, a restrictive firewall, mandatory access control, a strong password policy, and audited `sudo` access. A monitoring script broadcasts the machine's main metrics every ten minutes.

The bonus configuration adds separate logical volumes, a functional WordPress site served by lighttpd with MariaDB and PHP, and Fail2ban to protect SSH against repeated authentication failures.

## Project description

### Operating system choice

**Debian 13.8 stable** was selected because its installer, package ecosystem, documentation, and AppArmor integration are approachable and well established. Its conservative stable branch is appropriate for a small server. Rocky Linux is also stable and has excellent enterprise support, but its DNF/RPM tooling and SELinux administration have a steeper learning curve for this project.

- **Debian vs Rocky Linux:** Debian uses APT and `.deb` packages; Rocky uses DNF and `.rpm` packages and tracks RHEL. Debian defaults to AppArmor, while Rocky uses SELinux. Both provide stable, secure server systems.
- **APT vs APTitude:** `apt` is the standard command-line package-management interface used for installation and upgrades. `aptitude` is an alternative high-level frontend with an interactive interface and different dependency-resolution tools; both operate on Debian's package system.
- **AppArmor vs SELinux:** both provide mandatory access control. AppArmor policies generally confine programs using path-based profiles and are comparatively straightforward to read. SELinux applies label-based type enforcement and offers very fine-grained control, but policy administration is more complex.
- **UFW vs firewalld:** UFW provides a simple rule-oriented command interface. Firewalld organizes interfaces and rules into zones and supports dynamic runtime changes. On current Debian, UFW uses the kernel's nftables framework through the system firewall backend.
- **VirtualBox vs UTM:** VirtualBox is cross-platform and directly manages x86 virtual machines. UTM is a macOS frontend built around QEMU and is particularly useful on Apple Silicon, where it supports native ARM virtualization and emulated x86 systems. VirtualBox was used here because the host is Linux x86_64.

### Storage and partitioning

The virtual machine has a dynamically allocated **20 GiB VDI** disk. `/boot` is a 1 GiB unencrypted partition so that the system can initialize storage. The remaining space belongs to a LUKS-encrypted physical volume. LVM provides the following logical volumes:

| Logical volume | Mount point | Minimum size |
|---|---|---:|
| `root` | `/` | 4 GiB |
| `swap` | swap | 1 GiB |
| `home` | `/home` | 3 GiB |
| `var` | `/var` | 3 GiB |
| `tmp` | `/tmp` | 1 GiB |
| `var_log` | `/var/log` | 2 GiB |
| `srv` | `/srv` | 3 GiB |
| `opt` | `/opt` | 1 GiB |

This layout limits the impact of uncontrolled logs or temporary files. The listed sizes are the minima requested by the partitioning recipe; the installer may extend the final logical volume with the remaining volume-group space. The sizes are intentionally modest to avoid unnecessary virtual-disk use.

### Security and account design

- The hostname is `jvan-ges42`; the `jvan-ges` account belongs to `user42` and `sudo`.
- SSH listens on **4242**, accepts ordinary user accounts, and refuses direct root login.
- UFW starts with the machine, denies incoming traffic by default, and allows only **4242/tcp** and **80/tcp**. Port 80 is exclusively required by the WordPress bonus.
- AppArmor is enabled at startup.
- Passwords expire after 30 days, cannot be changed more than once every two days, and produce a warning seven days before expiration.
- `pam_pwquality` requires at least ten characters, one uppercase letter, one lowercase letter, and one digit. It rejects a username contained in a password and more than three consecutive identical characters. Non-root passwords must contain at least seven characters absent from the previous password; the PAM stack exempts root from that last comparison while enforcing the other rules for root.
- `sudo` permits three password attempts, displays a custom error, requires a TTY, restricts executable search paths, and logs commands plus terminal input and output under `/var/log/sudo/`.
- Fail2ban monitors SSH and temporarily bans clients after repeated failures. It was chosen as the additional service because it directly reinforces the exposed administrative service without duplicating the web stack.

### Services installed

Only server-side services are installed; there is no X.org, Wayland, desktop environment, or graphical server. OpenSSH, cron, UFW, AppArmor, MariaDB, lighttpd, PHP-CGI, and Fail2ban are enabled. WordPress uses its own database and a dedicated MariaDB account with privileges limited to that database.

`/usr/local/bin/monitoring.sh` is launched by root's cron configuration at boot. It prints architecture, CPU, memory, disk, load, boot time, LVM, connections, users, network, and `sudo` metrics through `wall`, then sleeps for 600 seconds. To interrupt it during evaluation without editing the file:

```sh
sudo pkill -f '^/bin/bash /usr/local/bin/monitoring.sh$'
```

Restarting the VM starts it again through cron.

## Instructions

### Start and access the virtual machine

Start **Born2beRoot** in VirtualBox and enter the LUKS passphrase at the console. A graphical interface is needed only on the VirtualBox host to enter that passphrase; none is installed in the guest.

```sh
VBoxManage startvm Born2beRoot
ssh -p 4242 jvan-ges@<vm-ipv4-address>
```

On the provisioning host, NAT forwarding exposes SSH as `127.0.0.1:2222` and WordPress as <http://127.0.0.1:8080/>. WordPress uses that host URL as its canonical address; port 8080 is a host-side NAT mapping to guest port 80. WordPress administration is under `/wp-admin/`.

Passwords and the disk-encryption passphrase are intentionally not committed. They are stored in the provisioning host's local `.work/credentials.txt`, with permissions `0600`, and must be changed if disclosed.

### Useful administration and verification commands

```sh
hostnamectl
id jvan-ges
lsblk -o NAME,TYPE,FSTYPE,SIZE,MOUNTPOINTS
sudo lvs
sudo ss -tulpn
sudo ufw status verbose
sudo aa-status
ssh -p 4242 root@<vm-ipv4-address>  # must be refused
sudo visudo -c
sudo chage -l jvan-ges
sudo journalctl -u ssh
sudo fail2ban-client status sshd
curl --connect-to 127.0.0.1:8080:127.0.0.1:80 -I http://127.0.0.1:8080/
```

To create the account and group requested during peer evaluation:

```sh
sudo groupadd evaluation
sudo useradd -m -s /bin/bash -G evaluation newuser
sudo passwd newuser
sudo chage -l newuser
```

### Signature and evaluation

The virtual disk is deliberately excluded from Git. After the final VM shutdown, its SHA-1 signature is stored in `signature.txt`:

```sh
sha1sum "$HOME/VirtualBox VMs/Born2beRoot/Born2beRoot.vdi"
VBoxManage snapshot Born2beRoot list  # no snapshots before evaluation
```

Starting or modifying the VM changes the disk and therefore its signature. Keep the submitted machine powered off before signature verification. A separate disk copy can be retained for later evaluations; snapshots must be absent at the beginning of each defense.

## Resources

- [Debian installation guide and preseeding example](https://www.debian.org/releases/stable/example-preseed.txt)
- [Oracle VirtualBox User Manual](https://www.virtualbox.org/manual/)
- [Debian AppArmor documentation](https://wiki.debian.org/AppArmor)
- [Debian UFW documentation](https://wiki.debian.org/Uncomplicated%20Firewall%20%28ufw%29)
- [`sudoers` manual](https://www.sudo.ws/docs/man/sudoers.man/)
- [`pam_pwquality` manual](https://manpages.debian.org/stable/libpam-pwquality/pam_pwquality.8.en.html)
- [WordPress installation documentation](https://developer.wordpress.org/advanced-administration/before-install/howto-install/)
- [lighttpd documentation](https://redmine.lighttpd.net/projects/lighttpd/wiki/Docs)
- [Fail2ban documentation](https://github.com/fail2ban/fail2ban/wiki)
- [Preseeding full-disk encryption](https://www.linuxjournal.com/content/preseeding-full-disk-encryption)

### Use of AI

AI was used to draft the VirtualBox/preseed automation, Debian security configuration, monitoring and validation scripts, and this documentation. Static checks and ISO generation were performed during preparation; the supplied validation scripts test the resulting VM locally. No AI service is required by the server at runtime.
