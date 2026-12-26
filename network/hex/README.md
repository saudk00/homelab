# MikroTik hEX

`config.rsc` is the router's configuration, exported from the hEX (E50UG) on RouterOS 7.25.3. It is here so the router can be rebuilt and so changes to it are reviewed like everything else.

The export contains no passwords, keys or user accounts; RouterOS leaves those out by default. The serial number and software ID are stripped before committing.

## What differs from factory defaults

The firewall, NAT and IPv6 rules are MikroTik's defaults, unchanged. The changes are:

| Setting | Value |
|---|---|
| LAN subnet | 192.168.10.0/24, router at 192.168.10.1 (default is 192.168.88.0/24) |
| DHCP range | 192.168.10.100 to 192.168.10.199 |
| DNS handed out by DHCP | 192.168.10.241 (Blocky), then 1.1.1.1 |
| Services turned off | FTP, Telnet, API, API-SSL |
| Time zone | America/Los_Angeles |
| Admin password | Set by hand. Not in this file and not in Git. |

The default rules are what isolate the lab from the house LAN: the input chain drops anything not arriving from the LAN side, and the forward chain drops new connections from WAN that are not port-forwarded. Nothing is port-forwarded.

## Changing the router

1. Make the change on the hEX.
2. Export again and replace `config.rsc`:

   ```bash
   ssh admin@192.168.10.1 /export > ~/hex-export.rsc
   grep -v '^#' ~/hex-export.rsc | tr -d '\r' > network/hex/config.rsc
   ```

3. Open a pull request. The diff is the change.

## Checking for drift

This prints nothing when the router matches Git:

```bash
ssh admin@192.168.10.1 /export > /tmp/hex-live.rsc
grep -v "^#" /tmp/hex-live.rsc | tr -d "\r" | diff - network/hex/config.rsc
rm /tmp/hex-live.rsc
```

## Restoring

Not yet tested on a spare device. Because the config is close to factory defaults, the dependable path on a new or reset hEX is to apply the six settings in the table above by hand, then run the drift check until it prints nothing.

RouterOS can also import the file directly (`/import file-name=config.rsc` on a router reset with no default configuration). Treat that as unverified until it has been drilled.
