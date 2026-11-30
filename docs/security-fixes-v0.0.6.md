# IronDivi browser extension: security fixes and 0.0.6 resolution report

All work is on `main` of bshuler/irondivi-browser-extension, signed as Bert
Shuler. Rescued from the `irondivi-ext-security` worktree (`b35929f`, originally
built against `v0.0.6` / `fab1bf9`; `77e84c5`).

## Status

- Every finding EXT-1 to EXT-31 has a commit and a test (table below). EXT-29
  was fixed in divi_games. EXT-1 is done: with Human's yes, the release key was
  added to `~/.config/1Password/ssh/agent.toml` and 1Password restarted, and
  0.0.6 is the first signed release.
- The earlier fixes M1, L7, L14 and L15 are completed by EXT-3, EXT-10,
  EXT-19 with EXT-1, and EXT-7. `docs/security-review.md` lists each finding,
  its status and its residual risk.
- Tests at `77e84c5`: `npx vitest run` passed, Playwright e2e passed (9 passed, 2
  skipped by design: live-release needs `LIVE_RELEASE`, and nft-marketplace
  needs a local marketplace).
- Two releases:
  - 0.0.5: the security fixes and Bert's site-access design.
  - 0.0.6: IronDivi Connect (in the page and over the relay, ADR 0003), the
    privacy policy, and the store listing.
- Deployed at `20261025-165727`: https://browser.divi.domains served 0.0.6
  (`releases.json` commit `fab1bf9`, CSP without Google fonts, `/privacy/` 200),
  verified with `scripts/verify-release.sh`.

### A change from the brief: example.com and `window.irondivi`

The brief asked us to check that example.com can't see `window.irondivi`.
Bert's site-access design in 0.0.5 (`2db4815`) changed that:

- The provider is now on every https page, so a site can ask for access.
- A site that is not on the default list and hasn't been allowed gets
  `not_allowed` (code 4300), and no wallet window opens.

So the live check is now that example.com is refused with 4300 and opens no
window.

## Finding → commit → test

| Finding | Commit(s) | Test(s) |
|---|---|---|
| EXT-1 signed checksums, no xpinstall advice | d8ecd67, 34b7238 | release-signing.test.ts |
| EXT-2 password per send, lock on idle, screen lock and last window | 593fedc, 7654b11 | send-security, session-security, injection-security .test.ts |
| EXT-3 scripts only where allowed; sealed records; setAccessLevel failure reported | 36d3414, 7edb478 | site-scripts, injection-security, records-seal, unlock-retry .test.ts |
| EXT-4 typed Divi Games tx signing; signMessage refuses tx text | e68435e | game-tx-signing.test.ts, game-tx.test.ts |
| EXT-5 no reason leaked to sites | a3b3f12 | approval-security.test.ts |
| EXT-6 approved once, no double send | 813f128, 2b92fe0 | signing-request, approval-security .test.ts |
| EXT-7 session account checked for dApp signing | e0a33b3 | approval-security.test.ts |
| EXT-8 approval names payer, payee, purpose | 61caf4b | approval-context, signing-request .test.ts |
| EXT-9 site told the connected account's address | c19d20a | approval-security.test.ts |
| EXT-10 message text ≤ 8 KB | eb101c6 | approval-security.test.ts |
| EXT-11 connections per network | 12d4e0a | approval-flood, approval-security .test.ts |
| EXT-12 dev builds never packaged | 724d448 | packaging.test.ts |
| EXT-13 private staging, every site file checked | 703a5af | deploy.test.ts |
| EXT-14 reproducible build, commit in releases.json | 35e87ea | packaging, supply-chain .test.ts |
| EXT-15 services.divi.domains not a default dApp | 7eac1b5 | allowed-sites.test.ts |
| EXT-16 limits on by default from local records | 6801549 | send-security, settings-security .test.ts |
| EXT-17 @noble/secp256k1, @scure/bip32, @scure/bip39 with vectors | c2ae7b7 | vectors.test.ts, key-range.test.ts |
| EXT-18 security phrase on approval windows | 153cbd3 | approval-context, signing-request .test.ts |
| EXT-19 supply-chain test fixed | a2cf867 | supply-chain.test.ts |
| EXT-20, EXT-21 | 36d3414 | site-scripts, build-config .test.ts |
| EXT-22 faucet reply checked | 7772ced | faucet.test.ts |
| EXT-23 lockout ≤ 15 min, password strength | 26642da | rate-limit, password-strength .test.ts, extension.spec.ts |
| EXT-24 no guessed fee | 813f128 | signing-request.test.ts |
| EXT-25 exact satoshi amounts | d760c16 | amounts.test.ts |
| EXT-26 seed kept as bytes | c0e8e58 | session-seed, key-wipe .test.ts |
| EXT-27 unmined spends excluded | 0375e27 | pending-spends.test.ts |
| EXT-28 private MessageChannel port | 741e2b0 | provider-channel.test.ts, dapp-security.spec.ts |
| EXT-29 SDK session key out of localStorage | divi_games 8bcd8aa, 89410d1 (8bcd8aa also moved connect.js to signGameTx and the download page, closing that follow-up) | divi_games tests |
| EXT-30 Playwright image pinned by digest | 7825235 | supply-chain.test.ts |
| EXT-31 self-hosted fonts, no Google in CSP | bbd9e8e | deploy.test.ts |
| Network colour bar | d862735 | signing-request.test.ts |
| Sites testnet only (RECOMMENDATIONS 6) | de92354 | testnet-only.test.ts |
| Site access (Bert's design) | 2db4815 | site-access.test.ts and others |
| Connect memo and capabilities | f3b668b | memo.test.ts |
| Connect protocol, relay, approval notice, pairing UI | 0c03324, 229dbc0, d20d4db, b414125 | irondivi-connect, connect-relay, connect-pairing .test.ts, connect-pairing.spec.ts |
| ADR 0003 | c4c4794 | (doc) |
| 0.0.6, privacy policy, store listing, review doc | 8102be7, 84ab3a3, 594ecd4, fab1bf9 | deploy, privacy-policy .test.ts |
