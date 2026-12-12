# 0008: Telegram for alert delivery

**Status:** Accepted · 2026-12-06

## Context
Alertmanager needs to reach a phone reliably, at no cost, with no extra infrastructure in the cluster. Options considered:
- **iMessage:** no API, not possible.
- **Discord:** works, but alerts get buried in a chat app used for other things.
- **ntfy:** good, but self-hosting needs public exposure, and the hosted tier is a third-party relay.
- **Pushover:** a paid license.
- **Telegram:** native Alertmanager receiver, free, instant push to iOS.

## Decision
Use Alertmanager's native `telegram_configs` receiver with a dedicated bot (astro-bot).
- The bot token is SOPS-encrypted in Git and mounted into Alertmanager as a file (`bot_token_file`), so it never appears in rendered config.
- Watchdog and InfoInhibitor route to a null receiver.
- Resolved notifications are on.

## Consequences
- Alerts reach the phone in seconds. Validated end to end with a test alert and with a real `KubeAggregatedAPIDown`.
- It depends on Telegram's service being up. An out-of-cluster dead-man's switch (Uptime Kuma on the Pi) is planned to cover "the whole cluster is down".
- Rotating the token means re-encrypting one secret.