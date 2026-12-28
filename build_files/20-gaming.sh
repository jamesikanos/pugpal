#!/bin/bash
# Gaming: Lutris (WoW), gamescope, and the 32-bit graphics stack Wine
# needs. The RX 9070 runs on Mesa/RADV, so no proprietary driver is involved.
#
# Lutris stays an RPM, not the Flatpak: the Flatpak keeps its data under
# ~/.var/app, which would orphan the existing ~/.config/lutris,
# ~/.local/share/lutris runners and the ~/Games prefix.

set -euxo pipefail

# Lutris without weak deps: its Recommends pull in system Wine (~3 GB), which
# the old install never had - WoW runs on a GE-Proton runner from
# ~/.local/share/lutris/runners. The recommends the old install *did* have are
# listed explicitly below.
dnf5 -y install --setopt=install_weak_deps=False lutris
dnf5 -y install \
    cabextract \
    fluid-soundfont-gs \
    libFAudio libFAudio.i686 \
    libXScrnSaver.i686 \
    mesa-libGL.i686 \
    pipewire.i686 \
    xrandr

dnf5 -y install \
    gamescope \
    gamemode gamemode.i686 \
    mangohud mangohud.i686 \
    mesa-dri-drivers.i686 \
    mesa-vulkan-drivers.i686 \
    vulkan-loader.i686 \
    vulkan-tools

# Steam and ProtonPlus are not in the image: fewer third-party packages running
# scriptlets as root in this build. Steam is a Flatpak away if ever needed. Its
# RPM used to pull in the packages below, which Wine/Proton games can use too
# (WoW has /dev/ntsync and the 32-bit Vulkan stack open), so keep them here.
# steam-devices is Fedora's: controller udev rules.
dnf5 -y install \
    NetworkManager-libnm.i686 \
    SDL3.i686 \
    alsa-plugins-pulseaudio \
    bzip2-libs.i686 \
    fontconfig.i686 \
    libICE.i686 \
    libXext.i686 \
    libXinerama.i686 \
    libXtst.i686 \
    libatomic.i686 \
    libdrm.i686 \
    libglvnd-glx.i686 \
    libnsl.i686 \
    libva.i686 \
    libvdpau.i686 \
    mesa-libEGL.i686 \
    nss.i686 \
    ntsync-autoload \
    openal-soft.i686 \
    pipewire-libs.i686 \
    pulseaudio-libs.i686 \
    steam-devices \
    zenity
