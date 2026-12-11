---
name: TinyClash
description: Spectral Emission Continuum — calibrated matte continuum surfaces and 405–656 nm spectral lines for native macOS mihomo controls.
colors:
  sodium-accent-dark: "#e2bc52"
  sodium-accent-light: "#b08518"
  sodium-foreground-dark: "#e8c663"
  sodium-foreground-light: "#7d5b08"
  sodium-hover-dark: "#f3d882"
  sodium-hover-light: "#5e4304"
  sodium-highlight: "#f0d379"
  sodium-pulse-bottom: "#c99d2c"
  cyan-486-dark: "#62b4d1"
  cyan-486-light: "#1a6482"
  violet-405-dark: "#a792dc"
  violet-405-light: "#5d4696"
  indigo-436-dark: "#7c96e8"
  indigo-436-light: "#3851a3"
  emerald-546-dark: "#5cc486"
  emerald-546-light: "#1b7247"
  emerald-status-dark: "#7fd6a0"
  emerald-status-light: "#145b37"
  emerald-status-fill-dark: "#182c21"
  emerald-status-fill-light: "#dfefe6"
  emerald-tick-light: "#22945b"
  ochre-615-dark: "#df9a4c"
  ochre-615-light: "#94520a"
  ochre-tick-light: "#c97814"
  red-656-dark: "#e6736e"
  red-656-light: "#a8302c"
  red-tick-light: "#c93b36"
  canvas-dark: "#121312"
  canvas-light: "#eceae3"
  shell-dark: "#171917"
  shell-light: "#e3e0d7"
  panel-dark: "#1a1c1a"
  panel-light: "#f7f6f1"
  selected-surface-dark: "#252723"
  selected-surface-light: "#fdfcf9"
  control-fill-dark: "#242119"
  control-fill-light: "#f6f0df"
  inset-dark: "rgb(224 220 210 / 6.5%)"
  inset-light: "rgb(28 29 27 / 5.5%)"
  panel-border-dark: "rgb(224 220 210 / 11%)"
  panel-border-light: "rgb(28 29 27 / 11%)"
  strong-border-dark: "rgb(224 220 210 / 20%)"
  strong-border-light: "rgb(28 29 27 / 18%)"
  chart-grid-dark: "rgb(224 220 210 / 9%)"
  chart-grid-light: "rgb(28 29 27 / 9%)"
  switch-off-track-dark: "rgb(224 220 210 / 16%)"
  switch-off-track-light: "rgb(28 29 27 / 16%)"
  ink-primary-dark: "#eae6dc"
  ink-primary-light: "#1b1c1a"
  ink-secondary-dark: "#9a978e"
  ink-secondary-light: "#595852"
  ink-tertiary-dark: "#6c6962"
  ink-tertiary-light: "#84827a"
  chart-label-dark: "#949188"
  switch-knob-on-dark: "#141514"
  switch-knob-on-light: "#fcfaf5"
  switch-knob-off-dark: "#c4c0b5"
typography:
  title:
    fontFamily: "macOS system (.default)"
    fontSize: "13.5pt"
    fontWeight: 600
  card-title:
    fontFamily: "macOS system (.default)"
    fontSize: "13pt"
    fontWeight: 600
  body:
    fontFamily: "macOS system (.default)"
    fontWeight: 400
  toolbar:
    fontFamily: "macOS system (.default)"
    fontSize: "12pt"
    fontWeight: 500
  section-label:
    fontFamily: "macOS system (.default)"
    fontSize: "11pt"
    fontWeight: 600
  label:
    fontFamily: "macOS system (.default)"
    fontSize: "10.5pt"
    fontWeight: 500
  speed:
    fontFamily: "macOS system (.monospaced)"
    fontSize: "18pt"
    fontWeight: 600
    fontFeature: "tnum"
  metric:
    fontFamily: "macOS system (.monospaced)"
    fontSize: "11.5pt"
    fontWeight: 500
    fontFeature: "tnum"
  latency:
    fontFamily: "macOS system (.monospaced)"
    fontSize: "10.5pt"
    fontWeight: 500
    fontFeature: "tnum"
rounded:
  chip: "3pt"
  tile: "4pt"
  section: "5pt"
  panel: "6pt"
spacing:
  xs: "4pt"
  s: "8pt"
  m: "12pt"
  l: "16pt"
components:
  toggle-tile:
    rounded: "{rounded.tile}"
    padding: "9pt 10pt"
  header-action:
    rounded: "{rounded.chip}"
    width: "24pt"
    height: "24pt"
  tab-item:
    typography: "{typography.label}"
    padding: "6pt 0pt 8pt 0pt"
  mode-rail:
    rounded: "{rounded.tile}"
    padding: "2.5pt"
  panel:
    rounded: "{rounded.panel}"
    padding: "{spacing.l}"
  compact-panel:
    rounded: "{rounded.panel}"
    padding: "9pt 11pt"
  panel-section:
    rounded: "{rounded.section}"
  settings-switch:
    width: "32pt"
    height: "18pt"
  settings-action:
    typography: "{typography.toolbar}"
    rounded: "{rounded.chip}"
    padding: "3.5pt 9pt"
  panel-field:
    rounded: "{rounded.chip}"
    padding: "3.5pt 7pt"
    width: "160pt"
  search-field:
    rounded: "{rounded.tile}"
    padding: "5.5pt 8pt"
  tag:
    rounded: "{rounded.chip}"
    padding: "2pt 6pt"
  status-badge:
    rounded: "{rounded.chip}"
    height: "17pt"
    padding: "0pt 6.5pt"
  route-corridor:
    rounded: "{rounded.tile}"
    padding: "6.5pt 10pt"
  node-cell:
    rounded: "{rounded.tile}"
    padding: "8pt 8pt"
  rule-row:
    padding: "7pt 12pt 7pt 6pt"
  health-strip:
    rounded: "{rounded.chip}"
    height: "16pt"
    padding: "0pt 6pt"
---

# Design System: TinyClash

## Overview

**Creative North Star: "Spectral Emission Continuum"**

TinyClash treats the macOS menu-bar popover as a calibrated optical instrument for daily mihomo operation. Roughly 92% of the fixed 360 × 560 pt panel rests in an opaque, stepped neutral continuum—matte charcoal in dark appearance and warm mineral bone in light appearance—bordered by half-point mineral hairlines and tight 3–6 pt continuous corners. Color survives only as seven calibrated spectral wavelengths (405 nm–656 nm) rendered through needle-thin emission slits, directional curves, spectrogram ticks, and legible status readouts. It explicitly refuses generic iOS/Stash rounded card stacks, saturated primary-blue or orange fill blocks, translucent glass backdrops, and decorative resting shadows.

Both macOS Light and Dark appearances are engineered as equal first-class instruments rather than inverted afterthoughts, with every text-on-surface and tag-on-tint pairing verified to at least 4.5:1 WCAG AA contrast in `ThemeTests`. Native SF Pro carries compact Simplified Chinese labels while system monospaced tabular numerals lock every live speed, byte total, port, latency, timestamp, and rule ordinal during one-second telemetry updates.

This document is extracted directly from the built SwiftUI implementation in `Sources/TinyClash/Views/Theme.swift`, `Components.swift`, `MenuBarSpeedImage.swift`, and `Views/Panel/*.swift`. The YAML frontmatter is normative for token values, using exact 8-bit sRGB hex for opaque colors, CSS sRGB alpha notation for translucent continuum layers, and native macOS points (`pt`) for geometry. The `.impeccable/design.json` sidecar carries non-frontmatter metadata and self-contained browser HTML/CSS specimens labeled strictly as representative native equivalents, never shipping SwiftUI code.

**Key Characteristics:**
- Stepped 100% opaque matte charcoal (dark) and warm mineral-bone (light) continuum surfaces with zero glass or resting shadows.
- Seven calibrated spectral wavelengths (589 nm Sodium Gold primary, plus 546 nm, 486 nm, 405 nm, 436 nm, 615 nm, 656 nm) verified to ≥ 4.5:1 text contrast in both appearances.
- Precision optical-instrument geometry: 3–6 pt continuous corners, 0.5 pt mineral hairlines, 1.5 pt `EmissionBar` slits, and square-chamfered indicator marks.
- Native SF Pro Simplified Chinese interface copy paired with system `.monospaced` `.monospacedDigit()` telemetry numerals.
- Damped, Reduced-Motion-aware interactions: gliding doubled 589 nm tab calibration rule, spectral emission wash on active toggles, peak calibration reticle on the live traffic chart, and vertical wavelength-tick spectrograms on proxy group cards.

## Colors

An opaque, temperature-matched neutral continuum anchors 92% of every screen so seven calibrated spectral emission lines read immediately as live state, active selection, directional telemetry, and rule taxonomy.

### Primary
- **589 nm Sodium Gold Graphic Accent** (`sodium-accent-dark` `#e2bc52` / `sodium-accent-light` `#b08518`): Primary active graphical wavelengths—the gliding doubled bottom tab rule, System Proxy doubled `EmissionBar` and active gradient wash, active settings switch track (`Theme.settingsControlTint`), subscription remaining bar (≥ 25% remaining), mode/appearance/node/profile active borders, and the live traffic chart peak calibration reticle.
- **589 nm Sodium Gold Foreground** (`sodium-foreground-dark` `#e8c663` / `sodium-foreground-light` `#7d5b08`): High-contrast text and small icon companion for active tab icons, selected mode and appearance segments, prominent toolbar and subpage header actions (`返回`, `保存`, `添加`), selected node and profile names, outbound proxy nodes, and inline settings actions (`Theme.settingsActionForeground`).
- **589 nm Toolbar Hover** (`sodium-hover-dark` `#f3d882` / `sodium-hover-light` `#5e4304`): Hover emphasis for `ToolbarActionStyle` buttons and menus.
- **589 nm Brand Pulse Gradient** (`sodium-highlight` `#f0d379` → `sodium-pulse-bottom` `#c99d2c`): Fixed appearance-invariant gradient illuminating the pulse dot inside `TinyClashBadge` when traffic takeover is active.

### Secondary
- **486 nm Steel Cyan** (`cyan-486-dark` `#62b4d1` / `cyan-486-light` `#1a6482`): Download speed labels, download chart stroke and area gradient, `TCP` network tags, `DOMAIN*` and `GEOSITE` rule types, `URLTest` (`自动`) strategy group tags, and remote HTTP rule/proxy provider source tags.
- **405 nm Spectral Violet** (`violet-405-dark` `#a792dc` / `violet-405-light` `#5d4696`): Upload speed labels, upload chart stroke, `UDP` network tags, `RULE-SET` rule types, `Fallback` (`故障转移`) strategy group tags, and inline rule/proxy provider source tags.
- **436 nm Spectral Indigo** (`indigo-436-dark` `#7c96e8` / `indigo-436-light` `#3851a3`): `IP*`, `SRC-IP*`, and `GEOIP` rule types, `LoadBalance` (`负载均衡`) strategy group tags, and local file rule/proxy provider source tags.

### Tertiary
- **546 nm Spectral Emerald** (`emerald-546-dark` `#5cc486` / `emerald-546-light` `#1b7247`): Active traffic takeover, TUN single `EmissionBar` and active wash, direct-mode route corridor bar and `"所有流量直连"` segment, `DIRECT` policies and outbound nodes, active request log status, privileged TUN authorization status, toast emission bars, and successful latency readings below 500 ms. `StatusBadge` live state uses dedicated harmonized text (`emerald-status-dark` `#7fd6a0` / `emerald-status-light` `#145b37`) on an opaque tinted plate (`emerald-status-fill-dark` `#182c21` / `emerald-status-fill-light` `#dfefe6`). Light-mode 2.2 pt spectrogram ticks and 4.5 pt latency squares step up to `emerald-tick-light` (`#22945b`).
- **615 nm Amber-Ochre** (`ochre-615-dark` `#df9a4c` / `ochre-615-light` `#94520a`): Starting/restarting `StatusBadge`, stop-core header action hover tint, locally modified subscription warning tag (paired with pencil icon), subscription expiry within 7 days (paired with alert icon), subscription remaining bars below 25%, pending request status, and 500–999 ms latency readings. Light-mode micro-marks use `ochre-tick-light` (`#c97814`).
- **656 nm Deep Red** (`red-656-dark` `#e6736e` / `red-656-light` `#a8302c`): Core stopped or failed states, `ErrorBanner` emission bar and fill, quit header action hover tint, destructive confirmation action, `REJECT` / `REJECT-DROP` policies, fallback `MATCH` rule type, subscription remaining bars below 10%, timeout (`0 ms` / `"超时"`), and latency of 1000 ms or higher. Light-mode micro-marks use `red-tick-light` (`#c93b36`).

### Neutral
- **Canvas** (`canvas-dark` `#121312` / `canvas-light` `#eceae3`): 100% opaque base surface covering the entire menu-bar popover (`ignoresSafeArea()`), blocking desktop wallpaper bleed-through.
- **Shell Band** (`shell-dark` `#171917` / `shell-light` `#e3e0d7`): Stepped header + 5-tab navigation surface anchoring global status and navigation above the main scrolling body.
- **Work Plate / Panel** (`panel-dark` `#1a1c1a` / `panel-light` `#f7f6f1`): Opaque cards, toggle plates at rest, grouped settings containers, node cells, and header action buttons.
- **Selected Surface** (`selected-surface-dark` `#252723` / `selected-surface-light` `#fdfcf9`): Lifted calibrated plate for the sliding mode thumb, appearance picker thumb, light-mode active tab wash, and active terminal route segment.
- **Sodium Control Fill** (`control-fill-dark` `#242119` / `control-fill-light` `#f6f0df`): Opaque 589 nm warm-washed plate used on selected `NodeCell`, selected `ProfileCard`, `SettingsActionStyle` inline buttons, and the `协议栈` dropdown trigger.
- **Recessed Wells, Hairlines & Tracks**: Translucent warm-bone-over-charcoal (dark) and charcoal-over-bone (light) steps—`inset` (`6.5%` / `5.5%`) for mode rail wells, search/input fields, spectrogram tracks, and inactive badges; `panel-border` (`11%` / `11%`) for 0.5 pt surface outlines and row dividers; `strong-border` (`20%` / `18%`) for the shell bottom rule and overlay borders; `chart-grid` (`9%` / `9%`) for dashed Y-axis rules; `switch-off-track` (`16%` / `16%`) for inactive toggle switch tracks.
- **Continuum Inks & Switch Knobs**: Temperature-matched inks—`ink-primary` (`#eae6dc` / `#1b1c1a`), `ink-secondary` (`#9a978e` / `#595852`), `ink-tertiary` (`#6c6962` / `#84827a`), and `chart-label` (`#949188` dark / `#595852` light). Mechanical switch knobs use `switch-knob-on` (`#141514` dark / `#fcfaf5` light) and `switch-knob-off` (`#c4c0b5` dark / `#fcfaf5` light) so dark-mode knobs invert to crisp charcoal over bright 589 nm gold.

### Named Rules
**The Continuum Ratio Rule.** Keep roughly 92% of every screen in the opaque matte charcoal or mineral-bone continuum; reserve spectral wavelengths strictly for live state, active selection, directional telemetry, and semantic classification, never decorative fills.

**The Spectral Pairing Rule.** Every wavelength carries a calibrated dark-mode and light-mode value clearing ≥ 4.5:1 contrast on its paired surfaces and tag fills (`ThemeTests`); brighter `*-tick-light` variants are reserved strictly for ≤ 4.5 pt marks and never used for readable text.

**The Semantic Latency Rule.** Preserve exact thresholds: `nil` is untested (`—`, tertiary), `0` is timeout (`超时`, 656 nm red), `< 500 ms` is 546 nm emerald, `500–999 ms` is 615 nm amber-ochre, and `≥ 1000 ms` is 656 nm deep red; never rely on spectrogram ticks alone without numeric or textual status.

## Typography

**Title & UI Font:** macOS system default (`.default`, San Francisco / PingFang SC for Simplified Chinese).
**Body Font:** macOS system default (`.default`), via SwiftUI semantic `.callout`, `.caption`, and `.caption2` styles alongside explicit compact point sizes where instrument alignment requires fixed heights.
**Numeric / Mono Font:** macOS system monospaced (`.monospaced`) with `.monospacedDigit()` (`tnum`), exposed via `Theme.numeral(_:weight:)` for every live readout, plus `.system(.callout/.caption, design: .monospaced)` for YAML/bypass code blocks.

**Character:** Compact native Simplified Chinese prose stays crisp and familiar in SF Pro while fixed-width monospaced telemetry figures give live speeds, latencies, ordinals, and proxy ports the calm horizontal stability of benchtop instrumentation.

### Hierarchy
- **Title** (`title`, semibold, `13.5 pt`): Header `"TinyClash"` wordmark and `ConfirmationOverlay` dialog title; Home empty state uses semantic `.headline`.
- **Card Title** (`card-title`, semibold, `13 pt`): `GroupCard` and `ProfileCard` primary titles; `ToggleTile` titles use `12.5 pt` semibold; `RequestLogCard`, `RuleProviderCard`, and `AllNodesPage` headers use `.callout.weight(.semibold)`.
- **Body** (`body`, regular, SwiftUI `.callout`): `PanelRow` labels, `RuleRow` match payloads, `EmptyHint`, and `ConfirmationOverlay` body text; `NodeCell` unselected names and `PanelSearchField` text use `12 pt` regular.
- **Toolbar** (`toolbar`, medium, `12 pt`): `Theme.toolbarFont` unifying tab toolbars, `SubpageHeader` actions and semibold centered titles, `SettingsActionStyle` buttons, and the `协议栈` dropdown.
- **Section Label** (`section-label`, semibold, `11 pt`): `PanelSection` group titles, rule preview header, and `RuleSetContentsSection` header; `ModePicker` segments use `11.5 pt` (`semibold` selected / `medium` unselected).
- **Label & Tag** (`label`, medium, `10.5 pt`): Tab bar titles (`semibold` when active), `SpeedReadout` labels, `TopProcessesPanel` header (`semibold`), and `ToggleTile` status subtitles (`regular` when off); `Tag`, `StatusBadge`, and `RuleRow` type labels use `10 pt` medium; `TopProcessesPanel` process names use `11 pt` medium; `NodeCell` protocol subtitles and `TrafficPanel` fact captions use `9.5 pt`.
- **Speed** (`speed`, semibold monospaced `tnum`, `18 pt`): Home `TrafficPanel` live download/upload readouts (`SpeedReadout` defaults to `19 pt`; `HomeTab` explicitly passes `18 pt` with `.minimumScaleFactor(0.85)` and `.contentTransition(.numericText())`).
- **Metric** (`metric`, medium monospaced `tnum`, `11.5 pt`): Home 4-column traffic facts (connections, memory, total bytes, port) and toolbar counts (`策略组`, `配置`, `规则`, `规则集`); app and mihomo versions use `11.5 pt` regular; settings port/timeout inputs use `12 pt` regular.
- **Latency & Compact Numerals** (`latency`, medium monospaced `tnum`, `10.5 pt`): Default `LatencyLabel` (with unit `"ms"` stepped down 1 pt, floor `9 pt`; noncompact `RouteRibbon` requests `11.5 pt`). Regular `10 pt` monospaced carries the header `127.0.0.1:port` address, `RuleRow` ordinals, `TopProcessesPanel` speeds (`medium` when `> 0`), `RequestLogCard` timestamps, and `SubscriptionUsageBar` figures; `HealthStrip` counts and `TrafficChart` Y-axis ticks use `9.5 pt` regular.

### Named Rules
**The Calibrated Numerals Rule.** Route all live speeds, traffic totals, connection counts, latencies, ports, timestamps, and rule ordinals through `Theme.numeral` (`.monospaced` + `.monospacedDigit()`) so columns never jitter on 1-second ticks; keep surrounding Chinese copy in `.default` SF Pro.

## Layout

- **Fixed Instrument Frame:** The entire app lives in a fixed `360 × 560 pt` menu-bar popover (`PanelMetrics.width` / `PanelMetrics.height`) with no responsive breakpoints or main-window layout.
- **Stepped Shell & Structural Division:** The top `Theme.shell` band stacks the header (`14 pt` horizontal, `11 pt` top, `9 pt` bottom), a `0.5 pt` `Theme.panelBorder` rule, and the flush 5-column tab bar (`首页`, `策略`, `配置`, `规则`, `设置`), separated from tab content by a full-width `0.5 pt` `Theme.strongBorder` hairline.
- **Horizontal Rhythm & Spacing Scale:** Outer content inset is `14 pt` horizontally across the header, toolbars, subpage headers, and scroll views (`11 pt` vertical on Home, `14 pt` all around on scrollable tabs). Named spacing follows `Theme.Space`: `xs` (`4 pt`), `s` (`8 pt`), `m` (`12 pt`), and `l` (`16 pt`).
- **Home Vertical Budget:** `HomeTab` uses `ViewThatFits(in: .vertical)` (`9 pt` vertical stack spacing) so the default panel fills `360 × 560 pt` cleanly without a scrollbar, falling back to `ScrollView` only when an `ErrorBanner` overflows the frame. Paired `ToggleTile`s split width equally (`s` gap), followed by the 3-segment `ModePicker`, clickable `routeCorridorPlate`, flexible `TrafficPanel` (upload readout fixed at `132 pt` wide; `TrafficChart` `minHeight: 40`, `idealHeight: 54`, `maxHeight: .infinity`; 4 equal-width metric columns), and fixed-height 4-row `TopProcessesPanel` (`rowHeight: 21 pt`, `rowSpacing: 2 pt`, `listHeight: 90 pt`, two `68 pt` right-aligned speed columns) so chart height never jumps as active process counts fluctuate.
- **Aligned Subpages & Forms:** `SubpageHeader` uses `CenteredBarLayout` to reserve symmetric leading/trailing space so long middle-truncated titles stay centered. Right-aligned form text fields and native `panelPicker()` menus share `PanelMetrics.fieldWidth` (`160 pt`), while compact numeric inputs use `70–90 pt` and the custom `协议栈` dropdown / DNS input use `120 pt`. `PanelRow` enforces `12 pt` horizontal padding and `35 pt` minimum height.
- **Truncation Priority:** Single-line names, hosts, rules, and subpage titles truncate in the middle; nested group route chains on `GroupCard` truncate at the head to preserve the final outbound node; `RouteRibbon` assigns `layoutPriority(1)` to the terminal node segment.

## Elevation & Depth

TinyClash is flat at rest. Depth comes from stepped 100% opaque luminance planes (`canvas` → `shell` / `panel` → `selectedSurface` / `inset`) sealed by `0.5 pt` mineral hairlines (`Theme.panelBorder`) and `0.5 pt` structural dividers (`Theme.strongBorder`). No translucent glass materials, backdrop blurs, or resting card shadows are used anywhere in the panel. Shadows appear strictly on modal and transient floating overlays (`ConfirmationOverlay` and `ToastView`) to separate them from the disabled or dimmed canvas below.

### Shadow Vocabulary
- **Modal Confirmation Overlay** (`ConfirmationOverlay`, `.shadow(color: Color(nsColor: .shadowColor).opacity(0.22), radius: 16, y: 6)`): Paired with a `78%` `Theme.canvas` scrim and `0.75 pt` `Theme.strongBorder` outline on the `294 pt` modal card.
- **Transient Bottom Toast** (`ToastView`, `.shadow(color: Color(nsColor: .shadowColor).opacity(0.18), radius: 10, y: 3)`): Paired with a `0.75 pt` `Theme.strongBorder` outline so brief bottom-edge confirmations lift cleanly above scrolling content.

### Named Rules
**The Stepped Continuum Rule.** Convey resting hierarchy exclusively through opaque surface luminance steps and `0.5 pt` mineral hairlines; never add shadows or glass effects to cards, tiles, tabs, or sections, and reserve shadows strictly for floating confirmations and toasts.

## Shapes

- **Precision Continuous Corner Scale (`Theme.Radius`):** Every rounded element uses continuous (`style: .continuous`) corners from four tight instrument steps—`chip` (`3 pt`) for tags, status badges, header action buttons, inline settings buttons, mode/appearance thumbs, route segments, inputs, and spectrogram wells; `tile` (`4 pt`) for toggle plates, mode/appearance rails, search fields, route corridor, node cells, request/provider cards, error banners, toasts, and badge container; `section` (`5 pt`) for `PanelSection` and the grouped runtime rules container; `panel` (`6 pt`) for `TrafficPanel`, `TopProcessesPanel`, `GroupCard`, `ProfileCard`, and `ConfirmationOverlay`. Capsules are never used for tags or badges.
- **Calibrated Stroke Weights:** `0.5 pt` for resting surfaces, recessed wells, tags, and row hairlines; `0.75 pt` for active mode/appearance thumbs, `SettingsActionStyle` / `协议栈` triggers, modal confirmation action buttons, and overlay frames; `0.85 pt` for active `ToggleTile` plates, selected `NodeCell` cards, and selected `ProfileCard` frames.
- **Instrument Marks:** `EmissionBar` is a `1.5 pt`-wide (`0.75 pt` radius) vertical slit—single bar or 589 nm sodium doublet (`1.5 pt` gap, secondary bar at `82%` active / `20%` inactive); inactive bars retract vertically to `max(6, height * 0.48)` in `Theme.inkTertiary.opacity(0.32)`. Status and latency indicators are `4.5 × 4.5 pt` square-chamfered (`1 pt` radius) marks rather than soft circles. `SettingsSwitchStyle` pairs a `32 × 18 pt` (`4.5 pt` radius) track with a `12 × 12 pt` (`2.5 pt` radius) mechanical sliding block. `TinyClashBadge` places the rotated `19 × 19 pt` `TinyClashMark` inside a `30 × 30 pt` obsidian (`#121312` active / `Theme.inset` idle) tile.

## Components

Every component combines damped tactile feedback (`PressableStyle`: `0.985` scale, `0.84` opacity, `0.11 s` ease-out; Reduce Motion removes scaling and animation while keeping opacity feedback) with subtle `HoverHighlight` (`Theme.inkPrimary` at `4.5%` opacity, `0.12 s` ease-out, suppressed when disabled or under Reduce Motion).

### Buttons & Toggles
- **`ToggleTile` (System Proxy & TUN):** Paired labeled instrument plates (`rounded.tile`, `9 × 10 pt` padding) with a `26 pt` leading `EmissionBar` (doubled 589 nm gold for System Proxy; single 546 nm emerald for TUN), `12.5 pt` semibold title, `10.5 pt` `"已开启"` / `"已关闭"` status, and trailing `22 × 22 pt` symbol/spinner slot. Resting state sits on `Theme.panel` with `0.5 pt` `Theme.panelBorder`; active enabled state overlays a left-to-right optical wash (`wavelength` `18%` dark / `15%` light fading to `1.5%` at `x: 0.72`) and `0.85 pt` `wavelength` border (`44%` dark / `50%` light), animating over `0.18 s` ease-out (disabled under Reduce Motion). Rejects double-taps while async work runs.
- **`HeaderAction`:** Three compact `24 × 24 pt` bordered icon buttons (`rounded.chip`, `5 pt` spacing) in the top-right header for Restart (589 nm hover), Stop/Start (615 nm stop / 546 nm start hover), and Quit (`⌘Q`, 656 nm hover, pulsing symbol while quitting unless Reduce Motion is on). Resting fill is `Theme.panel` with `0.5 pt` `Theme.panelBorder`; hover lifts to `14%` tint fill and `42%` border; disabled drops to `45%` opacity.
- **`SettingsSwitchStyle`:** Custom mechanical toggle (`32 × 18 pt` track, `12 × 12 pt` square-chamfered knob, `3 pt` inset, `0.16 s` ease-out, `42%` disabled opacity) drawn explicitly so inactive menu-bar windows never wash switches to system gray.
- **`SettingsActionStyle` & `ToolbarActionStyle`:** Inline settings actions (`rounded.chip`, `3.5 × 9 pt` padding, `12 pt` medium) use `Theme.controlFill`, `Theme.accentForeground`, and `0.75 pt` `42%` `Theme.accent` border (`0.975` pressed scale, `14%` press wash). Data actions (`更新`, `全部更新`, `清空`, `检查更新`) hide their label in place behind a mini spinner so button width never shifts. Borderless toolbar buttons (`ToolbarActionStyle`) resolve to `Theme.accentForeground` when prominent, `Theme.inkPrimary` otherwise, `Theme.toolbarHoverForeground` on hover, and `Theme.inkTertiary` when disabled.

### Navigation
- **Stepped Shell Header & 5-Tab Bar:** Top header pairs `TinyClashBadge` (`30 × 30 pt`), `"TinyClash"` + `StatusBadge` above the one-click `127.0.0.1:port` copy control (`10 pt` monospaced + copy/checkmark icon), and the three `HeaderAction` controls. Directly beneath a `0.5 pt` divider, five equal-width flush tabs (`首页`, `策略`, `配置`, `规则`, `设置`, `⌘1`–`⌘5`) stack `12 pt` SF Symbols over `10.5 pt` labels (`6 pt` top / `8 pt` bottom padding). The active tab applies a subtle surface wash (`8%` `Theme.accent` dark / `86%` `Theme.selectedSurface` light) and anchors the signature **doubled 589 nm bottom calibration rule** (`0.5 pt` at `45%` opacity + `1 pt` gap + `1.5 pt` solid `Theme.accent`, `10 pt` horizontal inset) gliding across tabs via `matchedGeometryEffect` (`spring(response: 0.26, dampingFraction: 0.86)`, `nil` under Reduce Motion). Tab views remain mounted after first visit and crossfade (`0.18 s`, `0.12 s` under Reduce Motion).
- **`SubpageHeader` & `NavRow`:** Subpages replace the tab body with a centered `12 pt` semibold title, prominent borderless `"返回"` (`⎋`), and trailing actions separated by a `0.5 pt` hairline. Settings drill-ins use `NavRow` with optional secondary value, `9.5 pt` tertiary chevron, and full-width `0 pt`-radius hover highlight.

### Cards & Containers
- **`PanelBackground` & `card()`:** Shared `Theme.panel` + `0.5 pt` `Theme.panelBorder` flat containers at `rounded.panel` (`6 pt`, default `16 pt` padding; `11 pt` on `GroupCard`/`ProfileCard`; `9 × 11 pt` on Home telemetry plates) or `rounded.tile` (`4 pt`, `9 × 11 pt` padding on `RequestLogCard` and `RuleProviderCard`).
- **`PanelSection` & `PanelRow`:** Settings, forms, and detail views group rows inside a `rounded.section` (`5 pt`) bordered plate with `0.5 pt` `Theme.panelBorder` dividers inset `12 pt` (or `37 pt` past a `16 pt` icon column).
- **`ProfileCard`:** Selected profile switches from `Theme.panel` to `Theme.controlFill` with a `0.85 pt` `48%` `Theme.accent` border, illuminated doubled `14 pt` `EmissionBar`, and `Theme.accentForeground` title; shows remote/local and `"本地已修改"` tags, relative update age, expiry warning, and `SubscriptionUsageBar`.
- **`RuleRow`:** Runtime rules render in one grouped `rounded.section` card (`LazyVStack(spacing: 0)`) rather than separate cards. Each row pairs a fixed-width right-aligned `10 pt` monospaced ordinal column with a middle-truncated `.callout` payload on line 1, and `10 pt` wavelength-tinted YAML rule type (left) opposite `.caption` medium semantic policy (right) on line 2, separated by `0.5 pt` inset hairlines.

### Inputs & Pickers
- **`ModePicker` & `AppearancePicker`:** Recessed `Theme.inset` rails (`rounded.tile`, `0.5 pt` `Theme.panelBorder`, `2.5 pt` / `2 pt` padding) with a sliding `Theme.selectedSurface` thumb (`rounded.chip`, `0.75 pt` `45%` `Theme.accent` border) animated via `matchedGeometryEffect` (`spring(response: 0.24, dampingFraction: 0.86)`, `nil` under Reduce Motion).
- **`PanelSearchField`:** Recessed `Theme.inset` search bar (`rounded.tile`, `0.5 pt` `Theme.panelBorder`, `5.5 × 8 pt` padding) with `10.5 pt` magnifying glass, `12 pt` plain text field, and inline `xmark.circle.fill` clear action. Appears automatically on lists exceeding 10 entries (group detail, rules, all nodes) and always on Request Logs.
- **`panelField()` & Pickers:** Editable inline form values use plain text fields inside a recessed `Theme.inset` `rounded.chip` box (`3.5 × 7 pt` padding, `0.5 pt` `Theme.panelBorder`) so editable inputs are visually distinct from read-only metrics. The Settings `协议栈` menu uses a `120 pt` custom button styled identically to `SettingsActionStyle` with a trailing `chevron.up.chevron.down`; rule/group/provider editors retain native macOS `panelPicker()` popups keyed by `colorScheme` to inherit the panel's `Theme.accent` tint.

### Chips, Tags & Status
- **`Tag`:** Passive `rounded.chip` micro-plate (`10 pt` medium, optional `8.5 pt` icon, `2 × 6 pt` padding, `12%` dark / `10%` light tinted fill, `0.5 pt` `24%` / `22%` border). Color encodes taxonomy strictly via `Theme.groupTypeTint`, `Theme.networkTint`, `Theme.ruleProviderSourceTint`, and `Theme.ruleTypeTint`; neutral profile tags default to `Theme.inkSecondary`.
- **`StatusBadge`:** Fixed `17 pt` height, `rounded.chip`, `6.5 pt` horizontal padding, leading `4.5 × 4.5 pt` (`1 pt` radius) square mark, `10 pt` medium label. Explicitly distinguishes `"运行中"` (546 nm live emerald on opaque `statusActiveFill`), `"未接管流量"` (secondary), `"启动中"` / `"重启中"` (615 nm ochre), `"关闭中"` (secondary), and `"已停止"` / `"内核异常"` (656 nm red).
- **`LatencyLabel`:** Leading `4.5 × 4.5 pt` (`1 pt` radius) mark (`Theme.latencyDot`) + monospaced integer + stepped `"ms"` unit (or `"超时"` when `0`, tertiary placeholder when `nil`).

### Signature Optical Instrument Components
- **`EmissionBar`:** Atomic vertical spectral slit (`1.5 pt` width, single or doubled with `1.5 pt` gap) embedded along internal baselines in `ToggleTile`, `SpeedReadout`, `RouteRibbon`, `ProfileCard`, selected `NodeCell`, `ErrorBanner`, `ToastView`, and `ConfirmationOverlay`.
- **Clickable Route Corridor (`RouteRibbon`):** Compact `rounded.tile` `Theme.panel` button on Home (`6.5 × 10 pt` padding) displaying a leading `11 pt` `EmissionBar` (546 nm in Direct mode, 589 nm otherwise), middle-truncated group segments, emphasized `Theme.selectedSurface` terminal node (`layoutPriority(1)`), trailing `LatencyLabel` (or `"未生效"` when stopped), and chevron; clicking jumps straight to the primary group in `策略`.
- **`TrafficChart`:** Swift Charts plot inside `TrafficPanel` pairing a `1.5 pt` 486 nm cyan download stroke + vertical `18% → 1%` area wash, `1.3 pt` 405 nm violet upload stroke, and a **589 nm peak calibration marker** (`0.75 pt` dashed `[2, 2]` vertical `RuleMark` at `65%` opacity + `6 pt` `Theme.panel`-filled circle with `1.5 pt` `Theme.accent` ring at peak download). X-axis and legend are hidden; trailing Y-axis draws 2 dashed `[2, 3]` `0.5 pt` `Theme.chartGridLine` gridlines with `9.5 pt` monospaced `Theme.chartLabel` readouts; point-count changes suppress chart animation.
- **`TopProcessesPanel`:** Fixed 4-row Home plate (`listHeight: 90 pt`) showing per-row `2 × 10 pt` rank ticks (rank 0 = 589 nm gold, rank 1 = 486 nm cyan, rank 2 = 546 nm emerald, rank 3 = tertiary), `14 pt` app icon, middle-truncated process name, right-aligned `68 pt` download/upload monospaced columns, and a `1.5 pt` bottom-edge proportional spectral share bar (`6%–100%`, `58%` dark / `48%` light; rank 0 in 589 nm gold, others by dominant transfer direction; `0.2 s` ease-out disabled under Reduce Motion).
- **`HealthStrip`:** `16 pt`-high `Theme.inset` spectrogram inside `GroupCard` layering a Canvas micro-scale tick ruler (`0.5 pt` ticks every `6 pt`, `4 pt` major / `2.5 pt` minor), up to 28 vertical member emission lines (`2.2 pt` wide; `8.5 pt` tall tested in `Theme.latencyDot`, `5 pt` tall untested at `32%` tertiary), and a right-aligned `9.5 pt` monospaced member or `"+N"` overflow count.
- **`NodeCell`:** Two-column `LazyVGrid` (`s` gaps) card (`rounded.tile`, `8 pt` padding). Selected state switches to `Theme.controlFill`, `0.85 pt` `48%` `Theme.accent` border, leading doubled `12 pt` `EmissionBar`, `12 pt` semibold `Theme.accentForeground` name, and trailing `9.5 pt` bold checkmark. A reserved `9.5 pt` subtitle line keeps uniform cell height; an independent bottom-right `LatencyLabel` button triggers single-node testing.
- **`SubscriptionUsageBar`:** `4 pt`-high recessed track (`1.5 pt` radius, `0.5 pt` `Theme.panelBorder`) filled proportionally to remaining quota in 589 nm gold (≥ 25% remaining), 615 nm ochre (< 25%), or 656 nm red (< 10%), paired with `"剩余"` and `10 pt` monospaced remaining/total bytes.
- **`ConfirmationOverlay`, `ToastView` & `ErrorBanner`:** In-panel `ConfirmationOverlay` prevents system alerts from closing the menu-bar popover (`78%` canvas scrim, `294 pt` card, `EmissionBar` header, `⎋` cancel, non-Return destructive confirmation in `12%` red fill / `0.75 pt` `45%` red border). `ToastView` confirms copies and flushes for ~2 s at the bottom without stealing focus (opacity-only transition under Reduce Motion). `ErrorBanner` expands from 2 to 12 selectable lines on tap with inline dismiss and copy buttons.
- **`MenuBarSpeedImage`:** `88 × 22 pt` AppKit template image combining the `18 pt` active/idle status icon, `4 pt` gap, and `66 × 22 pt` two-line right-aligned `8 pt` bold monospaced `↑` / `↓` speed block.

## Do's and Don'ts

### Do:
- **Do** keep roughly 92% of every surface inside the opaque stepped charcoal (dark) or warm mineral-bone (light) continuum, using spectral wavelengths strictly for real state, active selection, directional telemetry, and rule taxonomy.
- **Do** verify that every text-on-surface and tag-on-tint color pairing clears ≥ 4.5:1 WCAG AA contrast in both macOS Light and Dark appearances via `ThemeTests`.
- **Do** route all live speeds, byte counts, ports, latencies, timestamps, and rule ordinals through `Theme.numeral` (`.monospaced` + `.monospacedDigit()`), keeping Simplified Chinese labels in `.default` SF Pro.
- **Do** reuse `Theme.Radius` (`3 / 4 / 5 / 6 pt`), `Theme.Space` (`4 / 8 / 12 / 16 pt`), `EmissionBar`, and `0.5 pt` mineral hairlines rather than introducing parallel scales or capsule tags.
- **Do** respect `accessibilityReduceMotion` on every spring glide, press scale, hover transition, pulse symbol, and share-bar animation, falling back to instant state or gentle opacity crossfades.
- **Do** keep browser HTML/CSS specimens in `.impeccable/design.json` explicitly labeled as representative native equivalents, never shipping SwiftUI code.

### Don't:
- **Don't** reintroduce Stash/iOS oversized rounded cards (`14 pt` radii), translucent glass/blur materials, saturated orange/blue solid fill blocks, or drop shadows on resting cards and tiles.
- **Don't** let the user's macOS system accent replace the calibrated 589 nm Sodium Gold palette, or paint decorative spectral colors onto inactive/unselected UI.
- **Don't** use `*-tick-light` micro-mark colors (`emerald-tick-light`, `ochre-tick-light`, `red-tick-light`) for body text or labels—they are tuned for ≤ 4.5 pt optical marks only.
- **Don't** allow `HomeTab` to resize or jitter vertically between running, stopped, and 0–4 active process states; preserve the fixed `360 × 560 pt` popover and fixed-height `TopProcessesPanel`.
- **Don't** present destructive confirmations through native system alerts that steal key focus and dismiss the menu-bar popover; always route through `ConfirmationOverlay`.
- **Don't** treat synthesized OKLCH tonal ramps or browser specimen CSS rules in `.impeccable/design.json` as extracted shipping SwiftUI tokens.
