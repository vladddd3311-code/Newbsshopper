# BSS Hopper: local queue

All Roblox clients must run on the same computer as the queue service.

Run `Start-HopperLocal.ps1` before starting searchers and the looter. Keep the server running; after restarting Windows, launch it again. The launcher uses the Python runtime already installed on this PC.

The queue listens on `127.0.0.1:18889` only. Discord and Telegram sends/polling are disabled. The existing auto-rejoin heartbeat on port 18888 is separate and unchanged.

Keep your existing GitHub loader: `main.lua` loads the local client. Enable searchers on the searching accounts and Looter on the collecting account. Its HUD displays active status and up to seven eligible queued targets. Existing Vicious-first behavior is preserved; sprouts follow in rarity order, then puffshrooms. Targets expire automatically.

The HTTP service has no authentication and trusts other processes on this PC. Do not expose it through a tunnel or bind it to a public interface.

Validated: Python syntax and local HTTP queue behavior. Multi-account Roblox behavior still requires an in-game test.
