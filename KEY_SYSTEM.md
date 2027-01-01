# Liroc Hub key system

`key_loader.lua` is the single merged loader: key system GUI + game auto-detection + **embedded** `dow.lua` and `mvs.lua` sources (base64 wrapped into ≤157-char lines so executor editors/parsers don't truncate them, decoded and loaded only after key verification). `LirocKeySystem.lua` is the key gate alone (no game loading).

`key_loader.ro.luau` is the RealObfuscator build (`--mode advanced --decode lazy --string-cache --stats`, 2,034,257 bytes), ready to host and load with `loadstring_key.lua`. `key_loader.obf.lua` is an earlier Prometheus-obfuscated build kept as a fallback.

## What was broken in the original

- `sha256(text)` returned `HttpService:GenerateGUID(false)` — a random GUID, not a hash. The `KEYS` table could never match anything.
- The two hardcoded hashes were just `sha256("password")` and `sha256("123456")` — local-only keys with no provider, no expiry, and no Get Key flow.
- `LirocHub_Key.json` trusted `verified = true` forever with no online re-check.

## Free providers checked

| Provider | Free tier | 6h keys | Client check (no secret) | Key page |
|---|---|---|---|---|
| **Lumikey** (default) | 3 projects, 5,000 active keys, no time limit | `6h` → 21600s | `POST https://lumikey.cc/api/v1/validate` `{project,key,hwid,nonce}` | `https://lumikey.cc/k/<link>`; 0 checkpoints = single human check (ad-free) |
| **Panda Auth** | $0 core, 3 free tiers | explicit 6h tier (`expirationHours: 6`) | `POST https://api.pandauth.com/api/v1/keys/validate` `{ServiceID,HWID,Key}` | `https://ads.pandauth.com/getkey/<id>` |
| **Vine** | 500 keys/mo, 10k verifies/mo, 1 checkpoint | project expiry in hours | `GET https://vinekey.space/v1/verify?project=` + `x-api-key`/`x-project-id`/`x-key`/`x-hwid` | `https://vinekey.space/key.html?project=<id>` |

Others looked at: Platoboost (6h keys, Ed25519 signed responses), Pasteblox (`hours: 6`), Mega4up (6h key links), Unkey (ad-free but root key cannot ship in client), LuaProtect/Obscura (programmatic key creation is paid), Keysblox (API returns 500), Vyrex (fixed 24h, executor-specific), sabmart.xyz (dead).

There is no open, unauthenticated API that mints a 6-hour key for someone else's script; a provider project (free) is required.

## Live setup (done)

- Lumikey dashboard: https://lumikey.cc/dashboard/projects/p_eUG9n6PtOFU1
- Project id: `p_eUG9n6PtOFU1`
- Key page: https://lumikey.cc/k/liroc-hub
- Free key duration: **6 hours** (`21600s`, "start on first use" enabled)
- `CONFIG.Sandbox = false` and the project id / key page are already set in both `key_loader.lua` and `LirocKeySystem.lua`.
- All generated test keys were deleted after testing (Keys tab is empty).
- Discord button in the title bar copies `https://discord.gg/JXtBQnjk7d` (`CONFIG.DiscordInvite`).
- Game auto-detection on verified key (`CONFIG.Games`, in `key_loader.lua`):
  - PlaceId `5154858502`, or game name containing "Murderers vs Sheriffs" / "MVS" → embedded `mvs.lua` (222,429 bytes)
  - PlaceId `15555246249`, or any other game (DoW mobile/PC lobby fallback) → embedded `dow.lua` (279,980 bytes)
  - Decoded with an inline base64 decoder and loaded once per session only after online key verification — no `game:HttpGet` CDN fetch for the hub scripts.

### Monetization (Work.ink ad checkpoint)

- Lumikey takes **0% cut**; earnings go directly to your own Work.ink account.
- Checkpoint: 1 × Work.ink, `https://work.ink/3hRK/liroc-hub-key` (link id `5108929`), minimum 15 seconds, server-verified single-use tokens.
- Work.ink link destination: `https://lumikey.cc/v/liroc-hub?token={TOKEN}`, public key validation enabled.
- **Remaining manual step:** add a payout method in [Work.ink Payments](https://dashboard.work.ink/payment) → "Add method" (bank transfer/PayPal: generated 1st of each month, paid within 7 days, min €10; crypto: min €100). Until that's set, earnings accrue but can't be paid out.

To test Lumikey's public sandbox instead, set `CONFIG.Sandbox = true` and redeem `TEST-VALID`.
To use Panda Auth or Vine instead, set `CONFIG.Provider` to `"panda"` or `"vine"` and fill that provider's block.

## How it behaves

- **Get Key** copies your key page link to the clipboard (executors cannot open a browser directly).
- **Redeem** strips whitespace and verifies online against the provider with a stable HWID (`gethwid()` / `RbxAnalyticsService:GetClientId()` / saved fallback) and a fresh nonce.
- On success, caches `{key, label, expiresAt}` in `LirocHub_Key.json`, shows a live countdown, and sets `getgenv().LirocKeyVerified = true`.
- On launch the cached key is **re-verified online**; local expiry clears the cache, and a 5-minute heartbeat re-checks so revocations take effect mid-session.
- Other scripts can gate on `getgenv().LirocKey.validate()` (sync cached state), call `getgenv().LirocKey.verify(key)` (async), listen to `getgenv().LirocKey.changed`, or call `clear()`.

## Security note

Any check inside a client script can be bypassed by modifying the script or hooking `request`. Embedding the hub scripts removes the public CDN shortcut, but a determined user can still extract the embedded sources from `key_loader.lua` (especially if obfuscation is shallow). For strongest protection, serve the loader itself only after validation via Lumikey's hosted loader (`/api/v1/loader/<project>?key=...&hwid=...`). Never embed owner/management API tokens (`lkm_`, `axk_`, `pk_live_`, JWTs) in a distributed script.
