# Surfshark WireGuard for Omarchy

A bar widget for [Omarchy](https://omarchy.org) that replaces the Surfshark desktop app with plain
**WireGuard + NetworkManager**: no daemon, no snap, no sudo to connect.

![Panel](assets/panel.png)

## Features

- **Clear VPN state on the bar**: a lock shield while connected, a red crossed-out shield while you
  are unprotected.
- **Current connection**: country, flag and city of the server you are on.
- **One-click server switching** from the list of servers you imported.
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
```

IPC, for keybindings or scripts:

```bash
omarchy-shell halprez.surfshark-wg toggle            # open/close the panel
omarchy-shell halprez.surfshark-wg togglePower       # connect/disconnect
omarchy-shell halprez.surfshark-wg connect es-mad
omarchy-shell halprez.surfshark-wg status
```

## Privacy

The widget only reads local state (`nmcli`, `/sys/class/net`). While the panel is open and the
VPN is up it asks `ipinfo.io` for your public IP (to confirm traffic leaves through Surfshark)
and pings `1.1.1.1` for latency. Set `SURFSHARK_WG_PING_HOST` to use another host.

## Notes

- There is no kill switch: if the tunnel drops, traffic goes out normally. Use a firewall rule
  if you need one.
- Not affiliated with Surfshark. Works with any WireGuard config whose connection name starts
  with `ss-` (change the prefix with `SURFSHARK_WG_PREFIX`).

## Uninstall

```bash
omarchy plugin remove halprez.surfshark-wg
for s in $(surfshark-wg list); do surfshark-wg remove "$s"; done   # optional: delete servers
```

## License

MIT
