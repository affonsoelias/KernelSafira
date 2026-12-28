# 3-VM Red vs. Blue Cyber Range Lab Guide (`v6.3`)

Kernel Safira ships a single `kernel.elf` binary that boots into **three distinct network roles** using Multiboot `-append` parameters, **Dual-NIC E1000/E1000e** drivers (`eth0`/`eth1`), and an **L3 IPv4 forwarding firewall (`FW_DIR_FWD`)**.

---

## Network Topology

```text
+-------------------+       mcast 230.0.0.1:1234       +------------------------+       mcast 230.0.0.2:1235       +-------------------+
|     RED TEAM      | <------------------------------> |      ROUTER / FW       | <------------------------------> |     BLUE TEAM     |
|  10.10.10.10/24   |     eth0: 10.10.10.1/24          |   Dual-NIC L3 Forward  |     eth1: 10.10.20.1/24          |  10.10.20.10/24   |
|  gw: 10.10.10.1   |     MAC 52:54:00:10:01:01        |   FW_DIR_FWD + TTL-1   |     MAC 52:54:00:20:01:01        |  gw: 10.10.20.1   |
+-------------------+                                  +------------------------+                                  +-------------------+
                                                                                                                            |
                                                                                                               (optional --hostfwd SLIRP)
                                                                                                                8080->80 | 2525->25
                                                                                                                2323->23 | 2222->2222
```

---

## 1-Command Launch

**Windows (PowerShell):**
```powershell
.\scripts\build.ps1 -Backend pascal
.\scripts\cyberrange.ps1             # isolated 3-VM range
.\scripts\cyberrange.ps1 -HostFwd    # expose Blue Team ports to localhost
.\scripts\cyberrange.ps1 -DryRun     # print commands without launching QEMU
```

**Linux / macOS (Bash):**
```bash
./scripts/build.sh --backend c
./scripts/cyberrange.sh              # isolated 3-VM range
./scripts/cyberrange.sh --hostfwd    # expose Blue Team ports to localhost
./scripts/cyberrange.sh --dry-run    # print commands without launching QEMU
```

---

## Multiboot `-append` Parameters

| Key | Example | Purpose |
| :--- | :--- | :--- |
| `ip=` / `mask=` | `10.10.10.1` / `255.255.255.0` | Primary NIC (`eth0`) IPv4 address & netmask |
| `gw=` / `dns=` | `10.10.10.1` / `10.0.2.3` | Default gateway & DNS resolver |
| `ip1=` / `mask1=` | `10.10.20.1` / `255.255.255.0` | Secondary NIC (`eth1`) IPv4 address & netmask |
| `role=` | `red` \| `blue` \| `router` | Sets VM role (`router` auto-enables L3 forwarding) |
| `fwd=` | `1` \| `0` | Explicitly enables/disables IPv4 forwarding |

---

## 6 Hands-On Labs

1. **Recon & Routing Inspection:** Run `netinfo` on all 3 VMs. On **Router/FW**, run `router run` to forward packets between `eth0` and `eth1` in real time.
2. **Port Scanning & Sniffing:** From **Red Team**, run `portscan 10.10.20.10 20 120` and `pktcraft 10.10.20.10 64`. Inspect captured headers on **Router/FW** via `sniffer dump`.
3. **Target Exploitation (Web / Mail / Honeypot):** On **Blue Team**, start `httpd --lab`, `maild`, and `honeypot` (or supervise via `svcctl boot`). Probe from **Red Team** (or host with `-HostFwd`):
   - `snc 10.10.20.10 80 GET /../version.txt HTTP/1.0`
   - `snc 10.10.20.10 25 SEND eve bob Alert Check_Logs`
   - `snc 10.10.20.10 23 admin:1234`
4. **Reverse Engineering & Debugging:** Compile `crackme1.dels` / `crackme2.dels` and analyze them with `cutter info`, `cutter disasm`, and `dbg crackme1.elf`.
5. **Blue Team Defense & Incident Response:** Run `ids --scan --ban` to detect `PORTSCAN`, `HONEYPOT_HIT`, and `WEB_ATTACK`, trigger the AC97 alert chime, and auto-inject firewall `DENY` rules. Consolidate evidence with `audit dump` and `audit report`.
6. **File Extension Spoofing Forensics (`v6.1`):** On **Blue Team**, compile a binary disguised as a text note (`compile demo.dels report.txt`) and run:
   ```text
   safira> file report.txt
   safira> cutter info report.txt
   safira> cutter entropy report.txt
   ```
   Confirm `file` flags the `ELF64` magic-byte mismatch against `.txt`, then inspect its entry point and sections with `cutter` (or right-click -> **`Inspect`** / **`Cutter`** in the GUI File Manager).

> **GUI Tip (`v6.3`):** On any VM, type `gui` and open the **`SecLab`** desktop icon (or **Start Menu -> `Security Suite`**) to use the 5-tab panel (`1:Tools`, `2:Firewall`, `3:Sniffer`, `4:Pentest`, `5:SOC/IDS`) for live sniffing, 8-port scanning (`10.10.20.10` preset), firewall rules, L3 forwarding toggle, and `IDS Scan+Ban`.

---

## Troubleshooting

- **Verify generated QEMU commands first:** run `.\scripts\cyberrange.ps1 -DryRun` (or `./scripts/cyberrange.sh --dry-run`) to inspect exact `-append`, MAC, and `mcast` arguments before spawning 3 windows.
- **No traffic between VMs (host firewall):** UDP multicast groups `230.0.0.1:1234` and `230.0.0.2:1235` use loopback multicast. Ensure your host firewall allows QEMU UDP traffic on localhost (or test services locally on a single VM via `127.0.0.1`).
- **Host port forwarding conflicts (`-HostFwd`):** check that host ports `8080`, `2525`, `2323`, and `2222` are free before launching with `-HostFwd` / `--hostfwd`.
- **Forgot to start the router loop:** the **Router/FW** VM forwards frames while `router run` is active. Run `router status` to verify `fwd=on` and both NICs are up (`eth0` & `eth1`).
