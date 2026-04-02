# SMI USB Display Driver — Arch Linux Installer

### One-command installer for Silicon Motion USB Display drivers on Arch-based distros.

The official SMI driver only supports Ubuntu (`apt`). This project makes it work on **CachyOS, Arch Linux, EndeavourOS, Manjaro** and others.

> 🇧🇷 **[Leia em Português](#português)** abaixo

---

## Is this for me?

Plug in your adapter and run:

```bash
lsusb | grep "090c"
```

If you see something like this, **yes — this is for you**:

```
ID 090c:0768 Silicon Motion, Inc.  SMI USB Display
ID 090c:0770 Silicon Motion, Inc.  USB Display
```

**Common brands:** Wavlink, HyperDrive, StarTech, ASUS (portable monitors), Aura

> ⚠️ **NOT for DisplayLink** devices (vendor `17e9`). For those, use the [Arch Wiki DisplayLink guide](https://wiki.archlinux.org/title/DisplayLink).

---

## Easy Install (3 steps)

### Step 1 — Install prerequisites

```bash
# Install base dependencies
sudo pacman -S --needed dkms libdrm pkgconf base-devel

# Install kernel headers (pick the right one for your kernel)
sudo pacman -S linux-cachyos-headers    # CachyOS
# sudo pacman -S linux-headers          # Arch
# sudo pacman -S linux-lts-headers      # LTS kernel

# Install EVDI from AUR
paru -S evdi-dkms
# or: yay -S evdi-dkms
```

### Step 2 — Download the official driver

Go to **https://www.siliconmotion.com/downloads/** and download:

> **SMI USB Display for Linux** → `SMI-USB-Display-for-Linux-*.zip`

Extract the `.zip` — you'll get a `.run` file like `SMIUSBDisplay-driver.2.22.1.0.run`.

### Step 3 — Clone and install

```bash
git clone https://github.com/GrupoPegazus/smi-usbdisplay-archlinux.git
cd smi-usbdisplay-archlinux

# Point the installer to your .run file
sudo bash install.sh ~/Downloads/SMIUSBDisplay-driver.*.run

# Reboot
sudo reboot
```

**Done.** Connect your USB display after reboot.

---

## Verify it works

```bash
# Check the service is running
systemctl status smiusbdisplay.service

# Check EVDI module is loaded
lsmod | grep evdi

# Check your device is detected
lsusb | grep "090c"
```

On **KDE Plasma (Wayland)**: the monitor should appear in System Settings → Display.

On **X11**: use `xrandr --listproviders` to see the new display output.

---

## Uninstall

```bash
sudo bash install.sh --uninstall
sudo reboot
```

---

## How we figured this out

This installer was born from a real troubleshooting session. Here's what we learned:

1. **The Wavlink adapter is NOT DisplayLink.** Running `lsusb` showed vendor `090c` (Silicon Motion), not `17e9` (DisplayLink). These are completely different drivers.

2. **The official `.run` installer is Ubuntu-only.** It calls `apt` to install dependencies, which fails on Arch-based distros with `apt: command not found`.

3. **The solution:** Extract the `.run`, skip the Ubuntu-specific parts, and manually install the components:
   - `SMIUSBDisplayManager` daemon → `/opt/siliconmotion/`
   - Firmware files (`.bin`) → `/opt/siliconmotion/`
   - `libevdi` compiled from included source
   - udev rules for USB hotplug detection
   - systemd service for automatic startup

4. **EVDI is shared.** Both DisplayLink and Silicon Motion use the EVDI kernel module. The `evdi-dkms` package from AUR works for both.

5. **Wayland vs X11:** Wayland should work without extra config. Some users report better results on X11 — the installer configures both.

---

## What the script does

| Step | What | Where |
|------|-------|-------|
| 1 | Extracts the `.run` file | temp directory |
| 2 | Checks dependencies (`dkms`, `libdrm`, `pkgconf`, kernel headers, `evdi`) | — |
| 3 | Installs `SMIUSBDisplayManager` daemon | `/opt/siliconmotion/` |
| 4 | Installs firmware (`Bootloader*.bin`, `firmware0.bin`, `USBDisplay.bin`) | `/opt/siliconmotion/` |
| 5 | Builds `libevdi` from SMI source | `/opt/siliconmotion/libevdi.so` |
| 6 | Creates udev rules + systemd service | `/etc/udev/rules.d/`, `/usr/lib/systemd/system/` |
| 7 | Adds Xorg modesetting config | `/usr/share/X11/xorg.conf.d/20-smi.conf` |

No proprietary files are included in this repo — you download them from Silicon Motion.

---

## Troubleshooting

<details>
<summary><strong>Service not starting / evdi not loaded</strong></summary>

```bash
dkms status                              # should show evdi: installed
systemctl status smiusbdisplay.service   # check errors
journalctl -u smiusbdisplay -n 30        # detailed logs
```

If EVDI is not installed, reinstall:
```bash
paru -S evdi-dkms
sudo pacman -S linux-cachyos-headers   # match your kernel
sudo reboot
```
</details>

<details>
<summary><strong>Monitor not detected after suspend/resume</strong></summary>

```bash
sudo systemctl restart smiusbdisplay
# or physically disconnect and reconnect the USB adapter
```
</details>

<details>
<summary><strong>Bad rendering on Wayland</strong></summary>

Try switching to an X11 session at your login screen. Some Silicon Motion chips work better with X11.
</details>

<details>
<summary><strong>Kernel update broke the driver</strong></summary>

After kernel updates, reinstall headers and reboot:
```bash
sudo pacman -S linux-cachyos-headers   # match your kernel
sudo reboot
```

Check DKMS rebuilt the module:
```bash
dkms status
```
</details>

<details>
<summary><strong>"libevdi.so not found" error</strong></summary>

The installer creates symlinks at `/usr/lib/libevdi.so.0` and `/usr/lib/libevdi.so.1`. If they're broken:
```bash
sudo ln -sf /opt/siliconmotion/libevdi.so /usr/lib/libevdi.so.0
sudo ln -sf /opt/siliconmotion/libevdi.so /usr/lib/libevdi.so.1
sudo systemctl restart smiusbdisplay
```
</details>

---

## Tested

| Distro | Kernel | Desktop | Status |
|--------|--------|---------|--------|
| CachyOS | 6.19.9-1-cachyos | KDE Plasma (Wayland) | ✅ Works |
| Arch Linux | — | — | 🔲 Help us test! |
| EndeavourOS | — | — | 🔲 Help us test! |
| Manjaro | — | — | 🔲 Help us test! |

| Device | USB ID | Status |
|--------|--------|--------|
| Wavlink USB-HDMI adapter | `090c:0768` | ✅ Works |
| *Add yours via Pull Request!* | | |

---

## Contributing

Tested on your distro or device? Please submit a PR!

See [CONTRIBUTING.md](CONTRIBUTING.md) for details.

---

## Credits

- [Silicon Motion](https://www.siliconmotion.com/) — original driver
- [EVDI / DisplayLink](https://github.com/DisplayLink/evdi) — virtual display kernel module
- [steamos-smiusbdisplay-drivers](https://github.com/ian-h-chamberlain/steamos-smiusbdisplay-drivers) — SteamOS reference (complex install via containers)
- [Arch Wiki - DisplayLink](https://wiki.archlinux.org/title/DisplayLink) — EVDI documentation
- [Manjaro Forum thread](https://forum.manjaro.org/t/usb-c-video-output-silicon-motion-usb-display/178350) — community discussion that had no solution until now

## License

Script and docs: [MIT](LICENSE). Silicon Motion binaries/firmware are proprietary (not included).

---

---

# Português

## O que é isso?

Instalador do **driver Silicon Motion (SMI) USB Display** adaptado para distros baseadas em Arch Linux.

O driver oficial da Silicon Motion só funciona em Ubuntu (usa `apt`). Este projeto resolve isso para **CachyOS, Arch, EndeavourOS, Manjaro** e outras.

## É pra mim?

Conecte seu adaptador e rode:

```bash
lsusb | grep "090c"
```

Se aparecer algo com `090c`, **sim**. Marcas comuns: **Wavlink, HyperDrive, StarTech, ASUS (monitores portáteis), Aura**.

> ⚠️ Se o vendor for `17e9`, seu dispositivo é **DisplayLink**, não Silicon Motion. Use o [guia do Arch Wiki](https://wiki.archlinux.org/title/DisplayLink).

## Instalação Fácil (3 passos)

### Passo 1 — Pré-requisitos

```bash
sudo pacman -S --needed dkms libdrm pkgconf base-devel

# Headers do kernel (ajuste pro seu kernel - veja com: uname -r)
sudo pacman -S linux-cachyos-headers

# EVDI do AUR
paru -S evdi-dkms
```

### Passo 2 — Baixar o driver oficial

Acesse **https://www.siliconmotion.com/downloads/** e baixe o **SMI USB Display for Linux** (`.zip`).

Extraia o `.zip` — vai ter um `.run` dentro.

### Passo 3 — Clonar e instalar

```bash
git clone https://github.com/GrupoPegazus/smi-usbdisplay-archlinux.git
cd smi-usbdisplay-archlinux
sudo bash install.sh ~/Downloads/SMIUSBDisplay-driver.*.run
sudo reboot
```

**Pronto.** Conecte o monitor USB após reiniciar.

## Verificar

```bash
systemctl status smiusbdisplay.service   # deve estar "active (running)"
lsmod | grep evdi                         # deve aparecer o módulo
```

## Desinstalar

```bash
sudo bash install.sh --uninstall
sudo reboot
```

## Como descobrimos tudo isso

Este instalador nasceu de uma sessão real de troubleshooting:

1. O adaptador Wavlink **não é DisplayLink** — é Silicon Motion (vendor `090c`)
2. O instalador oficial `.run` só roda em Ubuntu — chama `apt` que não existe no Arch
3. A solução: extrair o `.run`, pular as partes específicas do Ubuntu, instalar os componentes manualmente
4. O EVDI é compartilhado entre DisplayLink e Silicon Motion — o pacote `evdi-dkms` do AUR funciona pra ambos
5. Wayland funciona sem config extra; X11 pode ter resultados melhores em alguns chips

---

*Feito com 💚 por [Grupo Pegazus](https://github.com/GrupoPegazus)*
