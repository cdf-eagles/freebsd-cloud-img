# Image contents

The image follows FreeBSD's own virtual machine images
(`release/tools/vmimage.subr` and `release/tools/basic-cloudinit.conf` in the
FreeBSD source tree) wherever it does not need to differ.

## Same as FreeBSD's

- **Base system**: installed as packages from FreeBSD's signed `FreeBSD-base`
  repository for the release (`base_release_<minor>`), at its latest patch
  level: `FreeBSD-set-base`, `FreeBSD-set-kernels`, and `FreeBSD-set-lib32`,
  each with its `-dbg` set, `FreeBSD-set-tests`, and `pkg`.
- **Patching**: `pkg upgrade -r FreeBSD-base`. `freebsd-update` does not run on
  a packaged base system.
- **Repositories**: the release's `/etc/pkg/FreeBSD.conf`, with ports from the
  `quarterly` branch, plus `FreeBSD-base: { enabled: yes }` in
  `/usr/local/etc/pkg/repos/FreeBSD.conf`.
- **First boot**: `firstboot-pkg-upgrade` installs the base system's updates and
  reboots when it installed any.
- **Disk**: 5 GB. ZFS images grow to the disk they are given.
- **Boot environments**: a ZFS guest starts the one that `bectl activate` names,
  both its kernel and its root file system.

## Different from FreeBSD's

- cloud-init (`pyNNN-cloud-init`) configures the guest, not `nuageinit`.
- `qemu-guest-agent` is installed.
- The console is the first serial port, at 115200 baud, together with the
  Extensible Firmware Interface (EFI) console.
- The root account is locked, except in a debug build.
- `/etc/rc.conf` enables the image's services.
- `/etc/resolv.conf` holds only the first line that `resolvconf` writes, so that
  `resolvconf` accepts the file after cloud-init has rewritten it.

## Package list

The build writes `packages-<fs>.txt`: every package in the image, base system
included, with its version, origin, flavor, and licenses, and for ports packages
the ports commit it was built from (`ports_top_git_hash`).

## Repair a guest from an earlier ZFS image

ZFS images built before 2026-12-26 set `vfs.root.mountfrom` in
`/boot/loader.conf`. With that line, a guest starts the kernel of the boot
environment that `bectl activate` names, but keeps `zfsroot/ROOT/default` as its
root file system.

Each boot environment has its own copy of the file. Remove the line from the
running one:

```sh
sudo sed -i '' '/^vfs\.root\.mountfrom=/d' /boot/loader.conf
```

Then remove it from every other one that `bectl list` shows, before activating
it:

```sh
sudo bectl mount <name> /mnt
sudo sed -i '' '/^vfs\.root\.mountfrom=/d' /mnt/boot/loader.conf
sudo bectl unmount <name>
```
