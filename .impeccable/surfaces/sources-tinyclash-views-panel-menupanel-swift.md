---
version: 1
slug: "sources-tinyclash-views-panel-menupanel-swift"
primary_target: "Sources/TinyClash/Views/Panel/MenuPanel.swift"
related_targets: ["Sources/TinyClash/Views/Panel/HomeTab.swift","Sources/TinyClash/Views/Panel/ProxiesTab.swift","Sources/TinyClash/Views/Panel/RequestLogsPage.swift","Sources/TinyClash/Views/Panel/ProfilesTab.swift","Sources/TinyClash/Views/Panel/RulesTab.swift","Sources/TinyClash/Views/Panel/RuleProvidersPage.swift","Sources/TinyClash/Views/Panel/SettingsTab.swift"]
---

# Surface: TinyClash menu bar panel (the whole app)

Mode: Operate. Audience: the author, daily, on their own Mac. Jobs: toggle system proxy / TUN, switch mode and nodes, test latency, inspect sampled request logs, switch or update profiles, read and edit currently loaded rules and rule providers, adjust settings, and read live traffic/process telemetry. Constraints: native SwiftUI menu-bar popover (fixed 360×560 pt), follows macOS light and dark appearances with equal craft and contrast, Simplified Chinese UI, keeps top header + 5 tabs (首页 策略 配置 规则 设置) and existing per-tab functional block order and features intact.

## Direction contract

THESIS: A calibrated optical-instrument control surface that communicates takeover status, outbound routing, live throughput, and top processes within one second — refusing generic rounded iOS/Stash card stacks and saturated primary-blue or orange blocks.

OWN-WORLD: Spectral Emission Continuum (`operate-c-emission-line-rail`) adapted natively for macOS Light and Dark: 92% of the panel rests in stepped matte charcoal continuum (`#121312` canvas / `#171917` shell / `#1A1C1A` plate / `#252723` selected) in dark and warm mineral-bone continuum (`#ECEAE3` canvas / `#E3E0D7` shell / `#F7F6F1` plate / `#FDFCF9` selected) in light, with `0.5pt` mineral hairline borders and precision `3–6pt` continuous corners (no decorative shadows or glass). Color survives strictly as calibrated spectral wavelengths: 589 nm Sodium Gold (`#E8C663` dark / `#7D5B08` text & `#B08518` graphic light) for primary active controls, tabs, and selection; 546 nm Emerald for active takeover, TUN, DIRECT, and `<500 ms`; 486 nm Cyan for download and domain rules; 405 nm Violet for upload and RULE-SET; 436 nm Indigo for IP rules and local sources; 615 nm Amber-Ochre for warnings and `500–999 ms`; 656 nm Deep Red for failure, stopped core, timeout, and `≥1000 ms`. Native SF Pro carries Simplified Chinese labels; monospaced tabular numerals carry speeds, latencies, ports, and ordinals. Signature interaction: doubled 589 nm calibration rule gliding smoothly under the active tab, emission-line state illumination on System Proxy/TUN and selected nodes, live spectral peak marker on the Home speed chart, and vertical wavelength-tick spectrograms on proxy group cards (with Reduce Motion cross-fade fallbacks).

STORY: Open the menu bar popover, immediately verify takeover state and local proxy address in the stepped shell header, toggle System Proxy or TUN, switch routing mode, click the calibrated route corridor to jump straight to the primary group in 策略, inspect live download/upload speeds with peak marker and top-4 processes on 首页, test latencies and inspect sampled request routes in 策略, manage subscriptions/YAML in 配置, inspect and edit runtime rules and rule-providers in 规则, and configure system/TUN/core options in 设置.

FIRST VIEWPORT: Fixed 360×560 pt popover. Stepped continuum shell header (re-colored TinyClash badge with 589 nm pulse dot, title + vertical-tick StatusBadge, `127.0.0.1:port` one-click copy, compact bordered Restart / Stop-Start / Quit icon buttons) above a flush 5-tab bar whose active tab carries a doubled 589 nm bottom calibration rule. Below a full-width structural hairline, 首页 stacks: paired System Proxy (589 nm doublet) and TUN (546 nm line) toggle plates, 3-segment mode rail, clickable calibrated route corridor (`Auto › 新加坡 3 · 297 ms`), flexible live traffic plate (19 pt tabular download/upload readouts, 486 nm/405 nm Swift Chart with 589 nm peak calibration marker, 4-column hairline-ruled metrics), and fixed 4-row top-processes plate with proportional spectral share fills.

FORM: Challenger `operate-c-emission-line-rail` (chosen by user in Round 2 after steer 「色彩选择高级一点」; replaced grounded candidate #7 Nordic Ceramic & Smoked Plum, seed:675bf8ec3bc686a0). Code-led build matching `.impeccable/mocks/decision/r2-emission-rail.html`.

FINISH: unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance.
