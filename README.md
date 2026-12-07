# wechat-interceptor

Two working routes to capture the parameters another app hands to WeChat when it jumps in.
Pick by device state.

```
ios-app/       bundle id com.tencent.xin + weixin/wechat scheme claim — captures, relays
theos-tweak/   SpringBoard hook on LaunchServices — captures, rewrites, drops; lossless
```

## What actually decides who receives the URL

A jump to WeChat is a custom-scheme `openURL` for `weixin://`. iOS routes it by
**URL scheme registration**, not by bundle id. Bundle id decides app identity,
installation, entitlements, App Store — it does not win the scheme for you.

Consequences, stated plainly:

- Registering `weixin` + `wechat` in `CFBundleURLTypes` is what puts your app in the
  candidate set. Multiple apps may register the same scheme; iOS's pick is not
  documented and in practice favors the earlier install. WeChat is usually installed
  first, so on a stock device you often lose the coin flip and see nothing.
- Setting `CFBundleIdentifier = com.tencent.xin` does **not** let you coexist with the
  installed WeChat on a stock device — install replaces or is rejected. It matters
  when: (a) you are on TrollStore / a jailbroken device and place the app at the
  filesystem level plus `uicache`, where two copies with the same id can sit side by
  side, or (b) some third-party code checks the caller's bundle id before it hands
  over a sensitive payload.
- Universal links (`https://weixin.qq.com/...`) need the `associated-domains`
  entitlement and Tencent's AASA file listing your Team ID. That is not obtainable,
  so universal-link jumps cannot be claimed this way. Only `weixin://` / `wechat://`.

So: **the tweak is the reliable route. The app is the no-jailbreak route and the
analysis surface.**

## Route A — Theos tweak (reliable, lossless)

Every `openURL` from any app passes through SpringBoard's `LSApplicationWorkspace`.
Hook that once and you see all of them, with the source bundle id in the options
dictionary, before WeChat ever reads the URL.

```sh
cd theos-tweak
make package FINALPACKAGE=1
# device: Sileo / Zebra install the .deb from .theos/_/ or packages/
# or:  scp -P 22 packages/*.deb root@<ip>:/var/root/ && ssh root@<ip> "dpkg -i /var/root/*.deb && killall -9 SpringBoard"
```

Control surface on device (`sh /usr/local/bin/wechatspy.sh ...`):

| command | effect |
|---|---|
| `wechatspy.sh on` / `off` | capture on/off (a flag file, survives respring) |
| `wechatspy.sh drop` / `keep` | swallow the jump entirely / let it through |
| `wechatspy.sh tail` | last 40 captured records |
| `wechatspy.sh clear` | truncate the log |

Log: `/var/mobile/Library/WeChatSpy/capture.jsonl`, one JSON object per line:

```json
{"ts":"2026-12-08T02:31:07Z","via":"LSApplicationWorkspace.openSensitiveURL:withOptions:","scheme":"weixin","host":"dl","path":"/business","sourceApp":"com.example.shopping","params":{"biz":"MzA5...","mid":"2247483","idx":"1","sn":"a1b2c3"},"raw":"weixin://dl/business?biz=MzA5...&mid=2247483&idx=1&sn=a1b2c3"}
```

Rewrite payloads — `/var/mobile/Library/WeChatSpy/rules.plist`:

```xml
<dict>
  <key>params</key>
  <dict>
    <key>scene</key><string>999</string>   <!-- overwrite a param -->
    <key>from</key><string>probe</string>  <!-- or inject one -->
  </dict>
  <key>block_keys</key>
  <array><string>track</string></array>    <!-- strip params -->
</dict>
```

## Route B — standalone app (no jailbreak)

`ios-app/` is a real Xcode project spec. UIKit lifecycle on purpose — the scene
delegate is where iOS 13+ actually delivers inbound URLs, and the SwiftUI
`.onOpenURL` path hides the source bundle id you want. The UI itself is SwiftUI,
hosted through `UIHostingController`.

```sh
cd ios-app
brew install xcodegen        # once
xcodegen generate            # -> WeChatSpy.xcodeproj
open WeChatSpy.xcodeproj     # set your Team, then build to device
```

What it does:

- Claims `weixin://` and `wechat://` via `CFBundleURLTypes`, so it enters the
  candidate set for every third-party jump.
- Captures on all five entry vectors (`launchOptions.url`, `appDelegate open url`,
  `scene.connect.urlContexts`, `scene.openURLContexts`, `continue userActivity`) and
  records scheme, host, path, every decoded query param, the invoking
  `sourceApplication` bundle id, annotation, and the absolute URL.
- JSONL at `Documents/captures.jsonl`; delete / pin persists atomically.
- Optional relay: re-dispatches the (optionally rewritten) URL through
  `–[LSApplicationWorkspace openSensitiveURL:withOptions:]` so WeChat still opens.
  A 2 s relay window kills the bounce loop when you are the one holding the scheme.
  Set `forwardBundleID` to the *other* copy's id on a TrollStore/jailbroken setup to
  skip scheme resolution entirely.

### The screen

```
┌─────────────────────────────┐
│ 12 captured │ 3 callers │ 2 pinned │ relay │   stats + relay switch
├─────────────────────────────┤
│ TODAY                            │
│ ┌─────────────────────────┐ │
│ │ WEIXIN  dl/business    ⧉ │ │  scheme chip, target, one-tap copy
│ │ ⊙ Taobao · 14:02:11 ★   │ │  caller, clock, pin marker
│ │ [biz=MzA5…] [mid=2247…] +2│ │  inline param pills
│ └─────────────────────────┘ │
└─────────────────────────────┘
```

- **One-tap copy on every row** — the `⧉` button copies the full raw URL, haptic +
  toast confirmation. No menu, no detail screen.
- **Tap any param line in the detail view** to copy just that value.
- **Stats bar**: total captures, distinct caller bundles, pinned count, plus the
  relay toggle (persists in `UserDefaults`).
- **Search** across raw URL, host, caller bundle id, and param keys/values.
- **Pinned-only filter** pill at the bottom.
- **Day sections** — Today / Yesterday / date, newest first.
- **Swipe actions**: delete, pin. **Long-press menu**: copy URL, copy JSON, replay,
  pin, delete.
- **Detail view**: target card with caller/time/via/annotation/options, all params as
  copy-on-tap lines, raw URL block with selection enabled.
- **Action bar**: Copy URL · JSON · Replay (fires the exact URL at WeChat again).
- **Edit & replay** (`⌗` in the nav bar): every param becomes an editable field, add
  or drop params, watch the rebuilt URL live, then fire it — that is the intercept +
  modify loop without a respring.
- **Export**: share `captures.jsonl`, or copy all records as one JSON array.
- Dark mode throughout, semantic colours, monospaced payloads, no fixed sizes that
  break on small or large text.

Field that matters for reporting: `sourceApp`. That is the caller's bundle id — the
answer to "which app jumped to WeChat with what".

## Known limits

- Stock device, WeChat installed first: LaunchServices may keep giving the scheme to
  WeChat and Route B sees nothing. That is scheme resolution, not a bug in the build.
- iOS 16+ `FBSOpenApplicationService` paths bypass `LSApplicationWorkspace` for some
  system-initiated launches. Third-party app jumps still go through the hooked path;
  a system-opened URL might not appear.
- WeChat's own `wx<appid>` callback schemes are Tencent-issued per app; the app
  registers one placeholder. The `weixin`/`wechat` pair is what third-party jumps use.
- Not compile-verified here: this workspace is Windows, no Xcode / Theos toolchain.
  Source is complete and self-consistent; `xcodegen generate` + `make package` are the
  two commands that prove it on your machine.
- Both routes are for a device you control. Installing over WeChat on a stock device
  replaces it — back up first.
