#!/usr/bin/env bash
# Smoke-test a built PugPal image without booting it.
#   tests/check-image.sh [image]      (default: localhost/pugpal:latest)
# Runs the checks inside a throwaway rootless container; prints one line per
# check and exits non-zero if any failed.
set -euo pipefail
image="${1:-localhost/pugpal:latest}"

podman run --rm -i --entrypoint /usr/bin/bash "$image" -s <<'INNER'
fail=0
ok()  { printf '  ok    %s\n' "$1"; }
bad() { printf '  FAIL  %s\n' "$1"; fail=1; }
check() { local desc="$1"; shift; if "$@" >/dev/null 2>&1; then ok "$desc"; else bad "$desc"; fi; }

echo "== packages"
for p in hyprland hyprlock hypridle xdg-desktop-portal-hyprland uwsm waybar kitty \
         gnome-shell gdm \
         lutris gamescope gamemode mangohud vulkan-loader.i686 mesa-vulkan-drivers.i686 libglvnd-glx.i686 ntsync-autoload steam-devices \
         docker-ce docker-compose-plugin docker-buildx-plugin code libvirt-daemon-kvm virt-manager neovim gh \
         google-chrome-stable 1password 1password-cli coolercontrold proton-vpn-gnome-desktop; do
    check "$p" rpm -q "$p"
done
check "no kernel-devel (bcc uses kheaders; it never matched the kernel anyway)" bash -c '! rpm -q kernel-devel'
check "no system wine (Lutris uses GE-Proton runners)" bash -c '! rpm -q wine-core'
check "no Firefox (Chrome is the browser)" bash -c '! rpm -q firefox'
check "no quickshell debuginfo" bash -c '! rpm -q quickshell-debuginfo && ! rpm -q quickshell-debugsource'
check "no nodejs22-docs" bash -c '! rpm -q nodejs22-docs'
check "no CoolerControl GUI (web UI on :11987)" bash -c '! rpm -q coolercontrol && ! rpm -q qt6-qtwebengine'
for p in dms dms-cli dgop matugen ibm-plex-sans-fonts ibm-plex-mono-fonts; do check "$p" rpm -q "$p"; done
check "quickshell is PugPal's own build" bash -c 'rpm -q --qf "%{RELEASE}" quickshell | grep -q pugpal'
check "LSP LADSPA plugins (PodMic Tuned filter-chain)" test -f /usr/lib64/ladspa/lsp-plugins-ladspa.so
check "Archivo font installed" bash -c 'fc-list | grep -qi archivo'
check "no avengemedia COPR left" bash -c '! ls /etc/yum.repos.d/ | grep -qi avengemedia'
for p in wf-recorder swappy grim slurp; do check "$p (screenshots/recording)" rpm -q "$p"; done
for p in zsh git fastfetch bat yq jq tmux ripgrep nmap plocate nodejs22 nodejs22-npm helm kubernetes1.35-client azure-cli minikube v4l-utils rocminfo restic; do check "$p" rpm -q "$p"; done
check "zsh at /bin/zsh (James's login shell)" test -x /bin/zsh
check "whisper-cli runs (pugrec transcripts)" bash -c 'whisper-cli --help 2>&1 | grep -q usage'
check "whisper-cli has the Vulkan backend" bash -c 'ldd /usr/bin/whisper-cli | grep -q libvulkan'
check "deep-filter runs (pugrec audio clean-up)" deep-filter --version
check "hyprland pinned to 0.57" bash -c 'rpm -q --qf "%{VERSION}" hyprland | grep -q "^0\.57"'

echo "== virtual cameras"
check "v4l2loopback module for the image's kernel" bash -c 'modinfo -k "$(ls /usr/lib/modules | head -1)" v4l2loopback'
check "v4l2loopback loads at boot" test -f /usr/lib/modules-load.d/v4l2loopback.conf
check "PugPal Cam at /dev/video42" grep -qE '^options v4l2loopback .*video_nr=42,43 .*card_label="PugPal Cam,' /usr/lib/modprobe.d/99-pugpal-v4l2loopback.conf
check "pugcam state dir on /var (wheel-writable)" grep -qx "d /var/lib/pugcam 0775 root wheel -" /usr/lib/tmpfiles.d/pugpal-pugcam.conf

echo "== /opt is a real directory with the /opt apps in it"
check "/opt is not a symlink"          test ! -L /opt
check "chrome binary"                  test -x /opt/google/chrome/chrome
check "1Password binary"               test -x /opt/1Password/1password
check "1Password helper is setgid"     test -g /opt/1Password/1Password-BrowserSupport
for f in /opt/1Password/1Password-BrowserSupport /usr/bin/op /opt/1Password/1password-mcp; do
    check "$f setgid group matches sysusers GID (>= 1000, 1Password requires it)" bash -c '
        grp=$(stat -c %G "$1"); gid=$(stat -c %g "$1")
        [[ $gid -gt 1000 ]] && grep -Eq "^g +${grp} +${gid}\$" /usr/lib/sysusers.d/pugpal.conf' _ "$f"
done
check "no package-created group in the user GID range (bar the fixed 1Password ones)" bash -c '
    ! awk -F: "\$3>=1000 && \$3<60000 && \$1 !~ /^onepassword(-cli|-mcp)?\$/" /etc/group | grep -q .'

echo "== sessions"
check "Hyprland wayland session"  bash -c 'ls /usr/share/wayland-sessions/ | grep -qi hyprland'
check "plain 'Hyprland' is the uwsm session" bash -c 'grep -qx "Name=Hyprland" /usr/share/wayland-sessions/hyprland-uwsm.desktop && ! grep -qx "Name=Hyprland" /usr/share/wayland-sessions/hyprland.desktop'
check "GNOME wayland session"     bash -c 'ls /usr/share/wayland-sessions/ | grep -qi gnome'

echo "== services"
for u in docker.service coolercontrold.service libvirtd.socket vitals-recorder.timer pugpal-groups.service pugpal-firstboot.service pugpal-prune.timer pugpal-vm-ssh.service kdump.service me.proton.vpn.split_tunneling.service gdm.service; do
    check "$u enabled" systemctl is-enabled "$u"
done

echo "== no build-time repos left behind"
check "flatpak exports dir created at boot (DMS launcher sees first Flatpak)" grep -q "/var/lib/flatpak/exports/share/applications" /usr/lib/tmpfiles.d/pugpal-flatpak-exports.conf
check "pugpal-prune never prunes volumes" bash -c '! grep -E "^[^#]*(--volumes|volume prune)" /usr/libexec/pugpal-prune'
check "ujust pugpal-clean recipe" grep -q "^pugpal-clean:" /usr/share/ublue-os/just/60-custom.just
check "inotify limit raised for minikube docker-driver clusters" grep -qE "^fs.inotify.max_user_instances *= *8192" /usr/lib/sysctl.d/60-pugpal.conf
check "no machine-specific kargs in the image (they're in machine profiles)" bash -c '! ls /usr/lib/bootc/kargs.d/ 2>/dev/null | grep -q pugpal'
check "freeze kit: lockup panics" grep -q "kernel.softlockup_panic *= *1" /usr/lib/sysctl.d/61-pugpal-freeze-capture.conf
check "freeze kit: watchdog" grep -q "RuntimeWatchdogSec=120" /usr/lib/systemd/system.conf.d/99-pugpal-watchdog.conf
check "image updates staged twice a week (Wed + Sun 04:00), not daily" bash -c 'd=/usr/lib/systemd/system/rpm-ostreed-automatic.timer.d; [[ $(ls $d | tail -1) == zz-pugpal-schedule.conf ]] && grep -qx "OnCalendar=" $d/zz-pugpal-schedule.conf && grep -qx "OnCalendar=Wed,Sun \*-\*-\* 04:00:00" $d/zz-pugpal-schedule.conf'
check "kdump skipped without a crashkernel karg" grep -qx "ConditionKernelCommandLine=crashkernel" /usr/lib/systemd/system/kdump.service.d/pugpal.conf
check "first-boot setup parses" python3 -c 'import ast; ast.parse(open("/usr/libexec/pugpal-setup").read())'
check "first-boot setup runs" /usr/libexec/pugpal-setup --help
check "first-boot setup never offers internal disks from a USB install" grep -q "running from a USB disk" /usr/libexec/pugpal-setup
check "first-boot setup uses tty1" grep -qx "TTYPath=/dev/tty1" /usr/lib/systemd/system/pugpal-firstboot.service
check "uwsm session id the setup sets as default exists" test -f /usr/share/wayland-sessions/hyprland-uwsm.desktop
check "nmtui for Wi-Fi during setup" command -v nmtui
check "ujust pugpal-machine recipe" grep -q "^pugpal-machine:" /usr/share/ublue-os/just/60-custom.just
check "VM-only sshd (never on real hardware)" grep -qx "ConditionVirtualization=vm" /usr/lib/systemd/system/pugpal-vm-ssh.service
check "sshd itself not enabled" bash -c "! systemctl is-enabled sshd.service >/dev/null 2>&1"
check "bootc install has a default root fs" grep -q "type = \"btrfs\"" /usr/lib/bootc/install/20-pugpal.toml
check "no third-party repo files" bash -c '! ls /etc/yum.repos.d/ | grep -Ei "docker|vscode|chrome|1password|proton|steam|copr.*(hyprland|protonplus|coolercontrol)"'

exit $fail
INNER
