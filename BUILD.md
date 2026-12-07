# 怎么编译

三条路，按你手上有什么来选。**你没有 Mac —— 走 A。**

| 路线 | 需要什么 | 产出 | 说明 |
|---|---|---|---|
| **A. GitHub Actions** | 一个 GitHub 仓库 | `WeChatSpy-unsigned.ipa` + 两个 `.deb` | Windows 全程可做，推荐 |
| B. 本地 Mac | macOS + Xcode | 同上 | 有 Mac 时最快，可视化报错 |
| C. 本地 WSL | WSL2 + 一堆 apt 包 | 只出 `.deb` | 交叉链接容易崩，不推荐先试 |

---

## A. GitHub 编译（Windows 可行）

Actions 的 `macos-14` runner 自带 Xcode 15，Theos 的 dylib 也能在这个 runner 上原样编出来。
工作流已经写好：`.github/workflows/build.yml`，两个 job：

- `app` → `xcodegen generate` → `xcodebuild`（`CODE_SIGNING_ALLOWED=NO`，不出签名）→ 打成 `Payload/WeChatSpy.app` 的 zip，改名 `.ipa`
- `tweak` → 装 Theos + `theos/sdks` → `make package`，**rootful 和 rootless 各出一份 deb**

### A1. 推上去

在 `wechat-interceptor` 目录里做仓库根目录（`ios-app/`、`theos-tweak/`、`.github/` 都在这一层）：

```powershell
# 没有 git 就先装
winget install --id Git.Git -e --source winget

cd C:\Users\Administrator\Documents\deepseek-harness\default-workspace\wechat-interceptor

git init
git add .
git commit -m "wechat interceptor: ipa + theos tweak"
git branch -M main
git remote add origin https://github.com/<你的用户名>/<仓库名>.git
git push -u origin main
```

仓库在网页上先建好（空仓库，不要勾 README，否则第一次 push 会撞）。

### A2. 看它跑

打开 `https://github.com/<你>/<仓库名>/actions` → 最上面那次 `build` → 两个 job 各跑 3–6 分钟。
全绿之后进那次 run 的页面底部 **Artifacts**：

| artifact | 里面 |
|---|---|
| `WeChatSpy-unsigned-ipa` | `WeChatSpy-unsigned.ipa` |
| `WeChatSpy-deb` | `WeChatSpy-rootful.deb`、`WeChatSpy-rootless.deb` |

`push` 和手动 `Run workflow` 都会触发。

### A3. 私有仓库的账单

`macos-14` 在私有仓库按 **10 倍** 分钟计费，免费额度 2000 分钟/月 ≈ 200 分钟 macOS。
公开仓库不计费。跑不动就临时把仓库设 public。

---

## B. 本地 Mac

```sh
brew install xcodegen
cd ios-app
xcodegen generate
open WeChatSpy.xcodeproj          # Xcode 里选 Team → 连手机 → Run
```

命令行出 ipa（和 CI 一样，不签名）：

```sh
cd ios-app
xcodebuild -project WeChatSpy.xcodeproj -scheme WeChatSpy \
  -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath build \
  CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO build

mkdir -p Payload && cp -R build/Build/Products/Release-iphoneos/WeChatSpy.app Payload/
zip -qry WeChatSpy-unsigned.ipa Payload
```

deb：

```sh
export THEOS=$HOME/theos
git clone --recursive https://github.com/theos/theos.git $THEOS
git clone --depth 1 https://github.com/theos/sdks.git $THEOS/sdks
cd theos-tweak
make package FINALPACKAGE=1                              # rootful
make clean package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=rootless   # rootless
```

---

## 装到手机上

### 免越狱：Sideloadly（Windows 直接装 ipa）

1. 装 [Sideloadly](https://sideloadly.io/)，iPhone 用数据线连上，信任这台电脑。
2. 把 `WeChatSpy-unsigned.ipa` 拖进窗口。
3. `Apple ID` 填你的（免费账号即可，签名 7 天有效，到期重签）。
4. **`Bundle ID` 那一栏改成 `com.yourname.wechatspy`**，别留 `com.tencent.xin`。
   原因见下面「bundle id 的真相」。改 id 不影响抢 `weixin://` 这个 scheme。
5. Start → 手机上 `设置 › 通用 › VPN与设备管理` 信任你的开发者证书。

免费账号限制：7 天过期、最多 3 个自签 app、不能推送。够用。

### 越狱：deb

包管理器（Sileo / Zebra）直接装 deb 文件；或者：

```sh
scp -P 22 WeChatSpy-rootless.deb root@<手机IP>:/var/root/
ssh root@<手机IP> "dpkg -i /var/root/WeChatSpy-rootless.deb && killall -9 SpringBoard"
```

- iOS 15+ 的 A12 以上机型基本是 **rootless**（Dopamine / Palera1n rootless）→ 用 `rootless` 那个包。
- 老设备 rootful（checkra1n / unc0ver）→ 用 `rootful`。
- 装完确认：`ls /var/mobile/Library/WeChatSpy/`，开关 `sh /usr/local/bin/wechatspy.sh on`（rootless 在 `/var/jb/usr/local/bin/`）。

### TrollStore

ipa 直接装，不需要证书，不过期。这种设备上才可以真的保留 `com.tencent.xin` 和微信并存 —— 但两者同 id 时系统仍只认一个，实际意义不大；TrollStore 真正的价值是让 app 和你手上的微信同时存在，方便对照日志。

---

## bundle id 的真相（别在这一步浪费时间）

- 第三方 app 跳微信，走的是 `openURL("weixin://...")`，iOS **按 scheme 注册派发**，跟 bundle id 无关。
- 所以「拦住参数」靠的是 `CFBundleURLTypes` 里注册 `weixin` / `wechat`，不是包名。
- 包名写成 `com.tencent.xin` 的作用只有一个：某些 app 会在跳转前读 `canOpenURL` 或调用方 id 做校验；同一个 id 在**库存 iOS 上装不进去**（会覆盖或直接失败）。
- 结论：免越狱就用改过的 bundle id + scheme 抢占；要 100% 拿到每一次跳转，用 deb。

---

## 报错对照

| 现象 | 原因 / 处理 |
|---|---|
| `xcodegen: command not found` | CI 里已 `brew install`；本地先 `brew install xcodegen` |
| `No signing certificate "iOS Development" found` | 漏了 `CODE_SIGNING_ALLOWED=NO`；CI 已带 |
| `xcodebuild: error: The project does not contain a scheme named "WeChatSpy"` | 老版 project.yml 没有 `schemes:` 段；本仓库已补，重新 `xcodegen generate` |
| Sideloadly `ApplicationVerificationFailed` / `Unable to install` | bundle id 和已装微信撞了 → 改成 `com.yourname.wechatspy` |
| 装上了，但别的 app 跳微信没进我的 app | scheme 派发给了先装的微信。库存 iOS 无解 → 用 deb |
| `make: *** [packages/...] Error` 且提到 `ldid` | macOS 上 `$THEOS/bin/ldid` 自带；WSL 里要单独装 |
| 越狱机装完没日志 | `theos-tweak` 的 deb 装错架构（rootless/rootful 混了），换另一个包 |
| 日志有记录但微信没弹 | relay 开着、scheme 在你手上 → relay 窗口掐了回流；关掉 relay 或设 `forwardBundleID` |

---

## 验证清单

1. `actions` 两个 job 绿 → 下载 artifacts。
2. Sideloadly 装进手机 → 桌面出现 WeChatSpy。
3. 打开任意一个带「分享到微信」的 app，点它。
4. WeChatSpy 列表出现一行，`sourceApp` 是那个 app 的 bundle id，参数胶囊里是它塞进来的 `biz` / `mid` / `idx` / `sn` 之类。
5. 点行右侧 `⧉` 复制完整 URL；进详情点任意参数只复制那个值；`⌗` 改参数 → Replay。
