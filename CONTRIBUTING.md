# Contributing

## Tested on a new distro or device?

1. Fork this repo
2. Edit the tables in `README.md`
3. Submit a Pull Request

## Found a bug?

Open an issue with the output of:

```bash
uname -r
lsusb | grep "090c"
dkms status
systemctl status smiusbdisplay.service
journalctl -u smiusbdisplay --no-pager -n 50
ls -la /opt/siliconmotion/
lsmod | grep evdi
```

## Rules

- **Never commit proprietary binaries** — the `.gitignore` blocks them, but double-check
- Only scripts, docs, and config files belong in this repo
- The SMI driver binaries must be downloaded from [siliconmotion.com](https://www.siliconmotion.com/downloads/)
