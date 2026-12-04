# BSS Hopper: local queue

All Roblox clients must run on the same computer as the queue service.

Run `Start-HopperLocal.ps1` before starting searchers and the looter. Keep the server running; after restarting Windows, launch it again. The launcher uses the Python runtime already installed on this PC.

The queue listens on `127.0.0.1:18889` only. Discord and Telegram sends/polling are disabled. The existing auto-rejoin heartbeat on port 18888 is separate and unchanged.

Keep your existing GitHub loader: `main.lua` loads the local client. Enable searchers on the searching accounts and Looter on the collecting account. Its HUD displays active status and up to seven eligible queued targets. Existing Vicious-first behavior is preserved; sprouts follow in rarity order, then puffshrooms. Targets expire automatically.

The HTTP service has no authentication and trusts other processes on this PC. Do not expose it through a tunnel or bind it to a public interface.

Validated: Python syntax and local HTTP queue behavior. Multi-account Roblox behavior still requires an in-game test.

## Shared server coordination (v2.7)

Update Hopper on every account and restart the local service with both `hopper_local_server.py` and `server_coordinator.py` in the same folder. Claims are atomic: concurrent Hopper teleports cannot reserve the same destination for different accounts. If the service is unavailable, Hopper pauses teleports.

Checked history and the 1000-server counter are shared across accounts. Reservations, occupied servers and history persist in `shared_servers.json` beside the service. The next account session reclaims its old records; an active reservation is never dropped just because heartbeat is delayed. A looter may enter a reported server after the searcher has departed, even though that server was already checked.

Only teleports performed by the updated Hopper are coordinated. Manually joining a server or an external launch tool can initially place accounts together; Hopper detects that collision and attempts to move the extra client.

## External disconnect watchdog

`Start-HopperLocal.ps1` also starts `roblox_error_watchdog.py` in the background. It reads new Roblox Player log entries every 0.5 seconds and handles explicit disconnect/error codes 256 and 279, including before Lua has loaded. Old log entries are ignored on startup. Windows Restart Manager identifies the process holding the failing log; the process name and creation time are checked before that specific Roblox process is closed. If ownership cannot be verified, nothing is closed. Other error codes are ignored.

AutoRejoin handles restarting the closed account. The watchdog does not launch accounts or choose a destination. Events are recorded locally in `watchdog_events.log`. Run `python roblox_error_watchdog.py --dry-run` to verify ownership without closing windows. Keep the watchdog file beside the launcher; updating the GitHub Lua alone cannot install a Windows helper.
