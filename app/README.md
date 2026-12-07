# 票夹 · 彩票持仓账本

一个纯本地、离线优先的 Android App，用来记录自己买的双色球 / 大乐透，开奖后自动对奖并显示每张票的中奖金额。

## 功能

- **手动记账**：选号面板点选号码，支持复式、多注、倍数、大乐透追加、购买日期和备注；也可机选或粘贴 `01 02 03 04 05 06 + 07` 快速录入。
- **拍照记一笔**：拍一张彩票（或从相册选），由你自己配置的视觉模型读出彩种、期号、每注号码、倍数、追加和购买日期，识别结果先展示、可逐项修改再存入票夹。复式原样保留不拆注，多注一次拍全。
- **自动对奖**：进入 App 或下拉刷新时从官方公开接口拉取最新开奖结果（双色球 / 大乐透各 60 期），按超几何分布直接计算复式票的每一注，得到奖级与金额。
- **开奖一览**：最新一期号码、奖池、销量、各奖级单注奖金，以及往期开奖。
- **统计**：净收益、投入、奖金、回本倍数、中奖率、奖级分布、近半年投入/奖金柱状图。
- **导入导出**：JSON 完整备份、CSV 表格（Excel 可打开），通过系统分享发送到微信/网盘，导入时自动去重合并。
- **更新检测**：启动时自动检查新版本（每 24 小时最多一次，可在设置里关闭），设置 → 关于 → 检查更新可手动查。发现新版弹出更新说明，一键跳浏览器下载对应架构 APK；同一版本点过「稍后再说」不再自动提示。优先 GitHub Releases API，失败时依次退回 jsDelivr（cdn / Fastly / Gcore）上的 `latest.json`，走 `@latest` 标签解析最新 release，国内可直连。
- **数据本地化**：所有记录保存在设备私有目录，不上传任何服务器；只有开奖号码来自公开接口，以及你主动发起的 AI 请求。

## AI 接口（自备 Key）

设置 → 智能助手 → AI 接口，填自己的 API Key。走 OpenAI 兼容的 `/chat/completions` 协议，内置预设：

| 服务商 | 视觉模型（拍照识别） |
| --- | --- |
| 智谱 GLM（推荐） | glm-4v-flash（免费） |
| 通义千问 | qwen-vl-max |
| Kimi | vision 预览版 |
| DeepSeek | 无视觉模型，不能用于拍照 |
| OpenAI | gpt-4o-mini |
| 自定义 / 本地 | 自填（如 Ollama、LM Studio） |

- 接口地址、模型名都能改，指向局域网自建服务也可以。
- **Key 只写在设备私有目录的 `settings.json`，不进 `ledger.json`，导出的备份文件里也没有 Key。**
- 拍照识别会把彩票照片发给你选的服务商；不想联网就别填 Key，记账、对奖、统计全部照常可用。
- 没配 Key 时，拍照入口会引导去设置。

## 彩种规则

| 彩种 | 选号 | 开奖 | 单价 |
| --- | --- | --- | --- |
| 双色球 | 6 红 (1-33) + 1 蓝 (1-16) | 周二 / 四 / 日 21:15 | 2 元 |
| 大乐透 | 5 前区 (1-35) + 2 后区 (1-12) | 周一 / 三 / 六 21:25 | 2 元，追加 3 元 |

- 双色球 6 个奖级、大乐透 7 个奖级（2026 年新规）；同时兼容带九等奖的大乐透旧期数据。
- 奖金额按当期官方公告计算，包含派奖；大乐透追加投注的一、二等奖按 80% 追加奖金计入。

## 数据来源

- 中国福利彩票发行管理中心：`cwl.gov.cn` 双色球开奖公告
- 中国体育彩票：`sporttery.cn` 大乐透历史开奖

均为官方公开接口，无需登录。

## 开发

```bash
flutter pub get
flutter test          # 76 个单元测试：奖级规则 / 复式计奖 / CSV / AI 协议 / 拍照解析 / 更新检测
flutter build apk --release
flutter build apk --release --split-per-abi   # 分架构小包
```

产物：`build/app/outputs/flutter-apk/app-release.apk`，分架构包为 `app-arm64-v8a-release.apk`（多数手机，18MB）和 `app-armeabi-v7a-release.apk`（旧机，16MB）。

### 本机打包注意事项

- `JAVA_HOME` 指向 JDK 17–21（Android Studio 自带的 JBR 即可）；过新的 JDK（如 25）Gradle 不支持。
- 国内网络设置 `FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn`，否则引擎 AAR 从 `download.flutter.io` 下载只有 ~30KB/s。
- `android/gradle/wrapper/gradle-wrapper.properties` 固定 Gradle 9.4.1；`android/app/build.gradle.kts` 的 `ndkVersion` 固定为 `30.0.14904198`（需先装该版本 NDK，或改成本机已装版本）。
- `pubspec.yaml` 用 `dependency_overrides: path_provider_android: 2.2.17` 绕开新版本引入的 `jni` 原生编译（会强制下载 NDK 28.2）。
- SDK Platform 36 若缺失，可从 `https://mirrors.cloud.tencent.com/AndroidSDK/platform-36_r02.zip` 下载后解压到 `$ANDROID_HOME/platforms/android-36`。
- 正式签名读 `android/key.properties`（`storeFile` / `storePassword` / `keyAlias` / `keyPassword`）。该文件与 `*.jks`、`*.keystore` 已 gitignore，**不要提交**；文件缺失时自动回落到 debug 签名，方便他人直接构建。

## 发布新版本

三处版本号必须一致（`test/updater_test.dart` 会校验前两者）：

1. `pubspec.yaml` 的 `version: x.y.z+n`
2. `lib/data/version.dart` 的 `kAppVersionFallback`（读不到安装包版本时的兜底）
3. 仓库根目录 `latest.json`（更新检测的国内备用源，`apkUrl` 指向该版 arm64 包）

顺序很重要：

1. 先把改动（含 `latest.json`）提交并推到 `main`；
2. 再 `gh release create vx.y.z ...` 上传三个 APK —— CDN 备用源读的是 `@latest`，也就是最新 release 指向的那个 commit，`latest.json` 必须已经在里面；
3. 如果之前发过版，顺手刷一下分支缓存，让老版本 App 也能立刻看到新版：
   `curl -s "https://purge.jsdelivr.net/gh/1660745802/lottery@main/latest.json"`

构建：`flutter build apk --release --split-per-abi` 加 `flutter build apk --release`（universal）。
App 端优先读 Releases API 的 `assets`，自动挑 arm64 → universal → 任意 apk。

## 界面

深浅两套主题，**默认跟随系统**，设置 → 外观可强制浅色或深色：深色是「开奖夜」，浅色是暖纸色。票根式卡片（虚线 + 两侧缺口），命中号码实心高亮。

底部四个 Tab：

- **票夹**：净收益汇总 + 下一次开奖倒计时 + 待开奖 / 已中奖 / 全部筛选；一张票的多注号码全部铺开，中奖那注直接显示金额；右下角「记一笔」和相机。
- **开奖**：最新号码、奖池销量、奖级奖金表、往期列表。
- **统计**：净收益、中奖率、奖级分布、近半年投入 / 奖金。
- **设置**：同步、外观、AI 接口与拍照、历史数据、导入导出、检查更新与自动检查开关。
