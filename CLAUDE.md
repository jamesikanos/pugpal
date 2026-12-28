# PugPal

A personal, image-based Fedora desktop: Universal Blue `silverblue-main` +
Hyprland + gaming (Lutris) + dev tooling (Docker CE, VS Code, libvirt).
Built as an OCI image from this repo, signed, published to
`ghcr.io/jamesikanos/pugpal`, and booted with bootc. Named after two pugs,
Vinnie (black) and Jesse (fawn).

**The look and personal config live in a separate PRIVATE repo:**
[jamesikanos/pugpal-dotfiles](https://github.com/jamesikanos/pugpal-dotfiles)
(the live clone is `~/pugpal-dotfiles` - `install.sh` links into it; edit there,
not a copy). Its CLAUDE.md has the install
steps. This repo = the OS image; that repo = the user layer on top.

**This repo is public.** Nothing secret or machine-specific goes in it: no keys,
no disk UUIDs, no device names, no network/VPN config. Machine specifics live
in the gitignored `local/machine.md`.

## Why it's built this way

| Decision | Why |
| --- | --- |
| `ghcr.io/ublue-os/silverblue-main:45` as base | ublue's base-main stack (codecs via negativo17, ujust, distrobox, signing policy) **plus stock GNOME/GDM**. Plain `base-main` has no desktop at all - verified by inspecting the image, not assumed. GNOME stays as the fallback session. |
| ublue `image-template` (Containerfile + shell) | Universal Blue's recommended path. No abstraction layer over plain podman/dnf; BlueBuild was considered and rejected for that reason. |
| Hyprland from COPR `sdegler/hyprland` | Fedora's repos have no Hyprland. sdegler's is the maintained successor to solopasha's (which stopped at F43) and builds F44/F45. |
| Shell: **DankMaterialShell** on **Quickshell** | One QML shell (bar, launcher, notifications, lock screen, OSDs, polkit agent) themed from one palette. DMS chosen over Caelestia/end-4: official Fedora packaging, most complete, built to be themed. (Noctalia left Quickshell in 2026.) |
| Quickshell built **from upstream release tags**, pinned to the tag's commit | Our own build, not a COPR's. Built as our own RPM in the `quickshell-builder` stage against the image's exact Qt (it uses Qt private APIs; the daily build rebuilds it on every Qt update). Renovate proposes a PR per upstream release (every 1-4 months); an unreleased fix can still be taken by setting `commit` by hand. Was master-tracking until 2026-10-18 (too many bump PRs for no felt benefit). |
| Renovate only for **Quickshell + cosign**; Dependabot for GitHub Actions | Renovate (Mend-hosted app, installed 2026-10-18; dashboard at developer.mend.io) only does what nothing else does: Quickshell releases and build.yml's `cosign-release`. Base images are off on purpose: the `silverblue-main` tag is the Fedora release (bumped by hand, see Version bumps) and digest pins would freeze the daily Fedora updates. |
| Hyprland pinned to `0.57*` | Hyprland changes config format/semantics between minors (Lua config `~/.config/hypr/hyprland.lua` since 0.56; 0.57 removed the old hyprlang config entirely). Bump only after the user config is checked against the new version. The COPR keeps only its newest build, so a new upstream minor fails the daily build until the pin is bumped. |
| Lutris as an **RPM**, not Flatpak | The Flatpak keeps data under `~/.var/app`; the RPM keeps the existing `~/.config/lutris`, `~/.local/share/lutris/runners` (GE-Proton) and the WoW prefix in `~/Games` working untouched. |
| Steam, ProtonPlus, OBS and scrcpy **not in the image** | Every third-party RPM can run code as root in the build, and a one-person COPR (`zeno/scrcpy`) was deleted 2026-12-24 and broke it. OBS (Flathub) and scrcpy (our own sandboxed Flatpak) come from the dotfiles. The packages Steam's RPM pulled in stay, listed in `20-gaming.sh`: Wine games use the 32-bit graphics stack and `ntsync-autoload`. The base ships negativo17 multimedia and **no RPM Fusion** (the template's comment claiming otherwise is stale). |
| Docker CE, not podman-docker | **Required** - James's devbox workflow. Existing compose workflows expect the real daemon; Podman is still there. Enabled at boot, wheel users auto-added to `docker`. |
| pugrec's tools in the image, pugrec in the dotfiles | pugrec (James's demo recorder, private repo `jamesikanos/pugrec`) needs whisper-cli (Vulkan) and DeepFilterNet's `deep-filter`, neither in Fedora. Built/pinned here so no distrobox is needed; everything else it calls (wf-recorder, ffmpeg av1_vaapi, python3-evdev, pkexec, quickshell, pactl) was already in the image. The code, its `.venv` and the speech model are installed per user by the dotfiles' `install.sh` (`pugrec setup`). |
| v4l2loopback from ublue **akmods**, tag matched to the base kernel | Prebuilt kmods (no akmod/compiler in the image). They fit one exact kernel, so the Justfile reads the base image's `ostree.linux` label and passes `AKMODS_IMAGE=...:main-45-<kernel>`; a mismatch fails the build at `dnf install` instead of shipping a module that won't load. |
| Immutable `/opt` (`rm /opt && mkdir /opt`) | Fedora atomic symlinks `/opt -> /var/opt`; files an RPM writes there at build time are lost on deploy. Chrome and 1Password install to `/opt`. Side effect: `/opt` is read-only at runtime - put user-installed stuff in `~/.local` or `/usr/local` (= `/var/usrlocal`, writable). |

## Layout

```
Containerfile            builder stages (quickshell RPM, whisper-cli), FROM silverblue-main:45, immutable /opt, runs build.sh, bootc lint
image-template.env       IMAGE_NAME=pugpal, REPO_ORGANIZATION=jamesikanos
Justfile                 upstream template recipes (build, rechunk, qcow2, vm)
build_files/
  build.sh               overlays system_files/, runs NN-*.sh in order
  repos/*.repo           third-party repo definitions (copied in, removed at the end)
  00-repos.sh            installs repo files, enables COPRs
  quickshell/quickshell.spec  our Quickshell RPM (pinned commit), built in the Containerfile's builder stage
  05-cli.sh              zsh (login shell!), git, restic, everyday CLI tools (from the package audit)
  10-desktop.sh          Hyprland + Wayland tools, wf-recorder, swappy; whisper-cli + deep-filter for pugrec
  15-shell.sh            our Quickshell RPM + DankMaterialShell (avengemedia COPRs, this stage only) + brand fonts
  20-gaming.sh           Lutris, gamescope, gamemode, MangoHud, 32-bit graphics/audio libraries, ntsync
  30-dev.sh              Docker CE, VS Code, libvirt/QEMU, neovim, gh, adb (scrcpy: a sandboxed Flatpak, built by the dotfiles)
  40-apps.sh             Chrome, 1Password, CoolerControl, ProtonVPN; onepassword sysusers
  90-cleanup.sh          enable services, remove every build-time repo/COPR
system_files/            copied over / at build time
  usr/libexec/pugpal-groups + pugpal-groups.service   wheel users -> docker, libvirt; applies changed fixed GIDs
  usr/libexec/pugpal-setup + pugpal-firstboot.service  first-boot setup on tty1 (see "First boot"); `ujust pugpal-machine`
  usr/bin/vitals-record + vitals-recorder.{service,timer}  30s vitals log for freeze diagnosis
  usr/libexec/pugpal-kdump-target  kdump.service ExecStartPre: explicit dump target on a plain-btrfs root (kdump-utils bug, see 2026-11-03)
  usr/lib/modprobe.d/99-pugpal-v4l2loopback.conf  virtual cameras: /dev/video42 "PugPal Cam" (dotfiles' pugcam), /dev/video43 OBS
  usr/lib/tmpfiles.d/pugpal-pugcam.conf  /var/lib/pugcam (wheel-writable): pugcam's PyTorch venv + models, off /home
  usr/lib/systemd/system/rpm-ostreed-automatic.timer.d/zz-pugpal-schedule.conf  image updates staged twice a week (Wed + Sun ~04:00), not daily
scripts/install-to-disk.sh  `just install-disk`: bootc install to an external USB disk (picker, serial confirm, --dry-run);
                         `--internal machine.toml`: the profile's root disk only, never its home disk (migration)
scripts/vm-console.py    screenshots + typing on the test VM's screen via the QEMU monitor (vm/monitor.sock)
disk_config/disk.toml    image-builder blueprint for the CI test qcow2 (throwaway pug user)
branding/                palette.toml, logo SVGs, tools/ (cutout.py, wallpaper.py - run from local/venv-branding)
.githooks/pre-commit     gitleaks secret scan (enable: git config core.hooksPath .githooks)
.tools/                  gitignored: just, cosign, gitleaks binaries
local/                   gitignored: machine-specific notes
```

**Rule:** a new package goes in the stage that owns its area. A new third-party
repo gets a file in `build_files/repos/` **and** a removal line in `90-cleanup.sh`;
a new COPR goes in both COPR lists (`00-repos.sh` and `90-cleanup.sh`).

## First boot (`pugpal-setup`)

On a fresh install (no user account yet) `pugpal-firstboot.service` runs
`/usr/libexec/pugpal-setup firstboot` on tty1 before GDM: GitHub device-code
login -> clone pugpal-dotfiles -> recognise the machine from its profile
(`machine/<name>/machine.toml` in the PRIVATE dotfiles - format in its
CLAUDE.md) -> offer the profile's home disk (read-only peek, asks, fstab line
by UUID without `nofail`, mount, verify, undo on failure) -> create the account
(reuses an existing home's UID/GID; relabels SELinux if unlabeled) -> hostname,
kernel args (`rpm-ostree kargs`), data disks (`[[mounts]]`: fstab by UUID, always
`nofail`, an existing UUID line is left alone), root scripts (fan curves), Flatpaks ->
dotfiles `install.sh` as the user -> GDM default session = uwsm Hyprland ->
reboot if kargs changed. Unknown machine: asks instead and offers to save a
profile. No network: skip GitHub, finish by hand later. Running from a USB disk (the SSD) it never offers
any other disk as home, so the real `/home` can't be mounted by a test install. If any human account
exists it writes `/var/lib/pugpal/setup-done` and does nothing, so existing
installs (the SSD) never see it. Log: `/var/log/pugpal-setup.log`.

**Machine-specific kernel args are NOT in the image** (no `kargs.d`): they
live in the machine profile. An installed machine gets them from first boot or
`ujust pugpal-machine`. kdump is skipped without `crashkernel`.

**It only runs on a fresh `bootc install`** (live USB or `just install-disk`),
not after `bootc switch` from a Silverblue that already has a user.

Tested 2026-10-11 in the VM (`scripts/vm-console.py` driving tty1, fake board
via `VM_EXTRA='-smbios type=2,...'`, fake home disk): known machine end to end
through GDM into Hyprland, unknown machine, no network, existing install
(no-op), `ujust pugpal-machine`. Not yet exercised: the real GitHub device
login, Flatpak installs, real hardware.

## Hard rule: the dev PC is hands-off

Development happens on James's daily-driver Fedora. Nothing may change it:

- No `sudo`, no `dnf`/`rpm` installs, no `/etc` edits, no system services, no
  libvirt definitions. If something seems to need one, **stop and ask**.
- Tools run from `.tools/` (`.tools/just`, `.tools/cosign`, `.tools/gitleaks`).
- Image builds are **rootless** (`.tools/just build`).
- Bootable disk images need rootful bootc-image-builder, so **they are built in
  CI** (`build-disk.yml`) and downloaded into `output/` - never `just build-qcow2`
  locally (it calls sudo).
- The test VM runs as a plain user QEMU process (`just vm`), user-mode networking.
- The single exception, later: writing the image to an external test SSD needs one
  explicit `sudo bootc install to-disk`, only with James's go-ahead after the
  device is confirmed with `lsblk` (transport `usb`, model, size).

## Build, test, release

```bash
.tools/just build                    # rootless local build -> localhost/pugpal:latest
podman run --rm -it localhost/pugpal:latest bash   # poke around inside
.tools/just test                     # smoke-test the built image (tests/check-image.sh)
.tools/just check                    # Justfile syntax
.tools/just fetch-disk               # download the newest CI test qcow2 into output/
.tools/just vm                       # boot it (GL window); `just vm none` = headless
.tools/just vm-ssh                   # ssh in as the throwaway pug user (password pugpal)
.tools/just vm-reset                 # discard the VM's changes
```

CI (`.github/workflows/build.yml`) builds on every push to `main` and daily
(10:05 UTC, picks up Fedora updates), runs `tests/check-image.sh`, rechunks, pushes to `ghcr.io/jamesikanos/pugpal`, and signs with cosign
(`SIGNING_SECRET` repo secret = `cosign.key`; `cosign.pub` is committed).

`build-disk.yml` (manual) turns the published image into a qcow2 artifact for
the VM.

On an installed machine:

```bash
sudo bootc switch ghcr.io/jamesikanos/pugpal:latest   # first time
sudo bootc upgrade && systemctl reboot                # updates (also staged automatically, Wed + Sun ~04:00)
sudo bootc rollback                                   # previous deployment
bootc status
```

## Atomic gotchas (and what we did)

1. **`/opt`** - made immutable in the Containerfile (see table above).
2. **Groups.** Groups that RPM scriptlets create at build time can end up only in
   `/usr/lib/group` (read via nss-altfiles); `usermod -aG` edits `/etc/group` and
   fails for them. `pugpal-groups.service` copies the `docker`/`libvirt` lines
   into `/etc/group` and adds wheel users, every boot, idempotently.
3. **Setgid groups (1Password) and sysusers.** 1Password ships three setgid
   binaries (`1Password-BrowserSupport`, `/usr/bin/op`, `1password-mcp`) whose
   scriptlets run a plain `groupadd` - which allocated GIDs **1000-1002**, the
   user range, colliding with the real user's own group (GID 1000). `40-apps.sh`
   now pre-creates them with **fixed GIDs 1500/1501/1502**, and
   `system_files/usr/lib/sysusers.d/pugpal.conf` declares the same GIDs (plus
   `docker`) so deployed systems recreate them even though `/etc/group` is
   three-way-merged on upgrade. They **must be >= 1000**: the 1Password app
   rejects a helper whose group is a system GID (`invalid group attempted to
   connect` / `PipeAuthError(NoCreds)` in `~/.config/1Password/logs`) - they
   were 921-923 at first and browser integration was dead. sysusers never
   renumbers an existing group, so `pugpal-groups` applies a changed GID from
   pugpal.conf to `/etc/group` at boot (`groupmod -g`). `bootc container lint`
   flags any new group missing from sysusers.d.
4. **No dnf at runtime.** All repos are removed in `90-cleanup.sh`. The system
   updates by pulling new images. For one-offs: Distrobox, or (sparingly)
   `rpm-ostree install`.
5. **Hyprland Lua config** - since 0.56 it's `hyprland.lua` (seen in the VM's
   autogenerated config). See the pin above.
6. **Polkit agent under Hyprland.** DMS provides one (`Services/PolkitService.qml`),
   so nothing else is needed while DMS runs. `hyprpolkitagent` is still
   installed but deliberately not enabled: its user unit is
   `WantedBy=graphical-session.target` with only a `WAYLAND_DISPLAY` condition,
   so enabling it globally would also start it in GNOME and clash with GNOME
   Shell's agent.

## Version bumps

- **Fedora:** change the `FROM ...:45` tag, check every COPR/third-party repo
  has the new release (`$releasever` in repo files), build, test in the VM.
- **Bump Fedora within about a month of a new release.** Fedora itself keeps
  a release alive until ~4 weeks after the one after next ships, but Universal
  Blue only builds the previous release (`gts`) for a short while after a new
  one: `silverblue-main:44` stopped on 2026-12-04, about a month after 45
  shipped. After that our daily build sits on a frozen base and gets no
  Fedora fixes at all, kernel included (see 2026-12-21). Next: Fedora 46,
  expected around April-May 2027; move to `:46` within a month of it.
- **Hyprland:** change `'hyprland-0.57*'` in `10-desktop.sh` (and the check in
  `tests/check-image.sh`) after the user
  config is migrated; test in the VM first.
- **Any bump of Hyprland, xdg-desktop-portal-hyprland or DMS** (incl. the
  daily build picking up a new release): check the dotfiles' CLAUDE.md
  "Workarounds to unwind" table - some config there only exists to dodge an
  upstream bug and should go once the fix ships.

## WoW / Lutris constraints

WoW (Anniversary + Classic Era) runs through plain Lutris with a GE-Proton
runner. Everything that matters lives in `/home`, which is preserved across the
migration: the prefix (`~/Games/battlenet`), runners
(`~/.local/share/lutris/runners/wine/`), and Lutris config (`~/.config/lutris`).
The image only needs to provide Lutris, the 32-bit Mesa/Vulkan stack,
gamemode, MangoHud and gamescope. Addon tooling is documented in
`~/Games/CLAUDE.md`.

## Testing ladder

1. Rootless container build + inspection (no system impact).
2. VM: CI qcow2 + `just vm` (QEMU, virtio-gpu-gl so Hyprland renders on the
   host GPU). Covers boot, sessions, services, apps, theming. Not WoW/GPU perf -
   the host has one GPU and no iGPU, so no passthrough.
3. Bare metal from an external USB SSD (`bootc install to-disk`), real `/home`
   **not** mounted read-write - copy the WoW prefix instead.
4. Migration of the real machine.

## Next: real-hardware test on the external SSD (planned 2026-10-10)

James found a 1 TB Samsung USB-C SSD (~1 GB/s). The drive gets wiped.
1. Identify it by **model + serial + transport usb** (`lsblk -o NAME,MODEL,SERIAL,TRAN,SIZE`),
   never by device name; show James, get explicit go-ahead.
2. `.tools/just install-disk --dry-run`, then `.tools/just install-disk` (the one agreed
   sudo exception). It lists USB disks only, targets the /dev/disk/by-id path, and
   wants the serial typed before it runs `bootc install to-disk --wipe`.
3. Boot it from the F11 menu; create/log in; dotfiles `install.sh`.
4. Verify: `cat /proc/cmdline` has the stability kargs + crashkernel (after
   upgrading to an image without `kargs.d` - 2026-10-11 - bootc drops them:
   `git -C ~/pugpal-dotfiles pull && ujust pugpal-machine`, reboot); CoolerControl
   sees fans; PodMic RAW/Tuned present, BRIO mic absent; `bootloader-update` OK?;
   recording uses VAAPI.
5. Copy `~/Games/battlenet` + Lutris config/runners onto the SSD (do NOT mount the
   real /home read-write), run WoW (Super+F).
6. Run fieldpal-backend `e2e/sealed.sh` + `e2e/shared.sh` and kalyx `yarn k8s:verify`.
7. Log findings here; fix in the image.

## Migration runbook (generic; specifics in `local/machine.md`)

0. Run `just audit-packages` and `just audit-etc` against the current image;
   anything missing goes into the image (packages, `/usr/lib/sysctl.d`, ...),
   the dotfiles, or is consciously skipped. (2026-10-09: audit-etc found the
   inotify limit minikube needs - it lived only in /etc/sysctl.d.)
1. Back up from the root disk into `/home`: custom units in
   `/etc/systemd/system`, `/usr/local/bin`, NetworkManager connections,
   `rpm -qa` and `flatpak list`. (Fan curves from `/etc/coolercontrol` are
   already in pugpal-dotfiles `machine/main-pc/`.) James, 2026-10-11: only
   the fan curves matter (Ethernet, no Wi-Fi; Ollama not wanted).
   **Docker DATA lives on the root disk** (`/var/lib/docker`) and a reinstall
   wipes it. (Docker itself is REQUIRED and ships in the image - docker-ce,
   compose, buildx, enabled, user in the docker group automatically; only the
   old images/cache/volumes are lost.) On James's devbox that's fine - **Docker data is disposable**
   (James, 2026-10-09: nothing permanent runs there; everything can be
   rebuilt). No volume migration needed.
2. **Identify disks by UUID, never by name**: NVMe names (`nvme0n1`/`nvme1n1`)
   can swap between boots. Re-run `lsblk -f` right before any disk step.
   Boot the external SSD (PugPal) and run
   `scripts/install-to-disk.sh --internal ~/pugpal-dotfiles/machine/main-pc/machine.toml`
   (`--dry-run` first). It accepts only the profile's `root_disk_serial`,
   refuses the disk holding the profile's home UUID (and stops if that home
   can't be found), and wants the serial typed. Tested 2026-10-11 in the VM
   with twin NVMe disks carrying the real serials (dry runs + wrong-serial
   abort). (Not stock Silverblue + `bootc switch`: an account created there
   takes UID 1000 and the first-boot setup skips.)
3. First boot runs the setup (see "First boot"): approve GitHub on the phone,
   confirm `main-pc`, confirm the home disk ("Speedi Boi", shows `james`),
   type the password. It mounts `/var/home` by UUID, reuses UID 1000, sets
   kernel args, restores the fan curves, installs Flatpaks + dotfiles,
   reboots. Log: `/var/log/pugpal-setup.log`.
4. Log into "Hyprland" (the uwsm one).
5. Check: `cat /proc/cmdline` has the main-pc kargs; PodMic RAW and PodMic
   Tuned both appear as inputs; BRIO mic absent; CoolerControl shows the curves.

## Branding and the look

The look lives in the **private** dotfiles repo (`~/pugpal-dotfiles`): Hyprland
`pugpal.lua` (starts DMS, keybinds) + `pugpal-look.lua` (orange active border,
6px rounding, no shadows, slight blur), the DMS custom theme `pugpal.json` (dark =
Vinnie, light = Jesse) with `cornerRadius: 6` and IBM Plex fonts, a kitty
theme (0.92 opacity), the pug-head launcher icon, the recording script, and
the wallpaper: an illustration someone drew of Vinnie and Jesse years ago,
vector-traced and recoloured (private - it's personal art). James's rule for
pug art: **smooth and cuddly** (faceted/low-poly and photo cutouts were tried
and rejected). Keybinds are listed in the dotfiles CLAUDE.md.

Pug x FieldPal. Palette from the FieldPal site tokens and the pugs themselves:
ink `#16171a` (Vinnie is `#110a09`), Jesse's cream `#f1e4d9` ~ FieldPal
off-white `#f2f0eb`, Jesse's mask `#32231f`, FieldPal orange `#E8480F` /
`#ff6b2c` (on dark). Slightly rounded (6px everywhere - pure FieldPal squares felt harsh on a desktop), no shadows. Archivo /
IBM Plex Sans / IBM Plex Mono. The theme itself lives in a separate, private
dotfiles repo; this image ships only the tools and fonts.
PugPal is a personal project, not a FieldPal product.

## Git conventions

- `main` for now; feature branches + PRs later.
- Small commits, one logical change each, so `git revert` undoes exactly one
  thing. Conventional Commits style (`feat(gaming): ...`, `fix: ...`), with a
  body that says **why**.
- Commit email is the GitHub noreply address (repo-local config).
- Commit 1 is the unmodified upstream template, so `git diff <that> -- <file>`
  shows exactly what PugPal changed.

## Backlog (future work, not started)

- **Second machine: James's laptop on PugPal** (desktop + laptop, same OS,
  same look, same files). Kernel args, fan curves and PodMic audio are now
  per-machine (profiles); first boot on the laptop asks and saves a profile.
  Still image-wide: the freeze-kit sysctls (`61-pugpal-freeze-capture.conf`,
  panic on lockup) and the systemd watchdog - decide per machine. Check the
  laptop's GPU (Intel/AMD/NVIDIA) first.
- **File sync between machines.** James wants Proton Drive, but (Oct 2026) its
  native Linux sync client is announced, not shipped (targeted end of 2026);
  only a CLI exists. Interim options: Syncthing (desktop <-> laptop directly)
  or rclone `bisync` with the Proton Drive backend. Revisit when Proton ships.

- **Drop GNOME (after the main PC migration has run a week or two without
  needing the GNOME session).** Agreed with James 2026-10-11. GNOME only
  provides: GDM (login), the fallback session, gnome-initial-setup (replaced
  by pugpal-setup), plus standalone bits we keep (gnome-keyring,
  xdg-desktop-portal-gtk, Nautilus as an app). Plan: base
  `silverblue-main` -> `base-main`, login via greetd + the DMS greeter (DMS
  ships `Modules/Greetd`), fallback = `bootc rollback` + text console.
  pugpal-setup's "default session" step is GDM/AccountsService-specific -
  adapt it. One change, VM then SSD first. Upgrading removes GNOME from `/usr`
  cleanly; `/etc` and `/var` are merged/kept, so check in the VM that
  `display-manager.service` (a symlink in `/etc`) follows the new image and
  GDM's leftovers (`/var/lib/gdm`, dconf) are harmless.
- **Ship a default look for new users** (`/etc/skel`, or a `ujust pugpal-look`
  recipe that applies the dotfiles). Today the look lives only in the private
  dotfiles repo and is applied by hand.
- **"Updates behind" indicator on the desktop.** James wants a visible alert
  showing how many updates the running system is behind. Ideas:
  - A Waybar custom module (plus a GNOME equivalent for the fallback session)
    that compares the booted image digest/version (`bootc status --json`) with
    the newest `ghcr.io/jamesikanos/pugpal` tag, e.g. "3 builds behind", or
    "update staged - reboot to apply" when `rpm-ostreed-automatic` has already
    staged one.
  - Include Flatpak updates (`flatpak remote-ls --updates`) in the count.
  - A mako notification when an update is staged, so a reboot isn't forgotten.
    Matters because image apps (e.g. Chrome) only update on reboot.
  - Must not poll ghcr.io aggressively; something like hourly via a user
    systemd timer that writes a small state file the bar reads.
- **Chrome: image vs Flatpak** - undecided. Image Chrome updates only on reboot
  but keeps 1Password desktop integration; Flatpak updates live but 1Password
  doesn't officially support sandboxed browsers. Leaning image + regular reboots.

## Troubleshooting log

Dated entries, newest first. What broke, why, what fixed it.

- **2026-12-28** - **Daily builds failed from 2026-12-24**: `dnf5 copr enable
  zeno/scrcpy` got a 404 because its owner deleted the COPR. scrcpy left the
  image (now a sandboxed Flatpak built by the dotfiles), and Steam, ProtonPlus
  and OBS went too, so fewer third-party repos feed the build. Removing Steam's
  RPM would also have dropped `ntsync-autoload` (only a weak dependency of it)
  and the 32-bit libraries, so `20-gaming.sh` lists them. Next at risk: the
  `avengemedia/*` COPRs are marked deprecated in favour of `duxlabs/*`.

- **2026-12-21** - Daily builds had silently stayed on kernel 7.3.6 since
  2026-12-04: Universal Blue switched off its Fedora 44 (`gts`) builds
  (`build-gts.yml` runs only while `BUILD_GTS` is on), so `silverblue-main:44`
  froze while Fedora 44 itself kept shipping fixes. Found while checking Dirty
  Wrap (CVE-2026-145930, fixed in 7.3.9). Moved to `:45` (PR #29). Check
  `skopeo inspect docker://ghcr.io/ublue-os/silverblue-main:<tag>`'s
  `Created` date if the kernel looks stuck.
- **2026-11-03** - **kdump never armed on installed machines** (`mkdumprd: failed to make
  kdump initrd` on every boot since crashkernel was set). kdump-utils 1.0.61, with no target
  in `/etc/kdump.conf`, finds `/var/crash`'s device by looking for the btrfs top-level mount
  whose findmnt SOURCE ends in `[/]`; findmnt prints the top level (`/sysroot` on a
  `bootc install --filesystem btrfs` disk) as the bare device, so it falls back to the
  device's first mount (`/etc`) and builds `/etcostree/deploy/default/var/crash`. The dracut
  module repeats the lookup. Fix: `pugpal-kdump-target` (ExecStartPre) writes an explicit
  `btrfs UUID=<root>` + `path /ostree/deploy/default/var/crash` once; that takes kdump's
  user-target path, which works. Verified by building the kdump initramfs rootless in a
  user+mount namespace with the edited config bind-mounted over `/etc/kdump.conf`
  (`unshare -rm`): its baked-in kdump.conf and fstab mount the root fs and write to
  `/var/crash`'s real location. Not yet verified with a real crash (`echo c >
  /proc/sysrq-trigger`).

- **2026-10-29** - **Daily build failed: `No match for argument: hyprland-0.56*`.**
  Hyprland 0.57.0 shipped 2026-10-28 and the `sdegler/hyprland` COPR serves
  only its newest build, so the 0.56 pin had nothing left to install. Bumped
  to `0.57*` after checking the dotfiles' Lua config against the 0.57 source:
  every event, dispatcher and object field it uses still exists; `dampening`
  (now `damping`) is still accepted; the two `misc` options moved to `layers`
  aren't used. The new `hyprland-session.target` (#15776) is skipped under
  uwsm (Hyprland runs as a unit, `MANAGERPID` set), so it only affects the
  no-uwsm fallback session.

- **2026-10-13** - **`bootloader-update` fails on every install (VM, SSD, main
  PC)**, so shim/GRUB on the ESP never update: `bootupctl: Parsing
  "/sysroot/.bootc-aleph.json": invalid type: null, expected a string`.
  Not an image-builder artifact (the 2026-10-09 guess). Cause: CI's rechunk
  (`rpm-ostree compose build-chunked-oci --rootfs`) builds a new image from
  the filesystem alone and dropped every label, incl.
  `org.opencontainers.image.version`; `bootc install` writes the aleph
  `version` from it (null), and bootupd >= 0.3 requires a string. Fixed in
  `just ostree-rechunk` (copies the source labels). Machines installed
  before keep the null aleph - needs a one-off fix per machine. Harmless
  with Secure Boot off; with it on, a revoked old shim/GRUB on the ESP
  would stop the machine booting.

- **2026-10-12** - **1Password extension never connected to the desktop app**
  on PugPal (worked on the old install). The app logged
  `invalid group attempted to connect, rejecting remote` +
  `PipeAuthError(NoCreds)` for every `1Password-BrowserSupport` connection,
  although the helper ran setgid `onepassword` correctly (egid 921). Cause:
  the app only trusts its groups at GID >= 1000 (the old install's scriptlet
  `onepassword` was GID 1001 - why it worked there). The 2026-10-09 fix moved
  them to 921-923. Now 1500-1502; `pugpal-groups` renumbers `/etc/group` on
  installed machines at boot. Debug tip: a setgid process's `/proc/PID/exe`
  is unreadable, so match helpers by `Name:` in `/proc/PID/status`.

- **2026-10-10** - **First real-hardware session (external SSD).** Mostly fine.
  Found: (1) GDM's plain "Hyprland" entry (`start-hyprland`) was picked
  instead of the uwsm one, so `graphical-session.target` never started and
  `xdg-desktop-portal` failed all session (`Dependency failed`). It can't be
  hidden (uwsm launches that same entry and refuses `Hidden=true` ones), so
  `10-desktop.sh` renames them: the uwsm one is now plain "Hyprland", the other
  "Hyprland (no uwsm - fallback)". (2) No WoW audio until a YouTube video
  played: the dotfiles' `systemctl --user restart pipewire wireplumber` stops
  `pipewire-pulse` and doesn't restart it; Chrome socket-activated it at
  20:39. The dotfiles' `install.sh` now restarts all three itself. (3)
  Wallpaper only applied on a second `install.sh` run (DMS not running yet on
  the first) and (4) the monitor came up at 60 Hz - both fixed in the dotfiles.

- **2026-10-09** - **Local builds silently reused a stale layer.** Scripts and
  system files enter the build through a bind mount, which podman's cache
  ignores: `just build` "succeeded" with none of the new changes. Fixed with
  `ARG CTX_HASH` (hash of build_files/ + system_files/, passed by the
  Justfile). If a local test result ever looks impossible, suspect the cache;
  CI is unaffected (fresh runners).
- **2026-10-09** - **Freeze workarounds were only in `/etc/kernel/cmdline`** (root
  disk): `processor.max_cstate=1 idle=nomwait amdgpu.runpm=0` plus kdump's
  `crashkernel`. Now shipped via `/usr/lib/bootc/kargs.d/`, with the rest of the
  freeze-diagnosis kit. kdump.service is in `kdump-utils` (not kexec-tools) since F40.

- **2026-10-09** - **/etc audit**: the old install raised
  `fs.inotify.max_user_instances` to 8192 in `/etc/sysctl.d` (root disk). James's
  minikube e2e suites need it; now in `/usr/lib/sysctl.d/60-pugpal.conf`. Also
  found a freeze-diagnosis kit (lockup-panic sysctls, systemd watchdog, kdump,
  vitals-recorder) - see backlog.
- **2026-10-09** - **Package audit** (`just audit-packages`: `dnf repoquery
  --userinstalled` on the old install vs the image) found 151 missing
  packages, including **zsh - James's login shell** (he couldn't have logged
  in after `bootc switch`) and **git**. CLI/dev tools went into the image
  (`05-cli.sh`, `30-dev.sh`), GUI apps into the dotfiles' `flatpaks.txt`,
  Workstation/live-USB plumbing skipped. **Re-run it before migrating.**
- **2026-10-09** - **Docker uses ~635 GB on the root disk** (build cache 302 GB,
  608 images 172 GB, 17 volumes 148 GB) - an earlier `du` showed
  `/var/lib/docker` as 4K only because it's root-only and unreadable without
  sudo. Use `docker system df` (docker group) instead. Also: the two NVMe
  drives **swapped device names across a reboot**; runbook now says UUIDs only.
- **2026-10-09** - The first Flatpak installed on a fresh system (Spotify, in
  the VM) didn't appear in the DMS launcher until DMS restarted; the second
  (Flatseal) appeared instantly. DMS watches the XDG app dirs that exist at
  startup, and `/var/lib/flatpak/exports/share/applications` only appears with
  the first install. Fixed with tmpfiles (system + user) creating the dirs at
  boot. Also: system Flatpak installs over SSH fail silently without a polkit
  prompt - use sudo or a graphical terminal.
- **2026-10-09** - **First VM boot passed** (KVM, virgl on the RX 9070 XT):
  Hyprland session up, groups service worked, `docker run hello-world` without
  sudo, 1Password GIDs 921-923 correct, all PugPal units active. Known
  failures: `mcelog` (no MCE in VMs - harmless) and `bootloader-update`
  (`bootupctl: Parsing "/sysroot/.bootc-aleph.json": invalid type: null`) -
  not image-builder after all: see 2026-10-13 (rechunk dropped the labels).
  SSH is off by default (Silverblue). Fixed later the same day:
  `pugpal-vm-ssh.service` starts sshd only when `ConditionVirtualization=vm`.
- **2026-10-09** - **`just vm-ssh` ran part of a command on the dev PC.**
  `{{ cmd }}` was spliced unquoted into the ssh line, so `a; b` sent only `a`
  to the VM and ran `b` locally. Only read-only commands were affected. Fixed
  with `{{ quote(cmd) }}`. Lesson: verify `hostname`/`id` output when a VM
  check looks suspiciously like the host.
- **2026-10-09** - CI test-disk builds failed with `mount:
  /run/osbuild/containers/storage: permission denied` on **ubuntu-26.04**
  runners, with both bootc-image-builder and image-builder-cli, and with
  AppArmor unconfined. **ubuntu-24.04 works.** `build-disk.yml` now calls
  image-builder-cli directly (bootc-image-builder-action is deprecated and
  its replacement takes no blueprint); blueprints there reject
  `customizations.filesystem` for bootc.
- **2026-10-09** - CI qcow2 build failed: `cannot build manifest: failed to
  initialize bootc distro: missing required info: DefaultRootFs`. The image
  never declared an install filesystem (the template's local recipe hides this
  with `--rootfs=btrfs`). Fixed with
  `system_files/usr/lib/bootc/install/20-pugpal.toml` (btrfs).
- **2026-10-09** - 1Password's scriptlets created `onepassword`,
  `onepassword-cli`, `onepassword-mcp` at **GIDs 1000-1002** - the user range -
  so `/usr/bin/op` would have been setgid to the real user's own group. Now
  fixed GIDs via sysusers.d (921-923 then; 1500-1502 since 2026-10-12, see gotcha 3). Note: rpm runs
  systemd-sysusers mid-build, so sysusers.d entries shipped in `system_files`
  take effect *before* later stages' packages install.
- **2026-10-09** - The dev PC had **SVM disabled in the BIOS** (`SVM disabled
  (by BIOS) in MSR_VM_CR`), so there was no `/dev/kvm` and `just vm` fell back
  to unusably slow TCG. James enabled SVM Mode in the BIOS the same day;
  `/dev/kvm` now exists. If it ever disappears (BIOS reset/update), that's
  the first thing to check.
- **2026-10-09** - First build failed: `proton-vpn-daemon`'s `%posttrans` runs
  `systemctl start`, impossible in a container build, and dnf fails the whole
  transaction. Fix: deps normally, the daemon alone with `tsflags=noscripts`,
  enable its unit in `90-cleanup.sh`. Any other package whose scriptlets poke a
  running systemd will need the same treatment.
- **2026-10-09** - Lutris's weak deps pulled ~3 GB of system Wine the old
  install never had. Lutris is now installed with weak deps off, plus an
  explicit list of the recommends the old install did have.
- **2026-10-09** - `base-main:44` has no GNOME/GDM and no RPM Fusion; the plan
  assumed both. Switched to `silverblue-main:44` and negativo17 Steam.
