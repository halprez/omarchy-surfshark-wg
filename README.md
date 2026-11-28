# Surfshark WireGuard for Omarchy

A bar widget for [Omarchy](https://omarchy.org) that replaces the Surfshark desktop app with plain
**WireGuard + NetworkManager**: no daemon, no snap, no sudo to connect.

![Panel](assets/panel.png)

## Features

- **Clear VPN state on the bar**: a lock shield while connected, a red crossed-out shield while you
  are unprotected.
- **Current connection**: country, flag and city of the server you are on.
- **One-click server switching** from the list of servers you imported.
- **Kill switch**: blocks all Internet traffic that does not go through the VPN.
- **Live traffic monitor**: download and upload speed with a 2-minute graph, plus session totals.
- **Connection health**: public IP and location, tunnel IP, server endpoint, time connected and
  latency.
- Keyboard friendly, follows your Omarchy theme, English and Spanish.

| Connected | Disconnected |
|---|---|
| ![on](assets/bar-on.png) | ![off](assets/bar-off.png) |

## Install

```bash
omarchy plugin add https://github.com/halprez/omarchy-surfshark-wg.git --enable
```

Requirements: NetworkManager (Omarchy default), `wireguard-tools` (optional, for `wg`), `curl`.

Optionally put the CLI on your `PATH`:

```bash
ln -sf ~/.config/omarchy/plugins/halprez.surfshark-wg/bin/surfshark-wg ~/.local/bin/surfshark-wg
```

## Add your Surfshark servers

1. Go to **my.surfshark.com → VPN → Manual setup → Desktop or mobile → WireGuard**.
2. Generate a key pair, then download a `.conf` file for each location you want.
3. Import them (reads every `.conf` in `~/Downloads` by default):

   ```bash
   surfshark-wg import            # or: surfshark-wg import ~/path/to/configs
   ```

Each server becomes a NetworkManager connection named after its location (`ss-es-mad`,
`ss-us-nyc`…), with autoconnect off. The private keys are stored by NetworkManager in
`/etc/NetworkManager/system-connections/` (root only), so you can delete the downloaded files
afterwards.

## Usage

| On the bar | |
|---|---|
| Click | Open the panel |
| Right click | Connect to the last server / disconnect |
| Middle click | Refresh |

| In the panel | |
|---|---|
| `↑` `↓` / `j` `k` | Move between the switch and the servers |
| `Enter` / `Space` | Toggle / connect to the selected server |
| `t` | Connect / disconnect |
| `k` | Kill switch on / off |
| `r` | Refresh status, public IP and latency |
| `Esc` | Close |

### CLI

```
surfshark-wg import [dir|file.conf...]   Import Surfshark WireGuard configs
surfshark-wg list                        List imported servers
surfshark-wg up <server>                 Connect (e.g. es-mad)
surfshark-wg down                        Disconnect
surfshark-wg toggle                      Connect to the last server, or disconnect
surfshark-wg pick                        Choose a server from the Omarchy menu
surfshark-wg remove <server>             Delete an imported server
surfshark-wg status                      JSON status (used by the widget)
surfshark-wg publicip                    Public IP and location (asks ipinfo.io)
surfshark-wg latency                     Round trip to 1.1.1.1 in ms
surfshark-wg killswitch install|on|off|toggle|status|uninstall
```

IPC, for keybindings or scripts:

```bash
omarchy-shell halprez.surfshark-wg toggle            # open/close the panel
omarchy-shell halprez.surfshark-wg togglePower       # connect/disconnect
omarchy-shell halprez.surfshark-wg connect es-mad
omarchy-shell halprez.surfshark-wg status
```

## Kill switch

When it is on, nothing reaches the Internet unless it goes through a Surfshark tunnel. If the VPN
drops, or you disconnect, traffic is blocked instead of leaking through your normal connection.

One-time setup (asks for your password once, or click the kill switch row in the panel):

```bash
surfshark-wg killswitch install
surfshark-wg killswitch on        # or the switch in the panel, or `k`
surfshark-wg killswitch off
```

How it works:

- A root-owned helper in `/usr/local/lib/surfshark-wg/killswitch` loads its own nftables table
  (`inet surfshark_killswitch`). It does not touch ufw or your other firewall rules, and it can
  only add blocking on top of them.
- A sudoers rule lets your user run that helper (and only it) without a password, so the panel
  can switch it on and off.
- A systemd service (`surfshark-wg-killswitch.service`) restores it at boot, before the network
  comes up, if you left it on.

Still allowed while it is on: the `ss-*` tunnels, loopback, your LAN and other private ranges,
Tailscale's `tailscale0`, DHCP, DNS (ports 53 and 853, so the VPN can resolve its server) and
WireGuard handshakes. Public IPv6 is blocked too, which also stops IPv6 leaks while connected.
Docker containers are covered as well.

Trade-offs: with the VPN down, DNS lookups can still leave (no other traffic does), and
Tailscale cannot reach its coordination servers until the VPN is back.

After a plugin update the panel will say the helper is outdated; click it to reinstall.
Remove everything with `surfshark-wg killswitch uninstall`.

## Privacy

The widget only reads local state (`nmcli`, `/sys/class/net`). While the panel is open and the
VPN is up it asks `ipinfo.io` for your public IP (to confirm traffic leaves through Surfshark)
and pings `1.1.1.1` for latency. Set `SURFSHARK_WG_PING_HOST` to use another host.

## Notes

- Not affiliated with Surfshark. Works with any WireGuard config whose connection name starts
  with `ss-` (change the prefix with `SURFSHARK_WG_PREFIX`).

## Uninstall

```bash
surfshark-wg killswitch uninstall                                  # if you installed it
omarchy plugin remove halprez.surfshark-wg
for s in $(surfshark-wg list); do surfshark-wg remove "$s"; done   # optional: delete servers
```

## License

MIT
